-- B22 tests: customer_email on appointments and book_appointment. Run with scripts/test-db.ps1.
-- One DO block, always rolled back, success = exact message DB_TESTS_PASSED.
do $$
declare
  tz constant text := 'America/Argentina/Buenos_Aires';
  owner_id constant uuid := '00000000-0000-4000-8000-000000000001';
  today date := (now() at time zone 'America/Argentina/Buenos_Aires')::date;
  d date := today + 7;
  svc bigint;
  n integer;
  msg text;
  em text;
  bad text;
begin
  delete from public.business_hours;
  delete from public.appointments
  where status = 'active' and starts_at >= (today - 1)::timestamp at time zone tz;
  update public.services set active = false;
  update public.settings set slot_step_minutes = 30;
  insert into public.business_hours (weekday, opens_at, closes_at)
  select wd, '09:00', '12:00' from generate_series(0, 6) wd;
  insert into public.services (name, duration_minutes, price) values ('__mail__', 30, 1000) returning id into svc;

  -- 1. anon books with an email: stored trimmed and lower-cased.
  set local role anon;
  perform public.book_appointment(svc, (d + time '09:00') at time zone tz, 'Ana', '1155550000', '  Ana.Prueba@Example.COM ');
  reset role;
  select customer_email into em from public.appointments
  where service_id = svc and starts_at = (d + time '09:00') at time zone tz;
  if em is distinct from 'ana.prueba@example.com' then raise exception 'FAIL 1: stored email %', em; end if;

  -- 2. Without email (four arguments, and blank): stored as NULL, booking still works.
  set local role anon;
  perform public.book_appointment(svc, (d + time '09:30') at time zone tz, 'Bob', '1155550001');
  perform public.book_appointment(svc, (d + time '10:00') at time zone tz, 'Cai', '1155550002', '   ');
  reset role;
  select count(*) into n from public.appointments
  where service_id = svc and customer_email is null;
  if n <> 2 then raise exception 'FAIL 2: % rows without email, expected 2', n; end if;

  -- 3. Invalid emails are rejected with INVALID_INPUT and nothing is stored.
  foreach bad in array array['plain', 'a@b', '@x.com', 'a b@x.com', 'a@@x.com', repeat('x', 250) || '@x.com'] loop
    begin
      set local role anon;
      perform public.book_appointment(svc, (d + time '10:30') at time zone tz, 'Dan', '1155550003', bad);
      raise exception 'FAIL 3: email "%" accepted', bad;
    exception when raise_exception then
      get stacked diagnostics msg = message_text;
      if msg <> 'INVALID_INPUT' then raise exception 'FAIL 3: "%" gave %', bad, msg; end if;
    end;
  end loop;
  reset role;
  select count(*) into n from public.appointments where service_id = svc and starts_at = (d + time '10:30') at time zone tz;
  if n <> 0 then raise exception 'FAIL 3b: a rejected booking was stored'; end if;

  -- 4. The table constraint also rejects malformed values written directly.
  begin
    update public.appointments set customer_email = 'not-an-email' where service_id = svc;
    raise exception 'FAIL 4: constraint accepted a malformed email';
  exception when check_violation then null;
  end;

  -- 5. anon cannot read emails (no table access); the owner can.
  begin
    set local role anon;
    perform customer_email from public.appointments;
    raise exception 'FAIL 5a: anon read appointments';
  exception when insufficient_privilege then null;
  end;
  insert into public.owners (user_id) values (owner_id);
  perform set_config('request.jwt.claims',
    json_build_object('sub', owner_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from public.appointments where customer_email = 'ana.prueba@example.com';
  if n <> 1 then raise exception 'FAIL 5b: owner sees % rows with the email, expected 1', n; end if;
  -- the owner can book too, with an email
  perform public.book_appointment(svc, (d + time '11:00') at time zone tz, 'Phone', '1155550004', 'tel@example.com');
  perform public.book_appointment(svc, (d + time '11:30') at time zone tz, 'Phone2', '1155550005');
  -- R4: the owner reads the exact value of the fixture row (by start time, not only by email).
  select customer_email into em from public.appointments
  where service_id = svc and starts_at = (d + time '11:00') at time zone tz;
  if em is distinct from 'tel@example.com' then raise exception 'FAIL 5c: owner read email %', em; end if;
  select count(*) into n from public.appointments
  where service_id = svc and starts_at = (d + time '11:30') at time zone tz and customer_email is null;
  if n <> 1 then raise exception 'FAIL 5d: owner booking without email not stored as NULL'; end if;
  -- R4: no API role can edit the column directly (UPDATE is revoked for authenticated).
  begin
    update public.appointments set customer_email = 'x@example.com' where service_id = svc;
    raise exception 'FAIL 5e: owner updated customer_email directly';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- 6. An authenticated non-owner sees no appointments, so no emails.
  perform set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-4000-8000-000000000002', 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from public.appointments;
  if n <> 0 then raise exception 'FAIL 6: non-owner sees % appointments', n; end if;
  select count(*) into n from public.appointments where service_id = svc and customer_email is not null;
  if n <> 0 then raise exception 'FAIL 6b: non-owner filtered by the fixture and saw % rows', n; end if;
  begin
    update public.appointments set customer_email = 'x@example.com' where service_id = svc;
    raise exception 'FAIL 6c: non-owner updated customer_email';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- 7. Only the five-argument function exists, and anon may execute it.
  select count(*) into n from pg_proc p join pg_namespace s on s.oid = p.pronamespace
  where s.nspname = 'public' and p.proname = 'book_appointment';
  if n <> 1 then raise exception 'FAIL 7: % overloads of book_appointment', n; end if;
  if not has_function_privilege('anon', 'public.book_appointment(bigint, timestamptz, text, text, text)', 'execute') then
    raise exception 'FAIL 7b: anon cannot execute book_appointment';
  end if;

  raise exception 'DB_TESTS_PASSED';
end
$$;
