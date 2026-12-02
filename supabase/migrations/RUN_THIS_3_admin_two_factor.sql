-- ============================================================================
-- RUN THIS THIRD — after the website update with the /mfa page is live.
-- Two-factor login: an account that has set up an authenticator app gets
-- no access to any data until it has entered its code in the current
-- session. Accounts without two-factor (travellers, operators) are not
-- affected. Safe to run more than once. All-or-nothing.
--
-- Lost your phone? In SQL Editor run (with your account's email):
--   delete from auth.mfa_factors
--   where user_id = (select id from auth.users where email = 'you@example.com');
-- then sign in and set it up again at /mfa.
-- ============================================================================

begin;

-- True when the current session may use the data: either the person has no
-- verified two-factor method, or they've entered their code this session.
create or replace function public.mfa_satisfied()
returns boolean
language sql
stable
security definer
set search_path = public, auth
as $$
  select coalesce((auth.jwt() ->> 'aal') = 'aal2', false)
      or not exists (
        select 1 from auth.mfa_factors f
        where f.user_id = auth.uid() and f.status = 'verified'
      );
$$;
revoke all on function public.mfa_satisfied() from public;
grant execute on function public.mfa_satisfied() to anon, authenticated;

-- Added as a "restrictive" rule on every table with row-level security, and
-- on file storage: it narrows the existing rules and never widens them.
do $$
declare
  t record;
begin
  for t in
    select n.nspname as schema_name, c.relname as table_name
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where c.relkind = 'r' and c.relrowsecurity
      and (n.nspname = 'public' or (n.nspname = 'storage' and c.relname = 'objects'))
  loop
    execute format('drop policy if exists "jib require two-factor" on %I.%I', t.schema_name, t.table_name);
    -- mfa_satisfied() is called directly, not in a sub-query: a sub-query here
    -- makes Postgres report "infinite recursion" when another rule on the same
    -- table looks that table up (see RUN_THIS_5_fix_profile_save.sql).
    execute format(
      'create policy "jib require two-factor" on %I.%I as restrictive for all to authenticated '
      'using (public.mfa_satisfied()) with check (public.mfa_satisfied())',
      t.schema_name, t.table_name);
  end loop;
end $$;

-- The admin exemption used by this project's own guards also needs the code.
create or replace function public.is_admin_caller()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select is_admin from public.profiles where id = auth.uid()), false)
     and public.mfa_satisfied();
$$;

commit;
