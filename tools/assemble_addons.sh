#!/usr/bin/env bash
# Assemble Xebug release artifacts.
#
# Usage:
#   tools/assemble_addons.sh [standalone|dream-adapter|dream-bundle|all]
#
# Artifacts:
#   dist/xebug-standalone/addons/xebug_command_console/
#   dist/xebug-dream-adapter/addons/xebug_dream/
#   dist/xebug-dream-bundle/addons/xebug_dream/   (core under internal/)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CORE="$ROOT/packages/XebugCore"
SHELL="$ROOT/packages/Xebug"
DREAM="$ROOT/packages/XebugDream"
DIST="$ROOT/dist"

CORE_VERSION="1.1.0"
DREAM_VERSION="0.1.0-alpha"
COMMIT="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)"

shopt -s nullglob

write_json() {
	local path="$1"
	local variant="$2"
	local core_path="$3"
	cat > "$path" <<EOF
{
  "variant": "$variant",
  "core_version": "$CORE_VERSION",
  "dream_version": "$DREAM_VERSION",
  "commit": "$COMMIT",
  "core_path": "$core_path"
}
EOF
}

copy_core() {
	local dest="$1"
	mkdir -p "$dest"
	cp "$CORE"/runtime/*.gd "$dest"/
	cp "$CORE"/debug/*.gd "$dest"/
	for uid in "$CORE"/runtime/*.uid "$CORE"/debug/*.uid; do
		cp "$uid" "$dest/$(basename "$uid")"
	done
	cp -r "$CORE/modules" "$dest/modules"
	cp -r "$CORE/scripts" "$dest/scripts"
	cp -r "$CORE/ui" "$dest/ui"
	cp -r "$CORE/editor" "$dest/editor"
	cp -r "$CORE/tests" "$dest/tests"
}

assemble_standalone() {
	local out="$DIST/xebug-standalone"
	local dest="$out/addons/xebug_command_console"
	rm -rf "$out"
	mkdir -p "$dest"
	copy_core "$dest"
	cp "$SHELL/plugin.cfg" "$dest/plugin.cfg"
	cp "$SHELL/README.md" "$dest/README.md"
	cp "$SHELL/COMMAND_AUTHORING.md" "$dest/COMMAND_AUTHORING.md"
	cp "$ROOT/LICENSE" "$dest/LICENSE"
	write_json "$dest/BUILD_INFO.json" "standalone" "."
	write_json "$dest/xebug_core_install.json" "standalone" "."
	echo "assembled $dest"
}

assemble_dream_adapter() {
	local out="$DIST/xebug-dream-adapter"
	local dest="$out/addons/xebug_dream"
	rm -rf "$out"
	mkdir -p "$dest"
	cp -r "$DREAM"/. "$dest"/
	cp "$ROOT/LICENSE" "$dest/LICENSE"
	write_json "$dest/BUILD_INFO.json" "dream-adapter" "external"
	echo "assembled $dest (requires addons/xebug_command_console/)"
}

assemble_dream_bundle() {
	local out="$DIST/xebug-dream-bundle"
	local dest="$out/addons/xebug_dream"
	local internal="$dest/internal"
	rm -rf "$out"
	mkdir -p "$dest"
	cp -r "$DREAM"/. "$dest"/
	copy_core "$internal"
	# The bundle embeds the core, so the provider manifest must point at it.
	if [ -f "$dest/xebug_provider.tres" ]; then
		sed -i 's#res://addons/xebug_command_console/#res://addons/xebug_dream/internal/#g' "$dest/xebug_provider.tres"
	fi
	cp "$ROOT/LICENSE" "$dest/LICENSE"
	write_json "$dest/BUILD_INFO.json" "dream-bundle" "internal"
	write_json "$internal/xebug_core_install.json" "dream-bundle" "internal"
	echo "assembled $dest (self-contained)"
}

case "${1:-all}" in
	standalone) assemble_standalone ;;
	dream-adapter) assemble_dream_adapter ;;
	dream-bundle) assemble_dream_bundle ;;
	all)
		assemble_standalone
		assemble_dream_adapter
		assemble_dream_bundle
		;;
	*)
		echo "usage: $0 [standalone|dream-adapter|dream-bundle|all]" >&2
		exit 2
		;;
esac
