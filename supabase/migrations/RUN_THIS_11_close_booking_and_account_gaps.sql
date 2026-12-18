-- RUN_THIS_11: three gaps found in the security re-check (17 Dec 2026).
--
-- 1. Any signed-in user could read every confirmed booking: the traveller's
--    name, email, dates and price. Now travellers see their own bookings,
--    operators theirs, guides the ones they guide, admins all. The guide's
--    public calendar gets only busy dates, through get_guide_busy_dates().
-- 2. A user could change their own account type, so a traveller whose ID
--    was approved could turn into an operator that looks verified. Now only
--    an admin can, except for someone not yet verified fixing their sign-up
--    choice.
-- 3. A guide could confirm or decline a booking that belongs to their
--    operator. Now only the operator (or an admin) answers a booking; the
--    traveller can cancel theirs.
--
-- Safe to run more than once. Paste all of it into Supabase -> SQL Editor.

begin;

-- ── 1. Who can read bookings ────────────────────────────────────────────────
-- Remove any read rule that isn't tied to the person asking (the leak).
do $$
declare
  p record;
begin
  for p in
    select policyname, coalesce(qual, '') as qual
    from pg_policies
    where schemaname = 'public' and tablename = 'bookings' and cmd in ('SELECT', 'ALL')
  loop
    if p.qual !~* '(auth\.uid\(\)|is_admin)'
       or p.qual ~* '^\(*auth\.uid\(\) is not null\)*$' then
      execute format('drop policy %I on public.bookings', p.policyname);
      raise notice 'Removed booking read rule: %', p.policyname;
    end if;
  end loop;
end $$;

drop policy if exists "Travellers see their own bookings" on public.bookings;
create policy "Travellers see their own bookings" on public.bookings
  for select to authenticated using (tourist_id = auth.uid());

drop policy if exists "Operators see their bookings" on public.bookings;
create policy "Operators see their bookings" on public.bookings
  for select to authenticated using (agency_id = auth.uid());

drop policy if exists "Guides see bookings they guide" on public.bookings;
create policy "Guides see bookings they guide" on public.bookings
  for select to authenticated
  using (guide_id in (select gl.id from public.guide_listings gl where gl.user_id = auth.uid()));

-- Busy dates for a guide's public calendar: dates only, nothing about who booked.
create or replace function public.get_guide_busy_dates(p_listing_id uuid)
returns table (start_date date, end_date date)
language sql
stable
security definer
set search_path = public
as $$
  select b.start_date::date, coalesce(b.end_date, b.start_date)::date
  from public.bookings b
  where b.guide_id = p_listing_id and b.status = 'confirmed'
  union all
  select ib.travel_start_date::date,
         (ib.travel_start_date + greatest(coalesce(i.duration_days, 1), 1) - 1)::date
  from public.itinerary_bookings ib
  join public.guide_listings gl on gl.user_id = ib.guide_id
  left join public.itineraries i on i.id = ib.itinerary_id
  where gl.id = p_listing_id and ib.status = 'confirmed';
$$;
revoke all on function public.get_guide_busy_dates(uuid) from public;
grant execute on function public.get_guide_busy_dates(uuid) to anon, authenticated;

-- ── 2. Account type ─────────────────────────────────────────────────────────
create or replace function public.guard_profile_account_type()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.user_type is not distinct from old.user_type then
    return new;
  end if;
  if auth.uid() is null or coalesce(auth.role(), '') = 'service_role' or public.is_admin_caller() then
    return new;
  end if;
  -- Not verified and no documents sent yet: they may still correct the
  -- type they picked at sign-up (it still needs approval to be listed).
  if coalesce(old.verification_status, 'pending') <> 'approved'
     and old.verification_document_path is null then
    return new;
  end if;
  raise exception 'Your account type can''t be changed after verification. Please contact us.'
    using errcode = '42501';
end $$;
revoke all on function public.guard_profile_account_type() from public, anon, authenticated;

drop trigger if exists guard_profile_account_type on public.profiles;
create trigger guard_profile_account_type
  before update of user_type on public.profiles
  for each row execute function public.guard_profile_account_type();

-- ── 3. Who can change a booking ─────────────────────────────────────────────
create or replace function public.guard_direct_booking()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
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
  -- The traveller: travel details, payment, and cancelling. Not who it's with.
  if v_uid = old.tourist_id then
    if new.tourist_id is distinct from old.tourist_id
       or new.agency_id is distinct from old.agency_id
       or new.guide_id is distinct from old.guide_id then
      raise exception 'You can''t move this booking to someone else' using errcode = '42501';
    end if;
    if new.status is distinct from old.status and new.status <> 'cancelled' then
      raise exception 'Only the operator can confirm or decline this booking' using errcode = '42501';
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

commit;
