-- RUN_THIS_24: tighten what a traveller can change on a booking, and remove
-- the test group chat from the live check on 2 Jan 2027.
-- Paste the whole file into Supabase → SQL Editor → Run. Safe to run twice.
--
-- Found while testing live with the test accounts:
--   * The website and the app only let a traveller cancel a request while it
--     is still waiting ("Free to cancel until the operator confirms"). But the
--     database also let a traveller cancel a CONFIRMED booking by going around
--     the website, and the operator was not told.
--   * The database also let a traveller change the price, dates and number of
--     travellers on their own booking, which no screen offers.
-- After this, a traveller can only:
--   * edit their travel details (arrival, departure, flight number, airport)
--   * cancel a request that is still waiting.
-- Operators, guides and admins are not affected.

begin;

create or replace function public.guard_direct_booking()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_travel_details text[] := array['arrival_datetime', 'departure_datetime', 'flight_number', 'arrival_airport', 'status'];
begin
  if v_uid is null or coalesce(auth.role(), '') = 'service_role' or public.is_admin_caller() then
    return new;
  end if;
  -- The operator runs their bookings.
  if old.agency_id is not null and v_uid = old.agency_id then
    return new;
  end if;
  -- Older bookings made straight with a guide (no operator): the guide answers them.
  if old.agency_id is null and exists (
    select 1 from public.guide_listings gl where gl.id = old.guide_id and gl.user_id = v_uid
  ) then
    return new;
  end if;
  -- The traveller: travel details, and cancelling a request that is still waiting.
  if v_uid = old.tourist_id then
    if new.tourist_id is distinct from old.tourist_id
       or new.agency_id is distinct from old.agency_id
       or new.guide_id is distinct from old.guide_id then
      raise exception 'You can''t move this booking to someone else' using errcode = '42501';
    end if;
    if new.status is distinct from old.status then
      if new.status <> 'cancelled' then
        raise exception 'Only the operator can confirm or decline this booking' using errcode = '42501';
      end if;
      if old.status <> 'pending' then
        raise exception 'This booking is already answered. Message the operator to change or cancel it.' using errcode = '42501';
      end if;
    end if;
    if (to_jsonb(new) - v_travel_details) is distinct from (to_jsonb(old) - v_travel_details) then
      raise exception 'You can only change your travel details on this booking' using errcode = '42501';
    end if;
    return new;
  end if;
  raise exception 'Only the operator can change this booking' using errcode = '42501';
end $$;
revoke all on function public.guard_direct_booking() from public, anon, authenticated;

drop trigger if exists guard_direct_booking on public.bookings;
create trigger guard_direct_booking
  before update on public.bookings
  for each row execute function public.guard_direct_booking();

-- The test group chats made during the live checks: only groups named
-- "Test group ..." that the test operator made (test accounts only).
delete from public.group_messages
  where group_id in (select id from public.group_conversations
                     where created_by = '1dacbd34-6988-4f10-aade-f310cd6c0a05'
                       and name like 'Test group %');
delete from public.group_members
  where group_id in (select id from public.group_conversations
                     where created_by = '1dacbd34-6988-4f10-aade-f310cd6c0a05'
                       and name like 'Test group %');
delete from public.group_conversations
  where created_by = '1dacbd34-6988-4f10-aade-f310cd6c0a05'
    and name like 'Test group %';

-- Self-check, acting as the test traveller on one of their own cancelled test
-- bookings. Every step must be refused; nothing is kept.
do $$
declare
  v_booking uuid := 'c6491aff-1893-4c01-b255-06c3b82a6d84';
  v_refused int := 0;
  v_rows int;
begin
  if not exists (select 1 from public.bookings where id = v_booking) then
    raise notice 'Self-check skipped: the test booking is not there.';
    return;
  end if;
  perform set_config('request.jwt.claims', json_build_object('sub', '9f88c42f-e59c-4497-a655-97a357c8fba2', 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
  begin update public.bookings set status = 'pending' where id = v_booking; get diagnostics v_rows = row_count; if v_rows = 0 then v_refused := v_refused + 1; end if;
  exception when others then v_refused := v_refused + 1; end;
  begin update public.bookings set total_price = 999 where id = v_booking; get diagnostics v_rows = row_count; if v_rows = 0 then v_refused := v_refused + 1; end if;
  exception when others then v_refused := v_refused + 1; end;
  begin update public.bookings set start_date = start_date + 1 where id = v_booking; get diagnostics v_rows = row_count; if v_rows = 0 then v_refused := v_refused + 1; end if;
  exception when others then v_refused := v_refused + 1; end;
  -- ...and saving travel details must still work (undone straight after).
  begin update public.bookings set flight_number = 'KB-TEST' where id = v_booking;
  exception when others then raise exception 'Self-check failed: the traveller could not save travel details (%). Nothing was changed.', sqlerrm; end;
  perform set_config('role', 'none', true);
  update public.bookings set flight_number = null where id = v_booking;
  if v_refused <> 3 then
    raise exception 'Self-check failed: only % of 3 traveller changes were refused. Nothing was changed.', v_refused;
  end if;
  raise notice 'Self-check passed: the traveller could not reopen, re-price or move their booking.';
end $$;

commit;

select 'booking rule updated' as done,
       (select count(*) from public.group_conversations
         where created_by = '1dacbd34-6988-4f10-aade-f310cd6c0a05' and name like 'Test group %') as test_groups_left;
