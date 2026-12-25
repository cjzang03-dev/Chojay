-- RUN_THIS_17: only signed-in people can search user profiles.
--
-- Found in a security test: anyone, without signing in, could call
-- search_public_profiles and list users' names, photos and account type
-- (traveller, operator or guide). The website only uses this search inside
-- the dashboard (starting a chat, inviting guides, group chats), where people
-- are signed in, so nothing visible changes.
--
-- Safe to run more than once. Paste it into Supabase -> SQL Editor.

do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'search_public_profiles'
  loop
    execute format('revoke execute on function %s from public, anon', f.sig);
    execute format('grant execute on function %s to authenticated', f.sig);
  end loop;
end $$;

select has_function_privilege('anon', p.oid, 'execute') as "Signed-out visitors can search",
       has_function_privilege('authenticated', p.oid, 'execute') as "Signed-in users can search"
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname = 'search_public_profiles';
