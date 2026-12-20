-- R3 (M2): the owner UPDATE policy on appointments is redundant since B9 revoked the UPDATE
-- grant; cancellation goes through public.cancel_appointment(). Drop it so a future accidental
-- grant cannot reopen direct edits of appointments.
drop policy if exists appointments_owner_update on public.appointments;
