# Xebug v1.1.0

A standalone, zero-dependency Godot 4 runtime debug console with an in-game overlay UI, a built-in companion tool suite, and an optional LSP/Debug protocol addon for in-editor code intelligence and debugging.

```
XebugConsole.instance()   # That's it. No autoload. No project settings.
```

---

## Packages

| Package | Path | Purpose |
|---------|------|---------|
| **XebugCore** | `packages/XebugCore/` | Shared runtime, debug models, UI, and tests (canonical source) |
| **Xebug** | `packages/Xebug/` | Standalone product shell; assembled with XebugCore |
| **XebugDream** | `packages/XebugDream/` | DreamEngine-aware adapter/product shell |
| **XebugLSP** | `packages/XebugLSP/` | *(optional, alpha)* Editor plugin — LSP client, debug client, 4 dockable panels, Xebug console bridge, code metrics engine |

Both are standalone and zero-dependency.  XebugLSP integrates with Xebug automatically if both are enabled.

> **XebugLSP is in early alpha.**  The foundational protocol, transport, and client layers are implemented and compile-clean, but the UX panels and bridge module have not yet been validated end-to-end in real workflows.  It is included for preview and experimentation.

---

## Features

- **Lazy singleton** — call `XebugConsole.instance()` from anywhere; no autoload configuration
- **In-game overlay** — draggable, resizable, minimizable console panel with BBCode output
- **7 built-in commands** — `help`, `commands`, `inspect`, `history.clear`, `search`, `search.clear`, `providers`
- **Debug workspace** — shared overlay/editor dock with live breakpoints, watches, session state, and a command palette (`dbg.ui`, `dbg.palette`)
- **Editor bridge** — remote console requests/responses and events over Godot's debug protocol (`xebug:` capture), plus editor-side Continue/Step Over/Step In/Step Out/Pause controls and built-in breakpoint mirroring
- **DreamEngine pause pump** — `modules/dream_debug` keeps the in-game overlay interactive while paused, enabling overlay-driven Continue/Step when the debugger is attached
- **Native breakpoint enrichment** — conditional breakpoints, hit counts, logpoints, and run-to-line evaluated inside the GDScript VM
- **Paused-frame inspection** — call stack, locals, members, globals, and in-frame evaluation (`debug.stack/locals/members/globals/eval_frame`)
- **Native line watchpoints** — watch expressions evaluated each line with change events and optional break (`debug.watch.*`)
- **8 companion tools** — inspector, profiler, script analyzer, logger, input monitor, network monitor, signal visualizer, debug tooling
- **Signal Visualizer v1.1** — project-wide static signal workbench shared by the editor dock and runtime overlay: a divided workspace with a three-column filesystem tree, a state-grouped signal board (broken/orphaned/healthy), and a Graph tab with the v1.0 world-space canvas; search spotlight, category filters, cross-pane selection sync, and `signal.viz.*` commands
- **274 tests** across 30 test suites (standalone, adapter-absent, bundle-import, and dream-present verified with the committed matrix script)
- **Zero dependencies** — pure GDScript, no C#, no GDExtension

### XebugLSP Addon *(new in v1.1.0 — alpha)*

> **Status: Early alpha.** Package compiles clean and the protocol/client layers function, but the UX panels and bridge have not been validated end-to-end. Included for preview — expect rough edges.

- **LSP Client** (port 6005) — hover, go-to-definition, references, document symbols, completion, formatting, rename, signature help
- **Debug Client** (port 6006) — breakpoints, call stack, variable inspector, step controls, output capture
- **4 Dockable Panels** — Symbol Browser, Diagnostics, Breakpoints, Debugger
- **13 Console Commands** — `lsp.symbols`, `lsp.references`, `lsp.diagnostics`, `debug.stack`, `debug.variable`, `metrics.project`, and more
- **Code Metrics Engine** — symbol counts, diagnostic density, unused symbol detection, project aggregation

---

## Installation

### Xebug (required)

