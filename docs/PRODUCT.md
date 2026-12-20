# Product — Turnera Pro

Owner: **product session**. Keep it to ~1 page. Mark each statement as evidence (E) or hypothesis (H).
Technical decisions go in `DECISIONS.md`, not here.

## Objectives

Lab, not a commercial product. Success = in about 8–12 effective hours (owner accepts going over to keep the MVP complete), a booking app running end to end on real infrastructure: database, auth, frontend deployed on a public URL, code and backlog on GitHub. The secondary goal is to learn the full flow (repo → CI → deploy) and find out what is worth pushing further.

It is not judged by customers or revenue. If something commercial shows up along the way, it goes to `SoftwareFactory/IDEAS.md` and gets scored there.

## Users and customer

- User: a small business owner who takes appointments (single business, single owner), and their customers, who book by themselves from a public link.
- Customer (who pays): none for now (lab).

## Problem

Turnera Express only lives in one browser: the owner types every appointment by hand and customers cannot book by themselves. (E: limitations of Express v0.3)

## Scope

- MVP: public page where a customer picks a service, day and free slot and books with name and phone; owner logs in, sees the day's agenda, cancels appointments and edits services and weekly hours. Overlapping appointments are impossible at the database level.
- Out of scope: deposits / payments (Mercado Pago), email or WhatsApp reminders, multiple businesses or staff (multi-tenant), breaks, holidays and ad-hoc blocks, rescheduling, customer accounts, mobile app, own backend API.

## Pricing hypothesis

Not applicable (lab).

## Known limitations (accepted for the lab)

- Anyone can book with invented data and occupy slots; RLS cannot verify a customer's identity. Mitigations: 30-day horizon, validation in PostgreSQL, no double submit in the UI, visible demo notice. Deliberate abuse is not prevented. Re-evaluate before accepting real customers (H).

- Demo of one business and one owner, fictitious data only. Names and phones typed by visitors are stored and visible to the owner, including for cancelled appointments (cancelling keeps the row). Review and clean demo data by hand (for example weekly and when the lab is closed); nothing is deleted automatically. Do not use real data without a privacy, retention, backup and abuse review and a separate development database.
- The owner logs in from GitHub Pages, an origin shared with every project of the account. The password goes to Supabase, not to GitHub, but GitHub advises against Pages for sensitive operations and the session lives in localStorage. Accepted for the demo: password used only here, dedicated browser profile, sign out when done. Revisit before real customers (isolated origin or own domain).
- Supabase leaked-password protection needs a paid plan and is off (advisor WARN accepted); the minimum password length is 12.
- A lost response when booking can leave the result uncertain (no idempotency key); the UI says so and refreshes the slots. A service price or duration changed by the owner while a customer is booking is detected before booking (B14) and the customer must choose again; only a change in the milliseconds between the check and the booking applies the database values. Date limits can differ by a few hours across midnight, and name whitespace trimming differs slightly between JavaScript and PostgreSQL.
- No service-level guarantee: free plans, project may pause or change limits; check costs and limits again before relying on it.
- `scripts/test-concurrency.ps1` and the SQL tests touch the hosted database; they are run by hand with consent, never from CI.

## Product decisions

Decisions of 2026-12-19 marked "(delegated)" follow the agent's recommendation after the external R1 review: the owner delegated them and may revisit any of them.

- 2026-12-19 — The public URL is a portfolio demo with fictitious data, not for real customers; a visible notice says so (owner decision).
- 2026-12-19 — Phone bookings: for the MVP the owner books them from the public page while signed in as owner; a dedicated admin screen is an optional last item (B13) (owner decision).
- 2026-12-19 — Booking grid: starts every 15 or 30 min from each day's opening, chosen by the owner in settings, default 30; Buenos Aires time; bookable up to 30 days ahead (owner decision). Details in `BACKLOG.md`.
- 2026-12-19 — Cancelling an appointment that already started is not allowed, enforced in the database; reactivation is out of the MVP (delegated).
- 2026-12-19 — The B10 settings screen stays in the MVP even if the lab goes over 12 h — the owner prefers a complete project over the budget cap (owner decision).
- 2026-12-19 — If finishing the publish cycle conflicts with deeper testing/security work, publish first, without lowering checks already required (owner decision).

- 2026-12-17 — Lab end to end (DB + auth + deployed frontend + GitHub) instead of a commercial MVP — no validated commercial idea yet; producing teaches more than more analysis.
- 2026-12-17 — Appointment model (reuse Turnera Express rules), not restaurant table reservations — table booking did not interest the owner; reuse keeps the effort on the new parts.
- 2026-12-17 — Customers book themselves from a public page — it is the main gap vs. Express and forces real auth and permissions.
- 2026-12-17 — Track work in GitHub Issues + a GitHub Projects board linked to the same repo — visual tracking at no cost.
