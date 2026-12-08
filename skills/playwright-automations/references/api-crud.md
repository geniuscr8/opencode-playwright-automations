# API CRUD smoke tests (api-crud mode)

Generalizes the original `admin-crud-test.cjs`: login → per-resource
create/list/update/delete → optional checks → logout + post-logout 401/403
verification, with JSON + Markdown reports. No browser/Playwright needed
(Node ≥ 18 `fetch`).

## Safety model (important)

Mutating requests (POST/PUT/PATCH/DELETE) run **only** when one is true:

- env `PW_ALLOW_MUTATION=1`, or
- CLI `--allow-mutation`, or
- `"allowMutation": true` in the config `api` section

Otherwise the run is read-only: login + list/GET checks only, and the log
says so. Even in mutating mode: never target production, fixtures are
timestamp-unique, and created records are deleted again when
`cleanup` is not `false`. The run prints the mode at startup — quote it in
your report to the user.

## Config (api section)

See `config-schema.md` for the full block. Key semantics:

- `basePath`: appended to `baseUrl` (e.g. `/api/v1`). Resource `path`s are
  relative to that (`/admin/categories`).
- `login`: `path`, `emailEnv`/`passwordEnv` (env var **names**),
  `tokenField` (dot path into the JSON response, default `token`),
  `extra` (merged into the login body, e.g. `{ "intent": "admin" }`).
  No token → abort after writing the report.
- `resources[]`: `name`, `path`, `payload`, `updatePayload`,
  `updateMethod` (default `PUT`; use `PATCH` where the API requires it),
  `expectListArray` (list must decode to an array/`data` array),
  `idPath` (dot path to the created id; defaults try `id`, `data.id`,
  `<singular>.id`), `idFromListFirst` (when create returns no id, take the
  first listed record's id for update/delete — beware: in clean-up mode this
  can delete a pre-existing record, so only enable it on throwaway data),
  `cleanup` (default `true`).
- `checks[]`: ad-hoc GET/POST assertions with `expectStatus` (default `[200]`).
- `logoutPath` + `checkAfterLogoutPath`: after logout the token is dropped
  and the check path must answer 401/403.

## Payload templating

String values anywhere in `payload`/`updatePayload` support placeholders,
replaced per resource run:

- `{{ts}}` — `Date.now()` (same value across one resource's create/update)
- `{{rand}}` — random 6-digit number
- `{{iso}}` — ISO timestamp

## Reports

Written to `api.reportDir` (default `test-results/logs/` relative to the
config dir) as `<suite>.json` + `<suite>.md`: per-test
`{test, passed, status, duration_ms, timestamp, details}`, totals, and pass
rate. Exit code is non-zero when any test fails; the summary line is always
printed (`Done: X passed, Y failed (Z%)`).

## Adapting to a new API

1. Fill `login` from the frontend's auth call / API docs.
2. Copy one resource payload from the app's own create forms or API tests —
   do not invent fields; validation errors (422) usually name the culprit.
3. Run read-only first (default), confirm login + lists pass, then enable
   mutation on a dev database and re-run.
4. If update needs the full object (strict PUT), set `updatePayload` to a
   full templated payload rather than a partial one.
