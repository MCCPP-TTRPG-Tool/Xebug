# P-003 — Dual-Variant Architecture (Standalone + DreamEngine)

**Status:** In progress — WS1, M2 (DreamEngine adapter), M3 (debug workspace UI), M4 (editor bridge), and M5a (stock execution control) implemented 2026-11-09; M5b (DreamEngine pause-pump backend) next
**Date:** 2026-11-09
**Owner:** TBD
**Related:** `P-002-debug-tooling-roadmap.md`, `docs/ARCHITECTURE.md`,
DreamEngine `docs/PLUGIN_VS_ENGINE.md`, `engine/VENDOR.md`,
`~/Godot/DreamEnginePlugins/README.md`

---

## 1. Decision

Ship **two product variants from this repository**, sharing one modular source
layer:

| Variant | Purpose | Install folder | Engine |
|---|---|---|---|
| **Xebug** | Standalone, drag-and-drop, zero-dependency | `addons/xebug_command_console/` | Stock Godot |
| **XebugDream** | DreamEngine-aware debugger | `addons/xebug_dream/` | DreamEngine fork |

Shared components live in `packages/XebugCore/`. Both variants are thin shells
around the shared core; the DreamEngine variant adds adapters and `dream.*`
commands. The standalone variant must never reference `Dream*` classes.

This matches the owner's direction: keep both variants inside `xebug_master`,
build components modularly, and share as much as possible.

---

## 2. Source layout

```
xebug_master/Xebug/
├── packages/
│   ├── XebugCore/                  # canonical shared library (not installed as-is)
│   │   ├── runtime/                # console, registry, parser, permissions, result
│   │   ├── debug/                  # debug values, watches, breakpoints, session
│   │   ├── expression/             # Expression wrapper / REPL
│   │   ├── providers/              # provider + value/watch/breakpoint interfaces
│   │   ├── ui/                     # console + debug workspace widgets
│   │   ├── editor/                 # editor host/bridge (no runtime class_name)
│   │   └── tests/
│   ├── Xebug/                      # standalone shell + assembled core
│   │   ├── plugin.cfg
│   │   ├── xebug_plugin.gd
│   │   └── README.md
│   ├── XebugDream/                 # DreamEngine shell + adapters
│   │   ├── plugin.cfg
│   │   ├── xebug_dream_plugin.gd
│   │   ├── xebug_provider.tres
│   │   ├── xebug_dream_manifest.tres
│   │   ├── runtime/adapters/       # event bus, flags, save, ecs, telemetry
│   │   ├── runtime/commands/       # dream.*
│   │   └── README.md
│   └── XebugLSP/                   # optional editor addon (unchanged)
├── tools/
│   ├── assemble_addons.sh          # build dist artifacts
│   ├── check_addons.sh             # duplicate class_name / path / Dream-leak gates
│   └── test_matrix.sh
└── dist/                           # generated, gitignored
```

### Install artifacts

| Artifact | Contents | Use |
|---|---|---|
| `xebug-standalone` | `addons/xebug_command_console/` (core embedded) | Stock Godot |
| `xebug-dream-adapter` | `addons/xebug_dream/` (no core) | DreamEngine project that already has Xebug |
| `xebug-dream-bundle` | `addons/xebug_dream/internal/` (core embedded) | Single-folder DreamEngine install |

Only **one core copy** may exist in a project. `class_name` is project-global;
two copies collide on `XebugConsole`, `XebugModule`, etc. The assembler rejects
duplicate-core artifacts, and CI installs every valid combination.

---

## 3. Shared vs variant-specific

| Component | Owner | Notes |
|---|---|---|
| Console registry, parser, dispatch, permissions, result contract | Core | Unchanged public API |
| Debug value / watch / breakpoint / session models | Core | Reused by both variants |
| Watch engine, expression evaluation, property edit/undo | Core | `Expression`, `Object.get/set` |
| Breakpoint model + line backend | Core | `EngineDebugger` when attached |
| Console UI + debug workspace widgets | Core | Overlay and dock hosts |
| Persistence schema | Core | `user://xebug/…`, versioned |
| Standalone plugin shell, branding | Xebug | Thin `EditorPlugin` |
| `dream.*` commands, Dream adapters | XebugDream | Event bus, flags, save, ECS, telemetry |
| Dream editor panels | XebugDream | Adds tabs; does not copy widgets |
| Native probe / engine patches | DreamEngine | Capability-probed |

