-- Phase 0: undo step D (03_lockdown.sql) if the signed-in app misbehaves.
--
-- Puts back anonymous access so the old sync-code app works again. The open
-- policies are recreated for anon only (originally they applied to "public",
-- which also included signed-in users). That is all the old app needs.
--
-- Rows keep their user_id, and the signed-in policies stay in place, so you
-- can run 03_lockdown.sql again later without redoing step C.
--
-- There is no rollback for step C: it only adds things, and the old app keeps
-- working after it.

begin;

create policy "anon read/write" on public.topics       for all to anon using (true) with check (true);
create policy "anon read/write" on public.decks        for all to anon using (true) with check (true);
create policy "anon read/write" on public.facts        for all to anon using (true) with check (true);
create policy "anon read/write" on public.map_progress for all to anon using (true) with check (true);
create policy "anon read/write" on public.custom_tags  for all to anon using (true) with check (true);
create policy "daily_activity insert" on public.daily_activity for insert to anon with check (true);
create policy "daily_activity read"   on public.daily_activity for select to anon using (true);
create policy "daily_activity update" on public.daily_activity for update to anon using (true) with check (true);

grant select, insert, update, delete
  on public.topics, public.decks, public.facts, public.map_progress, public.custom_tags
  to anon;
grant select, insert, update on public.daily_activity to anon;

grant execute on function public.increment_activity(text, date, integer, integer) to anon;

commit;
