# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-08

### Added

- Bundled OpenCode plugin (`src/index.js`) that registers the
  `playwright-automations` skill and the `playwright_automations.scaffold`
  tool; plain ESM JavaScript with no build step.
- Config-driven Playwright templates in parallel CJS and ESM variants:
  - screenshots with HTML gallery,
  - per-group session videos (`.webm`),
  - browserless API CRUD smoke tests with JSON/Markdown reports.
- Shared template core: health-check retry, smooth scroll, selector-fallback
  login/registration, dynamic detail-route discovery, per-role browser
  contexts, and video finalization.
- Optional Laravel helpers (`db-check.php`, `create-test-user.php`).
- Android/Bionic support: CJS platform spoof, ESM `spoof-platform.mjs`
  preload, system-Chromium/`playwright-core` driver pattern.
- Cross-platform auto-setup:
  - `setup.sh` (POSIX/macOS/Linux/Android),
  - `setup.ps1` (Windows PowerShell),
  - `install-plugin.sh` (Android/OpenCode simple installer).
- Comprehensive `README.md`, MIT `LICENSE`, validation script, and CI workflow.
- GitHub release zip asset for `v1.0.0`.

### Security

- No credential defaults in templates; secrets are read only from named
  environment variables / a gitignored `.env`.
- API CRUD mutations are disabled unless explicitly opted in
  (`PW_ALLOW_MUTATION=1`, `--allow-mutation`, or `api.allowMutation`).

[1.0.0]: https://github.com/geniuscr8/opencode-playwright-automations/releases/tag/v1.0.0
