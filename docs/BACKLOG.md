# Backlog — Turnera Pro

Source of truth for **what to build and in what order**. The product session adds, approves and prioritizes items. The development session works from the top and ticks items off (never reprioritizes or adds scope on its own: it proposes in `STATUS.md`).

GitHub Issues mirror this list (one issue per B item, created by `scripts/sync-github-issues.ps1`). The script only creates missing issues: it does not update acceptance criteria of existing issues nor reopen closed ones. This file stays the source of truth: change scope here first, then sync. Closing an issue (`Closes #N` in a commit) does not replace ticking the item here.

Item format: `- [ ] <ID> <title> (~h) — acceptance: <verifiable criteria>`. Priority = position in the list. `R` items are owner review checkpoints: the development session stops there and waits (not mirrored as issues).

Estimate (revised 2026-12-19 after the external R1 review): ~3 h used + 8–11.75 h pending = 11–14.75 h, against a 12 h cap. The owner keeps B10 (settings screen) in scope and accepts exceeding 12 h if needed (see `PRODUCT.md`); no item is cut for budget.

## Now (current increment)

- [ ] R1 Owner review: schema, DB rules and security (stop here) — acceptance: owner reviewed migrations and SQL tests of B2–B4; requested changes applied or added to the backlog. External review received 2026-12-19 (`D:\Factory\Turnera-Pro-R1 - Devolución para Claudio.md`, local file); decisions recorded in `PRODUCT.md` and `DECISIONS.md`. Closes when R1-fix is done.
- [ ] R1-fix Apply R1 review findings (~0.75h) — acceptance:
  - `verify.ps1`: a step whose program cannot start is FAIL with non-zero exit (stale `$LASTEXITCODE` no longer gives PASS); proven with three cases after a passing step: program that does not start, exits 1, exits 0. Same fix proposed to the `SoftwareFactory` template.
  - `test-db.ps1`: fails when there are no SQL tests; strict marker match; `Pop-Location` in `finally`; distinguishes infrastructure errors from assertion failures; matcher checked against sample outputs without touching the hosted DB.
  - SQL tests isolated from existing data: use returned ids (never names) for updates, no fixed weekday/time that real data can occupy (or clear it inside the rolled-back block), check the violated constraint name where several could fire.
  - Missing test cases added: anon cannot write any table; non-owner cannot see owners/hours nor modify/delete services and hours nor add itself as owner; missing JWT has no owner rights; owner cannot change service, price, duration or dates of an appointment; revoked owner loses access in the same session; ends before starts; active with `cancelled_at`; full containment; overlap across different services; unknown status; closing before opening; invalid price/duration.
  - New migration: price checks reject `NaN` (services and snapshot); snapshot name not empty; phone normalized to digits with optional leading `+` and 8–15 digits; review owner and effective privileges of `public.rls_auto_enable()` (including `PUBLIC`) before revoking EXECUTE from anon/authenticated, and verify it still enables RLS afterwards.
  - `try-api.ps1` reads the publishable key from configuration instead of a literal (gitleaks stays clean without weakening its rules).
  - `supabase/config.jsonc` local `enable_signup` aligned with the hosted setting (disabled) or the difference documented.

## Next (approved, ordered)

Rules for every RPC (B5, B6, B9): created and granted in the same migration; `revoke execute ... from public, anon, authenticated` before granting to the roles that need it; if `security definer`: fixed `search_path`, schema-qualified objects, validated inputs, explicit output columns; no public RPC returns data of other bookings; tested with each intended role (anon, non-owner, owner).

Booking grid (decided 2026-12-19): business time zone America/Argentina/Buenos_Aires; bookable horizon today..+30 days; start times every N minutes from the opening time of that day, N = slot step set by the owner, 15 or 30, default 30 (step 30, opens 09:10 → 09:10, 09:40, ...); the full duration must fit before closing (ending exactly at closing is valid); each service has its own duration (e.g. 30 or 60 min) and it need not be a multiple of the step (a 45 min service on a 30 min step just leaves a gap until the next start); changing the step only affects new bookings, existing appointments are kept; a weekday without hours is closed; past starts are not offered. Defined once in SQL and re-validated when booking.

