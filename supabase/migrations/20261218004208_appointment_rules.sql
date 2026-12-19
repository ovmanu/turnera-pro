-- B3: appointment rules enforced by the database, so no client (or bug) can bypass them.

alter table public.appointments
  add constraint appointments_ends_after_starts
    check (ends_at > starts_at),
  -- The stored range must match the service snapshot duration.
  add constraint appointments_duration_matches_service
    check (ends_at = starts_at + make_interval(mins => service_duration_minutes)),
  -- Half-open ranges: an appointment ending at 10:30 does not conflict with one starting at 10:30.
  -- Only active appointments block a slot; cancelled ones are kept but free it.
  -- Concurrent bookings of the same slot: exactly one wins, the other gets SQLSTATE 23P01.
  add constraint appointments_no_overlap
    exclude using gist (tstzrange(starts_at, ends_at, '[)') with &&)
    where (status = 'active');
