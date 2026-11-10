# P-002 — Debug Tooling Roadmap (Simple + DreamEngine Tiers)

**Status:** In progress — S0/S1/S2 core slice implemented (2026-11-09)
**Date:** 2026-11-09
**Owner:** TBD
**Target:** `packages/Xebug/` (simple tier); a separate DreamEngine adapter for the
advanced tier.
**Related:**
- `proposals/P-001-signal-visualizer-repair.md` (implemented)
- `proposals/P-003-dual-variant-architecture.md` (standalone + DreamEngine layout)
- `docs/ARCHITECTURE.md`
- `planning/BACKLOG.md`
- DreamEngine `proposals/debugging/DREAMENGINE_DEBUG_ECOSYSTEM.md` (telemetry-first vision)
- DreamEngine `proposals/debugging/DREAMENGINE_TELEMETRY_DESIGN.md`
- DreamEngine `docs/PLUGIN_VS_ENGINE.md`, `docs/ENGINE_MODIFICATION_GUIDE.md`

---

## 1. Purpose

Xebug already proves the runtime-console model. This proposal scopes the next
layer: **debug properties, watch/breakpoint tooling, and a debugger-class
experience**, split into two products:

| Tier | Shape | Ships as | Works on |
|---|---|---|---|
| **Simple** | Drag-and-drop addon, pure GDScript, zero dependencies | `packages/Xebug/` | Stock Godot 4.7 |
| **Advanced** | Engine-aware adapter + optional native probe + engine patches | Separate `XebugDream` package / DreamEngine `godot/` | DreamEngine fork |

The simple tier must never regress. The advanced tier must light up only when
DreamEngine is present and degrade gracefully when it is not.

---

## 2. What the research established

### 2.1 The simple tier is more capable than it looks

These are public, script-visible APIs, so they belong in the simple tier:

- `Expression` (`execute` with `base_instance`, `const_calls_only`) → watch
  expressions and a REPL without a custom language.
- `Object.get_property_list()/get()/set()`, `ClassDB`, `instance_from_id()` →
  property inspection, live editing, type coercion.
- `Performance.get_monitor()` + `add_custom_monitor()` → telemetry dashboard
  without a debugger.
- `OS.add_logger()` with a GDScript `Logger` subclass, plus
  `Engine.capture_script_backtraces(true)` → engine-wide log capture with local
  and member variables at failure.
- `EngineDebugger.register_message_capture()/send_message()` (runtime) and
  `EditorDebuggerPlugin` / `EditorDebuggerSession` (editor) → a **custom
  bidirectional channel** over the built-in debug wire, no fork.
- `EngineProfiler` is a `GDVIRTUAL` `RefCounted` and can be subclassed in
  GDScript; `EditorDebuggerSession.toggle_profiler()` can surface it.
- `SceneTree`, signals, `Input`, `Engine.time_scale`, `process_mode` → session
  control, signal breakpoints, input injection, frame stepping approximations.

### 2.2 What genuinely requires the engine

- **True data watchpoints** — the GDScript VM only tests
  `is_breakpoint(line, source)` at `OPCODE_LINE`; there is no write/read barrier
  (`godot/modules/gdscript/gdscript_vm.cpp:3915-3945`).
- **Conditional/hit-count breakpoints** — the wire carries only
  `{source, line, enabled}`; DAP drops conditions
  (`godot/editor/debugger/debug_adapter/debug_adapter_parser.cpp:352`).
- **Real step in/over/out and run-to-line from the console** — the debug loop is
  C++ (`RemoteDebugger::debug`, `core/debugger/remote_debugger.cpp:440-620`).
- **ObjectDB enumeration / heap graphs / raw memory** — not ClassDB-exposed
  (`core/object/object.h:874`). A GDExtension or engine patch is required.
- **Engine-internal telemetry** — the DreamEngine telemetry proposal is C++
  (`DREAMENGINE_TELEMETRY_DESIGN.md`).

### 2.3 The layering constraint that shapes everything

DreamEngine **already depends on Xebug** (DreamEngine `docs/DECISIONS.md:36`,
`engine/VENDOR.md:11`). Therefore:

- Core Xebug must **never reference `DreamEngine` or `Dream*` classes** —
  that would be a dependency cycle and would break stock-Godot parsing.
- The seam is **one-way**: a DreamEngine adapter calls
  `XebugConsole.register_command()`; core only probes by capability name.
- Advanced code lives in DreamEngine (`engine/` or a DreamEngine plugin), not
  patched into the vendored Xebug copy (which must stay rsync-clean).

---

## 3. Architecture guardrail

