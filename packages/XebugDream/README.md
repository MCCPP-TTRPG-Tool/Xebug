# XebugDream

DreamEngine-aware debug tooling for Xebug.

This package is the DreamEngine variant of Xebug. It contains **no core copy**;
it is installed alongside the standalone Xebug addon (composed install) or with
a core copy embedded by the bundle assembler.

- Standalone Xebug: `addons/xebug_command_console/`
- XebugDream adapter: `addons/xebug_dream/`
- Discovery: `xebug_provider.tres` is scanned by `XebugConsole` at init

## Capability probe

`XebugDreamProvider.is_available()` resolves `DreamEngine` through
`AutoloadManager` (or the engine script's `instance()`), then registers the
read-only `dream.*` surface. When DreamEngine is absent, the provider registers
nothing and `xebug.capabilities` reports no `provider:dream` entry.

All engine access is duck-typed: this package parses and imports on stock Godot.

## Commands (read-only)

| Area | Commands |
|------|----------|
| System | `dream.status`, `dream.capabilities`, `dream.doctor`, `dream.plugins`, `dream.report` |
| Flags | `dream.flags.list`, `dream.flags.get`, `dream.flags.snapshot`, `dream.flags.watch`, `dream.flags.unwatch`, `dream.flags.watching` |
| Events | `dream.events.names`, `dream.events.subscribers` |
| Save | `dream.save.status`, `dream.save.slots`, `dream.save.inspect`, `dream.save.timeline`, `dream.save.values-at`, `dream.save.verify`, `dream.save.replay` |
| ECS | `dream.ecs.status`, `dream.ecs.worlds`, `dream.ecs.query`, `dream.ecs.entities`, `dream.ecs.entity`, `dream.ecs.component.get`, `dream.ecs.systems`, `dream.ecs.snapshot` |
| Telemetry | `dream.telemetry.status`, `dream.telemetry.snapshot`, `dream.telemetry.report` |

ECS worlds are not globally discoverable; register them from game code:

```gdscript
var provider: Object = XebugConsole.instance().get_provider("dream")
provider.call("register_world", "main", my_world)
```

## Build

```bash
tools/assemble_addons.sh all
```

Artifacts land under `dist/`. Never install two XebugCore copies in one project.
