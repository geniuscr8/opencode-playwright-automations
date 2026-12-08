#!/system/bin/sh
# install-plugin.sh — Install the playwright-automations bundle on this device.
#
# 1. Copies the whole bundle to the Android plugins-hub location
#    ($HOME/.config/opencode/plugins-hub/playwright-automations-plugin),
#    matching the chrome-devtools-plugin / android-cli-plugin convention.
# 2. Installs the skill globally at
#    $HOME/.config/opencode/skills/playwright-automations/
#    so it is available in every project even without the plugin loaded.
#
# Afterwards run `opencode reload` (or /reload in the TUI) to pick it up.
# To also load the server plugin part, add this bundle's directory to
# "plugins" in opencode.json(c) — see README.md.
set -eu

SRC_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
case "$SRC_DIR" in
    */.gemini/*) HOME="${SRC_DIR%%/.gemini/*}" ;;
    *) HOME="${HOME:-/data/user/0/com.oc.ide/files}" ;;
esac

CONFIG_DIR="$HOME/.config/opencode"
HUB_DIR="$CONFIG_DIR/plugins-hub/playwright-automations-plugin"
SKILL_TARGET="$CONFIG_DIR/skills/playwright-automations"

# 1) Bundle copy (skip when already installing from the hub copy itself)
if [ "$SRC_DIR" != "$HUB_DIR" ]; then
    rm -rf "$HUB_DIR"
    mkdir -p "$HUB_DIR"
    cp -Rf "$SRC_DIR"/. "$HUB_DIR"/
fi

# 2) Global skill install (single source of truth = bundle's skills/ dir)
if [ ! -f "$SRC_DIR/skills/playwright-automations/SKILL.md" ]; then
    echo "ERROR: skills/playwright-automations/SKILL.md not found in $SRC_DIR" >&2
    exit 1
fi
rm -rf "$SKILL_TARGET"
mkdir -p "$CONFIG_DIR/skills"
cp -Rf "$SRC_DIR/skills/playwright-automations" "$SKILL_TARGET"

# 3) Permissions for template entrypoints (run via node, but keep them executable)
chmod 0755 "$HUB_DIR/install-plugin.sh" 2>/dev/null || true
find "$SKILL_TARGET/assets/templates" -name '*.cjs' -o -name '*.mjs' 2>/dev/null | while read -r f; do
    chmod 0755 "$f" 2>/dev/null || true
done

echo "Installed playwright-automations:"
echo "  bundle: $HUB_DIR"
echo "  skill:  $SKILL_TARGET"
echo "Run 'opencode reload' to activate."
