-- Employee password authentication.
-- Run once in Supabase SQL Editor after deploying the matching app update.
create extension if not exists pgcrypto;

alter table public.employees
  add column if not exists password_hash text;

create table if not exists public.employee_sessions (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.employees(id) on delete cascade,
  token_hash text not null unique,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
alter table public.employee_sessions enable row level security;
revoke all on public.employee_sessions from public, anon, authenticated;

create or replace function public.employee_issue_session(p_employee_id uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_token text;
begin
  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  insert into public.employee_sessions(employee_id, token_hash, expires_at)
  values (p_employee_id, encode(extensions.digest(v_token, 'sha256'), 'hex'), now() + interval '30 days');
  return v_token;
end;
$$;

create or replace function public.employee_authenticate(
  p_full_name text, p_phone text, p_password text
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
  select * into v_employee
  from public.employees
  where lower(trim(full_name)) = lower(trim(p_full_name))
    and regexp_replace(phone, '[^0-9]', '', 'g') = regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g')
    and active = true and coalesce(archived, false) = false
  limit 1;

  if not found then return null; end if;
  if v_employee.password_hash is null then
    return jsonb_build_object('needs_password', true, 'employee_id', v_employee.id);
  end if;
  if coalesce(p_password, '') = '' or v_employee.password_hash <> extensions.crypt(p_password, v_employee.password_hash) then
    raise exception 'הסיסמה שגויה';
  end if;

  v_token := public.employee_issue_session(v_employee.id);
  return jsonb_build_object('needs_password', false, 'employee_id', v_employee.id, 'session_token', v_token);
end;
$$;

create or replace function public.employee_set_password(
  p_full_name text, p_phone text, p_new_password text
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

  select * into v_employee
  from public.employees
  where lower(trim(full_name)) = lower(trim(p_full_name))
    and regexp_replace(phone, '[^0-9]', '', 'g') = regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g')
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
  return jsonb_build_object('employee_id', v_employee.id, 'session_token', v_token);
end;
$$;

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
    return jsonb_build_object('employee_id',v_employee.id,'full_name',v_employee.full_name,'days','{}'::jsonb,'notes','','status','draft');
  end if;

  select coalesce(jsonb_object_agg(day_of_week::text, availability),'{}'::jsonb)
  into v_days from public.availability_days where submission_id = v_submission.id;

  return jsonb_build_object('employee_id',v_employee.id,'full_name',v_employee.full_name,
    'days',coalesce(v_days,'{}'::jsonb),'notes',coalesce(v_submission.notes,''),'status',v_submission.status);
end;
$$;

create or replace function public.employee_save_availability(
  p_session_token text, p_week_start date, p_notes text, p_days jsonb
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

  if found then
    update public.availability_submissions set notes=coalesce(p_notes,''),status='submitted',updated_at=now()
    where id=v_submission.id;
  else
    insert into public.availability_submissions(employee_id,week_start,notes,status,edited_by_manager,updated_at)
    values(v_employee.id,p_week_start,coalesce(p_notes,''),'submitted',false,now())
    returning * into v_submission;
  end if;

  delete from public.availability_days where submission_id=v_submission.id;
  for v_day in
    select key::integer as day_of_week, value #>> '{}' as availability
    from jsonb_each(coalesce(p_days,'{}'::jsonb))
  loop
    if v_day.day_of_week between 0 and 6
      and v_day.availability in ('morning','evening','both','off','unavailable') then
      insert into public.availability_days(submission_id,day_of_week,availability)
      values(v_submission.id,v_day.day_of_week,
        case when v_day.availability in ('off','unavailable') then 'unavailable' else v_day.availability end);
    end if;
  end loop;
  return jsonb_build_object('success',true,'submission_id',v_submission.id);
end;
$$;

create or replace function public.employee_manager_reset_password(p_employee_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_manager() then raise exception 'אין הרשאת מנהלת'; end if;
  update public.employees set password_hash = null where id = p_employee_id;
  delete from public.employee_sessions where employee_id = p_employee_id;
end;
$$;

-- Remove obsolete name+phone-only employee RPCs.
drop function if exists public.employee_load_availability(text,text,date);
drop function if exists public.employee_save_availability(text,text,date,text,jsonb);
drop function if exists public.employee_login(text,text);
drop function if exists public.get_employee_availability(text,text,date);
drop function if exists public.save_employee_availability(text,text,date,text,jsonb);

revoke all on function public.employee_issue_session(uuid) from public, anon, authenticated;
revoke all on function public.employee_authenticate(text,text,text) from public;
revoke all on function public.employee_set_password(text,text,text) from public;
revoke all on function public.employee_load_availability(text,date) from public;
revoke all on function public.employee_save_availability(text,date,text,jsonb) from public;
revoke all on function public.employee_manager_reset_password(uuid) from public;

grant execute on function public.employee_authenticate(text,text,text) to anon, authenticated;
grant execute on function public.employee_set_password(text,text,text) to anon, authenticated;
grant execute on function public.employee_load_availability(text,date) to anon, authenticated;
grant execute on function public.employee_save_availability(text,date,text,jsonb) to anon, authenticated;
grant execute on function public.employee_manager_reset_password(uuid) to authenticated;


-- Manager-only status list: never expose password hashes to the client.
create or replace function public.employee_password_statuses()
returns table(employee_id uuid, has_password boolean)
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_manager() then
    raise exception 'אין הרשאת מנהלת';
  end if;

  return query
  select e.id, (e.password_hash is not null)
  from public.employees e
  where coalesce(e.archived, false) = false
  order by e.full_name;
end;
$$;

revoke all on function public.employee_password_statuses() from public, anon;
grant execute on function public.employee_password_statuses() to authenticated;
