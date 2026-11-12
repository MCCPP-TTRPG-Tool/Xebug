# VENDOR — Xebug

Xebug has one source tree and two distribution variants: native/stock Godot and
Dream Engine. The DreamEngine variant is the same tool core plus the `xebug_dream`
adapter; it is not a second copy of XebugCore.

## Canonical source

`~/Godot/Tools/xebug_master/Xebug` is the only source repository. The wrapper
directory `xebug_master/` is not canonical.

| Unit | Source | Stable materialized path |
|---|---|---|
| Xebug tool core | `packages/XebugCore` + `packages/Xebug` | `addons/xebug_command_console/` |
| XebugDream adapter | `packages/XebugDream` | `addons/xebug_dream/` |
| TextKit | `packages/TextKit` | bundled into the standalone core |

## Build and materialize

```bash
cd ~/Godot/Tools/xebug_master/Xebug
tools/materialize_addons.sh
```

This runs `assemble_addons.sh standalone` and `assemble_addons.sh
dream-adapter`, then copies the results to the stable `addons/` paths. Both
`dist/` and `addons/` are generated and gitignored; the source is canonical.

Release artifacts:

```text
dist/xebug-standalone/addons/xebug_command_console/
dist/xebug-dream-adapter/addons/xebug_dream/
dist/xebug-dream-bundle/addons/xebug_dream/
```

`dist/xebug-dream-bundle` is self-contained; the adapter variant requires the
standalone `xebug_command_console` core alongside it. Never install two XebugCore
copies in one project.

## Native vs Dream Engine

| Variant | Selection | Requirements |
|---|---|---|
| Native | `xebug_command_console` | Stock Godot; no DreamEngine import |
| DreamEngine | `xebug_command_console` + `xebug_dream` | `dream_engine` + `autoloadmanager`; `xebug_dream` probes for the engine and registers `dream.*` only when present |

Do not add a `DreamPluginManifest` to XebugCore. If XebugDream joins the registry,
the manifest belongs to `xebug_dream`.

## Pins and verification

- **Release:** `v1.1.0` tag. Materialize and test from the tag, not from a dirty
  worktree.
- `BUILD_INFO.json` in each artifact must record the tag's commit. A build whose
  `BUILD_INFO.commit` differs from `git rev-parse v1.1.0` is not a release.
- Verification: `tools/test_matrix.sh` must pass from the clean tag before a
  Foundry lockfile records the pin.
- `.uid` files are Godot-generated. Do not write them back into the canonical
  source; a linked check may generate sidecars in the target and `doctor` must
  exclude them from cross-copy hashes.

## Foundry source entry

Use the stable materialized path, not `dist/`:

```json
"xebug_command_console": {
  "kind": "tool",
  "path": "~/Godot/Tools/xebug_master/Xebug/addons/xebug_command_console",
  "materialize": "bash ~/Godot/Tools/xebug_master/Xebug/tools/materialize_addons.sh"
}
```

`materialize` is documentation for the operator; run it before a Foundry `new`
or catalogue scan on a fresh checkout.