# opencode-playwright-automations

**Version 1.0.0 · MIT · OpenCode plugin + skill bundle for config-driven Playwright automation**

`opencode-playwright-automations` turns any web project into a repeatable Playwright target without baking project-specific routes, roles, URLs, or credentials into scripts. It provides:

- **Screenshots** — full-page captures grouped by audience/role, with an HTML gallery.
- **Session videos** — one `.webm` walkthrough per configured group.
- **API CRUD smoke tests** — login, create/list/update/delete, logout, and post-logout authorization checks with JSON and Markdown reports.
- **CJS and ESM template variants** over one shared core.
- **Optional Laravel helpers** for database preflight checks and test-user seeding.
- **OpenCode skill** instructions that teach the agent to discover routes/auth/API from each target project instead of guessing.

The original Roar Energy Solutions automation scripts were generalized into this bundle. Their route tables remain only as a worked example in `skills/playwright-automations/assets/templates/routes.example.json`; no live project data or credential defaults ship in the templates.

---

## Table of contents

1. [Quick start](#quick-start)
2. [What you get](#what-you-get)
3. [Requirements](#requirements)
4. [Installation options](#installation-options)
   - [Auto-setup scripts](#option-1-auto-setup-scripts-recommended)
   - [Global skill only](#option-2-global-skill-only)
   - [Plugin registration](#option-3-register-the-bundled-plugin)
   - [Project-local installation](#option-4-project-local-skill--plugin)
   - [Manual/the agent scaffold tool](#option-5-manual-installation-or-the-agents-scaffold-tool)
5. [First run in a target project](#first-run-in-a-target-project)
6. [Running the three modes](#running-the-three-modes)
7. [Outputs](#outputs)
8. [Configuration reference](#configuration-reference)
9. [Environment variables](#environment-variables)
10. [Authentication model](#authentication-model)
11. [Generated gallery](#generated-gallery)
12. [API CRUD details and safety](#api-crud-details-and-safety)
13. [Laravel helpers](#laravel-helpers)
14. [CJS vs ESM](#cjs-vs-esm)
15. [Android / OpenCode on-device notes](#android--opencode-on-device-notes)
16. [Discovery checklist](#discovery-checklist)
17. [Troubleshooting](#troubleshooting)
18. [Security and operational safety](#security-and-operational-safety)
19. [Bundle layout](#bundle-layout)
20. [Verification performed upstream](#verification-performed-upstream)
21. [Updating the bundle](#updating-the-bundle)
22. [Publishing / sharing](#publishing--sharing)
23. [License and provenance](#license-and-provenance)

---

## Quick start

### 1. Get the bundle

Download the GitHub release zip, clone the repository, or copy this folder:

```text
opencode-playwright-automations-1.0.0.zip
```

Extract it so the bundle root contains `package.json`, `src/index.js`, `skills/`, `setup.sh`, and `setup.ps1`.

### 2. Run auto-setup

**macOS / Linux / Android shell:**

```bash
cd opencode-playwright-automations
sh setup.sh --scope global
```

**Windows PowerShell (desktop):**

```powershell
cd .\opencode-playwright-automations
powershell -ExecutionPolicy Bypass -File .\setup.ps1 -Scope Global
```

This installs the skill globally, copies the plugin bundle to the OpenCode plugins hub, registers the plugin in strict JSON global config, runs syntax checks, and reloads OpenCode when the CLI is available. Existing installation trees are preserved unless `--force` is passed.

### 3. Scaffold one project

Auto-setup can also scaffold a target project in the same step:

```bash
sh setup.sh --scope project --project-dir /path/to/app --create-env
```

PowerShell:

```powershell
.\setup.ps1 -Scope Project -ProjectDir C:\path\to\app -CreateEnv
```

Or scaffold later with only the global skill installed:

```bash
sh setup.sh --scope global --scaffold --project-dir /path/to/app
```

### 4. Configure and run

Edit the generated `e2e/playwright.config.json` from source discovery, put secrets in the project root `.env`, start the app, then:

```bash
# CJS example after loading .env into the shell:
set -a; . ./.env; set +a
BASE_URL=http://localhost:3000 node e2e/screenshots.cjs
BASE_URL=http://localhost:3000 node e2e/videos.cjs
node e2e/api-crud.cjs
```

For ESM projects, replace `.cjs` with `.mjs`; on Android, preload the supplied platform shim as documented below.

> **Safety:** API CRUD mode is read-only by default. Mutating requests require explicit opt-in (`PW_ALLOW_MUTATION=1`, `--allow-mutation`, or `api.allowMutation: true`) and must never target production.

---

## What you get

### Skill: `playwright-automations`

An OpenCode skill at `skills/playwright-automations/SKILL.md` with deep references for:

- project/version/module detection;
- route, auth, role, and API discovery;
- config schema;
- auth selector fallbacks;
- API CRUD semantics;
- Laravel helpers;
- Android/Bionic runtime constraints.

The skill is intentionally boundary-aware: use it for script-based Playwright automation. For interactive browser inspection/debugging through Chrome DevTools MCP, OpenCode’s Chrome DevTools skill remains the right tool.

### Plugin server part

`src/index.js` is a plain ESM OpenCode plugin (no build step). When registered, it:

1. loads and strips the frontmatter from the bundled `SKILL.md`;
2. registers the skill ID `playwright-automations`;
3. registers the `playwright_automations.scaffold` tool.

The scaffold tool copies either the CJS or ESM template tree into a target directory, refuses overwrites unless `overwrite: true`, and prints next-step instructions.

### Templates

For each module variant:

```text
screenshots.{cjs,mjs}   full-page screenshots + gallery
videos.{cjs,mjs}        one recorded session per group
api-crud.{cjs,mjs}      browserless API CRUD smoke test
lib/core.{cjs,mjs}      shared config/auth/browser/reporting core
```

The ESM tree also includes `spoof-platform.mjs`, an Android preload shim.

### Shared core capabilities

`lib/core.*` provides:

- strict JSON config loading and normalization;
- server health-check ping/retry logic;
- browser launch options for desktop and Android-safe flags;
- smooth scroll-to-bottom with an iteration cap;
- network-idle waiting;
- selector-fallback login and registration;
- dynamic route expansion from listing pages;
- group walking in anonymous/authenticated browser contexts;
- screenshot capture;
- per-group video finalization/renaming;
- a single shared HTML gallery builder;
- JSON + Markdown report writer for API tests.

---

## Requirements

| Requirement | Minimum / notes |
|---|---|
| OpenCode | V2 plugin/skill APIs. The plugin defensively falls back if `@opencode/plugin` is unavailable in a bare checkout. |
| Node.js | **>= 18** for `fetch`, templates, and setup. Node 20+ LTS recommended. |
| npm | Required only when installing the Playwright driver/browser. Auto-setup can skip deps with `--skip-deps`. |
| Browser | Desktop: Playwright Chromium (`npx playwright install chromium`) or a system Chromium via `PW_EXECUTABLE_PATH`/`CHROME_PATH`. Android: system Chromium/`playwright-core`; downloaded glibc Chromium does not run on Bionic. |
| Target app | Must be running and reachable at `BASE_URL` for browser modes. API mode needs only the API origin. |
| PHP (optional) | Required only for Laravel helper templates. |

Auto-setup checks Node, validates JavaScript syntax, parses example JSON, and warns instead of inventing credentials when prerequisites are absent.

---

## Installation options

### Option 1: Auto-setup scripts (recommended)

Use these for repeatable installs on desktop, CI-like shells, and Android/OpenCode. They align with the existing `install-plugin.sh` but add scope selection, dry-run, variant detection, scaffolding, driver installation, JSON-safe registration, health checks, and reload handling.

#### POSIX / macOS / Linux / Android: `setup.sh`

Preview first:

```bash
sh setup.sh --scope global --dry-run
```

Install globally:

```bash
sh setup.sh --scope global
```

Scaffold a project and create a blank `.env` (existing `.env` is never overwritten):

```bash
sh setup.sh \
  --scope project \
  --project-dir /path/to/app \
  --target-dir /path/to/app/e2e \
  --create-env
```

Useful flags:

| Flag | Effect |
|---|---|
| `--scope global\|project` | Global OpenCode config vs project `.opencode/` |
| `--project-dir DIR` | Target project root |
| `--target-dir DIR` | Template destination (default `<project>/e2e`) |
| `--config-dir DIR` | Override OpenCode config directory |
| `--scaffold` / `--no-scaffold` | Force/disable template scaffolding |
| `--variant auto\|cjs\|esm` | Select template tree; `auto` reads target `package.json` |
| `--register-plugin` / `--no-register-plugin` / `--skill-only` | Control plugin part installation |
| `--install-deps` / `--skip-deps` | Install Playwright driver/browser |
| `--browser auto\|install\|system\|skip` | Browser installation strategy |
| `--runtime auto\|desktop\|android` | Runtime profile |
| `--create-env` | Create blank project `.env` from `.env.example` |
| `--base-url URL` | Optional HTTP health check after setup |
| `--force` | Replace installed/scaffolded trees (scalar config/example files also replaced) |
| `--dry-run` | Print planned actions, change nothing |
| `--no-reload` | Skip `opencode reload` |
| `-h`, `--help` | Help |

Notes:

- Global scope installs the skill to `<config>/skills/playwright-automations` and the bundle to `<config>/plugins-hub/playwright-automations-plugin`.
- Project scope installs under `<project>/.opencode/skills/` and `<project>/.opencode/plugins/`, relying on OpenCode auto-discovery.
- Strict `opencode.json` is updated with a timestamped `.bak.autosetup.*` backup. `opencode.jsonc` is intentionally not rewritten; the script prints the exact snippet to add.
- Driver installs respect existing project `package.json`; a minimal one is created in the dependency root if needed.
- Android defaults to `playwright-core` in a writable driver directory and expects system Chromium through `PW_EXECUTABLE_PATH` or `CHROME_PATH`.

#### Windows PowerShell: `setup.ps1`

Preview:

```powershell
powershell -ExecutionPolicy Bypass -File .\setup.ps1 -Scope Global -DryRun
```

Global install:

```powershell
powershell -ExecutionPolicy Bypass -File .\setup.ps1 -Scope Global
```

Project scaffold:

```powershell
powershell -ExecutionPolicy Bypass -File .\setup.ps1 `
  -Scope Project `
  -ProjectDir C:\path\to\app `
  -CreateEnv
```

Equivalent switches include `-Scope`, `-ProjectDir`, `-TargetDir`, `-ConfigDir`, `-Variant Auto|Cjs|Esm`, `-Browser Auto|Install|System|Skip`, `-Scaffold`, `-NoScaffold`, `-RegisterPlugin`, `-NoRegisterPlugin`, `-SkillOnly`, `-InstallDeps`, `-SkipDeps`, `-CreateEnv`, `-Force`, `-DryRun`, `-NoReload`, and `-BaseUrl`.

### Option 2: Global skill only

Use the device-oriented legacy installer:

```bash
./install-plugin.sh
opencode reload
```

This copies the bundle to `~/.config/opencode/plugins-hub/playwright-automations-plugin` and the skill to `~/.config/opencode/skills/playwright-automations`, making the skill available in every project even if the plugin part is not registered.

### Option 3: Register the bundled plugin

Add the extracted bundle directory to `plugins` in global or project `opencode.json(c)`:

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "plugins": ["/absolute/path/to/opencode-playwright-automations"]
}
```

One entry loads the skill registration and scaffold tool. No TypeScript build, npm install, Docker container, or MCP server is required for the plugin part itself.

If OpenCode cannot resolve `@opencode/plugin` from a bare folder, the plugin code catches the import failure and falls back to plain registration values so `setup()` remains functional in local tooling/tests.

### Option 4: Project-local skill + plugin

For a team/project-specific copy, use auto-setup project scope:

```bash
sh setup.sh --scope project --project-dir /path/to/app --scaffold
```

Result:

```text
<project>/.opencode/skills/playwright-automations/
<project>/.opencode/plugins/opencode-playwright-automations/
<project>/e2e/
```

Project sources have higher precedence than global sources in OpenCode, so a same-ID project skill overrides the global one. Avoid accidental duplicate IDs unless intentionally overriding.

### Option 5: Manual installation or the agent scaffold tool

Manual CJS scaffold:

```bash
cp -R skills/playwright-automations/assets/templates/cjs/* <project>/e2e/
cp skills/playwright-automations/assets/templates/playwright.config.example.json \
   <project>/e2e/playwright.config.json
cp skills/playwright-automations/assets/templates/.env.example <project>/.env.example
```

Manual ESM scaffold:

```bash
cp -R skills/playwright-automations/assets/templates/esm/* <project>/e2e/
```

Inside OpenCode, the plugin tool is equivalent and safer:

```text
playwright_automations_scaffold(
  targetDir: "/path/to/project/e2e",
  variant: "cjs" | "esm",
  overwrite: false
)
```

The tool refuses to overwrite existing files by default and tells the agent/operator to create config and env next.

---

## First run in a target project

### 1. Detect the stack

Read the target’s `package.json` if present:

- `"type": "module"` → ESM templates.
- absent or `"type": "commonjs"` → CJS templates.
- no `package.json` → CJS is the safe standalone default.

Also record the dev-server command/base URL and check for an existing Playwright setup so conventions are reused rather than duplicated.

### 2. Discover — never guess routes/auth/API

Use source as the primary truth:

| Stack | Routes | Auth/roles | API |
|---|---|---|---|
| Laravel | `routes/web.php`, route groups/prefixes | `routes/auth.php`, guards, admin prefixes | `routes/api.php`, service-provider prefix |
| Next.js app router | `app/**/page.*` | auth segments, middleware | `app/api/**/route.*`, env API URLs |
| React/Vite SPA | router route objects | login/route-guard components | API clients, `VITE_*` env |
| Vue/Nuxt | `pages/**`, router config | auth middleware/pages | server API routes/fetch bases |
| Django | `urls.py` includes | auth/allauth paths | DRF routers |
| Static/unknown | sitemap, nav/templates, crawl from `/` | follow sign-in links | inspect network/source |

Extract for each group:

1. stable ordered route `name` values (e.g. `01-home`, `21-admin-dashboard`);
2. labels;
3. login/register paths and post-login landing checks;
4. roles that need protected captures;
5. `captureBeforeLogin` pages;
6. dynamic listing/detail relationships;
7. API base path, token field, resources, payloads, logout/check paths.

### 3. Create config

Copy `playwright.config.example.json` to `playwright.config.json` in the search locations supported by the templates:

1. `--config=<path>`;
2. `$PW_CONFIG`;
3. `./playwright.config.json`;
4. `./e2e/playwright.config.json`;
5. `./playwright/playwright.config.json`.

`outputDir` is resolved relative to the config file’s directory.

### 4. Create `.env`

Copy `.env.example`, replace placeholders, and keep the real `.env` out of git. Templates intentionally contain **no credential defaults**. Export values into the shell or use your project’s env loader; Node templates read `process.env` directly and do not parse `.env` themselves.

### 5. Install driver/browser

Desktop packaged Playwright:

```bash
npm i -D playwright
npx playwright install chromium
```

System Chromium / Android driver-only pattern:

```bash
PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm i playwright-core
ln -s playwright-core node_modules/playwright
PW_EXECUTABLE_PATH=/path/to/chromium node e2e/screenshots.cjs
```

Auto-setup handles the common desktop and Android cases, but inspect its printed `NODE_PATH` guidance on Android/shared-storage systems.

### 6. Health-check and run

The browser scripts ping `BASE_URL` with configurable retries before launching. Start the dev server first, or set `BASE_URL` to the already-running instance.

---

## Running the three modes

### Screenshots

```bash
BASE_URL=http://localhost:3000 node e2e/screenshots.cjs
# ESM:
node e2e/screenshots.mjs
```

Behavior:

- walks groups in config order;
- captures `captureBeforeLogin` routes anonymously;
- logs in per authenticated group;
- falls back to registration only when login fails and `autoRegister` is not `false`;
- expands dynamic detail routes from listing pages;
- scrolls to trigger lazy content;
- writes full-page JPEG/PNG files under `<outputDir>/<group>/`;
- writes `<outputDir>/gallery.html`;
- exits non-zero if any route fails.

Optional screenshot-mode recording:

```bash
PW_RECORD_VIDEO=1 node e2e/screenshots.cjs
```

or set `video.enabled: true` / group `video: true`.

### Videos

```bash
BASE_URL=http://localhost:3000 node e2e/videos.cjs
# ESM:
node e2e/videos.mjs
```

Behavior:

- records one browser context/session per group;
- logs in per group;
- visits/scrolls every route;
- finalizes raw Playwright `page@*.webm` files as `<outputDir>/videos/<group>-session.webm` by default;
- honors `videoFileNames` overrides;
- exits non-zero if any visited route fails.

Set a group’s `"video": false` to skip recording for that group in videos mode.

### API CRUD

```bash
node e2e/api-crud.cjs
# ESM:
node e2e/api-crud.mjs
```

Default read-only flow:

1. optional token login;
2. safe GET/list checks;
3. optional configured checks;
4. optional logout and post-logout 401/403 verification;
5. JSON + Markdown reports.

Mutating flow requires explicit opt-in:

```bash
PW_ALLOW_MUTATION=1 ADMIN_EMAIL=... ADMIN_PASSWORD=... node e2e/api-crud.cjs
# equivalent:
node e2e/api-crud.cjs --allow-mutation
```

With mutation enabled, each resource runs create → list → update → delete/cleanup. Missing login token aborts after writing the report. No browser is required; Node >= 18 `fetch` is used.

---

## Outputs

With the example config (`outputDir: "screenshots"` relative to the config directory), typical outputs are:

```text
screenshots/
├── gallery.html
├── public/
│   ├── 01-home.jpg
│   ├── 02-about.jpg
│   └── 04-product-detail-1.jpg
├── admin/
│   ├── 00-admin-login.jpg
│   └── 21-admin-dashboard.jpg
├── user/
│   └── u2-account-dashboard.jpg
└── videos/
    ├── public-session.webm
    ├── admin-session.webm
    └── user-session.webm
```

API reports default to:

```text
test-results/logs/api-crud-test.json
test-results/logs/api-crud-test.md
```

All generated images, videos, reports, playwright reports, and `.env` files are artifacts. Do not commit them. Append `assets/templates/.gitignore.example` rules to the target project (auto-setup does this safely).

---

## Configuration reference

Canonical file: `skills/playwright-automations/assets/templates/playwright.config.example.json`  
Worked example: `skills/playwright-automations/assets/templates/routes.example.json`  
Deep schema: `skills/playwright-automations/references/config-schema.md`

### Top-level fields

| Field | Default | Purpose |
|---|---|---|
| `projectName` | `Playwright Captures` | Gallery/report title |
| `baseUrl` | `http://localhost:3000` | App origin; `BASE_URL` env overrides |
| `outputDir` | `screenshots` | Capture root relative to config dir |
| `viewport` | `{1440,900}` | Browser viewport |
| `deviceScaleFactor` | `1` | Screenshot density |
| `fullPage` | `true` | Full-page screenshots |
| `imageType` | `jpeg` | `jpeg` or `png` |
| `imageQuality` | `92` | JPEG quality |
| `pageDelayMs` | `600` | Settle delay after load/scroll |
| `scrollPauseMs` | `120` | Delay between scroll steps |
| `navTimeoutMs` | `60000` | Navigation timeout |
| `waitUntil` | `load` | `load` or `networkidle` |
| `health` | `{retries:10,retryMs:3000,timeoutMs:5000}` | Preflight ping loop |
| `video.enabled` | `false` | Screenshots-mode recording |
| `video.size` | viewport | Recording size |
| `videoFileNames` | `{}` | Per-group `.webm` names |

### Groups and routes

```jsonc
"groups": {
  "admin": {
    "auth": { },
    "video": true,
    "routes": [
      { "path": "/admin/login", "name": "00-admin-login", "label": "Admin Login", "captureBeforeLogin": true },
      { "path": "/admin/dashboard", "name": "21-admin-dashboard", "label": "Admin Dashboard" },
      {
        "name": "04-product-detail",
        "label": "Product Detail",
        "discoverFrom": "/products",
        "linkSelector": "a[href*=\"/products/\"]",
        "limit": 1
      }
    ]
  }
}
```

Route fields:

- `path` — literal route path;
- `name` — stable output filename stem and gallery ordering key;
- `label` — human/gallery/report label;
- `captureBeforeLogin` — capture anonymously before group login;
- `discoverFrom` + `linkSelector` + optional `limit` — harvest concrete detail URLs from a listing page at runtime.

Groups are ordered maps. Each group maps to one subdirectory, one gallery section, and one browser context/session.

### Auth block

```jsonc
"auth": {
  "loginPath": "/login",
  "registerPath": "/register",
  "successUrlContains": "/account",
  "emailEnv": "USER_EMAIL",
  "passwordEnv": "USER_PASSWORD",
  "nameEnv": "USER_NAME",
  "testUserName": "Test Customer",
  "autoRegister": true,
  "registerFields": { "name": true }
}
```

Important semantics:

- `emailEnv` and `passwordEnv` name **environment variables**, never literal passwords.
- `successUrlContains` verifies the post-login URL. Omit it to accept any departure from the login page.
- `autoRegister` defaults to enabled for ordinary user groups; set `false` for admin, SSO, closed-registration, or production-like targets.
- Missing credentials produce a warning and a failed `__login` result, then the group continues anonymously. This prevents one unconfigured role from blocking all other groups, but protected pages will usually redirect/fail.
- Registration fallback assumes conventional fields. Set `registerFields.name: false` when no name field exists, and extend selector arrays project-locally for unusual forms.

### API section

```jsonc
"api": {
  "title": "Admin API CRUD Test",
  "basePath": "/api/v1",
  "allowMutation": false,
  "reportDir": "test-results/logs",
  "login": {
    "path": "/login",
    "emailEnv": "ADMIN_EMAIL",
    "passwordEnv": "ADMIN_PASSWORD",
    "tokenField": "token",
    "extra": { "intent": "admin" }
  },
  "logoutPath": "/logout",
  "checkAfterLogoutPath": "/admin/dashboard",
  "checks": [
    { "name": "GET dashboard", "path": "/admin/dashboard", "expectStatus": [200] }
  ],
  "resources": [
    {
      "name": "categories",
      "path": "/admin/categories",
      "expectListArray": true,
      "idPath": "category.id",
      "payload": { "name": "Test Cat {{ts}}", "slug": "test-cat-{{ts}}" },
      "updatePayload": { "name": "Updated Cat {{ts}}" },
      "updateMethod": "PUT",
      "cleanup": true
    }
  ]
}
```

See [API CRUD details](#api-crud-details-and-safety) below.

---

## Environment variables

| Variable | Used by | Notes |
|---|---|---|
| `BASE_URL` | all modes | Overrides config `baseUrl`; trailing slash normalized |
| `PW_CONFIG` | all modes | Explicit config path if `--config` is not supplied |
| `PW_RECORD_VIDEO=1` | screenshots | Forces session recording |
| `PW_ALLOW_MUTATION=1` | API CRUD | Enables mutating requests (dev/staging only) |
| `PW_EXECUTABLE_PATH` | browser modes | Explicit Chromium executable |
| `CHROME_PATH` | browser modes | Fallback Chromium executable |
| `NODE_PATH` | Android/shared driver installs | Points Node at a `playwright-core` driver install when project `node_modules` cannot host it |
| `<group emailEnv>` | screenshots/videos | Username or email depending on the app form; default `PW_EMAIL` |
| `<group passwordEnv>` | screenshots/videos | Password env var named in config; default `PW_PASSWORD` |
| `<group nameEnv>` | registration fallback | Display name; default `PW_USER_NAME` |
| `ADMIN_EMAIL` / `ADMIN_PASSWORD` | example API login defaults | Only defaults when config omits `api.login.*Env`; rename freely |
| `USER_EMAIL` / `USER_PASSWORD` / `USER_NAME` | example user group | Must match config env names |

Templates do not load `.env` automatically. Load/export it in your shell or project tooling before running.

---

## Authentication model

### Browser groups

For each configured group, the shared walker:

1. captures `captureBeforeLogin` routes anonymously;
2. resolves credentials from named env vars;
3. opens the login page, fills fields, submits, and verifies success;
4. if login fails and auto-register is allowed, visits `registerPath`, submits a test account, and retries login once;
5. captures remaining routes in that group’s browser context.

Each group gets a separate browser context, so sessions do not leak across roles. Within a group, cookies/session state persist for all remaining routes.

### Selector fallbacks

The templates try visible fields in order, waiting briefly for each candidate. Current fallbacks include:

- **Email/username:** `#email`, `input[name="email"]`, `input[type="email"]`, `input[name="username"]`
- **Password:** `#password`, `input[name="password"]`, `input[type="password"]`
- **Name:** `#name`, `input[name="name"]`, `input[autocomplete="name"]`
- **Confirmation:** `#password_confirmation`, `input[name="password_confirmation"]`, `input[name="confirmPassword"]`, `input[name="passwordConfirm"]`
- **Submit:** submit inputs/buttons, non-button form buttons, text matches for “Sign in” / “Log in” / “Login”, then Enter

For new customization, prefer semantic locators in a project-local copy:

```js
page.getByLabel('Email')
page.getByRole('button', { name: 'Sign in' })
page.locator('[data-testid="password"]')
```

CAPTCHA, SSO, and OAuth flows are out of scope for the shipped scripted login. Use a manually exported authenticated `storageState` in a project-local adaptation when required; the stock templates do not load `storageState` automatically.

### API token auth

API mode posts the configured login payload, extracts the token using `tokenField` as a dot path, and sends `Authorization: Bearer <token>` onward. Cookie/session APIs require a project-local `apiCall` adaptation.

---

## Generated gallery

Screenshots mode writes `<outputDir>/gallery.html` with:

- project title and generation time;
- total/captured/failed counts;
- one section per group;
- lazy-loaded thumbnails;
- click-to-open lightbox behavior;
- failed-route cards with errors;
- relative image paths, so the gallery works when the output folder is moved together.

The gallery is generated output. It is useful for visual QA and stakeholder review but should not be committed unless your project explicitly versions captures.

---

## API CRUD details and safety

### Safety model

Mutating calls run only if at least one opt-in is present:

- `PW_ALLOW_MUTATION=1`;
- `--allow-mutation`;
- `"allowMutation": true`.

Without opt-in, the runner performs login and read/list checks only and prints its mode at startup. Even with opt-in:

- use dev/staging disposable data;
- never target production;
- fixtures use `{{ts}}`, `{{rand}}`, and `{{iso}}` uniqueness placeholders;
- cleanup DELETEs run unless `cleanup: false`;
- be cautious with `idFromListFirst`, because cleanup could delete a pre-existing record if creation returns no ID.

### Resource fields

- `name`, `path`: effective request path is `baseUrl + basePath + path`.
- `payload` / `updatePayload`: JSON bodies; strings support template placeholders.
- `updateMethod`: defaults to `PUT`; use `PATCH` where required.
- `expectListArray`: requires an array response or `data` array.
- `idPath`: dot path for created ID. Defaults progressively try `id`, `data.id`, and singular-resource paths.
- `idFromListFirst`: fall back to first listed record ID.
- `cleanup`: delete created/identified record after update checks.

### Reports

Reports contain per-test name/status/HTTP code/duration/timestamp/details, totals, pass rate, and a summary. Non-zero exit occurs when any test fails. Quote the startup mutation mode and report summary when communicating results.

---

## Laravel helpers

Optional templates live in `assets/templates/laravel/`:

| Helper | Purpose |
|---|---|
| `db-check.php` | Reports table counts, seeded admin/settings presence, writable storage/cache, `.env`, and `APP_KEY`; missing items are reported inline. Override tables with `DB_CHECK_TABLES`; admin role with `DB_CHECK_ADMIN_ROLE`. |
| `create-test-user.php` | Idempotently creates/verifies a test customer. Env: `TEST_USER_EMAIL`, `TEST_USER_PASSWORD`, `TEST_USER_NAME`, `TEST_USER_ROLE`. Only sets `role` when the column exists. |

Copy them one level below the Laravel project root (e.g. `scripts/`), because they bootstrap via `../bootstrap/app.php`:

```bash
cp assets/templates/laravel/db-check.php scripts/db-check.php
cp assets/templates/laravel/create-test-user.php scripts/create-test-user.php
php scripts/db-check.php
TEST_USER_EMAIL=customer@example.com TEST_USER_PASSWORD=... php scripts/create-test-user.php
```

Defaults in the helper (`testuser@example.com` / `testpass123`) are local-development conveniences only. Always override passwords outside throwaway databases, and tell users which test accounts were created and how to remove them.

---

## CJS vs ESM

The variants are behaviorally parallel; only module syntax differs.

| Target | Choose | Reason |
|---|---|---|
| `package.json` has no `type` or `"type": "commonjs"` | `cjs/` | `.cjs` pins CommonJS even inside mixed projects. |
| `"type": "module"` | `esm/` | `.mjs` guarantees ESM semantics. |
| No `package.json` | `cjs/` default | Simplest copy-paste `node script.cjs` behavior. |

Differences are limited to `require`→`import`, `module.exports`→`export`, a `__dirname` shim in ESM core, and the Android ESM preload requirement. When patching the bundle templates, apply the same change to both variants. When patching a copied project template, keep that change project-local.

---

## Android / OpenCode on-device notes

Android/Bionic differs enough that desktop Playwright defaults can fail. The bundle handles the known cases:

### Use system Chromium + driver-only package

Playwright-downloaded Chromium is a glibc build and generally cannot run on Bionic. Use:

```bash
pkg install chromium   # or the environment CHROME_PATH wrapper
PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm install playwright-core
```

Expose the driver as `playwright` in the project or use `NODE_PATH` to a writable driver directory. Templates pass `--no-sandbox`, `--disable-setuid-sandbox`, and `--disable-dev-shm-usage`, and honor `PW_EXECUTABLE_PATH`/`CHROME_PATH`.

### `Unsupported platform: android`

`playwright-core` computes registry/cache paths at import and throws on `process.platform === 'android'`.

- **CJS:** entrypoints/core spoof platform to `linux` before `require('playwright')`; no-op on desktop.
- **ESM:** imports hoist, so preload the shipped shim:

```bash
node --import ./e2e/spoof-platform.mjs e2e/screenshots.mjs
node --import ./e2e/spoof-platform.mjs e2e/videos.mjs
node --import ./e2e/spoof-platform.mjs e2e/api-crud.mjs
```

### Shared storage and npm

`/sdcard` is commonly `noexec` and may reject symlinks/bin links during npm installs. Prefer:

- source under shared storage;
- driver/node_modules under `$PREFIX/tmp` or another writable exec-capable runtime path;
- `NODE_PATH=<driver>/node_modules` when templates live elsewhere;
- interpreter invocation (`node script.cjs`) rather than direct script execution.

Auto-setup’s Android profile follows this pattern.

### Ports and resources

- Bind dev servers to `127.0.0.1`; avoid OpenCode-reserved ports documented in the skill reference.
- Videos are the largest artifacts. Record only groups you need and prune `screenshots/videos/` under storage pressure.
- If Chromium launch fails, check `PW_EXECUTABLE_PATH`, the `CHROME_PATH` wrapper, missing libraries, and stderr/logcat output.

---

## Discovery checklist

Before first run, confirm:

- [ ] App URL/dev-server command and port are known.
- [ ] Main route table or sitemap/nav has been read.
- [ ] Public, authenticated, and admin/client/driver roles are identified.
- [ ] Login and register paths/forms match selector fallbacks or project-local adaptations.
- [ ] Post-login success URL substring is correct.
- [ ] Dynamic detail pages use `discoverFrom` + `linkSelector`, not invented IDs/slugs.
- [ ] API base path/token/resources/payloads come from source/docs/tests.
- [ ] Secrets exist only in gitignored `.env` or shell env.
- [ ] Mutating API mode, if needed, points at disposable dev data only.
- [ ] Output `.gitignore` rules are present.

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `No playwright.config.json found` | Wrong cwd/config location | Run from project root, use `--config=...`, or set `PW_CONFIG`. |
| Server health check never passes | App not started or wrong `BASE_URL`/port | Start dev server; verify with curl/browser; increase `health.retries/retryMs`. |
| Auth group warns about missing credentials | Named env vars unset/not exported | Load project `.env` into the shell; match `emailEnv`/`passwordEnv` names exactly. |
| Protected pages show login | Wrong credentials/role, expired session, or bad success check | Verify login manually; adjust `successUrlContains`; confirm role access. |
| Login form not filled | Non-standard field names, JS hydration, CAPTCHA/SSO | Inspect form; increase `pageDelayMs`; extend selectors or use semantic locators project-locally. |
| Registration fallback fails | Closed registration, extra required fields, terms/CAPTCHA | Set `autoRegister: false`; use a prepared test account; adapt register flow locally. |
| Detail route missing | Wrong `linkSelector` or listing requires auth/state | Inspect listing anchors; adjust selector/limit; ensure same session/group. |
| Video files remain `page@*.webm` | Recording finalized before close or wrong output dir | Use current templates; check `outputDir/videos`, permissions, and `videoFileNames`. |
| Gallery images broken | Gallery opened away from relative output tree | Open/copy the whole `<outputDir>` together; relative paths are intentional. |
| API login aborts | Bad credentials, endpoint, or token field | Compare frontend auth payload; set `tokenField` dot path; check `extra` fields. |
| API resource 422 | Payload invented/incomplete | Copy payload shape from forms/API tests; read validation response. |
| Cleanup deleted wrong record risk | `idFromListFirst` on shared data | Disable it outside disposable fixtures; use unique created IDs. |
| `Unsupported platform: android` (ESM) | Import hoisting beats in-file spoof | Use CJS or `node --import ./spoof-platform.mjs ...`. |
| Chromium glibc/exec errors on Android | Downloaded browser used on Bionic | Use system Chromium + `playwright-core`; set `PW_EXECUTABLE_PATH`/`CHROME_PATH`. |
| npm symlink/noexec errors on shared storage | FUSE restrictions | Install driver under `$PREFIX/tmp`; use `NODE_PATH`; run via `node`. |
| Setup refuses overwrite | Existing install/config/template | Inspect files; rerun with `--force` only intentionally, or edit manually. JSONC config is never rewritten by auto-setup. |

---

## Security and operational safety

- Never commit `.env`, screenshots containing private data, videos, or API reports with sensitive details.
- Never ship or reuse example passwords. The templates fail/warn without configured credentials.
- Never enable API mutation against production.
- Prefer least-privilege test accounts; delete auto-registered/test-seeded accounts after use.
- Review screenshots/videos for tokens, personal data, internal URLs, and customer records before sharing.
- Treat `routes.example.json` as an example only; its Roar Energy routes are not discovery results for your app.
- Auto-setup is deterministic file copy/config registration/driver installation. It does not start your app, invent routes, log into production, or run captures unless you invoke the generated entrypoints yourself.

---

## Bundle layout

```text
opencode-playwright-automations/
├── README.md
├── setup.sh
├── setup.ps1
├── install-plugin.sh
├── package.json
├── plugin.json
├── src/
│   └── index.js
└── skills/
    └── playwright-automations/
        ├── SKILL.md
        ├── references/
        │   ├── android-runtime.md
        │   ├── api-crud.md
        │   ├── auth-and-selectors.md
        │   ├── config-schema.md
        │   ├── discovery.md
        │   ├── laravel-helpers.md
        │   └── module-systems.md
        └── assets/templates/
            ├── .env.example
            ├── .gitignore.example
            ├── playwright.config.example.json
            ├── routes.example.json
            ├── cjs/
            │   ├── api-crud.cjs
            │   ├── screenshots.cjs
            │   ├── videos.cjs
            │   └── lib/core.cjs
            ├── esm/
            │   ├── api-crud.mjs
            │   ├── screenshots.mjs
            │   ├── videos.mjs
            │   ├── spoof-platform.mjs
            │   └── lib/core.mjs
            └── laravel/
                ├── create-test-user.php
                └── db-check.php
```

Generated target artifacts (`screenshots/`, videos, `test-results/`, `.env`, `playwright-report/`) are intentionally excluded from the bundle and release zip source tree.

---

## Verification performed upstream

During bundle development, the templates were verified read-only against disposable fixtures and a local application before release. Reported upstream verification included:

- JavaScript syntax checks for plugin/templates.
- Screenshot capture with gallery generation, login, and dynamic detail discovery.
- Video finalization to named `<group>-session.webm` files.
- API CRUD read-only and mutating runs against a stub API with JSON/Markdown reports.
- Laravel PHP helper lint checks.
- Plugin registration/scaffold behavior in a mock context.
- Android CJS execution with a platform spoof and system Chromium; ESM behavior documented with preload shim.

Re-run `npm run check` or auto-setup `--dry-run` after local edits to validate the plugin entrypoint. For full confidence, smoke-test copied templates in a disposable fixture project before using them on a sensitive target.

---

## Updating the bundle

1. Download/extract the newer release or pull the repository.
2. Back up any project-local template edits; copied `e2e/` files are yours to maintain.
3. Re-run auto-setup:

```bash
sh setup.sh --scope global
# optional refresh of an existing scaffold:
sh setup.sh --scope project --project-dir /path/to/app --force
```

4. Reload OpenCode.
5. Reconcile config changes manually; auto-setup does not overwrite an existing `playwright.config.json` scaffold unless `--force` is used.
6. Re-run a small smoke capture/API read-only check before broader runs.

---

## Publishing / sharing

This folder is a standard npm-shaped package (`package.json` exports `./src/index.js`). Options:

- **GitHub release zip (used for v1.0.0):** download `opencode-playwright-automations-1.0.0.zip`, extract, run `setup.sh`/`setup.ps1`.
- **Git clone/copy:** copy the folder anywhere and register its absolute path in `plugins`.
- **npm pack:** `npm pack` creates a tarball for inspection.
- **npm publish:** publish only after authenticating to npm and confirming the package name/version; consumers can then reference the package name in OpenCode `plugins`. This is optional—the GitHub zip and folder path work without npm.

When sharing a zip, compute/verify SHA-256 if your release process publishes a digest:

```bash
sha256sum opencode-playwright-automations-1.0.0.zip
```

---

## License and provenance

Licensed MIT (see `package.json`). The bundle generalizes earlier project-specific Playwright screenshot/video/API scripts into a maintained, config-driven template system. Upstream project secrets, generated screenshots/videos, and local `.env` data are not part of the release.
