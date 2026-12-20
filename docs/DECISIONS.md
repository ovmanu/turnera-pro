# Decisions — Turnera Pro

Short records of decisions that are costly to reverse. Newest first.

## 2026-12-20 — R3 outcome: deploy and login origin
- Context: external R3 review found no critical issue. Open points were where the owner logs in, how CI/deploy is built and how much abuse protection a fictitious demo needs.
- Decisions:
  - Login origin: the full demo (booking and owner panel) is served from GitHub Pages (`ovmanu.github.io/turnera-pro`). The password goes from the browser to Supabase, not to GitHub, but GitHub advises against Pages for sensitive operations and the session lives in localStorage of an origin shared by every project of the account. Accepted for a demo with fictitious data, a password used only here, and sign-out when done; documented as a limitation in B12. Revisit if the lab ever serves real customers (isolated origin, own domain).
  - Hash routing (`withHashLocation`) and `--base-href /turnera-pro/`; no `404.html` copy (it would answer HTTP 404).
  - CI: official actions pinned to full commit SHAs; gitleaks installed from the official release with a verified SHA-256 instead of `gitleaks-action` (its own license, outbound license check); deploy job separate, only on `main`, with `pages: write` and `id-token: write` only there; no Supabase credentials in CI; no SQL tests against the hosted project from CI.
  - Abuse of the public booking: no CAPTCHA or rate limit for this demo (owner: a real product would ask for a deposit or similar). Mitigation: demo notice on the form, no browser autofill of name/phone, manual cleanup, deactivate services from Settings if abused.
  - Leaked-password protection is a paid-plan Auth feature: warning accepted on the free plan.
- Consequences: R3 dashboard steps (sign-ups off, remove the original owner row, URLs) are the owner's; B12 lists the limitations.

## 2026-12-19 — Owner check for the UI: `am_i_owner()`; session state is routing only
- Context: B8 needs the browser to know whether the signed-in user is the owner. `private.is_owner()` is not callable through the Data API.
- Options: (a) read `owners` from the frontend (needs a SELECT grant and policy); (b) a small RPC `public.am_i_owner()` that wraps `private.is_owner()`.
- Decision: (b), security invoker, EXECUTE only for `authenticated` (anon gets insufficient_privilege). `AuthService` keeps one signal with five states (initializing, signed-out, owner, not-owner, error); the `/admin` guard waits for the first check; a failed check is "error", never "denied". The state only decides routing: RLS and the RPCs remain the real access control.
- Consequences: an extra RPC to review in R3; token refresh, sign-out in another tab and revoked ownership are handled by re-checking on every auth event. Sign-ups must be disabled on the hosted project (R3).

## 2026-12-19 — supabase-js as the only data client; gitleaks allowlist for publishable keys
- Context: B7 needs to call the public RPCs from Angular. The publishable key ships in the frontend by design, and gitleaks `generic-api-key` flags it.
- Options: (a) `@supabase/supabase-js` (2.120.1) behind one injected client and a thin `BookingApi`; (b) plain `fetch` against the REST/RPC endpoints; (c) allow the whole config file in gitleaks, or disable the rule.
- Decision: (a), reused later for Auth (B8). Gitleaks: `.gitleaks.toml` extends the default rules and allowlists only the pattern `sb_publishable_...` (checked: `sb_secret_`, JWTs and other keys are still reported), plus the git-ignored `.angular/cache/` folder (gitleaks `dir` ignores `.gitignore` and flagged a cache manifest key, a source file path, as an API key). The database error `message` is the stable code (`SLOT_TAKEN`...); `BookingApi` maps it and anything else to `UNKNOWN`.
- Consequences: one more dependency (free, MIT); the allowlist must not grow beyond these two entries without a new decision. The frontend never decides availability: it only renders what the RPCs return.

## 2026-12-19 — Public RPCs are SECURITY DEFINER
- Context: anon must see the catalog and free slots without any access to `services`, `appointments` or `settings`.
- Options: (a) security invoker functions plus narrow grants or views for anon; (b) security definer functions that return only explicit columns.
- Decision: (b). Fixed `search_path = ''`, schema-qualified objects, EXECUTE revoked from `PUBLIC` and granted only to anon/authenticated; the grid lives in `private.grid_slots` (not exposed, not executable by API roles).
- Consequences: the Supabase advisor warns `*_security_definer_function_executable` for these functions; accepted on purpose. Every new public RPC follows the checklist in `BACKLOG.md` and is tested per role.

## 2026-12-19 — R1 technical decisions (after external review)
- Context: external review of B2–B4 (local file `D:\Factory\Turnera-Pro-R1 - Devolución para Claudio.md`, not in the repo). Owner delegated adoption of useful findings.
- Decisions:
  - Cancellation through a `cancel_appointment` RPC (B9) instead of a direct UPDATE grant; reactivation not exposed. The exclusion constraint still protects reactivation integrity (tested).
  - Public catalog through `list_active_services()` (B5); tables stay closed to anon.
  - SQL tests keep running against the single hosted project, rolled back, only with disposable data and consent per run. A separate development database is required before any real customer data (backlog: Proposed).
  - `owners.user_id` stays without a foreign key to `auth.users` for now: adding it requires creating real Auth users in tests, and whether that is possible from SQL on hosted Supabase is unverified. Revisit with the separate development database.
  - `public.rls_auto_enable()`: revoke EXECUTE from anon/authenticated only after checking its owner and effective privileges (including `PUBLIC`), and verify it still enables RLS afterwards.
  - `/health` (STANDARDS) does not apply as written: no own API. Replacement in B11: load the SPA and call one harmless public RPC.
  - GitHub Pages: prefer hash routing (simplest for deep links).
- Consequences: R1-fix (~0.75 h) before B5; revised total estimate 11–14.75 h against the 12 h cap; the owner keeps B10 and accepts going over.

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
