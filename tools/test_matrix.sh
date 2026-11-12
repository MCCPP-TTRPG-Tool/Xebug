#!/usr/bin/env bash
# Assemble artifacts and run the headless test matrix.
#
# Matrix:
#   textkit-m0        - TextKit model/tokenizer suite (no Xebug)
#   textkit-standalone- assembled TextKit-only artifact + its runner
#   standalone        - core only
#   xebug-no-textkit  - standalone Xebug with TextKit removed
#   adapter-absent    - standalone core + XebugDream shell (DreamEngine absent)
#   bundle-import     - Dream bundle shape (core under internal/), import check
#   dream-bundle      - Dream bundle TextKit runner
#   duplicate-textkit - negative: two TextKit copies must be rejected
#   dream-present     - live DreamEngine addon (skipped when not installed)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$ROOT/dist"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/xebug-matrix.XXXXXX")"
LOGS="$WORK/logs"
DREAM_ENGINE_ENGINE="${DREAM_ENGINE_ENGINE:-$HOME/Godot/Projects/DreamEngine/engine}"

bash "$ROOT/tools/test_textkit.sh"
bash "$ROOT/tools/assemble_addons.sh" all
bash "$ROOT/tools/check_addons.sh"

mkdir -p "$WORK" "$LOGS"

make_project() {
	local name="$1"
	local main_scene="$2"
	local with_dream="$3"
	local proj="$WORK/$name"
	rm -rf "$proj"
	mkdir -p "$proj/addons"
	if [ "$name" = "bundle-import" ]; then
		cp -r "$DIST/xebug-dream-bundle/addons/." "$proj/addons/"
	else
		cp -r "$DIST/xebug-standalone/addons/." "$proj/addons/"
	fi
	if [ "$with_dream" = "yes" ]; then
		cp -r "$DIST/xebug-dream-adapter/addons/." "$proj/addons/"
	fi

	local enabled="\"res://addons/xebug_command_console/plugin.cfg\""
	if [ "$with_dream" = "yes" ]; then
		enabled="$enabled, \"res://addons/xebug_dream/plugin.cfg\""
	fi
	if [ "$name" = "bundle-import" ]; then
		enabled="\"res://addons/xebug_dream/plugin.cfg\""
	fi

	cat > "$proj/project.godot" <<EOF
config_version=5

[application]
config/name="Xebug Matrix - $name"
run/main_scene="$main_scene"

[editor_plugins]
enabled=PackedStringArray($enabled)

[input]
DEBUG_CONSOLE={
"deadzone": 0.5,
"events": [Object(InputEventKey, "keycode": 96, "physical_keycode": 0, "key_label": 0, "unicode": 96)]
}
EOF
	echo "$proj"
}

import_project() {
	local name="$1"
	local proj="$2"
	timeout 180 godot --headless --editor --path "$proj" --quit > "$LOGS/$name-import.log" 2>&1 || true
	if grep -qE 'SCRIPT ERROR|Parse Error|Compile Error' "$LOGS/$name-import.log"; then
		echo "== $name import failed =="
		grep -nE 'SCRIPT ERROR|Parse Error|Compile Error' "$LOGS/$name-import.log" | head -30
		exit 1
	fi
}

run_suite() {
	local name="$1"
	local proj="$2"
	import_project "$name" "$proj"
	timeout 180 godot --headless --path "$proj" --quit-after 30 > "$LOGS/$name-test.log" 2>&1 || true
	if grep -qE 'SCRIPT ERROR|Parse Error|Compile Error|ERROR: Failed to load script' "$LOGS/$name-test.log"; then
		echo "== $name runtime errors =="
		grep -nE 'SCRIPT ERROR|Parse Error|Compile Error|ERROR: Failed to load script' "$LOGS/$name-test.log" | head -40
		exit 1
	fi
	if ! grep -qE 'Results: [0-9]+ passed, 0 failed, 0 errors' "$LOGS/$name-test.log"; then
		echo "== $name suite failed =="
		grep -nE 'Results:|FAIL|SCRIPT ERROR|Parse Error' "$LOGS/$name-test.log" | head -40
		exit 1
	fi
	echo "== $name: $(grep -oE 'Results: [0-9]+ passed, 0 failed, 0 errors' "$LOGS/$name-test.log" | tail -1) =="
}

make_textkit_project() {
	local proj="$WORK/textkit-standalone"
	rm -rf "$proj"
	mkdir -p "$proj/addons"
	cp -r "$DIST/textkit-standalone/addons/text_kit" "$proj/addons/"
	cat > "$proj/project.godot" <<'EOF'
config_version=5

[application]
config/name="Xebug Matrix - textkit-standalone"
run/main_scene="res://addons/text_kit/tests/test_runner.tscn"
EOF
	echo "$proj"
}

make_bundle_textkit_project() {
	local proj="$WORK/dream-bundle"
	rm -rf "$proj"
	mkdir -p "$proj/addons"
	cp -r "$DIST/xebug-dream-bundle/addons/." "$proj/addons/"
	cat > "$proj/project.godot" <<'EOF'
config_version=5

[application]
config/name="Xebug Matrix - dream-bundle"
run/main_scene="res://addons/xebug_dream/internal/text_kit/tests/test_runner.tscn"

[editor_plugins]
enabled=PackedStringArray("res://addons/xebug_dream/plugin.cfg")
EOF
	echo "$proj"
}

