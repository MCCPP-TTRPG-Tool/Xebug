#!/usr/bin/env bash
# Validate assembled Xebug artifacts.
#
# Checks:
#   - duplicate global class_name across .gd files
#   - duplicate .uid basenames
#   - literal res://addons/xebug_command_console paths in non-test runtime code
#   - Dream* leaks into the standalone artifact
#   - exactly one core marker per standalone/bundle artifact
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$ROOT/dist"
FAIL=0

fail() {
	echo "  FAIL: $*"
	FAIL=1
}

check_artifact() {
	local dir="$1"
	local label="$2"
	echo "checking $label ($dir)"

	if [ ! -d "$dir" ]; then
		fail "artifact directory missing"
		return
	fi

	local dups
	dups="$(grep -rhoE '^class_name[[:space:]]+[A-Za-z_][A-Za-z0-9_]*' --include='*.gd' "$dir" \
		| awk '{print $2}' | sort | uniq -d || true)"
	if [ -n "$dups" ]; then
		fail "duplicate class_name: $dups"
	fi

	dups="$(find "$dir" -name '*.uid' -printf '%f\n' | sort | uniq -d || true)"
	if [ -n "$dups" ]; then
		fail "duplicate .uid: $dups"
	fi

	local literal
	literal="$(grep -rn 'res://addons/xebug_command_console' --include='*.gd' "$dir" \
		| grep -v '/tests/' || true)"
	if [ -n "$literal" ]; then
		fail "literal addon path in runtime/editor code:"
		echo "$literal"
	fi

	if [ "$label" = "standalone" ]; then
		local leaks
		leaks="$(grep -rnE '\bDream[A-Z][A-Za-z0-9_]*' --include='*.gd' "$dir" \
			| grep -v '/tests/' || true)"
		if [ -n "$leaks" ]; then
			fail "DreamEngine reference in standalone core:"
			echo "$leaks"
		fi
	fi

	local markers
	markers="$(find "$dir" -name 'xebug_core_install.json' | wc -l | tr -d ' ')"
	local expected=1
	if [ "$label" = "dream-adapter" ]; then
		expected=0
	fi
	if [ "$markers" -ne "$expected" ]; then
		fail "expected $expected core marker(s), found $markers"
	fi
}

if [ ! -d "$DIST" ]; then
	echo "no dist/ directory; run tools/assemble_addons.sh first" >&2
	exit 1
fi

for artifact in "$DIST"/*; do
	[ -d "$artifact" ] || continue
	case "$(basename "$artifact")" in
		xebug-standalone) check_artifact "$artifact/addons/xebug_command_console" standalone ;;
		xebug-dream-adapter) check_artifact "$artifact/addons/xebug_dream" dream-adapter ;;
		xebug-dream-bundle) check_artifact "$artifact/addons/xebug_dream" dream-bundle ;;
		test-logs) ;;
		*) ;;
	esac
done

if [ "$FAIL" -ne 0 ]; then
	echo "artifact checks failed"
	exit 1
fi
echo "all artifact checks passed"
