#!/bin/sh
# setup.sh — Cross-platform auto-setup for opencode-playwright-automations.
#
# POSIX/macOS/Linux/Android (OpenCode/Termux) installer. Windows users:
# use setup.ps1 instead. This script never reads, prints, or invents
# credentials; project secrets belong in a gitignored .env you fill in.
#
# Examples:
#   sh setup.sh --help
#   sh setup.sh --scope global
#   sh setup.sh --scope project --project-dir /path/to/app
#   sh setup.sh --scope project --project-dir /path/to/app --create-env
#   sh setup.sh --scope global --scaffold --project-dir /path/to/app --dry-run
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BUNDLE_VERSION=$(sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$SCRIPT_DIR/package.json" 2>/dev/null | head -n 1)
[ -n "${BUNDLE_VERSION:-}" ] || BUNDLE_VERSION="unknown"

SCOPE="global"
PROJECT_DIR=""
TARGET_DIR=""
VARIANT="auto"
SCAFFOLD="-1"
REGISTER_PLUGIN="1"
SKILL_ONLY="0"
INSTALL_DEPS="1"
BROWSER="auto"
RUNTIME="auto"
CREATE_ENV="0"
FORCE="0"
DRY_RUN="0"
RELOAD="1"
BASE_URL=""
CONFIG_DIR_OVERRIDE=""

info() { printf '%s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage: sh setup.sh [options]

Install the playwright-automations skill and (optionally) the bundled
OpenCode plugin, scaffold CJS/ESM Playwright templates into a target
project, and install the Playwright driver/browser. Safe by default:
existing files are never overwritten unless --force is given, and no
credentials are created or printed.

Scope:
  --scope global|project        Install target (default: global)
  --project-dir DIR             Project root (default: current directory
                                for project scope / scaffolding)
  --target-dir DIR              Template destination (default: <project>/e2e)
  --config-dir DIR              OpenCode config dir override
                                (default: $OPENCODE_CONFIG_DIR, else
                                 $XDG_CONFIG_HOME/opencode, else
                                 ~/.config/opencode)

Scaffolding and modules:
  --scaffold                    Copy templates + example config into the
                                project (default: on for project scope)
  --no-scaffold                 Do not copy templates into the project
  --variant auto|cjs|esm        Template variant (default: auto-detect
                                from package.json "type"; cjs otherwise)
  --create-env                  Also create a blank project .env from
                                .env.example (never overwrites)

Plugin / skill:
  --register-plugin             Install + register the plugin part
                                (default: on for global scope)
  --no-register-plugin          Install the skill only
  --skill-only                  Alias for --no-register-plugin

Dependencies:
  --install-deps                Install Playwright driver (default: on
                                when scaffolding)
  --skip-deps                   Skip npm installs
  --browser auto|install|system|skip
                                Browser strategy (default: auto)
  --runtime auto|desktop|android
                                Runtime profile (default: auto-detect)
  --base-url URL                Optional health-check of the running app

Behaviour:
  --force                       Overwrite existing installed/scaffolded files
  --dry-run                     Print planned actions; change nothing
  --no-reload                   Do not run `opencode reload` afterwards
  -h, --help                    Show this help

Examples:
  sh setup.sh --scope global
  sh setup.sh --scope project --project-dir /path/to/app
  sh setup.sh --scope project --project-dir /path/to/app --create-env
  sh setup.sh --scope global --scaffold --project-dir /path/to/app --variant esm
  sh setup.sh --scope global --dry-run --no-reload
EOF
}

require_value() {
  [ $# -ge 2 ] || die "Option $1 requires a value (try --help)."
}

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --scope) require_value "$@"; SCOPE=$2; shift 2 ;;
    --scope=*) SCOPE=${1#*=}; shift ;;
    --project-dir) require_value "$@"; PROJECT_DIR=$2; shift 2 ;;
    --project-dir=*) PROJECT_DIR=${1#*=}; shift ;;
    --target-dir) require_value "$@"; TARGET_DIR=$2; shift 2 ;;
    --target-dir=*) TARGET_DIR=${1#*=}; shift ;;
    --config-dir) require_value "$@"; CONFIG_DIR_OVERRIDE=$2; shift 2 ;;
    --config-dir=*) CONFIG_DIR_OVERRIDE=${1#*=}; shift ;;
    --variant) require_value "$@"; VARIANT=$2; shift 2 ;;
    --variant=*) VARIANT=${1#*=}; shift ;;
    --browser) require_value "$@"; BROWSER=$2; shift 2 ;;
    --browser=*) BROWSER=${1#*=}; shift ;;
    --runtime) require_value "$@"; RUNTIME=$2; shift 2 ;;
    --runtime=*) RUNTIME=${1#*=}; shift ;;
    --base-url) require_value "$@"; BASE_URL=$2; shift 2 ;;
    --base-url=*) BASE_URL=${1#*=}; shift ;;
    --scaffold) SCAFFOLD="1"; shift ;;
    --no-scaffold) SCAFFOLD="0"; shift ;;
    --register-plugin) REGISTER_PLUGIN="1"; shift ;;
    --no-register-plugin) REGISTER_PLUGIN="0"; shift ;;
    --skill-only) SKILL_ONLY="1"; REGISTER_PLUGIN="0"; shift ;;
    --install-deps) INSTALL_DEPS="1"; shift ;;
    --skip-deps) INSTALL_DEPS="0"; shift ;;
    --create-env) CREATE_ENV="1"; shift ;;
    --force) FORCE="1"; shift ;;
    --dry-run) DRY_RUN="1"; shift ;;
    --no-reload) RELOAD="0"; shift ;;
    *) die "Unknown option: $1 (try --help)." ;;
  esac
