-- NEXORA ESPORTS expansion: public partnership/invitation inbox + player photo storage
-- Run once in Supabase Dashboard -> SQL Editor.
-- This does not change or delete existing player applications.

create table if not exists public.inquiries (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  kind text not null check (kind in ('Sponsorluk Başvurusu','Turnuva Daveti','Hazırlık Maçı Daveti')),
  name text not null check (char_length(name) between 2 and 80),
  organization text not null default '',
  contact text not null check (char_length(contact) between 3 and 120),
  title text not null check (char_length(title) between 2 and 120),
  event_date date,
  format text not null default '',
  message text not null check (char_length(message) between 2 and 1500),
  status text not null default 'Yeni' check (status in ('Yeni','İnceleniyor','Yanıtlandı','Kapatıldı'))
);

alter table public.inquiries enable row level security;
grant insert (kind, name, organization, contact, title, event_date, format, message)
on public.inquiries to anon, authenticated;
grant select, update, delete on public.inquiries to authenticated;

drop policy if exists "Public can submit NEXORA inquiries" on public.inquiries;
create policy "Public can submit NEXORA inquiries"
on public.inquiries for insert to anon, authenticated
with check (status = 'Yeni');

drop policy if exists "NEXORA admins can read inquiries" on public.inquiries;
create policy "NEXORA admins can read inquiries"
on public.inquiries for select to authenticated
using (exists (
  select 1 from public.profiles p
  where p.id = auth.uid() and p.role in ('owner','admin','manager')
));

drop policy if exists "NEXORA admins can update inquiries" on public.inquiries;
create policy "NEXORA admins can update inquiries"
on public.inquiries for update to authenticated
using (exists (
  select 1 from public.profiles p
  where p.id = auth.uid() and p.role in ('owner','admin','manager')
))
with check (exists (
  select 1 from public.profiles p
  where p.id = auth.uid() and p.role in ('owner','admin','manager')
));

drop policy if exists "NEXORA admins can delete inquiries" on public.inquiries;
create policy "NEXORA admins can delete inquiries"
on public.inquiries for delete to authenticated
using (exists (
  select 1 from public.profiles p
  where p.id = auth.uid() and p.role in ('owner','admin','manager')
));

-- Publicly readable avatar images; only signed-in NEXORA admins can upload/change/delete.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('player-avatars', 'player-avatars', true, 3145728, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set
  public = true,
  file_size_limit = 3145728,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "NEXORA admins upload player avatars" on storage.objects;
create policy "NEXORA admins upload player avatars"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'player-avatars'
  and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('owner','admin','manager'))
);

drop policy if exists "NEXORA admins update player avatars" on storage.objects;
create policy "NEXORA admins update player avatars"
on storage.objects for update to authenticated
using (
  bucket_id = 'player-avatars'
  and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('owner','admin','manager'))
)
with check (
  bucket_id = 'player-avatars'
  and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('owner','admin','manager'))
);

drop policy if exists "NEXORA admins delete player avatars" on storage.objects;
create policy "NEXORA admins delete player avatars"
on storage.objects for delete to authenticated
using (
  bucket_id = 'player-avatars'
  and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('owner','admin','manager'))
);


-- Public read-only feed: expose ONLY match records from the private admin state.
-- This view intentionally does not expose applications, inquiries, staff, sponsors or admin notes.
create or replace view public.public_mlbb_matches
with (security_barrier = true)
as
select match_rows.match
from public.club_state
cross join lateral jsonb_array_elements(
  case
    when jsonb_typeof(state->'matches') = 'array' then state->'matches'
    else '[]'::jsonb
  end
) as match_rows(match)
where id = 1;

grant select on public.public_mlbb_matches to anon, authenticated;
