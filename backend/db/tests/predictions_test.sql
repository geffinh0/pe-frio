\set ON_ERROR_STOP on
begin;
insert into teams (external_id,name,short_name,slug) values ('t1','Corinthians','COR','corinthians'),('t2','Rival','RIV','rival');
insert into competitions (external_id,name,season,type) values ('c1','Série A',2026,'liga');
insert into profiles (username, favorite_team_id) select 'tester', id from teams where slug='corinthians';
insert into profiles (username, favorite_team_id) select 'amigo', id from teams where slug='corinthians';

-- 12 jogos futuros do Corinthians (mandante nos ímpares, visitante nos pares)
do $$
declare i int; tid bigint; rid bigint; cid bigint; uid uuid; mid bigint; pick text;
begin
  select id into tid from teams where slug='corinthians';
  select id into rid from teams where slug='rival';
  select id into cid from competitions limit 1;
  select id into uid from profiles where username='tester';
  for i in 1..12 loop
    insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,matchday)
      values ('p'||i,cid, case when i%2=1 then tid else rid end, case when i%2=1 then rid else tid end,
              now() + i * interval '1 hour', 'scheduled', i) returning id into mid;
    -- jogos 1..6: palpite de VITÓRIA do Corinthians (só o resultado, sem placar)
    if i <= 6 then
      pick := case when i%2=1 then 'home' else 'away' end;
      insert into predictions (user_id, match_id, pick) values (uid, mid, pick);
    end if;
  end loop;
end $$;

-- resultados do Corinthians: 1:V 2:D 3:D 4:D 5:E 6:D | 7:V 8:V 9:V 10:V 11:E 12:D
do $$
declare i int; r text[] := array['V','D','D','D','E','D','V','V','V','V','E','D']; tid bigint; hs int; as_ int; team_goals int; rival_goals int;
begin
  select id into tid from teams where slug='corinthians';
  for i in 1..12 loop
    team_goals  := case r[i] when 'V' then 2 when 'E' then 1 else 0 end;
    rival_goals := case r[i] when 'V' then 0 when 'E' then 1 else 2 end;
    hs  := case when i%2=1 then team_goals else rival_goals end;
    as_ := case when i%2=1 then rival_goals else team_goals end;
    update matches set status='finished', home_score=hs, away_score=as_ where external_id='p'||i;
  end loop;
end $$;

do $$
declare x record; uid uuid := (select id from profiles where username='tester');
begin
  -- pontos: acertou o resultado só no jogo 1 (V); no 5 (E) palpitou vitória e deu empate => 0
  assert (select points from predictions where user_id=uid and match_id=(select id from matches where external_id='p1'))=3, 'acerto de resultado vale 3';
  assert (select points from predictions where user_id=uid and match_id=(select id from matches where external_id='p2'))=0, 'erro vale 0';
  assert (select pontos from prediction_stats where user_id=uid)=3 and (select palpites from prediction_stats where user_id=uid)=6, 'prediction_stats';
  assert (select count(*) from notifications where type='prediction' and user_id=uid)=6, 'notificação de resultado do palpite';

  select * into x from palpite_frio where user_id=uid;
  assert x.jogos_vitoria=6 and x.jogos_outros=6, 'grupos do palpite: '||x.jogos_vitoria||'/'||x.jogos_outros;
  assert x.pts_vitoria=4 and x.pts_outros=13, 'pontos dos grupos';
  assert x.indice_palpite=-50, 'índice de palpite deveria ser -50, veio '||x.indice_palpite;
  assert x.amostra_ok_palpite, 'amostra do palpite';
  assert x.jogos_palpitados=6 and x.vitorias_palpitadas=1, 'otimismo: 6 palpites, 1 vitória';

  -- quem nunca palpitou não aparece no índice de palpite
  assert not exists (select 1 from palpite_frio where user_id=(select id from profiles where username='amigo')), 'sem palpite = sem índice';
end $$;

-- sem presença registrada, o total é só o palpite
do $$ declare t record; begin
  select * into t from pe_frio_total where user_id=(select id from profiles where username='tester');
  assert t.indice_presenca is null and t.indice_palpite=-50 and t.indice_total=-50 and t.componentes=1, 'total só com palpite';
end $$;

