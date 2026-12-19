-- B9 tests: cancel_appointment(id) by role and the removal of direct UPDATE on appointments.
-- Run with scripts/test-db.ps1 (always rolled back). Success = exact message DB_TESTS_PASSED.
do $$
declare
  owner_id constant uuid := '00000000-0000-4000-8000-000000000001';
  stranger_id constant uuid := '00000000-0000-4000-8000-000000000002';
  svc bigint;
  future_id bigint;
  other_id bigint;
  past_id bigint;
  edge_id bigint;
  st text;
  ca timestamptz;
  msg text;
  n integer;
begin
  insert into public.owners (user_id) values (owner_id);
  insert into public.services (name, duration_minutes, price) values ('__cancel__', 30, 1000) returning id into svc;
  -- Far-future starts so they never collide with real data or the clock.
  insert into public.appointments (service_id, service_name, service_duration_minutes, service_price,
    customer_name, customer_phone, starts_at, ends_at)
  values (svc, '__cancel__', 30, 1000, 'A', '1100000001', now() + interval '10 days', now() + interval '10 days 30 min')
  returning id into future_id;
  insert into public.appointments (service_id, service_name, service_duration_minutes, service_price,
    customer_name, customer_phone, starts_at, ends_at)
  values (svc, '__cancel__', 30, 1000, 'B', '1100000002', now() + interval '11 days', now() + interval '11 days 30 min')
  returning id into other_id;
  insert into public.appointments (service_id, service_name, service_duration_minutes, service_price,
    customer_name, customer_phone, starts_at, ends_at)
  values (svc, '__cancel__', 30, 1000, 'C', '1100000003', now() - interval '2 days', now() - interval '2 days' + interval '30 min')
  returning id into past_id;

  -- 1. anon cannot execute it.
  begin
    set local role anon;
    perform public.cancel_appointment(future_id);
    raise exception 'FAIL 1: anon executed cancel_appointment';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- 2. A signed-in non-owner is refused and nothing changes.
  perform set_config('request.jwt.claims',
    json_build_object('sub', stranger_id, 'role', 'authenticated')::text, true);
  begin
    set local role authenticated;
    perform public.cancel_appointment(future_id);
    raise exception 'FAIL 2a: stranger cancelled';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg is distinct from 'FORBIDDEN' then raise exception 'FAIL 2a: message %', msg; end if;
  end;
  reset role;
  select status into st from public.appointments where id = future_id;
  if st is distinct from 'active' then raise exception 'FAIL 2b: status % after a refused call', st; end if;

  -- 3. The direct UPDATE is gone for everybody, owner included.
  perform set_config('request.jwt.claims',
    json_build_object('sub', owner_id, 'role', 'authenticated')::text, true);
  begin
    set local role authenticated;
    update public.appointments set status = 'cancelled', cancelled_at = now() where id = future_id;
    raise exception 'FAIL 3: owner updated an appointment directly';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- 4. The owner cancels a future appointment: cancelled_at is set by the database.
  set local role authenticated;
  perform public.cancel_appointment(future_id);
  reset role;
  select status, cancelled_at into st, ca from public.appointments where id = future_id;
  if st is distinct from 'cancelled' or ca is null or abs(extract(epoch from (now() - ca))) > 5 then
    raise exception 'FAIL 4: after cancelling: status %, cancelled_at %', st, ca;
  end if;
  select count(*) into n from public.appointments where id = future_id;
  if n <> 1 then raise exception 'FAIL 4b: history lost'; end if;

  -- 5. Second cancellation, unknown id, null id, past appointment.
  set local role authenticated;
  begin
    perform public.cancel_appointment(future_id);
    raise exception 'FAIL 5a: double cancellation accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg is distinct from 'ALREADY_CANCELLED' then raise exception 'FAIL 5a: message %', msg; end if;
  end;
  begin
    perform public.cancel_appointment(-1);
    raise exception 'FAIL 5b: unknown id accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg is distinct from 'NOT_FOUND' then raise exception 'FAIL 5b: message %', msg; end if;
  end;
  begin
    perform public.cancel_appointment(null);
    raise exception 'FAIL 5c: null id accepted';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg is distinct from 'INVALID_INPUT' then raise exception 'FAIL 5c: message %', msg; end if;
  end;
  begin
    perform public.cancel_appointment(past_id);
    raise exception 'FAIL 5d: past appointment cancelled';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg is distinct from 'PAST' then raise exception 'FAIL 5d: message %', msg; end if;
  end;
  reset role;

  -- 6. Exact boundary: start == now() is not "strictly in the future" (now() is fixed per
  --    transaction, so an appointment starting at now() is rejected; one microsecond later is fine).
  insert into public.appointments (service_id, service_name, service_duration_minutes, service_price,
    customer_name, customer_phone, starts_at, ends_at)
  values (svc, '__cancel__', 30, 1000, 'D', '1100000004', now(), now() + interval '30 min')
  returning id into edge_id;
  set local role authenticated;
  begin
    perform public.cancel_appointment(edge_id);
    raise exception 'FAIL 6a: appointment starting exactly now was cancelled';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg is distinct from 'PAST' then raise exception 'FAIL 6a: message %', msg; end if;
  end;
  reset role;
  update public.appointments set starts_at = now() + interval '1 microsecond',
    ends_at = now() + interval '1 microsecond' + interval '30 min' where id = edge_id;
  set local role authenticated;
  perform public.cancel_appointment(edge_id);
  reset role;

  -- 7. A cancelled appointment frees its slot: the same range can be booked again.
  insert into public.appointments (service_id, service_name, service_duration_minutes, service_price,
    customer_name, customer_phone, starts_at, ends_at)
  values (svc, '__cancel__', 30, 1000, 'E', '1100000005', now() + interval '10 days', now() + interval '10 days 30 min');

  -- 8. Revoked ownership takes effect at once.
  delete from public.owners where user_id = owner_id;
  begin
    set local role authenticated;
    perform public.cancel_appointment(other_id);
    raise exception 'FAIL 8: revoked owner cancelled';
  exception when raise_exception then
    get stacked diagnostics msg = message_text;
    if msg is distinct from 'FORBIDDEN' then raise exception 'FAIL 8: message %', msg; end if;
  end;
  reset role;

  raise exception 'DB_TESTS_PASSED';
end
$$;
