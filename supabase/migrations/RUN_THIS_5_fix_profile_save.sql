-- ============================================================================
-- FIX for "infinite recursion detected in policy for relation profiles"
-- (Complete your profile and other profile saves failing).
-- Safe to run more than once. All-or-nothing.
--
-- Cause: the two-factor rule from RUN_THIS_3 was written with a sub-query,
-- and the older "admin_update_any_profile" rule looks up the profiles table
-- from inside the profiles table's own rules. Together, Postgres sees a rule
-- that leads back to itself and stops. This rewrites both rules without
-- changing who can do what.
-- ============================================================================

begin;

-- 1. Two-factor rule: same check, called directly instead of in a sub-query.
do $$
declare
  t record;
begin
  for t in
    select schemaname, tablename from pg_policies where policyname = 'jib require two-factor'
  loop
    execute format(
      'alter policy "jib require two-factor" on %I.%I using (public.mfa_satisfied()) with check (public.mfa_satisfied())',
      t.schemaname, t.tablename);
  end loop;
end $$;

-- 2. Admin rules on profiles: use the admin check that reads profiles safely
--    (it doesn't re-run these rules), instead of looking the table up again.
do $$
begin
  if exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'profiles'
             and policyname = 'admin_update_any_profile') then
    alter policy "admin_update_any_profile" on public.profiles using (public.is_admin_caller());
  end if;
  if exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'profiles'
             and policyname = 'admin_select_any_profile') then
    alter policy "admin_select_any_profile" on public.profiles using (public.is_admin_caller());
  end if;
end $$;

commit;
