-- B5 tests: settings, public catalog and available slots. Run with scripts/test-db.ps1.
-- Same pattern as the other tests: one DO block, always rolled back,
-- success = exact message DB_TESTS_PASSED.
-- Isolation: inside the rolled-back transaction the block clears business hours, services
-- in the catalog (deactivated) and active appointments in the bookable horizon, then builds
-- its own fixture. Dates are relative to "today" in the business time zone.
do $$
declare
  tz constant text := 'America/Argentina/Buenos_Aires';
  owner_id constant uuid := '00000000-0000-4000-8000-000000000001';
  stranger_id constant uuid := '00000000-0000-4000-8000-000000000002';
  today date := (now() at time zone 'America/Argentina/Buenos_Aires')::date;
  d date;                -- a bookable date one week ahead
  svc30 bigint;
  svc60 bigint;
  svc_long bigint;
  svc_off bigint;
  svc45 bigint;
  ids bigint[];
  n integer;
  first_slot timestamptz;
  slots timestamptz[];
  msg text;
  res text;
begin
  d := today + 7;

  -- Fixture (as the migration owner, bypasses RLS).
  delete from public.business_hours;
  delete from public.appointments
  where status = 'active' and starts_at >= (today - 1)::timestamp at time zone tz;
  update public.services set active = false;
  update public.settings set slot_step_minutes = 30;
  insert into public.business_hours (weekday, opens_at, closes_at)
  select wd, '09:00', '12:00' from generate_series(0, 6) wd;
  insert into public.services (name, duration_minutes, price) values ('__b 30__', 30, 1000) returning id into svc30;
  insert into public.services (name, duration_minutes, price) values ('__a 60__', 60, 2000) returning id into svc60;
  insert into public.services (name, duration_minutes, price) values ('__c long__', 240, 3000) returning id into svc_long;
  insert into public.services (name, duration_minutes, price, active) values ('__d off__', 30, 1000, false) returning id into svc_off;

  -- 1. Catalog: anon gets only active services, ordered by name, with explicit columns.
  res := pg_get_function_result('public.list_active_services()'::regprocedure);
  if res is distinct from 'TABLE(id bigint, name text, duration_minutes integer, price numeric)' then
    raise exception 'FAIL 1a: catalog columns are %', res;
  end if;
  set local role anon;
  select count(*) into n from public.list_active_services();
  if n is distinct from 3 then raise exception 'FAIL 1b: anon catalog has % services, expected 3', n; end if;
  select array_agg(id order by ord) into ids from public.list_active_services() with ordinality as t(id, name, duration_minutes, price, ord);
  if ids is distinct from array[svc60, svc30, svc_long] then
    raise exception 'FAIL 1d: catalog order is %', ids;
  end if;
  select count(*) into n from public.list_active_services() where id = svc_off;
  if n <> 0 then raise exception 'FAIL 1c: inactive service in the catalog'; end if;
  reset role;

  -- 2. Slot output has start times only (no customer data).
  res := pg_get_function_result('public.get_available_slots(bigint, date)'::regprocedure);
  if res is distinct from 'TABLE(starts_at timestamp with time zone)' then
    raise exception 'FAIL 2: slot columns are %', res;
  end if;

  -- 3. Grid, step 30, hours 09:00-12:00: 30 min -> 09:00..11:30 (6); 60 min -> 09:00..11:00 (5).
  set local role anon;
  select count(*), min(starts_at) into n, first_slot from public.get_available_slots(svc30, d);
  if n <> 6 then raise exception 'FAIL 3a: % slots for 30 min, expected 6', n; end if;
  if first_slot is distinct from (d + time '09:00') at time zone tz then
    raise exception 'FAIL 3b: first slot %', first_slot;
  end if;
  select count(*) into n from public.get_available_slots(svc60, d)
  where starts_at = (d + time '11:00') at time zone tz;
  if n <> 1 then raise exception 'FAIL 3c: 60 min service cannot end exactly at closing'; end if;
  select count(*) into n from public.get_available_slots(svc60, d);
  if n <> 5 then raise exception 'FAIL 3d: % slots for 60 min, expected 5', n; end if;
  -- 3e. A duration that does not fit in the day gives no slots.
  select count(*) into n from public.get_available_slots(svc_long, d);
  if n <> 0 then raise exception 'FAIL 3e: % slots for a 240 min service in a 3 h day', n; end if;
  reset role;

  -- 4. Step 15: 60 min -> 09:00, 09:15, ..., 11:00 (9).
  update public.settings set slot_step_minutes = 15;
  set local role anon;
  select count(*) into n from public.get_available_slots(svc60, d);
  if n <> 9 then raise exception 'FAIL 4: % slots with step 15, expected 9', n; end if;
  reset role;
  update public.settings set slot_step_minutes = 30;

  -- 5. The grid starts at the opening time: opens 09:10 -> 09:10, 09:40, ..., 11:10 (5).
  update public.business_hours set opens_at = '09:10' where weekday = extract(dow from d);
  set local role anon;
  select array_agg(starts_at order by starts_at) into slots from public.get_available_slots(svc30, d);
  reset role;
  if cardinality(slots) is distinct from 5
     or slots[1] is distinct from (d + time '09:10') at time zone tz
     or slots[2] is distinct from (d + time '09:40') at time zone tz
     or slots[5] is distinct from (d + time '11:10') at time zone tz then
    raise exception 'FAIL 5: grid from 09:10 is %', slots;
  end if;
  update public.business_hours set opens_at = '09:00' where weekday = extract(dow from d);

  -- 5b. A 45 min service on a 30 min step, hours 09:10-12:00: 09:10, 09:40, 10:10, 10:40, 11:10;
  -- 11:40 is not offered (it would end 12:25).
  insert into public.services (name, duration_minutes, price) values ('__e 45__', 45, 1500) returning id into svc45;
  update public.business_hours set opens_at = '09:10' where weekday = extract(dow from d);
  set local role anon;
  select array_agg(starts_at order by starts_at) into slots from public.get_available_slots(svc45, d);
  reset role;
  if cardinality(slots) is distinct from 5
     or slots[1] is distinct from (d + time '09:10') at time zone tz
     or slots[5] is distinct from (d + time '11:10') at time zone tz then
    raise exception 'FAIL 5b: grid for 45 min from 09:10 is %', slots;
  end if;
  update public.business_hours set opens_at = '09:00' where weekday = extract(dow from d);
  update public.services set active = false where id = svc45;

  -- 6. Active appointments block overlapping starts; cancelled ones do not.
  insert into public.appointments
    (service_id, service_name, service_duration_minutes, service_price,
     customer_name, customer_phone, starts_at, ends_at)
  values (svc60, '__a 60__', 60, 2000, 'Test A', '1100000000',
          (d + time '10:00') at time zone tz, (d + time '11:00') at time zone tz);
  insert into public.appointments
    (service_id, service_name, service_duration_minutes, service_price,
     customer_name, customer_phone, starts_at, ends_at, status, cancelled_at)
  values (svc30, '__b 30__', 30, 1000, 'Test B', '1100000000',
          (d + time '09:00') at time zone tz, (d + time '09:30') at time zone tz, 'cancelled', now());
  set local role anon;
  select array_agg(starts_at order by starts_at) into slots from public.get_available_slots(svc60, d);
  reset role;
  if slots is distinct from array[(d + time '09:00') at time zone tz, (d + time '11:00') at time zone tz] then
    raise exception 'FAIL 6: with 10:00-11:00 taken, 60 min slots are %', slots;
  end if;

  -- 7. A weekday without hours is closed.
  delete from public.business_hours where weekday = extract(dow from d + 1);
  set local role anon;
  select count(*) into n from public.get_available_slots(svc30, d + 1);
  if n <> 0 then raise exception 'FAIL 7: closed day has % slots', n; end if;

  -- 8. Horizon: yesterday and today + 31 give nothing; today + 30 is bookable;
  --    today only offers starts still in the future.
  select count(*) into n from public.get_available_slots(svc30, today - 1);
  if n <> 0 then raise exception 'FAIL 8a: past date has % slots', n; end if;
  select count(*) into n from public.get_available_slots(svc30, today + 31);
  if n <> 0 then raise exception 'FAIL 8b: date beyond 30 days has % slots', n; end if;
  if extract(dow from today + 30) <> extract(dow from d + 1) then
    select count(*) into n from public.get_available_slots(svc30, today + 30);
    if n <> 6 then raise exception 'FAIL 8c: today + 30 has % slots, expected 6', n; end if;
  end if;
  select count(*) into n from public.get_available_slots(svc30, today) where starts_at <= now();
  if n <> 0 then raise exception 'FAIL 8d: % past starts offered today', n; end if;
  reset role;

  -- 9. Results do not depend on the client time zone.
  set local timezone = 'Asia/Tokyo';
  set local role anon;
  select min(starts_at) into first_slot from public.get_available_slots(svc30, d);
  reset role;
  if first_slot is distinct from (d + time '09:00') at time zone tz then
    raise exception 'FAIL 9: first slot with a Tokyo session is %', first_slot;
  end if;
  set local timezone = 'America/Argentina/Buenos_Aires';

  -- 10. Invalid input returns stable codes.
  begin
    set local role anon;
    perform public.get_available_slots(svc_off, d);
    raise exception 'FAIL 10a: inactive service accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'INVALID_SERVICE' then raise exception 'FAIL 10a: message %', msg; end if;
  end;
  begin
    set local role anon;
    perform public.get_available_slots(-1, d);
    raise exception 'FAIL 10b: unknown service accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'INVALID_SERVICE' then raise exception 'FAIL 10b: message %', msg; end if;
  end;
  begin
    set local role anon;
    perform public.get_available_slots(svc30, null);
    raise exception 'FAIL 10c: null date accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'INVALID_INPUT' then raise exception 'FAIL 10c: message %', msg; end if;
  end;

  -- 11. Permissions on settings and the private grid.
  begin
    set local role anon;
    perform count(*) from public.settings;
    raise exception 'FAIL 11a: anon read settings';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role anon;
    perform private.grid_slots(30, d);
    raise exception 'FAIL 11b: anon called private.grid_slots';
  exception when insufficient_privilege then null;
  end;
  begin
    set local role authenticated;
    perform private.grid_slots(30, d);
    raise exception 'FAIL 11c: authenticated called private.grid_slots';
  exception when insufficient_privilege then null;
  end;
  insert into public.owners (user_id) values (owner_id);
  perform set_config('request.jwt.claims',
    json_build_object('sub', stranger_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
  update public.settings set slot_step_minutes = 15;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL 11d: stranger changed the slot step'; end if;
  reset role;
  perform set_config('request.jwt.claims',
    json_build_object('sub', owner_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from public.settings;
  if n <> 1 then raise exception 'FAIL 11e: owner cannot read settings'; end if;
  update public.settings set slot_step_minutes = 15;
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'FAIL 11f: owner could not change the slot step'; end if;
  reset role;
  begin
    set local role authenticated;
    update public.settings set slot_step_minutes = 20;
    raise exception 'FAIL 11g: slot step 20 accepted';
  exception when check_violation then null;
  end;
  begin
    set local role authenticated;
    delete from public.settings;
    raise exception 'FAIL 11h: owner deleted the settings row';
  exception when insufficient_privilege then null;
  end;

  -- 11i. The three roles see the same public catalog and slots (no per-role data).
  select count(*), min(starts_at) into n, first_slot from public.get_available_slots(svc30, d);
  slots := null;
  declare
    n_anon integer; n_stranger integer; n_owner integer;
    s_anon integer; s_stranger integer; s_owner integer;
  begin
    set local role anon;
    select count(*) into n_anon from public.list_active_services();
    select count(*) into s_anon from public.get_available_slots(svc30, d);
    reset role;
    perform set_config('request.jwt.claims',
      json_build_object('sub', stranger_id, 'role', 'authenticated')::text, true);
    set local role authenticated;
    select count(*) into n_stranger from public.list_active_services();
    select count(*) into s_stranger from public.get_available_slots(svc30, d);
    reset role;
    perform set_config('request.jwt.claims',
      json_build_object('sub', owner_id, 'role', 'authenticated')::text, true);
    set local role authenticated;
    select count(*) into n_owner from public.list_active_services();
    select count(*) into s_owner from public.get_available_slots(svc30, d);
    reset role;
    if n_anon <> 3 or n_stranger is distinct from n_anon or n_owner is distinct from n_anon then
      raise exception 'FAIL 11i: catalog counts anon %, stranger %, owner %', n_anon, n_stranger, n_owner;
    end if;
    if s_anon = 0 or s_stranger is distinct from s_anon or s_owner is distinct from s_anon then
      raise exception 'FAIL 11j: slot counts anon %, stranger %, owner %', s_anon, s_stranger, s_owner;
    end if;
  end;

  -- 12. Empty catalog.
  update public.services set active = false;
  set local role anon;
  select count(*) into n from public.list_active_services();
  if n <> 0 then raise exception 'FAIL 12: empty catalog returns % rows', n; end if;
  reset role;

  raise exception 'DB_TESTS_PASSED';
end
$$;
