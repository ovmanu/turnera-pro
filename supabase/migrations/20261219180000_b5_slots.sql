-- B5: business settings, public service catalog and available slots.
-- Booking grid (docs/BACKLOG.md): business time zone America/Argentina/Buenos_Aires;
-- dates from today to today + 30 days; starts every N minutes (settings) from the opening
-- time of that day; the whole duration fits before closing; no row in business_hours =
-- closed. The grid is generated in one place, private.grid_slots, which book_appointment
-- (B6) will reuse to re-validate a requested start.
-- Errors raised by the public functions carry a stable code as the message (SQLSTATE P0001):
--   INVALID_SERVICE  service missing or inactive
--   INVALID_INPUT    a required argument is null

-- 1. Settings: a single row (id is always true).
create table public.settings (
  id boolean primary key default true check (id),
  slot_step_minutes smallint not null default 30
    constraint settings_slot_step_check check (slot_step_minutes in (15, 30)),
  updated_at timestamptz not null default now()
);

comment on table public.settings is 'Business settings, single row. slot_step_minutes: minutes between bookable starts.';

insert into public.settings (id) values (true);

alter table public.settings enable row level security;
revoke all on public.settings from anon, authenticated;
-- The owner reads and changes the step (B10). No insert or delete: the row always exists.
grant select on public.settings to authenticated;
grant update (slot_step_minutes, updated_at) on public.settings to authenticated;

create policy settings_owner_select on public.settings
  for select to authenticated
  using ((select private.is_owner()));

create policy settings_owner_update on public.settings
  for update to authenticated
  using ((select private.is_owner()))
  with check ((select private.is_owner()));

-- 2. The grid: every bookable start for a duration on a local date, ignoring appointments
--    and the current time. Business rules only; callers add availability checks.
create function private.grid_slots(p_duration_minutes integer, p_date date)
returns table (starts_at timestamptz)
language sql
stable
set search_path = ''
as $$
  with params as (
    select
      'America/Argentina/Buenos_Aires'::text as tz,
      (now() at time zone 'America/Argentina/Buenos_Aires')::date as today,
      (select s.slot_step_minutes from public.settings s where s.id) as step
  )
  select g.starts_at
  from params p
  join public.business_hours h on h.weekday = extract(dow from p_date)
  cross join lateral generate_series(
    (p_date + h.opens_at) at time zone p.tz,
    -- timestamp arithmetic: time - interval would wrap around midnight
    ((p_date + h.closes_at) - make_interval(mins => p_duration_minutes)) at time zone p.tz,
    make_interval(mins => p.step)
  ) as g(starts_at)
  where p_date between p.today and p.today + 30
    and p_duration_minutes > 0
  order by g.starts_at;
$$;

revoke all on function private.grid_slots(integer, date) from public, anon, authenticated;

-- 3. Public catalog: active services only, explicit columns.
create function public.list_active_services()
returns table (id bigint, name text, duration_minutes integer, price numeric)
language sql
stable
security definer
set search_path = ''
as $$
  select s.id, s.name, s.duration_minutes, s.price
  from public.services s
  where s.active
  order by s.name, s.id;
$$;

revoke all on function public.list_active_services() from public, anon, authenticated;
grant execute on function public.list_active_services() to anon, authenticated;

-- 4. Available starts for a service on a local date: the grid minus starts already past
--    and starts whose range overlaps an active appointment. Returns start times only.
create function public.get_available_slots(p_service_id bigint, p_date date)
returns table (starts_at timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_duration integer;
begin
  if p_service_id is null or p_date is null then
    raise exception 'INVALID_INPUT';
  end if;

  select s.duration_minutes into v_duration
  from public.services s
  where s.id = p_service_id and s.active;
  if not found then
    raise exception 'INVALID_SERVICE';
  end if;

  return query
  select g.starts_at
  from private.grid_slots(v_duration, p_date) g
  where g.starts_at > now()
    and not exists (
      select 1
      from public.appointments a
      where a.status = 'active'
        and tstzrange(a.starts_at, a.ends_at, '[)')
            && tstzrange(g.starts_at, g.starts_at + make_interval(mins => v_duration), '[)')
    )
  order by g.starts_at;
end;
$$;

revoke all on function public.get_available_slots(bigint, date) from public, anon, authenticated;
grant execute on function public.get_available_slots(bigint, date) to anon, authenticated;
