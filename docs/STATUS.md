# Status — Turnera Pro

Owner: **development session**. Updated at the end of every session.

Planned: 2026-12-17 · Budget: 8–12 effective hours · Used: ~3 h (owner estimate incl. reviews)

## Current state

Planning done: product, backlog and decisions written. Repo: https://github.com/ovmanu/turnera-pro (public). Board: https://github.com/users/ovmanu/projects/2 with issues #1-#12 = B1-B12. B1 done: Angular 22 app in `web/` (empty shell with header and router). B2 done: Supabase project linked; migration `create_schema` applied (services, business_hours, appointments; RLS on, no policies, no grants: verified with a read-only query). B3 and B4 migrations applied; `scripts/test-db.ps1 -Yes`: appointment_rules PASS, access_control PASS (data rolled back, tables verified empty afterwards). Last `verify.ps1` (2026-12-17): PASS build, test, lint (incl. Prettier), npm audit, gitleaks; SKIP .NET (no solution, expected). Caveat: `verify.ps1` can report a false PASS (see Open issues).

## Next step

R1-fix (see `BACKLOG.md`): apply the findings of the external R1 review (received 2026-12-19), then close R1, merge `b4-security` into `main` and push (closes #3, #4; owner approval needed). Then B5. Work is on branch `b4-security` (pushed as backup).

B4 done (2026-12-19): owner Auth user created in the dashboard (auto-confirmed) and added to `owners`; sign-ups disabled.

## Blockers and questions for product

- None. The R1 decisions and the reviewer's questions were resolved on 2026-12-19, mostly by the owner and the rest by delegation (see `PRODUCT.md` and `DECISIONS.md`).
- Existing GitHub issues #5–#12 keep their original criteria (the sync script does not update issues); `BACKLOG.md` is the source of truth.

## Open issues and temporary shortcuts

- `verify.ps1` false PASS (reproduced by the reviewer, confirmed by reading the code): `Invoke-Step` trusts `$LASTEXITCODE`, which stays from the previous step when a program cannot start. Affects the `SoftwareFactory` template too. Fix in R1-fix.
- Price checks accept `NaN` (verified: `'NaN'::numeric >= 0` is true). Fix in R1-fix.
- Do not run `scripts/try-api.ps1` to completion before R1-fix: it creates Monday hours, and `access_control.sql` inserts weekday 1, so the SQL tests would fail on a duplicate key. The script is local and uncommitted.
- Supabase advisors (2026-12-17): WARN `public.rls_auto_enable()` (created by Supabase for "Enable RLS on new tables automatically") is SECURITY DEFINER and executable by anon/authenticated. Low practical risk: it returns `event_trigger`, so it cannot be called directly. Proposed for R1: revoke EXECUTE from anon/authenticated in a migration.
- SQL tests run against the hosted project (no Docker) and need `-Yes`, i.e. owner consent per run; they are not part of `verify.ps1`.

## Time log

| Date | Hours | What |
|---|---|---|
| 2026-12-17 | ~0.5 | Planning, repo, board, B1 (approximate) |
| 2026-12-17 | ~1 | B2: Supabase account/project, CLI, schema (approximate) |
| 2026-12-17 | ~1 | Standards alignment, B3, B4 (approximate) |
| 2026-12-19 | ~0.5 | Owner user, API smoke test, R1 review and external review intake (approximate) |

Total effective hours: ~3

## Commercial evaluation

Not applicable (lab).

## Retrospective

<At the end (B12): what worked, what didn't, estimated vs. real hours, what goes back to SoftwareFactory.>