make_no_textkit_project() {
	local proj="$WORK/xebug-no-textkit"
	rm -rf "$proj"
	mkdir -p "$proj/addons"
	cp -r "$DIST/xebug-standalone/addons/." "$proj/addons/"
	rm -rf "$proj/addons/xebug_command_console/text_kit"
	rm -rf "$proj/addons/xebug_command_console/bridges"
	cat > "$proj/project.godot" <<'EOF'
config_version=5

[application]
config/name="Xebug Matrix - xebug-no-textkit"
run/main_scene="res://addons/xebug_command_console/tests/test_runner.tscn"

[editor_plugins]
enabled=PackedStringArray("res://addons/xebug_command_console/plugin.cfg")

[input]
DEBUG_CONSOLE={
"deadzone": 0.5,
"events": [Object(InputEventKey, "keycode": 96, "physical_keycode": 0, "key_label": 0, "unicode": 96)]
}
EOF
	echo "$proj"
}

make_duplicate_textkit_project() {
	local proj="$WORK/duplicate-textkit"
	rm -rf "$proj"
	mkdir -p "$proj/addons"
	cp -r "$DIST/textkit-standalone/addons/text_kit" "$proj/addons/"
	cp -r "$DIST/xebug-standalone/addons/." "$proj/addons/"
	echo "$proj"
}

PROJ_STANDALONE="$(make_project standalone "res://addons/xebug_command_console/tests/test_runner.tscn" no)"
run_suite standalone "$PROJ_STANDALONE"

PROJ_TEXTKIT="$(make_textkit_project)"
run_suite textkit-standalone "$PROJ_TEXTKIT"

PROJ_NO_TEXTKIT="$(make_no_textkit_project)"
run_suite xebug-no-textkit "$PROJ_NO_TEXTKIT"

PROJ_ADAPTER="$(make_project adapter-absent "res://addons/xebug_command_console/tests/test_runner.tscn" yes)"
run_suite adapter-absent "$PROJ_ADAPTER"

PROJ_BUNDLE="$(make_project bundle-import "" no)"
import_project bundle-import "$PROJ_BUNDLE"
echo "== bundle-import: clean import =="

PROJ_BUNDLE_TEXTKIT="$(make_bundle_textkit_project)"
run_suite dream-bundle "$PROJ_BUNDLE_TEXTKIT"

PROJ_DUPLICATE="$(make_duplicate_textkit_project)"
if bash "$ROOT/tools/check_addons.sh" --installed-project "$PROJ_DUPLICATE" > "$LOGS/duplicate-textkit.log" 2>&1; then
	echo "== duplicate-textkit: expected rejection =="
	cat "$LOGS/duplicate-textkit.log"
	exit 1
fi
echo "== duplicate-textkit: correctly rejected =="

run_dream_present() {
	if [ ! -d "$DREAM_ENGINE_ENGINE/addons/dream_engine" ] || [ ! -d "$DREAM_ENGINE_ENGINE/addons/autoloadmanager" ]; then
		echo "== dream-present: skipped (DreamEngine addon not found at $DREAM_ENGINE_ENGINE) =="
		return
	fi
	local proj="$WORK/dream-present"
	rm -rf "$proj"
	mkdir -p "$proj/addons"
	cp -r "$DREAM_ENGINE_ENGINE/addons/autoloadmanager" "$proj/addons/"
	cp -r "$DREAM_ENGINE_ENGINE/addons/dream_engine" "$proj/addons/"
	cp -r "$DIST/xebug-standalone/addons/." "$proj/addons/"
	cp -r "$DIST/xebug-dream-adapter/addons/." "$proj/addons/"
	cat > "$proj/project.godot" <<'EOF'
config_version=5

[application]
config/name="Xebug Matrix - dream-present"
run/main_scene="res://addons/xebug_dream/tests/dream_present_probe.tscn"

[autoload]
AutoloadManager="*res://addons/autoloadmanager/AutoloadManagerScript.gd"

[editor_plugins]
enabled=PackedStringArray("res://addons/xebug_command_console/plugin.cfg", "res://addons/xebug_dream/plugin.cfg")

[input]
DEBUG_CONSOLE={
"deadzone": 0.5,
"events": [Object(InputEventKey, "keycode": 96, "physical_keycode": 0, "key_label": 0, "unicode": 96)]
}
EOF
	import_project dream-present "$proj"
	timeout 180 godot --headless --path "$proj" --quit-after 20 > "$LOGS/dream-present-test.log" 2>&1 || true
	if ! grep -q "CHECK engine: ok" "$LOGS/dream-present-test.log"; then
		echo "== dream-present: engine did not initialize =="
		grep -nE 'CHECK|SCRIPT ERROR|Invalid call|ERROR' "$LOGS/dream-present-test.log" | head -30
		exit 1
	fi
	if grep -q "CHECK .*: FAIL" "$LOGS/dream-present-test.log"; then
		echo "== dream-present: probe checks failed =="
		grep -n "CHECK " "$LOGS/dream-present-test.log"
		exit 1
	fi
	if grep -qE 'SCRIPT ERROR|Invalid call' "$LOGS/dream-present-test.log"; then
		echo "== dream-present: runtime errors =="
		grep -nE 'SCRIPT ERROR|Invalid call' "$LOGS/dream-present-test.log" | head -20
		exit 1
	fi
	echo "== dream-present: checks passed =="
}

run_dream_present

echo "test matrix passed"
