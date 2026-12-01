-- ============================================================================
-- RUN THIS for the app's "Send feedback" button. Safe to run more than once.
-- Lets a signed-in user save feedback through one checked function (topic
-- from a fixed list, 5–2000 characters, at most 5 an hour). Their name and
-- account type come from their profile, not from the app. Direct writes to
-- the feedback table stay switched off.
-- ============================================================================

begin;

create or replace function public.submit_feedback(p_category text, p_message text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_message text := btrim(coalesce(p_message, ''));
  v_name text;
  v_type text;
begin
  if v_uid is null then
    raise exception 'Please sign in to send feedback' using errcode = '42501';
  end if;
  if p_category is null or p_category not in ('bug', 'feature', 'payment', 'booking', 'design', 'other') then
    raise exception 'Please choose what your feedback is about' using errcode = '42501';
  end if;
  if length(v_message) < 5 or length(v_message) > 2000 then
    raise exception 'Feedback must be between 5 and 2000 characters' using errcode = '42501';
  end if;
  if not public.api_rate_limit_hit('feedback:' || v_uid::text, 5, 3600) then
    raise exception 'You''ve sent several already — please try again in an hour' using errcode = '42501';
  end if;

  select full_name, user_type into v_name, v_type from public.profiles where id = v_uid;
  insert into public.feedback (user_id, user_name, user_type, category, message, status)
  values (v_uid, coalesce(nullif(v_name, ''), 'Anonymous'), coalesce(v_type, 'unknown'), p_category, v_message, 'new');
end;
$$;

revoke all on function public.submit_feedback(text, text) from public, anon;
grant execute on function public.submit_feedback(text, text) to authenticated;

commit;
