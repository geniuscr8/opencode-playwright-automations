#!/usr/bin/env node
// validate.mjs — dependency-free bundle validation (Node >= 18).
// Checks: JS syntax (node --check via child_process), JSON templates parse,
// package/plugin version parity, README anchor sanity, and forbidden-path
// artifact guards. Wired into `npm run validate` and CI.
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const errors = [];
const fail = (msg) => errors.push(msg);

function walk(dir, out = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (entry.name === '.git' || entry.name === 'node_modules') continue;
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) walk(full, out);
    else if (entry.isFile()) out.push(full);
  }
  return out;
}

// 1) Syntax: every shipped .js/.cjs/.mjs
const jsFiles = walk(root).filter((f) => /\.(js|cjs|mjs)$/.test(f));
for (const file of jsFiles) {
  try {
    execFileSync(process.execPath, ['--check', file], { stdio: 'pipe' });
  } catch (e) {
    fail(`syntax: ${path.relative(root, file)} — ${String(e.stderr || e.message).trim().split('\n')[0]}`);
  }
}

// 2) JSON templates + manifests parse
const jsonFiles = [
  'package.json',
  'plugin.json',
  'skills/playwright-automations/assets/templates/playwright.config.example.json',
  'skills/playwright-automations/assets/templates/routes.example.json',
].map((p) => path.join(root, p));
for (const file of jsonFiles) {
  try {
    JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch (e) {
    fail(`json: ${path.relative(root, file)} — ${e.message}`);
  }
}

// 3) Version parity (package.json.version === plugin.json.version)
try {
  const pkg = JSON.parse(fs.readFileSync(path.join(root, 'package.json'), 'utf8'));
  const plug = JSON.parse(fs.readFileSync(path.join(root, 'plugin.json'), 'utf8'));
  if (pkg.version !== plug.version) {
    fail(`version parity: package.json=${pkg.version} plugin.json=${plug.version}`);
  }
  if (!pkg.license) fail('package.json: missing license field');
} catch (e) {
  fail(`manifests: ${e.message}`);
}

// 4) Required release files
for (const rel of ['LICENSE', 'README.md', 'CHANGELOG.md', 'setup.sh', 'setup.ps1', 'install-plugin.sh']) {
  if (!fs.existsSync(path.join(root, rel))) fail(`missing required file: ${rel}`);
}

// 5) Forbidden artifacts must never ship
for (const file of walk(root)) {
  const rel = path.relative(root, file);
  if (/\.(jpg|jpeg|png|webm)$/i.test(rel) && !/assets\/(logo|icon)/i.test(rel)) {
    fail(`generated artifact in bundle: ${rel}`);
  }
  if (/(^|\/)\.env$/.test(rel)) fail(`secret file in bundle: ${rel}`);
}

// 6) README anchor sanity (GitHub-style slugs, simplified)
const readmePath = path.join(root, 'README.md');
if (fs.existsSync(readmePath)) {
  const readme = fs.readFileSync(readmePath, 'utf8');
  const slugs = new Set();
  for (const line of readme.split('\n')) {
    const m = line.match(/^#{1,6}\s+(.+?)\s*$/);
    if (m) slugs.add(m[1].trim().toLowerCase().replace(/[^a-z0-9 _-]/g, '').replace(/ /g, '-'));
  }
  for (const [, anchor] of readme.matchAll(/\]\(#([^)]+)\)/g)) {
    if (!slugs.has(anchor)) fail(`README anchor target missing: #${anchor}`);
  }
}

if (errors.length) {
  console.error(`Validation FAILED (${errors.length} problem(s)):`);
  for (const e of errors) console.error(`  - ${e}`);
  process.exit(1);
}
console.log(`Validation OK: ${jsFiles.length} JS files syntax-checked, ${jsonFiles.length} JSON files parsed, versions in parity, README anchors resolve, no forbidden artifacts.`);
