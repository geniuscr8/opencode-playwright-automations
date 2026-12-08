# Security policy

## Reporting a vulnerability

Please report suspected vulnerabilities privately instead of opening a public
issue with exploit details:

- GitHub: use **Security → Report a vulnerability** on
  `geniuscr8/opencode-playwright-automations`, or
- open a minimal public issue stating only that a private report is ready
  (no payloads, credentials, or proof-of-concept details).

Include affected version/commit, component (`setup.sh`, `setup.ps1`, plugin,
template core, API mode, Laravel helpers), and impact. Redact all secrets.

## Supported versions

Only the latest `1.x` release line receives fixes. `1.0.0` is current.

## Handling secrets in this project

- Templates never ship credential defaults; config names env vars only.
- Keep real `.env` files gitignored; never paste tokens/passwords into issues,
  commits, screenshots, videos, or reports.
- Treat generated screenshots, videos, and API reports as potentially
  sensitive (they can contain customer data, internal URLs, or tokens) and
  review them before sharing.
- API CRUD mutation is opt-in and must only target disposable dev/staging
  data — never production.
- Auto-setup scripts copy files, register the plugin in strict JSON config
  (with backup), and install drivers; they do not log into your apps or
  invent credentials. Review `--dry-run` output before `--force` runs.
