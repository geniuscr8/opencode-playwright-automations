#!/usr/bin/env node
'use strict';
/**
 * Generic API CRUD smoke test (config-driven, no browser needed).
 *
 * Logs in, then per configured resource: create -> list -> update ->
 * delete (cleanup), then logout + post-logout auth check. Writes JSON
 * and Markdown reports (test-results/logs/api-crud-test.{json,md} by
 * default, configurable via api.reportDir).
 *
 * SAFETY: mutating calls (POST/PUT/PATCH/DELETE) run ONLY with explicit
 * opt-in: PW_ALLOW_MUTATION=1, --allow-mutation, or api.allowMutation.
 * Without it the test is read-only (login + GET list checks). Never run
 * mutating mode against production.
 *
 * Usage:
 *   node e2e/api-crud.cjs [--config=path] [--allow-mutation]
 *   PW_ALLOW_MUTATION=1 ADMIN_EMAIL=... ADMIN_PASSWORD=... node e2e/api-crud.cjs
 */
const {
  loadConfig,
  normalizeConfig,
  log,
  resolveFrom,
  writeReports,
} = require('./lib/core.cjs');

const { raw, configDir } = loadConfig();
const cfg = normalizeConfig(raw, configDir);
const api = raw.api;

if (!api) {
  console.error(
    'Fatal: no "api" section in playwright.config.json.\n' +
      'See references/config-schema.md (API CRUD section) in the playwright-automations skill.'
  );
  process.exit(1);
}

const allowMutation =
  process.env.PW_ALLOW_MUTATION === '1' ||
  process.argv.includes('--allow-mutation') ||
  api.allowMutation === true;

const BASE_PATH = (api.basePath || '').replace(/\/$/, '');
const API = `${cfg.baseUrl}${BASE_PATH.startsWith('/') || !BASE_PATH ? BASE_PATH : '/' + BASE_PATH}`;

const loginCfg = api.login || null;
const loginEmailEnv = (loginCfg && loginCfg.emailEnv) || 'ADMIN_EMAIL';
const loginPasswordEnv = (loginCfg && loginCfg.passwordEnv) || 'ADMIN_PASSWORD';
const LOGIN_EMAIL = process.env[loginEmailEnv] || '';
const LOGIN_PASSWORD = process.env[loginPasswordEnv] || '';

const results = [];
let token = null;
let passed = 0;
let failed = 0;

