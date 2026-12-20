# Turnera Pro

Lab: appointment booking where customers book themselves from a public page and the owner manages agenda, services and hours. Angular + Supabase. Not a commercial product.

**Stage 1 (v1)** is tagged as [`v1.0.0`](https://github.com/ovmanu/turnera-pro/releases/tag/v1.0.0); the live demo below follows stage 2 (see the backlog), so it will differ from the v1 tag.

**Live demo:** https://ovmanu.github.io/turnera-pro/ (portfolio demo with fictitious data; please do not enter real names or phone numbers). The owner panel is at `/#/login`; it needs the owner account, which is not public.

Stack: Angular 22 (standalone, zoneless, signals) on GitHub Pages; Supabase (PostgreSQL with RLS and SQL functions, Auth) as the only backend. Business rules live in the database. Cost: 0 (free plans).

- Scope and decisions: [`docs/PRODUCT.md`](docs/PRODUCT.md), [`docs/DECISIONS.md`](docs/DECISIONS.md)
- Backlog: [`docs/BACKLOG.md`](docs/BACKLOG.md) (source of truth), mirrored as [issues](https://github.com/ovmanu/turnera-pro/issues) and on the [project board](https://github.com/users/ovmanu/projects/2)
- Current state: [`docs/STATUS.md`](docs/STATUS.md)

## Requirements

Node.js `^22.22.3 || ^24.15.0 || >=26` (Angular 22). No global Angular CLI needed: the scripts use the local one.

## Run

```powershell
cd web
npm ci
npm start
```

Opens on http://localhost:4200.

## Verify

```powershell
./scripts/verify.ps1
```

Runs build, tests (Vitest), lint (angular-eslint), `npm audit` and gitleaks (if installed). Or one by one inside `web/`: `npm run build`, `npm test -- --watch=false`, `npm run lint`.

## Deploy

`.github/workflows/ci.yml` runs on every push and pull request: install from the lockfile, production build with `--base-href /turnera-pro/`, tests, lint and Prettier, `npm audit --omit=dev --audit-level=high`, gitleaks (pinned release, checksum verified, working tree and history) and a check of the built artifact (base href, no source maps, no secret-looking values). Any failing or missing step fails the run. Only a push to `main` publishes `web/dist/turnera-pro/browser/` to GitHub Pages (job `deploy`, environment `github-pages`); pull requests never deploy. The app uses hash routes (`/#/`, `/#/login`, `/#/admin`) so reloads work on Pages without a 404 fallback. No secrets are needed: the Supabase URL and the publishable key are public by design and live in `web/src/app/core/supabase-config.ts`.

One-time setup by the owner: GitHub repository Settings > Pages > Source = GitHub Actions, then Enforce HTTPS. Database migrations are never run by the deploy.

## Database tests

`./scripts/test-db.ps1 -Yes` runs the SQL tests in `supabase/tests/` against the hosted project inside rolled-back transactions; it needs the Supabase CLI login and explicit consent (`-Yes`). `scripts/test-concurrency.ps1` writes real rows for a few seconds: do not run it against an active demo without a disposable setup. Neither is part of CI.

## Known limitations

See [`docs/PRODUCT.md`](docs/PRODUCT.md) (accepted limitations): fictitious data only, anyone can book with invented data and occupy slots, the owner logs in from a shared GitHub Pages origin, no leaked-password protection (paid Supabase plan), no idempotent booking retries, one business and one owner.

## Sync backlog to GitHub issues

```powershell
./scripts/sync-github-issues.ps1 -Repo ovmanu/turnera-pro -ProjectNumber 2          # dry-run
./scripts/sync-github-issues.ps1 -Repo ovmanu/turnera-pro -ProjectNumber 2 -Apply   # create missing issues
```