- [ ] B5 Service catalog and available slots (~1–1.5h) — acceptance: single-row settings table with `slot_step_minutes` (15 or 30, default 30), owner-only write, read only through the RPCs; RPC `list_active_services()` callable by anon returns only active services with id, name, duration and price (empty catalog and inactive service tested, no internal columns); RPC `get_available_slots(service_id, date)` callable by anon applies the booking grid, excludes overlaps with active appointments, returns start times only (no customer data); tested for closed day, both step values, horizon limits, duration not fitting before closing, inactive service, and a client in another time zone.
- [ ] B6 Book appointment function (~1.25–1.75h) — acceptance: RPC `book_appointment(service_id, starts_at, name, phone)` callable by anon and by the owner (phone bookings use the same public page); builds the service snapshot from `services` (never from client input); rejects inactive service, off-grid, past, outside hours or horizon, invalid name/phone; returns a minimal confirmation (service, date, time) or a stable `{ code }` (`SLOT_TAKEN`, `OUTSIDE_HOURS`, `PAST`, `INVALID_SERVICE`, `INVALID_INPUT`); translates only exclusion violations (23P01) into `SLOT_TAKEN` without hiding other errors; a real concurrent test (two bookings of the same free slot in parallel sessions) ends with one confirmation, one `SLOT_TAKEN` and one active row; no manual locks.
- [ ] B7 Public booking page (~1.5–2h) — acceptance: without login, a customer picks service → date → free slot, enters name and phone and gets a confirmation; loading, error and empty-day states; double click cannot book twice; a taken slot shows a clear message and refreshes the slots; visible notice that this is a demo with fictitious data; usable on a phone screen.
- [ ] R2 Owner review: Angular structure, Supabase access pattern and hours spent (stop here) — acceptance: owner reviewed the code of B5–B7 before B8–B10 copy its pattern; time used vs. remaining reviewed; requested changes applied or added to the backlog.
- [ ] B8 Owner login (~0.5–0.75h) — acceptance: email + password login with Supabase Auth; `/admin` routes need a session **and** owner membership (a signed-in non-owner is denied); expired session handled; logout works.
- [ ] B9 Owner agenda (~0.75–1.25h) — acceptance: day view with active and cancelled appointments; cancellation through RPC `cancel_appointment(id)` (owner only, active → cancelled, start strictly in the future, `cancelled_at` set by the DB) and the direct UPDATE grant on appointments removed; tested: exact start boundary, double cancellation, non-owner, slot freed afterwards; history preserved; reactivation is not offered (out of MVP).
- [ ] B10 Owner settings (~1–1.5h) — acceptance: create, edit and deactivate services (a used service cannot be deleted); edit weekly hours; choose the slot step (15 or 30 min); changes do not alter confirmed appointments nor their snapshots (appointments left outside new hours are kept and listed).
- [ ] R3 Owner review before going public (stop here) — acceptance: owner reviewed frontend config, keys, effective Auth settings (sign-ups disabled on the hosted project) and deploy plan before B11.
- [ ] B11 CI and deploy (~0.75–1.25h) — acceptance: GitHub Actions on push/PR runs build, tests, lint, Prettier, gitleaks and `npm audit` (a missing required check fails); push to `main` publishes to GitHub Pages; hash routing (or verified reload of deep links) and correct base href; Supabase URL and publishable key from configuration, no secret keys anywhere; smoke test on the deployed URL: book, see it in the agenda, cancel it; `/health` exception documented in `DECISIONS.md` (no own API; checked by loading the SPA plus one harmless public RPC).
- [ ] B12 Close the lab (~0.25–0.5h) — acceptance: README with live URL, how to run and how to deploy; `STATUS.md` with real hours vs. estimate, costs (expected 0), limitations (fake bookings possible, see `PRODUCT.md`) and retrospective; reusable learnings proposed to `SoftwareFactory` (e.g. `verify.ps1` fix, SQL test pattern).
- [ ] B13 (optional) Owner manual booking screen (~0.5–1h) — acceptance: from `/admin`, the signed-in owner books a phone appointment (service, date, free slot, customer name and phone) reusing `get_available_slots` and `book_appointment`; same validations and `{ code }` errors as the public page; only after B12, if time allows. Until then the owner books phone appointments from the public page while signed in.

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

- [x] B4 Security: RLS and owner — 2026-12-19
- [x] B3 Rules in the database — 2026-12-17
- [x] B2 Supabase project and schema — 2026-12-17
- [x] B1 Repo and Angular scaffold — 2026-12-17
