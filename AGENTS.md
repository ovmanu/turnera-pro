# AGENTS.md — Turnera Pro

Lab (not a commercial product): appointment booking where customers book themselves from a public page and the owner manages agenda, services and hours. Nobody pays; the goal is an end-to-end app on real infrastructure in 8–12 effective hours.

## Shared context (product and development sessions)

Work is split in independent conversations that share context only through these files. Never ask the user to paste a conversation: read the files.

| File | Owner | Contains |
|---|---|---|
| `docs/PRODUCT.md` | product session | objectives, users, scope, product decisions |
| `docs/BACKLOG.md` | product session (dev ticks items off) | approved items, priority, acceptance criteria |
| `docs/STATUS.md` | development session | current state, next step, blockers, hours |
| `docs/DECISIONS.md` | development session | technical decisions costly to reverse |

Rules: the development session does not add scope or reprioritize; it proposes under "Blockers and questions for product" in `STATUS.md`. The product session does not edit code; it reads `STATUS.md` and updates `PRODUCT.md` / `BACKLOG.md`. If you are unsure which session you are, ask.

Small experiment (a few hours, one conversation): a single `README.md` with sections Goal, Scope, Backlog, Status replaces all four files.

## Session protocol (development)

1. Read `docs/STATUS.md`, then the top of `docs/BACKLOG.md`; read `docs/PRODUCT.md` if scope is unclear.
2. For non-trivial work, propose a short plan before editing.
3. Before reporting a task as done, run `./scripts/verify.ps1` and report the real result. If it cannot run, say so.
4. At the end: tick finished items in `BACKLOG.md`, update `STATUS.md` (state, next step, blockers, hours) and record costly decisions in `DECISIONS.md`.

## Stack and commands

- Stack: Angular (`web/`) + Supabase (PostgreSQL, Auth, RLS, RPC functions; migrations in `supabase/migrations/`). No own backend. See `docs/DECISIONS.md`.
- Angular 22 (standalone, zoneless, strict), Vitest, angular-eslint. Node `^22.22.3 || ^24.15.0 || >=26`.
- Build: `cd web; npm run build`
- Test: `cd web; npm test -- --watch=false`
- Lint (angular-eslint + Prettier check): `cd web; npm run lint`; format: `npm run format`
- Run locally: `cd web; npm start` (http://localhost:4200)
- Full verification: `./scripts/verify.ps1`
- DB tests (hosted project, rolled back, needs owner consent): `./scripts/test-db.ps1 -Yes`
- Concurrent booking test (hosted project, creates and removes test rows, needs owner consent): `./scripts/test-concurrency.ps1 -Yes`

## Factory context

This product belongs to a personal software production initiative. Detailed rules live in `D:\Factory\SoftwareFactory`; read them when relevant instead of guessing:

- `WORKFLOW.md`: process (this lab uses a budget of 8–12 effective hours instead of 30 days).
- `STANDARDS.md`: architecture, testing, security and cost standards.
- `DEFINITION_OF_DONE.md`: done criteria for tasks, releases and the product.

Non-negotiable:

- The 8–12 hour budget is a target, not a cap: the owner keeps the MVP complete (B10 included) even if it goes over (2026-12-19, see `docs/PRODUCT.md`). Report hours honestly in `STATUS.md`; never extend scope silently.
- Product scope is defined in `docs/PRODUCT.md`. Anything else goes to its "Out of scope" list unless approved.
- No paid services, paid APIs or recurring costs without explicit approval.
- Simple, proportional architecture: modular monolith, no speculative abstractions.
- Never commit secrets. Never push to a remote without approval.

## Product-specific rules

- One short branch per backlog item (e.g. `b3-db-rules`), merged into `main` when the owner approves the push.
- Booking rules follow Turnera Express (`D:\Factory\labs\turnera-express\README.md`): half-open intervals, cancelled appointments are kept and free the slot, appointments store a service snapshot, errors return stable `{ code }` values.
- Business rules live in the database (constraints, RLS, RPC). The frontend never decides availability on its own.
- The anon key is public by design; the service role key never goes into the repo or the frontend.
