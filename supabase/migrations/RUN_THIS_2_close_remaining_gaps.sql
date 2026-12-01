-- ============================================================================
-- RUN THIS SECOND — after RUN_THIS_security_and_app_features.sql.
-- Closes the gaps CHECK_access_rules.sql found in rules that existed before.
-- Safe to run more than once. All-or-nothing: if anything fails, nothing
-- changes.
-- ============================================================================

begin;

-- ── 1. Payment screenshots: remove the old "anyone signed in can read" rule ──
-- It let any account open every payment screenshot, overriding the private
-- rules. Access is now only through "jib payment proofs read" (uploader,
-- the person paid, admins) and the older per-booking rule.
drop policy if exists "Users can view payment proofs" on storage.objects;

-- ── 2. Profile photos: only your own ────────────────────────────────────────
-- The old rules let any signed-in user upload over anyone's photo. Photos are
-- saved as <account id>.<ext> (see the website's setup-profile page).
drop policy if exists "Authenticated users can upload avatars" on storage.objects;
drop policy if exists "Authenticated users can update their own avatars" on storage.objects;
drop policy if exists "jib avatars upload own" on storage.objects;
drop policy if exists "jib avatars update own" on storage.objects;
create policy "jib avatars upload own" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and position('/' in name) = 0
              and split_part(name, '.', 1) = auth.uid()::text);
create policy "jib avatars update own" on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and split_part(name, '.', 1) = auth.uid()::text)
  with check (bucket_id = 'avatars' and position('/' in name) = 0
              and split_part(name, '.', 1) = auth.uid()::text);

-- ── 3. Notifications: traceable, length-capped, rate-limited ────────────────
-- Signed-in users legitimately notify each other (chat, bookings, payments,
-- reviews), so sending stays open, but each notification now records who
-- sent it, long text is trimmed, and one account can send at most 60 an hour
-- (extra ones are dropped quietly, so a busy chat never errors). Admins and
-- the website's server are not limited.
do $$
begin
  if to_regclass('public.notifications') is null then
    raise notice 'Skipped notifications: table not found';
    return;
  end if;
  alter table public.notifications add column if not exists created_by uuid;
  if exists (select 1 from information_schema.columns where table_schema = 'public'
             and table_name = 'notifications' and column_name = 'created_at') then
    create index if not exists notifications_created_by_idx
      on public.notifications (created_by, created_at desc);
  end if;
end $$;

create or replace function public.guard_notification()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_recent integer;
begin
  if auth.uid() is null or coalesce(auth.role(), '') = 'service_role' or public.is_admin_caller() then
    return new;
  end if;
  new.created_by := auth.uid();
  if to_jsonb(new) ? 'title' then
    new := jsonb_populate_record(new, jsonb_build_object('title', left(coalesce(to_jsonb(new) ->> 'title', ''), 150)));
  end if;
  if to_jsonb(new) ? 'message' then
    new := jsonb_populate_record(new, jsonb_build_object('message', left(coalesce(to_jsonb(new) ->> 'message', ''), 1000)));
  end if;
  select count(*) into v_recent from public.notifications
    where created_by = auth.uid()
      and (to_jsonb(notifications) ->> 'created_at')::timestamptz > now() - interval '1 hour';
  if v_recent >= 60 then
    return null;  -- over the limit: skip this one without an error
  end if;
  return new;
end;
$$;

do $$
begin
  if to_regclass('public.notifications') is not null then
    drop trigger if exists guard_notification on public.notifications;
    create trigger guard_notification before insert on public.notifications
      for each row execute function public.guard_notification();
  end if;
end $$;

-- ── 4. Remove leftover "anyone can submit" rules ────────────────────────────
-- The first script already took away direct write access to these tables
-- (the website saves contact messages and feedback through its server now),
-- so these rules do nothing; removing them keeps the check clean.
do $$
begin
  if to_regclass('public.contact_messages') is not null then
    drop policy if exists "Anyone can submit contact messages" on public.contact_messages;
  end if;
  if to_regclass('public.feedback') is not null then
    drop policy if exists "Anyone can submit feedback" on public.feedback;
  end if;
  if to_regclass('public.rate_limit_log') is not null then
    drop policy if exists "Anyone can insert rate limit logs" on public.rate_limit_log;
  end if;
end $$;

commit;
