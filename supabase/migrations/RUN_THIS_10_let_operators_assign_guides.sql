-- RUN_THIS_10: let an operator put a guide on an itinerary booking.
-- Paste the whole file into Supabase → SQL Editor → Run. Safe to run twice.
-- Needs RUN_THIS_9 first.
--
-- RUN_THIS_9 added itinerary_bookings.guide_id, but an older safety rule
-- (guard_itinerary_booking) only lets anyone change a booking's status, so
-- "Assign guide" failed with "Only a booking's status can be changed".
-- This keeps that rule and adds one exception: the booking's operator may
-- also change guide_id. RUN_THIS_9's check_booking_guide still makes sure the
-- guide is an active member of that operator's team.
--
-- Direct bookings (the bookings table) also get the same team check, so an
-- operator can only attach one of their own guides there too.

begin;

create or replace function public.guard_itinerary_booking()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_fixed_new jsonb;
  v_fixed_old jsonb;
begin
  if v_uid is null
     or coalesce(auth.role(), '') = 'service_role'
     or public.is_admin_caller() then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.status is distinct from 'requested' then
      raise exception 'New bookings start as requested' using errcode = '42501';
    end if;
    if new.operator_id = new.tourist_id then
      raise exception 'You can''t book yourself' using errcode = '42501';
    end if;
    if not exists (
      select 1 from public.itinerary_operators io
      where io.itinerary_id = new.itinerary_id
        and io.operator_id = new.operator_id
        and io.status = 'approved'
    ) then
      raise exception 'That operator isn''t approved for this itinerary' using errcode = '42501';
    end if;
    return new;
  end if;

  -- UPDATE: only the status may change (and, for the operator, the guide),
  -- and the status only along allowed paths.
  v_fixed_new := to_jsonb(new) - 'status' - 'updated_at';
  v_fixed_old := to_jsonb(old) - 'status' - 'updated_at';
  if v_uid = old.operator_id then
    v_fixed_new := v_fixed_new - 'guide_id';
    v_fixed_old := v_fixed_old - 'guide_id';
  end if;
  if v_fixed_new is distinct from v_fixed_old then
    raise exception 'Only a booking''s status can be changed' using errcode = '42501';
  end if;
  if new.status is distinct from old.status then
    if v_uid = old.tourist_id and v_uid <> old.operator_id
       and old.status = 'requested' and new.status = 'cancelled' then
      return new;
    end if;
    if v_uid = old.operator_id and v_uid <> old.tourist_id
       and old.status in ('requested', 'confirmed') and new.status in ('confirmed', 'declined') then
      return new;
    end if;
    raise exception 'That booking status change isn''t allowed' using errcode = '42501';
  end if;
  return new;
end;
$$;

-- Direct bookings: bookings.guide_id points at a guide listing. When the
-- operator changes it, that listing's guide must be on their team.
create or replace function public.check_direct_booking_guide()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.guide_id is null or new.guide_id is not distinct from old.guide_id then
    return new;
  end if;
  if auth.uid() is null or coalesce(auth.role(), '') = 'service_role' or public.is_admin_caller() then
    return new;
  end if;
  if not exists (select 1
                 from public.guide_listings gl
                 join public.agency_guides g on g.guide_id = gl.user_id
                 where gl.id = new.guide_id
                   and g.agency_id = new.agency_id
                   and g.status = 'active') then
    raise exception 'That guide is not part of this operator''s team' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists check_direct_booking_guide on public.bookings;
create trigger check_direct_booking_guide before update on public.bookings
  for each row execute function public.check_direct_booking_guide();

commit;
