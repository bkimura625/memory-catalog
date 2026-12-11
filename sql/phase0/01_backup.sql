-- Phase 0, step B: snapshot every table before the migration.
--
-- The copies go in a separate "backup" schema. The Data API only exposes the
-- "public" schema, so the copies can't be read with the publishable key.
-- (A backup table in "public" would be readable by anyone, because new tables
-- there are granted to the anon role by default.)
--
-- This protects against a migration mistake, not against losing the whole
-- project. Also download each table as CSV from the Table Editor and keep the
-- files somewhere outside GitHub.
--
-- Running this a second time fails with "relation already exists" instead of
-- overwriting the first backup. That is deliberate.

create schema if not exists backup;
revoke all on schema backup from public, anon, authenticated;

create table backup.topics_pre_auth         as table public.topics;
create table backup.decks_pre_auth          as table public.decks;
create table backup.facts_pre_auth          as table public.facts;
create table backup.map_progress_pre_auth   as table public.map_progress;
create table backup.custom_tags_pre_auth    as table public.custom_tags;
create table backup.daily_activity_pre_auth as table public.daily_activity;

-- Not strictly needed, since anon and authenticated can't use the backup schema
-- at all (the revoke above). But with row-level security on and no policies,
-- these tables stay closed even if someone later exposes the schema or grants
-- access by mistake. You can still read them in the SQL editor, because the
-- table owner isn't subject to row-level security.
alter table backup.topics_pre_auth         enable row level security;
alter table backup.decks_pre_auth          enable row level security;
alter table backup.facts_pre_auth          enable row level security;
alter table backup.map_progress_pre_auth   enable row level security;
alter table backup.custom_tags_pre_auth    enable row level security;
alter table backup.daily_activity_pre_auth enable row level security;

-- Check: the two columns should match on every line.
select 'topics' as tbl, (select count(*) from public.topics) as live, (select count(*) from backup.topics_pre_auth) as copied
union all select 'decks',          (select count(*) from public.decks),          (select count(*) from backup.decks_pre_auth)
union all select 'facts',          (select count(*) from public.facts),          (select count(*) from backup.facts_pre_auth)
union all select 'map_progress',   (select count(*) from public.map_progress),   (select count(*) from backup.map_progress_pre_auth)
union all select 'custom_tags',    (select count(*) from public.custom_tags),    (select count(*) from backup.custom_tags_pre_auth)
union all select 'daily_activity', (select count(*) from public.daily_activity), (select count(*) from backup.daily_activity_pre_auth);
