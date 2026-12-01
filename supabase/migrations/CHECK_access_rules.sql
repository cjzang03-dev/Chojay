-- ============================================================================
-- READ-ONLY CHECK — changes nothing. Run in Supabase → SQL Editor after
-- RUN_THIS_security_and_app_features.sql, then copy the result table back.
--
-- Lists anything in the database rules that could let a user read or change
-- data they shouldn't: tables with row-level security switched off, rules
-- that let anyone write, and the rules on profiles and file storage.
-- ============================================================================

with public_tables as (
  select c.relname as table_name, c.relrowsecurity as rls_on
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind = 'r'
)
select '1. RLS OFF — anyone with the public key can read and write it' as finding,
       table_name, '' as detail
from public_tables where not rls_on

union all
select '2. Rule lets ANY visitor write', tablename,
       policyname || ' (' || cmd || ') roles=' || array_to_string(roles, ',')
from pg_policies
where schemaname = 'public'
  and cmd in ('INSERT', 'UPDATE', 'DELETE', 'ALL')
  and (coalesce(qual, '') = 'true' or coalesce(with_check, '') = 'true')

union all
select '3. Profiles rule (review)', tablename,
       policyname || ' (' || cmd || '): ' || coalesce(qual, '-') || ' | check: ' || coalesce(with_check, '-')
from pg_policies
where schemaname = 'public' and tablename = 'profiles'

union all
select '4. Storage rule (review)', tablename,
       policyname || ' (' || cmd || '): ' || coalesce(qual, '-') || ' | check: ' || coalesce(with_check, '-')
from pg_policies
where schemaname = 'storage'

union all
select '5. Public storage bucket (files readable by link)', name, ''
from storage.buckets where public

union all
select '6. Guard installed', 'profiles',
       case when exists (select 1 from pg_trigger where tgname = 'guard_profile_privileges')
            then 'yes' else 'NO — run RUN_THIS_security_and_app_features.sql' end

order by 1, 2;