```
                 ┌──────────────────────────────────────────┐
                 │ Xebug core (packages/Xebug)              │
                 │ zero-dependency, stock Godot             │
                 │ console + registry + modules + overlay   │
                 └───────────────▲──────────────────────────┘
                                 │ register_command() (one-way)
                 ┌───────────────┴──────────────────────────┐
                 │ XebugDream adapter (advanced only)        │
                 │ capability-probed, duck-typed             │
                 │ dream.* commands                          │
                 └───────────────▲──────────────────────────┘
                                 │
        ┌────────────────────────┴───────────────────────────┐
        │ DreamEngine: EventBus | Flags | SaveLog | ECS      │
        │ + optional GDExtension probe + engine debug module │
        └─────────────────────────────────────────────────────┘
```

Rules:

1. Core registers a `xebug.capabilities` command reporting optional capability
   names (`editor_bridge`, `dream`, `native_probe`, …). No hard references.
2. The adapter probes with `ClassDB.class_exists(...)` / singleton lookup and
   registers only what it finds. Missing subsystems return the normal
   `{ok:false, command, message}` contract.
3. All adapter calls are duck-typed (`Object.call`) to avoid static coupling.
4. Native code follows the existing DreamEngine GDExtension precedent
   (`engine/native/dream_entity_store`), capability-probed per platform.
5. Engine patches follow DreamEngine rules: additive, default-off, guarded by
   `TOOLS_ENABLED`/`DEBUG_ENABLED`, marked `// DREAMENGINE:`.

---

## 4. Capability matrix

Legend: **S** = simple tier, **A** = advanced tier. ✓ = in scope, ~ = partial,
— = out of scope.

| Capability | S | A | Notes |
|---|---|---|---|
| Watch expressions / REPL | ✓ | ✓ | `Expression`; `dbg.eval`, `dbg.watch.*` |
| Property inspect (structured values) | ✓ | ✓ | Upgrade `inspect.property` to return typed data |
| Property edit (safe, undoable) | ✓ | ✓ | Read-only default, `--confirm`, type validation, undo |
| Polling property watchpoints | ✓ | ✓ | Sampling budget; no full-scene scans |
| True data watchpoints | — | ✓ | VM/Variant instrumentation (engine patch) |
| Line breakpoints in console | ~ | ✓ | `EngineDebugger.insert_breakpoint` only when attached |
| Conditional / hit-count breakpoints | — | ✓ | VM + marshalling + DAP patch |
| Logpoints / conditional logging | ✓ | ✓ | Console + WAT-style predicate |
| Engine-wide log capture | ✓ | ✓ | `OS.add_logger` + `Logger` subclass |
| Signal breakpoints / emission history | ✓ | ✓ | Fix `signal.watch` Callable retention + args |
| Call stack + locals | ~ | ✓ | Only at instrumented sites / `capture_script_backtraces` |
| Step in/over/out, run-to-line (console) | — | ✓ | Engine debug loop |
| Frame / physics stepping | ~ | ✓ | Tree pause + `process_frame` approximation |
| Time scale / slow motion | ✓ | ✓ | `Engine.time_scale` |
| Scene/state snapshot + diff | ~ | ✓ | Property/scene snapshots; deep state needs engine |
| Event timeline / trace export | ~ | ✓ | Unified ring buffer; engine hooks for full trace |
| Performance dashboard + history | ✓ | ✓ | `Performance` + custom monitors + history render |
| Custom `EngineProfiler` channel | ✓ | ✓ | GDScript subclass + editor tab |
| Object/class/group/script search | ✓ | ✓ | `find.*`, command palette |
| ObjectDB / heap / memory graph | — | ✓ | GDExtension probe or engine patch |
| Remote editor channel (custom prefix) | ✓ | ✓ | `EngineDebugger` + `EditorDebuggerPlugin` |
| Multi-instance / remote attach | — | ✓ | Own transport; security model required |
| DreamEngine flag watch + rewind | — | ✓ | `DreamWorldFlag.changed`, `DreamSaveLog` |
| DreamEngine ECS/component inspect | — | ✓ | `DreamEntityWorld.query/serialize` |
| DreamEngine metric watchpoints | — | ✓ | Align to telemetry-first proposal |
| GPU/frame capture (RenderDoc-class) | — | — | Integrate, don't rebuild |
| Full CPU/register/disassembly debugger | — | — | Wrong layer for a game addon |

---

## 5. Simple-tier roadmap (stock Godot, drag-and-drop)

### Phase S0 — Prerequisites and safety (must land first)

**Implemented (2026-11-09):** path decoupling (self-locating addon paths),
`xebug.capabilities`, `dbg.session`, signal-watch disconnection, permission
plumbing for write commands. **Still open:** CanvasLayer split and cache
invalidation.

- Fix `signal.watch` Callable retention so `signal.unwatch` actually disconnects,
  and capture emission args (`modules/xebug_signal_viz.gd:319-393`).
