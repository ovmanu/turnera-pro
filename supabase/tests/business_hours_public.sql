-- B25 tests: list_business_hours. Run with scripts/test-db.ps1.
-- One DO block, always rolled back, success = exact message DB_TESTS_PASSED.
do $$
declare
  owner_id constant uuid := '00000000-0000-4000-8000-000000000001';
  n integer;
  first_day smallint;
  last_day smallint;
  res text;
begin
  delete from public.business_hours;
  insert into public.business_hours (weekday, opens_at, closes_at) values
    (0, '10:00', '12:00'), (1, '09:00', '18:00'), (3, '09:00', '13:00');

  -- 1. Exact result shape: three columns, no extra data.
  res := pg_get_function_result('public.list_business_hours()'::regprocedure);
  if res <> 'TABLE(weekday smallint, opens_at time without time zone, closes_at time without time zone)' then
    raise exception 'FAIL 1: result is %', res;
  end if;

  -- 2. anon reads the hours, ordered Monday..Sunday (Sunday last), closed days absent.
  set local role anon;
  select count(*), (array_agg(weekday order by ord))[1], (array_agg(weekday order by ord))[3]
    into n, first_day, last_day
  from public.list_business_hours() with ordinality as t(weekday, opens_at, closes_at, ord);
  reset role;
  if n <> 3 or first_day <> 1 or last_day <> 0 then
    raise exception 'FAIL 2: n=%, first=%, last=%', n, first_day, last_day;
  end if;

  -- 3. authenticated (owner and strangers alike) can read it too.
  insert into public.owners (user_id) values (owner_id);
  perform set_config('request.jwt.claims',
    json_build_object('sub', '00000000-0000-4000-8000-000000000002', 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into n from public.list_business_hours();
  reset role;
  if n <> 3 then raise exception 'FAIL 3: authenticated sees % rows', n; end if;

  -- 4. The table itself stays closed to anon.
  begin
    set local role anon;
    perform 1 from public.business_hours;
    raise exception 'FAIL 4: anon read business_hours directly';
  exception when insufficient_privilege then null;
  end;

  -- 5. No hours at all: empty result, not an error.
  delete from public.business_hours;
  set local role anon;
  select count(*) into n from public.list_business_hours();
  reset role;
  if n <> 0 then raise exception 'FAIL 5: % rows with no hours', n; end if;

  raise exception 'DB_TESTS_PASSED';
end
$$;
