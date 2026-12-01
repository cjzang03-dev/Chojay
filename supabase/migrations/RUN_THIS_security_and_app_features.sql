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
--   8. Logs every change an admin makes (who, what, when) — admins can read it.
--   9. Keeps ID documents and payment proofs private, and limits every file
--      bucket to the file types and sizes it actually needs.
--  10. Contact and feedback forms now go through the website's server (with
--      captcha + rate limits), so browsers can no longer write those tables
--      directly. Deploy the website update BEFORE running this file.
--  11. Bookings: a booking request must go to an operator approved for that
--      trip, and afterwards only its status can change — tourist: cancel an
--      unanswered request; operator: confirm or decline.
--  12. Prices and payments are decided by the database, not the browser:
--      trip payment amounts come from the itinerary's price, local-business
--      deposits are recalculated from the business's own prices, and the
--      person paying can never mark a payment as verified or paid.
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
    -- Switching account type (e.g. guide → operator) needs re-verification,
    -- so an approved guide can't list themselves as a verified operator.
    if new.user_type is distinct from old.user_type then
      new.verification_status := 'pending';
    end if;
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

-- ── 8. Admin action log ─────────────────────────────────────────────────────

create table if not exists public.admin_audit_log (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  actor_id uuid,
  actor_role text,
  table_name text not null,
  action text not null,
  record_id text,
  changes jsonb
);
alter table public.admin_audit_log enable row level security;
revoke insert, update, delete on public.admin_audit_log from anon, authenticated;
grant select on public.admin_audit_log to authenticated;

drop policy if exists "Admins can read the admin audit log" on public.admin_audit_log;
create policy "Admins can read the admin audit log"
  on public.admin_audit_log for select
  using (public.is_admin_caller());

-- Records a change only when a signed-in admin makes it. (Server routes that
-- act for an admin write their own entry with the admin's id.)
create or replace function public.log_admin_action()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_old jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  v_new jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
  v_changes jsonb;
begin
  if auth.uid() is null or not public.is_admin_caller() then
    return coalesce(new, old);
  end if;

  if tg_op = 'UPDATE' then
    select jsonb_object_agg(k, jsonb_build_object('from', v_old -> k, 'to', v_new -> k))
      into v_changes
      from jsonb_object_keys(v_new) as k
      where v_new -> k is distinct from v_old -> k;
    if v_changes is null then
      return new;
    end if;
  else
    v_changes := coalesce(v_new, v_old);
  end if;

  insert into public.admin_audit_log (actor_id, actor_role, table_name, action, record_id, changes)
  values (
    auth.uid(), 'admin', tg_table_name, lower(tg_op),
    coalesce(v_new ->> 'id', v_old ->> 'id', v_new ->> 'profile_id', v_old ->> 'profile_id'),
    v_changes
  );
  return coalesce(new, old);
end;
$$;

do $$
declare
  t text;
begin
  foreach t in array array[
    'profiles', 'itineraries', 'itinerary_days', 'itinerary_operators', 'itinerary_requests',
    'itinerary_payments', 'itinerary_bookings', 'itinerary_booking_reviews', 'events',
    'platform_settings', 'reports', 'agency_listings', 'guide_listings', 'agency_guides',
    'local_businesses', 'feedback', 'contact_messages'
  ] loop
    if to_regclass('public.' || t) is not null then
      execute format('drop trigger if exists log_admin_action on public.%I', t);
      execute format(
        'create trigger log_admin_action after insert or update or delete on public.%I '
        'for each row execute function public.log_admin_action()', t);
    end if;
  end loop;
end $$;

-- ── 9. Private buckets and upload limits ────────────────────────────────────
-- Enforced by Supabase Storage itself, so a file can't get in by skipping the
-- checks in the website or app. SVG is left out of every image list (an SVG
-- can carry script).

update storage.buckets set public = false
  where id in ('verification-documents', 'payment-proofs');

update storage.buckets set
    allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'image/heif', 'application/pdf'],
    file_size_limit = 10 * 1024 * 1024
  where id in ('verification-documents', 'payment-proofs');

update storage.buckets set
    allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'image/heif'],
    file_size_limit = 5 * 1024 * 1024
  where id = 'avatars';