done

case "$SCOPE" in global|project) ;; *) die "--scope must be global or project (got: $SCOPE)." ;; esac
case "$VARIANT" in auto|cjs|esm) ;; *) die "--variant must be auto, cjs, or esm (got: $VARIANT)." ;; esac
case "$BROWSER" in auto|install|system|skip) ;; *) die "--browser must be auto, install, system, or skip (got: $BROWSER)." ;; esac
case "$RUNTIME" in auto|desktop|android) ;; *) die "--runtime must be auto, desktop, or android (got: $RUNTIME)." ;; esac

abs_path() {
  case "$1" in
    /*) printf '%s\n' "$1" ;;
    *) printf '%s/%s\n' "$(pwd)" "$1" ;;
  esac
}

canonical_existing() {
  if [ -d "$1" ]; then
    (CDPATH= cd -- "$1" 2>/dev/null && pwd) || abs_path "$1"
  else
    abs_path "$1"
  fi
}

if [ "$SCOPE" = "project" ] && [ -z "$PROJECT_DIR" ]; then
  PROJECT_DIR=$(pwd)
fi
if [ "$SCAFFOLD" = "-1" ]; then
  if [ "$SCOPE" = "project" ]; then SCAFFOLD="1"; else SCAFFOLD="0"; fi
fi
if [ "$SCAFFOLD" = "1" ] && [ -z "$PROJECT_DIR" ]; then
  PROJECT_DIR=$(pwd)
fi
[ -n "$PROJECT_DIR" ] && PROJECT_DIR=$(abs_path "$PROJECT_DIR")
[ -z "$TARGET_DIR" ] && TARGET_DIR="$PROJECT_DIR/e2e"
TARGET_DIR=$(abs_path "$TARGET_DIR")

# --- OpenCode config directory -------------------------------------------
if [ -n "$CONFIG_DIR_OVERRIDE" ]; then
  OPENCODE_CONFIG_DIR=$(abs_path "$CONFIG_DIR_OVERRIDE")
elif [ -n "${OPENCODE_CONFIG_DIR:-}" ]; then
  OPENCODE_CONFIG_DIR=$(abs_path "$OPENCODE_CONFIG_DIR")
elif [ -n "${XDG_CONFIG_HOME:-}" ]; then
  OPENCODE_CONFIG_DIR=$(abs_path "$XDG_CONFIG_HOME")/opencode
else
  [ -n "${HOME:-}" ] || HOME="/data/user/0/com.oc.ide/files"
  OPENCODE_CONFIG_DIR="$HOME/.config/opencode"
fi

# --- Runtime + variant detection ------------------------------------------
detect_runtime() {
  if [ "$RUNTIME" != "auto" ]; then return 0; fi
  if [ -n "${ANDROID_ROOT:-}" ] || [ -n "${TERMUX_VERSION:-}" ] || [ -d /data/user/0/com.oc.ide/files ] || [ "$(uname -o 2>/dev/null || true)" = "Android" ]; then
    RUNTIME="android"
  else
    RUNTIME="desktop"
  fi
}

detect_variant() {
  if [ "$VARIANT" != "auto" ]; then return 0; fi
  VARIANT="cjs"
  if [ -n "$PROJECT_DIR" ] && [ -f "$PROJECT_DIR/package.json" ]; then
    if grep -Eq '"type"[[:space:]]*:[[:space:]]*"module"' "$PROJECT_DIR/package.json" 2>/dev/null; then
      VARIANT="esm"
    fi
  fi
}

detect_runtime
detect_variant

SKILL_SRC="$SCRIPT_DIR/skills/playwright-automations"
TEMPLATE_ROOT="$SKILL_SRC/assets/templates"
if [ "$SCOPE" = "global" ]; then
  SKILL_DEST="$OPENCODE_CONFIG_DIR/skills/playwright-automations"
  PLUGIN_DEST="$OPENCODE_CONFIG_DIR/plugins-hub/playwright-automations-plugin"
  REPLACE_ROOT="$OPENCODE_CONFIG_DIR"
else
  SKILL_DEST="$PROJECT_DIR/.opencode/skills/playwright-automations"
  PLUGIN_DEST="$PROJECT_DIR/.opencode/plugins/opencode-playwright-automations"
  REPLACE_ROOT="$PROJECT_DIR"
fi
INSTALL_PLUGIN="0"
[ "$SKILL_ONLY" -eq 1 ] || INSTALL_PLUGIN="$REGISTER_PLUGIN"

# --- Node / validation ------------------------------------------------------
HAS_NODE="0"
NODE_MAJOR="0"
if command -v node >/dev/null 2>&1; then
  HAS_NODE="1"
  NODE_MAJOR=$(node -p "String(process.versions.node).split('.')[0]" 2>/dev/null || echo 0)
fi

run_cmd() {
  if [ "$DRY_RUN" -eq 1 ]; then
    printf 'DRY-RUN:'
    for _arg in "$@"; do printf ' %s' "$_arg"; done
    printf '\n'
    return 0
  fi
  printf '+'
  for _arg in "$@"; do printf ' %s' "$_arg"; done
  printf '\n'
  "$@"
}

validate_bundle() {
  [ -f "$SCRIPT_DIR/src/index.js" ] || die "Bundle source not found at $SCRIPT_DIR (src/index.js missing). Run setup.sh from the extracted release folder."
  [ -f "$SKILL_SRC/SKILL.md" ] || die "Skill not found at $SKILL_SRC/SKILL.md."
  [ -d "$TEMPLATE_ROOT/$VARIANT" ] || die "Template variant not found: $TEMPLATE_ROOT/$VARIANT."
  if [ "$HAS_NODE" -eq 0 ]; then
    warn "Node.js not found. Files will be copied, but syntax checks, config updates, dependency installs, and reload need Node >= 18."
    return 0
  fi
  if [ "$NODE_MAJOR" -lt 18 ] 2>/dev/null; then
    die "Node.js >= 18 is required (found major version: $NODE_MAJOR)."
  fi
  node --check "$SCRIPT_DIR/src/index.js" >/dev/null || die "Syntax check failed: src/index.js."
  for _f in "$TEMPLATE_ROOT/$VARIANT/screenshots" "$TEMPLATE_ROOT/$VARIANT/videos" "$TEMPLATE_ROOT/$VARIANT/api-crud" "$TEMPLATE_ROOT/$VARIANT/lib/core"; do
    case "$VARIANT" in
      cjs) _file="$_f.cjs" ;;
      esm) _file="$_f.mjs" ;;
    esac
    node --check "$_file" >/dev/null || die "Syntax check failed: $_file."
  done
  if [ "$VARIANT" = "esm" ]; then
    node --check "$TEMPLATE_ROOT/esm/spoof-platform.mjs" >/dev/null || die "Syntax check failed: spoof-platform.mjs."
  fi
  for _json in "$TEMPLATE_ROOT/playwright.config.example.json" "$TEMPLATE_ROOT/routes.example.json"; do
    node -e 'JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"))' "$_json" >/dev/null || die "Invalid JSON template: $_json."
  done
}

# --- Copy helpers ------------------------------------------------------------
copy_tree() {
  _src=$1
  _dst=$2
  [ -d "$_src" ] || die "Source directory not found: $_src"
  if [ "$DRY_RUN" -eq 1 ]; then
    info "DRY-RUN: copy tree $_src -> $_dst (force=$FORCE)"
    return 0
  fi
  mkdir -p "$_dst"
  _list="${TMPDIR:-/tmp}/opencode-playwright-copy-$$.txt"
  mkdir -p "$(dirname "$_list")" 2>/dev/null || true
  find "$_src" \( -name .git -o -name node_modules -o -name screenshots -o -name test-results \) -prune -o -type f -print > "$_list"
  _copied=0
  _skipped=0
  while IFS= read -r _file; do
    _rel=${_file#"$_src"/}
    _dest="$_dst/$_rel"
    if [ "$_file" = "$_dest" ]; then
      _skipped=$((_skipped + 1))
      continue
    fi
    if [ -e "$_dest" ] && [ "$FORCE" -ne 1 ]; then
      _skipped=$((_skipped + 1))
      continue
    fi
    mkdir -p "$(dirname "$_dest")"
    cp "$_file" "$_dest"
    _copied=$((_copied + 1))
  done < "$_list"
  rm -f "$_list"
  info "Copied $_copied file(s), skipped $_skipped existing file(s) -> $_dst"
  chmod 0755 "$_dst"/*.sh 2>/dev/null || true
}

replace_tree() {
  _src=$1
  _dst=$2
  _root=$3
  if [ "$FORCE" -eq 1 ]; then
    case "$_dst" in
      "$_root"/*) ;;
      *) die "Refusing unsafe --force replace outside $_root: $_dst" ;;
    esac
    _src_canonical=$(canonical_existing "$_src")
    _dst_canonical=$(canonical_existing "$_dst")
    if [ "$_src_canonical" != "$_dst_canonical" ] && [ -e "$_dst" ]; then
      if [ "$DRY_RUN" -eq 1 ]; then
        info "DRY-RUN: remove existing tree $_dst"
      else
        rm -rf "$_dst"
      fi
    fi
  fi
  copy_tree "$_src" "$_dst"
}

copy_file_no_clobber() {
  _src=$1
  _dst=$2
  [ -f "$_src" ] || die "Source file not found: $_src"
  if [ -e "$_dst" ] && [ "$FORCE" -ne 1 ]; then
    info "Kept existing file: $_dst"
    return 0
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    info "DRY-RUN: copy file $_src -> $_dst"
    return 0
  fi
  mkdir -p "$(dirname "$_dst")"
  cp "$_src" "$_dst"
  info "Wrote: $_dst"
}

append_gitignore() {
  _example=$1
  _target=$2
  [ -f "$_example" ] || return 0
  if [ "$DRY_RUN" -eq 1 ]; then
    info "DRY-RUN: append missing Playwright output ignore rules to $_target"
    return 0
  fi
  mkdir -p "$(dirname "$_target")"
  [ -f "$_target" ] || : > "$_target"
  grep -Fq '# Playwright automation outputs' "$_target" 2>/dev/null || printf '%s\n' '# Playwright automation outputs — added by setup.sh' >> "$_target"
  while IFS= read -r _line || [ -n "$_line" ]; do
    case "$_line" in ''|'#'*) continue ;; esac
    grep -Fxq "$_line" "$_target" 2>/dev/null || printf '%s\n' "$_line" >> "$_target"
  done < "$_example"
  info "Updated ignore rules: $_target"
}

# --- Global plugin registration (strict JSON only; JSONC is fail-safe) -------
print_plugin_snippet() {
  info "Add this to your OpenCode config manually (JSONC-safe):"
  cat <<EOF
{
  "\$schema": "https://opencode.ai/config.json",
  "plugins": ["$PLUGIN_DEST"]
}
EOF
}

select_global_config_file() {
  if [ -f "$OPENCODE_CONFIG_DIR/opencode.json" ]; then
    printf '%s\n' "$OPENCODE_CONFIG_DIR/opencode.json"
  elif [ -f "$OPENCODE_CONFIG_DIR/opencode.jsonc" ]; then
    printf '%s\n' "$OPENCODE_CONFIG_DIR/opencode.jsonc"
  else
    printf '%s\n' "$OPENCODE_CONFIG_DIR/opencode.json"
  fi
}

update_global_config() {
  _config_file=$(select_global_config_file)
  case "$_config_file" in
    *.jsonc)
      warn "Config is JSONC ($_config_file); setup.sh will not rewrite it automatically."
      print_plugin_snippet
      return 0
      ;;
  esac
  if [ "$HAS_NODE" -eq 0 ]; then
    warn "Node.js not found; cannot update $_config_file automatically."
    print_plugin_snippet
    return 0
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    info "DRY-RUN: ensure plugins contains $_config_file entry: $PLUGIN_DEST"
    return 0
  fi
  mkdir -p "$(dirname "$_config_file")"
  _tmp_script="${TMPDIR:-/tmp}/opencode-playwright-config-$$.js"
  mkdir -p "$(dirname "$_tmp_script")" 2>/dev/null || true
  cat > "$_tmp_script" <<'NODE'
const fs = require("fs");
const [file, pluginPath] = process.argv.slice(2);
let data = {};
if (fs.existsSync(file)) {
  const raw = fs.readFileSync(file, "utf8").trim();
  if (raw) data = JSON.parse(raw);
}
if (!data || typeof data !== "object" || Array.isArray(data)) {
  throw new Error("OpenCode config root must be a JSON object");
}
if (!Array.isArray(data.plugins)) data.plugins = [];
if (!data.plugins.includes(pluginPath)) data.plugins.push(pluginPath);
fs.writeFileSync(file, JSON.stringify(data, null, 2) + "\n");
NODE
  if [ -f "$_config_file" ]; then
    _backup="$_config_file.bak.autosetup.$(date +%Y%m%d%H%M%S)"
    cp "$_config_file" "$_backup"
    info "Config backup: $_backup"
  fi
  if ! node "$_tmp_script" "$_config_file" "$PLUGIN_DEST"; then
    rm -f "$_tmp_script"
    die "Failed to update $_config_file. Add this plugin path manually: $PLUGIN_DEST"
  fi
  rm -f "$_tmp_script"
  info "Registered plugin in $_config_file"
}

# --- Driver installation ------------------------------------------------------
NODE_PATH_HINT=""
install_android_driver() {
  _driver_dir="${PW_DRIVER_DIR:-${TMPDIR:-${PREFIX:-/tmp}/tmp}/playwright-automations-driver}"
  _driver_dir=$(abs_path "$_driver_dir")
  NODE_PATH_HINT="$_driver_dir/node_modules"
  info "Android runtime: installing playwright-core driver in $_driver_dir"
  info "Use system Chromium via PW_EXECUTABLE_PATH or CHROME_PATH; Playwright's downloaded glibc Chromium cannot run on Bionic."
  if [ "$DRY_RUN" -eq 1 ]; then
    run_cmd mkdir -p "$_driver_dir"
    run_cmd sh -c "cd \"$_driver_dir\" && PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm install --ignore-scripts playwright-core"
    return 0
  fi
  mkdir -p "$_driver_dir"
  if [ ! -f "$_driver_dir/package.json" ]; then
    printf '%s\n' '{"name":"playwright-automations-driver","private":true,"version":"0.0.0"}' > "$_driver_dir/package.json"
  fi
  (CDPATH= cd -- "$_driver_dir" && PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm install --ignore-scripts playwright-core)
  if [ ! -e "$_driver_dir/node_modules/playwright" ]; then
    ln -s playwright-core "$_driver_dir/node_modules/playwright" 2>/dev/null || warn "Could not symlink playwright -> playwright-core. Run with NODE_PATH=$_driver_dir/node_modules and a project-local playwright-core shim if needed."
  fi
}

install_project_deps() {
  if [ "$INSTALL_DEPS" -ne 1 ]; then
    info "Skipping dependency installation (--skip-deps)."
    return 0
  fi
  [ "$HAS_NODE" -eq 1 ] || die "Node.js is required to install project dependencies."
  command -v npm >/dev/null 2>&1 || die "npm not found. Install Node.js >= 18, then re-run setup.sh, or use --skip-deps."
  if [ -f "$PROJECT_DIR/package.json" ]; then
    _dep_root=$PROJECT_DIR
  else
    _dep_root=$TARGET_DIR
  fi
  info "Dependency root: $_dep_root"
  if [ "$RUNTIME" = "android" ]; then
    install_android_driver
    return 0
  fi
  if [ ! -f "$_dep_root/package.json" ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
      info "DRY-RUN: create minimal $_dep_root/package.json"
    else
      mkdir -p "$_dep_root"
      printf '%s\n' '{"name":"playwright-automations-e2e","private":true,"version":"0.0.0"}' > "$_dep_root/package.json"
      info "Created minimal package.json in $_dep_root"
    fi
  fi
  if [ "$BROWSER" = "system" ]; then
    info "Installing playwright-core (system Chromium via PW_EXECUTABLE_PATH/CHROME_PATH)."
    if [ "$DRY_RUN" -eq 1 ]; then
      run_cmd sh -c "cd \"$_dep_root\" && PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm install --ignore-scripts --save-dev playwright-core"
      return 0
    fi
    (CDPATH= cd -- "$_dep_root" && PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm install --ignore-scripts --save-dev playwright-core)
    if [ ! -e "$_dep_root/node_modules/playwright" ]; then
      ln -s playwright-core "$_dep_root/node_modules/playwright" 2>/dev/null || warn "Could not symlink playwright -> playwright-core in $_dep_root/node_modules. Set NODE_PATH to a driver install or create the shim manually."
    fi
    return 0
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    run_cmd sh -c "cd \"$_dep_root\" && PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm install --ignore-scripts --save-dev playwright"
    if [ "$BROWSER" = "install" ] || [ "$BROWSER" = "auto" ]; then
      run_cmd sh -c "cd \"$_dep_root\" && npx playwright install chromium"
    fi
    return 0
  fi
  (CDPATH= cd -- "$_dep_root" && PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm install --ignore-scripts --save-dev playwright)
  if [ "$BROWSER" = "install" ] || [ "$BROWSER" = "auto" ]; then
    (CDPATH= cd -- "$_dep_root" && npx playwright install chromium)
  else
    info "Browser download skipped (--browser $BROWSER). Install Chromium manually or set PW_EXECUTABLE_PATH."
  fi
}

check_base_url() {
  _url=$1
  [ -n "$_url" ] || return 0
  if [ "$DRY_RUN" -eq 1 ]; then
    info "DRY-RUN: would health-check $_url"
    return 0
  fi
  if command -v curl >/dev/null 2>&1; then
    if curl -sS --max-time 5 -o /dev/null "$_url" 2>/dev/null; then
      info "Health check OK: $_url responds."
    else
      warn "Health check failed for $_url (is the dev server running?)"
    fi
  elif command -v wget >/dev/null 2>&1; then
    if wget -q -T 5 -O /dev/null "$_url" 2>/dev/null; then
      info "Health check OK: $_url responds."
    else
      warn "Health check failed for $_url (is the dev server running?)"
    fi
  elif [ "$HAS_NODE" -eq 1 ]; then
    if node -e 'const u=new URL(process.argv[1]); const lib=u.protocol==="https:"?require("https"):require("http"); const req=lib.get(u,{timeout:5000},res=>{res.resume();process.exit(res.statusCode>0?0:1)}); req.on("error",()=>process.exit(1)); req.on("timeout",()=>{req.destroy();process.exit(1)});' "$_url" >/dev/null 2>&1; then
      info "Health check OK: $_url responds."
    else
      warn "Health check failed for $_url (is the dev server running?)"
    fi
  else
    warn "No curl/wget/Node available; skipped health check for $_url."
  fi
}

print_summary() {
  info ""
  info "Setup complete (bundle v$BUNDLE_VERSION, scope=$SCOPE, variant=$VARIANT, runtime=$RUNTIME)."
  info "Skill:  $SKILL_DEST"
  if [ "$INSTALL_PLUGIN" -eq 1 ]; then
    info "Plugin: $PLUGIN_DEST"
    if [ "$SCOPE" = "global" ]; then
      info "Global config registration: $(select_global_config_file)"
    else
      info "Project plugin auto-discovery: $PROJECT_DIR/.opencode/plugins/"
    fi
  else
    info "Plugin part: skipped (--skill-only / --no-register-plugin)"
  fi
  if [ "$SCAFFOLD" -eq 1 ]; then
    case "$VARIANT" in
      cjs) _shots=screenshots.cjs; _videos=videos.cjs; _api=api-crud.cjs ;;
      esm) _shots=screenshots.mjs; _videos=videos.mjs; _api=api-crud.mjs ;;
    esac
    info ""
    info "Next steps (from the project root):"
    info "  1. Edit $TARGET_DIR/playwright.config.json from source discovery (routes, auth, api)."
    info "  2. Copy $PROJECT_DIR/.env.example to $PROJECT_DIR/.env and fill secrets there (never commit .env)."
    info "  3. Load env for this shell only, e.g.:  set -a; . \"$PROJECT_DIR/.env\"; set +a"
    if [ "$RUNTIME" = "android" ] && [ -n "$NODE_PATH_HINT" ]; then
      info "  4. Android driver env: export NODE_PATH=\"$NODE_PATH_HINT\" and PW_EXECUTABLE_PATH=\"\$CHROME_PATH\""
      if [ "$VARIANT" = "esm" ]; then
        info "     node --import \"$TARGET_DIR/spoof-platform.mjs\" \"$TARGET_DIR/$_shots\""
        info "     node --import \"$TARGET_DIR/spoof-platform.mjs\" \"$TARGET_DIR/$_videos\""
        info "     node --import \"$TARGET_DIR/spoof-platform.mjs\" \"$TARGET_DIR/$_api\""
      else
        info "     node \"$TARGET_DIR/$_shots\""
        info "     node \"$TARGET_DIR/$_videos\""
        info "     node \"$TARGET_DIR/$_api\""
      fi
    elif [ "$VARIANT" = "esm" ]; then
      info "  4. Run: node \"$TARGET_DIR/$_shots\" | node \"$TARGET_DIR/$_videos\" | node \"$TARGET_DIR/$_api\""
    else
      info "  4. Run: node \"$TARGET_DIR/$_shots\""
      info "        node \"$TARGET_DIR/$_videos\""
      info "        node \"$TARGET_DIR/$_api\"  (read-only unless PW_ALLOW_MUTATION=1)"
    fi
    info "Outputs follow outputDir in playwright.config.json (relative to the config file)."
  else
    info ""
    info "Next steps:"
    info "  - Reload OpenCode (/reload or: opencode reload), then ask it to use the playwright-automations skill."
    info "  - To scaffold a project later: sh setup.sh --scope project --project-dir /path/to/app"
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    info ""
    info "Dry run only — no files were changed."
  fi
}

main() {
  info "opencode-playwright-automations v$BUNDLE_VERSION auto-setup"
  info "Source: $SCRIPT_DIR"
  info "Scope: $SCOPE | Variant: $VARIANT | Runtime: $RUNTIME | Scaffold: $SCAFFOLD | Dry-run: $DRY_RUN"
  validate_bundle
  [ -d "$PROJECT_DIR" ] || die "Project directory does not exist: $PROJECT_DIR"
  if [ "$SCAFFOLD" -eq 1 ]; then
    mkdir -p "$TARGET_DIR" 2>/dev/null || true
  fi
  replace_tree "$SKILL_SRC" "$SKILL_DEST" "$REPLACE_ROOT" "skill"
  if [ "$INSTALL_PLUGIN" -eq 1 ]; then
    replace_tree "$SCRIPT_DIR" "$PLUGIN_DEST" "$REPLACE_ROOT" "plugin bundle"
  fi
  if [ "$SCOPE" = "global" ] && [ "$INSTALL_PLUGIN" -eq 1 ]; then
    update_global_config
  fi
  if [ "$SCAFFOLD" -eq 1 ]; then
    info "Scaffolding $VARIANT templates into $TARGET_DIR"
    copy_tree "$TEMPLATE_ROOT/$VARIANT" "$TARGET_DIR"
    copy_file_no_clobber "$TEMPLATE_ROOT/playwright.config.example.json" "$TARGET_DIR/playwright.config.json"
    copy_file_no_clobber "$TEMPLATE_ROOT/.env.example" "$PROJECT_DIR/.env.example"
    if [ "$CREATE_ENV" -eq 1 ]; then
      copy_file_no_clobber "$TEMPLATE_ROOT/.env.example" "$PROJECT_DIR/.env"
    fi
    append_gitignore "$TEMPLATE_ROOT/.gitignore.example" "$PROJECT_DIR/.gitignore"
    install_project_deps
  fi
  check_base_url "$BASE_URL"
  if [ "$RELOAD" -eq 1 ]; then
    if command -v opencode >/dev/null 2>&1; then
      if [ "$DRY_RUN" -eq 1 ]; then
        info "DRY-RUN: opencode reload"
      else
        opencode reload >/dev/null 2>&1 || warn "opencode reload failed or is unavailable in this shell. Run /reload in the TUI or: opencode reload"
      fi
    else
      info "opencode CLI not found on PATH; run /reload in the TUI after setup."
    fi
  fi
  print_summary
}

main "$@"
