# Status — Turnera Pro

Owner: **development session**. Updated at the end of every session.

Planned: 2026-12-17 · Budget: 8–12 effective hours · Used: ~13.25 h (approximate)

## Current state

Planning done: product, backlog and decisions written. Repo: https://github.com/ovmanu/turnera-pro (public). Board: https://github.com/users/ovmanu/projects/2 with issues #1-#12 = B1-B12. B1 done: Angular 22 app in `web/` (empty shell with header and router). B2 done: Supabase project linked; migration `create_schema` applied (services, business_hours, appointments; RLS on, no policies, no grants: verified with a read-only query). B3 and B4 migrations applied; `scripts/test-db.ps1 -Yes`: appointment_rules PASS, access_control PASS (data rolled back, tables verified empty afterwards). Last `verify.ps1` (2026-12-17): PASS build, test, lint (incl. Prettier), npm audit, gitleaks; SKIP .NET (no solution, expected). R1-fix (2026-12-19): migration `r1_fixes` applied; `test-db.ps1 -Yes`: access_control, appointment_rules and rls_auto_enable PASS (data verified unchanged afterwards); `test-db.ps1 -SelfTest` PASS; `verify.ps1` PASS (false-PASS bug fixed). Scripts tested in Windows PowerShell 5.1 only (PowerShell 7 not installed).

## Next step

**MVP complete and live (2026-12-20): B1–B12, R1–R3 and L1 done.** https://ovmanu.github.io/turnera-pro/ (GitHub Pages, source GitHub Actions, HTTPS enforced). B13 (owner phone-booking screen at `/#/admin/reservar`, reusing the public booking component with an `owner` input and the same database rules) and B14 (the booking page re-reads the catalog before booking and asks to choose again if the price or duration changed) were done afterwards, on the owner's request. The whole backlog (B1–B14, R1–R3, L1) is done; unit tests 90 passing. Manual checks of B13 and B14 on the deployed URL are planned for the next day (they need the owner login). GitHub issues #8–#12 and #14 were closed and the project board shows B1–B13 as Done; B14 has no issue (the sync script was not rerun).

What was verified on the deployed URL (smoke test, all PASS): HTTPS, assets and real catalog without console errors; booking at 375 px with fictitious data; the slot disappears on a fresh load; `/#/admin` without a session goes to `/#/login`, also after a reload; owner login (typed by the owner) shows the booking once with the right service, time and phone; cancellation shows "Cancelado"; sign-out then `/#/admin` asks for login again; the cancelled slot is offered again on the public page. Not covered on the deployed URL: reload of `/#/admin` while signed in (covered locally in L1) and a session that expires mid-use (unit tests only).

Hosted configuration (done 2026-12-20 with the owner's written approval, checked by reloading the dashboard): Auth sign-ups, anonymous sign-ins and manual linking off, Confirm email on, minimum password length 12, Site URL = Pages URL, no redirect URLs; leaked-password protection off (paid plan, accepted). `public.owners` has one row (the active account; the original account's row was removed, its Auth user still exists without rights and can be deleted from Auth if wanted). The redundant owner UPDATE policy on `appointments` was dropped by migration `20261220060000_r3_drop_owner_update_policy.sql`; `test-db.ps1 -Yes` passed 7/7 afterwards. Hosted data from tests: demo services and hours, cancelled appointment 115 and a cancelled smoke-test appointment on 2026-12-22 14:00 (fictitious).

CI (`.github/workflows/ci.yml`): build with the Pages base, tests, lint and Prettier, `npm audit`, gitleaks (pinned, checksum verified), artifact checks; deploy only from `main`. Not part of CI: SQL tests and the concurrency script (they write to the hosted DB).

Deferred from the R2 review (see `BACKLOG.md`): I3 as optional B14, I6/M2/M3/M7 in B12, I7 in B11.

## Blockers and questions for product

