-- NEXORA ESPORTS core database setup
-- Run this once in Supabase Dashboard -> SQL Editor.
-- Then promote the intended administrator using the SQL shown at the bottom.

create extension if not exists pgcrypto;

-- Admin profiles. New sign-ups are members by default; never self-promote.
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  role text not null default 'member' check (role in ('member','owner','admin','manager')),
  created_at timestamptz not null default now()
);

alter table public.profiles add column if not exists display_name text not null default '';
alter table public.profiles add column if not exists role text not null default 'member';
alter table public.profiles add column if not exists created_at timestamptz not null default now();

alter table public.profiles enable row level security;
grant select on public.profiles to authenticated;

drop policy if exists "Users can read own NEXORA profile" on public.profiles;
create policy "Users can read own NEXORA profile"
on public.profiles for select to authenticated
using (id = auth.uid());

-- Create a basic member profile for each newly-created auth user.
create or replace function public.nexora_handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name, role)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'display_name', ''),
    'member'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists nexora_on_auth_user_created on auth.users;
create trigger nexora_on_auth_user_created
after insert on auth.users
for each row execute procedure public.nexora_handle_new_user();

-- Private club state used by the admin panel.
create table if not exists public.club_state (
  id integer primary key check (id = 1),
  state jsonb not null default '{}'::jsonb,
  updated_by uuid references auth.users(id),
  updated_at timestamptz not null default now()
);

alter table public.club_state enable row level security;
grant select, insert, update on public.club_state to authenticated;

drop policy if exists "NEXORA admins read club state" on public.club_state;
create policy "NEXORA admins read club state"
on public.club_state for select to authenticated
using (exists (
  select 1 from public.profiles p
  where p.id = auth.uid() and p.role in ('owner','admin','manager')
));

drop policy if exists "NEXORA admins create club state" on public.club_state;
create policy "NEXORA admins create club state"
on public.club_state for insert to authenticated
with check (
  id = 1 and exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.role in ('owner','admin','manager')
  )
);

drop policy if exists "NEXORA admins update club state" on public.club_state;
create policy "NEXORA admins update club state"
on public.club_state for update to authenticated
using (exists (
  select 1 from public.profiles p
  where p.id = auth.uid() and p.role in ('owner','admin','manager')
))
with check (
  id = 1 and exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.role in ('owner','admin','manager')
  )
);

-- Private audit history used by admin saves.
create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor uuid references auth.users(id),
  action text not null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table public.audit_logs enable row level security;
grant select, insert on public.audit_logs to authenticated;

drop policy if exists "NEXORA admins read audit logs" on public.audit_logs;
create policy "NEXORA admins read audit logs"
on public.audit_logs for select to authenticated
using (exists (
  select 1 from public.profiles p
  where p.id = auth.uid() and p.role in ('owner','admin','manager')
));

drop policy if exists "NEXORA admins write audit logs" on public.audit_logs;
create policy "NEXORA admins write audit logs"
on public.audit_logs for insert to authenticated
with check (
  actor = auth.uid() and exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.role in ('owner','admin','manager')
  )
);

-- IMPORTANT: after running this setup, replace the email below with the
-- exact email used for the admin login, then run this separately:
-- update public.profiles
-- set role = 'owner'
-- where id = (select id from auth.users where email = 'YOUR_ADMIN_EMAIL');
