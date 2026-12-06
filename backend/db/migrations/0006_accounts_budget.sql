-- Pé-Frio · 0006 · contas sem SMTP, suspensão, orçamento da API de futebol e "ao vivo" pelo relógio

-- ───────── Recuperação de senha SEM e-mail: código de recuperação mostrado uma única vez
alter table auth_identities add column recovery_hash text;

-- ───────── Gestão de usuários (suspender) e encerramento de sessões
alter table profiles add column banned_at timestamptz;
alter table profiles add column banned_reason text;
alter table profiles add column tokens_valid_after timestamptz;   -- tokens emitidos antes disso deixam de valer

-- ───────── Contabilidade das chamadas à API externa (limite diário e visibilidade)
create table api_calls (
  day date not null,
  provider text not null,
  calls int not null default 0,
  last_call_at timestamptz,
  primary key (day, provider)
);

-- estado do agendador (última sincronização, pausa após erro 429 etc.)
create table sync_state (
  key text primary key,
  value text,
  updated_at timestamptz not null default now()
);

-- ───────── Status "efetivo": sem consultar API ao vivo, o app sabe que o jogo começou pelo relógio.
--  agendado e já passou do horário  => 'live' por até 3h; depois disso => 'finished' (placar chega no próximo sync)
create function effective_status(s text, kickoff timestamptz) returns text language sql stable as $$
  select case
    when s = 'scheduled' and kickoff <= now() then
      case when kickoff > now() - interval '3 hours' then 'live' else 'finished' end
    else s end $$;

-- Registrar um jogo vale assim que ele começa pelo relógio, mesmo que a API ainda diga "agendado".
create or replace function trg_watch_logs_guard() returns trigger language plpgsql as $$
declare m matches%rowtype; created timestamptz;
begin
  if tg_op = 'UPDATE' then
    if new.user_id <> old.user_id or new.match_id <> old.match_id then
      raise exception 'user_id e match_id não podem mudar';
    end if;
    new.is_late := old.is_late;
    new.is_import := old.is_import;
    new.created_at := old.created_at;
    if pg_trigger_depth() = 1 then
      new.likes_count := old.likes_count;
      new.comments_count := old.comments_count;
    end if;
    return new;
  end if;

  select * into m from matches where id = new.match_id;
  if not found then raise exception 'partida inexistente'; end if;
  if effective_status(m.status, m.kickoff_at) not in ('live','finished') then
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
