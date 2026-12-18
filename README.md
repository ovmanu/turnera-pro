# Turnera Pro

Lab: appointment booking where customers book themselves from a public page and the owner manages agenda, services and hours. Angular + Supabase. Not a commercial product.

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

## Sync backlog to GitHub issues

```powershell
./scripts/sync-github-issues.ps1 -Repo ovmanu/turnera-pro -ProjectNumber 2          # dry-run
./scripts/sync-github-issues.ps1 -Repo ovmanu/turnera-pro -ProjectNumber 2 -Apply   # create missing issues
```
