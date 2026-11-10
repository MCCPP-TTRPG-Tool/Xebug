# Xebug Debugging Guide

How to use Xebug's debugger surfaces: the in-game workspace, the editor bridge,
and the DreamEngine tier.

---

## 1. Tiers

| Tier | What you get | Requirements |
|---|---|---|
| **Standalone** | Console, workspace, watches (polling), property inspect/edit, breakpoint management, logpoints, command palette | Stock Godot, drop-in addon |
| **Editor-attached** | Remote commands, editor session tab, native stepping controls, built-in breakpoint mirroring | Game launched from the editor (or `--remote-debug`) |
| **DreamEngine** | Native conditional/hit/log breakpoints, run-to-line, pause pump, paused-frame inspection, line watchpoints, ECS/event/telemetry watch sources, native object probe | DreamEngine fork build + `addons/xebug_dream/` |

Two facts to keep in mind:

- Stepping from the **editor** works on stock Godot.
- Stepping from the **in-game overlay** while paused needs the DreamEngine pause
  pump (M5b). Without it, the paused game cannot process overlay input.

---

## 2. Quick start

```gdscript
XebugConsole.instance()          # lazy singleton; no autoload
```

Open the console with `` ` ``. Useful entry points:

| Command | Purpose |
|---|---|
| `dbg.ui` / `dbg.palette` | Open the workspace / command palette |
| `dbg.session` | Session state, providers, counts |
| `xebug.capabilities` | What this build supports |
| `help` / `commands` | Command index |

The workspace tabs are **Session**, **Breakpoints**, **Watches**, and
**Commands**. The same view is available in the editor under
**Project → Tools → Xebug → Debug Workspace**.

---

## 3. Properties and evaluation

| Command | Notes |
|---|---|
| `inspect.property <node> <property>` | Read a property |
| `inspect.set <node> <property> <value> --confirm` | Write with type coercion and undo |
| `inspect.undo` | Revert the last edit |
| `dbg.eval <expression> [--on <node>]` | Evaluate against a node |
| `dbg.watch.add <expression> [label] [--on <node>]` | Persistent polling watch |
| `dbg.watch.list` / `remove` / `clear` / `eval` | Manage polling watches |
| `watch.property <node> <property> [--when <expr>]` | Polling property watchpoint |
| `log.point <expression> [label]` | Log without pausing (polling) |

**Expression safety:** `dbg.eval`, `dbg.watch.add`, `log.point`, and
`watch.property --when` reject expressions containing `load`, `preload`, `OS`,
`FileAccess`, `DirAccess`, `ResourceLoader`, `ClassDB`, `Engine`,
`DisplayServer`, `Input`, `ProjectSettings`, or `JavaScriptBridge`. Add
`--unsafe` to allow a blocked expression. This is a guardrail, not a sandbox.

---

## 4. Breakpoints

| Command | Stock | DreamEngine |
|---|---|---|
| `break.set <source> <line>` | Line applied when attached | Line + condition/hit/log |
| `break.set ... --condition "<expr>"` | Stored; editor-advanced only | Evaluated in the VM |
| `break.set ... --hit N` | Stored | Break when hits >= N |
| `break.set ... --log "<expr>"` | Stored | Logpoint; no pause |
| `break.list` / `remove` / `clear` / `enable` / `disable` | Yes | Yes |
| `debug.run_to <source> <line>` | Editor-attached | Temporary breakpoint + continue |

Breakpoints set from the workspace are persisted in
`user://xebug/debug_profile.json` and applied to the engine when attached.

---

## 5. Execution control

| Command | Behaviour |
|---|---|
| `debug.status` | Active/paused/pump state, `lines_left`, `depth` |
| `debug.pause` | Enters the debug loop (requires an attached debugger) |
| `debug.resume` | Clears stepping state; queues Continue on DreamEngine |
| `debug.step_in` / `step_over` / `step_out` | Arm stepping; queued to the pause pump when available |

The editor session tab also has **Continue / Step Over / Step In / Step Out /
Pause** buttons using Godot's built-in debug loop.

---

## 6. Paused-frame inspection (engine-aware builds)

