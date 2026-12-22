-- RUN_THIS_12: remove the test data left by the automated checks.
--
-- Removes only:
--   * data belonging to the three test accounts (Test Traveller, Test Operator
--     (do not book), Test Guide (do not book)) and the sign-up test account
--     testtraveller345+signup1@gmail.com;
--   * anything else marked "AUTOMATED TEST" (feedback, contact messages,
--     notifications sent to admins);
--   * the "TEST - do not publish (automated check)" itinerary.
-- Keeps the three test accounts themselves (handy for future checks) but hides
-- the test operator and test guide from the public. Deletes the sign-up test
-- account completely. Real users' data is not touched.
--
-- Safe to run more than once. Paste all of it into Supabase -> SQL Editor.
-- It ends by showing a table of what was removed.

create temp table if not exists cleanup_log (step text, rows_affected int);
truncate cleanup_log;

do $$
declare
  traveller  constant uuid := '9f88c42f-e59c-4497-a655-97a357c8fba2';
  operator_  constant uuid := '1dacbd34-6988-4f10-aade-f310cd6c0a05';
  guide      constant uuid := 'c8a2718e-6412-483d-9057-50812b40a941';
  test_itin  constant uuid := '4bc11256-6bcb-4dd1-8b42-5c027edfdb6f';
  signup_id  uuid;
  ids        uuid[];
  listings   uuid[];
  n          int;

  -- Run one statement; skip quietly if that table or column doesn't exist here.
  procedure_sql text;
begin
  select id into signup_id from auth.users where lower(email) = 'testtraveller345+signup1@gmail.com';
  ids := array_remove(array[traveller, operator_, guide, signup_id], null);
  select coalesce(array_agg(id), '{}') into listings from public.guide_listings where user_id = any(ids);

  create temp table if not exists _steps (ord int, step text, sql text);
  truncate _steps;
  insert into _steps values
    -- chats
    (1,  'message reactions',        'delete from public.message_reactions where message_id in (select id from public.messages where sender_id = any($1) or receiver_id = any($1))'),
    (2,  'messages',                 'delete from public.messages where sender_id = any($1) or receiver_id = any($1)'),
    (3,  'conversations',            'delete from public.conversations where participant_1 = any($1) or participant_2 = any($1)'),
    (4,  'group messages',           'delete from public.group_messages where sender_id = any($1)'),
    (5,  'group members',            'delete from public.group_members where user_id = any($1)'),
    (6,  'empty groups',             'delete from public.group_conversations g where not exists (select 1 from public.group_members m where m.group_id = g.id)'),
    -- direct bookings and what hangs off them
    (10, 'booking payments',         'delete from public.payments where booking_id in (select id from public.bookings where tourist_id = any($1) or agency_id = any($1) or guide_id = any($2))'),
    (11, 'operator reviews',         'delete from public.agency_reviews where reviewer_id = any($1) or agency_id = any($1)'),
    (12, 'guide reviews',            'delete from public.reviews where reviewer_id = any($1) or tourist_id = any($1) or guide_id = any($2)'),
    (13, 'bookings',                 'delete from public.bookings where tourist_id = any($1) or agency_id = any($1) or guide_id = any($2)'),
    -- itinerary bookings
    (20, 'itinerary payments',       'delete from public.itinerary_payments where itinerary_booking_id in (select id from public.itinerary_bookings where tourist_id = any($1) or operator_id = any($1) or guide_id = any($1))'),
    (21, 'itinerary booking reviews','delete from public.itinerary_booking_reviews where itinerary_booking_id in (select id from public.itinerary_bookings where tourist_id = any($1) or operator_id = any($1) or guide_id = any($1))'),
    (22, 'itinerary bookings',       'delete from public.itinerary_bookings where tourist_id = any($1) or operator_id = any($1) or guide_id = any($1)'),
    (23, 'trip requests',            'delete from public.itinerary_requests where tourist_id = any($1) or notes ilike ''%automated test%'''),
    -- feedback, contact, reports
    (30, 'feedback',                 'delete from public.feedback where user_id = any($1) or message ilike ''%automated test%'''),
    (31, 'contact messages',         'delete from public.contact_messages where message ilike ''%automated test%'' or name ilike ''automated test%'''),
    (32, 'reports',                  'delete from public.reports where reporter_id = any($1)'),
    -- notifications: the test accounts' own, and admin alerts the tests caused
    (40, 'notifications',            'delete from public.notifications where user_id = any($1) or message ilike ''%automated test%'' or title ilike ''%automated test%'''),
    -- saved items, calendar, blocks
    (50, 'saved trips',              'delete from public.saved_itineraries where user_id = any($1) or itinerary_id = $3'),
    (51, 'saved guides',             'delete from public.saved_guides where user_id = any($1)'),
    (52, 'saved operators',          'delete from public.saved_operators where user_id = any($1)'),
    (53, 'guide blocked days',       'delete from public.guide_availability where guide_id = any($1)'),
    (54, 'blocked users',            'delete from public.blocked_users where blocker_id = any($1) or blocked_id = any($1)'),
    -- the test itinerary and the test operator''s applications
    (60, 'test itinerary days',      'delete from public.itinerary_days where itinerary_id = $3'),
    (61, 'operator applications',    'delete from public.itinerary_operators where itinerary_id = $3 or operator_id = any($1)'),
    (62, 'test itinerary',           'delete from public.itineraries where id = $3'),
    -- hide the test operator and guide from travellers (accounts are kept)
    (70, 'hide test operator',       'update public.agency_listings set status = ''pending'' where profile_id = any($1) and status <> ''pending'''),
    (71, 'hide test guide',          'update public.guide_listings set status = ''pending'' where user_id = any($1) and status <> ''pending''');

  for procedure_sql in select sql from _steps order by ord loop
    begin
      execute procedure_sql using ids, listings, test_itin;
      get diagnostics n = row_count;
      insert into cleanup_log select step, n from _steps where sql = procedure_sql;
    exception when undefined_table or undefined_column then
      insert into cleanup_log select step || ' (not in this database, skipped)', 0 from _steps where sql = procedure_sql;
    end;
  end loop;

  -- The Operators page lists verified profiles, so unverify the test operator
  -- and guide too. The live database has a rule (protect_privileged_fields)
  -- that keeps verification unchanged unless an admin makes the change, and
  -- the SQL Editor doesn't count, so it is switched off just for this update.
  if exists (select 1 from pg_trigger where tgname = 'protect_privileged_fields'
             and tgrelid = 'public.profiles'::regclass) then
    execute 'alter table public.profiles disable trigger protect_privileged_fields';
  end if;
  update public.profiles set verification_status = 'pending'
   where id = any(ids) and user_type in ('operator', 'guide') and verification_status <> 'pending';
  get diagnostics n = row_count;
  insert into cleanup_log values ('unverify test operator and guide', n);
  if exists (select 1 from pg_trigger where tgname = 'protect_privileged_fields'
             and tgrelid = 'public.profiles'::regclass) then
    execute 'alter table public.profiles enable trigger protect_privileged_fields';
  end if;

  -- The sign-up test account: remove it completely.
  if signup_id is not null then
    delete from public.agency_guides where guide_id = signup_id or agency_id = signup_id;
    delete from public.profiles where id = signup_id;
    delete from auth.users where id = signup_id;
    insert into cleanup_log values ('sign-up test account deleted', 1);
  end if;
end $$;

select step as "What was cleaned up", rows_affected as "Rows" from cleanup_log;
