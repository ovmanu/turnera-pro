# Status — Turnera Pro

Owner: **development session**. Updated at the end of every session.

Planned: 2026-12-17 · Budget: 8–12 effective hours · Used: ~2.5 h

## Current state

Planning done: product, backlog and decisions written. Repo: https://github.com/ovmanu/turnera-pro (public). Board: https://github.com/users/ovmanu/projects/2 with issues #1-#12 = B1-B12. B1 done: Angular 22 app in `web/` (empty shell with header and router). B2 done: Supabase project linked; migration `create_schema` applied (services, business_hours, appointments; RLS on, no policies, no grants: verified with a read-only query). B3 and B4 migrations applied; `scripts/test-db.ps1 -Yes`: appointment_rules PASS, access_control PASS (data rolled back, tables verified empty afterwards). Last `verify.ps1`: PASS build, test, lint (incl. Prettier), audit, gitleaks. Last `verify.ps1` (2026-12-17): PASS build, test, lint, npm audit, gitleaks; SKIP .NET (no solution, expected).

## Next step

R1 (owner review of B2-B4) in progress; the owner reviews on another day. Work is on local branch `b4-security` (includes `b3-db-rules`), not merged into `main`. After the review: apply decisions in a new migration, merge into `main`, push (closes #3, #4).

B4 still open: owner Auth user not created (Supabase Auth incident on 2026-12-17, intermittent 526 errors; dashboard "Create user" failed). Sign-ups already disabled. Needed before B8. Then add the user to `owners` (DB write, needs owner OK).

## Blockers and questions for product

Decisions for R1 (proposed: 1 yes, 2 yes, 3 keep, 4 keep, 5 yes):
1. Owner cannot add appointments by hand (phone bookings); Express could. Proposal: `book_appointment` (B6) also callable by the owner.
2. Cancelling an appointment that already started is only blocked by the UI (B9). Proposal: enforce in the DB.
3. SQL tests run against the only (production) project, rolled back. Alternative: second free project for development.
4. `owners.user_id` has no FK to `auth.users` (so tests can use synthetic ids); deleted users leave orphan rows.
5. Advisor WARN on Supabase's `rls_auto_enable()`. Proposal: revoke EXECUTE from anon/authenticated.
Also noted: fixed business time zone (America/Argentina/Buenos_Aires); phone validated by length only.

## Open issues and temporary shortcuts

- Supabase advisors (2026-12-17): WARN `public.rls_auto_enable()` (created by Supabase for "Enable RLS on new tables automatically") is SECURITY DEFINER and executable by anon/authenticated. Low practical risk: it returns `event_trigger`, so it cannot be called directly. Proposed for R1: revoke EXECUTE from anon/authenticated in a migration.
- SQL tests run against the hosted project (no Docker) and need `-Yes`, i.e. owner consent per run; they are not part of `verify.ps1`.

## Time log

| Date | Hours | What |
|---|---|---|
| 2026-12-17 | ~0.5 | Planning, repo, board, B1 (approximate) |
| 2026-12-17 | ~1 | B2: Supabase account/project, CLI, schema (approximate) |
| 2026-12-17 | ~1 | Standards alignment, B3, B4 (approximate) |

Total effective hours: ~2.5

## Commercial evaluation

Not applicable (lab).

## Retrospective

<At the end (B12): what worked, what didn't, estimated vs. real hours, what goes back to SoftwareFactory.>
