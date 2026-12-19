-- B8 tests: public.am_i_owner() by role. Run with scripts/test-db.ps1 (always rolled back).
-- Success = exact message DB_TESTS_PASSED.
do $$
declare
  owner_id constant uuid := '00000000-0000-4000-8000-000000000001';
  stranger_id constant uuid := '00000000-0000-4000-8000-000000000002';
  r boolean;
begin
  insert into public.owners (user_id) values (owner_id);

  -- 1. anon has no access to the function.
  begin
    set local role anon;
    perform public.am_i_owner();
    raise exception 'FAIL 1: anon executed am_i_owner';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- 2. A signed-in non-owner gets false.
  perform set_config('request.jwt.claims',
    json_build_object('sub', stranger_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select public.am_i_owner() into r;
  reset role;
  if r is distinct from false then raise exception 'FAIL 2: stranger got %', r; end if;

  -- 3. The owner gets true.
  perform set_config('request.jwt.claims',
    json_build_object('sub', owner_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select public.am_i_owner() into r;
  reset role;
  if r is distinct from true then raise exception 'FAIL 3: owner got %', r; end if;

  -- 4. Revoking ownership takes effect at once.
  delete from public.owners where user_id = owner_id;
  set local role authenticated;
  select public.am_i_owner() into r;
  reset role;
  if r is distinct from false then raise exception 'FAIL 4: former owner got %', r; end if;

  raise exception 'DB_TESTS_PASSED';
end
$$;
