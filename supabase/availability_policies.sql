-- Employee availability RPCs and manager read access.
-- Employees are verified by exact name + phone for each operation.
-- No employee-facing direct table access is granted.

create or replace function public.employee_login(p_full_name text, p_phone text)
returns table(id uuid, full_name text, job_role text)
language sql
stable
security definer
set search_path = public
as $$
  select e.id, e.full_name, e.job_role
  from public.employees e
  where lower(trim(e.full_name)) = lower(trim(p_full_name))
    and regexp_replace(e.phone, '\\D', '', 'g') = regexp_replace(p_phone, '\\D', '', 'g')
  limit 1;
$$;

create or replace function public.get_employee_availability(
  p_full_name text,
  p_phone text,
  p_week_start date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_employee_id uuid;
  v_result jsonb;
begin
  select e.id into v_employee_id
  from public.employees e
  where lower(trim(e.full_name)) = lower(trim(p_full_name))
    and regexp_replace(e.phone, '\\D', '', 'g') = regexp_replace(p_phone, '\\D', '', 'g')
  limit 1;

  if v_employee_id is null then
    raise exception 'פרטי העובדת לא נמצאו';
  end if;

  select jsonb_build_object(
    'notes', s.notes,
    'status', s.status,
    'days', coalesce((
      select jsonb_object_agg(d.day_of_week::text, d.availability)
      from public.availability_days d
      where d.submission_id = s.id
    ), '{}'::jsonb)
  )
  into v_result
  from public.availability_submissions s
  where s.employee_id = v_employee_id
    and s.week_start = p_week_start
  limit 1;

  return coalesce(v_result, jsonb_build_object('notes', '', 'status', 'draft', 'days', '{}'::jsonb));
end;
$$;

create or replace function public.save_employee_availability(
  p_full_name text,
  p_phone text,
  p_week_start date,
  p_notes text,
  p_days jsonb
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_employee_id uuid;
  v_submission_id uuid;
  v_day record;
begin
  select e.id into v_employee_id
  from public.employees e
  where lower(trim(e.full_name)) = lower(trim(p_full_name))
    and regexp_replace(e.phone, '\\D', '', 'g') = regexp_replace(p_phone, '\\D', '', 'g')
  limit 1;

  if v_employee_id is null then
    raise exception 'פרטי העובדת לא נמצאו';
  end if;

  select s.id into v_submission_id
  from public.availability_submissions s
  where s.employee_id = v_employee_id
    and s.week_start = p_week_start
  limit 1;

  if v_submission_id is null then
    insert into public.availability_submissions
      (employee_id, week_start, notes, status, edited_by_manager, updated_at)
    values
      (v_employee_id, p_week_start, coalesce(p_notes, ''), 'submitted', false, now())
    returning id into v_submission_id;
  else
    update public.availability_submissions
    set notes = coalesce(p_notes, ''),
        status = 'submitted',
        edited_by_manager = false,
        updated_at = now()
    where id = v_submission_id;
    delete from public.availability_days where submission_id = v_submission_id;
  end if;

  for v_day in
    select key::integer as day_of_week, value as availability
    from jsonb_each_text(coalesce(p_days, '{}'::jsonb))
  loop
    if v_day.day_of_week between 0 and 6 then
      insert into public.availability_days (submission_id, day_of_week, availability)
      values (v_submission_id, v_day.day_of_week,
        case when v_day.availability = 'off' then 'unavailable' else v_day.availability end);
    end if;
  end loop;

  return v_submission_id;
end;
$$;

revoke all on function public.employee_login(text, text) from public;
revoke all on function public.get_employee_availability(text, text, date) from public;
revoke all on function public.save_employee_availability(text, text, date, text, jsonb) from public;
grant execute on function public.employee_login(text, text) to anon, authenticated;
grant execute on function public.get_employee_availability(text, text, date) to anon, authenticated;
grant execute on function public.save_employee_availability(text, text, date, text, jsonb) to anon, authenticated;

drop policy if exists "Managers can read availability submissions" on public.availability_submissions;
create policy "Managers can read availability submissions"
on public.availability_submissions
for select to authenticated
using (public.is_manager());

drop policy if exists "Managers can read availability days" on public.availability_days;
create policy "Managers can read availability days"
on public.availability_days
for select to authenticated
using (public.is_manager());
