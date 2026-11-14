#!/usr/bin/env bash
# Validate assembled Xebug artifacts.
#
# Checks:
#   - duplicate global class_name across .gd files
#   - duplicate .uid basenames
#   - literal res://addons/xebug paths in non-test runtime code
#   - exactly one core marker per artifact
#   - TextKit isolation, class ownership, and marker counts
#   - installed-project one-copy checks via --installed-project
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$ROOT/dist"
FAIL=0

fail() {
	echo "  FAIL: $*"
	FAIL=1
}

check_textkit_isolation() {
	local dir="$1"
	echo "checking textkit isolation ($dir)"
	if [ ! -d "$dir" ]; then
		fail "textkit directory missing: $dir"
		return
	fi

	local leaks
	leaks="$(grep -rnE '\bXebug[A-Z]|AutoloadManager|EditorInterface|EditorPlugin|@tool' \
		--include='*.gd' --include='*.tscn' "$dir" || true)"
	if [ -n "$leaks" ]; then
		fail "TextKit isolation violation:"
		echo "$leaks"
	fi

	local path_leaks
	path_leaks="$(grep -rn 'res://addons/xebug' \
		--include='*.gd' --include='*.tscn' "$dir" || true)"
	if [ -n "$path_leaks" ]; then
		fail "TextKit references the Xebug addon path:"
		echo "$path_leaks"
	fi
}

check_textkit_markers() {
	local dir="$1"
	local label="$2"
	local expected="$3"
	local count
	count="$(find "$dir" -name 'textkit_install.json' | wc -l | tr -d ' ')"
	if [ "$count" -ne "$expected" ]; then
		fail "$label: expected $expected TextKit marker(s), found $count"
	fi
}

check_class_ownership() {
	local dir="$1"
	local label="$2"
	if [ ! -d "$dir" ]; then
		fail "$label: directory missing for class ownership check"
		return
	fi

	local textkit_classes
	textkit_classes="$(grep -rn '^class_name[[:space:]]\+TextKit' --include='*.gd' "$dir" || true)"
	if [ -n "$textkit_classes" ]; then
		while IFS= read -r line; do
			[ -z "$line" ] && continue
			case "$line" in
				*/text_kit/*) ;;
				*) fail "$label: TextKit class outside text_kit/: $line" ;;
			esac
		done <<< "$textkit_classes"
	fi

	local xebug_in_textkit
	xebug_in_textkit="$(grep -rn '^class_name[[:space:]]\+Xebug' --include='*.gd' "$dir" \
		| grep '/text_kit/' || true)"
	if [ -n "$xebug_in_textkit" ]; then
		fail "$label: Xebug class under text_kit/:"
		echo "$xebug_in_textkit"
	fi
}

check_project() {
	local dir="$1"
	echo "checking installed project ($dir)"
	if [ ! -d "$dir" ]; then
		fail "installed project directory missing"
		return
	fi

	local markers
	markers="$(find "$dir" -name 'textkit_install.json' | sort || true)"
	local marker_count
	marker_count="$(printf '%s\n' "$markers" | grep -c . || true)"
	if [ "$marker_count" -gt 1 ]; then
		fail "multiple TextKit install markers ($marker_count):"
		echo "$markers"
	fi

	local textkit_dirs
	textkit_dirs="$(find "$dir" -type d -name 'text_kit' | sort || true)"
	local dir_count
	dir_count="$(printf '%s\n' "$textkit_dirs" | grep -c . || true)"
	if [ "$dir_count" -gt 1 ]; then
		fail "multiple text_kit directories ($dir_count):"
		echo "$textkit_dirs"
	fi
	if [ "$dir_count" -eq 0 ]; then
		echo "  no TextKit installed"
		return
	fi

	local bridges
	bridges="$(find "$dir" -type f -name '*textkit*bridge*.gd' | sort || true)"
	local bridge_count
	bridge_count="$(printf '%s\n' "$bridges" | grep -c . || true)"
	if [ "$bridge_count" -gt 1 ]; then
		fail "multiple TextKit bridges ($bridge_count):"
		echo "$bridges"
	fi

	local textkit_dir
	textkit_dir="$(printf '%s\n' "$textkit_dirs" | head -1)"

	local xebug
	xebug="$(grep -rn '^class_name[[:space:]]\+Xebug' --include='*.gd' "$textkit_dir" || true)"
	if [ -n "$xebug" ]; then
		fail "Xebug class under installed text_kit/:"
		echo "$xebug"
	fi

	local editor
	editor="$(grep -rnE '^[[:space:]]*@tool|EditorInterface|EditorPlugin' \
		--include='*.gd' --include='*.tscn' "$textkit_dir" || true)"
	if [ -n "$editor" ]; then
		fail "editor API under installed text_kit/:"
		echo "$editor"
	fi

	if [ -n "$markers" ]; then
		while IFS= read -r marker; do
			[ -z "$marker" ] && continue
			local version
			version="$(grep -o '"version": "[^"]*"' "$marker" | head -1 \
				| sed 's/.*: "//;s/"//')"
			echo "  installed TextKit: ${version:-unknown} ($marker)"
		done <<< "$markers"
	else
		echo "  TextKit installed without a textkit_install.json marker"
	fi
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
	literal="$(grep -rn 'res://addons/xebug' --include='*.gd' "$dir" \
		| grep -v '/tests/' || true)"
	if [ -n "$literal" ]; then
		fail "literal addon path in runtime/editor code:"
		echo "$literal"
	fi

	local markers
	markers="$(find "$dir" -name 'xebug_core_install.json' | wc -l | tr -d ' ')"
	local expected=1
	if [ "$label" = "textkit" ]; then
		expected=0
	fi
	if [ "$markers" -ne "$expected" ]; then
		fail "expected $expected core marker(s), found $markers"
	fi
}

if [ "${1:-}" = "--installed-project" ]; then
	if [ -z "${2:-}" ]; then
		echo "usage: $0 --installed-project <project_dir>" >&2
		exit 2
	fi
	check_project "$2"
	if [ "$FAIL" -ne 0 ]; then
		echo "installed-project checks failed"
		exit 1
	fi
	echo "installed-project checks passed"
	exit 0
fi

if [ ! -d "$DIST" ]; then
	echo "no dist/ directory; run tools/assemble_addons.sh first" >&2
	exit 1
fi

for artifact in "$DIST"/*; do
	[ -d "$artifact" ] || continue
	case "$(basename "$artifact")" in
		xebug)
			check_artifact "$artifact/addons/xebug" xebug
			check_textkit_markers "$artifact" "xebug" 1
			check_class_ownership "$artifact/addons/xebug" xebug
			;;
		textkit)
			check_artifact "$artifact/addons/text_kit" textkit
			check_textkit_markers "$artifact" "textkit" 1
			check_textkit_isolation "$artifact/addons/text_kit"
			check_class_ownership "$artifact/addons/text_kit" textkit
			;;
		test-logs) ;;
		*) ;;
	esac
done

if [ "$FAIL" -ne 0 ]; then
	echo "artifact checks failed"
	exit 1
fi
echo "all artifact checks passed"
