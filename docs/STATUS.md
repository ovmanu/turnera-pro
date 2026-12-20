# Status — Turnera Pro

Owner: **development session**. Updated at the end of every session.

Planned: 2026-12-17 · Budget: 8–12 effective hours · Used: ~10.5 h

## Current state

Planning done: product, backlog and decisions written. Repo: https://github.com/ovmanu/turnera-pro (public). Board: https://github.com/users/ovmanu/projects/2 with issues #1-#12 = B1-B12. B1 done: Angular 22 app in `web/` (empty shell with header and router). B2 done: Supabase project linked; migration `create_schema` applied (services, business_hours, appointments; RLS on, no policies, no grants: verified with a read-only query). B3 and B4 migrations applied; `scripts/test-db.ps1 -Yes`: appointment_rules PASS, access_control PASS (data rolled back, tables verified empty afterwards). Last `verify.ps1` (2026-12-17): PASS build, test, lint (incl. Prettier), npm audit, gitleaks; SKIP .NET (no solution, expected). R1-fix (2026-12-19): migration `r1_fixes` applied; `test-db.ps1 -Yes`: access_control, appointment_rules and rls_auto_enable PASS (data verified unchanged afterwards); `test-db.ps1 -SelfTest` PASS; `verify.ps1` PASS (false-PASS bug fixed). Scripts tested in Windows PowerShell 5.1 only (PowerShell 7 not installed).

## Next step

B1–B10 and L1 done and merged. **R3 review received (external, 2026-12-20): no critical finding; nothing blocks B11 preparation, publishing waits for the owner's R3 actions below.** R3 is closed when the owner has done the dashboard steps and decided the login origin.

Applied locally in `r3-fix` (docs/frontend only, no remote change): owner emails removed from the docs (I2; they remain in git history, not rewritten); gitleaks allowlist anchored on the extracted secret and limited to `web/.angular/cache/`, checked with synthetic samples (M1); BACKLOG/B14 wording fixes (M4); demo hint near the booking fields and browser autofill off for name and phone (I5).

Needs the owner (nothing done without approval):
1. Supabase dashboard (I4): sign-ups off, anonymous sign-ins off, manual linking off, Email provider on, Confirm Email on, password minimum length, Site URL / Redirect URLs for the deploy; leaked-password protection is a paid-plan feature (accept the warning on Free).
2. Owners (I1): confirm the active account works in a private window, then remove only the original account's row from `public.owners` (Table Editor, or an approved SQL delete); optionally delete that user from Auth afterwards.
3. Decide where the owner logs in (I3): see "Blockers and questions for product".
4. Optional read-only catalog checks (the SQL in the R3 report) to compare grants and policies with the migrations.
5. Approve a migration that drops the redundant owner UPDATE policy on `appointments` (M2).

B11 prepared on branch `b11-ci` (2026-12-20, not pushed): `.github/workflows/ci.yml`, hash routing, README Deploy section, DECISIONS entry (login origin option A chosen by default as the owner delegated the form; abuse protection deliberately out of scope for the demo). Verified locally: production build with `--base-href /turnera-pro/` (base correct, no source maps, no secret-looking values), the artifact checks and both gitleaks commands from the workflow, `verify.ps1`. NOT verified: the workflow itself (it has never run on GitHub) and the deployed smoke test. To finish B11: owner approves push and PR, merges, sets Settings > Pages > Source = GitHub Actions, then the first deploy and the smoke test run (book, agenda, cancel, sign-out, reload on `/#/admin`).

Then B11 with the R3 plan (hash routing, `--base-href /turnera-pro/`, CI with every control mandatory, deploy only from main, smoke test on the deployed URL) and B12 (limitations listed in the R3 report).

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
