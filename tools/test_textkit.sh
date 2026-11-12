#!/usr/bin/env bash
# Run the TextKit headless test suite in a throwaway project.
#
# This is the M0 CI hook: it copies the package into a scratch project and runs
# the standalone `tests/test_runner.tscn`. It does not need the Xebug assembler.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/textkit-m0.XXXXXX")"
LOGS="$WORK/logs"

mkdir -p "$WORK/addons" "$LOGS"
cp -r "$ROOT/packages/TextKit" "$WORK/addons/text_kit"

cat > "$WORK/project.godot" <<'EOF'
config_version=5

[application]
config/name="TextKit M0"
run/main_scene="res://addons/text_kit/tests/test_runner.tscn"

[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
EOF

timeout 180 godot --headless --editor --path "$WORK" --quit > "$LOGS/import.log" 2>&1 || true
if grep -qE 'SCRIPT ERROR|Parse Error|Compile Error' "$LOGS/import.log"; then
	echo "TextKit import failed (work dir: $WORK)"
	grep -nE 'SCRIPT ERROR|Parse Error|Compile Error' "$LOGS/import.log" | head -30
	exit 1
fi

timeout 120 godot --headless --path "$WORK" --quit-after 60 > "$LOGS/test.log" 2>&1 || true
if grep -qE 'SCRIPT ERROR|Parse Error|Compile Error|ERROR: Failed to load script' "$LOGS/test.log"; then
	echo "TextKit runtime errors (work dir: $WORK)"
	grep -nE 'SCRIPT ERROR|Parse Error|Compile Error|ERROR: Failed to load script' "$LOGS/test.log" | head -40
	exit 1
fi
if ! grep -qE 'Results: [0-9]+ passed, 0 failed, 0 errors' "$LOGS/test.log"; then
	echo "TextKit suite failed"
	grep -nE 'Results:|FAIL:|SCRIPT ERROR|Parse Error' "$LOGS/test.log" | head -40
	exit 1
fi

echo "== textkit: $(grep -oE 'Results: [0-9]+ passed, 0 failed, 0 errors' "$LOGS/test.log" | tail -1) =="
