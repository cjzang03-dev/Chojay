-- RUN_THIS_21: email people about their notifications.
-- Paste the whole file into Supabase → SQL Editor → Run. Safe to run twice.
--
-- Until now most events only showed up on the bell inside the website and the
-- app. After this, everyone also gets an email for them, whether the event
-- happened on the website or in the app:
--   * new booking request, booking confirmed / declined / cancelled
--   * new chat message (at most one email per conversation every 30 minutes)
--   * new group chat message (this also adds the notification itself, which
--     group chats didn't have; at most one per group every 30 minutes)
--   * a guide assigned or requested, a guide joining an operator's team
--   * admin alerts: new trip request or "Suggest a trip", new direct booking,
--     package sent for review, ID document to check, payment proof, feedback,
--     contact messages
--
-- How it works: when a notification is saved, the database asks the website
-- (/api/notification-email) to send the email. The website can only send the
-- email this database agrees to (claim_notification_email below):
--   * the notification is new and hasn't been emailed before;
--   * the sender and the person receiving it are actually connected (a chat,
--     a booking, the same team) or one of them is an admin, so an account
--     can't use notifications to email strangers;
--   * one sender can cause at most 20 emails an hour.
-- Emails are sent only if the website has an email key (RESEND_API_KEY in
-- Vercel), as for the emails it already sends.

begin;

-- Lets the database make web requests. On Supabase this is the "pg_net"
-- extension (Database → Extensions); this turns it on if it is off.
create extension if not exists pg_net;

alter table public.notifications add column if not exists emailed_at timestamptz;

-- ── 1. Admin alert for direct bookings (website and app) ────────────────────
create or replace function public.notify_admins_of_booking()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_tourist text;
  v_operator text;
  v_title text;
begin
  select full_name into v_tourist from public.profiles where id = new.tourist_id;
  select full_name into v_operator from public.profiles where id = new.operator_id;
  select title into v_title from public.itineraries where id = new.itinerary_id;
  perform public.notify_admins('New direct booking',
    coalesce(v_tourist, 'A traveller') || ' asked ' || coalesce(v_operator, 'an operator')
      || ' to run "' || coalesce(v_title, 'a trip') || '"'
      || coalesce(' from ' || to_char(new.travel_start_date, 'DD Mon YYYY'), '') || '.',
    '/admin?tab=overview');
  return null;
exception when others then
  raise warning 'notify_admins_of_booking: %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.notify_admins_of_booking() from public, anon, authenticated;

drop trigger if exists notify_admins_of_booking on public.itinerary_bookings;
create trigger notify_admins_of_booking after insert on public.itinerary_bookings
  for each row execute function public.notify_admins_of_booking();

-- ── 1b. Group chat messages (website) ────────────────────────────────────────
-- Until now a group message told nobody. Now the other members get a
-- notification (and so an email), at most one per group every 30 minutes
-- each, so a busy group doesn't flood anyone.
create or replace function public.notify_group_of_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_group text;
  v_sender text;
  v_title text;
  r record;
begin
  -- Only real members speaking as themselves.
  if auth.uid() is not null and new.sender_id is distinct from auth.uid() then return null; end if;
  if not exists (select 1 from public.group_members
                 where group_id = new.group_id and user_id = new.sender_id) then
    return null;
  end if;
  -- The automatic "… created this group. Welcome!" message: members were
  -- already told "Added to group".
  if coalesce(new.content, '') like '% created this group. Welcome!' then return null; end if;

  select coalesce(nullif(trim(to_jsonb(g) ->> 'name'), ''), 'your group') into v_group
    from public.group_conversations g where g.id = new.group_id;
  select coalesce(nullif(trim(full_name), ''), 'Someone') into v_sender
    from public.profiles where id = new.sender_id;
  v_title := left('New message in ' || coalesce(v_group, 'your group'), 150);

  for r in select distinct m.user_id from public.group_members m
           where m.group_id = new.group_id and m.user_id is not null
             and m.user_id is distinct from new.sender_id loop
    continue when exists (select 1 from public.notifications n
                          where n.user_id = r.user_id and n.title = v_title
                            and n.created_at > now() - interval '30 minutes');
    begin
      insert into public.notifications (user_id, title, message, type)
      values (r.user_id, v_title,
              left(coalesce(v_sender, 'Someone') || ': ' || coalesce(new.content, ''), 160),
              'message');
    exception when others then
      raise warning 'notify_group_of_message: %', sqlerrm;
    end;
  end loop;
  return null;
exception when others then
  raise warning 'notify_group_of_message: %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.notify_group_of_message() from public, anon, authenticated;

do $$
begin
  if to_regclass('public.group_messages') is not null then
    drop trigger if exists notify_group_of_message on public.group_messages;
    create trigger notify_group_of_message after insert on public.group_messages
      for each row execute function public.notify_group_of_message();
  end if;
end $$;

-- ── 2. Who may cause an email to whom ───────────────────────────────────────
create or replace function public.notification_email_allowed(p_sender uuid, p_recipient uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  -- Made by the website's server, an admin, or the database itself.
  if p_sender is null or p_sender = p_recipient then
    return true;
  end if;
  if exists (select 1 from public.profiles
             where id in (p_sender, p_recipient) and coalesce(is_admin, false)) then
    return true;
  end if;
  -- A chat between them.
  if exists (select 1 from public.conversations
             where (participant_1 = p_sender and participant_2 = p_recipient)
                or (participant_1 = p_recipient and participant_2 = p_sender)) then
    return true;
  end if;
  -- An itinerary booking between them (traveller, operator, assigned guide).
  if exists (select 1 from public.itinerary_bookings
             where (p_sender in (tourist_id, operator_id, guide_id))
               and (p_recipient in (tourist_id, operator_id, guide_id))) then
    return true;
  end if;
  -- A traveller who booked an operator, writing to one of that operator's guides.
  if exists (select 1 from public.itinerary_bookings b
             join public.agency_guides g on g.agency_id = b.operator_id
             where b.tourist_id = p_sender and g.guide_id = p_recipient) then
    return true;
  end if;
  -- The same operator's team (including pending invitations).
  if exists (select 1 from public.agency_guides
             where (agency_id = p_sender and guide_id = p_recipient)
                or (agency_id = p_recipient and guide_id = p_sender)) then
    return true;
  end if;
  -- A direct (older-style) booking between them; guide_id there is a guide listing.
  if exists (select 1 from public.bookings b
             left join public.guide_listings gl on gl.id = b.guide_id
             where (p_sender in (b.tourist_id, b.agency_id, gl.user_id))
               and (p_recipient in (b.tourist_id, b.agency_id, gl.user_id))) then
    return true;
  end if;
  -- The same group chat.
  if exists (select 1 from public.group_members a
             join public.group_members b on b.group_id = a.group_id
             where a.user_id = p_sender and b.user_id = p_recipient) then
    return true;
  end if;
  return false;
end;
$$;
revoke all on function public.notification_email_allowed(uuid, uuid) from public, anon, authenticated;

-- ── 3. Claim one notification's email (called by the website's server) ──────
create or replace function public.claim_notification_email(p_id uuid)
returns table (email text, title text, message text, link text)
language plpgsql
security definer
set search_path = public
as $$
declare
  n public.notifications%rowtype;
  v_email text;
begin
  select * into n from public.notifications where id = p_id;
  if not found or n.emailed_at is not null then
    return;
  end if;
  if coalesce((to_jsonb(n) ->> 'created_at')::timestamptz, now()) < now() - interval '15 minutes' then
    return;
  end if;
  if not public.notification_email_allowed(n.created_by, n.user_id) then
    return;
  end if;
  -- Chat: one email per conversation every 30 minutes.
  if coalesce(to_jsonb(n) ->> 'type', '') = 'message' and exists (
       select 1 from public.notifications m
       where m.user_id = n.user_id and m.title = n.title
         and m.emailed_at > now() - interval '30 minutes') then
    return;
  end if;
  -- At most 20 emails an hour caused by one account.
  if n.created_by is not null and (
       select count(*) from public.notifications m
       where m.created_by = n.created_by and m.emailed_at > now() - interval '1 hour') >= 20 then
    return;
  end if;

  update public.notifications set emailed_at = now() where id = p_id and emailed_at is null;
  if not found then
    return;  -- another request claimed it first
  end if;
  -- The profile's email, or else the address they sign in with.
  select coalesce(nullif(trim(p.email), ''),
                  (select u.email from auth.users u where u.id = n.user_id))
    into v_email from public.profiles p where p.id = n.user_id;
  if v_email is null then
    select u.email into v_email from auth.users u where u.id = n.user_id;
  end if;
  if v_email is null or v_email = '' then
    return;
  end if;
  return query select v_email, n.title, n.message, to_jsonb(n) ->> 'link';
end;
$$;
revoke all on function public.claim_notification_email(uuid) from public, anon, authenticated;
grant execute on function public.claim_notification_email(uuid) to service_role;

-- ── 4. Ask the website to send the email when a notification is saved ───────
create or replace function public.email_new_notification()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform net.http_post(
    url := 'https://www.journeyinbhutan.com/api/notification-email',
    body := jsonb_build_object('id', new.id),
    headers := '{"Content-Type": "application/json"}'::jsonb,
    timeout_milliseconds := 5000
  );
  return null;
exception when others then
  -- Never let an email problem stop the notification itself.
  raise warning 'email_new_notification: %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.email_new_notification() from public, anon, authenticated;

drop trigger if exists email_new_notification on public.notifications;
create trigger email_new_notification after insert on public.notifications
  for each row execute function public.email_new_notification();

commit;

-- Check: should show 4 rows (three triggers and the pg_net extension).
select 'trigger' as kind, tgname as name from pg_trigger
  where tgname in ('email_new_notification', 'notify_admins_of_booking', 'notify_group_of_message')
union all
select 'extension', extname from pg_extension where extname = 'pg_net';