- Enforce the `risky` permission level, not just `destructive`
  (`xebug_console.gd:298-307`, `:492-504`).
- Add `xebug.capabilities` and a `dbg.session` state object
  (target, paused/live, last refresh, active module set).
- Split CanvasLayer values: SignalViz and InputMonitor currently share layer 304.
- Invalidation hooks for audit/analyzer caches (or explicit `*.refresh`).
- Read-only-by-default rule for all new write commands.

### Phase S1 — Debug properties (highest value)

**Implemented (2026-11-09):** `inspect.set`, `inspect.undo`, `dbg.eval`,
`dbg.watch.add/list/remove/clear/eval`, plus shared `XebugDebugValue`,
`XebugWatch`, and `XebugWatchStore` models.

| Command | Behaviour |
|---|---|
| `inspect.property <path>` | Return typed value + type + preview, not just a string |
| `inspect.set <path> <value>` | Coerce + validate + apply; requires `--confirm`; pushes undo entry |
| `inspect.undo` | Revert the last property edit |
| `dbg.watch add <expr> [label]` | Evaluate against a base instance; persist per project |
| `dbg.watch list` / `remove` | Manage the watch set |
| `dbg.eval <expr>` | REPL via `Expression` with `const_calls_only` |

Acceptance: a watch survives focus changes; editing a resolved property is
undoable and confirmed; invalid types fail with the standard contract.

### Phase S2 — Watchpoints and logpoints

**Implemented (2026-11-09):** `watch.property`, `log.point`, polling with
change detection, persisted watch/breakpoint stores. **Pending:** `logger.capture`
(via `OS.add_logger`) and JSON/CSV export.

- `watch.property <path> [op value]` — polling watchpoint with
  change/threshold predicates, per-watch sampling budget (default off when
  hidden).
- `log.point <path> [when <expr>] <message>` — log without stopping.
- `logger.capture on|off` — install a `Logger` via `OS.add_logger`, capture
  `print`/`push_error`/warnings with optional `ScriptBacktrace`.
- Correlation ID + JSON/CSV export for logs and watch hits.

### Phase S3 — Signal and session tooling

- Signal breakpoints/logpoints: `break.signal <signal> [when <expr>]`, one-shot,
  capture args, pause-on-emit.
- `dbg.pause` / `dbg.resume` / `dbg.step_frame` (tree pause + one frame).
- `dbg.timescale <value>`; input record/replay (`input.record`, `input.replay`).
- `dbg.snapshot` / `dbg.diff` for property/scene state.

### Phase S4 — Performance and timeline

- Render the existing `_fps_history`; add sparkline/history export.
- `perf.monitor add|remove|list` backed by `Performance.add_custom_monitor`.
- Unified event ring buffer (logs, inputs, signals, network) with `trace.*`
  query/export commands.
- Optional `EngineProfiler` subclass so Xebug metrics appear in the editor's
  visual profiler.

### Phase S5 — Editor bridge (stock API, still simple package)

- Runtime: `EngineDebugger.register_message_capture("xebug", ...)`.
- Editor: an `EditorDebuggerPlugin` tab created by `xebug_console_plugin.gd`,
  using `EditorDebuggerSession.send_message()` / `add_session_tab()`.
- Enables remote command execution, live snapshots, log streaming, and a
  paused/live status bar while the game is launched from the editor.
- Degrades to local-only when no debugger session is attached.

### Phase S6 — Discovery and UX

- Command palette with fuzzy matching over commands, objects, types, scripts.
- `find.object`, `find.class`, `find.group`, `find.script`.
- Workspace persistence (watches, breakpoints, filters, layout) per project.
- Density/keyboard-first/status-and-cause principles from the prior-art review.

---

## 6. Advanced-tier roadmap (DreamEngine)

### Phase A0 — Adapter package and seam

**Implemented (2026-11-09):** `packages/XebugDream/`, capability-probed
provider manifest, duck-typed adapters; read-only `dream.*` commands verified
against a live DreamEngine instance. Mutating watch/rewind/step commands remain.

- Create a separate DreamEngine plugin (working name `XebugDream`) outside
  `packages/Xebug`, following `DreamEnginePlugins/README.md`.
- Capability probe, duck-typed calls, `dream.*` command namespace, one-way
  registration into `XebugConsole`.
- `xebug.capabilities` reports `dream=true` only when the adapter is present.

### Phase A1 — Dream state watchpoints and timeline

**Read-only implemented (2026-11-09):** `dream.flags.watch/unwatch/watching`,
`dream.save.timeline`, `dream.save.values-at`, `dream.save.verify`,
`dream.save.replay`. Mutating `dream.rewind`/`hydrate` remains gated.

- Subscribe to `DreamEventBus` (`core/dream_event_bus.gd:28`), watch
  `DreamWorldFlag.changed` (`core/world_flag.gd:24`).
