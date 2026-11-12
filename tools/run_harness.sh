#!/usr/bin/env bash
# Materialize the addons and run the headless dev harness.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
"$ROOT/tools/materialize_addons.sh"
godot --headless --editor --path "$ROOT" --quit
godot --headless --path "$ROOT" --quit-after 5