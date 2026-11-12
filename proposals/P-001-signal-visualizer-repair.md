# P-001 — Signal Visualizer Repair

**Status:** Superseded (2026-11-11) — repair-only scope closed by the SignalViz v1.0 redesign. The v1.0 work absorbs and extends the fixes below; see `planning/Xebug_SignalViz/REDESIGN_V1.0.md` and `docs/SIGNAL_VISUALIZER.md`.
**Date:** 2026-11-07
**Owner:** TBD
**Target repository:** `~/Godot/Tools/xebug_master/Xebug` (`packages/Xebug/`)
**Related:**
- `~/Godot/Tools/xebug_master/planning/Xebug_SignalViz/REDESIGN_V1.0.md` (v1.0 implementation source of truth)
- `~/Godot/Tools/xebug_master/Xebug/docs/SIGNAL_VISUALIZER.md` (public guide)
- `~/Godot/Tools/xebug_master/planning/Xebug_SignalViz/docs/VISUAL_ARCHITECTURE.md` (historical design intent)
- `~/Godot/Tools/xebug_master/planning/Xebug_SignalViz/docs/XEBUG_PROPOSAL.md` (handoff proposal)
- `~/Godot/Tools/xebug_master/planning/BACKLOG.md`, `WORKFLOW.md`, `XEBUG_UPDATE.md`
- DreamEngine `docs/REVIEW_2026-10-24.md` §A3 (rename-sweep string damage)
- DreamEngine `engine/VENDOR.md` (vendoring + sync procedure)

---

## 1. Summary

The **console side** of the Signal Visualizer works: `signal.audit`, `signal.orphans`,
`signal.verify`, `signal.list`, `signal.scan`, `signal.watch`, `signal.watching`, and
`signal.viz` all run and return the expected `{ok, command, message}` contract.

The **canvas side** — the zoomable filesystem tree + signal-hub + arrow graph that is
the whole point of the feature — is broken in four independent ways:

1. It never applies its zoom/pan transform, so the view is static.
2. It never draws any arrows, because the tree stores paths under a different key than
   the scanner emits.
3. Row icons render as tofu, because FontAwesome glyphs are drawn with a system font
   that does not contain them.
4. Zoom anchoring is mathematically wrong and mixes global/local coordinates.

This proposal asks for approval to repair the canvas in the **master** repository, then
re-sync the vendored copies. It is scoped to correctness of the existing design — it
does **not** propose the deferred UX/visual overhaul (Phase 7), tree-sitter parsing, or
any new dependency.

---

## 2. Where the code lives

The Signal Visualizer is duplicated across five locations. All are byte-identical for
the canvas and helper scripts; the only semantic difference is the three corrupted
strings in §4.6.

| Copy | Path | Notes |
|---|---|---|
| **Master (fix here)** | `~/Godot/Tools/xebug_master/Xebug/packages/Xebug/` | git repo, `fe1baf8` per `VENDOR.md` |
| Vendored (engine) | `<DreamEngine>/engine/addons/xebug_command_console/` | target of `engine/VENDOR.md` |
| Workshop | `~/Godot/Tools/Workshop/addons/Xebug/` | older/diverged copy |
| GUIxToolkit | `~/Godot/Tools/guixtoolkit_master/GUIxToolkit-Standalone/addons/xebug_command_console/` | |
| Planning standalone | `~/Godot/Tools/xebug_master/planning/Xebug_SignalViz/` | test project + design docs |

### Files involved (in `packages/Xebug/`)

| File | Role | Lines |
|---|---|---|
| `modules/xebug_signal_viz.gd` (`XebugSignalViz`) | module: 12 `signal.*` commands, runtime overlay, owns canvas | 989 |
| `xebug_console_plugin.gd` | editor plugin: `Signal Visualizer` bottom dock, builds tree, feeds canvas | 662 |
| `scripts/signal_viz_canvas.gd` (`SignalVizCanvas`) | custom-drawn tree + hubs + Bezier arrows, zoom/pan | 704 |
| `scripts/signal_source_tools.gd` (`SignalSourceTools`) | regex static scanner of `.gd`/`.tscn` | ~365 |
| `scripts/signal_health_audit.gd` (`SignalHealthAudit`) | healthy / orphaned / broken classification | ~230 |

### Data flow

