-- Pé-Frio · 0003 · Índice Pé-Frio e estatísticas de jogo

-- Pontos do time favorito em cada jogo terminado de liga (pontos corridos).
-- Placar é de tempo normal + prorrogação; pênaltis não entram (a API grava assim).
create view team_match_points as
select m.id as match_id, c.season, c.id as competition_id, t.team_id,
       case
         when m.home_score = m.away_score then 1
         when (t.team_id = m.home_team_id and m.home_score > m.away_score)
           or (t.team_id = m.away_team_id and m.away_score > m.home_score) then 3
         else 0
       end as pts
from matches m
join competitions c on c.id = m.competition_id and c.type = 'liga'
cross join lateral (values (m.home_team_id), (m.away_team_id)) t(team_id)
where m.status = 'finished' and m.home_score is not null and m.away_score is not null;

-- Por usuário × time do coração × temporada.
--  "viu"      = tem registro com watched_how <> 'highlights' ("só os gols" não conta)
--  "ranking"  = mesma conta, mas registros tardios (>48h) ficam FORA da amostra
--               (nem viu, nem não viu), para ninguém marcar só as vitórias depois.
create view pe_frio as
with base as (
  select p.id as user_id, g.team_id, g.season, g.pts,
         (w.id is not null) as viu,
         coalesce(w.is_late, false) as tardio
  from profiles p
  join team_match_points g on g.team_id = p.favorite_team_id
  left join watch_logs w
    on w.match_id = g.match_id and w.user_id = p.id and w.watched_how <> 'highlights'
),
agg as (
  select user_id, team_id, season,
    count(*) filter (where viu)                         as jogos_viu,
    coalesce(sum(pts) filter (where viu), 0)            as pts_viu,
    count(*) filter (where not viu)                     as jogos_nao_viu,
    coalesce(sum(pts) filter (where not viu), 0)        as pts_nao_viu,
    count(*) filter (where viu and not tardio)          as r_jogos_viu,
    coalesce(sum(pts) filter (where viu and not tardio), 0) as r_pts_viu
  from base group by user_id, team_id, season
)
select user_id, team_id, season,
  jogos_viu, jogos_nao_viu, pts_viu, pts_nao_viu,
  100.0 * pts_viu     / nullif(3 * jogos_viu, 0)     as aprov_viu,
  100.0 * pts_nao_viu / nullif(3 * jogos_nao_viu, 0) as aprov_nao_viu,
  -- arredonda cada aproveitamento ANTES de subtrair, igual à spec (40% - 59% = -19) e ao que a tela mostra
  (round(100.0 * pts_viu / nullif(3 * jogos_viu, 0))
 - round(100.0 * pts_nao_viu / nullif(3 * jogos_nao_viu, 0)))::int as indice,
  (jogos_viu >= 5 and jogos_nao_viu >= 5) as amostra_ok,
  -- versão para ranking (exclui tardios)
  r_jogos_viu,
  (round(100.0 * r_pts_viu / nullif(3 * r_jogos_viu, 0))
 - round(100.0 * pts_nao_viu / nullif(3 * jogos_nao_viu, 0)))::int as indice_ranking,
  (r_jogos_viu >= 5 and jogos_nao_viu >= 5) as amostra_ok_ranking
from agg;

create function pe_frio_verdict(idx int) returns text language sql immutable as $$
  select case
    when idx is null then null
    when idx <= -15 then 'Pé-frio confirmado'
    when idx <= -5  then 'Suspeito de pé-frio'
    when idx <= 4   then 'Neutro'
    when idx <= 14  then 'Pé-quente em teste'
    else 'Pé-quente oficial'
  end $$;

-- ───────── Estatísticas por jogo (views materializadas; o worker atualiza a cada 10 min em dia de jogo)
create materialized view match_stats as
select match_id, count(*) as logs, count(rating) as ratings, round(avg(rating), 2) as avg_rating
from watch_logs group by match_id;
create unique index match_stats_pk on match_stats (match_id);

create materialized view player_match_stats as
select match_id, player_id, count(*) as votes, round(avg(score), 2) as avg_score
from player_ratings group by match_id, player_id;
create unique index player_match_stats_pk on player_match_stats (match_id, player_id);

create function refresh_match_stats() returns void language plpgsql as $$
begin
  refresh materialized view concurrently match_stats;
  refresh materialized view concurrently player_match_stats;
end $$;
