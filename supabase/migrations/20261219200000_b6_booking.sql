-- B6: book_appointment, the only way to create an appointment (public page and owner alike).
-- It re-validates everything against the same grid as get_available_slots
-- (private.grid_slots), builds the service snapshot from public.services (never from the
-- client) and leaves the final word on overlaps to the exclusion constraint
-- appointments_no_overlap, which also settles concurrent requests: no manual locks.
-- Errors carry a stable code as the message (SQLSTATE P0001), checked in this order:
--   INVALID_INPUT    missing argument, name not 1-100 characters, phone not 8-15 digits
--   INVALID_SERVICE  service missing or inactive
--   PAST             start is not in the future
--   OUTSIDE_HOURS    start is not a bookable start: closed day, outside hours, off the
--                    grid, or beyond the 30-day horizon
--   SLOT_TAKEN       an active appointment overlaps (only the exclusion violation is
--                    translated; any other error is raised as is)

create function public.book_appointment(
  p_service_id bigint,
  p_starts_at timestamptz,
  p_customer_name text,
  p_customer_phone text
)
returns table (service_name text, starts_at timestamptz, ends_at timestamptz)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_name text := btrim(p_customer_name);
  -- Normalize: drop spaces, dashes, dots and brackets; keep digits and a leading '+'.
  v_phone text := regexp_replace(coalesce(p_customer_phone, ''), '[\s().-]', '', 'g');
  v_service public.services%rowtype;
  v_local_date date;
  v_constraint text;
begin
  if p_service_id is null or p_starts_at is null
     or v_name is null or length(v_name) not between 1 and 100
     or v_phone !~ '^\+?[0-9]{8,15}$' then
    raise exception 'INVALID_INPUT';
  end if;

  select * into v_service from public.services s where s.id = p_service_id and s.active;
  if not found then
    raise exception 'INVALID_SERVICE';
  end if;

  if p_starts_at <= now() then
    raise exception 'PAST';
  end if;

  v_local_date := (p_starts_at at time zone 'America/Argentina/Buenos_Aires')::date;
  if not exists (
    select 1 from private.grid_slots(v_service.duration_minutes, v_local_date) g
    where g.starts_at = p_starts_at
  ) then
    raise exception 'OUTSIDE_HOURS';
  end if;

  begin
    return query
    insert into public.appointments as a
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values
      (v_service.id, v_service.name, v_service.duration_minutes, v_service.price,
       v_name, v_phone, p_starts_at,
       p_starts_at + make_interval(mins => v_service.duration_minutes))
    returning a.service_name, a.starts_at, a.ends_at;
  exception when exclusion_violation then
    get stacked diagnostics v_constraint = constraint_name;
    if v_constraint = 'appointments_no_overlap' then
      raise exception 'SLOT_TAKEN';
    end if;
    raise;
  end;
end;
$$;

revoke all on function public.book_appointment(bigint, timestamptz, text, text) from public, anon, authenticated;
grant execute on function public.book_appointment(bigint, timestamptz, text, text) to anon, authenticated;