1. Build the standalone artifact: `tools/assemble_addons.sh standalone`.
2. Copy `dist/xebug-standalone/addons/xebug_command_console/` into your project's `addons/xebug_command_console/`.
3. Enable the plugin in **Project → Project Settings → Plugins**.
4. Open the console with the `` ` `` key (backtick), or call `XebugConsole.instance()`.

The editor plugin auto-registers the `DEBUG_CONSOLE` input action on first enable.

### XebugDream (DreamEngine, optional)

- **Capability-probed `dream.*` namespace** — registers only when the DreamEngine singleton is present
- **Read-only engine observability** — flags, event bus, save slots/timeline/replay, ECS worlds/entities/components, telemetry
- **Watch sources** — ECS component/field observer, event-bus tap, non-draining telemetry samples
- **Native probe** — ObjectDB counts, live object listing, and memory counters via `DreamDebugServer` (`dream.probe.*`)
- **Stock-Godot safe** — duck-typed adapters parse and import without DreamEngine

1. Build the adapter: `tools/assemble_addons.sh dream-adapter` (or `dream-bundle` for a self-contained install).
2. Copy `dist/xebug-dream-adapter/addons/xebug_dream/` into your project's `addons/xebug_dream/` (composed install; requires the standalone Xebug addon).
3. Enable the plugin in **Project → Project Settings → Plugins**.

Never install two XebugCore copies in one project.

### XebugLSP (optional)

1. Copy `packages/XebugLSP/` into your project's `addons/XebugLSP/`.
2. Enable the plugin in **Project → Project Settings → Plugins**.
3. The LSP client connects automatically on port 6005 (requires a running Godot editor).
4. For debug support, launch Godot with: `godot --editor --debug-server tcp://127.0.0.1:6006`

---

## Quick Start

```gdscript
# Get the console — creates it if it doesn't exist yet
var console: XebugConsole = XebugConsole.instance()

# Register a command from your game
func _ready() -> void:
    XebugConsole.instance().register_command(
        "game.heal",
        _cmd_heal,
        "Heal the player.",
        "game.heal [amount]",
        "MyGame"
    )

func _cmd_heal(args: PackedStringArray) -> Dictionary:
    var amount: int = 10
    if args.size() > 0:
        amount = int(args[0])
    # ... apply healing ...
    return {"ok": true, "command": "game.heal", "message": "Healed %d HP." % amount}
```

See `packages/Xebug/COMMAND_AUTHORING.md` for the full command-writing guide.

---

## Companion Tools

All tools initialize lazily on first use. No setup required.

| Tool | File | Commands |
|------|------|----------|
| **Inspector** | `xebug_inspector.gd` | `inspect.scene`, `inspect.path`, `inspect.property` |
| **Profiler** | `xebug_profiler.gd` | `profiler.toggle`, `profiler.snapshot`, `profiler.mode`, `profiler.threshold` |
| **Script Analyzer** | `xebug_script_analyzer.gd` | `script.info`, `script.list_funcs`, `script.list_signals`, `script.list_vars`, `script.hierarchy`, `script.clear_cache` |
| **Logger** | `xebug_logger.gd` | `logger.toggle`, `logger.level`, `logger.clear`, `logger.snapshot`, `logger.add`, `logger.search` |
| **Input Monitor** | `xebug_input_monitor.gd` | `input.toggle`, `input.snapshot`, `input.clear`, `input.filter` |
| **Network Monitor** | `xebug_network_monitor.gd` | `net.toggle`, `net.snapshot`, `net.clear`, `net.status`, `net.log` |
| **Signal Visualizer** | `modules/xebug_signal_viz.gd` | `signal.audit`, `signal.orphans`, `signal.verify`, `signal.list`, `signal.info`, `signal.connections`, `signal.incoming`, `signal.scan`, `signal.watch`, `signal.unwatch`, `signal.watching`, `signal.viz`, `signal.viz.rescan`, `signal.viz.filter`, `signal.viz.focus`, `signal.viz.reset`, `signal.viz.export` |
| **Debug Tooling** | `modules/xebug_debugger.gd` | `dbg.eval`, `dbg.watch.*`, `watch.property`, `log.point`, `break.*`, `debug.*`, `dbg.ui`, `dbg.palette`, `xebug.capabilities`, `dbg.session` |

---

## Docs

- `packages/Xebug/COMMAND_AUTHORING.md` — writing and registering commands
- `packages/Xebug/modules/README.md` — creating companion modules
- `docs/ARCHITECTURE.md` — package layout and internals
- `docs/SIGNAL_VISUALIZER.md` — Signal Visualizer user and maintenance guide
- `docs/DEBUGGING.md` — debugger workflow, tiers, safety, and budgets
- `docs/RELEASE_NOTES.md` — debug tooling release notes

---

## License

MIT — see `LICENSE`.
