# Discovery: routes, auth, and API from source

Never guess routes. Read the target project's routing/auth/API definitions,
then translate them into `playwright.config.json` groups (see
`config-schema.md`). Cross-check with the rendered nav/sitemap when source
and UI disagree — source wins for paths, UI wins for labels.

## By framework

| Stack | Public/page routes | Auth pages + roles | API base |
|---|---|---|---|
| Laravel (Blade) | `routes/web.php` (`Route::get(...)`, groups/prefixes) | `routes/auth.php` if Breeze/Jetstream; admin prefix (e.g. `/admin`) often has its own login route — grep `admin/login` | `routes/api.php`, prefix from `RouteServiceProvider`/`bootstrap/app.php` (commonly `/api/v1`) |
| Next.js (app router) | `app/**/page.tsx` file tree → path | `(auth)/login/page.tsx`, middleware redirects; role checks in server components/`middleware.ts` | `app/api/**/route.ts`, `NEXT_PUBLIC_API_URL` |
| React + Vite/SPA | route objects (`createBrowserRouter`, `<Routes>`) in `src/` | login route component + guard components | `src/lib/api*`, `.env` `VITE_API_URL` |
| Vue/Nuxt | `pages/**/*.vue` (Nuxt) or router config | auth middleware/pages | Nuxt `server/api/`, `$fetch` base |
| Django | `urls.py` includes | `django.contrib.auth` views / allauth paths | DRF routers, `urls.py` under `/api/` |
| Static/unknown | `sitemap.xml`, nav links in templates, crawl from `/` | follow "Sign in" links | — |

## What to extract per group

1. **Route list**: path, a stable kebab `name` (numbered for gallery order,
   e.g. `01-home`, `21-admin-dashboard`), human `label`.
2. **Detail pages**: parameterized routes (`/products/{slug}`, `/orders/{id}`)
   cannot be captured literally. Use dynamic discovery instead:
   `{ "discoverFrom": "/products", "linkSelector": "a[href*=\"/products/\"]", "limit": 1 }`.
   Match `linkSelector` to the listing page's actual anchors.
3. **Auth blocks**: login path, post-login landing (`successUrlContains`),
   register path + whether registration is open (auto-register is only safe
   on dev/staging), which roles exist (guest/customer/admin/…). Each role
   that needs protected captures gets its own group with its own env vars.
4. **Pre-login captures**: the login/register pages themselves need
   `"captureBeforeLogin": true` so they are shot anonymously before login.
5. **API section** (CRUD mode): base path, login endpoint + token field
   (`token`, `access_token`, nested `data.token`… — set `tokenField` as a
   dot path), resource paths + payload shapes (from controllers/request
   classes or the frontend's API client), logout path.

## Sanity checks before running

- `curl -s -o /dev/null -w '%{http_code}' $BASE_URL/` returns 200 (or the
  expected redirect for `/`).
- Login page HTML contains an email + password field (the templates try
  `#email`/`input[name="email"]`/`input[type="email"]` fallbacks first —
  see `auth-and-selectors.md`).
- For Laravel: run the bundled preflight if the DB may be unseeded
  (`references/laravel-helpers.md`): missing admin/settings rows are the
  most common cause of blank admin captures.
- Confirm no group points at production unless the user explicitly asked
  for read-only captures there.
