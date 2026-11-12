#!/usr/bin/env bash
# Assemble Xebug release artifacts.
#
# Usage:
#   tools/assemble_addons.sh [standalone|dream-adapter|dream-bundle|textkit|all]
#
# Artifacts:
#   dist/xebug-standalone/addons/xebug_command_console/   (includes text_kit/)
#   dist/xebug-dream-adapter/addons/xebug_dream/          (no TextKit)
#   dist/xebug-dream-bundle/addons/xebug_dream/           (core + text_kit under internal/)
#   dist/textkit-standalone/addons/text_kit/              (TextKit only)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CORE="$ROOT/packages/XebugCore"
SHELL="$ROOT/packages/Xebug"
DREAM="$ROOT/packages/XebugDream"
TEXTKIT="$ROOT/packages/TextKit"
DIST="$ROOT/dist"
mkdir -p "$DIST"
: > "$DIST/.gdignore"

CORE_VERSION="1.1.0"
DREAM_VERSION="0.1.0-alpha"
TEXTKIT_VERSION="$(cat "$TEXTKIT/VERSION" 2>/dev/null || echo unknown)"
COMMIT="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)"

shopt -s nullglob

write_json() {
	local path="$1"
	local variant="$2"
	local core_path="$3"
	local textkit_version="${4:-}"
	local textkit_install="${5:-}"
	if [ -n "$textkit_install" ]; then
		cat > "$path" <<EOF
{
  "variant": "$variant",
  "core_version": "$CORE_VERSION",
  "dream_version": "$DREAM_VERSION",
  "commit": "$COMMIT",
  "core_path": "$core_path",
  "textkit_version": "$textkit_version",
  "textkit_install": "$textkit_install"
}
EOF
	else
		cat > "$path" <<EOF
{
  "variant": "$variant",
  "core_version": "$CORE_VERSION",
  "dream_version": "$DREAM_VERSION",
  "commit": "$COMMIT",
  "core_path": "$core_path"
}
EOF
	fi
}

write_textkit_json() {
	local path="$1"
	local artifact="$2"
	cat > "$path" <<EOF
{
  "artifact": "$artifact",
  "version": "$TEXTKIT_VERSION",
  "source_commit": "$COMMIT",
  "core_path": ".",
  "schema": 1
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
	if [ -d "$CORE/bridges" ]; then
		cp -r "$CORE/bridges" "$dest/bridges"
	fi
}

copy_textkit() {
	local dest="$1"
	local artifact="$2"
	local res_path="$3"
	mkdir -p "$dest"
	cp -r "$TEXTKIT/core" "$dest/core"
	cp -r "$TEXTKIT/ui" "$dest/ui"
	cp -r "$TEXTKIT/tests" "$dest/tests"
	cp "$TEXTKIT/textkit.gd" "$TEXTKIT/textkit_core.gd" \
		"$TEXTKIT/textkit_package.gd" "$TEXTKIT/textkit_version.gd" "$dest"/
	for uid in "$TEXTKIT"/*.uid; do
		[ -f "$uid" ] || continue
		cp "$uid" "$dest/"
	done
	cp "$TEXTKIT/README.md" "$TEXTKIT/TEXTKIT_AUTHORING.md" \
		"$TEXTKIT/CHANGELOG.md" "$TEXTKIT/VERSION" "$dest"/
	cp "$ROOT/LICENSE" "$dest/LICENSE"
	write_textkit_json "$dest/textkit_install.json" "$artifact"
	if [ "$res_path" != "res://addons/text_kit/" ]; then
		find "$dest/tests" -type f \( -name '*.gd' -o -name '*.tscn' \) -print0 \
			| xargs -0 sed -i "s|res://addons/text_kit/|$res_path|g"
	fi
}

assemble_standalone() {
	local out="$DIST/xebug-standalone"
	local dest="$out/addons/xebug_command_console"
	rm -rf "$out"
	mkdir -p "$dest"
	copy_core "$dest"
	copy_textkit "$dest/text_kit" "standalone" "res://addons/xebug_command_console/text_kit/"
	cp "$SHELL/plugin.cfg" "$dest/plugin.cfg"
	cp "$SHELL/dream.plugin.json" "$dest/dream.plugin.json"
	cp "$SHELL/README.md" "$dest/README.md"
	cp "$SHELL/COMMAND_AUTHORING.md" "$dest/COMMAND_AUTHORING.md"
	cp "$ROOT/LICENSE" "$dest/LICENSE"
	write_json "$dest/BUILD_INFO.json" "standalone" "." "$TEXTKIT_VERSION" "bundled"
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
	write_json "$dest/BUILD_INFO.json" "dream-adapter" "external" "" "absent"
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
	copy_textkit "$internal/text_kit" "dream-bundle" "res://addons/xebug_dream/internal/text_kit/"
	# The bundle embeds the core, so the provider manifest must point at it.
	if [ -f "$dest/xebug_provider.tres" ]; then
		sed -i 's#res://addons/xebug_command_console/#res://addons/xebug_dream/internal/#g' "$dest/xebug_provider.tres"
	fi
	cp "$ROOT/LICENSE" "$dest/LICENSE"
	write_json "$dest/BUILD_INFO.json" "dream-bundle" "internal" "$TEXTKIT_VERSION" "bundled"
	write_json "$internal/xebug_core_install.json" "dream-bundle" "internal"
	echo "assembled $dest (self-contained)"
}

assemble_textkit() {
	local out="$DIST/textkit-standalone"
	local dest="$out/addons/text_kit"
	rm -rf "$out"
	mkdir -p "$dest"
	copy_textkit "$dest" "textkit-standalone" "res://addons/text_kit/"
	echo "assembled $dest"
}

case "${1:-all}" in
	standalone) assemble_standalone ;;
	dream-adapter) assemble_dream_adapter ;;
	dream-bundle) assemble_dream_bundle ;;
	textkit) assemble_textkit ;;
	all)
		assemble_standalone
		assemble_dream_adapter
		assemble_dream_bundle
		assemble_textkit
		;;
	*)
		echo "usage: $0 [standalone|dream-adapter|dream-bundle|textkit|all]" >&2
		exit 2
		;;
esac
