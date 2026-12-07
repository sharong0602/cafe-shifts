-- Separate employee login groups: waiters/runners and hostesses.
-- Existing employees remain in the waiter group automatically.
alter table public.employees
  add column if not exists staff_type text not null default 'waiter';

alter table public.employees
  drop constraint if exists employees_staff_type_check;
alter table public.employees
  add constraint employees_staff_type_check
  check (staff_type in ('waiter', 'hostess'));

drop function if exists public.employee_authenticate(text,text,text);
create or replace function public.employee_authenticate(
  p_full_name text, p_phone text, p_password text, p_staff_type text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_employee public.employees%rowtype;
  v_token text;
begin
  if p_staff_type not in ('waiter', 'hostess') then
    raise exception 'סוג כניסה לא תקין';
  end if;

  select * into v_employee
  from public.employees
  where lower(trim(full_name)) = lower(trim(p_full_name))
    and regexp_replace(phone, '[^0-9]', '', 'g') = regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g')
    and staff_type = p_staff_type
    and active = true and coalesce(archived, false) = false
  limit 1;

  if not found then return null; end if;
  if v_employee.password_hash is null then
    return jsonb_build_object('needs_password', true, 'employee_id', v_employee.id, 'staff_type', v_employee.staff_type);
  end if;
  if coalesce(p_password, '') = '' or v_employee.password_hash <> extensions.crypt(p_password, v_employee.password_hash) then
    raise exception 'הסיסמה שגויה';
  end if;

  v_token := public.employee_issue_session(v_employee.id);
  return jsonb_build_object('needs_password', false, 'employee_id', v_employee.id, 'staff_type', v_employee.staff_type, 'session_token', v_token);
end;
$$;

drop function if exists public.employee_set_password(text,text,text);
create or replace function public.employee_set_password(
  p_full_name text, p_phone text, p_new_password text, p_staff_type text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_employee public.employees%rowtype;
  v_token text;
begin
  if length(coalesce(p_new_password, '')) < 8 then
    raise exception 'הסיסמה חייבת להכיל לפחות 8 תווים';
  end if;
  if p_staff_type not in ('waiter', 'hostess') then
    raise exception 'סוג כניסה לא תקין';
  end if;

  select * into v_employee
  from public.employees
  where lower(trim(full_name)) = lower(trim(p_full_name))
    and regexp_replace(phone, '[^0-9]', '', 'g') = regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g')
    and staff_type = p_staff_type
    and active = true and coalesce(archived, false) = false
  limit 1;

  if not found then return null; end if;
  if v_employee.password_hash is not null then
    raise exception 'כבר הוגדרה סיסמה לעובד/ת. יש לפנות למנהלת לאיפוס.';
  end if;

  update public.employees
  set password_hash = extensions.crypt(p_new_password, extensions.gen_salt('bf'))
  where id = v_employee.id;

  v_token := public.employee_issue_session(v_employee.id);
  return jsonb_build_object('employee_id', v_employee.id, 'staff_type', v_employee.staff_type, 'session_token', v_token);
end;
$$;

-- Include the group in the private employee session response so the client can
-- restore the correct entry path after refresh.
create or replace function public.employee_load_availability(
  p_session_token text, p_week_start date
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
  select e.* into v_employee
  from public.employee_sessions s
  join public.employees e on e.id = s.employee_id
  where s.token_hash = encode(extensions.digest(coalesce(p_session_token, ''), 'sha256'), 'hex')
    and s.expires_at > now() and e.active = true and coalesce(e.archived, false) = false
  limit 1;
  if not found then raise exception 'ההתחברות פגה. יש להתחבר מחדש.'; end if;

  select * into v_submission
  from public.availability_submissions
  where employee_id = v_employee.id and week_start = p_week_start
  order by updated_at desc limit 1;

  if not found then
    return jsonb_build_object('employee_id',v_employee.id,'full_name',v_employee.full_name,'staff_type',v_employee.staff_type,'days','{}'::jsonb,'notes','','status','draft');
  end if;

  select coalesce(jsonb_object_agg(day_of_week::text, availability),'{}'::jsonb)
  into v_days from public.availability_days where submission_id = v_submission.id;

  return jsonb_build_object('employee_id',v_employee.id,'full_name',v_employee.full_name,'staff_type',v_employee.staff_type,
    'days',coalesce(v_days,'{}'::jsonb),'notes',coalesce(v_submission.notes,''),'status',v_submission.status);
end;
$$;

revoke all on function public.employee_authenticate(text,text,text,text) from public;
revoke all on function public.employee_set_password(text,text,text,text) from public;
grant execute on function public.employee_authenticate(text,text,text,text) to anon, authenticated;
grant execute on function public.employee_set_password(text,text,text,text) to anon, authenticated;
grant execute on function public.employee_load_availability(text,date) to anon, authenticated;


-- Backward-compatible waiter wrappers keep the currently deployed app working
-- until the new frontend is released. Existing app calls the 3-argument RPCs.
create or replace function public.employee_authenticate(
  p_full_name text, p_phone text, p_password text
)
returns jsonb
language sql
security definer
set search_path = public
as $$
  select public.employee_authenticate(p_full_name, p_phone, p_password, 'waiter');
$$;

create or replace function public.employee_set_password(
  p_full_name text, p_phone text, p_new_password text
)
returns jsonb
language sql
security definer
set search_path = public
as $$
  select public.employee_set_password(p_full_name, p_phone, p_new_password, 'waiter');
$$;

revoke all on function public.employee_authenticate(text,text,text) from public;
revoke all on function public.employee_set_password(text,text,text) from public;
grant execute on function public.employee_authenticate(text,text,text) to anon, authenticated;
grant execute on function public.employee_set_password(text,text,text) to anon, authenticated;
