# P-005 — TextKit Package Isolation and Portability

**Status:** Proposed — M0.5 package skeleton/artifacts through M6
history/debug/bridge implemented 2026-11-11; M7 host integration in progress
**Date:** 2026-11-11
**Owner:** TBD
**Target:** `packages/TextKit/` as a first-class reusable package; Xebug and
DreamEngine consume it through host bridges and assembled artifacts.
**Related:**
- `proposals/P-004-textkit-token-field.md` (component design and public API)
- `proposals/P-003-dual-variant-architecture.md` (dual-variant layout)
- DreamEngine `~/Godot/Projects/DreamEngine/proposals/integration/DREAMENGINE_TEXTKIT_INTEGRATION.md`
- `tools/assemble_addons.sh`, `tools/check_addons.sh`, `tools/test_matrix.sh`
- `planning/package-matrix.md`
- `docs/ARCHITECTURE.md`

---

## 1. Decision

TextKit is a **first-class package**, not a subdirectory of `XebugCore`:

```
packages/TextKit/          pure reusable library + UI
packages/XebugCore/        debugger core; contains only a TextKit bridge
packages/XebugDream/       Dream adapter; contains only a Dream TextKit bridge
```

It is assembled into three shapes:

| Artifact | TextKit contents | Use |
|---|---|---|
| `dist/textkit-standalone/addons/text_kit/` | Full package | Any Godot project that wants TextKit without Xebug |
| `dist/xebug-standalone/addons/xebug_command_console/text_kit/` | One embedded copy | Xebug users; debug fields work out of the box |
| `dist/xebug-dream-bundle/addons/xebug_dream/internal/text_kit/` | One embedded copy | Self-contained DreamEngine install |

`dist/xebug-dream-adapter/addons/xebug_dream/` contains **no** TextKit; it
requires the Xebug core copy.

This layout is chosen because:

- it makes the no-Xebug guarantee mechanically provable;
- it gives TextKit an independent version and release cadence;
- it keeps `XebugCore` debug-focused;
- it maps cleanly to a standalone `addons/text_kit/` folder;
- accidental Xebug imports are caught by a package boundary, not a code review.

The alternative, `packages/XebugCore/textkit/`, is not adopted. It reduces one
copy step but couples TextKit's release to Xebug and makes the standalone
artifact a subset extraction.

---

## 2. Source layout

```
packages/TextKit/
├── textkit.gd                 class_name TextKit (UI-aware facade)
├── textkit_core.gd            class_name TextKitCore (headless facade)
├── textkit_package.gd         class_name TextKitPackage (presence test)
├── textkit_version.gd         class_name TextKitVersion
├── core/
│   ├── model/
│   ├── tokenize/
│   ├── library/
│   ├── validate/
│   ├── history/
│   ├── link/
│   ├── runtime/
│   └── debug/
├── ui/
├── tests/
│   ├── test_runner.gd
│   └── test_runner.tscn
├── README.md
├── TEXTKIT_AUTHORING.md
├── CHANGELOG.md
└── VERSION
```

No `host/` directory is required in the default layout because host bridges live
in the host packages:

```
packages/XebugCore/bridges/
├── xebug_textkit_bridge.gd
├── xebug_textkit_module.gd
├── xebug_textkit_library_source.gd
└── xebug_textkit_link_resolver.gd

packages/XebugDream/bridges/
└── xebug_dream_textkit_bridge.gd
```

If a future distribution needs a host shim inside the TextKit package, put it
under `host/<host>/` and exclude `host/` from the standalone artifact. The
default remains package separation.

### 2.1 Layer rules

Copied from P-004 §3 (the canonical contract):

- **Core** (`core/`) imports only stock Godot core types. It must not import
  `Xebug*`, `Dream*`, `Node`, `Control`, `SceneTree`, `EditorInterface`,
  `EditorPlugin`, `AutoloadManager`, or `@tool`.
- **UI** (`ui/`) may import stock `Control`/`Window` types and core, but not a
  host.
- **Host bridges** live in the host package and may import both TextKit and the
  host.
- No variant imports another variant's files by path.

### 2.2 Feature detection

Do **not** use `ClassDB.class_exists()` for GDScript `class_name`s; it does not
enumerate script classes. Use:

