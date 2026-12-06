-- Pé-Frio · 0005 · palpites
-- O palpite é a segunda medida de pé-frio: "quando você palpita vitória do seu time, o que acontece?".
-- Regras: só até o apito inicial; vale placar exato (5 pts) ou resultado (3 pts); errou = 0.

create table predictions (
  user_id uuid not null references profiles(id) on delete cascade,
  match_id bigint not null references matches(id) on delete cascade,
  pick text not null check (pick in ('home','draw','away')),   -- derivado do placar quando ele é informado
  home_goals int check (home_goals between 0 and 20),
  away_goals int check (away_goals between 0 and 20),
  points int check (points in (0, 3, 5)),                       -- null até o jogo terminar
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, match_id),
  check ((home_goals is null) = (away_goals is null))
);
create index predictions_match on predictions (match_id);
create index predictions_user_created on predictions (user_id, created_at);

alter table notifications drop constraint notifications_type_check;
alter table notifications add constraint notifications_type_check
  check (type in ('follow','like','comment','mention','final_whistle','prediction'));

create function match_outcome(h int, a int) returns text language sql immutable as $$
  select case when h > a then 'home' when h < a then 'away' else 'draw' end $$;

-- ───────── Trava: só antes do apito inicial. Pontos e pick derivado ficam por conta do banco.
create function trg_predictions_guard() returns trigger language plpgsql as $$
declare m matches%rowtype;
begin
  -- a pontuação (score_predictions) roda dentro do trigger da partida: profundidade > 1, passa direto
  if tg_op = 'UPDATE' and pg_trigger_depth() > 1 then return new; end if;
  select * into m from matches where id = new.match_id;
  if not found then raise exception 'partida inexistente'; end if;
  if m.status <> 'scheduled' or now() >= m.kickoff_at then
    raise exception 'palpites encerrados: o jogo já começou';
  end if;
  if tg_op = 'UPDATE' then
    new.user_id := old.user_id;
    new.match_id := old.match_id;
    new.created_at := old.created_at;
  end if;
  if new.home_goals is not null then
    new.pick := match_outcome(new.home_goals, new.away_goals);
  elsif new.pick is null then
    raise exception 'escolha o resultado do palpite';
  end if;
  new.points := null;
  new.updated_at := now();
  return new;
end $$;
create trigger predictions_guard before insert or update on predictions
  for each row execute function trg_predictions_guard();

-- ───────── Pontuação quando o jogo termina (e de novo se o placar for corrigido depois)
create function score_predictions(_match bigint) returns void language sql as $$
  update predictions p set points = case
      when m.home_score is null or m.away_score is null then null
      when p.home_goals is not null and p.home_goals = m.home_score and p.away_goals = m.away_score then 5
      when p.pick = match_outcome(m.home_score, m.away_score) then 3
      else 0 end
  from matches m
  where m.id = p.match_id and p.match_id = _match $$;

create function trg_matches_score_predictions() returns trigger language plpgsql as $$
begin
  if new.status = 'finished' and new.home_score is not null and new.away_score is not null
     and (tg_op = 'INSERT' or old.status <> 'finished'
          or old.home_score is distinct from new.home_score or old.away_score is distinct from new.away_score) then
    perform score_predictions(new.id);
    -- avisa só na primeira vez que o jogo termina
    if tg_op = 'INSERT' or old.status <> 'finished' then
      insert into notifications (user_id, type, match_id)
      select user_id, 'prediction', new.id from predictions where match_id = new.id;
    end if;
  end if;
  return null;
end $$;
create trigger matches_score_predictions after insert or update on matches
  for each row execute function trg_matches_score_predictions();

