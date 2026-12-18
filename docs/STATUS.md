# Status — Turnera Pro

Owner: **development session**. Updated at the end of every session.

Planned: 2026-12-17 · Budget: 8–12 effective hours · Used: ~1.5 h

## Current state

Planning done: product, backlog and decisions written. Repo: https://github.com/ovmanu/turnera-pro (public). Board: https://github.com/users/ovmanu/projects/2 with issues #1-#12 = B1-B12. B1 done: Angular 22 app in `web/` (empty shell with header and router). B2 done: Supabase project linked; migration `create_schema` applied (services, business_hours, appointments; RLS on, no policies, no grants: verified with a read-only query). Last `verify.ps1` (2026-12-17): PASS build, test, lint, npm audit, gitleaks; SKIP .NET (no solution, expected).

## Next step

B3 (rules in the database: exclusion constraint and SQL tests).

## Blockers and questions for product

- None.

## Open issues and temporary shortcuts

- None.

## Time log

| Date | Hours | What |
|---|---|---|
| 2026-12-17 | ~0.5 | Planning, repo, board, B1 (approximate) |
| 2026-12-17 | ~1 | B2: Supabase account/project, CLI, schema (approximate) |

Total effective hours: ~1.5

## Commercial evaluation

Not applicable (lab).

## Retrospective

<At the end (B12): what worked, what didn't, estimated vs. real hours, what goes back to SoftwareFactory.>