async function apiCall(method, p, body, auth = true) {
  const headers = { 'Content-Type': 'application/json', Accept: 'application/json' };
  if (auth && token) headers.Authorization = `Bearer ${token}`;
  const res = await fetch(`${API}${p}`, {
    method,
    headers,
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let json = null;
  try {
    json = text ? JSON.parse(text) : null;
  } catch {
    json = { raw: text.slice(0, 500) };
  }
  return { status: res.status, ok: res.ok, json };
}

function record(name, ok, status, duration, details) {
  const entry = {
    test: name,
    passed: ok,
    status,
    duration_ms: duration,
    timestamp: new Date().toISOString(),
    details,
  };
  results.push(entry);
  if (ok) passed++;
  else failed++;
  console.log(`[${ok ? 'PASS' : 'FAIL'}] ${name} -> ${status} (${duration}ms)${details ? ' ' + JSON.stringify(details).slice(0, 180) : ''}`);
  return ok;
}

async function runTest(name, fn) {
  const start = Date.now();
  try {
    const { ok, status, details } = await fn();
    record(name, ok, status, Date.now() - start, details);
    return ok;
  } catch (e) {
    record(name, false, 0, Date.now() - start, { error: e.message });
    return false;
  }
}

function getByPath(obj, dotPath) {
  if (!obj || !dotPath) return undefined;
  return dotPath.split('.').reduce((acc, k) => (acc == null ? undefined : acc[k]), obj);
}

function applyTemplate(value, ts) {
  const rand = String(Math.floor(100000 + Math.random() * 900000));
  if (typeof value === 'string') {
    return value
      .replaceAll('{{ts}}', String(ts))
      .replaceAll('{{rand}}', rand)
      .replaceAll('{{iso}}', new Date(ts).toISOString());
  }
  if (Array.isArray(value)) return value.map((v) => applyTemplate(v, ts));
  if (value && typeof value === 'object') {
    const out = {};
    for (const [k, v] of Object.entries(value)) out[k] = applyTemplate(v, ts);
    return out;
  }
  return value;
}

function extractId(json, resource) {
  const candidates = [];
  if (resource.idPath) candidates.push(resource.idPath);
  candidates.push('id', 'data.id');
  const singular = String(resource.name || '').replace(/ies$/, 'y').replace(/s$/, '');
  if (singular) candidates.push(`${singular}.id`, `data.${singular}.id`);
  for (const c of candidates) {
    const v = getByPath(json, c);
    if (v !== undefined && v !== null) return v;
  }
  return null;
}

function listData(json) {
  if (Array.isArray(json)) return json;
  if (json && Array.isArray(json.data)) return json.data;
  return null;
}

function saveAndExitCode() {
  const reportDir = resolveFrom(configDir, api.reportDir || 'test-results/logs');
  const { jsonPath, mdPath, summary } = writeReports(results, reportDir, {
    fileBase: 'api-crud-test',
    title: api.title || 'API CRUD Test',
    baseUrl: API,
    meta: { allow_mutation: allowMutation, login_user: LOGIN_EMAIL || undefined },
  });
  log(`JSON log: ${jsonPath}`, '▣');
  log(`MD log:   ${mdPath}`, '▣');
  log(`Done: ${summary.passed} passed, ${summary.failed} failed (${summary.pass_rate})`, '▣');
  if (failed > 0) process.exitCode = 1;
}

async function main() {
  console.log(`\n=== ${api.title || 'API CRUD Test'} ===`);
  console.log(`Base: ${API}`);
  console.log(`Mutation: ${allowMutation ? 'ENABLED' : 'disabled (read-only; set PW_ALLOW_MUTATION=1 to enable)'}\n`);
  if (!allowMutation) log('Read-only mode: create/update/delete checks will be skipped.', '⚠');

  // 1. Login (if configured)
  if (loginCfg) {
    if (!LOGIN_EMAIL || !LOGIN_PASSWORD) {
      console.error(`\n[ABORT] Missing credentials: set ${loginEmailEnv} and ${loginPasswordEnv}.`);
      record('Login', false, 0, 0, { error: `missing env ${loginEmailEnv}/${loginPasswordEnv}` });
      saveAndExitCode();
      process.exit(1);
    }
    await runTest('Login', async () => {
      const r = await apiCall(
        'POST',
        loginCfg.path || '/login',
        { email: LOGIN_EMAIL, password: LOGIN_PASSWORD, ...(loginCfg.extra || {}) },
        false
      );
      if (r.ok) token = getByPath(r.json, loginCfg.tokenField || 'token') || (r.json && r.json.token) || null;
      return { ok: r.ok && !!token, status: r.status, details: { role: getByPath(r.json, 'user.role') } };
    });
    if (!token) {
      console.error('\n[ABORT] No auth token returned — check credentials and that the test account exists.\n');
      saveAndExitCode();
      process.exit(1);
    }
  }

  // 2. Per-resource CRUD
  for (const resource of api.resources || []) {
    const ts = Date.now();
    let id = null;

    if (allowMutation) {
      await runTest(`POST ${resource.path} (create ${resource.name})`, async () => {
        const r = await apiCall('POST', resource.path, applyTemplate(resource.payload || {}, ts));
        if (r.ok) id = extractId(r.json, resource);
        return { ok: r.ok, status: r.status, details: { id } };
      });
    } else {
      log(`Skipping create for ${resource.name} (read-only mode)`, '·');
    }

    await runTest(`GET ${resource.path} (list ${resource.name})`, async () => {
      const r = await apiCall('GET', resource.path);
      const data = listData(r.json);
      let ok = r.ok;
      if (resource.expectListArray) ok = ok && Array.isArray(data);
      if (!id && data && data.length && resource.idFromListFirst) {
        id = extractId(data[0], resource) || data[0].id || null;
      }
      return {
        ok,
        status: r.status,
        details: { count: Array.isArray(data) ? data.length : undefined, id },
      };
    });

    if (allowMutation && id) {
      const method = resource.updateMethod || 'PUT';
      await runTest(`${method} ${resource.path}/{id} (update ${resource.name})`, async () => {
        const r = await apiCall(method, `${resource.path}/${id}`, applyTemplate(resource.updatePayload || resource.payload || {}, ts));
        return { ok: r.ok, status: r.status };
      });
    }

    if (allowMutation && id && resource.cleanup !== false) {
      await runTest(`DELETE ${resource.path}/{id} (cleanup ${resource.name})`, async () => {
        const r = await apiCall('DELETE', `${resource.path}/${id}`);
        return { ok: r.ok, status: r.status };
      });
    }
  }

  // 3. Optional follow-up checks (e.g. dashboard after login)
  for (const check of api.checks || []) {
    await runTest(check.name || `GET ${check.path}`, async () => {
      const r = await apiCall(check.method || 'GET', check.path);
      const expect = check.expectStatus || [200];
      return { ok: expect.includes(r.status), status: r.status, details: { expected: expect } };
    });
  }

  // 4. Logout + post-logout auth check
  if (api.logoutPath) {
    await runTest(`POST ${api.logoutPath} (logout)`, async () => {
      const r = await apiCall('POST', api.logoutPath, {});
      return { ok: r.ok, status: r.status };
    });
    token = null;
    if (api.checkAfterLogoutPath) {
      await runTest(`GET ${api.checkAfterLogoutPath} after logout (should fail)`, async () => {
        const r = await apiCall('GET', api.checkAfterLogoutPath);
        return {
          ok: r.status === 401 || r.status === 403,
          status: r.status,
          details: { expected: '401/403' },
        };
      });
    }
  }

  saveAndExitCode();
}

main().catch((e) => {
  console.error('Fatal:', e);
  process.exit(1);
});
