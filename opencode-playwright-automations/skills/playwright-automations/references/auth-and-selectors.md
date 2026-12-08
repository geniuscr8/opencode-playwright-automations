# Auth flows and selector strategy

## How group auth works (screenshots/videos)

Per group, in order:

1. Capture routes marked `captureBeforeLogin` (login/register pages) anonymously.
2. If the group has an `auth` block: resolve credentials from the env vars
   named by `emailEnv`/`passwordEnv`. Missing vars → warn, record a failed
   `__login` entry, continue anonymously.
3. Log in: open `loginPath`, fill email/password, submit, then verify
   (`successUrlContains` substring of the final URL, else "no longer on the
   login page").
4. On login failure, if `autoRegister` is not `false`, register a fresh
   account at `registerPath` with the same credentials, then retry login once.
5. Capture the remaining routes in the authenticated context.

Admin groups should set `"autoRegister": false` (never create admin accounts
implicitly). Auto-register assumes an open registration form with conventional
field names; set `registerFields.name: false` when the form has no name field.

## Selector strategy (in priority order)

Prefer role/label/test-id locators when writing *new* flows
(`page.getByLabel('Email')`, `getByRole('button', { name: 'Sign in' })`,
`[data-testid=...]`) — they survive markup refactors. The templates ship the
proven fallback arrays from the original scripts, tried in order until one
is visible:

- Email: `#email`, `input[name="email"]`, `input[type="email"]`, `input[name="username"]`
- Password: `#password`, `input[name="password"]`, `input[type="password"]`
- Name (register): `#name`, `input[name="name"]`, `input[autocomplete="name"]`
- Confirmation: `#password_confirmation`, `input[name="password_confirmation"]`,
  `input[name="confirmPassword"]`, `input[name="passwordConfirm"]` (best-effort)
- Submit: `button[type="submit"]`, `input[type="submit"]`,
  `form button:not([type="button"])`, then text matches for
  "Sign in"/"Log in"/"Login"; falls back to pressing Enter.

`fillFirst` waits for visibility (2s per selector) before filling, which
skips hidden duplicate forms (mobile/desktop variants). If login fails on a
new app, inspect the real form in the browser and extend the arrays in
`lib/core.*` — or, better, switch that flow to `getByLabel`/`getByTestId`
in the copied template and keep the change project-local.

## Common failure shapes

- **Stuck on login page**: wrong `loginPath`, CSRF/JS-required form not
  hydrated (raise `pageDelayMs`), or the submit control isn't in the
  fallback list. Capture `captureBeforeLogin` screenshot shows the form.
- **Redirect loop to login on protected pages**: credentials valid but role
  lacks access, or session cookies not persisting — each group uses its own
  context, so within a group the session persists; across groups it does not.
- ** `successUrlContains` never matches**: landing URL differs (e.g. `/dashboard`
  vs `/admin/dashboard`). Loosen to a shared substring or omit.
- **CAPTCHA/SSO/OAuth**: out of scope for scripted login. Use a pre-authenticated
  `storageState` exported from a manual session instead, and load it via
  `contextOptions` in a project-local copy of `walkGroups` callers.

## API auth (api-crud mode)

Separate from browser auth: `api.login` posts credentials, extracts the token
at `tokenField` (dot path), and sends `Authorization: Bearer <token>`.
Cookie/session APIs are not supported by the shipped template — adapt
`apiCall` in a project-local copy if the target uses cookies.
