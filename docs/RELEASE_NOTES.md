# Xebug — Debug Tooling Release Notes

**Version:** 1.1.0 (debug tooling expansion)
**Date:** 2026-11-09

This release turns Xebug from a runtime console into a two-tier debugger while
keeping the standalone addon zero-dependency.

---

## SignalViz v1.1 — Divided Viewport (2026-11-11)

Signal Visualizer split-workspace redesign. Guide: `docs/SIGNAL_VISUALIZER.md`;
spec: `planning/Xebug_SignalViz/REDESIGN_V1.1_DIVIDED_VIEW.md`.

### New

- `SignalVizFileTree` (`extends Tree`): Godot-style three-column filesystem
  (`Name`/`Sig`/`Conn`), visible `res://` root, expanded folders, folder/`.gd`/
  `.tscn` colors, per-row path metadata, selection/activation signals, and
  related-path background highlighting.
- `SignalVizBoard` (`extends ScrollContainer`): scrollable signal cards grouped
  `BROKEN → ORPHANED → HEALTHY`, state-bordered cards with declaration/
  connection/emit counts, up to 3 related files plus `+N`, broken target
  methods, single-click select, double-click activate, search-spotlight dimming,
  and category filters that hide cards and empty sections.
- `SignalVizPanel` is now an `HSplitContainer`: filesystem pane (min 260 px,
  initial split ~300) beside a `TabContainer` with **Signals** (default board)
  and **Graph** (the v1.0 canvas).
- `SignalVizCanvas.select_element(kind, key)`: select and redraw without changing
  zoom or pan, used for cross-pane sync.

### Changed

- Selection is shared across the file tree, board, graph, and detail pane;
  related elements highlight without being hidden.
- `signal.viz` opens the split workspace on the Signals tab; `signal.viz.focus`
  switches to the appropriate pane and reveals the element.
- The public `signal.*` command names and result contract are unchanged.

### Tests

- 274 tests pass standalone; 274 pass with the adapter absent.
- Xebug matrix rows `bundle-import` (clean) and `dream-present` (checks pass)
  also verified with the committed matrix script.

---

## SignalViz v1.0 (2026-11-11)

Signal Visualizer redesign. Guide: `docs/SIGNAL_VISUALIZER.md`; spec:
`planning/Xebug_SignalViz/REDESIGN_V1.0.md`.

### New

- Pure layer: `SignalVizModel`, `SignalVizTree`, `SignalVizLayout`,
  `SignalVizFilter`, `SignalScanCache`, `SignalWatchController`.
- `SignalVizPanel`: search spotlight, category toggles, builtins toggle,
  Fit/Reset/Rescan, one-line legend, and a detail pane with `res://path:line`.
- Commands: `signal.viz.rescan`, `signal.viz.filter`, `signal.viz.focus`,
  `signal.viz.reset`, `signal.viz.export`.

### Changed

- `SignalVizCanvas` rewritten as presentation/input only: stable world layout,
  viewport culling, zoom LOD, cursor-anchored zoom, middle/right-drag pan,
  selection/focus/dimming, cached sampled-polylines, Okabe–Ito palette.
- Runtime and editor dock share one scan snapshot and one graph panel.
- `signal.watch` opens only the compact watch panel; the graph is `signal.viz`.
- `signal.unwatch *` now unwatches all nodes; unwatch really disconnects.

### Fixed

- Scanner: comment/string state machine, `.tscn` attribute parsing, efficient
  line lookup.
- Audit: per-file resolution, builtin whitelist, no input mutation.

### Tests

- 251 tests pass across 28 suites; standalone/adapter-absent/bundle-import
  clean; Dream-present checks pass.

---

## Highlights

### Standalone (stock Godot)

- Debug workspace overlay and editor dock (Session, Breakpoints, Watches,
  Commands) with `dbg.ui` / `dbg.palette`.
- Persistent watch expressions, property watchpoints, logpoints, breakpoint
  management, `inspect.set` / `inspect.undo`, and `dbg.eval`.
- Expression safety: dangerous identifiers are blocked unless `--unsafe`.
- Editor bridge: remote command prompt, session tab, built-in breakpoint
  mirroring, Continue/Step/Pause controls.
- 158 tests across 18 suites (release-time count; current: 251 across 28).

### DreamEngine tier

- Pause pump keeps the in-game overlay interactive while paused.
- Native conditional breakpoints, hit counts, logpoints, and run-to-line.
- Paused-frame inspection: stack, locals, members, globals, in-frame evaluation.
- 64 native line watchpoints with change events and optional break.
- DreamEngine watch sources: ECS component/field observer, event-bus tap,
  non-draining telemetry samples.
- `DreamDebugServer` native probe: ObjectDB counts, object listing, memory.

### Packaging

- Shared `packages/XebugCore/` source with standalone and DreamEngine shells.
- `tools/assemble_addons.sh` builds standalone, Dream adapter, and Dream bundle
  artifacts; `tools/check_addons.sh` enforces one-core and no-leak rules;
  `tools/test_matrix.sh` runs standalone, adapter-absent, bundle-import, and
  Dream-present checks.
- `.gitattributes` normalizes line endings; CI runs the matrix.

---

## Compatibility

- Stock Godot 4.7 addon: unchanged drag-and-drop install as
  `addons/xebug_command_console/`.
- DreamEngine fork: debug/editor builds only; release templates exclude the
  debug module. The pause pump requires an attached debugger session.
- No new runtime dependencies; no autoload required.

---

## Known issues / follow-ups

- DAP `condition` / `hitCondition` / `logMessage` pass-through is not wired.
- Hit targets use `hit_count >= target` semantics (break on the target and
  subsequent hits).
- Preview `dream_audio` / `dream_telemetry` fork modules do not compile in this
  tree; builds use `module_dream_audio_enabled=no module_dream_telemetry_enabled=no`.
- The editor may abort on shutdown in pre-existing `editor/editor_node.cpp`
  cleanup (`is_cmdline_mode`); unrelated to the debugger path.
- Overlay interaction while paused requires the DreamEngine pause pump; manual
  editor-run verification is still recommended.
