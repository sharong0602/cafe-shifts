-- Manager-only access to the employees table.
-- Run this in Supabase SQL Editor while signed in as the project owner.

create or replace function public.is_manager()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.profiles
    where id = auth.uid()
      and role = 'manager'
  );
$$;

revoke all on function public.is_manager() from public;
grant execute on function public.is_manager() to authenticated;

alter table public.employees enable row level security;

drop policy if exists "Managers can manage employees" on public.employees;

create policy "Managers can manage employees"
on public.employees
for all
to authenticated
using (public.is_manager())
with check (public.is_manager());
