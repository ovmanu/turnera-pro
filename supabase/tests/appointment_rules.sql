-- B3 tests: appointment rules. Run with scripts/test-db.ps1.
-- Everything runs in one DO block that always ends with an exception, so all test data is
-- rolled back. Success is the exact message DB_TESTS_PASSED; any other error is a failure.
do $$
declare
  svc bigint;
  first_id bigint;
  t0 constant timestamptz := '2030-01-07 10:00:00-03';
begin
  insert into public.services (name, duration_minutes, price)
  values ('__test service__', 30, 1000)
  returning id into svc;

  insert into public.appointments
    (service_id, service_name, service_duration_minutes, service_price,
     customer_name, customer_phone, starts_at, ends_at)
  values (svc, '__test service__', 30, 1000, 'Test A', '1100000000', t0, t0 + interval '30 min')
  returning id into first_id;

  -- 1. Overlapping active appointment is rejected.
  begin
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc, '__test service__', 30, 1000, 'Test B', '1100000000',
            t0 + interval '15 min', t0 + interval '45 min');
    raise exception 'FAIL 1: overlapping appointment was accepted';
  exception when exclusion_violation then null;
  end;

  -- 2. Touching ends is not a conflict (half-open ranges).
  insert into public.appointments
    (service_id, service_name, service_duration_minutes, service_price,
     customer_name, customer_phone, starts_at, ends_at)
  values (svc, '__test service__', 30, 1000, 'Test C', '1100000000',
          t0 + interval '30 min', t0 + interval '60 min');

  -- 3. A cancelled appointment frees its slot.
  update public.appointments set status = 'cancelled', cancelled_at = now() where id = first_id;
  insert into public.appointments
    (service_id, service_name, service_duration_minutes, service_price,
     customer_name, customer_phone, starts_at, ends_at)
  values (svc, '__test service__', 30, 1000, 'Test D', '1100000000', t0, t0 + interval '30 min');

  -- 4. Reactivating a cancelled appointment whose slot was taken is rejected.
  begin
    update public.appointments set status = 'active', cancelled_at = null where id = first_id;
    raise exception 'FAIL 4: reactivation over a taken slot was accepted';
  exception when exclusion_violation then null;
  end;

  -- 5. ends_at <= starts_at is rejected.
  begin
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc, '__test service__', 30, 1000, 'Test E', '1100000000',
            t0 + interval '2 hours', t0 + interval '2 hours');
    raise exception 'FAIL 5: empty range was accepted';
  exception when check_violation then null;
  end;

  -- 6. A range that does not match the service duration is rejected.
  begin
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc, '__test service__', 30, 1000, 'Test F', '1100000000',
            t0 + interval '3 hours', t0 + interval '3 hours 45 min');
    raise exception 'FAIL 6: duration mismatch was accepted';
  exception when check_violation then null;
  end;

  -- 7. A service with appointments cannot be deleted.
  begin
    delete from public.services where id = svc;
    raise exception 'FAIL 7: used service was deleted';
  exception when foreign_key_violation then null;
  end;

  -- 8. Cancelled requires cancelled_at (and active forbids it).
  begin
    update public.appointments set status = 'cancelled', cancelled_at = null
    where customer_name = 'Test C';
    raise exception 'FAIL 8: cancelled without cancelled_at was accepted';
  exception when check_violation then null;
  end;

  raise exception 'DB_TESTS_PASSED';
end
$$;
