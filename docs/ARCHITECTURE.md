# Xebug — Architecture

Reference for how the Xebug packages are structured and how their pieces fit
together. This document describes the code as it exists in `packages/Xebug/` and
`packages/XebugLSP/`.

---

## 1. Overview

Xebug is a standalone, zero-dependency Godot 4 addon. It provides:

- a lazy runtime singleton (`XebugConsole`) that owns command registration,
  dispatch, and the in-game overlay;
- a set of companion debug tools that register commands through the same API;
- an optional editor addon (`XebugLSP`) for LSP/debug-protocol integration.

Hard constraint: no engine module, GDExtension, C#, or third-party package is
required. All runtime code is plain GDScript.

The addon must be installed as `addons/xebug_command_console/` because several
runtime entry points resolve their siblings through that `res://` path.

---

## 2. Package layout

```
packages/
├── XebugCore/                  canonical shared library (not installed as-is)
│   ├── runtime/
│   │   ├── xebug_console.gd          singleton: registry, dispatch, overlay UI
│   │   ├── xebug_console_plugin.gd   EditorPlugin: input action, tools menu, docks
│   │   ├── xebug_module.gd           base class for auto-discovered modules
│   │   ├── xebug_inspector.gd        scene-tree browser
│   │   ├── xebug_profiler.gd         performance overlay
│   │   ├── xebug_script_analyzer.gd  regex GDScript tokenizer
│   │   ├── xebug_logger.gd           structured log viewer
│   │   ├── xebug_input_monitor.gd    input event capture
│   │   ├── xebug_network_monitor.gd  multiplayer peer tracker
│   │   └── xebug_remote_channel.gd   runtime side of the editor bridge
│   ├── debug/
│   │   ├── xebug_debug_value.gd      shared typed value model
│   │   ├── xebug_watch.gd             watch definition
│   │   ├── xebug_watch_store.gd       watch persistence
│   │   ├── xebug_breakpoint.gd        breakpoint record
│   │   ├── xebug_breakpoint_store.gd  breakpoint persistence
│   │   └── xebug_debug_context.gd     shared workspace context
│   ├── ui/
│   │   ├── xebug_workspace_view.gd    session/breakpoint/watch/command tabs
│   │   ├── xebug_command_palette.gd   fuzzy command palette
│   │   ├── xebug_debug_overlay.gd     runtime overlay host (layer 310)
│   ├── editor/
│   │   └── xebug_editor_bridge.gd    EditorDebuggerPlugin session tab + remote control
│   ├── modules/
│   │   ├── README.md
│   │   ├── xebug_debugger.gd         eval, watches, logpoints, breakpoints
│   │   └── xebug_signal_viz.gd       signal audit + visualizer overlay
│   ├── scripts/
│   │   ├── signal_viz_canvas.gd      custom-drawn tree/hub/arrow canvas
│   │   ├── signal_source_tools.gd    regex static scanner
│   │   └── signal_health_audit.gd    healthy/orphaned/broken classification
│   └── tests/                        headless test suites + test_runner.tscn
├── Xebug/                       standalone product shell (plugin.cfg, README)
├── XebugDream/                  DreamEngine adapter/product shell
└── XebugLSP/                    optional alpha editor addon
```

`tools/assemble_addons.sh` composes `XebugCore` + the shells into `dist/`
artifacts: standalone (`addons/xebug_command_console/`), Dream adapter, and
Dream bundle. Only one `XebugCore` copy may be installed per project.

---

## 3. Runtime singleton lifecycle

`XebugConsole extends Node` and uses a manual static singleton:

- `XebugConsole.instance()` returns the live instance or lazily creates one and
  attaches it to the scene-tree root.
- `XebugConsole.peek_instance()` returns the live instance only; it never
  creates one. Teardown code must use `peek_instance()`.
- `_ready()` registers built-in commands and scans the modules directory.
- `_exit_tree()` tears down UI, disconnects signals, and clears the static
  reference.

No autoload entry is required.

---

## 4. Command registry and dispatch

The registry maps a normalized (lowercase) command name to metadata:

```gdscript
{ "handler": Callable, "help": String, "usage": String, "provider": String }
```

Public surface:

| Method | Purpose |
|--------|---------|
| `register_command(name, handler, help, usage, provider)` | Add or replace a command |
| `unregister_command(name)` | Remove a command |
| `has_command(name)` | Membership test |
| `register_alias(alias, target)` / `unregister_alias(alias)` / `get_aliases()` | Alias management |
| `execute_command(line)` | Parse, resolve, execute, normalize |
| `has_command`, `get_command_metadata`, `get_command_permission` | Introspection |

### Dispatch sequence

1. Parse the raw line. Tokens are split on whitespace/newlines; double-quoted
   spans are single tokens (unclosed quotes are literal).
2. Resolve aliases, then the handler (case-insensitive).
3. Enforce permissions. Destructive commands require the `--confirm` flag
   (`CONFIRM_FLAG`).
4. Call the handler with `PackedStringArray` arguments.
5. Normalize the return value into the result contract.
6. Emit `command_executed(command_name, success)`.

### Result contract

Every command returns a dictionary:

```gdscript
{ "ok": bool, "command": String, "message": String }
```

Handlers may return a bare string or bool; the dispatcher normalizes those.
Line output is capped at `MAX_LINE_LENGTH` characters.

Signals: `command_registered`, `command_unregistered`, `command_executed`,
`module_registered`, `module_unregistered`.

---

## 5. Module system

