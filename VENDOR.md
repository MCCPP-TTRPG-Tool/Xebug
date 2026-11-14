# VENDOR: Xebug

Xebug is a single self-contained Godot 4 addon. There is one source tree and one
distribution artifact; there is no fork or variant core.

## Canonical source

`~/Godot/Tools/xebug_master/Xebug` is the only source repository. The wrapper
directory `xebug_master/` is not canonical.

| Unit | Source | Stable materialized path |
|---|---|---|
| Xebug tool core | `packages/XebugCore` + `packages/Xebug` | `addons/xebug/` |
| TextKit | `packages/TextKit` | bundled into the Xebug core |

## Build and materialize

```bash
cd ~/Godot/Tools/xebug_master/Xebug
tools/materialize_addons.sh
```

This runs `assemble_addons.sh xebug`, then copies the result to the stable
`addons/xebug/` path. Both `dist/` and `addons/` are generated and gitignored;
the source is canonical.

Release artifacts:

```text
dist/xebug/addons/xebug/
dist/textkit/addons/text_kit/
```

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
"xebug": {
  "kind": "tool",
  "path": "~/Godot/Tools/xebug_master/Xebug/addons/xebug",
  "materialize": "bash ~/Godot/Tools/xebug_master/Xebug/tools/materialize_addons.sh"
}
```

`materialize` is documentation for the operator; run it before a Foundry `new`
or catalogue scan on a fresh checkout.