- `ProjectSettings.get_global_class_list()` (cached), or
- `ResourceLoader.exists(path)` + `load()` (cached).

The fallback factory must not contain a hard `TextKitField` reference in a
project where TextKit is absent. The host bridge is loaded dynamically only
when the detection succeeds.

---

## 3. Artifact matrix

### 3.1 Trees

```
dist/textkit-standalone/
└── addons/
    └── text_kit/
        ├── textkit.gd
        ├── textkit_core.gd
        ├── textkit_version.gd
        ├── core/
        ├── ui/
        ├── tests/
        ├── README.md
        ├── TEXTKIT_AUTHORING.md
        ├── VERSION
        ├── textkit_install.json
        └── LICENSE

dist/xebug-standalone/
└── addons/
    └── xebug_command_console/
        ├── ... existing core ...
        ├── text_kit/                    one embedded copy
        ├── bridges/
        │   ├── xebug_textkit_bridge.gd
        │   ├── xebug_textkit_module.gd
        │   ├── xebug_textkit_library_source.gd
        │   └── xebug_textkit_link_resolver.gd
        └── BUILD_INFO.json              includes textkit_version

dist/xebug-dream-adapter/
└── addons/
    └── xebug_dream/
        └── BUILD_INFO.json              no TextKit, no embedded copy

dist/xebug-dream-bundle/
└── addons/
    └── xebug_dream/
        ├── ... Dream shell ...
        └── internal/
            ├── ... Xebug core ...
            └── text_kit/                one embedded copy
```

### 3.2 Install metadata

`TextKit` is a library, not an editor plugin; `addons/text_kit/` does not need a
`plugin.cfg`. Add one only if a future editor panel/preset UI ships.

`textkit_install.json`:

```json
{
  "artifact": "textkit-standalone",
  "version": "0.1.0",
  "source_commit": "<xebug repo commit>",
  "core_path": ".",
  "schema": 1
}
```

`BUILD_INFO.json` for Xebug artifacts gains:

```json
{
  "textkit_version": "0.1.0",
  "textkit_install": "bundled"
}
```

`xebug.capabilities` reports `textkit_version` and `textkit_install`
(`bundled | standalone | absent`). This lets a host or debug command explain
what is installed without importing TextKit.

---

## 4. One-copy rule

`class_name` is project-global. A project may install **exactly one** TextKit
copy. Two copies produce duplicate `TextKitToken`, `TextKitField`, etc., parse
errors.

The rule has two layers:

### 4.1 Artifact layer

- Never put TextKit in two install folders in one artifact.
- `dream-adapter` carries none.
- `standalone` and `dream-bundle` carry exactly one marker.
- The assembler writes exactly one `textkit_install.json` per artifact that
  embeds TextKit.

### 4.2 Installed-project layer

`check_addons.sh` only sees `dist/`; it cannot see a user's project. Add a
project check:

```bash
tools/check_project.sh <project_dir>
```

or extend the existing tool:

```bash
tools/check_addons.sh --installed-project <project_dir>
```

Implemented as `tools/check_addons.sh --installed-project <dir>`; the separate
`check_project.sh` was not added.

It must:

