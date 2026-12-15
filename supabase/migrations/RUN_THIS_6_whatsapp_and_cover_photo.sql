-- ============================================================================
-- RUN THIS NEXT. Safe to run more than once. All-or-nothing.
--
-- A check of the live database (December 2026) found that two earlier
-- updates were never applied, so these features don't work on the live site:
--
-- 1. Saving trips (the heart on trips, and the Saved tab): the
--    saved_itineraries table is missing. (from 20260928)
-- 2. The floating WhatsApp button: platform_settings.whatsapp_number is
--    missing, so the button never shows and saving a number in
--    Admin -> Payments fails. (from 20260928)
--    platform_settings also holds your bank details, so visitors who aren't
--    signed in can't read it. Instead of opening the table, a function
--    returns only the WhatsApp number.
-- 3. Trip stage dates (when a custom trip was assigned to / confirmed by a
--    traveller) used by Admin -> Itineraries. (from 20260925c)
-- 4. The trip "Bhutan Life Experience" had its cover photo set to
--    https://journey-bhutan.vercel.app/ (a web page, not a picture), which
--    shows as a broken image. This clears it; upload a real cover photo for
--    that trip in Admin -> Itineraries afterwards.
-- ============================================================================

begin;

-- ── 1. Saved trips ──────────────────────────────────────────────────────────
create table if not exists public.saved_itineraries (
  id uuid primary key default gen_random_uuid(),
  tourist_id uuid not null references auth.users(id) on delete cascade,
  itinerary_id uuid not null references public.itineraries(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (tourist_id, itinerary_id)
);
alter table public.saved_itineraries enable row level security;

drop policy if exists "tourists manage own saved itineraries" on public.saved_itineraries;
create policy "tourists manage own saved itineraries" on public.saved_itineraries
  for all to authenticated
  using (auth.uid() = tourist_id)
  with check (auth.uid() = tourist_id);

-- Same two-factor rule every other table got in RUN_THIS_3 (only applies if
-- that script was run; harmless otherwise).
do $$
begin
  if to_regprocedure('public.mfa_satisfied()') is not null then
    execute 'drop policy if exists "jib require two-factor" on public.saved_itineraries';
    execute 'create policy "jib require two-factor" on public.saved_itineraries as restrictive for all to authenticated '
            'using (public.mfa_satisfied()) with check (public.mfa_satisfied())';
  end if;
end $$;

-- ── 2. WhatsApp number ──────────────────────────────────────────────────────
alter table public.platform_settings
  add column if not exists whatsapp_number text;

create or replace function public.get_whatsapp_number()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select nullif(btrim(whatsapp_number), '')
  from public.platform_settings
  where id = 1;
$$;
revoke all on function public.get_whatsapp_number() from public;
grant execute on function public.get_whatsapp_number() to anon, authenticated;

-- ── 3. Trip stage dates ─────────────────────────────────────────────────────
alter table public.itineraries
  add column if not exists assigned_at timestamptz,
  add column if not exists confirmed_at timestamptz;

-- ── 4. Broken cover photo ───────────────────────────────────────────────────
update public.itineraries
set cover_photo_url = null
where cover_photo_url in ('https://journey-bhutan.vercel.app/', 'https://journey-bhutan.vercel.app');

commit;
