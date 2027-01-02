-- =====================================================================
-- RUN_THIS_20: delete the trial trip "Bhutan Life Experience"
--   id 5d567fba-63bb-48e2-b191-5cd9fffe652d
-- Removes the trip with its days, photos, operator links, saves and any
-- bookings on it. All or nothing. No accounts are touched.
-- Paste into Supabase -> SQL Editor and press Run.
-- =====================================================================
do $$
declare
  trip uuid := '5d567fba-63bb-48e2-b191-5cd9fffe652d';
  n int;
  fk record;
begin
  -- Safety check: this exact trip, by id and name.
  select count(*) into n from itineraries
  where id = trip and lower(trim(title)) = 'bhutan life experience';
  if n <> 1 then
    raise exception 'Stopped, nothing deleted: trip "Bhutan Life Experience" not found';
  end if;

  -- Tables that point at the trip without removing their rows by themselves
  -- (e.g. bookings): clear the link when allowed, otherwise remove the row.
  for fk in
    select c.conrelid::regclass as tbl, a.attname as col, a.attnotnull as notnull
    from pg_constraint c
    join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
    where c.contype = 'f' and array_length(c.conkey, 1) = 1
      and c.confdeltype in ('a', 'r')          -- no action / restrict
      and c.confrelid = 'public.itineraries'::regclass
  loop
    if fk.notnull then
      execute format('delete from %s where %I = $1', fk.tbl, fk.col) using trip;
    else
      execute format('update %s set %I = null where %I = $1', fk.tbl, fk.col, fk.col) using trip;
    end if;
  end loop;

  delete from itineraries where id = trip;
end $$;

-- Check: should show 0.
select count(*) as trips_left from itineraries
where id = '5d567fba-63bb-48e2-b191-5cd9fffe652d';
