-- Cineva cloud-synced user data tables (bookmarks, watch history, AI chats, search history).
-- Run this file in Supabase Dashboard -> SQL Editor.

-- 1. Bookmarks (My List)
create table if not exists public.bookmarks (
  user_id uuid not null references auth.users (id) on delete cascade,
  item_id text not null,
  title text not null,
  poster_img text not null default '',
  type text not null default 'movie',
  created_at timestamptz not null default now(),
  primary key (user_id, item_id)
);

alter table public.bookmarks enable row level security;

drop policy if exists "Users can view own bookmarks" on public.bookmarks;
create policy "Users can view own bookmarks"
  on public.bookmarks
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can insert own bookmarks" on public.bookmarks;
create policy "Users can insert own bookmarks"
  on public.bookmarks
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can update own bookmarks" on public.bookmarks;
create policy "Users can update own bookmarks"
  on public.bookmarks
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can delete own bookmarks" on public.bookmarks;
create policy "Users can delete own bookmarks"
  on public.bookmarks
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

grant select, insert, update, delete on table public.bookmarks to authenticated;
revoke all on table public.bookmarks from anon;

-- 2. Watch History (Continue Watching & History tab)
create table if not exists public.watch_history (
  user_id uuid not null references auth.users (id) on delete cascade,
  item_id text not null,
  title text not null,
  poster_img text not null default '',
  type text not null default 'movie',
  season integer not null default 0,
  episode integer not null default 0,
  watched_at bigint not null,
  primary key (user_id, item_id)
);

alter table public.watch_history enable row level security;

drop policy if exists "Users can view own watch history" on public.watch_history;
create policy "Users can view own watch history"
  on public.watch_history
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can insert own watch history" on public.watch_history;
create policy "Users can insert own watch history"
  on public.watch_history
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can update own watch history" on public.watch_history;
create policy "Users can update own watch history"
  on public.watch_history
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can delete own watch history" on public.watch_history;
create policy "Users can delete own watch history"
  on public.watch_history
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

grant select, insert, update, delete on table public.watch_history to authenticated;
revoke all on table public.watch_history from anon;

-- 3. Cineva AI Chat Conversations
create table if not exists public.chat_conversations (
  user_id uuid not null references auth.users (id) on delete cascade,
  id text not null,
  title text not null default 'New Chat',
  messages jsonb not null default '[]'::jsonb,
  created_at bigint not null,
  updated_at bigint not null,
  primary key (user_id, id)
);

alter table public.chat_conversations enable row level security;

drop policy if exists "Users can view own chats" on public.chat_conversations;
create policy "Users can view own chats"
  on public.chat_conversations
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can insert own chats" on public.chat_conversations;
create policy "Users can insert own chats"
  on public.chat_conversations
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can update own chats" on public.chat_conversations;
create policy "Users can update own chats"
  on public.chat_conversations
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can delete own chats" on public.chat_conversations;
create policy "Users can delete own chats"
  on public.chat_conversations
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

grant select, insert, update, delete on table public.chat_conversations to authenticated;
revoke all on table public.chat_conversations from anon;

-- 4. Search History
create table if not exists public.search_history (
  user_id uuid not null references auth.users (id) on delete cascade,
  query text not null,
  searched_at bigint not null,
  primary key (user_id, query)
);

alter table public.search_history enable row level security;

drop policy if exists "Users can view own search history" on public.search_history;
create policy "Users can view own search history"
  on public.search_history
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can insert own search history" on public.search_history;
create policy "Users can insert own search history"
  on public.search_history
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can update own search history" on public.search_history;
create policy "Users can update own search history"
  on public.search_history
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can delete own search history" on public.search_history;
create policy "Users can delete own search history"
  on public.search_history
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

grant select, insert, update, delete on table public.search_history to authenticated;
revoke all on table public.search_history from anon;
