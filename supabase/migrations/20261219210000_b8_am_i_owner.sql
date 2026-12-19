-- B8: lets the signed-in user's browser ask whether it is the owner (UI routing only).
-- Real permissions stay enforced by RLS and the RPCs through private.is_owner().
-- Security invoker is enough: authenticated may already execute private.is_owner().
-- anon cannot call it (no session, nothing to ask).
create function public.am_i_owner()
returns boolean
language sql
stable
set search_path = ''
as $$
  select private.is_owner();
$$;

revoke all on function public.am_i_owner() from public, anon, authenticated;
grant execute on function public.am_i_owner() to authenticated;