| Command | Purpose |
|---|---|
| `debug.stack` | Frames with the paused frame marked |
| `debug.locals [frame]` | Locals for the paused frame |
| `debug.members [frame]` | Member variables |
| `debug.globals [frame]` | Globals |
| `debug.eval_frame <expr> [frame]` | Evaluate in a paused frame |

Default frame is `EngineDebugger.get_paused_frame_index()` — the real game
frame, not the pause-pump UI frame.

---

## 7. Native line watchpoints (engine-aware builds)

| Command | Purpose |
|---|---|
| `debug.watch.add <expression> [--break] [--unsafe]` | Evaluate each line; log on change or break |
| `debug.watch.list` | Watches, last values, log/break mode |
| `debug.watch.remove <id>` / `debug.watch.clear` | Manage |

Caps: **64** native watches. Change events are sent as `xebug:evt` `watch`
events to the editor bridge.

---

## 8. DreamEngine tier

| Area | Commands |
|---|---|
| System | `dream.status`, `dream.capabilities`, `dream.doctor`, `dream.plugins`, `dream.report` |
| Flags | `dream.flags.list/get/snapshot/watch/unwatch/watching` |
| Events | `dream.events.names/subscribers/tap/recent` |
| Save | `dream.save.status/slots/inspect/timeline/values-at/verify/replay` |
| ECS | `dream.ecs.status/worlds/query/entities/entity/component.get/systems/snapshot/watch/unwatch/watching/changes` |
| Telemetry | `dream.telemetry.status/snapshot/samples/report` |
| Probe | `dream.probe.status/memory/objects/object` |

ECS worlds are not globally discoverable; register them:

```gdscript
var provider: Object = XebugConsole.instance().get_provider("dream")
provider.call("register_world", "main", my_world)
```

Watch sources:

- **ECS** — `DreamEntityWorld.debug_observer`; `dream.ecs.watch <world> <component> [field]`
- **Events** — `DreamEventBus.debug_tap`; `dream.events.tap start|stop`
- **Telemetry** — `DreamTelemetry.peek_samples()`; `dream.telemetry.samples`
- **Probe** — `DreamDebugServer` ObjectDB/memory; `dream.probe.*`

---

## 9. Performance budgets

| Surface | Budget |
|---|---|
| Polling watches | 0.25 s interval, only while the console is visible (or forced) |
| Native watches | 64 max; evaluated each line |
| Event/ECS recent rings | 200 entries each |
| Object listing | 50 default, 1000 max per request |
| Logger / input / network / output | 500 / 200 / 200 / 80 lines |
| Workspace refresh during pause pump | every 10 pump iterations |

Hidden panels stop sampling. The DreamEngine pause pump is main-thread only;
background-thread breaks use the normal blocking loop.

---

## 10. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `No active engine debugger` | Game not launched with a debugger; run from the editor or `--remote-debug` |
| `requires an engine-aware build` | Stock Godot binary; use the DreamEngine fork for native frame/watch features |
| `debug.pause` freezes the game and the overlay is unresponsive | Stock Godot cannot pump input while paused; use the editor controls or the DreamEngine pause pump |
| Breakpoint condition ignored | Stock Godot stores metadata but only the fork evaluates it |
| `dream.*` commands missing | DreamEngine singleton not present, or the `xebug_dream` provider isn't installed |
| `dream.probe.*` unavailable | Fork build without `DreamDebugServer` (debug/editor build required) |

---

## 11. Engine patch inventory

All DreamEngine changes are marked `// DREAMENGINE:` and inventoried in
`DreamEngine/godot/modules/dream_debug/README.md`, including:

- `core/debugger/engine_debugger.h/.cpp` — pause pump, evaluating guard, watches
- `core/debugger/remote_debugger.cpp` — pause pump loop, paused frame index
- `core/debugger/script_debugger.h/.cpp` — breakpoint metadata
- `core/core_bind.h/.cpp` — breakpoint/frame/watch bindings
- `modules/gdscript/gdscript_vm.cpp` — condition/logpoint/watch evaluation
- `modules/gdscript/gdscript_editor.cpp` + `gdscript.h` — expression evaluator
- `modules/dream_debug/` — bridge, pause pump support, native probe
