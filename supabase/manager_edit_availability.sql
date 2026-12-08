-- Allow managers to edit submitted employee availability safely through a privileged RPC.
create or replace function public.manager_update_availability(
  p_submission_id uuid,
  p_days jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_day record;
begin
  if not public.is_manager() then
    raise exception 'אין הרשאת מנהלת';
  end if;

  if not exists (
    select 1 from public.availability_submissions
    where id = p_submission_id
  ) then
    raise exception 'ההגשה לא נמצאה';
  end if;

  delete from public.availability_days
  where submission_id = p_submission_id;

  for v_day in
    select key::integer as day_of_week, value #>> '{}' as availability
    from jsonb_each(coalesce(p_days, '{}'::jsonb))
  loop
    if v_day.day_of_week between 0 and 6
      and v_day.availability in ('morning','evening','both','off','unavailable') then
      insert into public.availability_days(submission_id, day_of_week, availability)
      values (
        p_submission_id,
        v_day.day_of_week,
        case when v_day.availability in ('off','unavailable') then 'unavailable' else v_day.availability end
      );
    end if;
  end loop;

  update public.availability_submissions
  set edited_by_manager = true, updated_at = now()
  where id = p_submission_id;
end;
$$;

revoke all on function public.manager_update_availability(uuid, jsonb) from public, anon;
grant execute on function public.manager_update_availability(uuid, jsonb) to authenticated;
