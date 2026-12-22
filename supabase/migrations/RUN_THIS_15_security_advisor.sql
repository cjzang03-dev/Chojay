-- RUN_THIS_15: fixes from Supabase's Security Advisor (22 Dec 2026).
--
-- 1. Internal functions (the ones that run automatically when a row
--    changes, and the reminder job) can no longer be called from outside
--    through the API. They keep working exactly as before inside the
--    database.
-- 2. Public photo folders (avatars, operator and trip photos, documents,
--    event photos): photos still load on the website and in the app, but
--    nobody can list every file in a folder any more. People still see and
--    manage their own uploads, and admins see everything.
-- 3. Two functions get a fixed search path, so they can't be tricked into
--    using a look-alike table.
--
-- Left as they are, on purpose:
--  * Public lookups the website needs without sign-in (verified operators,
--    public profiles, guide busy dates and ratings, the WhatsApp number).
--  * Small "who am I" checks used by the database's own rules
--    (is_admin_caller, mfa_satisfied, is_group_member, is_admin_user).
--  * delete_my_package, submit_feedback, get_contact_profiles: meant for
--    signed-in users, and they check who is calling.
--  * Notifications insert rule: senders are recorded, text is capped and
--    each person can send at most 60 an hour (guard_notification).
--  * pg_net / btree_gist in the public schema: moving them can break the
--    features that use them, and they don't expose data.
--
-- Safe to run more than once. Paste all of it into Supabase -> SQL Editor.

begin;

do $$
declare
  f record;
  owner_col text;
  b record;
begin
  -- ── 1. Internal functions: not callable from the API ────────────────────
  for f in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and (p.prorettype in ('trigger'::regtype, 'event_trigger'::regtype)
           or p.proname in ('send_booking_reminders', 'get_booked_item_ids'))
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
  end loop;

  -- ── 3. Fixed search path ─────────────────────────────────────────────────
  for f in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in ('send_booking_reminders', 'recalculate_agency_rating')
  loop
    execute format('alter function %s set search_path = public', f.sig);
  end loop;

  -- ── 2. Public folders: no listing, owners and admins only ───────────────
  if to_regclass('storage.objects') is not null then
    -- Newer storage uses owner_id (text); older uses owner (uuid).
    select case
             when exists (select 1 from information_schema.columns
                          where table_schema = 'storage' and table_name = 'objects' and column_name = 'owner_id')
               then 'owner_id = (select auth.uid())::text'
             else 'owner = (select auth.uid())'
           end
      into owner_col;

    for b in
      select * from (values
        ('agency-profile-media', 'Public can view agency profile media files'),
        ('avatars',              'Authenticated users can view avatars'),
        ('business-media',       'business_media_public_read'),
        ('event-photos',         'Anyone can view event photos'),
        ('itinerary-documents',  'Anyone can view itinerary documents'),
        ('itinerary-photos',     'Anyone can view itinerary photos'),
        ('package-media',        'Authenticated users can view package media')
      ) as t(bucket, old_policy)
    loop
      execute format('drop policy if exists %I on storage.objects', b.old_policy);
      execute format('drop policy if exists %I on storage.objects', 'Owners and admins see ' || b.bucket);
      -- Overwriting or deleting a file needs this; listing other people's files doesn't.
      execute format(
        'create policy %I on storage.objects for select to authenticated using (bucket_id = %L and (%s or public.is_admin_caller()))',
        'Owners and admins see ' || b.bucket, b.bucket, owner_col);
    end loop;
  end if;
end $$;

commit;

-- What is still callable from outside without signing in (should be only the
-- public lookups and the small checks listed above).
select p.proname as "Still public (by design)"
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.prosecdef and has_function_privilege('anon', p.oid, 'execute')
order by 1;
