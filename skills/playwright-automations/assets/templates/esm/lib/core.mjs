/**
 * Shared helpers for the generic Playwright automation templates.
 *
 * Merged from the original project scripts (playwright-screenshots.cjs,
 * playwright-videos.cjs, screenshots.js): health-check retry, smooth
 * scroll, selector-fallback login, auto-register fallback, dynamic
 * route discovery, gallery generation, and JSON/Markdown reporting.
 *
 * All project-specific data comes from playwright.config.json + env vars.
 * See references/config-schema.md in the skill for the full schema.
 */
import fs from 'node:fs';
import path from 'node:path';
import http from 'node:http';
import https from 'node:https';

// Android/Bionic: playwright-core's registry throws
// "Unsupported platform: android" at import time (it maps cache dirs for
// linux/darwin/win32 only). Spoofing process.platform to 'linux' before the
// entrypoints import 'playwright' lets it load; Chromium itself is
// launched via PW_EXECUTABLE_PATH/CHROME_PATH below. No-op on desktop.
if (process.platform === 'android') {
  try {
    Object.defineProperty(process, 'platform', { value: 'linux' });
  } catch {
    /* read-only platform property — templates then need a patched driver */
  }
}
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

// ---------------------------------------------------------------------------
// Small utilities
// ---------------------------------------------------------------------------

function ensureDir(d) {
  if (!fs.existsSync(d)) fs.mkdirSync(d, { recursive: true });
}

function log(msg, icon = ' ') {
  const t = new Date().toLocaleTimeString('en-US', { hour12: false });
  console.log(`[${t}] ${icon} ${msg}`);
}

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

function resolveFrom(base, p) {
  if (!p) return base;
  return path.isAbsolute(p) ? p : path.resolve(base, p);
}