`XebugModule` is the base class for companion modules. A module sets metadata in
`_init()` and registers commands in `_register_commands()`.

`XebugConsole._scan_modules()` opens `res://addons/xebug_command_console/modules/`
once, instantiates every `.gd` there, and attaches instances that expose
`module_name` and `register_command()`. Discovery is automatic; no manual wiring
is needed.

Optional lifecycle hooks: `_build_ui()`, `_on_module_enabled()`,
`_on_module_disabled()`.

`XebugSignalViz` lives under `modules/` and is discovered this way. It also
exposes a lazy singleton (`instance()` / `peek_instance()`) for its overlay and
the `signal.*` command family.

---

## 6. In-game overlay UI

The overlay is built entirely in code:

- a `CanvasLayer` at layer `300` (configurable via `set_console_layer()`);
- a `PanelContainer` anchored 2%–98% horizontally and 4%–44% vertically when
  open, with a minimized title-strip mode;
- a `RichTextLabel` output with BBCode enabled and a rolling line buffer;
- a `TextEdit` command input supporting multi-line entry (`Shift+Enter`) and
  Enter-to-submit;
- a hint label that renders clickable usage/argument chips;
- a search bar (`Ctrl+F`) with regex filtering;
- a mouse blocker plus a passthrough toggle (`MOUSE_FILTER`/input routing);
- title-bar drag and bottom-edge resize handles.

Input mode is saved on open and restored on close/minimize. Systems that poll
`Input` should gate on `is_console_active()`.

Configuration setters: `set_max_output_lines`, `set_max_history_items`,
`set_console_layer`, `set_console_theme`, `set_panel_color`, `set_output_font`.

Command history is persisted to `user://xebug_history.json`.

---

## 7. Companion tools

| Tool | Entry point | Command prefix |
|------|-------------|----------------|
| Inspector | `xebug_inspector.gd` | `inspect.*` |
| Profiler | `xebug_profiler.gd` | `profiler.*` |
| Script Analyzer | `xebug_script_analyzer.gd` | `script.*` |
| Logger | `xebug_logger.gd` | `logger.*` |
| Input Monitor | `xebug_input_monitor.gd` | `input.*` |
| Network Monitor | `xebug_network_monitor.gd` | `net.*` |
| Signal Visualizer | `modules/xebug_signal_viz.gd` | `signal.*` |
| Debug Tooling | `modules/xebug_debugger.gd` | `dbg.*`, `watch.*`, `log.point`, `break.*` |

Each tool owns its own overlay/state and registers commands through
`XebugConsole`. The exception is the Signal Visualizer, which is discovered as a
module and also manages a custom-drawn canvas.

---

## 8. Signal Visualizer data flow

```
SignalSourceTools.scan_project()  ->  scan: {files:[{path, type, declared, connections, emits}]}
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

Canvas rendering order in `SignalVizCanvas._draw()`:

1. background in screen space;
2. `draw_set_transform(_view_offset, 0.0, Vector2(_zoom, _zoom))`;
3. arrows, hubs, tree rows, selection outline in world space.

File leaves store a plain `res://` path in `path`; the scan and audit reports use
the same shape, so `_file_anchors` lookups succeed and arrows are built. Icons
are drawn as vectors, so the view does not depend on an icon font.

See `planning/VISUAL_ARCHITECTURE.md` for design intent and `proposals/` for
in-flight work.

---

## 9. XebugLSP (optional, alpha)

`packages/XebugLSP/` is a separate editor addon. It contains an LSP client, a
debug client, JSON-RPC/protocol/transport layers, dockable panels, a diagnostics
and symbol browser, and a code-metrics engine. It bridges into Xebug when both
addons are enabled.

The package is alpha: protocol/transport/client layers compile, but the UX panels
and bridge have not been validated end-to-end. Its test suites are private and
excluded from the public repository, and the CI workflow only exercises the
`Xebug` package.

---

## 10. Editor plugin

`xebug_console_plugin.gd` (`EditorPlugin`):

- registers the `DEBUG_CONSOLE` input action on first enable;
- adds a **Project → Tools → Xebug** submenu;
- owns the Lines-of-Code panel and the Signal Visualizer dock;
- tears down docks and panels in `_exit_tree()`.

The plugin never owns runtime state; the console and companion tools do.

---

## 11. Testing and CI

- `tests/test_runner.tscn` / `test_runner.gd` discover and run every
  `test_*` method in `*_test.gd` under `tests/`.
- Each test returns `{ok: bool, message: String}`.
- Current coverage: 17 suites, 151 tests. Run headless with:
  ```
  godot --path <project> --headless res://addons/xebug_command_console/tests/test_runner.tscn
  ```
- CI (`.github/workflows/test.yml`) copies `packages/Xebug/` into a scratch
  project and runs the suite headless on Godot 4.7.

A clean run reports `0 failed, 0 errors` and no `SCRIPT ERROR` lines. Expected
negative-path errors (for example, registering an empty command name) are printed
by design.

---

## 12. Extension points

- **New command:** `register_command()` from any provider script.
- **New tool:** extend `XebugModule` and place it under `modules/`.
- **Custom UI:** use the configuration setters, or read the overlay structure in
  `xebug_console.gd`.
- **New SignalViz analysis:** extend `SignalSourceTools` / `SignalHealthAudit`;
  the canvas consumes their dictionary shapes.

Do not introduce external dependencies or hardcode engine binaries. Keep the
public result contract (`ok / command / message`) stable.
