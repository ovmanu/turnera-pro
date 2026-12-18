-- B2: base schema. Overlap rules (B3), policies and grants (B4) and RPC functions (B5, B6)
-- come in later migrations. RLS is enabled here with no policies: tables are closed until B4.

create table public.services (
  id bigint generated always as identity primary key,
  name text not null check (length(btrim(name)) between 1 and 100),
  duration_minutes integer not null check (duration_minutes between 5 and 480),
  price numeric(12, 2) not null default 0 check (price >= 0),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

comment on table public.services is 'Bookable services. Inactive services are not offered for new appointments.';

-- One continuous range per weekday (same model as Turnera Express). No row = closed that day.
-- weekday follows extract(dow): 0 = Sunday ... 6 = Saturday. Times are in the business time zone.
create table public.business_hours (
  weekday smallint primary key check (weekday between 0 and 6),
  opens_at time not null,
  closes_at time not null,
  check (closes_at > opens_at)
);

comment on table public.business_hours is 'Weekly opening hours, one range per weekday, business local time.';

create table public.appointments (
  id bigint generated always as identity primary key,
  -- restrict: a service that has appointments cannot be deleted, only deactivated.
  service_id bigint not null references public.services (id) on delete restrict,
  -- Snapshot of the service at booking time: editing the service does not change past appointments.
  service_name text not null,
  service_duration_minutes integer not null check (service_duration_minutes > 0),
  service_price numeric(12, 2) not null check (service_price >= 0),
  customer_name text not null check (length(btrim(customer_name)) between 1 and 100),
  customer_phone text not null check (length(btrim(customer_phone)) between 6 and 30),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  status text not null default 'active' check (status in ('active', 'cancelled')),
  created_at timestamptz not null default now(),
  cancelled_at timestamptz,
  check ((status = 'cancelled') = (cancelled_at is not null))
);

comment on table public.appointments is 'Appointments. Cancelled ones are kept (status) and free their slot.';

create index appointments_starts_at_idx on public.appointments (starts_at);
create index appointments_service_id_idx on public.appointments (service_id);

alter table public.services enable row level security;
alter table public.business_hours enable row level security;
alter table public.appointments enable row level security;
