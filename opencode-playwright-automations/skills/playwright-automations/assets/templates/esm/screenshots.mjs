#!/usr/bin/env node
/**
 * Generic Playwright screenshot recorder (config-driven).
 *
 * Walks every group in playwright.config.json, captures a full-page
 * screenshot per route, and writes an HTML gallery (gallery.html).
 *
 * Usage:
 *   node e2e/screenshots.cjs [--config=path]
 *   BASE_URL=http://localhost:3000 node e2e/screenshots.cjs
 *   PW_RECORD_VIDEO=1 node e2e/screenshots.cjs   # also record session videos
 *
 * Requires: npm i -D playwright   (or playwright-core + PW_EXECUTABLE_PATH)
 */
// Must run before the 'playwright' import below is evaluated by the
// loader where possible; ESM imports hoist, so on Android prefer the CJS
// entrypoint or set the spoof via --import. See references/android-runtime.md.
import { chromium } from 'playwright';
import path from 'node:path';
import {
  loadConfig,
  normalizeConfig,
  ensureDir,
  log,
  walkGroups,
  captureRoute,
  buildGallery,
} from './lib/core.mjs';

(async () => {
  const { raw, configPath, configDir } = loadConfig();
  const cfg = normalizeConfig(raw, configDir);
  ensureDir(cfg.outputDirAbs);
  const videoDirAbs = path.join(cfg.outputDirAbs, 'videos');

  console.log(`\n=== ${cfg.projectName} — Screenshot Capture ===`);
  console.log(`Config: ${configPath}`);
  console.log(`Base:   ${cfg.baseUrl}`);
  console.log(`Output: ${cfg.outputDirAbs}\n`);

  const contextOptions = (groupName, group) => {
    const enabled = group.video === true || (cfg.video.enabled && group.video !== false);
    if (!enabled) return {};
    ensureDir(videoDirAbs);
    return { recordVideo: { dir: videoDirAbs, size: cfg.video.size } };
  };

  const { resultsByGroup, videos } = await walkGroups({
    chromium,
    cfg,
    contextOptions,
    capture: (page, route, groupName, groupDir) => captureRoute(page, route, groupName, groupDir, cfg),
  });

  const galleryPath = buildGallery(resultsByGroup, cfg.outputDirAbs, cfg.projectName);

  const all = Object.values(resultsByGroup).flat();
  const okCount = all.filter((r) => r.ok).length;
  const failCount = all.length - okCount;

  console.log('\n=== Capture Complete ===');
  for (const [name, rs] of Object.entries(resultsByGroup)) {
    log(`${name}: ${rs.length} pages (${rs.filter((r) => r.ok).length} ok)`, '◆');
  }
  log(`Total: ${okCount} captured, ${failCount} failed`, '▣');
  log(`Gallery: ${galleryPath}`, '▣');
  if (videos.length) {
    log(`${videos.length} video(s) saved:`, '▶');
    videos.forEach((v) => log(path.basename(v), '  ▶'));
  }
  if (failCount > 0) process.exitCode = 1;
})().catch((e) => {
  console.error('Fatal:', e);
  process.exit(1);
});
