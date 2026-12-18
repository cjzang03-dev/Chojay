-- RUN_THIS_13: let operators delete their own packages, and close a gap in
-- operator teams.
--
-- 1. delete_my_package(id): an operator can delete a package they wrote, as
--    long as no traveller has booked it (bookings are never left without
--    their trip). Its days, applications and saves go with it.
-- 2. Operator teams (agency_guides):
--    - a guide could mark themselves "active" on any team they had asked to
--      join, without the operator accepting. Now only the operator accepts a
--      guide who asked to join, and only the guide accepts an operator's
--      invitation;
--    - new requests always start as "pending", from the person sending them;
--    - nobody can move a team record to a different operator or guide;
--    - either side can remove the link (operator removes, guide leaves or
--      declines).
--
-- Safe to run more than once. Paste all of it into Supabase -> SQL Editor.

begin;

-- ── 1. Delete my package ────────────────────────────────────────────────────
create or replace function public.delete_my_package(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Please sign in.' using errcode = '42501';
  end if;
  if not exists (select 1 from public.itineraries where id = p_id and created_by = v_uid) then
    raise exception 'You can only delete your own packages.' using errcode = '42501';
  end if;
  if exists (select 1 from public.itinerary_bookings where itinerary_id = p_id) then
    raise exception 'This package has bookings, so it can''t be deleted. Contact us if you need it taken down.'
      using errcode = 'P0001';
  end if;
  delete from public.itinerary_days where itinerary_id = p_id;
  delete from public.itinerary_operators where itinerary_id = p_id;
  if to_regclass('public.saved_itineraries') is not null then
    execute 'delete from public.saved_itineraries where itinerary_id = $1' using p_id;
  end if;
  delete from public.itineraries where id = p_id;
end $$;
revoke all on function public.delete_my_package(uuid) from public, anon;
grant execute on function public.delete_my_package(uuid) to authenticated;

-- ── 2. Operator teams ───────────────────────────────────────────────────────
create or replace function public.guard_agency_guides()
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
    new.status := 'pending';
    if v_uid = new.guide_id then
      new.invited_by := 'guide';
    elsif v_uid = new.agency_id then
      new.invited_by := 'agency';
    else
      raise exception 'You can only send your own team requests.' using errcode = '42501';
    end if;
    return new;
  end if;

  -- UPDATE
  if new.agency_id is distinct from old.agency_id
     or new.guide_id is distinct from old.guide_id
     or new.invited_by is distinct from old.invited_by then
    raise exception 'A team request can''t be moved to someone else.' using errcode = '42501';
  end if;
  if new.status is distinct from old.status then
    -- Accepting: the other side of whoever sent the request.
    if old.status = 'pending' and new.status = 'active' then
      if (old.invited_by = 'guide' and v_uid = old.agency_id)
         or (old.invited_by = 'agency' and v_uid = old.guide_id) then
        return new;
      end if;
      raise exception 'Only the other side can accept this request.' using errcode = '42501';
    end if;
    -- Any other change of status is the operator's to make.
    if v_uid <> old.agency_id then
      raise exception 'Only the operator can change this.' using errcode = '42501';
    end if;
  end if;
  return new;
end $$;
revoke all on function public.guard_agency_guides() from public, anon, authenticated;

drop trigger if exists guard_agency_guides on public.agency_guides;
create trigger guard_agency_guides
  before insert or update on public.agency_guides
  for each row execute function public.guard_agency_guides();

-- Either side can end the link: the operator removes, the guide leaves or declines.
drop policy if exists "Operators and guides can remove their team link" on public.agency_guides;
create policy "Operators and guides can remove their team link" on public.agency_guides
  for delete to authenticated
  using (agency_id = auth.uid() or guide_id = auth.uid());

commit;