- Expose `DreamSaveLog.values_at` / `rewind_to`
  (`save/dream_save_log.gd:114-154`) as `dream.flags`, `dream.timeline`,
  `dream.rewind`.
- Honest scope: flag/step rewind, not arbitrary full-state scrubbing.

### Phase A2 — ECS / component inspection

**Read-only implemented (2026-11-09):** `dream.ecs.status/worlds/query/entities/entity/component.get/systems/snapshot`,
plus `register_world()` on the provider. Polling component watches and native
column reads remain.

- Read-only `DreamEntityWorld.query/serialize` and frozen store getters
  (`ecs/dream_entity_world.gd:263-402`).
- `dream.entities`, `dream.components`, `dream.watch_component` (polling; the
  world exposes no change signals).
- Later: native column reads via `DreamEntityStoreNative`
  (`ecs/dream_entity_world.gd:220-244`).

### Phase A3 — Telemetry bridge

**Read-only implemented (2026-11-09):** `dream.telemetry.status/snapshot/report`
(non-draining buffer peek). Metric watchpoints wait for the C++ collector.

- Align to `DREAMENGINE_DEBUG_ECOSYSTEM.md` / `DREAMENGINE_TELEMETRY_DESIGN.md`.
- Consume the C++ `TelemetryCollector` when it lands; expose
  `dream.metrics`, `dream.metric.history`, `dream.alert`.
- Structured JSON results, not log strings, so agents and tests can query.

### Phase A4 — Native probe (no fork)

- GDExtension modeled on `engine/native/dream_entity_store`.
- ObjectDB counts, object graph, heap/memory snapshots, leak candidates.
- Capability-probed per platform; Linux library first, graceful fallback.

### Phase A5 — Engine debug control (fork)

**M5a implemented (2026-11-09):** stock execution control — `debug.*` commands
plus editor-session Continue/Step Over/Step In/Step Out/Pause using the built-in
debug loop. **M5b implemented (2026-11-09):** DreamEngine `modules/dream_debug`
pause pump keeps the overlay interactive while paused; verified with a fake
remote-debug peer. **M6 implemented (2026-11-09):** native conditional
breakpoints, hit counts, logpoints, and run-to-line. **M7 implemented
(2026-11-09):** paused-frame inspection, native line watchpoints, DreamEngine
observer watch sources, and the native `DreamDebugServer` probe. **M8 core
implemented (2026-11-09):** expression blocklist, watch caps, docs, and release
notes; artifact publishing and manual overlay verification remain.

- VM/ScriptDebugger patch for conditional breakpoints, hit counts, and true data
  watchpoints; extend the debugger marshalling and DAP breakpoint fields.
- Console-driven `debug.step_*`, `debug.run_to`, `debug.pause`.
- Additive `modules/dream_debug/`, default-off, `// DREAMENGINE:` marked.

---

## 7. Anti-goals

- No full native CPU/register/disassembly/raw-memory debugger inside the addon.
- No generic time-travel/replay for arbitrary games until determinism exists.
- No GPU/frame debugger from scratch — integrate RenderDoc or engine hooks.
- No custom expression language — use `Expression`.
- No per-frame full-scene property polling to fake watchpoints.
- No remote write access by default; localhost + token + read-only default.
- No always-on instrumentation; everything is opt-in and budgeted.
- Do not fork the vendored Xebug copy; keep `engine/VENDOR.md` rsync-clean.

---

## 8. Open decisions

1. **Adapter home:** separate `XebugDream` plugin in `DreamEnginePlugins/`
   (recommended) vs a `packages/XebugDream/` inside this repo.
2. **Editor bridge timing:** build the stock-API bridge in the simple tier now
   (recommended keystone) or after the property/watch work.
3. **Native before fork:** build the GDExtension probe before any C++ patch
   (recommended) or go straight to engine modules.
4. **First simple release boundary:** recommended S0 + S1 + S2 (properties,
   watches, logpoints) as the next milestone.
5. **Write safety:** is live editing allowed in the simple tier at all, or
   inspect-only with an explicit `--unsafe` mode?
6. **Telemetry dependency:** start A3 against `Performance`-backed metrics now,
   or wait for the DreamEngine `TelemetryCollector` implementation.

---

## 9. Suggested first implementation slice

1. S0: signal-watch fix, permission enforcement, `xebug.capabilities`,
   `dbg.session`, layer fix.
2. S1: `inspect.set`/`inspect.undo`, `dbg.eval`, `dbg.watch.*`.
3. S2: `watch.property`, `log.point`, `logger.capture`.
4. Tests for each new command (headless, same harness).

Estimated size: S0 small; S1–S2 medium; S3–S6 each medium; advanced phases are
progressively larger and gated on DreamEngine work.
