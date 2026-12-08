# Laravel helpers (optional)

Templates: `assets/templates/laravel/create-test-user.php` and
`assets/templates/laravel/db-check.php`. Copy into the Laravel project's
`scripts/` directory (they bootstrap via `../bootstrap/app.php`, so they
must live one level below the project root). Both abort cleanly with a
clear message when not run inside a Laravel app.

## Preflight: db-check.php

```sh
php scripts/db-check.php
DB_CHECK_TABLES=users,products,orders php scripts/db-check.php
```

Reports per-table row counts (missing tables report `ERROR` inline, never
abort the whole script), seeded admin (`users.role`, override with
`DB_CHECK_ADMIN_ROLE`), `App\Models\SiteSetting` presence, writable
`storage/` + `bootstrap/cache/`, `.env`, and `APP_KEY`. Run this first when
admin captures come out blank — unseeded settings/admin are the usual cause.

## Seed test user: create-test-user.php

```sh
TEST_USER_EMAIL=customer@example.com TEST_USER_PASSWORD=... \
TEST_USER_NAME='Test Customer' TEST_USER_ROLE=customer \
php scripts/create-test-user.php
```

Idempotent: if the email exists it reports the existing id and exits 0.
The `role` column is only written when `users.role` exists (checked via
`Schema::hasColumn`). Defaults (`testuser@example.com` / `testpass123`) are
for local dev only — always override the password outside throwaway DBs,
and tell the user the account exists and how to delete it.

## Putting it together with the JS modes

Typical Laravel flow:

1. `php artisan serve` (note the actual port for `BASE_URL`).
2. `php scripts/db-check.php` — seed if the checks say MISSING.
3. `php scripts/create-test-user.php` — or let the user-group auto-register
   create the account during capture (dev only).
4. Export the same credentials the config's env names expect
   (`ADMIN_EMAIL`/`ADMIN_PASSWORD`, `USER_EMAIL`/`USER_PASSWORD`) and run
   `screenshots.cjs` / `videos.cjs` / `api-crud.cjs`.

Non-Laravel projects: skip this folder entirely; seeding equivalents are
framework-specific (Django `createsuperuser`, Rails console, SQL fixtures)
and belong in the project, not in these templates.
