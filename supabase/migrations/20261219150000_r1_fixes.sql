-- R1-fix: findings of the R1 review (see docs/DECISIONS.md, 2026-12-19).
-- Tables are empty in the hosted project when this is written; the new checks are still
-- validated against existing rows (no NOT VALID), so the migration fails rather than
-- silently accepting bad data.

-- 1. Prices: 'NaN' is a valid numeric in PostgreSQL and 'NaN' >= 0 is true, so the old
--    checks accepted it. Snapshot checks are aligned with the services table.
alter table public.services
  drop constraint services_price_check,
  add constraint services_price_check check (price >= 0 and price <> 'NaN'::numeric);

alter table public.appointments
  drop constraint appointments_service_price_check,
  add constraint appointments_service_price_check
    check (service_price >= 0 and service_price <> 'NaN'::numeric),
  drop constraint appointments_service_duration_minutes_check,
  add constraint appointments_service_duration_minutes_check
    check (service_duration_minutes between 5 and 480),
  add constraint appointments_service_name_check
    check (length(btrim(service_name)) between 1 and 100);

-- 2. Phone: stored normalized, digits only with an optional leading '+', 8 to 15 digits
--    (E.164 allows at most 15). book_appointment (B6) strips spaces, dashes and brackets
--    before inserting; the table rejects anything else, letters included.
alter table public.appointments
  drop constraint appointments_customer_phone_check,
  add constraint appointments_customer_phone_check
    check (customer_phone ~ '^\+?[0-9]{8,15}$');

-- 3. public.rls_auto_enable() was created by Supabase ("enable RLS on new tables") as a
--    SECURITY DEFINER event trigger function owned by postgres, with the default ACL
--    (EXECUTE for PUBLIC), flagged by the security advisor. It is only meant to be fired
--    by the event trigger ensure_rls. Revoking EXECUTE must not stop the trigger from
--    enabling RLS on new tables: checked by supabase/tests/rls_auto_enable.sql.
revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
