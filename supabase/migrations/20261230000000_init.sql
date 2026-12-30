-- Kala: cloud copy of each user's data. The device (localStorage) stays the working copy.
-- `json`, not `jsonb`: we never query inside, and json keeps key order, so the app can
-- compare cloud and local values as plain text.

create table public.daily_data (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  date date not null,
  data json not null,
  primary key (user_id, date)
);

create table public.user_data (
  user_id uuid primary key default auth.uid() references auth.users (id) on delete cascade,
  quran_progress json,
  quran_bookmarks json,
  quran_khatam json
);

alter table public.daily_data enable row level security;
alter table public.user_data enable row level security;

create policy "own rows" on public.daily_data for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "own row" on public.user_data for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

revoke all on public.daily_data, public.user_data from anon;
grant select, insert, update, delete on public.daily_data, public.user_data to authenticated;
