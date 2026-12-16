-- RUN_THIS_9: operators assign a guide to a booking; guides see their trips.
-- Paste the whole file into Supabase → SQL Editor → Run. Safe to run twice.
-- Needs RUN_THIS_8 first.
--
-- 1. Itinerary bookings get a guide: the operator picks one of their own
--    approved guides (checked here, so nobody can attach a stranger).
-- 2. A guide can see the itinerary bookings they're assigned to.
-- 3. Names: the traveller can see their assigned guide's name, and the guide
--    the traveller's and operator's (extends RUN_THIS_8's contact lookup).
-- 4. Admins can see every booking (the admin dashboard counted almost none:
--    there was no rule letting an admin read bookings).

begin;

-- ── 1. A guide on each itinerary booking ────────────────────────────────────
alter table public.itinerary_bookings
  add column if not exists guide_id uuid references public.profiles(id) on delete set null;

create or replace function public.check_booking_guide()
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
  if not exists (select 1 from public.agency_guides g
                 where g.agency_id = new.operator_id and g.guide_id = new.guide_id and g.status = 'active') then
    raise exception 'That guide is not part of this operator''s team' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists check_booking_guide on public.itinerary_bookings;
create trigger check_booking_guide before update on public.itinerary_bookings
  for each row execute function public.check_booking_guide();

-- ── 2. Guides see the bookings they're assigned to ──────────────────────────
drop policy if exists "Guides can view their assigned bookings" on public.itinerary_bookings;
create policy "Guides can view their assigned bookings" on public.itinerary_bookings
  for select to authenticated using (guide_id = auth.uid());

-- ── 3. Names between traveller, operator and assigned guide ─────────────────
create or replace function public.get_contact_profiles(profile_ids uuid[])
returns table (id uuid, full_name text, photo_url text, user_type text)
language sql
stable
security definer
set search_path = public
as $$
  select p.id, p.full_name, p.photo_url, p.user_type
  from public.profiles p
  where p.id = any(profile_ids)
    and (
      public.is_admin_caller()
      or p.id = auth.uid()
      or exists (select 1 from public.conversations c
                 where (c.participant_1 = auth.uid() and c.participant_2 = p.id)
                    or (c.participant_2 = auth.uid() and c.participant_1 = p.id))
      or exists (select 1 from public.itinerary_bookings b
                 where (b.operator_id = auth.uid() and b.tourist_id = p.id)
                    or (b.tourist_id = auth.uid() and b.operator_id = p.id)
                    or (b.guide_id = auth.uid() and p.id in (b.tourist_id, b.operator_id))
                    or (p.id = b.guide_id and auth.uid() in (b.tourist_id, b.operator_id)))
      or exists (select 1 from public.bookings b
                 where (b.agency_id = auth.uid() and b.tourist_id = p.id)
                    or (b.tourist_id = auth.uid() and b.agency_id = p.id))
      or exists (select 1 from public.bookings b
                 join public.guide_listings gl on gl.id = b.guide_id
                 where (gl.user_id = auth.uid() and p.id in (b.tourist_id, b.agency_id))
                    or (gl.user_id = p.id and auth.uid() in (b.tourist_id, b.agency_id)))
      or exists (select 1 from public.agency_guides g
                 where (g.agency_id = auth.uid() and g.guide_id = p.id)
                    or (g.guide_id = auth.uid() and g.agency_id = p.id))
    );
$$;

revoke all on function public.get_contact_profiles(uuid[]) from public, anon;
grant execute on function public.get_contact_profiles(uuid[]) to authenticated;

-- ── 4. Admins can see every booking ─────────────────────────────────────────
do $$
declare
  t text;
begin
  foreach t in array array['bookings', 'itinerary_bookings'] loop
    if to_regclass('public.' || t) is null then continue; end if;
    execute format('drop policy if exists "Admins can view %s" on public.%I', t, t);
    execute format('create policy "Admins can view %s" on public.%I for select to authenticated '
                   'using (public.is_admin_caller())', t, t);
  end loop;
end $$;

commit;