update storage.buckets set
    allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'image/heif'],
    file_size_limit = 10 * 1024 * 1024
  where id in ('itinerary-photos', 'event-photos');

update storage.buckets set
    allowed_mime_types = array[
      'application/pdf', 'application/msword',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'image/jpeg', 'image/png', 'image/webp'],
    file_size_limit = 20 * 1024 * 1024
  where id = 'itinerary-documents';

update storage.buckets set
    allowed_mime_types = array[
      'image/jpeg', 'image/png', 'image/webp', 'image/heic', 'image/heif',
      'video/mp4', 'video/quicktime', 'video/webm'],
    file_size_limit = 50 * 1024 * 1024
  where id in ('agency-profile-media', 'business-media', 'package-media');

-- ── 10. Contact and feedback go through the server only ─────────────────────
-- The old in-browser "rate limit" read and wrote rate_limit_log, which held
-- visitors' email addresses; the server now does this with api_rate_limits.

do $$
begin
  if to_regclass('public.contact_messages') is not null then
    revoke insert on public.contact_messages from anon, authenticated;
  end if;
  if to_regclass('public.feedback') is not null then
    revoke insert on public.feedback from anon, authenticated;
  end if;
  if to_regclass('public.rate_limit_log') is not null then
    revoke all on public.rate_limit_log from anon, authenticated;
  end if;
end $$;

-- ── 11. Booking integrity ───────────────────────────────────────────────────
-- Before this, the insert rule only checked tourist_id, and the operator's
-- update rule only checked operator_id and the new status. Together they let
-- someone book "themselves" as the operator, confirm it, and then leave
-- feedback; or rewrite a booking's details while changing its status.

create or replace function public.guard_itinerary_booking()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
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

  -- UPDATE: only the status may change, and only along allowed paths.
  if (to_jsonb(new) - 'status' - 'updated_at') is distinct from (to_jsonb(old) - 'status' - 'updated_at') then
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

drop trigger if exists guard_itinerary_booking on public.itinerary_bookings;
create trigger guard_itinerary_booking
  before insert or update on public.itinerary_bookings
  for each row execute function public.guard_itinerary_booking();

-- ── 12. Prices and payments ─────────────────────────────────────────────────

-- 12a. Payments for custom trips (paid to Journey in Bhutan).
create or replace function public.guard_itinerary_payment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_price text;
  v_operator uuid;
  v_editable text[] := array['proof_url', 'proof_uploaded_at', 'payment_method', 'notes',
                              'status', 'amount', 'currency', 'operator_id', 'updated_at'];
begin
  if auth.uid() is null or coalesce(auth.role(), '') = 'service_role' or public.is_admin_caller() then
    return new;
  end if;
  if new.tourist_id is distinct from auth.uid() then
    raise exception 'You can only record your own payment' using errcode = '42501';
  end if;
  if tg_op = 'UPDATE' and old.status is distinct from 'pending_proof' and old.status is not null then
    raise exception 'This payment has already been reviewed' using errcode = '42501';
  end if;

  -- Amount, currency and who gets paid come from the itinerary, not the browser.
  select indicative_price, created_by into v_price, v_operator
    from public.itineraries where id = new.itinerary_id;
  new.amount := nullif((regexp_match(replace(coalesce(v_price, ''), ',', ''), '([0-9]+(?:\.[0-9]+)?)'))[1], '')::numeric;
  new.currency := case when v_price ~ '\$|USD' then 'USD' when v_price ~* 'nu\.?\M' then 'BTN' else 'USD' end;
  new.operator_id := v_operator;
  new.status := 'pending_proof';

  -- A proof must be a file in the payer's own folder (see section 13).
  if new.proof_url is not null and (tg_op = 'INSERT' or new.proof_url is distinct from old.proof_url)
     and new.proof_url not like auth.uid()::text || '/%' then
    raise exception 'Payment proof must be your own upload' using errcode = '42501';
  end if;

  if tg_op = 'INSERT' then
    new := jsonb_populate_record(new, jsonb_build_object(
      'operator_payout_amount', null, 'payout_status', null, 'verified_at', null, 'verified_by', null));
  elsif (to_jsonb(new) - v_editable) is distinct from (to_jsonb(old) - v_editable) then
    raise exception 'Only the payment proof can be changed' using errcode = '42501';
  end if;
  return new;