Rule: if it touches a `Dream*` type, it belongs in `XebugDream`. Core stays
stock-Godot parse-clean.

---

## 4. Dependency and naming rules

```
Godot 4.7 (stock)
   ▲
XebugCore            (no Dream* references)
   ▲          ▲
Xebug      XebugDream ──► DreamEngine addon
   ▲
XebugLSP (optional)
```

- `XebugCore` → stock APIs only.
- `Xebug` → `XebugCore`.
- `XebugDream` → `XebugCore` + `DreamEngine`.
- `XebugLSP` → `XebugCore` (optional, duck-typed).
- No variant imports another variant's files by path.

Naming: core classes `Xebug*`; Dream classes `XebugDream*`; installed folders
`xebug_command_console` (stable) and `xebug_dream`. Commands are lowercase,
dotted; core owns `inspect.*`, `dbg.*`, `watch.*`, `log.*`, `break.*`,
`xebug.*`; Dream owns `dream.*`.

---

## 5. Provider contract

Core exposes interfaces; the Dream variant implements them:

| Interface | Responsibility |
|---|---|
| `XebugProvider` | `provider_id`, `is_available()`, `register()`, `unregister()` |
| `XebugValueAdapter` | `to_debug_value`, read/write property, children |
| `XebugWatchSource` | `poll(specs, budget)` / `subscribe` |
| `XebugBreakpointBackend` | capability flags + `set/remove` |
| `XebugPanelProvider` | build a panel; never copy core widgets |

Dream registration is one-way: `XebugDream` calls
`XebugConsole.register_command()` and registers a provider manifest. Core
reports `dream=true` in `xebug.capabilities` only when present.

---

## 6. Migration phases

1. **Path decoupling** (done in this batch): remove hardcoded
   `res://addons/xebug_command_console/...` self-loads; derive paths from the
   script location. The addon now works under any folder name.
2. **Shared debug models** (done in this batch): `XebugDebugValue`,
   `XebugWatch`, `XebugWatchStore`, `XebugBreakpoint`,
   `XebugBreakpointStore`, `XebugDebugger`.
3. **Core package extraction:** move shared runtime/debug/UI into
   `packages/XebugCore/`; keep `packages/Xebug/` as the shell.
4. **Assembly + CI:** `assemble_addons.sh`, `check_addons.sh`, install matrix,
   duplicate class/UID gates.
5. **XebugDream shell:** adapter package, capability probe, `dream.*` reads.
6. **Editor bridge:** `EngineDebugger` capture + `EditorDebuggerPlugin` dock.
7. **DreamEngine debugger:** addon observers, then engine patches for
   conditional breakpoints, watchpoints, and step control.
8. **Publish mirror:** tag the assembled Dream artifact into
   `~/Godot/DreamEnginePlugins/xebug_dream/` with a `VENDOR.md` pin.

---

## 7. Risks

| Risk | Mitigation |
|---|---|
| Global `class_name` collision | One core per project; Dream classes prefixed; assembler/CI gates |
| Path coupling | Self-locating paths; CI installs under a different folder name |
| Duplicated files drift | Single `XebugCore` source; generated `dist/`; never hand-edit vendor copies |
| Dream leak into core | CI grep gate + scratch-project build without DreamEngine |
| Editor/runtime leakage | `runtime/` vs `editor/` split; no editor `class_name` |
| Both plugins enabled | Idempotent editor host; Dream only adds Dream surfaces |
| Version skew | Lockstep versions; `xebug.capabilities` reports core/variant versions |
| VENDOR sync copies wrong tree | Point `engine/VENDOR.md` at the assembled artifact |

---

## 8. Immediate next step

Extract `packages/XebugCore/` and add the assembly/check scripts. Until then,
keep editing `packages/Xebug/` as the canonical core; the new debug models and
module already live there and are ready to move without API changes.
