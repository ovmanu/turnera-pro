# Backlog — Turnera Pro

Source of truth for **what to build and in what order**. The product session adds, approves and prioritizes items. The development session works from the top and ticks items off (never reprioritizes or adds scope on its own: it proposes in `STATUS.md`).

GitHub Issues mirror this list (one issue per item, created by `scripts/sync-github-issues.ps1`). This file stays the source of truth: change scope here first, then sync. Closing an issue (`Closes #N` in a commit) does not replace ticking the item here.

Item format: `- [ ] <ID> <title> (~h) — acceptance: <verifiable criteria>`. Priority = position in the list. Estimated total: ~11 h.

## Now (current increment)

- [ ] B1 Repo and Angular scaffold (~0.5h) — acceptance: git repo with `.gitignore` (including `.env*` and Supabase local files; the repo is public); Angular app in `web/` (standalone, strict); `npm run build`, `npm test` and `npm run lint` pass; `scripts/verify.ps1` passes; README says how to run it.

## Next (approved, ordered)

- [ ] B2 Supabase project and schema (~1.5h) — acceptance: cloud project created; migrations under `supabase/migrations/` create `services` (name, duration, price, active), `business_hours` (weekday, open, close) and `appointments` (service snapshot: name, duration, price; customer name and phone; `starts_at`/`ends_at` as `timestamptz`; status active/cancelled); the CLI applies them to the project; which CLI commands work without Docker and the free-tier limits are written down in `DECISIONS.md`.
- [ ] B3 Rules in the database (~1.5h) — acceptance: exclusion constraint makes two active appointments with overlapping `[starts_at, ends_at)` impossible (touching ends is not a conflict; cancelled ones do not count); checks reject `ends_at <= starts_at`; an automated SQL test script proves both cases and is runnable from `verify.ps1` or documented as a manual step.
- [ ] B4 Security: RLS and owner (~1h) — acceptance: RLS enabled on every table; only the authenticated owner can read/write tables; the anonymous role cannot select appointments (checked with the anon key); public sign-ups disabled; the owner user created by hand.
- [ ] B5 Available slots function (~1h) — acceptance: RPC `get_available_slots(service_id, date)` callable by anon returns start times every 15 min inside business hours, excluding overlaps with active appointments and past times; business time zone fixed (America/Argentina/Buenos_Aires, H); returns no customer data.
- [ ] B6 Book appointment function (~1h) — acceptance: RPC `book_appointment(service_id, starts_at, name, phone)` callable by anon revalidates everything, stores the service snapshot and returns `{ code }` errors (e.g. `SLOT_TAKEN`, `OUTSIDE_HOURS`, `PAST`, `INVALID_SERVICE`); two concurrent bookings of the same slot end with exactly one success (guaranteed by the constraint).
- [ ] B7 Public booking page (~1.5h) — acceptance: without login, a customer picks service → date → free slot, enters name and phone and gets a confirmation; a taken slot shows a clear message and refreshes the slots; usable on a phone screen.
- [ ] B8 Owner login (~0.5h) — acceptance: email + password login with Supabase Auth; `/admin` routes need a session; logout works.
- [ ] B9 Owner agenda (~1h) — acceptance: day view with active and cancelled appointments; cancel marks it cancelled (not deleted) and frees the slot; appointments that already started cannot be cancelled.
- [ ] B10 Owner settings (~1h) — acceptance: create, edit and deactivate services (a used service cannot be deleted); edit weekly hours; changing a service does not alter existing appointments.
- [ ] B11 CI and deploy (~1h) — acceptance: push to `main` runs build/test/lint in GitHub Actions and publishes the frontend to GitHub Pages (see `DECISIONS.md`); public URL works, including deep links; Supabase URL and anon key come from configuration, the service role key is never in the repo or the frontend.
- [ ] B12 Close the lab (~0.5h) — acceptance: README with live URL and how to run; `STATUS.md` with real hours vs. estimate and retrospective; anything worth reusing proposed to `SoftwareFactory`.

## Proposed (not approved)

- Deposit with Mercado Pago in test mode (needs Edge Function or backend for webhooks).
- Email confirmation and reminders.
- Breaks, holidays and ad-hoc blocks (as in Express).
- Reschedule from the owner panel.
- Multiple businesses / staff (multi-tenant).

## Done

_Nothing yet._
