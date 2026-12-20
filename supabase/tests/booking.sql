-- B6 tests: book_appointment. Run with scripts/test-db.ps1.
-- Same pattern as the other tests: one DO block, always rolled back,
-- success = exact message DB_TESTS_PASSED.
-- Concurrent bookings cannot be simulated in one session: see scripts/test-concurrency.ps1.
-- Isolation: inside the rolled-back transaction the block clears business hours, deactivates
-- real services and removes active appointments in the horizon, then builds its own fixture.
do $$
declare
  tz constant text := 'America/Argentina/Buenos_Aires';
  owner_id constant uuid := '00000000-0000-4000-8000-000000000001';
  today date := (now() at time zone 'America/Argentina/Buenos_Aires')::date;
  d date;
  svc30 bigint;
  svc60 bigint;
  svc_off bigint;
  n integer;
  msg text;
  res text;
  r record;
  closed_wd integer;
begin
  d := today + 7;
  closed_wd := extract(dow from d + 1);

  -- Fixture (as the migration owner, bypasses RLS).
  delete from public.business_hours;
  delete from public.appointments
  where status = 'active' and starts_at >= (today - 1)::timestamp at time zone tz;
  update public.services set active = false;
  update public.settings set slot_step_minutes = 30;
  insert into public.business_hours (weekday, opens_at, closes_at)
  select wd, '09:00', '12:00' from generate_series(0, 6) wd where wd <> closed_wd;
  insert into public.services (name, duration_minutes, price) values ('__cut__', 30, 1000) returning id into svc30;
  insert into public.services (name, duration_minutes, price) values ('__color__', 60, 2500.50) returning id into svc60;
  insert into public.services (name, duration_minutes, price, active) values ('__off__', 30, 1000, false) returning id into svc_off;

  -- 1. The confirmation exposes service and times only.
  res := pg_get_function_result('public.book_appointment(bigint, timestamptz, text, text, text)'::regprocedure);
  if res <> 'TABLE(service_name text, starts_at timestamp with time zone, ends_at timestamp with time zone)' then
    raise exception 'FAIL 1: confirmation columns are %', res;
  end if;

  -- 2. anon books a free slot; snapshot comes from the service, input is normalized.
  set local role anon;
  select * into r from public.book_appointment(svc60, (d + time '10:00') at time zone tz, '  Ana Pérez ', '+54 9 (11) 5555-1234', 'test@example.com');
  reset role;
  if r.service_name is distinct from '__color__'
     or r.starts_at is distinct from (d + time '10:00') at time zone tz
     or r.ends_at is distinct from (d + time '11:00') at time zone tz then
    raise exception 'FAIL 2a: confirmation %', r;
  end if;
  select count(*) into n from public.appointments
  where service_id = svc60 and status = 'active'
    and service_name = '__color__' and service_duration_minutes = 60 and service_price = 2500.50
    and customer_name = 'Ana Pérez' and customer_phone = '+5491155551234'
    and starts_at = (d + time '10:00') at time zone tz;
  if n <> 1 then raise exception 'FAIL 2b: stored appointment not as expected'; end if;

  -- 3. The slot is no longer offered.
  set local role anon;
  select count(*) into n from public.get_available_slots(svc30, d)
  where starts_at in ((d + time '10:00') at time zone tz, (d + time '10:30') at time zone tz);
  reset role;
  if n <> 0 then raise exception 'FAIL 3: booked range still offered (% slots)', n; end if;

  -- 4. Errors, each with its code. Helper pattern: run as anon, expect one message.
  -- 4a. Same slot again, and an overlapping start of another service.
  begin
    set local role anon;
    perform public.book_appointment(svc60, (d + time '10:00') at time zone tz, 'Bob', '1155550000', 'test@example.com');
    raise exception 'FAIL 4a: double booking accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'SLOT_TAKEN' then raise exception 'FAIL 4a: message %', msg; end if;
  end;
  begin
    set local role anon;
    perform public.book_appointment(svc30, (d + time '10:30') at time zone tz, 'Bob', '1155550000', 'test@example.com');
    raise exception 'FAIL 4b: overlapping booking accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'SLOT_TAKEN' then raise exception 'FAIL 4b: message %', msg; end if;
  end;
  -- 4c. Off the grid, ending after closing, closed day, beyond the horizon.
  begin
    set local role anon;
    perform public.book_appointment(svc30, (d + time '09:10') at time zone tz, 'Bob', '1155550000', 'test@example.com');
    raise exception 'FAIL 4c: off-grid start accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'OUTSIDE_HOURS' then raise exception 'FAIL 4c: message %', msg; end if;
  end;
  begin
    set local role anon;
    perform public.book_appointment(svc60, (d + time '11:30') at time zone tz, 'Bob', '1155550000', 'test@example.com');
    raise exception 'FAIL 4d: booking past closing accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'OUTSIDE_HOURS' then raise exception 'FAIL 4d: message %', msg; end if;
  end;
  begin
    set local role anon;
    perform public.book_appointment(svc30, (d + 1 + time '09:00') at time zone tz, 'Bob', '1155550000', 'test@example.com');
    raise exception 'FAIL 4e: closed day accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'OUTSIDE_HOURS' then raise exception 'FAIL 4e: message %', msg; end if;
  end;
  begin
    set local role anon;
    perform public.book_appointment(svc30, (today + 31 + time '09:00') at time zone tz, 'Bob', '1155550000', 'test@example.com');
    raise exception 'FAIL 4f: date beyond 30 days accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'OUTSIDE_HOURS' then raise exception 'FAIL 4f: message %', msg; end if;
  end;
  -- 4g. Past start.
  begin
    set local role anon;
    perform public.book_appointment(svc30, (today - 1 + time '09:00') at time zone tz, 'Bob', '1155550000', 'test@example.com');
    raise exception 'FAIL 4g: past start accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'PAST' then raise exception 'FAIL 4g: message %', msg; end if;
  end;
  -- 4h. Inactive and unknown service.
  begin
    set local role anon;
    perform public.book_appointment(svc_off, (d + time '09:00') at time zone tz, 'Bob', '1155550000', 'test@example.com');
    raise exception 'FAIL 4h: inactive service accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'INVALID_SERVICE' then raise exception 'FAIL 4h: message %', msg; end if;
  end;
  begin
    set local role anon;
    perform public.book_appointment(-1, (d + time '09:00') at time zone tz, 'Bob', '1155550000', 'test@example.com');
    raise exception 'FAIL 4i: unknown service accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'INVALID_SERVICE' then raise exception 'FAIL 4i: message %', msg; end if;
  end;
  -- 4j-4n. Invalid customer data or missing arguments.
  begin
    set local role anon;
    perform public.book_appointment(svc30, (d + time '09:00') at time zone tz, '   ', '1155550000', 'test@example.com');
    raise exception 'FAIL 4j: blank name accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'INVALID_INPUT' then raise exception 'FAIL 4j: message %', msg; end if;
  end;
  begin
    set local role anon;
    perform public.book_appointment(svc30, (d + time '09:00') at time zone tz, repeat('x', 101), '1155550000', 'test@example.com');
    raise exception 'FAIL 4k: 101-character name accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'INVALID_INPUT' then raise exception 'FAIL 4k: message %', msg; end if;
  end;
  begin
    set local role anon;
    perform public.book_appointment(svc30, (d + time '09:00') at time zone tz, 'Bob', 'call me', 'test@example.com');
    raise exception 'FAIL 4l: phone with letters accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'INVALID_INPUT' then raise exception 'FAIL 4l: message %', msg; end if;
  end;
  begin
    set local role anon;
    perform public.book_appointment(svc30, (d + time '09:00') at time zone tz, 'Bob', '1234567', 'test@example.com');
    raise exception 'FAIL 4m: 7-digit phone accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'INVALID_INPUT' then raise exception 'FAIL 4m: message %', msg; end if;
  end;
  begin
    set local role anon;
    perform public.book_appointment(svc30, null, 'Bob', '1155550000', 'test@example.com');
    raise exception 'FAIL 4n: null start accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'INVALID_INPUT' then raise exception 'FAIL 4n: message %', msg; end if;
  end;

  -- 5. Touching an existing booking is fine (half-open ranges); 09:15 is bookable with step 15.
  update public.settings set slot_step_minutes = 15;
  set local role anon;
  perform public.book_appointment(svc30, (d + time '11:00') at time zone tz, 'Carla', '1155550001', 'test@example.com');
  perform public.book_appointment(svc30, (d + time '09:15') at time zone tz, 'Dario', '1155550002', 'test@example.com');
  reset role;
  update public.settings set slot_step_minutes = 30;

  -- 6. The owner can book (phone bookings from the public page).
  insert into public.owners (user_id) values (owner_id);
  perform set_config('request.jwt.claims',
    json_build_object('sub', owner_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.book_appointment(svc30, (d + time '11:30') at time zone tz, 'Phone customer', '1155550003');
  reset role;

  -- 7. Editing the service later does not change the stored snapshot.
  update public.services set name = '__renamed__', price = 1 where id = svc60;
  select count(*) into n from public.appointments
  where service_id = svc60 and service_name = '__color__' and service_price = 2500.50;
  if n <> 1 then raise exception 'FAIL 7: snapshot changed after editing the service'; end if;

  -- 8. Exactly the expected active rows were created.
  select count(*) into n from public.appointments
  where status = 'active' and starts_at >= (d)::timestamp at time zone tz
    and starts_at < (d + 1)::timestamp at time zone tz;
  if n <> 4 then raise exception 'FAIL 8: % active appointments on the test day, expected 4', n; end if;

  -- 9. Direct inserts stay forbidden for API roles (only the function creates appointments).
  begin
    set local role anon;
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc30, '__cut__', 30, 0, 'Cheap', '1155550004',
            (d + time '11:30') at time zone tz, (d + time '12:00') at time zone tz);
    raise exception 'FAIL 9: anon inserted directly';
  exception when insufficient_privilege then null;
  end;

  raise exception 'DB_TESTS_PASSED';
end
$$;
