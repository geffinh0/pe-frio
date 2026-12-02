\set ON_ERROR_STOP on
begin;
insert into teams (external_id,name,short_name,slug) values ('t1','Corinthians','COR','corinthians'),('t2','Rival','RIV','rival');
insert into competitions (external_id,name,season,type) values ('c1','Série A',2026,'liga');
insert into profiles (id, username, favorite_team_id) select gen_random_uuid(),'tester',id from teams where slug='corinthians';
insert into profiles (username) values ('amigo');

-- 38 jogos do Corinthians: 16 vistos (5V 4E 7D), 22 não vistos (11V 6E 5D)
do $$
declare i int; res text[]; r text; mid bigint; uid uuid; tid bigint; rid bigint; cid bigint; hs int; as_ int; seen boolean; k int := 0;
begin
  select id into uid from profiles where username='tester';
  select id into tid from teams where slug='corinthians';
  select id into rid from teams where slug='rival';
  select id into cid from competitions limit 1;
  res := array_cat(array_cat(array_fill('V'::text, array[5]), array_fill('E'::text, array[4])), array_fill('D'::text, array[7]));
  res := res || array_cat(array_cat(array_fill('V'::text, array[11]), array_fill('E'::text, array[6])), array_fill('D'::text, array[5]));
  for i in 1..38 loop
    r := res[i];
    hs := case r when 'V' then 2 when 'E' then 1 else 0 end;
    as_ := case r when 'V' then 0 when 'E' then 1 else 2 end;
    -- alterna mandante/visitante para testar os dois lados
    if i % 2 = 0 then
      insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,home_score,away_score)
        values ('m'||i,cid,tid,rid,now()-interval '60 days'+i*interval '1 hour','finished',hs,as_) returning id into mid;
    else
      insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status,home_score,away_score)
        values ('m'||i,cid,rid,tid,now()-interval '60 days'+i*interval '1 hour','finished',as_,hs) returning id into mid;
    end if;
    if i <= 16 then
      -- finished_at antigo => seria tardio; is_import=true (conta nos primeiros 7 dias)
      insert into watch_logs (user_id,match_id,watched_where,is_import) values (uid,mid,'tv',true);
    end if;
  end loop;
end $$;

do $$ declare x record; begin
  select * into x from pe_frio where user_id=(select id from profiles where username='tester');
  assert x.jogos_viu=16 and x.jogos_nao_viu=22, 'contagem de jogos';
  assert x.pts_viu=19 and x.pts_nao_viu=39, 'pontos';
  assert x.indice=-19, 'índice da spec deveria ser -19, veio '||x.indice;
  assert x.amostra_ok, 'amostra ok';
  assert pe_frio_verdict(x.indice)='Pé-frio confirmado', 'veredito';
  assert x.indice_ranking=-19, 'import não é tardio, ranking igual';
end $$;

-- apito final dos jogos antigos (o trigger só preenche finished_at na transição para 'finished')
update matches set finished_at = kickoff_at + interval '2 hours' where external_id like 'm%';

-- anti-trapaça: jogo futuro
insert into matches (external_id,competition_id,home_team_id,away_team_id,kickoff_at,status)
  select 'fut',(select id from competitions limit 1),t1.id,t2.id,now()+interval '1 day','scheduled' from teams t1, teams t2 where t1.slug='corinthians' and t2.slug='rival';
do $$ begin
  begin
    insert into watch_logs (user_id,match_id,watched_where) values ((select id from profiles where username='tester'),(select id from matches where external_id='fut'),'tv');
    raise exception 'deveria ter falhado';
  exception when others then
    assert sqlerrm like 'só dá para registrar%', 'msg: '||sqlerrm;
  end;
end $$;

-- registro tardio: usuário "amigo" (conta antiga) registra jogo terminado há 60 dias
update profiles set created_at = now()-interval '30 days' where username='amigo';
insert into watch_logs (user_id,match_id,watched_where,is_import)
  values ((select id from profiles where username='amigo'),(select id from matches where external_id='m1'),'tv',true);
do $$ begin
  assert (select is_late from watch_logs w join profiles p on p.id=w.user_id where p.username='amigo'), 'deveria ser tardio e import ignorado';
  assert (select not is_import from watch_logs w join profiles p on p.id=w.user_id where p.username='amigo'), 'import deveria ser rejeitado em conta antiga';
end $$;

-- contadores e notificações
insert into follows select a.id,b.id from profiles a, profiles b where a.username='amigo' and b.username='tester';
do $$ begin
  assert (select followers_count from profiles where username='tester')=1, 'followers_count';
  assert (select following_count from profiles where username='amigo')=1, 'following_count';
  assert (select count(*) from notifications where type='follow')=1, 'notif follow';
end $$;
insert into likes select p.id, w.id from profiles p, watch_logs w where p.username='amigo' and w.user_id=(select id from profiles where username='tester') limit 1;
do $$ begin assert (select sum(likes_count) from watch_logs)=1, 'likes_count'; end $$;

-- comentário + resposta de 1 nível + menção
insert into comments (watch_log_id,user_id,body)
  select w.id,(select id from profiles where username='amigo'),'boa @tester' from watch_logs w where w.user_id=(select id from profiles where username='tester') limit 1;
do $$ begin
  assert (select count(*) from notifications where type='mention')=1, 'menção';
  begin
    insert into comments (watch_log_id,user_id,parent_id,body)
      select c.watch_log_id,c.user_id,c.id,'r1' from comments c limit 1;
    insert into comments (watch_log_id,user_id,parent_id,body)
      select c.watch_log_id,c.user_id,c.id,'r2' from comments c where parent_id is not null limit 1;
    raise exception 'resposta de 2º nível deveria falhar';
  exception when others then assert sqlerrm like 'resposta inválida%', sqlerrm; end;
end $$;

-- apito final notifica quem torce pelo time
update matches set status='live', home_score=null, away_score=null where external_id='fut';
update matches set status='finished', home_score=1, away_score=0 where external_id='fut';
do $$ begin
  assert (select count(*) from notifications n join matches m on m.id=n.match_id where n.type='final_whistle' and m.external_id='fut')=1, 'apito final';
  assert (select finished_at is not null from matches where external_id='fut'), 'finished_at';
end $$;

-- cliente não consegue forjar contadores nem is_late via UPDATE direto
update watch_logs set likes_count = 999, is_late = true where user_id=(select id from profiles where username='tester');
do $$ begin
  assert (select sum(likes_count) from watch_logs)=1, 'cliente forjou likes_count';
  assert not (select bool_or(is_late) from watch_logs where user_id=(select id from profiles where username='tester')), 'cliente forjou is_late';
end $$;

select refresh_match_stats();
rollback;
\echo 'TODOS OS TESTES DE BANCO PASSARAM'
