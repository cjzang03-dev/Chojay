-- =====================================================================
-- RUN_THIS_19: delete the two trial operator accounts
--   lets travel       05b765cf-c502-48d8-93d2-50cc62deda8f
--   Walk with Kinley  c1a2ea5d-1dcb-4768-8472-33dd10c2f0e3
-- Bhutan Visit (the real operator) is NOT touched.
--
-- Paste into Supabase -> SQL Editor and press Run, one part at a time.
-- =====================================================================


-- ---------------------------------------------------------------------
-- PART 1 (optional, changes nothing): what will be removed
-- ---------------------------------------------------------------------
select p.full_name, u.email, p.user_type, p.verification_status, p.id
from profiles p join auth.users u on u.id = p.id
where p.id in ('05b765cf-c502-48d8-93d2-50cc62deda8f',
               'c1a2ea5d-1dcb-4768-8472-33dd10c2f0e3');

-- Every table that holds a row linked to these two accounts, and how many.
select c.conrelid::regclass as "table", a.attname as "column",
       case c.confdeltype when 'c' then 'removed with the account'
                          when 'n' then 'cleared (row kept)'
                          else 'handled by PART 2' end as what_happens,
       (xpath('/row/n/text()', query_to_xml(format(
          'select count(*) as n from %s where %I in (%L::uuid, %L::uuid)',
          c.conrelid::regclass, a.attname,
          '05b765cf-c502-48d8-93d2-50cc62deda8f',
          'c1a2ea5d-1dcb-4768-8472-33dd10c2f0e3'), false, true, '')))[1]::text::int as rows
from pg_constraint c
join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
where c.contype = 'f' and array_length(c.conkey, 1) = 1
  and c.confrelid in ('public.profiles'::regclass, 'auth.users'::regclass)
  and c.conrelid::regclass::text not like 'auth.%'
order by rows desc, 1;

-- Trips created by lets travel (these are removed in PART 2).
select id, title, status from itineraries
where created_by in ('05b765cf-c502-48d8-93d2-50cc62deda8f',
                     'c1a2ea5d-1dcb-4768-8472-33dd10c2f0e3');


-- ---------------------------------------------------------------------
-- PART 2: delete. All or nothing: if anything fails, nothing is deleted.
-- ---------------------------------------------------------------------
do $$
declare
  trial uuid[] := array['05b765cf-c502-48d8-93d2-50cc62deda8f',
                        'c1a2ea5d-1dcb-4768-8472-33dd10c2f0e3']::uuid[];
  trips uuid[];
  n int;
  fk record;
begin
  -- Safety check: exactly these two trial operators, never Bhutan Visit.
  select count(*) into n from profiles
  where id = any(trial) and user_type = 'operator'
    and lower(trim(full_name)) in ('lets travel', 'walk with kinley');
  if n <> 2 then
    raise exception 'Stopped, nothing deleted: expected the 2 trial operators, found %', n;
  end if;

  -- Trips these accounts created, and the bookings on them or with them
  -- (those bookings block the delete otherwise).
  select coalesce(array_agg(id), '{}') into trips from itineraries where created_by = any(trial);

  delete from itinerary_bookings
  where operator_id = any(trial) or itinerary_id = any(trips);

  delete from itineraries where id = any(trips);

  -- Any other table that points at these accounts without removing its rows
  -- by itself: clear the link when the column allows it, otherwise remove the row.
  for fk in
    select c.conrelid::regclass as tbl, a.attname as col, a.attnotnull as notnull
    from pg_constraint c
    join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
    where c.contype = 'f' and array_length(c.conkey, 1) = 1
      and c.confdeltype in ('a', 'r')          -- no action / restrict
      and c.confrelid in ('public.profiles'::regclass, 'auth.users'::regclass)
      and c.conrelid::regclass::text not like 'auth.%'
  loop
    if fk.notnull then
      execute format('delete from %s where %I = any($1)', fk.tbl, fk.col) using trial;
    else
      execute format('update %s set %I = null where %I = any($1)', fk.tbl, fk.col, fk.col) using trial;
    end if;
    get diagnostics n = row_count;
    if n > 0 then raise notice '% rows in %.%', n, fk.tbl, fk.col; end if;
  end loop;

  -- The accounts themselves. Everything set to "removed with the account" goes too.
  delete from profiles where id = any(trial);
  delete from auth.users where id = any(trial);
  get diagnostics n = row_count;
  raise notice 'Deleted % accounts', n;
end $$;


-- ---------------------------------------------------------------------
-- PART 3 (changes nothing): check. Both should show 0.
-- ---------------------------------------------------------------------
select
  (select count(*) from auth.users where id in ('05b765cf-c502-48d8-93d2-50cc62deda8f',
                                                'c1a2ea5d-1dcb-4768-8472-33dd10c2f0e3')) as accounts_left,
  (select count(*) from profiles  where id in ('05b765cf-c502-48d8-93d2-50cc62deda8f',
                                                'c1a2ea5d-1dcb-4768-8472-33dd10c2f0e3')) as profiles_left;

-- Their uploaded files (ID documents, photos). Supabase doesn't let SQL delete
-- files: open Storage in the dashboard and delete the folders listed here.
select bucket_id, name from storage.objects
where owner in ('05b765cf-c502-48d8-93d2-50cc62deda8f', 'c1a2ea5d-1dcb-4768-8472-33dd10c2f0e3')
   or split_part(name, '/', 1) in ('05b765cf-c502-48d8-93d2-50cc62deda8f',
                                   'c1a2ea5d-1dcb-4768-8472-33dd10c2f0e3')
order by 1, 2;
