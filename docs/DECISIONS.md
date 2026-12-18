# Decisions — Turnera Pro

Short records of decisions that are costly to reverse. Newest first.

## 2026-12-17 — Public repo; frontend on GitHub Pages
- Context: the frontend is a static Angular SPA. GitHub Pages on a free account only publishes from public repositories.
- Options: (a) public repo + GitHub Pages; (b) private repo + Cloudflare Pages, Netlify or Vercel free tier.
- Decision: (a). Public repo, CI and deploy in GitHub Actions, frontend on GitHub Pages. First chosen private + Cloudflare, changed the same day: it is a lab, it doubles as portfolio, and it avoids an extra account.
- Consequences: everything in the repo is public: never commit secrets (Supabase service role key, DB password, `.env`). The Supabase anon key may appear in the built frontend by design; access is enforced by RLS. SPA deep links need a `404.html` copy of `index.html` (or hash routing) and the right `--base-href`. Visibility can be changed later; switching to private would require another host.

## 2026-12-17 — Supabase project setup
- Project: `turnera-pro` (ref `xrdiyndeealwqtcrcfzx`, URL `https://xrdiyndeealwqtcrcfzx.supabase.co`), organization `ovmanu`, Free plan, region `sa-east-1` (São Paulo, closest to Argentina), compute Nano.
- Free plan limits (supabase.com/pricing, checked 2026-12-17, E): projects pause after 1 week of inactivity; 2 active projects; 500 MB database per project; 50,000 monthly active users.
- Data API enabled; "Enable RLS on new tables automatically" on; "Grant API access to new tables automatically" off: migrations must `grant` table and function privileges explicitly (nothing is exposed by default).
- Not connected to GitHub in Supabase: migrations are applied with the CLI.
- Consequences: a paused project must be restored by hand from the dashboard; the DB password lives only in the owner's password manager.

## 2026-12-17 — Supabase (PostgreSQL + Auth) without an own backend
- Context: 8–12 hour budget; the owner wants the full flow running, not specifically to practice backend.
- Options: (a) .NET Minimal API + PostgreSQL; (b) Angular talking directly to Supabase, with rules in PostgreSQL (constraints, RLS, a few RPC functions).
- Decision: (b). Angular + Supabase. Business rules live in the database: an exclusion constraint prevents overlaps; RLS restricts tables to the authenticated owner; the public side only uses `security definer` RPC functions.
- Consequences: faster and with no server to host; code is tied to Supabase (supabase-js, Auth, RLS). Future payments or webhooks would need Supabase Edge Functions or an own backend. Revisit if logic outgrows SQL. Free plan limits: see "Supabase project setup".

## 2026-12-17 — No local Supabase stack
- Context: Docker is not installed on the dev machine (checked 2026-12-17); the local Supabase stack needs it.
- Decision: work against a cloud Supabase project; schema changes only as migration files applied with the Supabase CLI, pinned as `npx supabase@3.7.0`.
- Verified without Docker (2026-12-17): `init`, `link`, `migration new`, `migration list --remote`, `db push --remote [--dry-run]`, `db query --remote --read-only`. Without `--remote`, commands target the local stack and fail. Changes to the hosted DB ask for confirmation; from an agent they need `--yes`, used only after the owner approves each change.
- Consequences: no local DB tests out of the box; B3 defines how the SQL rules are tested.