-- ───────── Índice de palpite: "quando você palpita vitória, seu time ... "
-- Compara o aproveitamento do time do coração nos jogos em que você palpitou VITÓRIA dele com os
-- demais jogos, só a partir do dia em que você fez o primeiro palpite (jogos anteriores não entram,
-- senão o histórico antes de você chegar diluiria a comparação).
create view palpite_frio as
with first_pred as (
  select user_id, min(created_at) as since from predictions group by user_id
),
base as (
  select p.id as user_id, g.team_id, g.season, g.pts,
         (pr.user_id is not null) as tem_palpite,
         coalesce(pr.pick = case when g.team_id = m.home_team_id then 'home' else 'away' end, false) as palpitou_vitoria
  from profiles p
  join first_pred fp on fp.user_id = p.id
  join team_match_points g on g.team_id = p.favorite_team_id
  join matches m on m.id = g.match_id and m.kickoff_at >= fp.since
  left join predictions pr on pr.match_id = g.match_id and pr.user_id = p.id
),
agg as (
  select user_id, team_id, season,
    count(*) filter (where palpitou_vitoria)                              as jogos_vitoria,
    coalesce(sum(pts) filter (where palpitou_vitoria), 0)                 as pts_vitoria,
    count(*) filter (where not palpitou_vitoria)                          as jogos_outros,
    coalesce(sum(pts) filter (where not palpitou_vitoria), 0)             as pts_outros,
    count(*) filter (where tem_palpite)                                   as jogos_palpitados,
    count(*) filter (where palpitou_vitoria and pts = 3)                  as vitorias_palpitadas
  from base group by user_id, team_id, season
)
select user_id, team_id, season,
  jogos_vitoria, jogos_outros, pts_vitoria, pts_outros, jogos_palpitados, vitorias_palpitadas,
  100.0 * pts_vitoria / nullif(3 * jogos_vitoria, 0) as aprov_vitoria,
  100.0 * pts_outros  / nullif(3 * jogos_outros, 0)  as aprov_outros,
  (round(100.0 * pts_vitoria / nullif(3 * jogos_vitoria, 0))
 - round(100.0 * pts_outros  / nullif(3 * jogos_outros, 0)))::int as indice_palpite,
  (jogos_vitoria >= 5 and jogos_outros >= 5) as amostra_ok_palpite
from agg;

-- ───────── Bolão: pontos por temporada (qualquer jogo de liga, não só do seu time)
create view prediction_stats as
select pr.user_id, c.season,
  count(*) filter (where pr.points is not null)  as palpites,
  count(*) filter (where pr.points = 5)          as exatos,
  count(*) filter (where pr.points >= 3)         as acertos,
  coalesce(sum(pr.points), 0)::int               as pontos
from predictions pr
join matches m on m.id = pr.match_id
join competitions c on c.id = m.competition_id and c.type = 'liga'
group by pr.user_id, c.season;

-- ───────── Índice Pé-Frio TOTAL = média dos componentes que já têm amostra (presença e palpite)
create view pe_frio_total as
select coalesce(a.user_id, b.user_id) as user_id,
       coalesce(a.team_id, b.team_id) as team_id,
       coalesce(a.season, b.season)   as season,
       case when a.amostra_ok then a.indice end              as indice_presenca,
       case when b.amostra_ok_palpite then b.indice_palpite end as indice_palpite,
       (select round(avg(v))::int from (values
          (case when a.amostra_ok then a.indice end),
          (case when b.amostra_ok_palpite then b.indice_palpite end)) t(v))   as indice_total,
       (case when a.amostra_ok then 1 else 0 end + case when b.amostra_ok_palpite then 1 else 0 end) as componentes,
       -- versão para ranking: presença sem registros tardios
       (select round(avg(v))::int from (values
          (case when a.amostra_ok_ranking then a.indice_ranking end),
          (case when b.amostra_ok_palpite then b.indice_palpite end)) t(v))   as indice_total_ranking,
       (case when a.amostra_ok_ranking then 1 else 0 end + case when b.amostra_ok_palpite then 1 else 0 end) as componentes_ranking,
       case when a.amostra_ok_ranking then a.indice_ranking end as indice_presenca_ranking
from pe_frio a
full join palpite_frio b on b.user_id = a.user_id and b.team_id = a.team_id and b.season = a.season;
