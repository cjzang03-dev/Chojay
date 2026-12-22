-- RUN_THIS_16: let admins hand a traveller's trip request to an operator.
--
-- admin_assign_operator(request, operator, start date, end date, people, note)
--  * admin only;
--  * the operator must be a verified operator;
--  * a request for one of our itineraries becomes a trip booking for that
--    itinerary with that operator; a "plan my trip" request becomes a
--    direct booking with the operator;
--  * the booking starts as a request: the operator confirms or declines it
--    in Bookings, as usual;
--  * the request is marked done, and the operator and the traveller are both
--    notified.
-- The trip itself doesn't change: other travellers still send requests.
--
-- Safe to run more than once. Paste all of it into Supabase -> SQL Editor.

create or replace function public.admin_assign_operator(
  p_request_id  uuid,
  p_operator_id uuid,
  p_start_date  date,
  p_end_date    date default null,
  p_people      int  default null,
  p_note        text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  r           public.itinerary_requests%rowtype;
  v_operator  text;
  v_tourist   text;
  v_email     text;
  v_title     text;
  v_price     text;
  v_people    int;
  v_end       date;
  v_notes     text;
  v_booking   uuid;
  v_kind      text;
  v_when      text;
begin
  if not public.is_admin_caller() then
    raise exception 'Only admins can assign operators.' using errcode = '42501';
  end if;

  select * into r from public.itinerary_requests where id = p_request_id for update;
  if not found then
    raise exception 'This request no longer exists.' using errcode = 'P0002';
  end if;
  if r.status not in ('pending', 'in_progress') then
    raise exception 'This request has already been handled.' using errcode = 'P0001';
  end if;

  select full_name into v_operator from public.profiles
   where id = p_operator_id and user_type = 'operator' and verification_status = 'approved';
  if v_operator is null then
    raise exception 'Choose a verified operator.' using errcode = 'P0001';
  end if;

  if p_start_date is null or p_start_date < current_date then
    raise exception 'Choose a start date that is today or later.' using errcode = 'P0001';
  end if;
  v_end := coalesce(p_end_date, p_start_date);
  if v_end < p_start_date then
    raise exception 'The end date is before the start date.' using errcode = 'P0001';
  end if;
  v_people := greatest(1, coalesce(p_people, r.group_size, 1));

  select full_name into v_tourist from public.profiles where id = r.tourist_id;
  select email into v_email from auth.users where id = r.tourist_id;
  v_tourist := coalesce(nullif(trim(v_tourist), ''), 'A traveller');

  -- What the traveller asked for, plus the admin's note, for the operator.
  v_notes := concat_ws(E'\n',
    'Matched by Journey in Bhutan.',
    case when r.preferred_dates is not null then 'Preferred dates: ' || r.preferred_dates end,
    case when r.travel_style is not null then 'Travel style: ' || r.travel_style end,
    case when r.food_preference is not null then 'Food: ' || r.food_preference end,
    case when r.guide_preference is not null then 'Guide: ' || r.guide_preference end,
    case when r.budget_range is not null then 'Budget: ' || r.budget_range end,
    case when nullif(trim(r.notes), '') is not null then 'Traveller''s note: ' || trim(r.notes) end,
    case when nullif(trim(p_note), '') is not null then 'From our team: ' || left(trim(p_note), 500) end
  );

  if r.itinerary_id is not null then
    select title, indicative_price into v_title, v_price from public.itineraries where id = r.itinerary_id;
    insert into public.itinerary_bookings
      (itinerary_id, operator_id, tourist_id, travel_start_date, traveler_count, indicative_price_snapshot, notes, status)
    values
      (r.itinerary_id, p_operator_id, r.tourist_id, p_start_date, v_people, v_price, v_notes, 'requested')
    returning id into v_booking;
    v_kind := 'itinerary';
  else
    v_title := coalesce(nullif(r.destination_type, ''), 'Custom') || ' trip';
    insert into public.bookings
      (tourist_id, tourist_name, tourist_email, agency_id, start_date, end_date, num_persons, status, message, booked_through_agency)
    values
      (r.tourist_id, v_tourist, v_email, p_operator_id, p_start_date, v_end, v_people, 'pending', v_notes, true)
    returning id into v_booking;
    v_kind := 'direct';
  end if;

  update public.itinerary_requests
     set status = 'fulfilled', updated_at = now()
   where id = r.id;

  v_when := to_char(p_start_date, 'FMDD Mon YYYY');
  insert into public.notifications (user_id, title, message, type) values
    (p_operator_id, 'New booking from Journey in Bhutan',
     format('Our team matched you with %s for "%s" starting %s (%s %s). Please confirm or decline it in Bookings.',
            v_tourist, v_title, v_when, v_people, case when v_people = 1 then 'person' else 'people' end),
     'info'),
    (r.tourist_id, 'We found your operator',
     format('%s will run your trip "%s" starting %s. They will confirm soon. You can message them in Messages on the website or Chat in the app.',
            v_operator, v_title, v_when),
     'success');

  return jsonb_build_object('kind', v_kind, 'booking_id', v_booking, 'operator', v_operator, 'title', v_title);
end $$;

revoke all on function public.admin_assign_operator(uuid, uuid, date, date, int, text) from public, anon;
grant execute on function public.admin_assign_operator(uuid, uuid, date, date, int, text) to authenticated;