end;
$$;

-- 12b. Local business bookings: deposit and item prices from the business's
-- own listing; guests can upload proof or cancel, nothing else.
create or replace function public.guard_local_booking()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_owner uuid;
  v_percent numeric;
  v_item record;
  v_line record;
  v_el jsonb;
  v_qty integer;
  v_total numeric;
  v_items jsonb := '[]'::jsonb;
  v_editable text[] := array['payment_proof_path', 'payment_status', 'status', 'updated_at'];
begin
  if auth.uid() is null or coalesce(auth.role(), '') = 'service_role' or public.is_admin_caller() then
    return new;
  end if;
  select profile_id, coalesce(advance_payment_percent, 50) into v_owner, v_percent
    from public.local_businesses where id = new.business_id;
  if auth.uid() = v_owner then
    -- The business manages its own bookings, but a proof is always the guest's upload.
    if tg_op = 'UPDATE' and new.payment_proof_path is distinct from old.payment_proof_path
       and new.payment_proof_path is not null
       and new.payment_proof_path not like new.customer_id::text || '/%' then
      raise exception 'Payment proof must be the guest''s own upload' using errcode = '42501';
    end if;
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.customer_id is distinct from auth.uid() then
      raise exception 'You can only book for yourself' using errcode = '42501';
    end if;
    select price, has_breakfast_addon, breakfast_addon_price into v_item
      from public.local_business_items where id = new.item_id and business_id = new.business_id;
    if not found then
      raise exception 'That item isn''t offered by this business' using errcode = '42501';
    end if;
    v_total := coalesce(v_item.price, 0);
    for v_el in select * from jsonb_array_elements(coalesce(to_jsonb(new.order_items), '[]'::jsonb)) loop
      v_qty := least(greatest(coalesce((v_el ->> 'quantity')::integer, 0), 0), 50);
      continue when v_qty = 0;
      if v_el ->> 'item_id' = 'breakfast' then
        if not coalesce(v_item.has_breakfast_addon, false) then
          raise exception 'Breakfast isn''t offered with this room' using errcode = '42501';
        end if;
        v_items := v_items || jsonb_build_object('item_id', 'breakfast', 'name', 'Breakfast',
                                                 'price', v_item.breakfast_addon_price, 'quantity', v_qty);
        v_total := v_total + coalesce(v_item.breakfast_addon_price, 0) * v_qty;
      else
        select id, name, price into v_line
          from public.local_business_items
          where id = (v_el ->> 'item_id')::uuid and business_id = new.business_id;
        if not found then
          raise exception 'An ordered item isn''t offered by this business' using errcode = '42501';
        end if;
        v_items := v_items || jsonb_build_object('item_id', v_line.id, 'name', v_line.name,
                                                 'price', v_line.price, 'quantity', v_qty);
        v_total := v_total + coalesce(v_line.price, 0) * v_qty;
      end if;
    end loop;
    new := jsonb_populate_record(new, jsonb_build_object(
      'order_items', v_items,
      'deposit_amount', round(v_total * v_percent / 100.0),
      'status', 'pending',
      'payment_status', 'unpaid'));
    return new;
  end if;

  -- Guest updates: upload payment proof, or cancel. Nothing else.
  if new.customer_id is distinct from auth.uid() then
    raise exception 'Not your booking' using errcode = '42501';
  end if;
  if (to_jsonb(new) - v_editable) is distinct from (to_jsonb(old) - v_editable) then
    raise exception 'Only payment proof or cancellation can be changed' using errcode = '42501';
  end if;
  if new.payment_status is distinct from old.payment_status and new.payment_status <> 'pending_proof' then
    raise exception 'Only the business can mark a deposit as paid' using errcode = '42501';
  end if;
  if new.payment_proof_path is distinct from old.payment_proof_path
     and new.payment_proof_path not like auth.uid()::text || '/%' then
    raise exception 'Payment proof must be your own upload' using errcode = '42501';
  end if;
  if new.status is distinct from old.status and new.status <> 'cancelled' then
    raise exception 'Only the business can confirm a booking' using errcode = '42501';
  end if;
  return new;
