-- RUN_THIS_14: make journeyinbhutan2026@gmail.com the only admin.
--
-- Turns admin on for that account and off for every other account. If no
-- account uses that email yet, it stops and changes nothing, so you can't
-- lock yourself out. Old admin accounts stay as normal accounts.
--
-- Paste all of it into Supabase -> SQL Editor. It ends by showing who is admin.

begin;

do $$
declare
  new_id uuid;
begin
  select id into new_id from auth.users
   where lower(email) = 'journeyinbhutan2026@gmail.com';
  if new_id is null or not exists (select 1 from public.profiles where id = new_id) then
    raise exception 'No account uses journeyinbhutan2026@gmail.com yet. Sign up or log in once on the website with that email, then run this again. Nothing was changed.';
  end if;

  -- The live database keeps admin settings locked unless an admin changes
  -- them; switch that rule off for these two updates only.
  if exists (select 1 from pg_trigger where tgname = 'protect_privileged_fields'
             and tgrelid = 'public.profiles'::regclass) then
    execute 'alter table public.profiles disable trigger protect_privileged_fields';
  end if;

  update public.profiles set is_admin = true where id = new_id;
  update public.profiles set is_admin = false where is_admin and id <> new_id;

  if exists (select 1 from pg_trigger where tgname = 'protect_privileged_fields'
             and tgrelid = 'public.profiles'::regclass) then
    execute 'alter table public.profiles enable trigger protect_privileged_fields';
  end if;
end $$;

commit;

select u.email, p.full_name, p.is_admin,
       (select tgenabled from pg_trigger where tgname = 'protect_privileged_fields') as rule_on
from public.profiles p
join auth.users u on u.id = p.id
where p.is_admin or lower(u.email) = 'journeyinbhutan2026@gmail.com';
