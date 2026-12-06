-- Persistent waiter staffing settings (one value for morning and one for evening).
create table if not exists public.staffing_settings (
  shift_type text primary key check (shift_type in ('morning','evening')),
  waiter_count integer not null default 0 check (waiter_count >= 0),
  updated_at timestamptz not null default now()
);

alter table public.staffing_settings enable row level security;

drop policy if exists "Managers can manage staffing settings" on public.staffing_settings;
create policy "Managers can manage staffing settings"
on public.staffing_settings
for all
to authenticated
using (public.is_manager())
with check (public.is_manager());

insert into public.staffing_settings (shift_type, waiter_count)
values ('morning', 3), ('evening', 5)
on conflict (shift_type) do nothing;

grant select, insert, update on public.staffing_settings to authenticated;