-- presença: viu 1,2,3,7,8,9 (67%) e não viu 4,5,6,10,11,12 (28%) => +39; total = média(+39, -50) = -5,5 => -6
insert into watch_logs (user_id, match_id, watched_where, is_import)
  select (select id from profiles where username='tester'), m.id, 'tv', true from matches m
  where m.external_id in ('p1','p2','p3','p7','p8','p9');
do $$ declare t record; begin
  select * into t from pe_frio_total where user_id=(select id from profiles where username='tester');
  assert t.indice_presenca=39, 'presença deveria ser +39, veio '||coalesce(t.indice_presenca::text,'null');
  assert t.indice_palpite=-50, 'palpite';
  assert t.indice_total=-6 and t.componentes=2, 'total deveria ser -6 (média arredondada p/ longe do zero), veio '||t.indice_total;
end $$;

-- ───────── trava e pontuação exata
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status)
  select 'ex',(select id from competitions limit 1),t1.id,t2.id,now()+interval '5 hours','scheduled' from teams t1,teams t2 where t1.slug='corinthians' and t2.slug='rival';
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status)
  select 'ini',(select id from competitions limit 1),t1.id,t2.id,now()-interval '1 minute','scheduled' from teams t1,teams t2 where t1.slug='corinthians' and t2.slug='rival';
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status)
  select 'live',(select id from competitions limit 1),t1.id,t2.id,now()+interval '1 hour','live' from teams t1,teams t2 where t1.slug='corinthians' and t2.slug='rival';

do $$
declare uid uuid := (select id from profiles where username='tester'); ex bigint := (select id from matches where external_id='ex');
begin
  -- palpite com placar: pick é derivado do placar, mesmo que o cliente mande outro
  insert into predictions (user_id, match_id, pick, home_goals, away_goals) values (uid, ex, 'away', 2, 1);
  assert (select pick from predictions where user_id=uid and match_id=ex)='home', 'pick derivado do placar';
  -- editar antes do jogo vale, e cliente não consegue forjar pontos
  update predictions set home_goals=0, away_goals=2, points=5 where user_id=uid and match_id=ex;
  assert (select pick from predictions where user_id=uid and match_id=ex)='away' and (select points from predictions where user_id=uid and match_id=ex) is null, 'edição e pontos protegidos';
  update predictions set home_goals=2, away_goals=1 where user_id=uid and match_id=ex;

  -- jogo que já passou do horário ou já começou
  begin insert into predictions (user_id, match_id, pick) values (uid,(select id from matches where external_id='ini'),'home'); raise exception 'falhou';
  exception when others then assert sqlerrm like 'palpites encerrados%', 'após o horário: '||sqlerrm; end;
  begin insert into predictions (user_id, match_id, pick) values (uid,(select id from matches where external_id='live'),'home'); raise exception 'falhou';
  exception when others then assert sqlerrm like 'palpites encerrados%', 'jogo ao vivo: '||sqlerrm; end;
  -- palpite sem resultado nenhum
  begin insert into predictions (user_id, match_id) values (uid, (select id from matches where external_id='ex')); raise exception 'falhou';
  exception when others then assert true; end;
  -- placar pela metade
  begin update predictions set home_goals=1, away_goals=null where user_id=uid and match_id=ex; raise exception 'falhou';
  exception when others then assert sqlerrm not like 'falhou', 'placar pela metade deve ser recusado'; end;

  -- jogo termina 2 x 1: placar exato = 5; correção posterior do placar repontua
  update matches set status='finished', home_score=2, away_score=1 where id=ex;
  assert (select points from predictions where user_id=uid and match_id=ex)=5, 'placar exato vale 5';
  update matches set home_score=3, away_score=0 where id=ex;
  assert (select points from predictions where user_id=uid and match_id=ex)=3, 'placar corrigido: só o resultado';
  -- depois do fim não dá mais para mexer
  begin update predictions set pick='draw' where user_id=uid and match_id=ex; raise exception 'falhou';
  exception when others then assert sqlerrm like 'palpites encerrados%', 'edição após o fim: '||sqlerrm; end;
  -- a correção de placar não gera uma segunda notificação
  assert (select count(*) from notifications where type='prediction' and match_id=ex)=1, 'notifica uma vez só';
end $$;

-- excluir a conta apaga os palpites (cascade) mesmo com jogos já terminados
delete from profiles where username='tester';
do $$ begin assert (select count(*) from predictions)=0, 'cascade dos palpites'; end $$;

rollback;
\echo 'TESTES DE PALPITES PASSARAM'
