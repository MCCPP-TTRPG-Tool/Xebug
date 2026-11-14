# Xebug: Runtime Debug Console v1.1.0

Zero-dependency Godot 4 runtime debug console with an in-game overlay UI
and a suite of companion tools.

**Package name:** `Xebug`
**Runtime singleton:** `XebugConsole`
**Version:** 1.1.0

---

## Runtime model

`XebugConsole` is a lazy self-managing singleton: no autoload or project settings
entry required. Call `XebugConsole.instance()` from any script to initialize it.
The singleton attaches to the active scene tree root and stays alive until the
scene tree is freed.

---

## Setup

1. Build the release artifact: `tools/assemble_addons.sh xebug`.
2. Copy `dist/xebug/addons/xebug/` into your project's `addons/` directory.
3. Enable the plugin in **Project → Project Settings → Plugins**.
4. The plugin auto-registers the `DEBUG_CONSOLE` input action (default key: backtick `` ` ``). No manual Input Map setup is required.
5. Call `XebugConsole.instance()` from any script to initialize.

---

## Quick usage

```gdscript
var console: XebugConsole = XebugConsole.instance()
if console:
    var result: Dictionary = console.execute_command("help")
    print(result.get("message", ""))
```

---

## In-game interface

| Action | Key / Control |
|--------|---------------|
| Toggle console | `` ` `` (DEBUG_CONSOLE action) or `/` |
| Submit command | `Enter` |
| Multi-line input | `Shift+Enter` (expands input area) |
| Command history | `Up` / `Down` |
| Autocomplete command | `Tab` |
| Argument chips | Click `[url]` tokens in hint label |
| Search output | `Ctrl+F` or `/search <regex>` command |
| Minimize | `Esc` or ⏐ button |
| Close | ✕ button or `Esc` when minimized |
| Toggle input passthrough | ⇄ button |
| Drag panel | Click and drag title bar |
| Resize panel | Drag bottom-edge handle |

**Gameplay guard:** Systems polling `Input` directly should check
`XebugConsole.instance().is_console_active()` to avoid processing while the
console blocks input.

---

## Built-in commands

| Command | Description |
|---------|-------------|
| `help [command]` | Lists commands or shows detail for one |
| `commands` | Lists all registered command names |
| `inspect <command>` | Shows command metadata (help, usage, provider) |
| `history.clear` | Clears command history (memory + persisted) |
| `search <regex>` | Filters output buffer with a regex pattern |
| `search.clear` | Clears the output filter |
| `modules [module_name]` | Lists registered modules and their commands |
| `providers` | Lists registered providers and their command counts |

---

## Companion tools

Each tool is a separate `.gd` file with its own lazy singleton, commands, and overlay UI.
All register via the same `XebugConsole.register_command()` API.

| Tool | Commands | Tests |
|------|----------|-------|
| **XebugInspector** | `inspect.scene`, `inspect.path`, `inspect.property` | 6 |
| **XebugProfiler** | `profiler.toggle`, `profiler.snapshot`, `profiler.mode`, `profiler.threshold` | 11 |
| **XebugScriptAnalyzer** | `script.info`, `script.list_funcs`, `script.list_signals`, `script.list_vars`, `script.hierarchy`, `script.clear_cache` | 13 |
| **XebugLogger** | `logger.toggle`, `logger.level`, `logger.clear`, `logger.snapshot`, `logger.add`, `logger.search` | 16 |
| **XebugInputMonitor** | `input.toggle`, `input.snapshot`, `input.clear`, `input.filter` | 10 |
| **XebugNetworkMonitor** | `net.toggle`, `net.snapshot`, `net.clear`, `net.status`, `net.log` | 10 |
| **XebugSignalViz** | `signal.audit`, `signal.orphans`, `signal.verify`, `signal.list`, `signal.info`, `signal.connections`, `signal.incoming`, `signal.scan`, `signal.watch`, `signal.unwatch`, `signal.watching`, `signal.viz`, `signal.viz.rescan`, `signal.viz.filter`, `signal.viz.focus`, `signal.viz.reset`, `signal.viz.export` | 119 |
| **XebugDebugger** | `dbg.eval`, `dbg.watch.*`, `watch.property`, `log.point`, `break.*`, `debug.status/pause/resume/step_*/run_to/stack/locals/members/globals/eval_frame/watch.*`, `dbg.ui`, `dbg.palette`, `xebug.capabilities`, `dbg.session` | 8 |

**Signal Visualizer v1.1** is a project-wide static signal workbench. The editor
dock (**Project → Tools → Xebug → Signal Visualizer**) and the runtime
`signal.viz` overlay share one scan snapshot and one divided workspace: a
three-column filesystem tree, a state-grouped signal board (broken/orphaned/
healthy), and a Graph tab with the v1.0 canvas. Selection syncs across all panes.
The `signal.viz.*` commands are unchanged. See
[`../../docs/SIGNAL_VISUALIZER.md`](../../docs/SIGNAL_VISUALIZER.md).

---

## Configuration

| Setter | Default | Description |
|--------|---------|-------------|
| `set_max_output_lines(n)` | 80 | Rolling output buffer cap |
| `set_max_history_items(n)` | 64 | Command history cap |
| `set_console_layer(n)` | 300 | CanvasLayer overlay layer |
| `set_console_theme(theme)` | - | Custom `Theme` for the console panel |
| `set_panel_color(color)` | - | Override panel background color |
| `set_output_font(font)` | - | Override output label font |

Output lines are truncated at 4096 characters. Console panel uses percentage-based
anchors (2%–98% width, 4%–44% height) and adapts to any resolution.

---

## Execution model

`execute_command("...")` follows this sequence:

1. Parse the command line into `command` and `args` (quoted strings treated as single tokens; newlines treated as whitespace).
2. Resolve the handler from the registry (case-insensitive).
3. Execute the handler with `PackedStringArray args`.
4. Normalize the result into a standard dictionary.
5. Emit `command_executed(command_name, success)`.

---

## Result contract

```gdscript
# Success
{ "ok": true,  "command": "sample.ping", "message": "pong" }

# Error
{ "ok": false, "command": "sample.ping", "message": "Usage: sample.ping" }
```

---

## Provider onboarding

1. Implement a handler function in your provider.
2. Acquire `XebugConsole.instance()` during provider startup.
3. Register commands with `register_command(name, handler, help, usage, provider)`.
4. Return structured dictionaries with `ok`, `command`, and `message`.
5. Unregister commands on teardown via `peek_instance()` (not `instance()`).

Detailed guide: [`COMMAND_AUTHORING.md`](COMMAND_AUTHORING.md)

Debugging guide: [`../../docs/DEBUGGING.md`](../../docs/DEBUGGING.md)

---

## Editor plugin

`xebug_console_plugin.gd` auto-registers the `DEBUG_CONSOLE` input action
(default: backtick `` ` ``) when the addon is enabled. No other setup needed.

---

## Tests

300 tests across 36 suites, run via `test_runner.tscn`:

| Suite | Coverage |
|-------|----------|
| `singleton_test.gd` | Instance lifecycle, singleton identity |
| `registration_test.gd` | Command register/unregister, case insensitivity |
| `dispatch_test.gd` | Execute, quoted args, whitespace, case-insensitive dispatch |
| `normalization_test.gd` | Result shape normalization (Dict, String, Bool) |
| `builtin_commands_test.gd` | `help`, `commands`, `inspect` |
| `config_test.gd` | Configuration setters, theme API, drag/resize, output API |
| `history_test.gd` | Persistence, `history.clear` |
| `inspector_test.gd` | Scene tree inspector commands |
| `profiler_test.gd` | Performance profiler commands |
| `script_analyzer_test.gd` | GDScript tokenizer commands |
| `logger_test.gd` | Logger commands and API |
| `input_monitor_test.gd` | Input event capture commands |
| `network_monitor_test.gd` | Network peer event commands |
| `signal_viz_test.gd` | Canvas view transform, zoom anchoring, atomic snapshots, path/anchor consistency |
| `signal_source_tools_test.gd` | Scanner state machine, comments/strings, `.tscn` attributes, line numbers |
| `signal_health_audit_test.gd` | Healthy/orphaned/broken classification, per-file resolution, builtin whitelist |
| `signal_viz_model_test.gd` | File/signal/edge normalization, generation, lookup, summary |
| `signal_viz_tree_test.gd` | Root row, default expansion, flatten, anchors, counts |
| `signal_viz_layout_test.gd` | Stable hub positions, viewport independence, arrow directions, hit-test |
| `signal_viz_filter_test.gd` | Queries, category filters, builtins, serialization |
| `signal_viz_file_tree_test.gd` | Filesystem tree build, columns, selection, activation, related highlighting |
| `signal_viz_board_test.gd` | Card grouping, filters, selection/focus, related highlighting |
| `signal_scan_cache_test.gd` | One scan per snapshot, force refresh, scope isolation, invalidation |
| `signal_watch_controller_test.gd` | Connect/emit, real disconnect, re-watch count, log cap |
| `signal_viz_panel_test.gd` | Toolbar, filter sync, selection detail, summary |
| `signal_viz_command_test.gd` | `signal.viz.*` command result contracts |
| `debug_tooling_test.gd` | Eval, watches, property watchpoints, breakpoint store, inspect.set/undo |
| `debug_ui_test.gd` | Context resolution, palette index/filter, workspace instantiation, overlay toggle |
| `remote_channel_test.gd` | Editor-bridge exec/session/eval/ping request handling |
| `xebug_command_fuzzy_test.gd` | Deterministic fuzzy ranking for the shared command helper |
| `xebug_command_palette_fuzzy_test.gd` | Deterministic fuzzy ranking for the command palette |
| `xebug_text_field_factory_test.gd` | Host field facade and `LineEdit` fallback |
| `xebug_textkit_expression_test.gd` | Smart-field host, expression tokenizer/validator, and fallback |
| `xebug_textkit_input_filter_test.gd` | Expression-field input filter: attach and allow/block composition |
| `xebug_textkit_module_test.gd` | TextKit bridge lifecycle across present/absent builds |
| `xebug_textkit_suggestion_controller_test.gd` | Console suggestion controller |

**Run headless:**

```
godot --path <project> --headless res://addons/xebug/tests/test_runner.tscn
```

---

## Project bundle

For a pre-bundled setup with all tools wired together, see the project template repository.
