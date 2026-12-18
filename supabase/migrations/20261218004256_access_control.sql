-- B4: who can do what.
--   anon (public page): no table access at all. It will only call the RPC functions of B5/B6.
--   authenticated: table access only if the user is in public.owners (checked by RLS).
-- Sign-ups are disabled in the Auth settings, but RLS does not rely on that: an authenticated
-- user who is not an owner sees and changes nothing.

-- Owners of the business. user_id is auth.users.id; rows are added by hand (SQL editor),
-- never from the client. No foreign key to auth.users so tests can use synthetic ids.
create table public.owners (
  user_id uuid primary key,
  created_at timestamptz not null default now()
);

alter table public.owners enable row level security;

-- Helper schema not exposed by the Data API.
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

-- security definer so it can read owners regardless of RLS; fixed search_path to avoid hijacking.
create function private.is_owner()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.owners where user_id = (select auth.uid()));
$$;

revoke all on function private.is_owner() from public;
grant execute on function private.is_owner() to authenticated;

-- Explicit privileges (automatic API grants are off for this project). Start from nothing.
revoke all on public.services, public.business_hours, public.appointments, public.owners
  from anon, authenticated;

grant select, insert, update, delete on public.services to authenticated;
grant select, insert, update, delete on public.business_hours to authenticated;
-- Appointments are created only through book_appointment (B6). The owner can read them and
-- cancel or reactivate them: only status and cancelled_at are updatable, nothing is deleted.
grant select on public.appointments to authenticated;
grant update (status, cancelled_at) on public.appointments to authenticated;
grant select on public.owners to authenticated;

create policy services_owner_all on public.services
  for all to authenticated
  using ((select private.is_owner()))
  with check ((select private.is_owner()));

create policy business_hours_owner_all on public.business_hours
  for all to authenticated
  using ((select private.is_owner()))
  with check ((select private.is_owner()));

create policy appointments_owner_select on public.appointments
  for select to authenticated
  using ((select private.is_owner()));

create policy appointments_owner_update on public.appointments
  for update to authenticated
  using ((select private.is_owner()))
  with check ((select private.is_owner()));

-- An owner can see their own row (lets the frontend check "am I the owner?").
create policy owners_select_self on public.owners
  for select to authenticated
  using (user_id = (select auth.uid()));