- count `textkit_install.json` across the whole project and fail if `> 1`;
- count every `text_kit/` directory (including `addons/dream_textkit/text_kit/`
  and Xebug's embedded copy) and fail if `> 1`;
- fail if both `addons/text_kit/` and any `*/text_kit/` nested copy exist;
- fail if both `dream_textkit` and `xebug_dream` bridges are installed;
- fail if `Xebug*` class names appear under `addons/text_kit/`;
- fail if `Dream*` class names appear under `addons/text_kit/`;
- fail if `text_kit/` contains `EditorInterface`, `EditorPlugin`, or `@tool`
  (unless an explicit editor artifact is being checked);
- report the installed TextKit version(s), so a mismatch is visible.

Run this in the test matrix as a **negative fixture**: a synthetic project with
both `addons/text_kit/` and `addons/xebug_command_console/text_kit/` must fail.
The shell check is fast and deterministic; the Godot duplicate-class parse
error is a secondary sanity check, not the primary assertion.

### 4.3 One-copy matrix

| Project shape | Allowed? |
|---|---|
| `addons/text_kit/` only | Yes |
| `addons/xebug_command_console/` with embedded `text_kit/` | Yes |
| `addons/xebug_dream/internal/` with embedded `text_kit/` | Yes |
| `addons/xebug_command_console/` + `addons/text_kit/` | No |
| `addons/xebug_dream/` adapter + `addons/xebug_command_console/` with TextKit | Yes (one copy) |
| `addons/xebug_dream/` adapter without a core copy | No (TextKit absent; Dream fields fall back or disable) |
| `addons/dream_textkit/` with vendored `text_kit/` only | Yes |
| `addons/dream_textkit/` + `addons/xebug_command_console/` with TextKit | No (two copies and two bridges) |
| `addons/dream_textkit/` + `addons/xebug_dream/` bridge | No (two bridges) |
| Two different versions of `addons/text_kit/` | No |

---

## 5. Tooling changes

### 5.1 `tools/assemble_addons.sh`

Current behavior: `copy_core()` copies `runtime/`, `debug/`, `modules/`,
`scripts/`, `ui/`, `editor/`, and `tests/` from `packages/XebugCore`. It does
not copy a `textkit/` directory, because TextKit is not currently part of the
assembler. P-004's original claim that TextKit is bundled "with no extra
dependency" is not true of the current script.

Add:

```bash
TEXTKIT="$ROOT/packages/TextKit"
TEXTKIT_VERSION="$(cat "$TEXTKIT/VERSION")"

copy_textkit() {
    local dest="$1"
    local artifact="$2"
    local res_path="$3"
    mkdir -p "$dest"
    cp -r "$TEXTKIT/core" "$dest/core"
    cp -r "$TEXTKIT/ui" "$dest/ui"
    cp -r "$TEXTKIT/tests" "$dest/tests"
    cp "$TEXTKIT/textkit.gd" "$TEXTKIT/textkit_core.gd" \
       "$TEXTKIT/textkit_package.gd" "$TEXTKIT/textkit_version.gd" "$dest"/
    cp "$TEXTKIT"/*.uid "$dest"/ 2>/dev/null || true
    cp "$TEXTKIT/README.md" "$TEXTKIT/TEXTKIT_AUTHORING.md" \
       "$TEXTKIT/CHANGELOG.md" "$TEXTKIT/VERSION" "$dest"/
    cp "$ROOT/LICENSE" "$dest/LICENSE"
    write_textkit_json "$dest/textkit_install.json" "$artifact"
    if [ "$res_path" != "res://addons/text_kit/" ]; then
        find "$dest/tests" -type f \( -name '*.gd' -o -name '*.tscn' \) -print0 \
            | xargs -0 sed -i "s|res://addons/text_kit/|$res_path|g"
    fi
}
```

`cp -r` on `core/`, `ui/`, and `tests/` preserves each `.uid` next to its
script; only the root-level `.uid` files are copied separately. `write_textkit_json()`
writes `{artifact, version, source_commit, core_path, schema}` using the same
shape as the assembler's existing `write_json()` helper. Embedded copies rewrite
`res://addons/text_kit/` in `tests/` to the embedded path so the self-contained
runner works.

Add `copy_textkit "$dest/text_kit" "standalone" "res://addons/xebug_command_console/text_kit/"`
to `assemble_standalone()` and
`copy_textkit "$internal/text_kit" "dream-bundle" "res://addons/xebug_dream/internal/text_kit/"`
to `assemble_dream_bundle()`. Do **not** call it from `assemble_dream_adapter()`.

Add a new artifact target:

```bash
assemble_textkit() {
    local out="$DIST/textkit-standalone"
    local dest="$out/addons/text_kit"
    rm -rf "$out"
    mkdir -p "$dest"
    copy_textkit "$dest" "textkit-standalone" "res://addons/text_kit/"
    echo "assembled $dest"
}
```

and a `textkit)` case. Keep `all` producing all four artifacts.

Also copy `packages/XebugCore/bridges/` into the Xebug artifacts so
`XebugTextKitBridge` ships with the console. The bridge must be excluded when
TextKit is stripped; the release-fallback build removes both.

`BUILD_INFO.json` gains `textkit_version` for standalone and dream-bundle.

### 5.2 `tools/check_addons.sh`

Current behavior: it checks duplicate `class_name` and `.uid` **within one
artifact**, literal `res://addons/xebug_command_console` paths, Dream leaks in
the standalone artifact, and core markers. It ignores unknown `dist/*`
directories. It does not enforce a cross-artifact or installed-project
one-copy rule.

Add:

1. `xebug-textkit` (or `textkit-standalone`) to the artifact case list.
2. `check_textkit_isolation` on `dist/textkit-standalone/addons/text_kit`:
   - no `\bXebug[A-Z]` or `\bDream[A-Z]`;
   - no `AutoloadManager`;
   - no `EditorInterface`, `EditorPlugin`, `@tool`;
   - no `res://addons/xebug_command_console`.
3. `check_class_ownership`:
   - every `TextKit*` `class_name` is under a `text_kit` directory;
   - `Xebug*` does not appear under `text_kit/`;
   - `Dream*` does not appear in the standalone or TextKit-only artifact.
4. `check_textkit_markers`:
   - exactly one `textkit_install.json` for `standalone`, `dream-bundle`, and
     `textkit-standalone`;
   - zero for `dream-adapter`.
5. `check_addons.sh --installed-project <dir>` as described in §4.2.

`check_textkit_isolation` must not false-positive on comments or docs that
mention Xebug in prose. Apply it to `*.gd` and `*.tscn`, not `*.md`.

### 5.3 `tools/test_matrix.sh`

Current behavior: the test runner is flat and scans
`res://addons/xebug_command_console/tests/`. A standalone TextKit artifact has
no console and therefore no default runner.

Add:

| Row | What it does |
|---|---|
| `textkit-standalone` | Import `dist/textkit-standalone/addons/text_kit`; run its own `tests/test_runner.tscn`; isolation grep |
| `standalone` | Existing Xebug suite; also run `xebug_textkit_module_test.gd`; TextKit bundled |
| `xebug-no-textkit` | Build a fixture with the bridge and TextKit removed; host fallback must parse and run |
| `dream-bundle` | Existing bundle checks; TextKit test runner; one marker |
| `dream-adapter` | Existing adapter checks; no TextKit copy |
| `duplicate-textkit` (negative) | `check_addons.sh --installed-project` must exit non-zero |
| `editor-import` | `godot --headless --editor --path` import plus runtime parse |

`editor-import` is covered by the matrix's `import_project` helper on every row;
the Xebug bridge lifecycle test lands with M6. The TextKit test runner should be
self-contained: no Xebug imports, no autoloads, no editor dependency. The Xebug
test runner continues to own `xebug_textkit_module_test.gd` and the bridge
lifecycle tests.

### 5.4 CI

`.github/workflows/test.yml` already runs `tools/test_matrix.sh`. Add the new
matrix rows there; no separate workflow is required. The negative fixture is a
required gate, not an optional job.

---

## 6. Host bridges

### 6.1 Xebug bridge

`packages/XebugCore/bridges/xebug_textkit_bridge.gd`:

- is loaded dynamically by the Xebug shell only when TextKit is detected;
- creates `XebugTextKitModule` (extends `XebugModule`) and adds it to the
  console;
- registers `textkit.*` commands through the module base class;
- registers the field registry and inspector payload;
- unregisters on `_exit_tree`;
- is idempotent.

The module does **not** live in `modules/`. The console's `_scan_modules()`
would instantiate it even when TextKit is absent, producing parse errors on
`TextKit*` types. The bridge owns conditional loading instead.

The bridge may be typed against TextKit because it ships only in artifacts where
TextKit is present. The release-fallback build removes the bridge and the
`text_kit/` copy together.

### 6.2 Dream bridge

`packages/XebugDream/bridges/xebug_dream_textkit_bridge.gd` (or the separate
DreamEngine plugin from the integration proposal):

- imports TextKit + Dream types;
- registers Dream libraries/validators/link resolvers and the `textkit`
  capability;
- is optional; Dream content tools fall back to `LineEdit` when absent;
- is mutually exclusive with the standalone `dream_textkit` plugin; install one
  host path, never both.

### 6.3 Registration protocol

```gdscript
func register(host: Object, registry: TextKitFieldRegistry) -> bool
func unregister() -> void
```

Host lifecycle:

```
_enter_tree:
    if TextKitPackage.available():
        load bridge script
        bridge.register(self, field_registry)
_exit_tree:
    bridge.unregister()
```

`TextKitPackage.available()` uses `ProjectSettings.get_global_class_list()` or
`ResourceLoader.exists()`; it caches the result. No host may import a bridge
from TextKit core.

---

## 7. Public package facade and versioning

```gdscript
class_name TextKit
extends RefCounted

static func version() -> String
static func has_feature(feature: StringName) -> bool
static func create_field(descriptor: TextKitDescriptor, options: Dictionary = {}) -> Control
```

```gdscript
class_name TextKitCore
extends RefCounted

static func version() -> String
static func has_feature(feature: StringName) -> bool
```

`TextKitCore` lets a headless tool use the model/tokenizer/validators without
parsing `Control` classes. `TextKit` adds the UI factory.

```gdscript
class_name TextKitPackage
extends RefCounted

static func available() -> bool
```

`TextKitPackage.available()` is the cached presence test used by host
bootstrap; it uses `ProjectSettings.get_global_class_list()` or
`ResourceLoader.exists()` and never references a `Control`.

Versioning:

| Item | Rule |
|---|---|
| TextKit version | Independent semver in `TextKitVersion.VERSION` and `VERSION` |
| Descriptor schema | `schema_version`; additive fields are minor; renames/removals are major |
| History schema | `SCHEMA_VERSION`; corrupt/newer files are handled safely |
| Artifact metadata | `BUILD_INFO.json` and `textkit_install.json` carry `textkit_version` |
| Xebug compatibility | `TEXTKIT_MIN_VERSION`; the bridge warns/disables on an older install |
| One copy | Duplicate install is a hard failure; version mismatch is a warning |

---

## 8. External consumption

| Method | Recommendation |
|---|---|
| Manual copy of `addons/text_kit/` | Primary; matches the workspace's copy-vendoring model |
| Xebug project bundle | Default for Xebug users; use the bundled copy, do not add a second |
| DreamEngine adapter/plugin | Use the standalone `dream_textkit` (vendors once) **or** the `xebug_dream` bridge (Xebug bundle); never both. Record the pin in `VENDOR.md`. |
| Asset Library | Publish the standalone zip; no `plugin.cfg` is required for a library |
| Git submodule | Do not use; consistent with DreamEngine's copy/vendor decisions |

External projects should pin the source commit in their own `VENDOR.md` or
equivalent and re-copy from `dist/textkit-standalone` rather than hand-editing
the addon.

---

## 9. Migration and rollout

1. **Extract** `packages/TextKit/` with core, UI, tests, README,
   `TEXTKIT_AUTHORING.md`, and `VERSION`. No Xebug references.
2. **Add** `copy_textkit()`, `assemble_textkit()`, and the isolation checks.
3. **Add** the standalone test runner and the `textkit-standalone` matrix row.
4. **Add** the Xebug bridge and module; keep existing fields on `LineEdit`.
5. **Migrate one Xebug field** (breakpoint condition) behind a factory flag.
6. **Migrate one Creatical path field** and one CSV field.
7. **Add** the two-copy negative fixture and `check_project.sh`.
8. **Publish** the standalone artifact and update `planning/package-matrix.md`
   to describe TextKit as an optional reusable package, not a Xebug
   requirement.

Rollback: keep the old `_line()` helper and the `LineEdit` fallback; disable the
bridge; remove the `text_kit/` copy. Raw text is the saved value, so there is no
data migration.

---

## 10. Tests and acceptance criteria

- `packages/TextKit/tests/` passes headless with no Xebug/Dream/editor.
- `dist/textkit-standalone` imports and parses with only itself installed.
- Isolation grep finds no host references.
- `xebug-standalone` includes exactly one `textkit_install.json` and one
  `text_kit/` copy.
- `xebug-dream-bundle` includes exactly one copy.
- `xebug-dream-adapter` includes none.
- `xebug-no-textkit` fixture parses and the host fallback works.
- `duplicate-textkit` fixture fails `check_project.sh`.
- `xebug.capabilities` reports `textkit_version` and `textkit_install`.
- The full existing Xebug suite does not regress (158 tests at the time of
  writing).
- TextKit's own suite covers tokenizers, libraries, validation, history, text
  map, debug API, and host bridge lifecycle.

---

## 11. Risks

| Risk | Mitigation |
|---|---|
| Vendored copy drifts | Single source `packages/TextKit`; assembler output; `VENDOR.md` pin |
| Duplicate `class_name` | Project-level one-copy gate; negative fixture |
| Bridge parsed without TextKit | Bridge loaded dynamically; module not in `modules/`; release build strips both |
| Assembler misses TextKit | `copy_textkit()` plus artifact checks for the marker and source files |
| Standalone runner missing | TextKit-owned `tests/test_runner.tscn`; matrix row |
| Version skew | Independent semver; `TEXTKIT_MIN_VERSION`; capability report |
| Test matrix cost | Shell checks first; Godot import rows last; cache imports |
| Package-matrix confusion | TextKit described as optional/reusable; Xebug bundles a copy but does not require an external package |

---

## 12. Open questions

1. Ship `textkit-standalone` in the same release as the first Xebug integration,
   or wait for the first external consumer? Recommendation: ship it; it is the
   proof of isolation.
2. Should `check_project.sh` be a new script or a mode of `check_addons.sh`?
   Recommendation: a mode first, split later if it grows.
3. Should TextKit ship a small editor preset panel later? If yes, that is a
   separate `text_kit_editor` artifact and proposal; the library artifact stays
   `plugin.cfg`-free.
4. **Resolved:** the standalone `dream_textkit` plugin is for non-Xebug Dream
   projects; the `packages/XebugDream` bridge is for Xebug users. They are
   mutually exclusive (one copy, one bridge), and the integration proposal's
   one-copy/one-bridge gate enforces it.

---

## Appendix A — Assembled standalone tree

```
dist/textkit-standalone/addons/text_kit/
├── textkit.gd
├── textkit_core.gd
├── textkit_package.gd
├── textkit_version.gd
├── core/
│   ├── model/
│   ├── tokenize/
│   ├── library/
│   ├── validate/
│   ├── history/
│   ├── link/
│   ├── runtime/
│   └── debug/
├── ui/
├── tests/
│   ├── test_runner.gd
│   └── test_runner.tscn
├── README.md
├── TEXTKIT_AUTHORING.md
├── CHANGELOG.md
├── VERSION
├── textkit_install.json
└── LICENSE
```

## Appendix B — Check command examples

```bash
# Build everything
tools/assemble_addons.sh all

# Artifact-level checks (existing + TextKit)
tools/check_addons.sh

# Installed-project one-copy check
tools/check_addons.sh --installed-project /path/to/game

# Full matrix, including TextKit-only and duplicate-copy negative
tools/test_matrix.sh
```

## Appendix C — One-copy examples

Allowed:

```
game/addons/text_kit/                                  (standalone)
game/addons/xebug_command_console/text_kit/            (bundled)
game/addons/xebug_dream/internal/text_kit/             (bundle)
game/addons/xebug_dream/ + game/addons/xebug_command_console/text_kit/
```

Rejected:

```
game/addons/text_kit/ + game/addons/xebug_command_console/text_kit/
game/addons/xebug_command_console/text_kit/ + game/addons/xebug_dream/internal/text_kit/
game/addons/text_kit_v1/ + game/addons/text_kit_v2/
```

## Appendix D — Relationship to P-003

P-003 describes the dual-variant architecture (`XebugCore` + standalone/Dream
shells). P-005 adds a third shared package and must update P-003's source layout
and dependency diagram when implemented:

```
Godot 4.7
  ▲
TextKit (pure)
  ▲            ▲
XebugCore    Dream plugin
  ▲
Xebug / XebugDream
```

P-003's rule "if it touches a `Dream*` type, it belongs in `XebugDream`" still
holds: the Dream TextKit bridge is host code, not TextKit core.

## Appendix E — Relationship to package-matrix.md

`planning/package-matrix.md` currently lists `Xebug` as the package and
`AutoloadManager`/`Xedats` as optional companions. When TextKit ships, add it as
an **optional reusable package** with these notes:

- TextKit does not require Xebug;
- Xebug bundles a TextKit copy for debug fields;
- installing both a standalone copy and the Xebug bundle is unsupported
  (one-copy rule);
- Xebug does not require an external TextKit package to function; if TextKit is
  stripped, debug fields fall back to `LineEdit`.

Do not phrase TextKit as a mandatory dependency of Xebug.
