-- R1-fix test: public.rls_auto_enable() is not callable by API roles, and the Supabase event
-- trigger that uses it still enables RLS on new tables. Run with scripts/test-db.ps1.
-- Same pattern as the other tests: one DO block, always rolled back (the probe table too).
do $$
declare
  rls boolean;
begin
  if has_function_privilege('anon', 'public.rls_auto_enable()', 'execute') then
    raise exception 'FAIL 1: anon can execute rls_auto_enable()';
  end if;
  if has_function_privilege('authenticated', 'public.rls_auto_enable()', 'execute') then
    raise exception 'FAIL 2: authenticated can execute rls_auto_enable()';
  end if;

  create table public.__rls_probe (id integer);
  select relrowsecurity into rls from pg_class where oid = 'public.__rls_probe'::regclass;
  if not rls then
    raise exception 'FAIL 3: new table was created without RLS (event trigger not working)';
  end if;

  raise exception 'DB_TESTS_PASSED';
end
$$;