```
SignalSourceTools.scan_project()  ->  scan: {files:[{path:"res://…", type, declared, connections, emits}]}
SignalHealthAudit.audit(scan)     ->  report: {healthy[], orphaned[], broken[], summary{}}

editor dock:  xebug_console_plugin._refresh_signal_viz()
                -> _build_tree_from_scan(scan)
                -> canvas.set_tree_data(tree)
                -> canvas.set_signal_data(report, scan)
runtime:      XebugSignalViz._cmd_viz()
                -> _get_cached_scan()
                -> _build_filesystem_tree(scan)
                -> canvas.set_tree_data(tree)
                -> canvas.set_signal_data(audit, scan)
```

Canvas rendering: `set_tree_data` -> `_build_flat_list`; `set_signal_data` -> `_build_hubs`
-> `_build_arrow_routes`; `_draw()` renders background, arrows, hubs, rows, selection.

---

## 3. Acceptance criteria

The feature is considered repaired when **all** of the following hold in both the editor
dock and the runtime `signal.viz` overlay:

- [ ] Mouse-wheel zoom changes the rendered scale and keeps the world point under the
      cursor stationary (within a pixel).
- [ ] Middle-mouse drag pans the rendered view.
- [ ] Arrows render and are colour/line-style correct:
      declared = cyan solid, connect = green dashed, emit = orange dotted,
      broken = red, orphaned = yellow.
- [ ] File/folder icons render visibly (no tofu / blank boxes).
- [ ] The overlay open/close toggles the canvas, not just the text panel.
- [ ] No `"DreamFERRED"` or `"DreamSave"` strings remain anywhere.
- [ ] `signal.audit`, `signal.orphans`, `signal.verify` behaviour is unchanged.
- [ ] `godot --headless --check-only` is clean for all five files, and
      `godot --headless --quit` on the engine harness prints no `SCRIPT ERROR` /
      `Parse Error` / `Compile Error`.
- [ ] New unit tests (see §6) pass.

---

## 4. Findings

Severity: **H** = feature broken, **M** = visibly wrong, **L** = cosmetic/minor.

### 4.1 — H — Zoom/pan never affect rendering

`signal_viz_canvas.gd:164` `_draw()` draws everything in world coordinates and never
calls `draw_set_transform(...)`. The wheel handler and middle-drag mutate `_zoom` and
`_view_offset`, and `_screen_to_world()` uses them for hit-testing, but the rendered
output ignores both. Result: the canvas is visually static; after a wheel event the
click hit-test also desynchronises from what is drawn.

**Fix:** apply the view transform inside `_draw()` and draw the background in screen
space:

```gdscript
func _draw() -> void:
	_draw_background()                                   # screen space
	draw_set_transform(_view_offset, 0.0, Vector2(_zoom, _zoom))
	_draw_arrows()
	_draw_hubs()
	for i: int in range(_flat_rows.size()):
		_draw_row(i)
	_draw_selection_outline()
```

### 4.2 — H — Arrows never render (path-key mismatch)

Both tree builders store a file leaf's `path` as `"<type>:<res:// path>"`:

- module: `modules/xebug_signal_viz.gd:965`
  `"path": file_type + ":" + built_path if not file_type.is_empty() else built_path`
- plugin: `xebug_console_plugin.gd:637`
  `"path": String(file_scan.get("type", "")) + ":" + built`

But `SignalSourceTools.scan_project()` emits plain `"res://…"` paths, and the audit
report's `declared_in[].file` also uses `"res://…"`. The canvas keys `_file_anchors`
from the (prefixed) tree path (`signal_viz_canvas.gd:458-465`) but looks files up with
the raw scan path in `_build_arrow_routes` (`:477, :494, :508, :521`). Every lookup
returns `-1`, so **no arrow is ever appended**.

