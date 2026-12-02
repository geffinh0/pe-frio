-- Pé-Frio · 0001 · schema (14 tabelas da spec + auth_identities e device_tokens)
create extension if not exists pgcrypto;

-- ───────── Futebol (vem da API, escrito só pela Edge Function com service_role)
create table teams (
  id bigint generated always as identity primary key,
  external_id text not null unique,
  name text not null,
  short_name text not null,
  crest_url text,
  slug text not null unique
);

create table competitions (
  id bigint generated always as identity primary key,
  external_id text not null unique,
  name text not null,
  season int not null,
  type text not null check (type in ('liga','copa','estadual'))
);

create table matches (
  id bigint generated always as identity primary key,
  external_id text not null unique,
  competition_id bigint not null references competitions(id),
  home_team_id bigint not null references teams(id),
  away_team_id bigint not null references teams(id),
  matchday int,                         -- rodada (liga)
  kickoff_at timestamptz not null,
  status text not null default 'scheduled' check (status in ('scheduled','live','finished','postponed')),
  finished_at timestamptz,             -- hora do apito final, preenchida ao virar 'finished'
  home_score int,                       -- tempo normal + prorrogação (pênaltis ficam de fora)
  away_score int,
  check (home_team_id <> away_team_id)
);
create index matches_comp_kickoff on matches (competition_id, kickoff_at);
create index matches_kickoff on matches (kickoff_at);

create table players (
  id bigint generated always as identity primary key,
  external_id text not null unique,
  name text not null,
  position text,
  photo_url text,
  team_id bigint references teams(id)
);

create table lineups (
  match_id bigint not null references matches(id) on delete cascade,
  player_id bigint not null references players(id),
  team_id bigint not null references teams(id),
  role text not null check (role in ('titular','reserva','tecnico')),
  minutes int,
  primary key (match_id, player_id)
);

-- ───────── Contas (login social: Google/Apple; a API valida o id_token e emite o JWT)
-- Sem Supabase Auth: cada identidade externa aponta para um perfil.
-- ───────── Diário
create table profiles (
  id uuid primary key default gen_random_uuid(),
  username text not null unique check (username ~ '^[a-z0-9_]{3,20}$'),
  display_name text,
  avatar_url text,
  bio text check (char_length(bio) <= 160),
  favorite_team_id bigint references teams(id),
  followers_count int not null default 0,
  following_count int not null default 0,
  logs_count int not null default 0,
  created_at timestamptz not null default now()
);

create table auth_identities (
  provider text not null check (provider in ('google','apple','dev')),
  subject text not null,
  user_id uuid not null references profiles(id) on delete cascade,
  email text,
  created_at timestamptz not null default now(),
  primary key (provider, subject)
);
create index auth_identities_user on auth_identities (user_id);

create table watch_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references profiles(id) on delete cascade,
  match_id bigint not null references matches(id),
  watched_where text not null check (watched_where in ('stadium','tv','streaming','bar','radio')),
  watched_how text not null default 'full' check (watched_how in ('full','half','highlights')),
  rating numeric(2,1) check (rating between 0.5 and 5 and (rating * 2) = round(rating * 2)),
  review text check (char_length(review) <= 500),
  is_late boolean not null default false,     -- calculado por trigger, cliente não controla
  is_import boolean not null default false,   -- importação do onboarding (retroativa)
  is_hidden boolean not null default false,   -- ocultado por moderação (após denúncia)
  likes_count int not null default 0,
  comments_count int not null default 0,
  created_at timestamptz not null default now(),
  unique (user_id, match_id)
);
create index watch_logs_feed on watch_logs (user_id, created_at desc);
create index watch_logs_match on watch_logs (match_id);
create index watch_logs_hot on watch_logs (created_at desc, likes_count desc) where review is not null;

create table player_ratings (
  user_id uuid not null references profiles(id) on delete cascade,
  match_id bigint not null references matches(id),
  player_id bigint not null references players(id),
  score numeric(3,1) not null check (score between 0 and 10),
  primary key (user_id, match_id, player_id)
);
create index player_ratings_match on player_ratings (match_id);

-- ───────── Social
create table follows (
  follower_id uuid not null references profiles(id) on delete cascade,
  followed_id uuid not null references profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, followed_id),
  check (follower_id <> followed_id)
);
create index follows_followed on follows (followed_id);

create table likes (
  user_id uuid not null references profiles(id) on delete cascade,
  watch_log_id uuid not null references watch_logs(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, watch_log_id)
);
create index likes_log on likes (watch_log_id);

create table comments (
  id uuid primary key default gen_random_uuid(),
  watch_log_id uuid not null references watch_logs(id) on delete cascade,
  user_id uuid not null references profiles(id) on delete cascade,
  parent_id uuid references comments(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 300),
  is_hidden boolean not null default false,
  created_at timestamptz not null default now()
);
create index comments_log on comments (watch_log_id, created_at);

create table notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references profiles(id) on delete cascade,
  actor_id uuid references profiles(id) on delete cascade,
  type text not null check (type in ('follow','like','comment','mention','final_whistle')),
  watch_log_id uuid references watch_logs(id) on delete cascade,
  match_id bigint references matches(id) on delete cascade,
  read_at timestamptz,
  pushed_at timestamptz,                       -- quando o worker mandou o push (FCM)
  created_at timestamptz not null default now()
);
create index notifications_user on notifications (user_id, created_at desc);

create table blocks (
  blocker_id uuid not null references profiles(id) on delete cascade,
  blocked_id uuid not null references profiles(id) on delete cascade,
  muted_only boolean not null default false,   -- true = silenciar (não aparece no feed, mas pode interagir)
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references profiles(id) on delete cascade,
  target_type text not null check (target_type in ('watch_log','comment','profile')),
  target_id text not null,
  reason text not null check (char_length(reason) <= 300),
  status text not null default 'open' check (status in ('open','reviewed','dismissed')),
  created_at timestamptz not null default now()
);

-- Tokens de push (FCM). Complementa as 14 tabelas da spec.
create table device_tokens (
  token text primary key,
  user_id uuid not null references profiles(id) on delete cascade,
  platform text not null check (platform in ('android','ios')),
  updated_at timestamptz not null default now()
);
create index device_tokens_user on device_tokens (user_id);
