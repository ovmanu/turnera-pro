-- B26 (PENDING, NOT in supabase/migrations on purpose): require the customer email in the database.
-- Decided by the owner on 2026-12-20 (voice call, to be confirmed in writing before applying).
-- DO NOT apply before the stage-2 frontend is deployed: the old frontend sends no email, so every
-- public booking would fail with INVALID_INPUT. Rule: email required unless private.is_owner()
-- (the owner may book by phone without it); NULL stays valid for historical rows.
--
-- To apply (only with the owner's written approval, after the frontend deploy is verified):
--   1. git mv supabase/pending/20261221000000_b26_require_email.sql supabase/migrations/
--   2. replace supabase/tests/customer_email.sql section 2 (anon without email works) by the cases
--      of supabase/pending/b26_require_email_test.sql, or move that file into supabase/tests/
--   3. supabase db push --remote, then scripts/test-db.ps1 -Yes
-- The signature does not change (CREATE OR REPLACE keeps the grants).

create or replace function public.book_appointment(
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
     -- B26: the email is required unless the caller is the owner (phone bookings).
     or (v_email is null and not private.is_owner())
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
