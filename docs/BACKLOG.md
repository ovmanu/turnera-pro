# Backlog — Turnera Pro

Source of truth for **what to build and in what order**. The product session adds, approves and prioritizes items. The development session works from the top and ticks items off (never reprioritizes or adds scope on its own: it proposes in `STATUS.md`).

GitHub Issues mirror this list (one issue per B item, created by `scripts/sync-github-issues.ps1`). The script only creates missing issues: it does not update acceptance criteria of existing issues nor reopen closed ones. This file stays the source of truth: change scope here first, then sync. Closing an issue (`Closes #N` in a commit) does not replace ticking the item here.

Item format: `- [ ] <ID> <title> (~h) — acceptance: <verifiable criteria>`. Priority = position in the list. `R` items are owner review checkpoints: the development session stops there and waits (not mirrored as issues).

Estimate (revised 2026-12-19 after the external R1 review): ~3 h used + 8–11.75 h pending = 11–14.75 h, against a 12 h cap. The owner keeps B10 (settings screen) in scope and accepts exceeding 12 h if needed (see `PRODUCT.md`); no item is cut for budget.

## Now (current increment)

Empty: B1–B10 and L1 are done; the next increment is R3 (top of Next).

## Next (approved, ordered)

Rules for every RPC (B5, B6, B9): created and granted in the same migration; `revoke execute ... from public, anon, authenticated` before granting to the roles that need it; if `security definer`: fixed `search_path`, schema-qualified objects, validated inputs, explicit output columns; no public RPC returns data of other bookings; tested with each intended role (anon, non-owner, owner).

Booking grid (decided 2026-12-19): business time zone America/Argentina/Buenos_Aires; bookable horizon today..+30 days; start times every N minutes from the opening time of that day, N = slot step set by the owner, 15 or 30, default 30 (step 30, opens 09:10 → 09:10, 09:40, ...); the full duration must fit before closing (ending exactly at closing is valid); each service has its own duration (e.g. 30 or 60 min) and it need not be a multiple of the step (a 45 min service on a 30 min step just leaves a gap until the next start); changing the step only affects new bookings, existing appointments are kept; a weekday without hours is closed; past starts are not offered. Defined once in SQL and re-validated when booking.

