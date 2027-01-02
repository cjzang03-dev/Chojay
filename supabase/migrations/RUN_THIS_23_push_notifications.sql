-- RUN_THIS_23: phone notifications (pop-ups on the phone's screen).
-- Paste the whole file into Supabase → SQL Editor → Run. Safe to run twice.
-- Needs RUN_THIS_21 (already run).
--
-- When someone signs in to the Android app, the app saves that phone's
-- Firebase address ("token") with register_push_token below. When a
-- notification is saved for them, the database already asks the website to
-- email it (RUN_THIS_21); the website now also asks claim_notification_push
-- for that person's phones and sends the pop-up through Firebase.
--
-- Privacy:
--   * The list of phones can't be read or changed by anyone from the website
--     or the app; only these functions and the website's server use it.
--   * A phone notification only ever goes to the phones of the person the
--     notification is for, and only between people who are connected (the
--     same rule as the emails), once, and while it's fresh.
--   * Signing out removes the phone, so the next person to use it doesn't
--     get the previous person's notifications.

begin;

create table if not exists public.push_tokens (
  token text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  platform text not null default 'android',
  updated_at timestamptz not null default now()
);
create index if not exists push_tokens_user_id on public.push_tokens (user_id);
alter table public.push_tokens enable row level security;
-- No rules for visitors or signed-in users: nobody can read or edit this
-- table directly. (The functions below and the website's server can.)
revoke all on public.push_tokens from anon, authenticated;

alter table public.notifications add column if not exists pushed_at timestamptz;

-- ── 1. The app saves this phone for the signed-in person ───────────────────
create or replace function public.register_push_token(p_token text, p_platform text default 'android')
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'Please sign in first.';
  end if;
  if p_token is null or length(p_token) < 20 or length(p_token) > 4096 or p_token ~ '\s' then
    raise exception 'Invalid phone token.';
  end if;
  -- A phone belongs to whoever signed in on it last.
  insert into public.push_tokens (token, user_id, platform, updated_at)
  values (p_token, v_me, left(coalesce(nullif(p_platform, ''), 'android'), 20), now())
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform, updated_at = now();
  -- Keep each account's 10 most recent phones.
  delete from public.push_tokens
  where user_id = v_me
    and token not in (select token from public.push_tokens
                      where user_id = v_me order by updated_at desc limit 10);
end;
$$;
revoke all on function public.register_push_token(text, text) from public, anon;
grant execute on function public.register_push_token(text, text) to authenticated;

-- ── 2. Signing out removes this phone (only your own) ──────────────────────
create or replace function public.unregister_push_token(p_token text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from public.push_tokens where token = p_token and user_id = auth.uid();
end;
$$;
revoke all on function public.unregister_push_token(text) from public, anon;
grant execute on function public.unregister_push_token(text) to authenticated;

-- ── 3. Which phones get a notification (called by the website's server) ────
create or replace function public.claim_notification_push(p_id uuid)
returns table (token text, title text, message text, kind text)
language plpgsql
security definer
set search_path = public
as $$
declare
  n public.notifications%rowtype;
  v_kind text;
  v_text text;
begin
  select * into n from public.notifications where id = p_id;
  if not found or n.pushed_at is not null then
    return;
  end if;
  if coalesce((to_jsonb(n) ->> 'created_at')::timestamptz, now()) < now() - interval '15 minutes' then
    return;
  end if;
  -- Same rule as the emails: only between people who are connected.
  if not public.notification_email_allowed(n.created_by, n.user_id) then
    return;
  end if;
  -- At most 120 phone notifications an hour caused by one account.
  if n.created_by is not null and (
       select count(*) from public.notifications m
       where m.created_by = n.created_by and m.pushed_at > now() - interval '1 hour') >= 120 then
    return;
  end if;
  update public.notifications set pushed_at = now() where id = p_id and pushed_at is null;
  if not found then
    return;  -- another request claimed it first
  end if;

  -- Which tab a tap opens in the app (the same rule the app's bell uses).
  v_text := lower(coalesce(n.title, '') || ' ' || coalesce(n.message, ''));
  v_kind := case
    when coalesce(to_jsonb(n) ->> 'type', '') = 'message' or v_text like 'new message%' then 'chat'
    when v_text ~ '(booking|your guide|guiding|trip|cancelled)' then 'bookings'
    else null
  end;

  return query
    select t.token, n.title, n.message, v_kind
    from public.push_tokens t
    where t.user_id = n.user_id;
end;
$$;
revoke all on function public.claim_notification_push(uuid) from public, anon, authenticated;
grant execute on function public.claim_notification_push(uuid) to service_role;

commit;

-- Check: should show 4 rows (the table and its three functions).
select 'table' as kind, 'push_tokens' as name where to_regclass('public.push_tokens') is not null
union all
select 'function', proname from pg_proc
  where pronamespace = 'public'::regnamespace
    and proname in ('register_push_token', 'unregister_push_token', 'claim_notification_push');
