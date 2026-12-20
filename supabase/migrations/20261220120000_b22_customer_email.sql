-- B22: optional customer contact email on appointments.
-- The email is a contact field only (no accounts, no email is ever sent in stage 2).
-- Existing rows stay valid (NULL). The column is readable by the owner through the existing
-- SELECT policy/grant on appointments; anon has no access to the table.
-- book_appointment gets a fifth argument with DEFAULT NULL, so clients that send four arguments
-- keep working during the deploy. The email is trimmed and lower-cased; when present it must be
-- at most 254 characters and look like local@domain.tld, otherwise INVALID_INPUT.

alter table public.appointments add column customer_email text;

alter table public.appointments
  add constraint appointments_customer_email_check
  check (customer_email is null
         or (length(customer_email) <= 254 and customer_email ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'));

drop function public.book_appointment(bigint, timestamptz, text, text);

create function public.book_appointment(
  p_service_id bigint,
  p_starts_at timestamptz,
  p_customer_name text,
  p_customer_phone text,
  p_customer_email text default null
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
  v_email text := nullif(lower(btrim(p_customer_email)), '');
  v_service public.services%rowtype;
  v_local_date date;
  v_constraint text;
begin
  if p_service_id is null or p_starts_at is null
     or v_name is null or length(v_name) not between 1 and 100
     or v_phone !~ '^\+?[0-9]{8,15}$'
     or (v_email is not null
         and (length(v_email) > 254 or v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')) then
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
       customer_name, customer_phone, customer_email, starts_at, ends_at)
    values
      (v_service.id, v_service.name, v_service.duration_minutes, v_service.price,
       v_name, v_phone, v_email, p_starts_at,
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

revoke all on function public.book_appointment(bigint, timestamptz, text, text, text) from public, anon, authenticated;
grant execute on function public.book_appointment(bigint, timestamptz, text, text, text) to anon, authenticated;