end;
$$;

-- 12c. Older guide/agency payments: the payer can upload proof but never mark
-- the deposit as paid (only the guide/operator who received it can).
create or replace function public.guard_legacy_payment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or coalesce(auth.role(), '') = 'service_role' or public.is_admin_caller() then
    return new;
  end if;
  -- The guide/agency who was paid may confirm it, but not re-point the row.
  if tg_op = 'UPDATE' and auth.uid() = old.guide_id and auth.uid() is distinct from old.tourist_id then
    if new.tourist_id is distinct from old.tourist_id or new.guide_id is distinct from old.guide_id
       or new.amount is distinct from old.amount or new.proof_url is distinct from old.proof_url then
      raise exception 'Only the payment status can be changed' using errcode = '42501';
    end if;
    return new;
  end if;
  -- Everyone else is the payer, acting on their own row only.
  if new.tourist_id is distinct from auth.uid() or (tg_op = 'UPDATE' and old.tourist_id is distinct from auth.uid()) then
    raise exception 'You can only record your own payment' using errcode = '42501';
  end if;
  if new.status is distinct from 'pending_proof' then
    raise exception 'Only the person you paid can confirm the payment' using errcode = '42501';
  end if;
  if tg_op = 'UPDATE' and (new.amount is distinct from old.amount or new.guide_id is distinct from old.guide_id) then
    raise exception 'The payment amount can''t be changed' using errcode = '42501';
  end if;
  if new.proof_url is not null and (tg_op = 'INSERT' or new.proof_url is distinct from old.proof_url)
     and new.proof_url not like auth.uid()::text || '/%' then
    raise exception 'Payment proof must be your own upload' using errcode = '42501';
  end if;
  return new;
end;
$$;

create or replace function public.guard_legacy_booking_payment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or coalesce(auth.role(), '') = 'service_role' or public.is_admin_caller() then
    return new;
  end if;
  if auth.uid() = old.tourist_id and auth.uid() is distinct from old.agency_id then
    if new.payment_status is distinct from old.payment_status and new.payment_status <> 'pending_proof' then
      raise exception 'Only the operator can mark a deposit as paid' using errcode = '42501';
    end if;
    if new.deposit_paid is distinct from old.deposit_paid then
      raise exception 'Only the operator can mark a deposit as paid' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

-- Attach each guard only where the table has the columns it relies on, so
-- this file still runs if part of the schema differs.
do $$
declare
  spec record;
begin
  for spec in
    select * from (values
      ('itinerary_payments', 'guard_itinerary_payment', 'insert or update',
        array['tourist_id', 'itinerary_id', 'amount', 'currency', 'operator_id', 'status'], null::text[], null::text[]),
      ('local_bookings', 'guard_local_booking', 'insert or update',
        array['customer_id', 'business_id', 'item_id', 'order_items', 'deposit_amount', 'status', 'payment_status'],
        array['local_businesses.profile_id', 'local_businesses.advance_payment_percent'],
        array['local_business_items.price', 'local_business_items.has_breakfast_addon', 'local_business_items.breakfast_addon_price', 'local_business_items.name', 'local_business_items.business_id']),
      ('payments', 'guard_legacy_payment', 'insert or update',
        array['tourist_id', 'guide_id', 'amount', 'status', 'proof_url'], null, null),
      ('bookings', 'guard_legacy_booking_payment', 'update',
        array['tourist_id', 'agency_id', 'payment_status', 'deposit_paid'], null, null)
    ) as t(tbl, fn, events, cols, extra1, extra2)
  loop
    if to_regclass('public.' || spec.tbl) is null
       or (select count(*) from information_schema.columns
           where table_schema = 'public' and table_name = spec.tbl and column_name = any(spec.cols)) < cardinality(spec.cols)
       or (select count(*) from unnest(coalesce(spec.extra1, '{}') || coalesce(spec.extra2, '{}')) as c(ref)
           where not exists (select 1 from information_schema.columns
                             where table_schema = 'public'
                               and table_name = split_part(c.ref, '.', 1)
                               and column_name = split_part(c.ref, '.', 2))) > 0 then
      raise notice 'Skipped % guard: % table or columns not found', spec.fn, spec.tbl;
      continue;
    end if;
    execute format('drop trigger if exists %I on public.%I', spec.fn, spec.tbl);
    execute format('create trigger %I before %s on public.%I for each row execute function public.%I()',
                   spec.fn, spec.events, spec.tbl, spec.fn);
  end loop;
