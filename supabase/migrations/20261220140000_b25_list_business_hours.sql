-- B25: public read of the weekly opening hours, so the landing, header bar and footer show the
-- hours stored in business_hours (single source of truth) instead of a text in brand.json.
-- Same pattern as list_active_services: SECURITY DEFINER, explicit columns, no table access
-- for anon. Weekday follows extract(dow): 0 = Sunday ... 6 = Saturday; a missing row means
-- closed. Ordered Monday..Sunday for display.

create function public.list_business_hours()
returns table (weekday smallint, opens_at time, closes_at time)
language sql
stable
security definer
set search_path = ''
as $$
  select h.weekday, h.opens_at, h.closes_at
  from public.business_hours h
  order by (h.weekday + 6) % 7;
$$;

revoke all on function public.list_business_hours() from public, anon, authenticated;
grant execute on function public.list_business_hours() to anon, authenticated;