function escapeHtml(s) {
  return String(s == null ? '' : s)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

// ---------------------------------------------------------------------------
// Config loading
// ---------------------------------------------------------------------------

/**
 * Find and parse playwright.config.json.
 * Search order: --config=<path> | $PW_CONFIG | ./playwright.config.json |
 * ./e2e/playwright.config.json | ./playwright/playwright.config.json
 */
function loadConfig(argv = process.argv.slice(2)) {
  const args = Array.isArray(argv) ? argv : [];
  let explicit = null;
  for (let i = 0; i < args.length; i++) {
    if (args[i].startsWith('--config=')) explicit = args[i].slice('--config='.length);
    else if (args[i] === '--config' && args[i + 1]) explicit = args[++i];
  }
  const cwd = process.cwd();
  const candidates = [
    explicit,
    process.env.PW_CONFIG,
    path.join(cwd, 'playwright.config.json'),
    path.join(cwd, 'e2e', 'playwright.config.json'),
    path.join(cwd, 'playwright', 'playwright.config.json'),
  ].filter(Boolean);

  for (const candidate of candidates) {
    const resolved = path.resolve(cwd, candidate);
    if (fs.existsSync(resolved)) {
      let raw;
      try {
        raw = JSON.parse(fs.readFileSync(resolved, 'utf8'));
      } catch (e) {
        throw new Error(`Failed to parse ${resolved}: ${e.message}`);
      }
      return { raw, configPath: resolved, configDir: path.dirname(resolved) };
    }
  }

  throw new Error(
    'No playwright.config.json found. Searched:\n' +
      candidates.map((c) => `  - ${path.resolve(cwd, c)}`).join('\n') +
      '\nCopy assets/templates/playwright.config.example.json from the ' +
      'playwright-automations skill templates and adapt it to your project.'
  );
}

/**
 * Merge raw config with defaults and env overrides (BASE_URL wins).
 * `outputDir` is resolved relative to the config file's directory.
 */
function normalizeConfig(raw, configDir) {
  const baseUrl = (
    process.env.BASE_URL ||
    raw.baseUrl ||
    'http://localhost:3000'
  ).replace(/\/$/, '');

  const viewport = raw.viewport || { width: 1440, height: 900 };
  const health = {
    retries: 10,
    retryMs: 3000,
    timeoutMs: 5000,
    ...(raw.health || {}),
  };
  const video = {
    enabled: process.env.PW_RECORD_VIDEO === '1' || (raw.video && raw.video.enabled === true),
    size: (raw.video && raw.video.size) || viewport,
  };

  return {
    raw,
    configDir,
    projectName: raw.projectName || 'Playwright Captures',
    baseUrl,
    outputDirAbs: resolveFrom(configDir, raw.outputDir || 'screenshots'),
    viewport,
    deviceScaleFactor: raw.deviceScaleFactor || 1,
    fullPage: raw.fullPage !== false,
    imageType: raw.imageType || 'jpeg',
    imageQuality: raw.imageQuality || 92,
    pageDelayMs: raw.pageDelayMs != null ? raw.pageDelayMs : 600,
    scrollPauseMs: raw.scrollPauseMs != null ? raw.scrollPauseMs : 120,
    navTimeoutMs: raw.navTimeoutMs || 60000,
    waitUntil: raw.waitUntil || 'load',
    health,
    video,
    groups: raw.groups || {},
  };
}

// ---------------------------------------------------------------------------
// Server health check (from playwright-videos.cjs)
// ---------------------------------------------------------------------------

function ping(url, timeoutMs = 5000) {
  return new Promise((resolve) => {
    let parsed;
    try {
      parsed = new URL(url);
    } catch {
      resolve(false);
      return;
    }
    const lib = parsed.protocol === 'https:' ? https : http;
    const req = lib.get(url, { timeout: timeoutMs }, (res) => {
      res.resume(); // drain
      resolve(true);
    });
    req.on('error', () => resolve(false));
    req.on('timeout', () => {
      req.destroy();
      resolve(false);
    });
  });
}

async function waitForServer(baseUrl, health = {}) {
  const { retries = 10, retryMs = 3000, timeoutMs = 5000 } = health;
  log(`Waiting for server at ${baseUrl} ...`, '…');
  for (let i = 1; i <= retries; i++) {
    if (await ping(baseUrl, timeoutMs)) {
      log('Server is up ✔', '✔');
      return true;
    }
    log(`Retry ${i}/${retries} — server not ready yet`, '⚠');
    await sleep(retryMs);
  }
  log('Server never responded — continuing anyway (some pages may fail)', '⚠');
  return false;
}

// ---------------------------------------------------------------------------
// Browser launch (desktop + Android/Bionic friendly)
// ---------------------------------------------------------------------------

function launchOptions() {
  const opts = {
    headless: true,
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--disable-dev-shm-usage'],
  };
  // On Android there is no user-writable Playwright browser cache on PATH;
  // prefer the platform Chromium when the caller provides one.
  const exe = process.env.PW_EXECUTABLE_PATH || process.env.CHROME_PATH;
  if (exe) opts.executablePath = exe;
  return opts;
}

function baseContextOptions(cfg) {
  return {
    viewport: cfg.viewport,
    deviceScaleFactor: cfg.deviceScaleFactor,
  };
}

// ---------------------------------------------------------------------------
// Page helpers (scroll / idle / visit)
// ---------------------------------------------------------------------------

async function scrollToBottom(page, pauseMs = 120) {
  await page.evaluate(async (pause) => {
    await new Promise((resolve) => {
      const step = 400;
      const maxIter = 300; // safety cap for infinite-scroll pages
      let itr = 0;
      let lastH = 0;
      const timer = setInterval(() => {
        window.scrollBy(0, step);
        itr++;
        const h = document.body ? document.body.scrollHeight : 0;
        if (itr >= maxIter || (h === lastH && itr > 3)) {
          clearInterval(timer);
          window.scrollTo(0, 0);
          resolve();
        }
        lastH = h;
      }, pause);
    });
  }, pauseMs);
}

async function waitIdle(page, timeoutMs = 10000) {
  try {
    await page.waitForLoadState('networkidle', { timeout: timeoutMs });
    return true;
  } catch {
    return false;
  }
}

/** Visit a route for video recording: load, settle, scroll through, return. */
async function visitRoute(page, route, cfg) {
  const label = route.label || route.path;
  try {
    const resp = await page.goto(`${cfg.baseUrl}${route.path}`, {
      waitUntil: cfg.waitUntil,
      timeout: cfg.navTimeoutMs,
    });
    await waitIdle(page, 8000);
    await page.waitForTimeout(cfg.pageDelayMs);
    await scrollToBottom(page, cfg.scrollPauseMs);
    await page.waitForTimeout(400);
    log(`${label} ✔ [${resp ? resp.status() : '?'}]`, '▶');
    return { name: route.name || route.path, label, path: route.path, ok: true, status: resp ? resp.status() : 0 };
  } catch (e) {
    log(`${label} failed: ${e.message}`, '⚠');
    return { name: route.name || route.path, label, path: route.path, ok: false, error: e.message };
  }
}

// ---------------------------------------------------------------------------
// Selector helpers + auth (login / auto-register)
// ---------------------------------------------------------------------------

const EMAIL_SELECTORS = ['#email', 'input[name="email"]', 'input[type="email"]', 'input[name="username"]'];
const PASSWORD_SELECTORS = ['#password', 'input[name="password"]', 'input[type="password"]'];
const NAME_SELECTORS = ['#name', 'input[name="name"]', 'input[autocomplete="name"]'];
const CONFIRM_SELECTORS = ['#password_confirmation', 'input[name="password_confirmation"]', 'input[name="confirmPassword"]', 'input[name="passwordConfirm"]'];
const SUBMIT_SELECTORS = [
  'button[type="submit"]',
  'input[type="submit"]',
  'form button:not([type="button"])',
  'button:has-text("Sign in")',
  'button:has-text("Log in")',
  'button:has-text("Login")',
];

async function fillFirst(page, selectors, value) {
  let lastErr = null;
  for (const sel of selectors) {
    try {
      const loc = page.locator(sel).first();
      await loc.waitFor({ state: 'visible', timeout: 2000 });
      await loc.fill(value);
      return true;
    } catch (e) {
      lastErr = e;
    }
  }
  throw new Error(`No visible field matched any of: ${selectors.join(', ')}`);
}

async function clickFirst(page, selectors) {
  let lastErr = null;
  for (const sel of selectors) {
    try {
      const loc = page.locator(sel).first();
      await loc.waitFor({ state: 'visible', timeout: 2000 });
      await loc.click({ timeout: 5000 });
      return true;
    } catch (e) {
      lastErr = e;
    }
  }
  throw lastErr || new Error(`No clickable element matched: ${selectors.join(', ')}`);
}

/**
 * Resolve credentials for an auth block from env vars named in the config.
 * Returns null when either var is unset — templates never ship defaults.
 */
function credentialsFor(auth) {
  if (!auth) return null;
  const emailEnv = auth.emailEnv || 'PW_EMAIL';
  const passwordEnv = auth.passwordEnv || 'PW_PASSWORD';
  const nameEnv = auth.nameEnv || 'PW_USER_NAME';
  const email = process.env[emailEnv];
  const password = process.env[passwordEnv];
  if (!email || !password) return null;
  return { email, password, name: process.env[nameEnv] || auth.testUserName || 'Test User' };
}

async function doLogin(page, { auth, creds, cfg }) {
  await page.goto(`${cfg.baseUrl}${auth.loginPath}`, {
    waitUntil: cfg.waitUntil,
    timeout: cfg.navTimeoutMs,
  });
  await waitIdle(page, 8000);
  await fillFirst(page, EMAIL_SELECTORS, creds.email);
  await fillFirst(page, PASSWORD_SELECTORS, creds.password);
  try {
    await clickFirst(page, SUBMIT_SELECTORS);
  } catch {
    await page.keyboard.press('Enter');
  }
  if (auth.successUrlContains) {
    await page.waitForURL(`**${auth.successUrlContains}**`, { timeout: 12000 }).catch(() => {});
  } else {
    await page.waitForTimeout(800);
  }
  await page.waitForTimeout(Math.min(cfg.pageDelayMs, 1000));
  if (auth.successUrlContains) return page.url().includes(auth.successUrlContains);
  return !page.url().includes(auth.loginPath);
}

async function doRegister(page, { auth, creds, cfg }) {
  const registerPath = auth.registerPath || '/register';
  await page.goto(`${cfg.baseUrl}${registerPath}`, {
    waitUntil: cfg.waitUntil,
    timeout: cfg.navTimeoutMs,
  });
  await waitIdle(page, 8000);
  const fields = auth.registerFields || {};
  if (fields.name !== false) {
    await fillFirst(page, NAME_SELECTORS, creds.name).catch(() => {});
  }
  await fillFirst(page, EMAIL_SELECTORS, creds.email);
  await fillFirst(page, PASSWORD_SELECTORS, creds.password);
  // Confirmation field is common but not universal — best effort only.
  await fillFirst(page, CONFIRM_SELECTORS, creds.password).catch(() => {});
  try {
    await clickFirst(page, SUBMIT_SELECTORS);
  } catch {
    await page.keyboard.press('Enter');
  }
  if (auth.successUrlContains) {
    await page.waitForURL(`**${auth.successUrlContains}**`, { timeout: 12000 }).catch(() => {});
  } else {
    await page.waitForTimeout(1000);
  }
  await page.waitForTimeout(Math.min(cfg.pageDelayMs, 1000));
  if (auth.successUrlContains) return page.url().includes(auth.successUrlContains);
  return !page.url().includes(registerPath);
}

// ---------------------------------------------------------------------------
// Dynamic route discovery (product/order detail pages)
// ---------------------------------------------------------------------------

/**
 * Expand routes that declare `discoverFrom` + `linkSelector` into concrete
 * routes by visiting the listing page and harvesting matching links.
 */
async function expandRoutes(page, routes, cfg) {
  const expanded = [];
  const failures = [];
  for (const route of routes) {
    if (!route.discoverFrom) {
      expanded.push(route);
      continue;
    }
    try {
      await page.goto(`${cfg.baseUrl}${route.discoverFrom}`, {
        waitUntil: cfg.waitUntil,
        timeout: cfg.navTimeoutMs,
      });
      await waitIdle(page, 8000);
      const links = page.locator(route.linkSelector || 'a[href]');
      const count = await links.count();
      const limit = route.limit || 1;
      let made = 0;
      for (let i = 0; i < count && made < limit; i++) {
        const href = await links.nth(i).getAttribute('href');
        if (!href) continue;
        try {
          const u = new URL(href, cfg.baseUrl);
          expanded.push({
            path: u.pathname + u.search,
            name: `${route.name}-${made + 1}`,
            label: `${route.label || route.name} ${made + 1}`,
          });
          made++;
        } catch {
          /* skip unparseable href */
        }
      }
      if (!made) {
        failures.push({
          name: route.name,
          label: route.label || route.name,
          path: route.path || route.discoverFrom,
          ok: false,
          error: `No links matched "${route.linkSelector}" on ${route.discoverFrom}`,
        });
      }
    } catch (e) {
      failures.push({
        name: route.name,
        label: route.label || route.name,
        path: route.discoverFrom,
        ok: false,
        error: e.message,
      });
    }
  }
  return { expanded, failures };
}

// ---------------------------------------------------------------------------
// Screenshot capture
// ---------------------------------------------------------------------------

async function captureRoute(page, route, groupName, outDir, cfg) {
  const ext = cfg.imageType === 'png' ? 'png' : 'jpg';
  const file = `${route.name}.${ext}`;
  const fp = path.join(outDir, file);
  const label = route.label || route.name;
  try {
    const resp = await page.goto(`${cfg.baseUrl}${route.path}`, {
      waitUntil: cfg.waitUntil,
      timeout: cfg.navTimeoutMs,
    });
    await waitIdle(page, 10000);
    await page.waitForTimeout(cfg.pageDelayMs);
    await scrollToBottom(page, cfg.scrollPauseMs);
    await page.waitForTimeout(300);
    const opts = { path: fp, fullPage: cfg.fullPage };
    if (cfg.imageType !== 'png') opts.quality = cfg.imageQuality;
    await page.screenshot(opts);
    log(`${label} → ${groupName}/${file}`, '✔');
    return {
      group: groupName,
      name: route.name,
      label,
      path: route.path,
      ok: true,
      status: resp ? resp.status() : 0,
      file: `${groupName}/${file}`,
    };
  } catch (e) {
    log(`${label} failed: ${e.message}`, '⚠');
    return { group: groupName, name: route.name, label, path: route.path, ok: false, error: e.message };
  }
}

// ---------------------------------------------------------------------------
// Group walker shared by screenshots.cjs and videos.cjs
// ---------------------------------------------------------------------------

/**
 * Walk every configured group: capture `captureBeforeLogin` routes in an
 * anonymous context, log in (auto-register as fallback), then capture the
 * rest. `capture(page, route, groupName, groupDir, cfg)` is supplied by the
 * entrypoint (screenshot vs. video visit); `contextOptions(groupName, group)`
 * may add e.g. recordVideo. Returns { resultsByGroup, videos, outputDirAbs }.
 */
async function walkGroups({ chromium, cfg, capture, contextOptions }) {
  await waitForServer(cfg.baseUrl, cfg.health);

  const resultsByGroup = {};
  const videos = [];
  const videoDirAbs = path.join(cfg.outputDirAbs, 'videos');
  let browser = null;

  const runCaptures = async (page, routes, groupName, groupDir, groupResults) => {
    if (!routes.length) return;
    const { expanded, failures } = await expandRoutes(page, routes, cfg);
    for (const f of failures) groupResults.push({ group: groupName, ...f });
    for (const route of expanded) {
      try {
        const res = await capture(page, route, groupName, groupDir, cfg);
        if (res) groupResults.push({ group: groupName, ...res });
      } catch (e) {
        groupResults.push({
          group: groupName,
          name: route.name,
          label: route.label || route.name,
          path: route.path,
          ok: false,
          error: e.message,
        });
      }
    }
  };

  try {
    browser = await chromium.launch(launchOptions());
    for (const [groupName, group] of Object.entries(cfg.groups)) {
      log(`—— Group "${groupName}" ——`, '◆');
      const groupDir = path.join(cfg.outputDirAbs, groupName);
      ensureDir(groupDir);
      const groupResults = [];
      resultsByGroup[groupName] = groupResults;

      const extra = contextOptions ? contextOptions(groupName, group, cfg) : {};
      const ctxOpts = { ...baseContextOptions(cfg), ...extra };
      const wantsVideo = !!ctxOpts.recordVideo;
      if (wantsVideo) ensureDir(videoDirAbs);

      const context = await browser.newContext(ctxOpts);
      const page = await context.newPage();
      page.setDefaultTimeout(cfg.navTimeoutMs);
      // Resolve the video path AFTER close (below): page.video().path() may
      // throw while the page is open, and the .webm is only flushed on close.

      const routes = group.routes || [];
      try {
        // 1) Pre-login captures (login/register pages themselves)
        await runCaptures(page, routes.filter((r) => r.captureBeforeLogin), groupName, groupDir, groupResults);

        // 2) Authenticate this group if configured
        if (group.auth) {
          const creds = credentialsFor(group.auth);
          if (!creds) {
            const emailEnv = group.auth.emailEnv || 'PW_EMAIL';
            const passwordEnv = group.auth.passwordEnv || 'PW_PASSWORD';
            const msg = `Missing credentials: set ${emailEnv} and ${passwordEnv} in the environment (or .env)`;
            log(`${groupName}: ${msg} — continuing anonymously`, '⚠');
            groupResults.push({
              group: groupName, name: '__login', label: 'Login', path: group.auth.loginPath || '',
              ok: false, error: msg,
            });
          } else {
            log(`Logging in as ${group.auth.loginPath} (${creds.email})...`, '🔐');
            let ok = false;
            try {
              ok = await doLogin(page, { auth: group.auth, creds, cfg });
            } catch (e) {
              log(`Login attempt errored: ${e.message}`, '⚠');
            }
            if (!ok && group.auth.autoRegister !== false) {
              log('Login failed — attempting auto-register...', '⚠');
              try {
                await doRegister(page, { auth: group.auth, creds, cfg });
                ok = await doLogin(page, { auth: group.auth, creds, cfg }).catch(() => false);
                log(ok ? 'Registered + logged in ✔' : 'Registration uncertain', ok ? '✔' : '⚠');
              } catch (e) {
                log(`Registration failed: ${e.message}`, '⚠');
              }
            }
            if (!ok) log('Login may have failed — protected pages may redirect', '⚠');
          }
        }

        // 3) Remaining routes in the (possibly authenticated) session
        await runCaptures(page, routes.filter((r) => !r.captureBeforeLogin), groupName, groupDir, groupResults);
      } catch (e) {
        groupResults.push({
          group: groupName, name: '__group', label: groupName, path: '',
          ok: false, error: e.message,
        });
      } finally {
        await page.close().catch(() => {});
        await context.close().catch(() => {});
      }

      // 4) Finalize this group's session video, if any. The .webm is only
      // flushed once the page/context closed, so resolve its path now and
      // fall back to any freshly written *.webm in the video dir.
      if (wantsVideo) {
        await sleep(300);
        const targetName = (cfg.videoFileNames && cfg.videoFileNames[groupName]) || `${groupName}-session.webm`;
        const target = path.join(videoDirAbs, targetName);
        try {
          if (fs.existsSync(videoDirAbs)) {
            const candidates = fs
              .readdirSync(videoDirAbs)
              .filter((f) => f.endsWith('.webm') && path.join(videoDirAbs, f) !== target)
              .map((f) => path.join(videoDirAbs, f));
            if (candidates.length) {
              const newest = candidates.sort((a, b) => fs.statSync(b).mtimeMs - fs.statSync(a).mtimeMs)[0];
              try {
                fs.renameSync(newest, target);
              } catch {
                fs.copyFileSync(newest, target);
                try { fs.unlinkSync(newest); } catch { /* leave copy */ }
              }
              if (fs.existsSync(target)) videos.push(target);
            }
          }
        } catch (e) {
          log(`Could not rename video for group "${groupName}": ${e.message}`, '⚠');
        }
      }
    }
  } finally {
    if (browser) await browser.close().catch(() => {});
  }

  return { resultsByGroup, videos, outputDirAbs: cfg.outputDirAbs, videoDirAbs };
}

// ---------------------------------------------------------------------------
// Gallery (single shared builder — replaces the two originals)
// ---------------------------------------------------------------------------

function buildGallery(resultsByGroup, outputDir, title = 'Playwright Captures') {
  ensureDir(outputDir);
  const groups = Object.entries(resultsByGroup);
  const all = groups.flatMap(([, rs]) => rs);
  const okCount = all.filter((r) => r.ok).length;
  const now = new Date().toLocaleString('en-US', { hour12: false });

  const renderCards = (rs) =>
    rs
      .map((r) => {
        const label = escapeHtml(r.label || r.name);
        if (r.ok && r.file) {
          return `<figure class="card"><a href="#" onclick="openLightbox(event,'${escapeHtml(r.file)}','${label}')">` +
            `<img src="${escapeHtml(r.file)}" alt="${label}" loading="lazy"></a>` +
            `<figcaption>${label}<span>${escapeHtml(r.path || '')}</span></figcaption></figure>`;
        }
        return `<figure class="card failed"><figcaption>${label}<span>${escapeHtml(r.path || '')}</span>` +
          `<span class="err">${escapeHtml(r.error || 'capture failed')}</span></figcaption></figure>`;
      })
      .join('\n');

  const sections = groups
    .map(
      ([name, rs]) =>
        `<section><div class="section-head"><h2>${escapeHtml(name)}</h2><span class="cnt">${rs.length}</span></div>` +
        `<div class="grid">${renderCards(rs)}</div></section>`
    )
    .join('\n');

  const html = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${escapeHtml(title)} — Gallery</title>
<style>
:root{--bg:#0b0f17;--panel:#131a29;--border:#24304d;--text:#e8edf7;--muted:#8b98b4;--accent:#6ea8ff}
*{box-sizing:border-box}body{margin:0;font-family:system-ui,Segoe UI,Roboto,sans-serif;background:var(--bg);color:var(--text)}
.container{max-width:1280px;margin:auto;padding:32px 20px 64px}
header{text-align:center}h1{margin:.2em 0;font-size:2rem}h1 span{color:var(--accent)}
.stats{display:flex;gap:12px;justify-content:center;flex-wrap:wrap;margin:18px 0 8px}
.stat{background:var(--panel);border:1px solid var(--border);border-radius:12px;padding:10px 18px;min-width:110px}
.stat .num{font-size:1.4rem;font-weight:700}.stat .lbl{color:var(--muted);font-size:.8rem}
.section{margin-top:36px}.section-head{display:flex;align-items:baseline;gap:10px;border-bottom:1px solid var(--border);padding-bottom:6px}
.section-head h2{margin:0;font-size:1.25rem;text-transform:capitalize}.cnt{color:var(--muted);font-size:.85rem}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(260px,1fr));gap:16px;margin-top:16px}
.card{margin:0;background:var(--panel);border:1px solid var(--border);border-radius:12px;overflow:hidden}
.card img{width:100%;height:180px;object-fit:cover;object-position:top;display:block}
.card figcaption{padding:10px 12px;font-size:.9rem}.card figcaption span{display:block;color:var(--muted);font-size:.78rem;margin-top:2px}
.card.failed figcaption .err{color:#ff8f8f}
footer{text-align:center;color:var(--muted);margin-top:48px;font-size:.85rem}
.lb{display:none;position:fixed;inset:0;background:rgba(3,6,12,.92);z-index:50;align-items:center;justify-content:center;flex-direction:column}
.lb.open{display:flex}.lb img{max-width:94vw;max-height:86vh;border-radius:10px}
.lb-title{color:#fff;margin-bottom:12px}.lb-hint{color:var(--muted);font-size:.8rem;margin-top:10px}
</style></head><body>
<div class="container">
<header><h1>${escapeHtml(title)} <span>Gallery</span></h1>
<p>Automated captures — ${escapeHtml(now)}</p>
<div class="stats">
<div class="stat"><div class="num">${all.length}</div><div class="lbl">Total</div></div>
<div class="stat"><div class="num">${okCount}</div><div class="lbl">Captured</div></div>
<div class="stat"><div class="num">${all.length - okCount}</div><div class="lbl">Failed</div></div>
</div></header>
${sections}
<footer>Generated automatically by the playwright-automations skill templates • ${escapeHtml(now)}</footer>
</div>
<div class="lb" id="lb" onclick="closeLightbox()"><div class="lb-title" id="lbTitle"></div><img id="lbImg" alt=""><div class="lb-hint">Click or press Esc to close</div></div>
<script>
function openLightbox(e,src,title){e.preventDefault();var lb=document.getElementById('lb');document.getElementById('lbImg').src=src;document.getElementById('lbTitle').textContent=title;lb.classList.add('open');}
function closeLightbox(){document.getElementById('lb').classList.remove('open');}
document.addEventListener('keydown',function(e){if(e.key==='Escape')closeLightbox();});
</script>
</body></html>`;

  const galleryPath = path.join(outputDir, 'gallery.html');
  fs.writeFileSync(galleryPath, html, 'utf8');
  return galleryPath;
}

// ---------------------------------------------------------------------------
// JSON + Markdown test reports (from admin-crud-test.cjs saveLogs)
// ---------------------------------------------------------------------------

function writeReports(results, reportDir, { fileBase = 'api-crud-test', title = 'API CRUD Test', baseUrl = '', meta = {} } = {}) {
  ensureDir(reportDir);
  const passed = results.filter((r) => r.passed).length;
  const failed = results.length - passed;
  const startedAt = (results[0] && results[0].timestamp) || new Date().toISOString();
  const finishedAt = new Date().toISOString();
  const summary = {
    suite: title,
    base_url: baseUrl,
    ...meta,
    started_at: startedAt,
    finished_at: finishedAt,
    total: results.length,
    passed,
    failed,
    pass_rate: results.length ? `${((passed / results.length) * 100).toFixed(1)}%` : '0%',
    results,
  };

  const jsonPath = path.join(reportDir, `${fileBase}.json`);
  fs.writeFileSync(jsonPath, JSON.stringify(summary, null, 2), 'utf8');

  const md = [];
  md.push(`# ${title} Report`, '');
  md.push(`- **Base URL:** \`${baseUrl}\``);
  md.push(`- **Started:** ${startedAt}`);
  md.push(`- **Finished:** ${finishedAt}`);
  md.push(`- **Total:** ${results.length} | **Passed:** ${passed} | **Failed:** ${failed} | **Rate:** ${summary.pass_rate}`, '');
  md.push(`| # | Test | Status | Code | Duration | Details |`);
  md.push(`|---|------|--------|------|----------|---------|`);
  results.forEach((r, i) => {
    const details = r.details ? JSON.stringify(r.details).replace(/\|/g, '\\|').slice(0, 160) : '';
    md.push(`| ${i + 1} | ${String(r.test).replace(/\|/g, '\\|')} | ${r.passed ? 'PASS' : 'FAIL'} | ${r.status} | ${r.duration_ms}ms | ${details} |`);
  });
  md.push('', '## Summary');
  md.push(failed === 0 ? `All ${passed} tests passed.` : `${failed} of ${results.length} tests failed — check the JSON report for details.`);
  md.push('', `JSON: \`${fileBase}.json\``);

  const mdPath = path.join(reportDir, `${fileBase}.md`);
  fs.writeFileSync(mdPath, md.join('\n'), 'utf8');
  return { jsonPath, mdPath, summary };
}

export {
  ensureDir,
  log,
  sleep,
  resolveFrom,
  escapeHtml,
  loadConfig,
  normalizeConfig,
  ping,
  waitForServer,
  launchOptions,
  baseContextOptions,
  scrollToBottom,
  waitIdle,
  visitRoute,
  fillFirst,
  clickFirst,
  credentialsFor,
  doLogin,
  doRegister,
  expandRoutes,
  captureRoute,
  walkGroups,
  buildGallery,
  writeReports,
  EMAIL_SELECTORS,
  PASSWORD_SELECTORS,
  NAME_SELECTORS,
  CONFIRM_SELECTORS,
  SUBMIT_SELECTORS,
};