end $$;

-- ── 13. Who can open a payment screenshot ───────────────────────────────────
-- The payment-proofs bucket is private now, so a screenshot opens only through
-- a short-lived link, and only for: the person who uploaded it (files sit in a
-- folder named after their account), an admin, the guide/agency on that
-- payment, or the business on that local booking. Access is worked out from
-- where the file sits, so nobody can gain access by pointing their own
-- booking at someone else's file. (Older rows saved a long-lived link instead
-- of a path; the website re-signs those from their path.)
drop policy if exists "jib payment proofs read" on storage.objects;
drop policy if exists "jib payment proofs upload" on storage.objects;
create policy "jib payment proofs upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'payment-proofs' and (storage.foldername(name))[1] = auth.uid()::text);
do $$
declare
  v_parts text[] := array[
    '(storage.foldername(name))[1] = auth.uid()::text',
    'public.is_admin_caller()'];
begin
  -- Guide/agency payments: the payee, for a proof in the payer's own folder.
  if (select count(*) from information_schema.columns where table_schema = 'public'
      and table_name = 'payments' and column_name in ('proof_url', 'guide_id', 'tourist_id')) = 3 then
    v_parts := array_append(v_parts,
      'exists (select 1 from public.payments p where p.guide_id = auth.uid() '
      'and p.tourist_id::text = (storage.foldername(name))[1] '
      'and (p.proof_url = storage.objects.name '
      '     or p.proof_url like ''%/object/sign/payment-proofs/'' || storage.objects.name || ''?%''))');
  end if;
  if (select count(*) from information_schema.columns where table_schema = 'public'
      and table_name = 'local_bookings' and column_name in ('business_id', 'customer_id')) = 2
     and to_regclass('public.local_businesses') is not null then
    -- Local bookings, current layout <guest>/<booking>/file: the business.
    v_parts := array_append(v_parts,
      'exists (select 1 from public.local_bookings b join public.local_businesses lb on lb.id = b.business_id '
      'where b.id::text = (storage.foldername(name))[2] and b.customer_id::text = (storage.foldername(name))[1] '
      'and lb.profile_id = auth.uid())');
    -- Local bookings, older layout <booking>/file: the guest and the business.
    v_parts := array_append(v_parts,
      'exists (select 1 from public.local_bookings b join public.local_businesses lb on lb.id = b.business_id '
      'where b.id::text = (storage.foldername(name))[1] and auth.uid() in (b.customer_id, lb.profile_id))');
  end if;
  execute format(
    'create policy "jib payment proofs read" on storage.objects for select to authenticated '
    'using (bucket_id = %L and (%s))',
    'payment-proofs', array_to_string(v_parts, ' or '));
end $$;