- [x] B7 Public booking page (~1.5–2h) — acceptance: without login, a customer picks service → date → free slot, enters name and phone and gets a confirmation; loading, error and empty-day states; double click cannot book twice; a taken slot shows a clear message and refreshes the slots; visible notice that this is a demo with fictitious data; usable on a phone screen.
- [x] R2 Owner review: Angular structure, Supabase access pattern and hours spent (stop here) — acceptance: owner reviewed the code of B5–B7 before B8–B10 copy its pattern; time used vs. remaining reviewed; requested changes applied or added to the backlog.
- [x] B8 Owner login (~0.5–0.75h) — acceptance: email + password login with Supabase Auth; `/admin` routes need a session **and** owner membership (a signed-in non-owner is denied); expired session handled; logout works. R2 additions: one central session service; states initializing / no session / owner confirmed / signed in but not owner / check failed; the route guard waits for the membership check.
- [x] B9 Owner agenda (~0.75–1.25h) — acceptance: day view with active and cancelled appointments; cancellation through RPC `cancel_appointment(id)` (owner only, active → cancelled, start strictly in the future, `cancelled_at` set by the DB) and the direct UPDATE grant on appointments removed; tested: exact start boundary, double cancellation, non-owner, slot freed afterwards; history preserved; reactivation is not offered (out of MVP). R2: the owner membership check is explicit inside `cancel_appointment` (the public-RPC advisor exception is not extended to admin operations).
- [x] B10 Owner settings (~1–1.5h) — acceptance: create, edit and deactivate services (a used service cannot be deleted); edit weekly hours; choose the slot step (15 or 30 min); changes do not alter confirmed appointments nor their snapshots (appointments left outside new hours are kept and listed).
- [x] L1 Local manual test round (~0.5h, owner decision 2026-12-19) — acceptance: before CI and deploy, run the whole app locally (`cd web; npm start`, hosted Supabase) and check by hand, with the owner typing the password: owner login (valid, wrong password, signed-out, non-owner denied if a second user exists), public booking on desktop and 375 px, the booking appears in the agenda, cancellation frees the slot, service and hours edits show on the public page, sign-out and expired session; findings fixed or added to the backlog; result recorded in `STATUS.md`.
- [x] R3 Owner review before going public (stop here) — acceptance: owner reviewed frontend config, keys, effective Auth settings (sign-ups disabled on the hosted project) and deploy plan before B11.
- [x] B11 CI and deploy (~0.75–1.25h) — done 2026-12-20: CI green, deployed to https://ovmanu.github.io/turnera-pro/, smoke test passed — acceptance: GitHub Actions on push/PR runs build, tests, lint, Prettier, gitleaks and `npm audit` (a missing required check fails); push to `main` publishes to GitHub Pages; hash routing (or verified reload of deep links) and correct base href; Supabase URL and publishable key from configuration, no secret keys anywhere; smoke test on the deployed URL: book, see it in the agenda, cancel it; `/health` exception documented in `DECISIONS.md` (no own API; checked by loading the SPA plus one harmless public RPC). R2: CI fails when a required check cannot run (build, tests, lint, Prettier, audit, gitleaks); .NET SKIP stays; the deployed smoke test also covers the booking confirmation on a phone width.
- [x] B12 Close the lab (~0.25–0.5h) — acceptance: README with live URL, how to run and how to deploy; `STATUS.md` with real hours vs. estimate, costs (expected 0), limitations (fake bookings possible, see `PRODUCT.md`) and retrospective; reusable learnings proposed to `SoftwareFactory` (e.g. `verify.ps1` fix, SQL test pattern). R2 minor items to fold in or list as limitations: midnight rollover of the date limits (M2), trim difference JS vs PostgreSQL (M3), anchor the gitleaks publishable-key regex (M7); note that `test-concurrency.ps1` must not run against an active demo without a disposable setup (I6).
- [x] B13 (optional) Owner manual booking screen (~0.5–1h) — done 2026-12-20 (route `/#/admin/reservar`, same booking component with an `owner` input, linked from the agenda) — acceptance: from `/admin`, the signed-in owner books a phone appointment (service, date, free slot, customer name and phone) reusing `get_available_slots` and `book_appointment`; same validations and `{ code }` errors as the public page; only after B12, if time allows. Until then the owner books phone appointments from the public page while signed in.
- [x] B14 (optional) Reconfirm service changes (~0.25–0.5h) — done 2026-12-20: before booking, the page re-reads the catalog; if the chosen service changed price or duration it refreshes the list, keeps name and phone and asks to choose again; a failed refresh does not block the booking — acceptance: if the owner changes a service price or duration after the customer chose it, the booking page detects it, refreshes the catalog and asks for a new selection (R2 I3). Residual risk: a change made in the few milliseconds between the check and the booking still applies the database values (the confirmation shows service and time, not the price). Only after B10, if time allows.

## Proposed (not approved)

- Deposit with Mercado Pago in test mode (needs Edge Function or backend for webhooks).
- Email confirmation and reminders.
- Breaks, holidays and ad-hoc blocks (as in Express).
- Reschedule from the owner panel.
- Multiple businesses / staff (multi-tenant).
- Separate development database (second Supabase project or local stack): required before any real customer data.
- `owners.user_id` foreign key to `auth.users` with cascade (deferred, see `DECISIONS.md`).
- Anti-abuse for public bookings (rate limit, verification): only if it stops being a demo.
- Customer identification (owner request, 2026-12-19): customers verify themselves (e.g. email magic link or one-time code; national ID only as an extra field, not as proof of identity) so the same customer is recognized across bookings (history, contact data prefilled). Would also reduce fake bookings. Needs a `customers` table, RLS per customer and a decision on personal data handling.

## Done

- [x] B6 Book appointment function — 2026-12-19
- [x] B5 Service catalog and available slots — 2026-12-19
- [x] R1-fix Apply R1 review findings — 2026-12-19
- [x] R1 Owner review: schema, DB rules and security — 2026-12-19
- [x] B4 Security: RLS and owner — 2026-12-19
- [x] B3 Rules in the database — 2026-12-17
- [x] B2 Supabase project and schema — 2026-12-17
- [x] B1 Repo and Angular scaffold — 2026-12-17
