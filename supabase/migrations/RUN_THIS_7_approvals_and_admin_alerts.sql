-- RUN_THIS_7: approvals that actually take effect, and admin alerts.
-- Paste the whole file into Supabase → SQL Editor → Run. Safe to run twice.
--
-- 1. When an admin approves an operator or guide, the website also switches
--    their public listing (and a guide's link to their operator) to active.
--    The database had no rule letting an admin change those rows, so the
--    change was silently ignored: approved operators stayed hidden and their
--    guide code didn't work. This adds admin-only edit rules.
-- 2. Listings of operators and guides who are already approved are switched
--    to active now.
-- 3. Admins get an in-app notification (the bell, on the website and in the
--    app) for new feedback, trip requests ("Plan my trip") and contact
--    messages — whether they came from the website or the app.

begin;

-- ── 1. Admins can update listings and operator–guide links ──────────────────
do $$
declare
  t text;
begin
  foreach t in array array['agency_listings', 'guide_listings', 'agency_guides'] loop
    if to_regclass('public.' || t) is null then
      raise notice 'Skipped %: table not found', t;
      continue;
    end if;
    execute format('drop policy if exists "Admins can update %s" on public.%I', t, t);
    execute format(
      'create policy "Admins can update %s" on public.%I for update to authenticated '
      'using (public.is_admin_caller()) with check (public.is_admin_caller())', t, t);
  end loop;
end $$;

-- ── 2. Activate listings of people who are already approved ─────────────────
do $$
begin
  if to_regclass('public.agency_listings') is not null then
    update public.agency_listings l set status = 'active'
      where l.status = 'pending'
        and exists (select 1 from public.profiles p
                    where p.id = l.profile_id and p.verification_status = 'approved');
  end if;
  if to_regclass('public.guide_listings') is not null then
    update public.guide_listings l set status = 'active'
      where l.status = 'pending'
        and exists (select 1 from public.profiles p
                    where p.id = l.user_id and p.verification_status = 'approved');
  end if;
end $$;

-- ── 3. In-app alerts to admins ──────────────────────────────────────────────
create or replace function public.notify_admins_of_new_row()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  r jsonb := to_jsonb(new);
  v_title text;
  v_message text;
  v_link text;
begin
  if tg_table_name = 'feedback' then
    v_title := 'New feedback';
    v_message := coalesce(nullif(r ->> 'user_name', ''), 'Someone') || ': ' || left(coalesce(r ->> 'message', ''), 200);
    v_link := '/admin?tab=feedback';
  elsif tg_table_name = 'itinerary_requests' then
    v_title := 'New trip request';
    v_message := 'A traveller asked us to plan a trip'
      || coalesce(' — ' || left(nullif(r ->> 'notes', ''), 160), '') || '.';
    v_link := '/admin/itineraries';
  elsif tg_table_name = 'contact_messages' then
    v_title := 'New contact message';
    v_message := coalesce(nullif(r ->> 'name', ''), 'Someone') || ': ' || left(coalesce(r ->> 'message', ''), 200);
    v_link := '/admin?tab=contact';
  else
    return null;
  end if;

  insert into public.notifications (user_id, title, message, type, link)
    select p.id, v_title, v_message, 'info', v_link
    from public.profiles p
    where p.is_admin = true;
  return null;
exception when others then
  -- An alert must never stop the feedback / request / message being saved.
  raise warning 'notify_admins_of_new_row: %', sqlerrm;
  return null;
end;
$$;

revoke all on function public.notify_admins_of_new_row() from public, anon, authenticated;

do $$
declare
  t text;
begin
  foreach t in array array['feedback', 'itinerary_requests', 'contact_messages'] loop
    if to_regclass('public.' || t) is null then
      raise notice 'Skipped alert on %: table not found', t;
      continue;
    end if;
    execute format('drop trigger if exists notify_admins_of_new_row on public.%I', t);
    execute format('create trigger notify_admins_of_new_row after insert on public.%I '
                   'for each row execute function public.notify_admins_of_new_row()', t);
  end loop;
end $$;

commit;