**Fix:** store the real `res://` path on the node (`"path": built`) and keep the type in
the existing `file_type` field. If an opaque unique key is still wanted, add a separate
`"key"` field; do not overload `path`. Apply to both builders. (Optionally have the
plugin reuse the module's builder to remove the duplication.)

### 4.3 — M — Icons render as tofu

`signal_viz_canvas.gd:82-95` returns FontAwesome private-use codepoints (`\uf07b`,
`\uf07c`, `\uf1c9`, `\uf1b2`, `\uf15b`) which are then drawn with `SystemFont.new()`
(`:195-203`, `:268`, `:587`). No FontAwesome font is loaded, so these are missing glyphs.

**Fix (choose one, decision in §7):**
- (a) draw simple vector icons with `draw_rect`/`draw_line`/`draw_polygon` (matches the
  Phase 7 "custom-drawn icons" intent; no asset, no dependency), or
- (b) use ASCII/`[*]` text tags, or
- (c) bundle a FontAwesome `.ttf` and load it once (adds an asset + licence to track —
  not preferred given the zero-dependency goal).

Additionally cache the font once (`var _font: Font = ThemeDB.fallback_font`) instead of
allocating `SystemFont.new()` on every glyph of every row on every redraw.

### 4.4 — M — Zoom anchoring is wrong, and coordinates are mixed

`signal_viz_canvas.gd:326-332`:

```gdscript
var world_before: Vector2 = (screen_point - _view_offset) / _zoom
_zoom = clamped
var world_after: Vector2 = (screen_point - _view_offset) / _zoom
_view_offset += (world_before - world_after) * _zoom
```

The correct invariant is `_view_offset = screen_point - world_before * new_zoom`; the
current expression has the sign inverted (the view drifts/pans the wrong way). Separately,
`_on_mouse_button` passes `event.global_position` into `_screen_to_world` (`:109, :112`),
which expects control-local coordinates.

**Fix:**

```gdscript
func _zoom_at(screen_point: Vector2, target_zoom: float) -> void:
	var world_before: Vector2 = _screen_to_world(screen_point)
	_zoom = clampf(target_zoom, ZOOM_MIN, ZOOM_MAX)
	_view_offset = screen_point - world_before * _zoom
	queue_redraw()
```

and use `event.position` (local) consistently in `_gui_input`.

### 4.5 — L/M — Overlay toggle does not show the canvas

`modules/xebug_signal_viz.gd:199` `_set_viz_open()` toggles `_viz_layer` but not the
`CanvasLayer` that holds `_viz_canvas` (built at `:183-193`, hidden). Only `_cmd_viz`
(`:899-902`) toggles the canvas layer. The close button therefore hides the text panel but
leaves the canvas state inconsistent.

**Fix:** keep a member reference to the canvas layer and toggle it in `_set_viz_open()`;
make `_cmd_viz` call `_set_viz_open()` so both paths share state.

### 4.6 — L — Rename-sweep string corruption (vendored copies only)

These are Dream-rename artifacts present only in the vendored copies; master is clean:

- `modules/xebug_signal_viz.gd:291` — `"DreamFERRED"` should be `"DEFERRED"`.
- `xebug_console_plugin.gd` — `"DreamSave"` should be `"Save"` (two occurrences).

Fixing in master and re-syncing resolves these; if the vendored copy is patched directly
instead, restore these three strings.

### 4.7 — L — Minor cleanups

- `modules/xebug_signal_viz.gd:946-947` — dead loop (`for sig_name … : pass`); remove.
- `_draw_tree_lines` (`signal_viz_canvas.gd:234-268`) draws both a horizontal line and a
  box-drawing glyph elbow; keep one.
- `_estimate_text_width` (`:419`) is a rough multiplier used for the "N sig / N conn"
  offset; acceptable, but note it will drift with the real font.

---

## 5. Proposed change set (by file)

| File | Change |
|---|---|
| `scripts/signal_viz_canvas.gd` | §4.1 transform; §4.3 icon + cached font; §4.4 zoom math + local coords; §4.2 arrow keys (consumes fixed paths); §4.7 tidy |
| `modules/xebug_signal_viz.gd` | §4.2 real path in `_build_filesystem_tree`; §4.5 canvas-layer toggle; §4.6 string; §4.7 dead loop |
| `xebug_console_plugin.gd` | §4.2 real path in `_build_tree_from_scan`; §4.6 strings; optional reuse of module builder |
| `scripts/signal_source_tools.gd` | none expected (verify path shape only) |
| `scripts/signal_health_audit.gd` | none expected (verify `declared_in[].file` shape) |

No new dependencies. No change to the command result contract.

---

## 6. Test plan

### Automated (new, in the planning standalone project or a `tests/` script)

> Implemented as `packages/Xebug/tests/signal_viz_test.gd` (5 tests) and run by
> the standard `test_runner.tscn` suite.

1. **View-transform round trip:** `_screen_to_world(_world_to_screen(p)) ≈ p`.
2. **Zoom anchor invariant:** pick `s`, `world_before = _screen_to_world(s)`; call
   `_zoom_at(s, 2.0)`; assert `_world_to_screen(world_before) ≈ s`.
3. **Path-key consistency:** feed a synthetic scan with `files:[{path:"res://a.gd",
   type:"gdscript", connections:[{signal_name:"tick"}], declared:[{signal_name:"tick"}]}]`;
   assert the built tree leaf `path == "res://a.gd"` and `_file_anchors` contains it, and
   that `_build_arrow_routes()` appends at least one arrow.
4. **String hygiene:** grep gate that no `"DreamFERRED"` / `"DreamSave"` exists.

### Manual / integration

1. Open the engine harness; enable Xebug; `Project > Tools > Xebug > Signal Visualizer`.
2. Verify icons, wheel zoom (cursor-anchored), middle-drag pan, and that arrows appear
   with correct colours/styles against the example project's signals.
3. Run `signal.viz` in the runtime console and confirm the overlay toggles the canvas.
4. Re-run `signal.audit` / `signal.orphans` / `signal.verify`; confirm unchanged output.

### Compile gates (per Xebug `AGENTS.md` and DreamEngine `AGENTS.md`)

```
godot --headless --check-only --path <project> --script res://addons/xebug_command_console/scripts/signal_viz_canvas.gd
godot --headless --check-only --path <project> --script res://addons/xebug_command_console/modules/xebug_signal_viz.gd
godot --headless --check-only --path <project> --script res://addons/xebug_command_console/xebug_console_plugin.gd
godot --headless --quit --path <project>
```

A clean result prints no `SCRIPT ERROR` / `Parse Error` / `Compile Error`.

---

## 7. Open questions (resolved 2026-11-09)

**Decisions taken:**
1. **Icon strategy** (§4.3): custom-drawn vectors. No font asset is bundled.
2. **Path key** (§4.2): drop the `"<type>:"` prefix outright; the type remains in
   the separate `file_type` field.
3. **Deduplicate builders:** deferred. The editor plugin keeps its own builder
   for now; it was updated with the same path fix.

Original questions retained for context:
1. **Icon strategy** (§4.3): custom-drawn vectors (recommended), ASCII tags, or bundle a
   FontAwesome font? This affects whether the addon gains a data asset.
2. **Path key** (§4.2): drop the `"<type>:"` prefix outright, or keep it as a separate
   `"key"` field? Confirm nothing outside the canvas relies on the prefixed `path`.
3. **Deduplicate builders:** should the editor plugin call `XebugSignalViz`'s tree builder
   instead of maintaining its own copy? (Nice-to-have; not required for the fix.)

---

## 8. Deployment / sync

1. Fix in the master repo: `~/Godot/Tools/xebug_master/Xebug/packages/Xebug/`.
2. Compile-check against a project with Xebug installed.
3. Re-sync the vendored copies using the procedure in DreamEngine `engine/VENDOR.md`
   (`rsync` from master), targeting:
   - `<DreamEngine>/engine/addons/xebug_command_console/`
   - `~/Godot/Tools/Workshop/addons/Xebug/`
   - `~/Godot/Tools/guixtoolkit_master/GUIxToolkit-Standalone/addons/xebug_command_console/`
4. **Line endings:** the master files are CRLF; the engine-vendored files are LF. Normalise
   during sync (or add an `engine/.gitattributes` rule for `engine/addons/**`) so the
   vendored diff does not carry CRLF-only churn — this was flagged in
   `docs/REVIEW_2026-10-24.md` §C2.
5. Update the commit/tag column in `engine/VENDOR.md` after the sync.
6. Add a line to `~/Godot/Tools/xebug_master/planning/BACKLOG.md` pointing at this
   proposal while it is in flight.

---

## 9. Suggested implementation order

1. §4.2 path-key fix (unblocks arrows) + §4.1 transform — the two H items.
2. §4.4 zoom math/coords (needed once the transform is live).
3. §4.3 icons + cached font.
4. §4.5 overlay toggle.
5. §4.6 strings + §4.7 cleanups.
6. Tests, compile gates, re-sync, `VENDOR.md` update.

---

## 10. Explicit non-goals

- The Phase 7 visual overhaul (custom chrome, gradients, window ornaments) stays parked.
- No tree-sitter/GodotTS integration (Phase 6); regex parsing is retained.
- No incremental re-scan / file-watch (Phase 5).
- No new runtime dependency; no reference to `Xedats`, `AutoloadManager`, or any external
  package from the visualizer.
