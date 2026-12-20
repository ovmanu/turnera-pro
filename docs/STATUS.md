# Status — Turnera Pro

Owner: **development session**. Updated at the end of every session.

Planned: 2026-12-17 · Budget: 8–12 effective hours · Used: ~9.5 h

## Current state

Planning done: product, backlog and decisions written. Repo: https://github.com/ovmanu/turnera-pro (public). Board: https://github.com/users/ovmanu/projects/2 with issues #1-#12 = B1-B12. B1 done: Angular 22 app in `web/` (empty shell with header and router). B2 done: Supabase project linked; migration `create_schema` applied (services, business_hours, appointments; RLS on, no policies, no grants: verified with a read-only query). B3 and B4 migrations applied; `scripts/test-db.ps1 -Yes`: appointment_rules PASS, access_control PASS (data rolled back, tables verified empty afterwards). Last `verify.ps1` (2026-12-17): PASS build, test, lint (incl. Prettier), npm audit, gitleaks; SKIP .NET (no solution, expected). R1-fix (2026-12-19): migration `r1_fixes` applied; `test-db.ps1 -Yes`: access_control, appointment_rules and rls_auto_enable PASS (data verified unchanged afterwards); `test-db.ps1 -SelfTest` PASS; `verify.ps1` PASS (false-PASS bug fixed). Scripts tested in Windows PowerShell 5.1 only (PowerShell 7 not installed).

## Next step

B8, B9, B10 merged into `main` (PRs #21, #22, #23); their migrations are applied and SQL tests 7/7 PASS. L1 (local manual test round) is in progress, interrupted on 2026-12-19/20.

L1 checked so far (real hosted DB, `npm start`):
- `/admin` without a session redirects to `/login`; a wrong password shows "Email o contraseña incorrectos." (PASS).
- Real owner login PASS. The original owner user's password was unknown, so a second Auth user `manuovadia+dueno@gmail.com` was created in the Supabase dashboard by the owner and added to `public.owners` (one row, owner approved); both users are owners now (`owners` = 2 rows). Decide in R3 whether to remove the original user.
- Agenda reads the day's appointments with real RLS (PASS). Cancelling the test appointment id 115 through `cancel_appointment` PASS: it shows "Cancelado", stays in the history and no longer offers a cancel button.
- Settings page reads services, hours and step with real RLS (PASS). Creating a service ("Barba (demo)" 20 min $5000) PASS.

L1 left: edit and delete that test service (delete must work, it has no appointments); activate/deactivate; open Saturday and close it again; step 30 -> 15 -> 30; delete of a used service must be refused with the explanation; public page at desktop and 375 px reflecting the changes and the freed 10:00 slot; sign-out and expired session. Current hosted data: services "Barba (demo)" (leftover test, delete it), "Color (demo)", "Corte de pelo (demo)"; hours Mon–Fri 09:00–18:00; step 30; appointment 115 cancelled. Then tick B8, B9, B10 and L1; then R3, B11, B12.

Demo data on the hosted DB: loaded 2026-12-19 with owner approval (see the L1 list above for the current state).

Deferred from the R2 review (see `BACKLOG.md`): I3 as optional B14, I6/M2/M3/M7 in B12, I7 in B11.

## Blockers and questions for product

- None. The R1 decisions and the reviewer's questions were resolved on 2026-12-19, mostly by the owner and the rest by delegation (see `PRODUCT.md` and `DECISIONS.md`).
- Existing GitHub issues #5–#12 keep their original criteria (the sync script does not update issues); `BACKLOG.md` is the source of truth.

## Open issues and temporary shortcuts

- Supabase advisors (2026-12-19, after R1-fix): the `rls_auto_enable()` WARN is gone; one WARN left, "Leaked password protection disabled" (Auth). Review in R3 (plan availability not verified).
- Supabase advisors after B5: `anon/authenticated_security_definer_function_executable` WARN on `list_active_services` and `get_available_slots`: intended (public RPCs, see `DECISIONS.md`).
- `verify.ps1` fix still to be proposed to the `SoftwareFactory` template (same code).
- Publishable key allowlisted in `.gitleaks.toml` (see `DECISIONS.md`).
- `test-concurrency.ps1` creates real rows for a few seconds (test service visible in the public catalog) and removes them; a first run on 2026-12-19 left a test service and one hours row because of a script bug (fixed), removed by hand with a narrow delete.
- SQL tests run against the hosted project (no Docker) and need `-Yes`, i.e. owner consent per run; they are not part of `verify.ps1`.

## Time log

| Date | Hours | What |
|---|---|---|
| 2026-12-17 | ~0.5 | Planning, repo, board, B1 (approximate) |
| 2026-12-17 | ~1 | B2: Supabase account/project, CLI, schema (approximate) |
| 2026-12-17 | ~1 | Standards alignment, B3, B4 (approximate) |
| 2026-12-19 | ~0.5 | Owner user, API smoke test, R1 review and external review intake (approximate) |
| 2026-12-19 | ~0.75 | R1 decisions and R1-fix (approximate) |
| 2026-12-19 | ~0.25 | Issues sync, B5 (approximate) |
| 2026-12-19 | ~0.5 | B6 and concurrency test (approximate) |
| 2026-12-19 | ~1.75 | B7: page, API wrapper, tests, browser check (approximate) |
| 2026-12-19 | ~0.5 | R2-fix: frontend regressions, SQL test edits (approximate) |
| 2026-12-19 | ~0.75 | Demo data, first real booking, R2 close, B8 code and tests (approximate) |
| 2026-12-19 | ~0.75 | B8 migration and merge, B9 code and tests (approximate) |
| 2026-12-19 | ~0.75 | B9 migration and merge, B10 code and tests (approximate) |
| 2026-12-19 | ~0.5 | L1 partial: login, cancellation, settings read/create (approximate) |

Remaining mandatory estimate after R2 review: ~5–7.5 h (R2 review, owner-approved 2026-12-19; backlog items added to B8, B9, B11, B12 and optional B14).

Total effective hours: ~9.5

## Commercial evaluation

Not applicable (lab).

## Retrospective

<At the end (B12): what worked, what didn't, estimated vs. real hours, what goes back to SoftwareFactory.>
