// Android/Bionic preload for the ESM entrypoints.
//
// playwright-core throws "Unsupported platform: android" at import time
// (its registry only maps linux/darwin/win32 cache dirs). ESM imports are
// hoisted, so the in-file spoof in lib/core.mjs runs too late — preload
// this module instead:
//
//   node --import ./spoof-platform.mjs e2e/screenshots.mjs
//   node --import ./spoof-platform.mjs e2e/videos.mjs
//   node --import ./spoof-platform.mjs e2e/api-crud.mjs
//
// No-op on desktop (platform is never 'android' there).
if (process.platform === 'android') {
  try {
    Object.defineProperty(process, 'platform', { value: 'linux' });
  } catch {
    /* read-only platform property */
  }
}
