# opencode-playwright-automations

Bundled OpenCode plugin + skill that turns any web project into a
config-driven Playwright automation target:

- **Screenshots** — full-page capture per route/group + `gallery.html`
- **Videos** — one `.webm` walkthrough per group (public / admin / user / …)
- **API CRUD smoke tests** — login → create/list/update/delete → logout,
  JSON + Markdown reports, read-only unless explicitly opted in
- **Laravel helpers** (optional) — `db-check.php` preflight + `create-test-user.php`

Templates ship in **both CJS and ESM** variants over one shared core
(health-check retry, scroll, selector-fallback login, auto-register
fallback, dynamic detail-page discovery, gallery builder). All routes,
roles, and credentials come from `playwright.config.json` + env vars —
nothing project-specific is baked in. The original Roar Energy Solutions
scripts that this was built from are preserved as a worked example in
`skills/playwright-automations/assets/templates/routes.example.json`.

## Install

### Option A — global skill only (any project, zero config)

```sh
./install-plugin.sh        # copies skill to ~/.config/opencode/skills/
opencode reload            # or /reload in the TUI
```

Then just ask the agent to screenshot/record/test a project with
Playwright; the `playwright-automations` skill auto-loads.

### Option B — bundled plugin (skill + scaffold tool)

Add the bundle directory to `plugins` in `opencode.json(c)`
(global `~/.config/opencode/opencode.json` or a project's):

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "plugins": ["/absolute/path/to/opencode-playwright-automations"]
}
```

The server part registers the skill from the bundle and adds the
`playwright_automations_scaffold` tool (copy CJS/ESM templates into a
target `e2e/` dir, refusing to overwrite). No build step — the plugin is
plain ESM JavaScript.

### Option C — publish/share

This directory is a standard npm package (`package.json` with `exports`
+ `files`). `npm pack` produces a tarball; `npm publish` makes it
installable by name (`"opencode-playwright-automations"`) in any
`opencode.json(c)` `plugins` array.

## Usage (per target project)

```sh
npm i -D playwright                 # or playwright-core + system Chromium (Android)
cp assets/templates/playwright.config.example.json playwright.config.json  # adapt to discovery
cp assets/templates/.env.example .env                                     # secrets here only

BASE_URL=http://localhost:3000 node e2e/screenshots.cjs   # + gallery.html
BASE_URL=http://localhost:3000 node e2e/videos.cjs        # per-group .webm
PW_ALLOW_MUTATION=1 node e2e/api-crud.cjs                 # CRUD + reports (dev only!)
```

Full workflow, config schema, auth/selector strategy, and Android
on-device notes live in `skills/playwright-automations/SKILL.md` and its
`references/`.

## Layout

```
opencode-playwright-automations/
├── package.json            # npm/plugin manifest (exports ./src/index.js)
├── plugin.json             # Android plugins-hub metadata
├── install-plugin.sh       # hub copy + global skill install
├── src/index.js            # server plugin: registers skill + scaffold tool
└── skills/playwright-automations/
    ├── SKILL.md
    ├── references/         # discovery, config-schema, auth, api-crud,
    │                       # laravel-helpers, module-systems, android-runtime
    └── assets/templates/
        ├── cjs/  esm/      # lib/core + screenshots/videos/api-crud entrypoints
        ├── laravel/        # create-test-user.php, db-check.php (optional)
        ├── playwright.config.example.json
        ├── routes.example.json   # worked example (Roar Energy)
        └── .env.example / .gitignore.example
```

Generated outputs (screenshots, videos, reports, `.env`) are never part
of the bundle — they are regenerated per run in the target project.
