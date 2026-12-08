#!/usr/bin/env node
'use strict';
/**
 * Generic Playwright session-video recorder (config-driven).
 *
 * Records one .webm walkthrough per configured group (e.g. public,
 * admin, user) into <outputDir>/videos/<group>-session.webm, logging in
 * per group and scrolling through every route.
 *
 * Usage:
 *   node e2e/videos.cjs [--config=path]
 *   BASE_URL=http://localhost:3000 node e2e/videos.cjs
 *
 * Requires: npm i -D playwright   (or playwright-core + PW_EXECUTABLE_PATH)
 */
// Must run before require('playwright'): Android/Bionic platform spoof
// (see lib/core.cjs). Harmless no-op on desktop.
if (process.platform === 'android') {
  try { Object.defineProperty(process, 'platform', { value: 'linux' }); } catch {}
}
const { chromium } = require('playwright');
const path = require('node:path');
const {
  loadConfig,
  normalizeConfig,
  ensureDir,
  log,
  walkGroups,
  visitRoute,
} = require('./lib/core.cjs');

(async () => {
  const { raw, configPath, configDir } = loadConfig();
  const cfg = normalizeConfig(raw, configDir);
  ensureDir(cfg.outputDirAbs);
  const videoDirAbs = path.join(cfg.outputDirAbs, 'videos');

  console.log(`\n=== ${cfg.projectName} — Video Recorder ===`);
  console.log(`Config: ${configPath}`);
  console.log(`Base:   ${cfg.baseUrl}`);
  console.log(`Output: ${videoDirAbs}\n`);

  const contextOptions = (groupName, group) => {
    if (group.video === false) return {};
    ensureDir(videoDirAbs);
    return { recordVideo: { dir: videoDirAbs, size: cfg.video.size } };
  };

  const { resultsByGroup, videos } = await walkGroups({
    chromium,
    cfg,
    contextOptions,
    capture: async (page, route, groupName) => {
      const r = await visitRoute(page, route, cfg);
      return { group: groupName, ...r };
    },
  });

  const all = Object.values(resultsByGroup).flat();
  const okCount = all.filter((r) => r.ok).length;
  const failCount = all.length - okCount;

  console.log('\n=== Recording Complete ===');
  for (const [name, rs] of Object.entries(resultsByGroup)) {
    log(`${name}: ${rs.length} pages (${rs.filter((r) => r.ok).length} ok)`, '◆');
  }
  log(`Total: ${okCount} visited, ${failCount} failed`, '▣');
  if (videos.length) {
    log(`${videos.length} video(s) saved:`, '▶');
    videos.forEach((v) => log(path.basename(v), '  ▶'));
  } else {
    log('No videos were produced. Is Playwright video recording supported?', '⚠');
  }
  log(`Output directory: ${videoDirAbs}`, '▣');
  if (failCount > 0) process.exitCode = 1;
})().catch((e) => {
  console.error('Fatal:', e);
  process.exit(1);
});
