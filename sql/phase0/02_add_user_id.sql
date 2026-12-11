-- Phase 0, step C: give every row an owner (user_id). Additive only.
--
-- After this runs, the current app (sync code + publishable key) keeps working
-- exactly as before, and the new signed-in app can work alongside it.
-- Nothing is deleted, and no existing column, key or constraint is changed
-- except for the three changes listed under "Changes to existing objects".
--
-- BEFORE RUNNING: in the SQL editor (not in this file), replace the two
-- placeholders below. Don't commit the filled-in values.
--   * Your user UUID: Authentication -> Users -> your user -> User UID.
--   * The first 8 characters of your sync code (shown in step A's results).
--     The script finds the full code itself and stops if the prefix matches
--     anything other than exactly one code.
--
-- The whole script is one transaction: if any statement fails, nothing changes.

begin;

drop table if exists params;
create temp table params as
  select 'PASTE-YOUR-USER-UUID'::uuid as uid,
         'PASTE-8-CHAR-PREFIX'::text  as code_prefix,
         null::text                   as code;

update params set code = (select min(sync_id) from public.topics where sync_id like params.code_prefix || '%');

do $$
declare n int;
begin
  select count(distinct t.sync_id) into n
    from public.topics t, params p
   where t.sync_id like p.code_prefix || '%';
  if n <> 1 then
    raise exception 'Expected exactly one sync code starting with that prefix, found %. Nothing changed.', n;
  end if;
  if not exists (select 1 from auth.users u join params p on u.id = p.uid) then
    raise exception 'No user with that UUID in Authentication -> Users. Nothing changed.';
  end if;
end $$;


-- ---------------------------------------------------------------------------
-- 1. Add user_id to every table and fill it in for your rows.
--
-- default auth.uid(): when a signed-in user inserts a row, the database fills
--   in their id itself. The app doesn't send it, and with the policies below
--   it couldn't send someone else's id anyway.
-- references auth.users(id), with no "on delete cascade": deleting your login
--   can't silently delete your cards. Postgres refuses instead.
-- Rows under other sync codes (the sample set) get no owner, which makes them
--   invisible to every signed-in user. They stay in the table.
-- ---------------------------------------------------------------------------

alter table public.topics         add column user_id uuid default auth.uid() references auth.users(id);
alter table public.decks          add column user_id uuid default auth.uid() references auth.users(id);
alter table public.facts          add column user_id uuid default auth.uid() references auth.users(id);
alter table public.map_progress   add column user_id uuid default auth.uid() references auth.users(id);
alter table public.custom_tags    add column user_id uuid default auth.uid() references auth.users(id);
alter table public.daily_activity add column user_id uuid default auth.uid() references auth.users(id);

update public.topics         x set user_id = p.uid from params p where x.sync_id = p.code and x.user_id is null;
update public.decks          x set user_id = p.uid from params p where x.sync_id = p.code and x.user_id is null;
update public.facts          x set user_id = p.uid from params p where x.sync_id = p.code and x.user_id is null;
update public.map_progress   x set user_id = p.uid from params p where x.sync_id = p.code and x.user_id is null;
update public.custom_tags    x set user_id = p.uid from params p where x.sync_id = p.code and x.user_id is null;
update public.daily_activity x set user_id = p.uid from params p where x.sync_id = p.code and x.user_id is null;

-- Every policy check and every app query filters on user_id, so index it.
-- custom_tags and daily_activity get their index from the unique constraints below.
create index topics_user_id_idx       on public.topics (user_id);
create index decks_user_id_idx        on public.decks (user_id);
create index facts_user_id_idx        on public.facts (user_id);
create index map_progress_user_id_idx on public.map_progress (user_id);

-- The app upserts tags and daily totals "per user" instead of "per sync code".
alter table public.custom_tags    add constraint custom_tags_user_kind_value_key unique (user_id, kind, value);
alter table public.daily_activity add constraint daily_activity_user_day_key     unique (user_id, day);


-- ---------------------------------------------------------------------------
-- 2. Changes to existing objects (all compatible with the current app).
-- ---------------------------------------------------------------------------

-- 2a. sync_id is NOT NULL everywhere, and part of the primary key of
--     custom_tags and daily_activity, so it can't simply become empty.
--     The new app stops sending it, and the database fills it with the
--     user's id as text. It becomes a leftover column, to be dropped in a
--     later cleanup once the primary keys move to user_id.
alter table public.topics         alter column sync_id set default auth.uid()::text;
alter table public.decks          alter column sync_id set default auth.uid()::text;
alter table public.facts          alter column sync_id set default auth.uid()::text;
alter table public.map_progress   alter column sync_id set default auth.uid()::text;
alter table public.custom_tags    alter column sync_id set default auth.uid()::text;
alter table public.daily_activity alter column sync_id set default auth.uid()::text;

-- 2b. The open policies apply to role "public", which includes signed-in users.
--     Narrow them to anon so the current app keeps working, while signed-in
--     users see only their own rows from now on.
alter policy "anon read/write"       on public.topics         to anon;
alter policy "anon read/write"       on public.decks          to anon;
alter policy "anon read/write"       on public.facts          to anon;
alter policy "anon read/write"       on public.map_progress   to anon;
alter policy "anon read/write"       on public.custom_tags    to anon;
alter policy "daily_activity insert" on public.daily_activity to anon;
alter policy "daily_activity read"   on public.daily_activity to anon;
alter policy "daily_activity update" on public.daily_activity to anon;

-- 2c. The view runs with its owner's rights by default, which skips row-level
--     security. No API role can read it today, but if it is ever granted it
--     should respect each user's rows. Your own queries in the SQL editor are
--     unaffected.
alter view public.facts_with_topic set (security_invoker = true);


-- ---------------------------------------------------------------------------
-- 3. Access for signed-in users.
-- ---------------------------------------------------------------------------

-- A signed-in user can read and write only rows where user_id is their id.
-- "using" filters what they can see, update or delete; "with check" stops them
-- writing a row with someone else's id. (select auth.uid()) runs once per
-- query instead of once per row.
create policy "own rows" on public.topics for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "own rows" on public.decks for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "own rows" on public.facts for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "own rows" on public.map_progress for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "own rows" on public.custom_tags for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "own rows" on public.daily_activity for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- Policies decide which rows; grants decide which operations. Today the
-- authenticated role has no select/insert/update/delete on these five tables.
grant select, insert, update, delete
  on public.topics, public.decks, public.facts, public.map_progress, public.custom_tags
  to authenticated;
-- daily_activity: authenticated already has select, insert, update.
-- No delete, the same as today.

-- Streak saving for signed-in users. Same logic as increment_activity, but the
-- user comes from the login instead of a parameter, and conflicts are matched
-- per user. "security invoker" means row-level security applies inside it.
create function public.increment_activity_v2(p_day date, p_cards integer, p_xp integer)
returns void
language sql
security invoker
set search_path = ''
as $$
  insert into public.daily_activity (user_id, day, cards_tested, xp, updated_at)
  values (auth.uid(), p_day, greatest(p_cards, 0), greatest(p_xp, 0), now())
  on conflict (user_id, day) do update
    set cards_tested = public.daily_activity.cards_tested + excluded.cards_tested,
        xp           = public.daily_activity.xp + excluded.xp,
        updated_at   = now();
$$;
-- New functions are executable by everyone (PUBLIC) by default.
revoke execute on function public.increment_activity_v2(date, integer, integer) from public, anon;
grant  execute on function public.increment_activity_v2(date, integer, integer) to authenticated;

commit;


-- Check: on every line, under_code and owned should be equal.
-- (unowned_other_codes is the sample set and stays as it is.)
select 'topics' as tbl,
       count(*) filter (where x.sync_id = p.code) as under_code,
       count(*) filter (where x.user_id = p.uid)  as owned,
       count(*) filter (where x.user_id is null)  as unowned_other_codes
  from public.topics x, params p
union all select 'decks', count(*) filter (where x.sync_id = p.code), count(*) filter (where x.user_id = p.uid), count(*) filter (where x.user_id is null) from public.decks x, params p
union all select 'facts', count(*) filter (where x.sync_id = p.code), count(*) filter (where x.user_id = p.uid), count(*) filter (where x.user_id is null) from public.facts x, params p
union all select 'map_progress', count(*) filter (where x.sync_id = p.code), count(*) filter (where x.user_id = p.uid), count(*) filter (where x.user_id is null) from public.map_progress x, params p
union all select 'custom_tags', count(*) filter (where x.sync_id = p.code), count(*) filter (where x.user_id = p.uid), count(*) filter (where x.user_id is null) from public.custom_tags x, params p
union all select 'daily_activity', count(*) filter (where x.sync_id = p.code), count(*) filter (where x.user_id = p.uid), count(*) filter (where x.user_id is null) from public.daily_activity x, params p;
