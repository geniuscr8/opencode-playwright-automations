# Contributing

Thanks for improving `opencode-playwright-automations`. Keep changes small,
tested, and consistent across the CJS/ESM template pair.

## Setup

```bash
git clone https://github.com/geniuscr8/opencode-playwright-automations.git
cd opencode-playwright-automations
npm install            # optional; validation only needs Node >= 18
npm run validate       # syntax + JSON + placeholder checks
```

For a manual install smoke test, use the auto-setup scripts in dry-run mode:

```bash
sh setup.sh --scope global --dry-run --no-reload
```

## Rules that keep this bundle safe

1. **No secrets, ever.** Never commit `.env` files, passwords, tokens, cookies,
   private URLs, screenshots, videos, or reports containing sensitive data.
   Templates must keep reading credentials only from named env vars.
2. **No project-specific data in templates.** Routes, brands, emails, and
   domains belong in examples only; discovery from the target project wins.
3. **CJS/ESM parity.** Any template behavior change must be applied to both
   `assets/templates/cjs/` and `assets/templates/esm/` (plus
   `references/module-systems.md` if the difference list changes).
4. **Mutation safety.** API CRUD must remain read-only unless explicitly
   opted in. Never enable mutation by default, and never target production.
5. **Minimal, reviewable diffs.** Prefer small fixes over rewrites; explain
   why in the commit/PR description.

## Validation before opening a PR

```bash
npm run validate
npm pack --dry-run
```

Also smoke-test `setup.sh` against a disposable temp config/project when you
touch installer logic. If you change `setup.ps1`, run it at least once with
`-DryRun` on Windows.

## Versioning

Follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html) and
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/):

- bump `package.json` + `plugin.json` together,
- add a `CHANGELOG.md` entry under a new version heading,
- tag `vX.Y.Z` and attach the release zip built from the repo root.

## Reporting bugs

Include: OS/shell, Node version, scope/variant used, exact command, and the
smallest relevant log excerpt with secrets redacted. For template failures,
include the relevant `playwright.config.json` **group shape** (paths and env
var *names* only — never values).