**Decided (R4 #2, owner, 2026-12-20): require the email in the database unless the caller is the owner; prepared as B26 in `supabase/pending/`, to apply only after the stage-2 frontend is deployed and verified, with written approval.** Previously open: the customer email is required only by the form (the owner may omit it for phone bookings); the database accepts NULL from every role, which keeps the old frontend working during the deploy. Decide: keep it as a form rule (documented here), or enforce it in a later migration (`INVALID_INPUT` unless the caller is the owner) after the old frontend is gone.

**R4 review (B16-B25, external, 2026-12-20) triage.** Fixed on branch `r4-fixes`: #1 owner phone-booking form removed and redirect to login when the session ends; #3 email shown as text (no `mailto:`); #8 a booking is not sent if the page was left while the catalog was re-read; #9 saving hours refreshes the public hours text; #10 hours request can no longer stay on loading (rejections, concurrent calls, stale answers); #11 the top bar shows today's hours instead of the first group; #12 long names and emails wrap (checked at 375 px); #13 footer focus ring and badge contrast; #14 touch targets (footer retry, back links, day arrows; the email link is gone); #15 focus moves to the confirmation heading; #16 header link destinations tested; #17 partly (new tests for the above); #5 SQL tests extended (owner/stranger reads and direct UPDATE denial, exact rows and ACL for the hours RPC); B25 migration applied and `test-db.ps1 -Yes` 9/9 PASS with the owner's written approval. Not changed: #4 (email normalization differences, minor), #6/#7 (deploy order, already documented: apply B25 before the frontend), #18 fixed afterwards on branch `b26-require-email` (owner: colors come from `brand.json`, applied as CSS variables at startup), #19 (bundle 525 kB over the 500 kB warning, not an error).

## Manual check of B13 and B14 on the deployed URL (2026-12-20, next day)

PASS: B13 phone booking (screen, booking, one entry in the agenda with the right data, cancellation, slot freed on the public page); B14 (after the owner changed the price from another tab the booking was not made, the list showed the new price, name and phone were kept, booking with the new selection worked; price restored to 8000). Test data left: cancelled appointments "Prueba Telefono" and "Prueba Precio" on 2026-12-22 15:00.

Bug found: reloading or opening `/#/admin/ajustes` or `/#/admin/reservar` directly with an active owner session ended on `/#/admin`. Cause: `AuthService.refresh()` released `whenReady` even when its result was discarded because a newer check had started (supabase-js emits an auth event on a cold load), so the guard saw "initializing", sent the owner to `/login`, and the login page then redirected to `/admin`. Fix: only the latest check releases `whenReady`; regression test added (91 tests). Re-checked on the deployed URL after PR #32 (bundle `main-RQADDLJZ.js`): reloading `/#/admin/ajustes` and `/#/admin/reservar` with an owner session now stays on the page; `/#/admin/reservar`, `/#/admin` and the public page fit 375 px without horizontal overflow; "Salir" goes to `/#/login` and `/#/admin` (also after a reload) asks for login again. All manual checks planned for B13, B14 and the close are done.

## Open issues and temporary shortcuts

- Supabase advisors: the one WARN left on Auth is "Leaked password protection disabled": it needs a paid plan, accepted (R3).
- Supabase advisors after B5: `anon/authenticated_security_definer_function_executable` WARN on `list_active_services` and `get_available_slots`: intended (public RPCs, see `DECISIONS.md`).
- `verify.ps1` fix still to be proposed to the `SoftwareFactory` template (same code); see the retrospective.
- Publishable key allowlisted in `.gitleaks.toml`, anchored to the extracted secret and limited to `web/.angular/cache/` for the cache (see `DECISIONS.md`).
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
| 2026-12-20 | ~0.5 | R3 review intake and fixes (approximate) |
| 2026-12-20 | ~1 | B11: CI workflow, Pages deploy, Auth settings, smoke test, owner cleanup, policy migration (approximate) |
| 2026-12-20 | ~0.5 | B12: README, limitations, retrospective (approximate) |
| 2026-12-20 | ~0.5 | B13: owner phone-booking screen, SoftwareFactory proposals (approximate) |
| 2026-12-20 | ~0.25 | B14: reconfirm service changes, backlog and issues cleanup (approximate) |
| 2026-12-20 | ~0.5 | B20: booking page restyle (stepper, summary panel), BookingDraftService test (approximate) |
| 2026-12-20 | ~0.3 | B21: owner panel and login on tokens, duplicate nav removed (approximate) |
| 2026-12-20 | ~0.6 | B22: migration applied (owner-approved) and SQL tests 8/8 PASS, form, API, agenda (approximate) |
| 2026-12-20 | ~0.4 | B23 catalog created on the hosted DB (owner-authorized); B24 local responsive/a11y pass on public screens with screenshots (approximate) |
| 2026-12-20 | ~0.1 | Hours text in brand.json aligned to the hosted hours; B25 (hours from the database) added by the owner's request (approximate) |
| 2026-12-20 | ~0.6 | B25: public hours RPC migration and SQL tests (not applied), hours service, header/landing/footer (approximate) |
| 2026-12-20 | ~0.9 | R4 review intake and fixes (approximate) |

Remaining mandatory estimate after R2 review: ~5–7.5 h (R2 review, owner-approved 2026-12-19; backlog items added to B8, B9, B11, B12 and optional B14).

Total effective hours: ~13.25 (approximate). Original budget 8–12 h; estimate after R2 11.25–13.75 h without B13. Within the revised estimate, slightly above the original cap (the owner accepted going over to keep the complete MVP). Cost: 0.

## Commercial evaluation

Not applicable (lab).

## Retrospective

**What worked**
- Business rules in PostgreSQL (SECURITY DEFINER RPCs with stable error codes, exclusion constraint, RLS) kept the frontend thin and the security review short: each RPC and policy had a SQL test that rolls back.
- One backlog item per branch, `verify.ps1` before every PR and three external reviews (R1–R3) caught real problems early (grants, an unanchored allowlist, owner membership, Pages login origin, a CI step that would not fail).
- Real-DB manual round (L1) found a template bug unit tests missed and a phone layout issue.
- Pinning CI actions by SHA, installing gitleaks from a checksum-verified release and keeping Supabase credentials out of CI.

**What did not**
- Individual items stayed near their estimates (B7 ~1.75 h vs 1.5–2 h); the overrun came from work around them: three review rounds with fixes (about 0.5–0.75 h each), the L1 manual round, R2 additions to B8–B12 and the R3 hardening.
- Voice transcription made some approvals ambiguous; writing the risky ones (DB writes, settings) in chat was the safer rule.
- The hosted-only database (no Docker) means SQL tests touch production: workable with rollbacks and consent, but a separate dev database is needed before real data.

**Back to SoftwareFactory (to propose, not yet done)**
- `verify.ps1`: gitleaks allowlist pattern and the rule that a missing required check must fail in CI (not only SKIP locally).
- SQL test pattern: one file per RPC, `begin`/`rollback`, role switch with `set local role` and JWT claims, explicit denial cases.
- CI template for Angular + Pages: hash routing, pinned actions, checksum-verified binaries, separate deploy job.
- Checklist for a new public RPC (search_path, revokes, grants, error codes, tests) and for going public (Auth settings, owners, Site URL, key scan).

