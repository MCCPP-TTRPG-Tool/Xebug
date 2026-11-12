#!/usr/bin/env bash
# Materialize the stable source-tree addon paths used by Foundry.
#
# Outputs (gitignored):
#   addons/xebug_command_console/   native + DreamEngine tool core
#   addons/xebug_dream/             DreamEngine adapter
#
# The generated dist/ artifacts remain the release products; this script only
# creates stable local paths for linked development and catalogue scans.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/addons"

bash "$ROOT/tools/assemble_addons.sh" standalone
bash "$ROOT/tools/assemble_addons.sh" dream-adapter

rm -rf "$OUT/xebug_command_console" "$OUT/xebug_dream"
mkdir -p "$OUT"
cp -R "$ROOT/dist/xebug-standalone/addons/xebug_command_console" "$OUT/xebug_command_console"
cp -R "$ROOT/dist/xebug-dream-adapter/addons/xebug_dream" "$OUT/xebug_dream"

echo "materialized $OUT/xebug_command_console and $OUT/xebug_dream"