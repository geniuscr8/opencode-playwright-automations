# playwright.config.json schema

Canonical example: `assets/templates/playwright.config.example.json`.
Worked multi-role example: `assets/templates/routes.example.json`.
Config discovery order: `--config=<path>` → `$PW_CONFIG` →
`./playwright.config.json` → `./e2e/playwright.config.json` →
`./playwright/playwright.config.json`. `outputDir` resolves relative to the
config file's directory. Strict JSON (no comments/trailing commas).

## Top level

| Field | Default | Meaning |
|---|---|---|
| `projectName` | `"Playwright Captures"` | Gallery/report title |
| `baseUrl` | `http://localhost:3000` | App origin; env `BASE_URL` overrides |
| `outputDir` | `"screenshots"` | Captures root; per-group subdirs + `videos/` + `gallery.html` inside |
| `viewport` | `{1440, 900}` | Browser viewport |
| `deviceScaleFactor` | `1` | Screenshot sharpness vs. file size |
| `fullPage` | `true` | Full-page screenshots |
| `imageType` | `"jpeg"` | `jpeg` (smaller, `.jpg`) or `png` |
| `imageQuality` | `92` | JPEG quality |
| `pageDelayMs` | `600` | Settle delay after load/scroll |
| `scrollPauseMs` | `120` | Pause between scroll steps (triggers lazy load) |
| `navTimeoutMs` | `60000` | Per-navigation timeout |
| `waitUntil` | `"load"` | `load` or `networkidle` for `page.goto` |
| `health` | `{retries:10, retryMs:3000, timeoutMs:5000}` | Pre-flight server ping loop |
| `video.enabled` | `false`` | Screenshots mode: also record. Env `PW_RECORD_VIDEO=1` forces on. Videos mode always records (unless group `video:false`) |
| `video.size` | viewport | Recording size |
| `videoFileNames` | `{}` | Per-group output names, e.g. `{"admin":"admin-session.webm"}` |

## Groups

`groups` is an ordered map: group name → captures subdir + gallery section +
one browser context/session.

```jsonc
"admin": {
  "auth": { ... },          // optional; omit for anonymous groups
  "video": true,            // optional per-group override (screenshots mode)
  "routes": [ { "path": "/admin/dashboard", "name": "21-admin-dashboard", "label": "Admin Dashboard" } ]
}
```

Route fields: `path`, `name` (output filename stem — keep stable and
ordered), `label`, `captureBeforeLogin` (bool — capture anonymously before
login), and dynamic discovery: `discoverFrom` (listing path),
`linkSelector` (CSS for detail links), `limit` (how many detail pages,
default 1). Dynamic routes ignore `path` and are expanded at runtime from
the listing page in the group's current (anon or authed) session.

## Auth block

```jsonc
"auth": {
  "loginPath": "/login",
  "registerPath": "/register",        // needed for auto-register fallback
  "successUrlContains": "/account",   // verifies login; omit to just check "left login page"
  "emailEnv": "USER_EMAIL",           // env var names, never literal credentials
  "passwordEnv": "USER_PASSWORD",
  "nameEnv": "USER_NAME",             // optional, for auto-register
  "testUserName": "Test Customer",    // optional fallback display name
  "autoRegister": true,               // default true; set false for admin groups/SSO
  "registerFields": { "name": true }  // set name:false when the form has no name field
}
```

Missing env credentials → the group logs a clear warning, records a failed
`__login` entry, and continues anonymously (protected pages will typically
redirect to login and fail individually). This is intentional: one
unconfigured role must not block the other groups.

## API section

Full semantics in `references/api-crud.md`. Summary:

```jsonc
"api": {
  "title": "Admin API CRUD Test",
  "basePath": "/api/v1",
  "allowMutation": false,             // or PW_ALLOW_MUTATION=1 / --allow-mutation
  "reportDir": "test-results/logs",   // relative to config dir
  "login": { "path": "/login", "emailEnv": "ADMIN_EMAIL", "passwordEnv": "ADMIN_PASSWORD",
             "tokenField": "token", "extra": { "intent": "admin" } },
  "logoutPath": "/logout",
  "checkAfterLogoutPath": "/admin/dashboard",
  "checks": [ { "name": "GET dashboard", "path": "/admin/dashboard", "expectStatus": [200] } ],
  "resources": [
    { "name": "categories", "path": "/admin/categories", "expectListArray": true,
      "idPath": "category.id", "idFromListFirst": false,
      "payload": { "name": "Test Cat {{ts}}" },
      "updatePayload": { "name": "Updated Cat {{ts}}" },
      "updateMethod": "PUT", "cleanup": true }
  ]
}
```

If `api` is absent, `api-crud.cjs` exits with guidance; the screenshot/video
scripts ignore the section entirely.
