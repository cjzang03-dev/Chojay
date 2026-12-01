-- ============================================================================
-- RUN THIS ONE FILE in Supabase → SQL Editor → New query → paste → Run.
-- Safe to run more than once. Covers the website and the app (same database).
--
--   1. Stops anyone making themselves an admin or a verified partner.
--   2. Rate-limit store for the website's email routes.
--   3. Trip reviews become written feedback (star rating optional), and only
--      a confirmed traveller whose trip has started can leave it.
--   4. Lets admins remove feedback that breaks the rules.
--   5. Saved operators (the app's new "save operator" heart).
--   6. Lets a traveller cancel a booking request the operator hasn't answered.
--   7. Re-creates the verified-operators list the Operators tab uses.
-- ============================================================================

begin;

-- ── 1. No self-promotion to admin or "verified" ─────────────────────────────
-- Before this, a signed-in user could update their own profiles row and set
-- is_admin = true or verification_status = 'approved' if the profiles update
-- policy allowed edits to their own row. Users may still set their own
-- status to 'pending' (that's how they submit documents); only an admin, the
-- website's server code, or this SQL editor can approve or reject.

create or replace function public.is_admin_caller()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select is_admin from public.profiles where id = auth.uid()), false);
$$;

create or replace function public.guard_profile_privileges()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Trusted: no signed-in user (SQL editor / migrations), server code using
  -- the service-role key, or an admin.
  if auth.uid() is null
     or coalesce(auth.role(), '') = 'service_role'
     or public.is_admin_caller() then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if coalesce(new.is_admin, false) then
      raise exception 'Not allowed to create an admin account' using errcode = '42501';
    end if;
    if new.verification_status is not null and new.verification_status <> 'pending' then
      raise exception 'Verification status can only be set by an admin' using errcode = '42501';
    end if;
  else
    if new.is_admin is distinct from old.is_admin then
      raise exception 'Only an admin can change admin access' using errcode = '42501';
    end if;
    if new.verification_status is distinct from old.verification_status
       and new.verification_status is distinct from 'pending' then
      raise exception 'Only an admin can approve or reject verification' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists guard_profile_privileges on public.profiles;
create trigger guard_profile_privileges
  before insert or update on public.profiles
  for each row execute function public.guard_profile_privileges();

-- ── 2. Rate limiting for the website's email routes ─────────────────────────
-- Only the server (service role) can use this; no policies = no browser access.

create table if not exists public.api_rate_limits (
  key text not null,
  window_start timestamptz not null,
  hits integer not null default 0,
  primary key (key, window_start)
);
alter table public.api_rate_limits enable row level security;
revoke all on public.api_rate_limits from anon, authenticated;
create index if not exists api_rate_limits_window_idx on public.api_rate_limits (window_start);

create or replace function public.api_rate_limit_hit(p_key text, p_limit integer, p_window_seconds integer)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_window timestamptz := to_timestamp(floor(extract(epoch from now()) / p_window_seconds) * p_window_seconds);
  v_hits integer;
begin
  insert into public.api_rate_limits (key, window_start, hits)
  values (p_key, v_window, 1)
  on conflict (key, window_start) do update set hits = public.api_rate_limits.hits + 1
  returning hits into v_hits;

  if random() < 0.02 then
    delete from public.api_rate_limits where window_start < now() - interval '2 days';
  end if;

  return v_hits <= p_limit;
end;
$$;

revoke all on function public.api_rate_limit_hit(text, integer, integer) from public, anon, authenticated;
grant execute on function public.api_rate_limit_hit(text, integer, integer) to service_role;

-- ── 3. Written feedback instead of star ratings ─────────────────────────────

alter table public.itinerary_booking_reviews alter column rating drop not null;

-- New feedback must have real text; older star-only reviews are left as-is.
alter table public.itinerary_booking_reviews
  drop constraint if exists itinerary_booking_reviews_needs_text;
alter table public.itinerary_booking_reviews
  add constraint itinerary_booking_reviews_needs_text
  check (rating is not null or length(btrim(coalesce(comment, ''))) >= 10) not valid;

-- Only the traveller on a confirmed booking whose trip has started can leave
-- feedback, once — so feedback can't be written for trips that never happened.
drop policy if exists "Tourists can review their own bookings" on public.itinerary_booking_reviews;
create policy "Tourists can review their own bookings"
  on public.itinerary_booking_reviews for insert
  with check (
    auth.uid() = tourist_id
    and exists (
      select 1 from public.itinerary_bookings b
      where b.id = itinerary_booking_reviews.itinerary_booking_id
        and b.tourist_id = auth.uid()
        and b.operator_id = itinerary_booking_reviews.operator_id
        and b.itinerary_id = itinerary_booking_reviews.itinerary_id
        and b.status = 'confirmed'
        and b.travel_start_date <= current_date
    )
  );

-- ── 4. Admins can remove feedback that breaks the rules ─────────────────────

drop policy if exists "Admins can delete itinerary booking reviews" on public.itinerary_booking_reviews;
create policy "Admins can delete itinerary booking reviews"
  on public.itinerary_booking_reviews for delete
  using (public.is_admin_caller());

-- ── 5. Saved operators ──────────────────────────────────────────────────────

create table if not exists public.saved_operators (
  tourist_id uuid not null references public.profiles(id) on delete cascade,
  operator_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (tourist_id, operator_id)
);
alter table public.saved_operators enable row level security;
grant select, insert, update, delete on public.saved_operators to authenticated;
revoke all on public.saved_operators from anon;

drop policy if exists "Tourists manage their own saved operators" on public.saved_operators;
create policy "Tourists manage their own saved operators"
  on public.saved_operators for all
  using (auth.uid() = tourist_id)
  with check (auth.uid() = tourist_id);

-- ── 6. Travellers can cancel an unanswered booking request ──────────────────

drop policy if exists "Tourists can cancel their unanswered itinerary bookings" on public.itinerary_bookings;
create policy "Tourists can cancel their unanswered itinerary bookings"
  on public.itinerary_bookings for update
  using (auth.uid() = tourist_id and status = 'requested')
  with check (auth.uid() = tourist_id and status = 'cancelled');

-- ── 7. Verified operators list (Operators tab on the app and website) ───────

create or replace function public.get_verified_operators()
returns table (id uuid, full_name text)
language sql
security definer
set search_path = public
as $$
  select id, full_name
  from public.profiles
  where user_type = 'operator'
    and verification_status = 'approved'
    and coalesce(is_admin, false) = false
  order by full_name;
$$;
grant execute on function public.get_verified_operators() to anon, authenticated;

commit;
