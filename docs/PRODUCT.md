# Product — Turnera Pro

Owner: **product session**. Keep it to ~1 page. Mark each statement as evidence (E) or hypothesis (H).
Technical decisions go in `DECISIONS.md`, not here.

## Objectives

Lab, not a commercial product. Success = in 8–12 effective hours, a booking app running end to end on real infrastructure: database, auth, frontend deployed on a public URL, code and backlog on GitHub. The secondary goal is to learn the full flow (repo → CI → deploy) and find out what is worth pushing further.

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

## Product decisions

- 2026-12-17 — Lab end to end (DB + auth + deployed frontend + GitHub) instead of a commercial MVP — no validated commercial idea yet; producing teaches more than more analysis.
- 2026-12-17 — Appointment model (reuse Turnera Express rules), not restaurant table reservations — table booking did not interest the owner; reuse keeps the effort on the new parts.
- 2026-12-17 — Customers book themselves from a public page — it is the main gap vs. Express and forces real auth and permissions.
- 2026-12-17 — Track work in GitHub Issues + a GitHub Projects board linked to the same repo — visual tracking at no cost.
