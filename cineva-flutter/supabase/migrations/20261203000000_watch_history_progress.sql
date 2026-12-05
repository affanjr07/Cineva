-- Optional columns for watch progress timestamp resume and watched episode badges.
-- Safe to run multiple times; Cineva also stays backward-compatible if not yet applied.

alter table public.watch_history
  add column if not exists position_seconds integer not null default 0,
  add column if not exists duration_seconds integer not null default 0,
  add column if not exists watched_episodes text[] not null default '{}'::text[];
