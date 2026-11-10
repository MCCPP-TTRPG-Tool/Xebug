# Xebug — Debug Tooling Release Notes

**Version:** 1.1.0 (debug tooling expansion)
**Date:** 2026-11-09

This release turns Xebug from a runtime console into a two-tier debugger while
keeping the standalone addon zero-dependency.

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
- 158 tests across 18 suites.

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
