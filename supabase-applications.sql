-- NEXORA ESPORTS public player applications
-- Run once in Supabase Dashboard -> SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.applications (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  name text not null check (char_length(name) between 2 and 40),
  game_id text not null check (char_length(game_id) between 3 and 24),
  role text not null check (role in ('GOLD LANE','JUNGLE','MID LANE','ROAM','EXP LANE','FLEX')),
  rank text not null,
  contact text not null check (char_length(contact) between 2 and 80),
  experience text not null default '',
  message text not null default '',
  status text not null default 'Yeni' check (status in ('Yeni','İnceleniyor','Kabul edildi','Reddedildi'))
);

alter table public.applications enable row level security;

grant insert (name, game_id, role, rank, contact, experience, message)
on public.applications to anon, authenticated;
grant select, update, delete on public.applications to authenticated;

drop policy if exists "Public can submit applications" on public.applications;
create policy "Public can submit applications"
on public.applications for insert
to anon, authenticated
with check (status = 'Yeni');

drop policy if exists "NEXORA admins can read applications" on public.applications;
create policy "NEXORA admins can read applications"
on public.applications for select
to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('owner','admin','manager')
  )
);

drop policy if exists "NEXORA admins can update applications" on public.applications;
create policy "NEXORA admins can update applications"
on public.applications for update
to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('owner','admin','manager')
  )
)
with check (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('owner','admin','manager')
  )
);

drop policy if exists "NEXORA admins can delete applications" on public.applications;
create policy "NEXORA admins can delete applications"
on public.applications for delete
to authenticated
using (
  exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('owner','admin','manager')
  )
);
