-- B3 tests: appointment and table rules. Run with scripts/test-db.ps1.
-- Everything runs in one DO block that always ends with an exception, so all test data is
-- rolled back. Success is the exact message DB_TESTS_PASSED; any other error is a failure.
-- Isolation: test rows are addressed by the ids they return, never by name, and the block
-- first removes (inside the same rolled-back transaction) any real appointment in the test
-- window, so existing data cannot make a case pass or fail.
-- Where several constraints could reject a row, the handler checks which one did.
do $$
declare
  svc bigint;
  svc2 bigint;
  first_id bigint;
  touching_id bigint;
  other_id bigint;
  con text;
  t0 constant timestamptz := '2030-01-07 10:00:00-03';
begin
  delete from public.appointments
  where tstzrange(starts_at, ends_at, '[)') && tstzrange(t0 - interval '1 day', t0 + interval '1 day', '[)');

  insert into public.services (name, duration_minutes, price)
  values ('__test service__', 30, 1000)
  returning id into svc;
  insert into public.services (name, duration_minutes, price)
  values ('__test service 2__', 60, 2000)
  returning id into svc2;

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

  -- 1b. Full containment: a longer appointment covering an existing one is rejected.
  begin
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc2, '__test service 2__', 60, 2000, 'Test B2', '1100000000',
            t0 - interval '15 min', t0 + interval '45 min');
    raise exception 'FAIL 1b: containing appointment was accepted';
  exception when exclusion_violation then null;
  end;

  -- 1c. Overlap across different services is rejected (one professional, one agenda).
  begin
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc2, '__test service 2__', 60, 2000, 'Test B3', '1100000000',
            t0 + interval '15 min', t0 + interval '75 min');
    raise exception 'FAIL 1c: overlap with another service was accepted';
  exception when exclusion_violation then null;
  end;

  -- 2. Touching ends is not a conflict (half-open ranges).
  insert into public.appointments
    (service_id, service_name, service_duration_minutes, service_price,
     customer_name, customer_phone, starts_at, ends_at)
  values (svc, '__test service__', 30, 1000, 'Test C', '1100000000',
          t0 + interval '30 min', t0 + interval '60 min')
  returning id into touching_id;

  -- 3. A cancelled appointment frees its slot.
  update public.appointments set status = 'cancelled', cancelled_at = now() where id = first_id;
  insert into public.appointments
    (service_id, service_name, service_duration_minutes, service_price,
     customer_name, customer_phone, starts_at, ends_at)
  values (svc, '__test service__', 30, 1000, 'Test D', '1100000000', t0, t0 + interval '30 min')
  returning id into other_id;

  -- 3b. Two cancelled appointments can share a slot.
  update public.appointments set status = 'cancelled', cancelled_at = now() where id = other_id;
  -- (first_id and other_id are now both cancelled on the same range: no error expected.)

  -- 4. Reactivating a cancelled appointment whose slot was taken is rejected.
  insert into public.appointments
    (service_id, service_name, service_duration_minutes, service_price,
     customer_name, customer_phone, starts_at, ends_at)
  values (svc, '__test service__', 30, 1000, 'Test D2', '1100000000', t0, t0 + interval '30 min');
  begin
    update public.appointments set status = 'active', cancelled_at = null where id = first_id;
    raise exception 'FAIL 4: reactivation over a taken slot was accepted';
  exception when exclusion_violation then null;
  end;

  -- 5. Empty or reversed ranges are rejected. With service durations of at least 5 minutes
  --    such a range also breaks appointments_duration_matches_service, so either constraint
  --    is accepted here (appointments_ends_after_starts is defense in depth).
  begin
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc, '__test service__', 30, 1000, 'Test E', '1100000000',
            t0 + interval '2 hours', t0 + interval '2 hours');
    raise exception 'FAIL 5a: empty range was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con not in ('appointments_ends_after_starts', 'appointments_duration_matches_service') then
      raise exception 'FAIL 5a: rejected by unexpected constraint %', con;
    end if;
  end;
  begin
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc, '__test service__', 30, 1000, 'Test E2', '1100000000',
            t0 + interval '2 hours', t0 + interval '90 min');
    raise exception 'FAIL 5b: reversed range was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con not in ('appointments_ends_after_starts', 'appointments_duration_matches_service') then
      raise exception 'FAIL 5b: rejected by unexpected constraint %', con;
    end if;
  end;

  -- 6. A range that does not match the service duration is rejected.
  begin
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc, '__test service__', 30, 1000, 'Test F', '1100000000',
            t0 + interval '3 hours', t0 + interval '3 hours 45 min');
    raise exception 'FAIL 6: duration mismatch was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con <> 'appointments_duration_matches_service' then
      raise exception 'FAIL 6: rejected by unexpected constraint %', con;
    end if;
  end;

  -- 7. A service with appointments cannot be deleted.
  begin
    delete from public.services where id = svc;
    raise exception 'FAIL 7: used service was deleted';
  exception when foreign_key_violation then null;
  end;

  -- 8. Cancelled requires cancelled_at, and active forbids it.
  begin
    update public.appointments set status = 'cancelled', cancelled_at = null where id = touching_id;
    raise exception 'FAIL 8a: cancelled without cancelled_at was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con <> 'appointments_check' then raise exception 'FAIL 8a: unexpected constraint %', con; end if;
  end;
  begin
    update public.appointments set cancelled_at = now() where id = touching_id;
    raise exception 'FAIL 8b: active with cancelled_at was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con <> 'appointments_check' then raise exception 'FAIL 8b: unexpected constraint %', con; end if;
  end;

  -- 9. Unknown status is rejected.
  begin
    update public.appointments set status = 'done' where id = touching_id;
    raise exception 'FAIL 9: unknown status was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con <> 'appointments_status_check' then raise exception 'FAIL 9: unexpected constraint %', con; end if;
  end;

  -- 10. Business hours must close after they open.
  begin
    insert into public.business_hours (weekday, opens_at, closes_at) values (0, '18:00', '09:00');
    raise exception 'FAIL 10: closing before opening was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con <> 'business_hours_check' then raise exception 'FAIL 10: unexpected constraint %', con; end if;
  end;

  -- 11. Service price and duration limits ('NaN' is a numeric value in PostgreSQL).
  begin
    insert into public.services (name, duration_minutes, price) values ('__bad__', 30, -1);
    raise exception 'FAIL 11a: negative price was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con <> 'services_price_check' then raise exception 'FAIL 11a: unexpected constraint %', con; end if;
  end;
  begin
    insert into public.services (name, duration_minutes, price) values ('__bad__', 30, 'NaN');
    raise exception 'FAIL 11b: NaN price was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con <> 'services_price_check' then raise exception 'FAIL 11b: unexpected constraint %', con; end if;
  end;
  begin
    insert into public.services (name, duration_minutes, price) values ('__bad__', 0, 100);
    raise exception 'FAIL 11c: zero duration was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con <> 'services_duration_minutes_check' then raise exception 'FAIL 11c: unexpected constraint %', con; end if;
  end;

  -- 12. Snapshot columns follow the same limits as services.
  begin
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc, '__test service__', 30, 'NaN', 'Test G', '1100000000',
            t0 + interval '5 hours', t0 + interval '5 hours 30 min');
    raise exception 'FAIL 12a: NaN snapshot price was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con <> 'appointments_service_price_check' then raise exception 'FAIL 12a: unexpected constraint %', con; end if;
  end;
  begin
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc, '  ', 30, 1000, 'Test H', '1100000000',
            t0 + interval '5 hours', t0 + interval '5 hours 30 min');
    raise exception 'FAIL 12b: empty snapshot name was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con <> 'appointments_service_name_check' then raise exception 'FAIL 12b: unexpected constraint %', con; end if;
  end;

  -- 13. Phone: normalized digits with optional leading '+', 8 to 15 digits.
  begin
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc, '__test service__', 30, 1000, 'Test I', 'call me maybe',
            t0 + interval '5 hours', t0 + interval '5 hours 30 min');
    raise exception 'FAIL 13a: phone with letters was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con <> 'appointments_customer_phone_check' then raise exception 'FAIL 13a: unexpected constraint %', con; end if;
  end;
  begin
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc, '__test service__', 30, 1000, 'Test J', '11 5555-1234',
            t0 + interval '5 hours', t0 + interval '5 hours 30 min');
    raise exception 'FAIL 13b: unnormalized phone was accepted';
  exception when check_violation then
    get stacked diagnostics con = constraint_name;
    if con <> 'appointments_customer_phone_check' then raise exception 'FAIL 13b: unexpected constraint %', con; end if;
  end;
  insert into public.appointments
    (service_id, service_name, service_duration_minutes, service_price,
     customer_name, customer_phone, starts_at, ends_at)
  values (svc, '__test service__', 30, 1000, 'Test K', '+5491155551234',
          t0 + interval '5 hours', t0 + interval '5 hours 30 min');

  -- 14. Editing a service does not change the snapshot of existing appointments.
  update public.services set name = '__renamed__', price = 9999, duration_minutes = 45 where id = svc;
  if not exists (
    select 1 from public.appointments
    where id = touching_id and service_name = '__test service__'
      and service_price = 1000 and service_duration_minutes = 30
  ) then
    raise exception 'FAIL 14: appointment snapshot changed after editing the service';
  end if;

  raise exception 'DB_TESTS_PASSED';
end
$$;
