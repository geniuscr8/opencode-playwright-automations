# Android (on-device) runtime notes

Applies when running inside OpenCode for Android (Bionic libc, ARM64,
no glibc, no bubblewrap/Docker). Desktop instructions in SKILL.md steps 4–5
assume a normal dev machine; adjust as follows on device.

## Execution locations

- `/sdcard` (`/storage/emulated/0`) is mounted **noexec**: keep project
  source there, but run servers/scripts that need execute bits from
  `$PREFIX/tmp` (`/data/user/0/com.oc.ide/files/usr/tmp`) or invoke via
  `bash script.sh` / `node script.cjs` (interpreter invocation works on
  noexec mounts; direct `./script` execution does not).
- Set the standard env first:
  `PREFIX=/data/user/0/com.oc.ide/files/usr`, `HOME=.../files`,
  `PATH="$PREFIX/bin:$HOME/runtime/bin:$PATH"`, `TMPDIR="$PREFIX/tmp"`.

## Node + Chromium

- Node/npm ship with the environment (`node -v`, `npm -v` verify).
- Playwright's downloaded Chromium is a glibc build and generally **cannot**
  run on Bionic. Use the system Chromium instead
  (`pkg install chromium`, or the bundled `$CHROME_PATH` —
  `runtime/bin/chrome` — which injects `--no-sandbox --disable-gpu
  --disable-dev-shm-usage` for headless/CDP use), install only the JS driver
  with `PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm i playwright-core`, and
  expose it as `playwright` for the templates
  (`ln -s playwright-core node_modules/playwright` inside the project).
  Desktop/CI keeps using `npx playwright install chromium` as usual.
- The templates already pass `--no-sandbox --disable-setuid-sandbox
  --disable-dev-shm-usage` and honor `PW_EXECUTABLE_PATH`/`CHROME_PATH`.

### `Unsupported platform: android` at import (verified on-device)

`playwright-core`'s registry computes a cache directory at import time and
throws `Unsupported platform: android` on Bionic (it only maps
linux/darwin/win32). Two consequences:

1. **CJS templates** handle this automatically: the entrypoints and
   `lib/core.cjs` spoof `process.platform` to `'linux'` via
   `Object.defineProperty` *before* `require('playwright')` (no-op on
   desktop). Verified end-to-end (screenshots/videos/api-crud) on device.
2. **ESM templates**: `import` declarations hoist above any spoof code, so
   the driver evaluates before the spoof runs. On Android either use the
   CJS variant, or copy `assets/templates/esm/spoof-platform.mjs` next to
   the entrypoints and preload it:
   `node --import ./spoof-platform.mjs e2e/screenshots.mjs`.

## Servers and ports

- Bind dev servers to `127.0.0.1`; avoid 45157/45158/45167/45168 (OpenCode
  core). Typical: app on 3000/5173/8000, fixture servers on 8000+.
- Health-check retries in the templates handle slow cold starts
  (`health.retryMs` up to several seconds is normal on device).

## Resources

- Full-page JPEG screenshots at quality 92 are modest; session videos are
  the heavy artifact — record only the groups needed, and clean
  `screenshots/videos/` afterwards if storage is tight.
- If Chromium fails to launch with the wrapper at `$CHROME_PATH`, retry
  with the `pkg install chromium` binary (`which chromium`) via
  `PW_EXECUTABLE_PATH`, and check `logcat`/stderr for missing shared libs
  (`LD_LIBRARY_PATH=$PREFIX/lib` is normally already set in the shell env).
