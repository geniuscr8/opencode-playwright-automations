# CJS vs ESM template variants

The skill ships byte-for-byte parallel implementations in
`assets/templates/cjs/` (`.cjs`) and `assets/templates/esm/` (`.mjs`).
Behavior is identical; only module syntax differs.

## Choosing

| Target project | Variant | Why |
|---|---|---|
| No `"type"` field, or `"type": "commonjs"` in `package.json` | `cjs/` | `.js` defaults to CommonJS; explicit `.cjs` also works under ESM packages |
| `"type": "module"` | `esm/` | `.js` is ESM there; `.mjs` guarantees ESM anywhere |
| No `package.json` (standalone scripts) | either | `cjs/` is the safer default for copy-paste `node script.cjs` usage |

Detection: read the target's `package.json` first (SKILL.md step 1). When in
doubt, `cjs/` still runs inside an ESM project because the `.cjs` extension
pins CommonJS — the reverse (`.mjs` in a CJS project) also works. The real
constraint is consistency within the copied set.

## Differences (complete list)

- Requires → imports: `const { chromium } = require('playwright')` →
  `import { chromium } from 'playwright'`; `require('./lib/core.cjs')` →
  `import { ... } from './lib/core.mjs'`.
- `module.exports = { ... }` → `export { ... }` in `lib/core.*`.
- `__dirname` shim in ESM core:
  `const __dirname = path.dirname(fileURLToPath(import.meta.url))`.
- ESM entrypoints use no top-level await (same IIFE shape as CJS), so the
  files can be diffed line-for-line.

## Maintaining parity

When patching a copied template in a target project, patch only that copy.
When patching the skill's own templates, apply the identical change to both
variants. A quick parity check: `diff` the two `lib/core.*` files — expected
differences are only the lines above.
