-- Pé-Frio · 0002 · regras de negócio no banco (triggers)
-- Sem Supabase/RLS: a autorização de leitura/escrita fica na API; o que protege a
-- integridade dos dados (anti-trapaça, contadores) fica aqui, valendo para qualquer cliente.

-- ───────── Contadores
create function trg_follows_counts() returns trigger language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    update profiles set followers_count = followers_count + 1 where id = new.followed_id;
    update profiles set following_count = following_count + 1 where id = new.follower_id;
    insert into notifications (user_id, actor_id, type) values (new.followed_id, new.follower_id, 'follow');
  else
    update profiles set followers_count = greatest(followers_count - 1, 0) where id = old.followed_id;
    update profiles set following_count = greatest(following_count - 1, 0) where id = old.follower_id;
  end if;
  return null;
end $$;
create trigger follows_counts after insert or delete on follows for each row execute function trg_follows_counts();

create function trg_likes_counts() returns trigger language plpgsql as $$
declare owner uuid;
begin
  if tg_op = 'INSERT' then
    update watch_logs set likes_count = likes_count + 1 where id = new.watch_log_id returning user_id into owner;
    if owner <> new.user_id then
      insert into notifications (user_id, actor_id, type, watch_log_id) values (owner, new.user_id, 'like', new.watch_log_id);
    end if;
  else
    update watch_logs set likes_count = greatest(likes_count - 1, 0) where id = old.watch_log_id;
  end if;
  return null;
end $$;
create trigger likes_counts after insert or delete on likes for each row execute function trg_likes_counts();

create function trg_comments_counts() returns trigger language plpgsql as $$
declare owner uuid; parent_author uuid;
begin
  if tg_op = 'INSERT' then
    -- respostas em um nível só
    if new.parent_id is not null then
      select user_id into parent_author from comments where id = new.parent_id and parent_id is null and watch_log_id = new.watch_log_id;
      if not found then raise exception 'resposta inválida: o comentário pai precisa ser de primeiro nível no mesmo registro'; end if;
    end if;
    update watch_logs set comments_count = comments_count + 1 where id = new.watch_log_id returning user_id into owner;
    if owner <> new.user_id then
      insert into notifications (user_id, actor_id, type, watch_log_id) values (owner, new.user_id, 'comment', new.watch_log_id);
    end if;
    if parent_author is not null and parent_author <> new.user_id and parent_author <> owner then
      insert into notifications (user_id, actor_id, type, watch_log_id) values (parent_author, new.user_id, 'comment', new.watch_log_id);
    end if;
  else
    update watch_logs set comments_count = greatest(comments_count - 1, 0) where id = old.watch_log_id;
  end if;
  return null;
end $$;
create trigger comments_counts after insert or delete on comments for each row execute function trg_comments_counts();

-- ───────── Menções (@usuario) em resenhas e comentários
create function notify_mentions(_text text, _actor uuid, _log uuid) returns void language plpgsql as $$
begin
  insert into notifications (user_id, actor_id, type, watch_log_id)
  select distinct p.id, _actor, 'mention', _log
  from regexp_matches(coalesce(_text, ''), '@([a-z0-9_]{3,20})', 'g') m
  join profiles p on p.username = m[1]
  where p.id <> _actor
    and not exists (select 1 from blocks b where b.blocker_id = p.id and b.blocked_id = _actor);
end $$;

create function trg_comment_mentions() returns trigger language plpgsql as $$
begin perform notify_mentions(new.body, new.user_id, new.watch_log_id); return null; end $$;
create trigger comment_mentions after insert on comments for each row execute function trg_comment_mentions();

-- ───────── Registro (watch_logs): anti-trapaça
-- 1) só jogo 'live' ou 'finished'; 2) registro >48h após o apito é "tardio";
-- 3) is_late/is_import/user_id/match_id são controlados aqui, não pelo cliente;
-- 4) is_import (onboarding) só vale nos primeiros 7 dias da conta.
create function trg_watch_logs_guard() returns trigger language plpgsql as $$
declare m matches%rowtype; created timestamptz;
begin
  if tg_op = 'UPDATE' then
    if new.user_id <> old.user_id or new.match_id <> old.match_id then
      raise exception 'user_id e match_id não podem mudar';
    end if;
    new.is_late := old.is_late;
    new.is_import := old.is_import;
    new.created_at := old.created_at;
    -- contadores só mudam pelos triggers de curtida/comentário (profundidade > 1);
    -- um UPDATE direto do cliente não consegue alterá-los
    if pg_trigger_depth() = 1 then
      new.likes_count := old.likes_count;
      new.comments_count := old.comments_count;
    end if;
    return new;
  end if;

  select * into m from matches where id = new.match_id;
  if not found then raise exception 'partida inexistente'; end if;
  if m.status not in ('live','finished') then
    raise exception 'só dá para registrar jogo que já começou (status atual: %)', m.status;
  end if;

  if new.is_import then
    select created_at into created from profiles where id = new.user_id;
    if created < now() - interval '7 days' then new.is_import := false; end if;
  end if;

  new.is_late := false;
  if not new.is_import and m.status = 'finished' then
    if now() > coalesce(m.finished_at, m.kickoff_at + interval '3 hours') + interval '48 hours' then
      new.is_late := true;
    end if;
  end if;
  new.likes_count := 0;
  new.comments_count := 0;
  return new;
end $$;
create trigger watch_logs_guard before insert or update on watch_logs for each row execute function trg_watch_logs_guard();

create function trg_watch_logs_after() returns trigger language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    update profiles set logs_count = logs_count + 1 where id = new.user_id;
    if not new.is_import then perform notify_mentions(new.review, new.user_id, new.id); end if;
  else
    update profiles set logs_count = greatest(logs_count - 1, 0) where id = old.user_id;
  end if;
  return null;
end $$;
create trigger watch_logs_after after insert or delete on watch_logs for each row execute function trg_watch_logs_after();

-- nota de jogador só em partida que o usuário registrou, e só de quem jogou
create function trg_player_ratings_guard() returns trigger language plpgsql as $$
begin
  if not exists (select 1 from watch_logs where user_id = new.user_id and match_id = new.match_id) then
    raise exception 'registre o jogo antes de avaliar os jogadores';
  end if;
  if not exists (select 1 from lineups where match_id = new.match_id and player_id = new.player_id) then
    raise exception 'jogador não consta na escalação desta partida';
  end if;
  return new;
end $$;
create trigger player_ratings_guard before insert or update on player_ratings for each row execute function trg_player_ratings_guard();

-- ───────── Partida terminou: grava a hora do apito e agenda o "apito final"
create function trg_matches_status() returns trigger language plpgsql as $$
begin
  if new.status = 'finished' and (tg_op = 'INSERT' or old.status <> 'finished') then
    new.finished_at := coalesce(new.finished_at, now());
  end if;
  return new;
end $$;
create trigger matches_status before insert or update on matches for each row execute function trg_matches_status();

create function trg_matches_final_whistle() returns trigger language plpgsql as $$
begin
  if new.status = 'finished' and (tg_op = 'INSERT' or old.status <> 'finished') then
    insert into notifications (user_id, type, match_id)
    select p.id, 'final_whistle', new.id
    from profiles p
    where p.favorite_team_id in (new.home_team_id, new.away_team_id);
  end if;
  return null;
end $$;
create trigger matches_final_whistle after insert or update on matches for each row execute function trg_matches_final_whistle();
