// opencode-playwright-automations — server part of the bundled plugin.
//
// Registers the bundled `playwright-automations` skill (SKILL.md +
// references + CJS/ESM/Laravel templates under skills/playwright-automations/)
// and exposes one tool to scaffold the templates into a target project.
//
// Plain ESM JavaScript (no build step) so the bundle loads as-is on
// Android/Bionic as well as desktop: reference it from opencode.json(c)
// via `plugins: ["./opencode-playwright-automations"]` or publish to npm.
import fs from "node:fs"
import path from "node:path"
import { fileURLToPath } from "node:url"

// Resolve the SDK defensively: OpenCode bundles @opencode/plugin at runtime,
// but a bare `npm pack`/standalone checkout may not have it installed.
// Falls back to plain values so setup() still registers the skill+tool.
let Plugin, Skill
try {
  ;({ Plugin, Skill } = await import("@opencode/plugin"))
} catch {
  Plugin = {
    define: (def) => def,
  }
  Skill = undefined
}

const SKILL_ID = "playwright-automations"
const skillDir = fileURLToPath(new URL("../skills/playwright-automations/", import.meta.url))
const skillFile = path.join(skillDir, "SKILL.md")

function stripFrontmatter(md) {
  if (!md.startsWith("---")) return md
  const end = md.indexOf("\n---", 3)
  if (end === -1) return md
  const after = md.indexOf("\n", end + 1)
  return after === -1 ? "" : md.slice(after + 1).trimStart()
}

function skillId(value) {
  try {
    return Skill?.ID?.make ? Skill.ID.make(value) : value
  } catch {
    return value
  }
}

function skillName(value) {
  try {
    return Skill?.Name?.make ? Skill.Name.make(value) : value
  } catch {
    return value
  }
}

function skillPath(value) {
  try {
    return Skill?.Info?.fields?.path?.make ? Skill.Info.fields.path.make(value) : value
  } catch {
    return value
  }
}

export default Plugin.define({
  id: SKILL_ID,
  async setup(ctx) {
    // Load the bundled SKILL.md before registering so the transform
    // callback stays synchronous and cheap.
    let content = ""
    try {
      content = stripFrontmatter(fs.readFileSync(skillFile, "utf8"))
    } catch (e) {
      console.warn(`[playwright-automations] could not read ${skillFile}: ${e.message}`)
    }

    await ctx.skill.transform((editor) => {
      editor.add({
        id: skillId(SKILL_ID),
        name: skillName("Playwright Automations"),
        description:
          "Config-driven Playwright automation for any web project — screenshots with gallery, session videos, and API CRUD smoke tests. CJS/ESM templates plus Laravel helpers. Use for script-based Playwright capture/testing; use chrome-devtools skill for interactive DevTools debugging.",
        path: skillPath(skillFile),
        content,
      })
    })

    await ctx.tool.transform((editor) => {
      editor.namespace({
        name: "playwright_automations",
        description: "Scaffold Playwright automation templates into a target project",
      })
      editor.add({
        name: "scaffold",
        description:
          "Copy the playwright-automations templates (screenshots/videos/api-crud entrypoints + shared lib/core) into a target directory, in the CJS or ESM variant. Refuses to overwrite existing files unless overwrite=true. Then create playwright.config.json from assets/templates/playwright.config.example.json.",
        input: {
          type: "object",
          properties: {
            targetDir: {
              type: "string",
              description: "Directory to copy templates into, e.g. the project's e2e/ folder (absolute or relative to the working directory)",
            },
            variant: {
              type: "string",
              enum: ["cjs", "esm"],
              description: "Module variant: cjs for CommonJS projects, esm for \"type\": \"module\" projects",
            },
            overwrite: {
              type: "boolean",
              description: "Replace existing files instead of refusing (default false)",
            },
          },
          required: ["targetDir", "variant"],
          additionalProperties: false,
        },
        execute: async (input) => {
          const variant = input.variant === "esm" ? "esm" : "cjs"
          const srcRoot = path.join(skillDir, "assets", "templates", variant)
          const destRoot = path.resolve(String(input.targetDir || ""))
          if (!fs.existsSync(srcRoot)) {
            return { content: `Template variant not found in bundle: ${srcRoot}` }
          }
          const copied = []
          const skipped = []
          const walk = (dir, rel) => {
            for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
              const src = path.join(dir, entry.name)
              const dest = path.join(destRoot, rel, entry.name)
              if (entry.isDirectory()) {
                walk(src, path.join(rel, entry.name))
              } else if (entry.isFile()) {
                if (fs.existsSync(dest) && !input.overwrite) {
                  skipped.push(path.join(rel, entry.name))
                  continue
                }
                fs.mkdirSync(path.dirname(dest), { recursive: true })
                fs.copyFileSync(src, dest)
                copied.push(path.join(rel, entry.name))
              }
            }
          }
          walk(srcRoot, "")
          const lines = [
            `Scaffolded playwright-automations templates (${variant}) into ${destRoot}:`,
            ...copied.map((f) => `  + ${f}`),
          ]
          if (skipped.length) {
            lines.push(`Skipped (already exist, pass overwrite to replace):`)
            skipped.forEach((f) => lines.push(`  ! ${f}`))
          }
          lines.push(
            "",
            "Next: copy playwright.config.example.json to playwright.config.json in the project,",
            "fill in groups/auth from source discovery, set credentials via .env, then run:",
            "  node e2e/screenshots.cjs | node e2e/videos.cjs | node e2e/api-crud.cjs"
          )
          return { content: lines.join("\n") }
        },
      })
    })
  },
})
