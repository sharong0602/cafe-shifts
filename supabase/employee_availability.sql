-- Employee availability access through narrowly scoped RPC functions.
-- Employees authenticate with their registered full name + phone (no SMS).
-- The functions expose only the matching employee's own weekly availability.
-- Manager reads are restricted to users whose profiles.role = 'manager'.

create or replace function public.employee_load_availability(
  p_full_name text,
  p_phone text,
  p_week_start date
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_employee public.employees%rowtype;
  v_submission public.availability_submissions%rowtype;
  v_days jsonb;
begin
  select * into v_employee
  from public.employees
  where lower(trim(full_name)) = lower(trim(p_full_name))
    and regexp_replace(phone, '[^0-9]', '', 'g') = regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g')
    and active = true
  limit 1;

  if not found then
    return null;
  end if;

  select * into v_submission
  from public.availability_submissions
  where employee_id = v_employee.id and week_start = p_week_start
  order by updated_at desc
  limit 1;

  if not found then
    return jsonb_build_object(
      'employee_id', v_employee.id,
      'full_name', v_employee.full_name,
      'days', '{}'::jsonb,
      'notes', '',
      'status', 'draft'
    );
  end if;

  select coalesce(
    jsonb_object_agg(day_of_week::text, availability),
    '{}'::jsonb
  ) into v_days
  from public.availability_days
  where submission_id = v_submission.id;

  return jsonb_build_object(
    'employee_id', v_employee.id,
    'full_name', v_employee.full_name,
    'days', coalesce(v_days, '{}'::jsonb),
    'notes', coalesce(v_submission.notes, ''),
    'status', v_submission.status
  );
end;
$$;

create or replace function public.employee_save_availability(
  p_full_name text,
  p_phone text,
  p_week_start date,
  p_notes text,
  p_days jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_employee public.employees%rowtype;
  v_submission public.availability_submissions%rowtype;
  v_day record;
begin
  select * into v_employee
  from public.employees
  where lower(trim(full_name)) = lower(trim(p_full_name))
    and regexp_replace(phone, '[^0-9]', '', 'g') = regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g')
    and active = true
  limit 1;

  if not found then
    raise exception 'פרטי העובד לא נמצאו';
  end if;

  select * into v_submission
  from public.availability_submissions
  where employee_id = v_employee.id and week_start = p_week_start
  order by updated_at desc
  limit 1;

  if found then
    update public.availability_submissions
    set notes = coalesce(p_notes, ''),
        status = 'submitted',
        updated_at = now()
    where id = v_submission.id;
  else
    insert into public.availability_submissions
      (employee_id, week_start, notes, status, edited_by_manager, updated_at)
    values
      (v_employee.id, p_week_start, coalesce(p_notes, ''), 'submitted', false, now())
    returning * into v_submission;
  end if;

  delete from public.availability_days where submission_id = v_submission.id;

  for v_day in
    select key::integer as day_of_week, value #>> '{}' as availability
    from jsonb_each(coalesce(p_days, '{}'::jsonb))
  loop
    if v_day.day_of_week between 0 and 6
       and v_day.availability in ('morning', 'evening', 'both', 'off', 'unavailable') then
      insert into public.availability_days
        (submission_id, day_of_week, availability)
      values
        (v_submission.id, v_day.day_of_week,
         case when v_day.availability in ('off', 'unavailable') then 'unavailable' else v_day.availability end);
    end if;
  end loop;

  return jsonb_build_object('success', true, 'submission_id', v_submission.id);
end;
$$;

revoke all on function public.employee_load_availability(text, text, date) from public;
revoke all on function public.employee_save_availability(text, text, date, text, jsonb) from public;
grant execute on function public.employee_load_availability(text, text, date) to anon, authenticated;
grant execute on function public.employee_save_availability(text, text, date, text, jsonb) to anon, authenticated;

alter table public.availability_submissions enable row level security;
alter table public.availability_days enable row level security;

drop policy if exists "Managers can view availability submissions" on public.availability_submissions;
create policy "Managers can view availability submissions"
on public.availability_submissions
for select to authenticated
using (public.is_manager());

drop policy if exists "Managers can view availability days" on public.availability_days;
create policy "Managers can view availability days"
on public.availability_days
for select to authenticated
using (
  exists (
    select 1
    from public.availability_submissions s
    where s.id = availability_days.submission_id
      and public.is_manager()
  )
);
