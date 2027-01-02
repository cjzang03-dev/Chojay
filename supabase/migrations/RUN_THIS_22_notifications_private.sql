-- RUN_THIS_22: make sure nobody can see or change anyone else's notifications.
-- Paste the whole file into Supabase → SQL Editor → Run. Safe to run twice.
--
-- A signed-in person can only read, mark as read or delete their OWN
-- notifications. These are "restrictive" rules: they apply on top of any
-- rules the table already has, so even an older, looser rule can't let one
-- person see another person's notifications. Live updates (the bell changing
-- without a reload) follow the same rule, so nobody is sent someone else's.
--
-- Sending a notification TO someone (a booking request, a chat message) still
-- works as before. The website's server and the database's own functions are
-- not affected.

begin;

alter table public.notifications enable row level security;

drop policy if exists notifications_owner_only_read on public.notifications;
create policy notifications_owner_only_read on public.notifications
  as restrictive for select to anon, authenticated
  using (user_id = auth.uid());

drop policy if exists notifications_owner_only_update on public.notifications;
create policy notifications_owner_only_update on public.notifications
  as restrictive for update to anon, authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists notifications_owner_only_delete on public.notifications;
create policy notifications_owner_only_delete on public.notifications
  as restrictive for delete to anon, authenticated
  using (user_id = auth.uid());

commit;

-- Check 1: should show 3 rows, all "RESTRICTIVE".
select policyname, permissive, cmd from pg_policies
  where schemaname = 'public' and tablename = 'notifications'
    and policyname like 'notifications_owner_only_%';

-- Check 2: pretends to be the user with the most notifications and counts
-- what they can see. "other_peoples_notifications_visible" must be 0.
-- (Nothing is changed: it runs inside a transaction that is rolled back.)
begin;
select set_config('request.jwt.claims',
  json_build_object('sub', (select user_id::text from public.notifications
                            where user_id is not null
                            group by user_id order by count(*) desc limit 1),
                    'role', 'authenticated')::text, true);
set local role authenticated;
select count(*) filter (where user_id::text is distinct from
                        current_setting('request.jwt.claims')::json ->> 'sub')
         as other_peoples_notifications_visible,
       count(*) as own_notifications_visible
  from public.notifications;
rollback;
