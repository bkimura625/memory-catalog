-- Phase 0, step D: remove anonymous access. Run only after the signed-in app
-- works on both your laptop and the iPhone Home Screen app.
--
-- After this, the publishable key alone can't read or write anything, and the
-- sync code no longer means anything. Nothing is deleted: this only removes
-- policies and permissions. 04_rollback_lockdown.sql puts them back.
--
-- BEFORE RUNNING: replace the same two placeholders as in step C.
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
-- 1. Give an owner to rows the old app wrote since step C.
--    (Rows inserted by the old app got user_id = null, because it isn't signed in.)
-- ---------------------------------------------------------------------------
update public.topics       x set user_id = p.uid from params p where x.sync_id = p.code and x.user_id is null;
update public.decks        x set user_id = p.uid from params p where x.sync_id = p.code and x.user_id is null;
update public.facts        x set user_id = p.uid from params p where x.sync_id = p.code and x.user_id is null;
update public.map_progress x set user_id = p.uid from params p where x.sync_id = p.code and x.user_id is null;

-- For tags and daily totals, the new app may already have written the same tag
-- or the same day under your user id. Those old rows are skipped, not merged,
-- and the final check counts them.
update public.custom_tags x set user_id = p.uid from params p
 where x.sync_id = p.code and x.user_id is null
   and not exists (select 1 from public.custom_tags y
                    where y.user_id = p.uid and y.kind = x.kind and y.value = x.value);
update public.daily_activity x set user_id = p.uid from params p
 where x.sync_id = p.code and x.user_id is null
   and not exists (select 1 from public.daily_activity y
                    where y.user_id = p.uid and y.day = x.day);


-- ---------------------------------------------------------------------------
-- 2. Remove the open policies. Row-level security stays on, so with no policy
--    for anon, anon matches no rows.
-- ---------------------------------------------------------------------------
drop policy "anon read/write"       on public.topics;
drop policy "anon read/write"       on public.decks;
drop policy "anon read/write"       on public.facts;
drop policy "anon read/write"       on public.map_progress;
drop policy "anon read/write"       on public.custom_tags;
drop policy "daily_activity insert" on public.daily_activity;
drop policy "daily_activity read"   on public.daily_activity;
drop policy "daily_activity update" on public.daily_activity;


-- ---------------------------------------------------------------------------
-- 3. Remove permissions. With no policy, anon would already see nothing;
--    removing the grants as well makes requests fail loudly (an error instead
--    of an empty list), which is easier to notice.
-- ---------------------------------------------------------------------------
revoke all on public.topics, public.decks, public.facts, public.map_progress,
              public.custom_tags, public.daily_activity, public.facts_with_topic
  from anon;

-- TRUNCATE, REFERENCES and TRIGGER are Supabase defaults that the app never
-- uses. The Data API can't truncate, but TRUNCATE ignores row-level security,
-- so there is no reason to leave it granted.
revoke truncate, references, trigger
  on public.topics, public.decks, public.facts, public.map_progress,
     public.custom_tags, public.daily_activity, public.facts_with_topic
  from authenticated;

-- The old streak function takes a sync code. The new app uses increment_activity_v2.
revoke execute on function public.increment_activity(text, date, integer, integer)
  from public, anon, authenticated;

commit;


-- Check: still_unowned should be 0 on every line. A non-zero number in
-- custom_tags or daily_activity means rows were skipped in step 1 (the same
-- tag or day already existed under your user id). They are still in the table.
select 'topics' as tbl, count(*) filter (where x.user_id is null) as still_unowned from public.topics x, params p where x.sync_id = p.code
union all select 'decks',          count(*) filter (where x.user_id is null) from public.decks x, params p          where x.sync_id = p.code
union all select 'facts',          count(*) filter (where x.user_id is null) from public.facts x, params p          where x.sync_id = p.code
union all select 'map_progress',   count(*) filter (where x.user_id is null) from public.map_progress x, params p   where x.sync_id = p.code
union all select 'custom_tags',    count(*) filter (where x.user_id is null) from public.custom_tags x, params p    where x.sync_id = p.code
union all select 'daily_activity', count(*) filter (where x.user_id is null) from public.daily_activity x, params p where x.sync_id = p.code;
