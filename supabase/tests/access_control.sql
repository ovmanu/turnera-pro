-- B4 tests: access control (grants + RLS). Run with scripts/test-db.ps1.
-- Same pattern as appointment_rules.sql: one DO block, always rolled back,
-- success = exact message DB_TESTS_PASSED.
-- Roles are switched with SET LOCAL ROLE and the JWT is simulated with request.jwt.claims,
-- which is what auth.uid() reads. Note: a failing sub-block rolls back its own SET LOCAL.
-- Two kinds of denial are kept apart on purpose: missing privileges raise
-- insufficient_privilege; RLS hides rows, so reads return 0 and writes affect 0 rows.
-- Isolation: rows are addressed by returned ids; real business hours are removed inside
-- the rolled-back transaction so the fixture can use any weekday.
do $$
declare
  owner_id constant uuid := '00000000-0000-4000-8000-000000000001';
  stranger_id constant uuid := '00000000-0000-4000-8000-000000000002';
  svc bigint;
  appt bigint;
  n integer;
  t0 constant timestamptz := '2030-01-08 10:00:00-03';
begin
  -- Fixture, as the migration owner (bypasses RLS).
  delete from public.business_hours;
  delete from public.appointments
  where tstzrange(starts_at, ends_at, '[)') && tstzrange(t0 - interval '1 day', t0 + interval '1 day', '[)');
  insert into public.services (name, duration_minutes, price)
  values ('__test service__', 30, 1000) returning id into svc;
  insert into public.appointments
    (service_id, service_name, service_duration_minutes, service_price,
     customer_name, customer_phone, starts_at, ends_at)
  values (svc, '__test service__', 30, 1000, 'Test A', '1100000000', t0, t0 + interval '30 min')
  returning id into appt;
  insert into public.business_hours (weekday, opens_at, closes_at) values (2, '09:00', '18:00');
  insert into public.owners (user_id) values (owner_id);

  -- 1. anon cannot read any table.
  begin
    set local role anon;
    perform count(*) from public.appointments;
    raise exception 'FAIL 1a: anon read appointments';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role anon;
    perform count(*) from public.services;
    raise exception 'FAIL 1b: anon read services';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role anon;
    perform count(*) from public.business_hours;
    raise exception 'FAIL 1c: anon read business_hours';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role anon;
    perform count(*) from public.owners;
    raise exception 'FAIL 1d: anon read owners';
  exception when insufficient_privilege then null;
  end;

  -- 1e-1i. anon cannot write any table.
  begin
    set local role anon;
    insert into public.services (name, duration_minutes) values ('__anon__', 30);
    raise exception 'FAIL 1e: anon created a service';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role anon;
    insert into public.business_hours (weekday, opens_at, closes_at) values (3, '09:00', '18:00');
    raise exception 'FAIL 1f: anon created business hours';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role anon;
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc, '__test service__', 30, 1000, 'Anon', '1100000000',
            t0 + interval '2 hours', t0 + interval '150 min');
    raise exception 'FAIL 1g: anon inserted an appointment directly';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role anon;
    update public.appointments set status = 'cancelled', cancelled_at = now() where id = appt;
    raise exception 'FAIL 1h: anon updated an appointment';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role anon;
    insert into public.owners (user_id) values (stranger_id);
    raise exception 'FAIL 1i: anon added an owner';
  exception when insufficient_privilege then null;
  end;

  -- 2. anon cannot call the owner check.
  begin
    set local role anon;
    perform private.is_owner();
    raise exception 'FAIL 2: anon called private.is_owner()';
  exception when insufficient_privilege then null;
  end;

  -- 3. An authenticated user who is not an owner sees nothing and changes nothing.
  perform set_config('request.jwt.claims',
    json_build_object('sub', stranger_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from public.appointments;
  if n <> 0 then raise exception 'FAIL 3a: stranger sees % appointments', n; end if;
  select count(*) into n from public.services;
  if n <> 0 then raise exception 'FAIL 3b: stranger sees % services', n; end if;
  begin
    update public.appointments set status = 'cancelled', cancelled_at = now() where id = appt;
    raise exception 'FAIL 3c: stranger updated an appointment';
  exception when insufficient_privilege then null;
  end;
  set local role authenticated;
  select count(*) into n from public.owners;
  if n <> 0 then raise exception 'FAIL 3e: stranger sees % owner rows', n; end if;
  select count(*) into n from public.business_hours;
  if n <> 0 then raise exception 'FAIL 3f: stranger sees % business hours', n; end if;
  update public.services set price = 1 where id = svc;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL 3g: stranger modified a service'; end if;
  delete from public.services where id = svc;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL 3h: stranger deleted a service'; end if;
  update public.business_hours set closes_at = '23:00' where weekday = 2;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL 3i: stranger modified business hours'; end if;
  delete from public.business_hours where weekday = 2;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL 3j: stranger deleted business hours'; end if;
  reset role;
  begin
    set local role authenticated;
    insert into public.services (name, duration_minutes) values ('__stranger__', 30);
    raise exception 'FAIL 3d: stranger created a service';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role authenticated;
    insert into public.business_hours (weekday, opens_at, closes_at) values (3, '09:00', '18:00');
    raise exception 'FAIL 3k: stranger created business hours';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role authenticated;
    insert into public.owners (user_id) values (stranger_id);
    raise exception 'FAIL 3l: stranger made itself an owner';
  exception when insufficient_privilege then null;
  end;

  -- 3m. Authenticated role without a user id (no JWT subject) has no owner rights.
  perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
  set local role authenticated;
  select count(*) into n from public.services;
  if n <> 0 then raise exception 'FAIL 3m: no-subject session sees % services', n; end if;
  reset role;

  -- 4. The owner can manage services and hours, read and cancel appointments.
  perform set_config('request.jwt.claims',
    json_build_object('sub', owner_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from public.services where id = svc;
  if n <> 1 then raise exception 'FAIL 4a: owner cannot see the service'; end if;
  insert into public.services (name, duration_minutes) values ('__owner service__', 45);
  update public.services set name = '__edited__', price = 1500, active = false where id = svc;
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'FAIL 4d: owner could not edit/deactivate a service'; end if;
  insert into public.business_hours (weekday, opens_at, closes_at) values (1, '09:00', '18:00');
  update public.business_hours set closes_at = '17:00' where weekday = 2;
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'FAIL 4e: owner could not edit business hours'; end if;
  delete from public.business_hours where weekday = 1;
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'FAIL 4f: owner could not delete business hours'; end if;
  -- Cancelling is done through cancel_appointment (tested in cancel_appointment.sql); a direct
  -- UPDATE is no longer granted (B9). Reading appointments is.
  select count(*) into n from public.appointments where id = appt;
  if n <> 1 then raise exception 'FAIL 4b: owner cannot read the appointment'; end if;
  select count(*) into n from public.owners;
  if n <> 1 then raise exception 'FAIL 4c: owner sees % owner rows', n; end if;
  reset role;

  -- 5. The owner cannot create appointments directly, edit booking data or delete them.
  begin
    set local role authenticated;
    insert into public.appointments
      (service_id, service_name, service_duration_minutes, service_price,
       customer_name, customer_phone, starts_at, ends_at)
    values (svc, '__test service__', 30, 1000, 'Test B', '1100000000',
            t0 + interval '1 hour', t0 + interval '90 min');
    raise exception 'FAIL 5a: owner inserted an appointment directly';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role authenticated;
    update public.appointments set customer_name = 'Changed' where id = appt;
    raise exception 'FAIL 5b: owner edited customer data';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role authenticated;
    delete from public.appointments where id = appt;
    raise exception 'FAIL 5c: owner deleted an appointment';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role authenticated;
    insert into public.owners (user_id) values (stranger_id);
    raise exception 'FAIL 5d: owner added another owner';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role authenticated;
    update public.appointments
    set starts_at = starts_at + interval '1 hour', ends_at = ends_at + interval '1 hour'
    where id = appt;
    raise exception 'FAIL 5e: owner moved an appointment';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role authenticated;
    update public.appointments set service_id = svc where id = appt;
    raise exception 'FAIL 5f: owner changed the service of an appointment';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role authenticated;
    update public.appointments set service_price = 1, service_duration_minutes = 60 where id = appt;
    raise exception 'FAIL 5g: owner changed price or duration of an appointment';
  exception when insufficient_privilege then null;
  end;

  -- 6. Revoking ownership takes effect at once, even with the same session (JWT).
  delete from public.owners where user_id = owner_id;
  set local role authenticated;
  select count(*) into n from public.services;
  if n <> 0 then raise exception 'FAIL 6a: revoked owner still sees % services', n; end if;
  select count(*) into n from public.appointments;
  if n <> 0 then raise exception 'FAIL 6b: revoked owner still sees % appointments', n; end if;
  reset role;

  raise exception 'DB_TESTS_PASSED';
end
$$;
