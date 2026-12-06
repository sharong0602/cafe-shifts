-- Initial database schema. Apply in Supabase SQL Editor.
create extension if not exists pgcrypto;
create table if not exists public.employees (
 id uuid primary key default gen_random_uuid(),
 full_name text not null,
 phone text not null unique,
 role text not null check (role in ('waiter','runner')),
 active boolean not null default true,
 created_at timestamptz not null default now()
);
create table if not exists public.weeks (
 id uuid primary key default gen_random_uuid(),
 week_start date not null unique,
 submissions_open boolean not null default true,
 deadline timestamptz,
 created_at timestamptz not null default now()
);
create table if not exists public.availability (
 id uuid primary key default gen_random_uuid(),
 week_id uuid not null references public.weeks(id) on delete cascade,
 employee_id uuid not null references public.employees(id) on delete cascade,
 availability jsonb not null default '{}'::jsonb,
 note text not null default '',
 updated_at timestamptz not null default now(),
 unique(week_id, employee_id)
);
create table if not exists public.shift_targets (
 id uuid primary key default gen_random_uuid(),
 week_id uuid not null references public.weeks(id) on delete cascade,
 day_index int not null check(day_index between 0 and 6),
 shift text not null check(shift in ('morning','evening')),
 waiter_count int not null default 0,
 runner_count int not null default 0,
 unique(week_id,day_index,shift)
);
create table if not exists public.assignments (
 id uuid primary key default gen_random_uuid(),
 week_id uuid not null references public.weeks(id) on delete cascade,
 day_index int not null check(day_index between 0 and 6),
 shift text not null check(shift in ('morning','evening')),
 employee_id uuid not null references public.employees(id) on delete cascade,
 role text not null check(role in ('waiter','runner')),
 created_at timestamptz not null default now(),
 unique(week_id,day_index,shift,employee_id)
);
-- Security is intentionally not enabled until authenticated manager and employee
-- access flows are connected. Do not expose these tables publicly as-is.