-- ── 13b. Businesses can't mark themselves verified ───────────────────────────
-- Only an admin (through the website's admin page) approves or rejects a
-- local business; owners can only (re)submit it as pending.
create or replace function public.guard_local_business_verification()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or coalesce(auth.role(), '') = 'service_role' or public.is_admin_caller() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.verification_status := 'pending';
  elsif new.verification_status is distinct from old.verification_status
        and new.verification_status is distinct from 'pending' then
    raise exception 'Only an admin can approve or reject a business' using errcode = '42501';
  end if;
  return new;
end;
$$;
do $$
begin
  if exists (select 1 from information_schema.columns where table_schema = 'public'
             and table_name = 'local_businesses' and column_name = 'verification_status') then
    drop trigger if exists guard_local_business_verification on public.local_businesses;
    create trigger guard_local_business_verification before insert or update on public.local_businesses
      for each row execute function public.guard_local_business_verification();
  end if;
end $$;

-- ── 14. Suspicious-activity log ─────────────────────────────────────────────
-- The website records refused requests here: calls from other sites, rate
-- limits hit, failed captchas, the contact-form bot trap, bad sign-in tokens,
-- non-admins calling admin routes, and people asking about bookings that
-- aren't theirs. Only admins can read it; only the website's server can write.
create table if not exists public.security_events (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  kind text not null,
  route text,
  ip text,
  user_id uuid,
  user_agent text,
  detail jsonb not null default '{}'::jsonb
);
create index if not exists security_events_created_at_idx on public.security_events (created_at desc);
create index if not exists security_events_ip_idx on public.security_events (ip, created_at desc);
alter table public.security_events enable row level security;
revoke all on public.security_events from anon, authenticated;
grant select on public.security_events to authenticated;
drop policy if exists "Admins read security events" on public.security_events;
create policy "Admins read security events" on public.security_events
  for select to authenticated using (public.is_admin_caller());

-- A quick summary for admins: the IPs and accounts refused most in the last
-- day. Run: select * from public.security_events_last_day;
create or replace view public.security_events_last_day
with (security_invoker = true) as
select kind, ip, user_id, count(*) as times, max(created_at) as last_seen
from public.security_events
where created_at > now() - interval '1 day'
group by kind, ip, user_id
order by times desc;
grant select on public.security_events_last_day to authenticated;

-- Keep 90 days of it (old rows are cleared now and then as new ones arrive).
create or replace function public.prune_security_events()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if random() < 0.02 then
    delete from public.security_events where created_at < now() - interval '90 days';
  end if;
  return null;
end;
$$;
revoke all on function public.prune_security_events() from public, anon, authenticated;
drop trigger if exists prune_security_events on public.security_events;
create trigger prune_security_events after insert on public.security_events
  for each statement execute function public.prune_security_events();

-- ── 15. Operators stay hidden until an admin approves them ───────────────────
-- A new operator's listing starts as 'pending' and only an admin's approval
-- (on the website's verification page) makes it 'active'. Listings of
-- operators who aren't approved yet are hidden now, and travellers can only
-- read active listings (operators always see their own; admins see all).
create or replace function public.guard_listing_status()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or coalesce(auth.role(), '') = 'service_role' or public.is_admin_caller() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.status := 'pending';
  elsif new.status is distinct from old.status and new.status is distinct from 'pending' then
    raise exception 'Only an admin can approve a listing' using errcode = '42501';
  end if;
  return new;
end;
$$;

do $$
declare
  spec record;
begin
  for spec in select * from (values ('agency_listings', 'profile_id'), ('guide_listings', 'user_id')) as t(tbl, owner_col) loop
    if (select count(*) from information_schema.columns where table_schema = 'public'
        and table_name = spec.tbl and column_name in ('status', spec.owner_col)) < 2 then
      raise notice 'Skipped listing guard: %.status or %.% not found', spec.tbl, spec.tbl, spec.owner_col;
      continue;
    end if;
    execute format('drop trigger if exists guard_listing_status on public.%I', spec.tbl);
    execute format('create trigger guard_listing_status before insert or update on public.%I '
                   'for each row execute function public.guard_listing_status()', spec.tbl);
    -- Hide listings that went live before their owner was approved.
    execute format(
      'update public.%I l set status = ''pending'' where l.status = ''active'' and not exists ('
      'select 1 from public.profiles p where p.id = l.%I and p.verification_status = ''approved'')',
      spec.tbl, spec.owner_col);
  end loop;

  -- Travellers can read only active operator listings. Added as a
  -- restrictive rule, so it narrows whatever read rules already exist.
  if exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
             where n.nspname = 'public' and c.relname = 'agency_listings' and c.relrowsecurity) then
    drop policy if exists "Only approved operators are visible" on public.agency_listings;
    create policy "Only approved operators are visible" on public.agency_listings
      as restrictive for select
      using (status = 'active' or profile_id = auth.uid() or public.is_admin_caller());
  else
    raise notice 'agency_listings not found, or its row-level security is off (the CHECK script flags that)';
  end if;
end $$;

commit;
