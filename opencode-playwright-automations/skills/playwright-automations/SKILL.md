---
name: Playwright Automations
description: Config-driven Playwright automation for any web project — full-page screenshots with an HTML gallery, per-section session videos (.webm walkthroughs), and API CRUD smoke tests (login → create/list/update/delete → logout, JSON+Markdown reports). Use when the user asks to screenshot/record/walk through/test a web app with Playwright scripts, capture every page, or run CRUD/API checks. Ships CJS and ESM templates plus optional Laravel helpers. Boundary: for interactive browser debugging via Chrome DevTools MCP (snapshots, network, performance), use the chrome-devtools skill instead — this skill is script-based Playwright automation.
---

# Playwright Automations

Reusable, project-agnostic Playwright scripts driven by `playwright.config.json`
+ environment variables. No project data, routes, or credentials are baked in —
discover them from the target project every time.

Paths below are relative to this skill's directory. Bundled templates live in
`assets/templates/{cjs,esm,laravel}/`; the worked Roar Energy example is
`assets/templates/routes.example.json`.

## Workflow

### 1. Detect the target project

- Read `package.json` (if present): framework, dev-server command, and
  `"type": "module"` (selects ESM templates; absent → CJS — see
  `references/module-systems.md`).
- Check for an existing Playwright setup (`playwright.config.*`, `e2e/`,
  `scripts/*playwright*`) — reuse its conventions instead of duplicating.
- Note how the app is served (port/base URL, `php artisan serve`, `npm run dev`, …).
- On Android, also read `references/android-runtime.md` before installing anything.

### 2. Discover routes, auth, and API from source (never guess)

Follow `references/discovery.md`. In short: read the framework's route table
(Laravel `routes/*.php`, Next app-router `app/**/page.*`, React Router/Vue
Router route definitions, Django `urls.py`, …), the login/register pages and
their roles, and any API route files (`/api/v1/...`). Dynamic detail pages
(products, orders) become `discoverFrom` + `linkSelector` entries — see
`references/config-schema.md`.

If discovery is ambiguous (multiple navs, auth variants), show the route list
you found and confirm before running.

### 3. Scaffold templates into the target project

Preferred: the bundled plugin's `playwright_automations_scaffold` tool
(`targetDir`, `variant: "cjs"|"esm"`), or the bundle auto-setup scripts
(`setup.sh` / `setup.ps1`, including `--dry-run`, `--scope`, `--variant`,
and `--create-env`). Manual equivalent:

```sh
# CJS projects
cp -R <skill-dir>/assets/templates/cjs/*  <project>/e2e/
# ESM projects ("type": "module")
cp -R <skill-dir>/assets/templates/esm/*  <project>/e2e/
cp <skill-dir>/assets/templates/playwright.config.example.json <project>/e2e/playwright.config.json
cp <skill-dir>/assets/templates/.env.example <project>/.env.example
```

Create `playwright.config.json` from the example + your discovery:
groups (`public`, `admin`, `user`, …), per-group `auth`, routes, and the
optional `api` section. Secrets go **only** in env vars / `.env` (see
`.env.example`) — templates intentionally ship no credential defaults.

Laravel targets: optionally copy `assets/templates/laravel/*.php` to
`scripts/` and run the preflight (`references/laravel-helpers.md`).

### 4. Install dependencies and health-check

```sh
npm i -D playwright        # or playwright-core + PW_EXECUTABLE_PATH (Android/CI)
npx playwright install chromium   # skip when using a system Chromium
```

The scripts wait for `BASE_URL` with retries before launching
(`health.retries/retryMs`). If the dev server isn't running, start it first
or set `BASE_URL` to the running instance. Never point mutating API tests at
production.

### 5. Run the mode(s) the user asked for

```sh
# Screenshots (+ gallery.html). PW_RECORD_VIDEO=1 also records session videos.
BASE_URL=http://localhost:3000 node e2e/screenshots.cjs

# One .webm walkthrough per group
BASE_URL=http://localhost:3000 node e2e/videos.cjs

# API CRUD smoke test. Read-only by default (login + GET checks);
# mutating mode requires explicit opt-in:
PW_ALLOW_MUTATION=1 ADMIN_EMAIL=... ADMIN_PASSWORD=... node e2e/api-crud.cjs
```

`--config=<path>` (or `$PW_CONFIG`) overrides config discovery
(`./playwright.config.json` → `./e2e/playwright.config.json` → `./playwright/…`).
Auth groups read credentials from the env vars named in their `auth` block
(`emailEnv`/`passwordEnv`); a group without credentials logs a clear warning
and continues anonymously. User-login failure falls back to auto-register when
`autoRegister` is not `false`.

### 6. Verify and report

- Confirm counts: per-group ok/failed in the console summary; exit code is
  non-zero when anything failed.
- Screenshots: open `<outputDir>/gallery.html`; videos:
  `<outputDir>/videos/<group>-session.webm`; API: the JSON+Markdown reports
  (`api.reportDir`, default `test-results/logs/`).
- Report per-route/per-test failures with the underlying error (redirect to
  login usually means missing/expired credentials or a wrong `successUrlContains`).
- Append `assets/templates/.gitignore.example` to the project's `.gitignore`
  (outputs, `.env`, `*.webm` are regenerated artifacts — never commit them).

## Safety rules

- **No default credentials.** If a needed env var is unset, stop and ask —
  never invent or reuse example passwords.
- **API CRUD is read-only unless explicitly opted in** (`PW_ALLOW_MUTATION=1` /
  `--allow-mutation` / `api.allowMutation`). Fixtures use `{{ts}}`/`{{rand}}`
  uniqueness and are cleaned up with DELETE when `cleanup` is not `false`.
- **Never run mutating mode against production**; confirm the target `BASE_URL`
  with the user when it isn't localhost/a dev URL.
- Test users created by auto-register or the Laravel helper are test data —
  tell the user they exist and how to remove them.

## References

- `references/discovery.md` — finding routes/auth/API in each framework
- `references/config-schema.md` — every `playwright.config.json` field
- `references/auth-and-selectors.md` — login flows, selector strategy, roles
- `references/api-crud.md` — API section semantics, templating, reports
- `references/laravel-helpers.md` — optional PHP preflight/seed helpers
- `references/module-systems.md` — CJS vs ESM template differences
- `references/android-runtime.md` — on-device execution (noexec, Chromium, paths)
