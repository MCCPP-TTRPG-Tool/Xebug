#!/usr/bin/env bash
# Materialize the stable source-tree addon path used by Foundry.
#
# Outputs (gitignored):
#   addons/xebug/   Xebug tool core
#
# The generated dist/ artifacts remain the release products; this script only
# creates stable local paths for linked development and catalogue scans.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/addons"

bash "$ROOT/tools/assemble_addons.sh" xebug

rm -rf "$OUT/xebug"
mkdir -p "$OUT"
cp -R "$ROOT/dist/xebug/addons/xebug" "$OUT/xebug"

echo "materialized $OUT/xebug"
