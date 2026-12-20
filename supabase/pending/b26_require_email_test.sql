-- B26 tests (PENDING with the migration): email required unless the caller is the owner.
-- Run with scripts/test-db.ps1 once moved to supabase/tests (see the migration header).
do $$
declare
  tz constant text := 'America/Argentina/Buenos_Aires';
  owner_id constant uuid := '00000000-0000-4000-8000-000000000001';
  today date := (now() at time zone 'America/Argentina/Buenos_Aires')::date;
  d date := today + 7;
  svc bigint;
  n integer;
  msg text;
  v text;
begin
  delete from public.business_hours;
  delete from public.appointments
  where status = 'active' and starts_at >= (today - 1)::timestamp at time zone tz;
  update public.services set active = false;
  update public.settings set slot_step_minutes = 30;
  insert into public.business_hours (weekday, opens_at, closes_at)
  select wd, '09:00', '12:00' from generate_series(0, 6) wd;
  insert into public.services (name, duration_minutes, price) values ('__req__', 30, 1000) returning id into svc;

  -- 1. anon without email (four arguments, NULL, blank) -> INVALID_INPUT, nothing stored.
  foreach v in array array['four', 'null', 'blank'] loop
    begin
      set local role anon;
      if v = 'four' then
        perform public.book_appointment(svc, (d + time '09:00') at time zone tz, 'Ana', '1155550000');
      elsif v = 'null' then
        perform public.book_appointment(svc, (d + time '09:00') at time zone tz, 'Ana', '1155550000', null);
      else
        perform public.book_appointment(svc, (d + time '09:00') at time zone tz, 'Ana', '1155550000', '  ');
      end if;
      raise exception 'FAIL 1: anon booked without email (%)', v;
    exception when raise_exception then
      get stacked diagnostics msg = message_text;
      if msg <> 'INVALID_INPUT' then raise exception 'FAIL 1: % gave %', v, msg; end if;
    end;
  end loop;
  reset role;
  select count(*) into n from public.appointments where service_id = svc;
  if n <> 0 then raise exception 'FAIL 1b: % rows stored', n; end if;

  -- 2. anon with a valid email works; an authenticated non-owner without email is rejected too.
  set local role anon;
  perform public.book_appointment(svc, (d + time '09:00') at time zone tz, 'Ana', '1155550000', 'ana@example.com');
  reset role;
  perform set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-4000-8000-000000000002', 'role', 'authenticated')::text, true);
  begin
    set local role authenticated;
    perform public.book_appointment(svc, (d + time '09:30') at time zone tz, 'Bob', '1155550001');
    raise exception 'FAIL 2: non-owner booked without email';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg <> 'INVALID_INPUT' then raise exception 'FAIL 2: gave %', msg; end if;
  end;
  reset role;

  -- 3. the owner may book without email (stored NULL) and with one.
  insert into public.owners (user_id) values (owner_id);
  perform set_config('request.jwt.claims',
    json_build_object('sub', owner_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.book_appointment(svc, (d + time '09:30') at time zone tz, 'Phone', '1155550002');
  perform public.book_appointment(svc, (d + time '10:00') at time zone tz, 'Phone2', '1155550003', 'p@example.com');
  reset role;
  select count(*) into n from public.appointments
  where service_id = svc and starts_at = (d + time '09:30') at time zone tz and customer_email is null;
  if n <> 1 then raise exception 'FAIL 3: owner booking without email not stored as NULL'; end if;

  -- 4. Grants unchanged: anon and authenticated execute, PUBLIC does not.
  if not has_function_privilege('anon', 'public.book_appointment(bigint, timestamptz, text, text, text)', 'execute') then
    raise exception 'FAIL 4: anon cannot execute';
  end if;
  if exists (select 1 from pg_proc p, aclexplode(p.proacl) a
             where p.oid = 'public.book_appointment(bigint, timestamptz, text, text, text)'::regprocedure and a.grantee = 0) then
    raise exception 'FAIL 4b: PUBLIC can execute';
  end if;

  raise exception 'DB_TESTS_PASSED';
end
$$;
