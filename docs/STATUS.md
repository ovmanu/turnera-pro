# Status — Turnera Pro

Owner: **development session**. Updated at the end of every session.

Planned: 2026-12-17 · Budget: 8–12 effective hours · Used: ~10.5 h

## Current state

Planning done: product, backlog and decisions written. Repo: https://github.com/ovmanu/turnera-pro (public). Board: https://github.com/users/ovmanu/projects/2 with issues #1-#12 = B1-B12. B1 done: Angular 22 app in `web/` (empty shell with header and router). B2 done: Supabase project linked; migration `create_schema` applied (services, business_hours, appointments; RLS on, no policies, no grants: verified with a read-only query). B3 and B4 migrations applied; `scripts/test-db.ps1 -Yes`: appointment_rules PASS, access_control PASS (data rolled back, tables verified empty afterwards). Last `verify.ps1` (2026-12-17): PASS build, test, lint (incl. Prettier), npm audit, gitleaks; SKIP .NET (no solution, expected). R1-fix (2026-12-19): migration `r1_fixes` applied; `test-db.ps1 -Yes`: access_control, appointment_rules and rls_auto_enable PASS (data verified unchanged afterwards); `test-db.ps1 -SelfTest` PASS; `verify.ps1` PASS (false-PASS bug fixed). Scripts tested in Windows PowerShell 5.1 only (PowerShell 7 not installed).

## Next step

B11 is done (2026-12-20): CI passes on PR and on `main`, the demo is live at https://ovmanu.github.io/turnera-pro/ (GitHub Pages, source GitHub Actions, HTTPS enforced).

Smoke test on the deployed URL (all PASS): HTTPS, assets and real catalog load without console errors; booking made at 375 px with fictitious data (confirmation shown); the slot is no longer offered on a fresh load; `/#/admin` without a session goes to `/#/login`, also after a reload; owner login (typed by the owner) shows the booking once with the right service, time and phone; cancellation shows "Cancelado"; sign-out then `/#/admin` asks for login again; the cancelled slot is offered again on the public page. Not covered: reload of `/#/admin` while signed in on the deployed URL (covered locally in L1).

R3 dashboard steps done by Claude with the owner's written approval and checked by reloading the dashboard: sign-ups off, anonymous sign-ins off, manual linking off, Confirm email on, minimum password length 6 → 12, Site URL set to the Pages URL, no redirect URLs. Leaked-password protection stays off (needs the Pro plan; accepted). Hosted data left by the smoke test: one cancelled appointment on 2026-12-22 14:00 ("Prueba Humo", fictitious).

Owners (R3 I1) done 2026-12-20 with the owner's approval: the original account's row was removed from `public.owners` (guarded delete, one row affected); `public.owners` now has a single row, the active account, whose login was confirmed on the deployed URL. The original Auth user still exists without owner rights (deleting it from Auth is optional). R3 minor finding M2 done 2026-12-20 with the owner's approval: migration `20261220060000_r3_drop_owner_update_policy.sql` applied to the hosted project (the redundant owner UPDATE policy on `appointments` is gone; only the owner SELECT policy remains) and `test-db.ps1 -Yes` passed 7/7 afterwards (all rolled back).

Next: B12 (close: README with live URL and limitations from the R3 report, real hours, retrospective). B13 and B14 are optional.

Deferred from the R2 review (see `BACKLOG.md`): I3 as optional B14, I6/M2/M3/M7 in B12, I7 in B11.

## Blockers and questions for product

- **Login origin (R3 I3), owner decision needed before B11.** The login form would be served from GitHub Pages (`ovmanu.github.io`, an origin shared by every project of that account). The password goes from the browser to Supabase, not to GitHub, but GitHub's documentation advises against Pages for sensitive operations such as passwords, and the session sits in localStorage of a shared origin. Options: (A) full demo on Pages with the caveat documented, a password used only for this demo, a dedicated browser profile and sign-out when done; (B) Pages serves the public booking only and the owner administers from localhost against the same Supabase (changes B11's smoke-test acceptance); (C) another free static host with an isolated origin (an extra account). Development recommendation: A for a fictitious-data lab, documenting the limitation in B12. The owner decides.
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
| 2026-12-20 | ~0.5 | L1 finished and closed (approximate) |

Remaining mandatory estimate after R2 review: ~5–7.5 h (R2 review, owner-approved 2026-12-19; backlog items added to B8, B9, B11, B12 and optional B14).

Total effective hours: ~10.5

## Commercial evaluation

Not applicable (lab).

## Retrospective

<At the end (B12): what worked, what didn't, estimated vs. real hours, what goes back to SoftwareFactory.>
