-- RUN_THIS_8: names in chats and bookings, guide approvals, more admin alerts.
-- Paste the whole file into Supabase → SQL Editor → Run. Safe to run twice.
-- Needs RUN_THIS_7 first.
--
-- 1. Operators and guides saw "User" instead of a traveller's name in Messages
--    and bookings: the name lookup only returns guides and operators, to keep
--    travellers private. This adds a lookup that returns a name and photo
--    only to people who already share a conversation, a booking or an
--    operator–guide link with that person (admins see everyone).
-- 2. Approving a guide didn't make their guide listing public: admins
--    couldn't even read a listing that was still pending. Admins can now read
--    them, and guides who are already approved are made public.
-- 3. Admins get an in-app alert when: someone uploads an ID for checking, an
--    operator applies to run a trip, an operator sends an itinerary for review,
--    or a traveller uploads proof of payment.

begin;

-- ── 1. Names for people you're already in touch with ─────────────────────────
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
                    or (b.tourist_id = auth.uid() and b.operator_id = p.id))
      or exists (select 1 from public.bookings b
                 where (b.agency_id = auth.uid() and b.tourist_id = p.id)
                    or (b.tourist_id = auth.uid() and b.agency_id = p.id))
      or exists (select 1 from public.agency_guides g
                 where (g.agency_id = auth.uid() and g.guide_id = p.id)
                    or (g.guide_id = auth.uid() and g.agency_id = p.id))
    );
$$;

revoke all on function public.get_contact_profiles(uuid[]) from public, anon;
grant execute on function public.get_contact_profiles(uuid[]) to authenticated;

-- ── 2. Admins can read guide listings and operator–guide links ──────────────
do $$
declare
  t text;
begin
  foreach t in array array['guide_listings', 'agency_guides', 'agency_listings'] loop
    if to_regclass('public.' || t) is null then continue; end if;
    execute format('drop policy if exists "Admins can view %s" on public.%I', t, t);
    execute format('create policy "Admins can view %s" on public.%I for select to authenticated '
                   'using (public.is_admin_caller())', t, t);
  end loop;
end $$;

do $$
begin
  if to_regclass('public.guide_listings') is not null then
    update public.guide_listings l set status = 'active'
      where l.status = 'pending'
        and exists (select 1 from public.profiles p
                    where p.id = l.user_id and p.verification_status = 'approved');
  end if;
end $$;

-- ── 3. More admin alerts ────────────────────────────────────────────────────
create or replace function public.notify_admins(p_title text, p_message text, p_link text)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.notifications (user_id, title, message, type, link)
  select p.id, p_title, p_message, 'info', p_link
  from public.profiles p
  where p.is_admin = true;
$$;
revoke all on function public.notify_admins(text, text, text) from public, anon, authenticated;

-- The RUN_THIS_7 alert, now without a doubled full stop.
create or replace function public.notify_admins_of_new_row()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  r jsonb := to_jsonb(new);
  v_notes text := nullif(btrim(coalesce(r ->> 'notes', '')), '');
begin
  if tg_table_name = 'feedback' then
    perform public.notify_admins('New feedback',
      coalesce(nullif(r ->> 'user_name', ''), 'Someone') || ': ' || left(coalesce(r ->> 'message', ''), 200),
      '/admin?tab=feedback');
  elsif tg_table_name = 'itinerary_requests' then
    perform public.notify_admins('New trip request',
      'A traveller asked us to plan a trip' || coalesce(': ' || left(v_notes, 160), '.'),
      '/admin/itineraries');
  elsif tg_table_name = 'contact_messages' then
    perform public.notify_admins('New contact message',
      coalesce(nullif(r ->> 'name', ''), 'Someone') || ': ' || left(coalesce(r ->> 'message', ''), 200),
      '/admin?tab=contact');
  end if;
  return null;
exception when others then
  raise warning 'notify_admins_of_new_row: %', sqlerrm;
  return null;
end;
$$;

create or replace function public.notify_admins_of_work()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  r jsonb := to_jsonb(new);
  o jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) else '{}'::jsonb end;
  v_name text;
  v_title text;
begin
  if tg_table_name = 'profiles' then
    -- A new ID document was uploaded for checking.
    if coalesce(r ->> 'verification_document_path', '') <> ''
       and (r ->> 'verification_document_path') is distinct from (o ->> 'verification_document_path')
       and coalesce(r ->> 'verification_status', 'pending') = 'pending' then
      perform public.notify_admins('ID to check',
        coalesce(nullif(r ->> 'full_name', ''), 'Someone') || ' uploaded a document for verification.',
        '/admin/verifications');
    end if;
  elsif tg_table_name = 'itinerary_operators' then
    if tg_op = 'INSERT' and coalesce(r ->> 'status', 'pending') = 'pending' then
      select full_name into v_name from public.profiles where id = (r ->> 'operator_id')::uuid;
      select title into v_title from public.itineraries where id = (r ->> 'itinerary_id')::uuid;
      perform public.notify_admins('New application to run a trip',
        coalesce(v_name, 'An operator') || ' applied to run "' || coalesce(v_title, 'a trip') || '".',
        '/admin?tab=overview');
    end if;
  elsif tg_table_name = 'itineraries' then
    if (r ->> 'status') = 'pending_review' and (o ->> 'status') is distinct from 'pending_review' then
      select full_name into v_name from public.profiles where id = (r ->> 'created_by')::uuid;
      perform public.notify_admins('Itinerary to review',
        coalesce(v_name, 'An operator') || ' sent "' || coalesce(r ->> 'title', 'an itinerary') || '" for review.',
        '/admin?tab=overview');
    end if;
  elsif tg_table_name = 'itinerary_payments' then
    if coalesce(r ->> 'proof_url', '') <> '' and (r ->> 'proof_url') is distinct from (o ->> 'proof_url') then
      select full_name into v_name from public.profiles where id = (r ->> 'tourist_id')::uuid;
      select title into v_title from public.itineraries where id = (r ->> 'itinerary_id')::uuid;
      perform public.notify_admins('Payment proof to check',
        coalesce(v_name, 'A traveller') || ' uploaded proof of payment for "' || coalesce(v_title, 'a trip') || '".',
        '/admin/payments');
    end if;
  end if;
  return null;
exception when others then
  raise warning 'notify_admins_of_work: %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.notify_admins_of_work() from public, anon, authenticated;

do $$
declare
  t text;
begin
  foreach t in array array['profiles', 'itinerary_operators', 'itineraries', 'itinerary_payments'] loop
    if to_regclass('public.' || t) is null then
      raise notice 'Skipped alert on %: table not found', t;
      continue;
    end if;
    execute format('drop trigger if exists notify_admins_of_work on public.%I', t);
    execute format('create trigger notify_admins_of_work after insert or update on public.%I '
                   'for each row execute function public.notify_admins_of_work()', t);
  end loop;
end $$;

commit;
