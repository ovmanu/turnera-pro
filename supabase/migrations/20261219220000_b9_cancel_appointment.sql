-- B9: owner cancellation through an RPC; the direct UPDATE grant on appointments is removed.
-- Admin operation: the owner check is explicit inside the function (not just a grant), and the
-- public-RPC advisor exception is not extended to it beyond the authenticated role.
-- Stable error messages: FORBIDDEN, INVALID_INPUT, NOT_FOUND, ALREADY_CANCELLED, PAST.

revoke update (status, cancelled_at) on public.appointments from authenticated;
revoke update on public.appointments from authenticated;

create function public.cancel_appointment(p_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_status text;
  v_starts_at timestamptz;
begin
  if not private.is_owner() then
    raise exception 'FORBIDDEN';
  end if;
  if p_id is null then
    raise exception 'INVALID_INPUT';
  end if;

  select a.status, a.starts_at into v_status, v_starts_at
  from public.appointments a
  where a.id = p_id
  for update;

  if not found then
    raise exception 'NOT_FOUND';
  end if;
  if v_status = 'cancelled' then
    raise exception 'ALREADY_CANCELLED';
  end if;
  -- Only appointments that start strictly in the future can be cancelled.
  if v_starts_at <= now() then
    raise exception 'PAST';
  end if;

  update public.appointments
  set status = 'cancelled', cancelled_at = now()
  where id = p_id;
end;
$$;

revoke all on function public.cancel_appointment(bigint) from public, anon, authenticated;
grant execute on function public.cancel_appointment(bigint) to authenticated;
