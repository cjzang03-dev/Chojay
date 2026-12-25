-- RUN_THIS_18: fixes from the security test on 25 Dec 2026.
--
-- 1. Operators could publish their own package straight away (by sending
--    "published" directly to the database), skipping your review. Now only
--    admins publish. Operators can save drafts and send for review, and keep
--    editing a package that is already live (e.g. its photo).
--    A traveller can still confirm a trip you planned for them.
-- 2. A traveller could create a booking that was already "confirmed",
--    without the operator agreeing. New bookings now always start as pending.
-- 3. Users could change the "role" field on their own profile. It didn't give
--    any access (admin rights come from is_admin, which is protected), but it
--    is now locked too.
--
-- Safe to run more than once. Paste all of it into Supabase -> SQL Editor.

-- ── 1. Trips and packages: only admins publish ──────────────────────────────
create or replace function public.guard_itinerary_status()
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

  if tg_op = 'INSERT' then
    if coalesce(new.status, 'draft') not in ('draft', 'pending_review') then
      raise exception 'New packages start as a draft or go to review. Our team publishes them.' using errcode = '42501';
    end if;
    return new;
  end if;

  if (to_jsonb(new) -> 'created_by') is distinct from (to_jsonb(old) -> 'created_by')
     or (to_jsonb(new) -> 'source') is distinct from (to_jsonb(old) -> 'source') then
    raise exception 'A package''s owner and type can''t be changed.' using errcode = '42501';
  end if;

  if new.status is distinct from old.status then
    -- The operator who wrote it: draft <-> review (and back to draft).
    if v_uid::text = (to_jsonb(old) ->> 'created_by') and new.status in ('draft', 'pending_review') then
      return new;
    end if;
    -- The traveller a trip was planned for confirms it.
    if old.status = 'assigned' and new.status = 'confirmed'
       and v_uid::text = (to_jsonb(old) ->> 'assigned_tourist_id') then
      return new;
    end if;
    raise exception 'Only our team can publish or change this status.' using errcode = '42501';
  end if;
  return new;
end $$;
revoke all on function public.guard_itinerary_status() from public, anon, authenticated;

drop trigger if exists guard_itinerary_status on public.itineraries;
create trigger guard_itinerary_status
  before insert or update on public.itineraries
  for each row execute function public.guard_itinerary_status();

-- ── 2. New bookings always start as pending ─────────────────────────────────
create or replace function public.guard_new_booking()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or coalesce(auth.role(), '') = 'service_role' or public.is_admin_caller() then
    return new;
  end if;
  new.status := 'pending';
  return new;
end $$;
revoke all on function public.guard_new_booking() from public, anon, authenticated;

drop trigger if exists guard_new_booking on public.bookings;
create trigger guard_new_booking
  before insert on public.bookings
  for each row execute function public.guard_new_booking();

-- ── 3. Profile "role" can't be changed by users ─────────────────────────────
create or replace function public.guard_profile_role()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or coalesce(auth.role(), '') = 'service_role' or public.is_admin_caller() then
    return new;
  end if;
  new.role := old.role;
  return new;
end $$;
revoke all on function public.guard_profile_role() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from information_schema.columns
             where table_schema = 'public' and table_name = 'profiles' and column_name = 'role') then
    execute 'drop trigger if exists guard_profile_role on public.profiles';
    execute 'create trigger guard_profile_role before update of role on public.profiles
             for each row execute function public.guard_profile_role()';
  end if;
end $$;
