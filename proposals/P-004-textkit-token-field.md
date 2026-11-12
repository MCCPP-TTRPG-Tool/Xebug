# P-004 — TextKit: Token-Aware Text Fields

**Status:** Proposed — M0–M6 implemented 2026-11-11; M7 in progress (Xebug
breakpoint/watch consumer and host fallback factory implemented; Creatical
and console input remain)
**Date:** 2026-11-11
**Owner:** TBD
**Target:** `packages/TextKit/` (first-class reusable package), assembled into
the Xebug artifacts and optionally shipped as `addons/text_kit/`.
**Related:**
- `proposals/P-003-dual-variant-architecture.md` (core/shell layout)
- `proposals/P-005-textkit-package-isolation.md` (package, artifact, and
  one-copy mechanics)
- DreamEngine `~/Godot/Projects/DreamEngine/proposals/integration/DREAMENGINE_TEXTKIT_INTEGRATION.md`
  (plugin-first DreamEngine adoption)
- `proposals/P-002-debug-tooling-roadmap.md` (property edit, type validation)
- `planning/DEBUGGER_IMPLEMENTATION_PLAN.md` WS2-3 (shared widgets), WS2-6
  (breakpoint condition/hit/log fields), WS2-7 (watch expression bar)
- `planning/CAMPAIGN.md` 2.8 (console autocomplete popup)
- `docs/ARCHITECTURE.md`
- `COMMAND_AUTHORING.md`

---

## Revision note

This revision preserves the original P-004 design. It does not remove the
component's goals, analogies, consumer tables, milestones, or non-goals. It
reconciles the proposal with the actual Godot 4.7 API, makes the reusable
package boundary explicit, adds the classes and contracts that were referenced
but never defined, and moves packaging mechanics to P-005 so this document
stays a component design rather than an assembler spec. An old-to-new section
map is in Appendix G.

The strongest original ideas are unchanged:

- raw text is the source of truth;
- tokens, diagnostics, suggestions, links, and statistics are derived;
- no token is silently rewritten;
- every substitution is an explicit edit;
- tokenizers are pure and deterministic;
- validation happens on commit and is debounced, not on every keystroke;
- a descriptor, not a subclass, is the field contract;
- the component is useful to Xebug and to external authoring tools.

---

## 1. Summary and decision

TextKit is a reusable, token-aware text-input component built on top of stock
Godot 4.7 controls. It treats the field as a container and each whole word (or
path segment, or comma-separated item) as a clickable **token** that can expose
a substitution menu, fuzzy suggestions, vocabulary linking, validation
diagnostics, history, and statistics.

It is designed twice over:

1. As a **debugger-native primitive**: breakpoint conditions, watch
   expressions, console argument hints, and inspector property editing all need
   validated, suggestion-aware input.
2. As **portable tech**: the same classes are consumed by game authoring menus
   (first external consumer: Creatical's Content Editor) without depending on
   the Xebug console being installed or active.

The raw string is always the source of truth. Tokens, diagnostics,
suggestions, links, and statistics are derived views that can be recomputed at
any time. No token is ever silently rewritten; every substitution is an
explicit, undoable edit where the backend supports undo.

### 1.1 Decision summary

| Decision | Choice |
|---|---|
| Canonical source | `packages/TextKit/` — a first-class reusable package, not a subdirectory of `XebugCore` |
| Layers | Pure core (`model/`, `tokenize/`, `library/`, `validate/`, `history/`, `link/`, `runtime/`, `debug/`), UI (`ui/`), host bridges (outside the package) |
| Field control | `TextKitField extends Control` wrapping an internal `CodeEdit`; custom signals; overlay and popup are sibling controls |
| Second backend | `LineEdit` is a host-side release fallback, not a v1 TextKit backend; a `LineEditBackend` is deferred until geometry and undo can be proven |
| Suggestions | TextKit owns its popup; native `CodeEdit` completion is disabled by default so there is one owner per shortcut |
| Validation | Commit, explicit `validate()`, and debounced committed tokens; never full validation on every keystroke |
| History | Opt-in (`history_key = &""` disables); host-owned or lazy store; privacy-aware |
| Debug | Pure `TextKitDebugAPI` in the package; `textkit.*` console registration lives in a Xebug host bridge |
| Packaging | Standalone `addons/text_kit/` plus one embedded copy in Xebug artifacts; one-copy rule enforced by tooling (P-005) |
| DreamEngine | Plugin-first; no engine C++ change now; documented trigger for a future additive primitive |
| Expression grammar | Host-supplied tokenizer or a future companion proposal; not a full expression parser in TextKit core |

---

## 2. Problems, consumers, and first-release scope

### 2.1 Creatical Content Editor (external consumer)

`scripts/editor/content_editor.gd` builds ~20 `LineEdit` fields with no inline
validation. The current validators are permissive exactly where errors matter:

| Field | Today | Failure mode |
|---|---|---|
| `Mode ID` (`mode.authored.race_variant`) | non-empty check only | typo'd namespace/segment compiles into an unloadable id |
| `Hazards` (`crusher, current`) | any CSV passes | unknown hazard accepted |
| `Terrain tags`, `Scoring quirks` | any CSV passes | unknown tag/quirk accepted |
| `Home faction`, `Home territories` | non-empty check only | id absent from the registry accepted |
| `Part access`, `Proficiency`, `Legal mods`, `AI bias` | "must be a JSON object" | wrong keys/types pass until runtime |

The user wants the words themselves to advertise their options, and invalid
tokens to be flagged before they reach a build.

### 2.2 Xebug fields (internal consumer)

The debugger's own input surfaces have the same needs:

- Breakpoint condition and log message fields in
  `ui/xebug_workspace_view.gd` (`_bp_condition`, `_bp_log`); the hit-count field
  is a `SpinBox` and is not a TextKit target.
- Watch expression bar in `ui/xebug_workspace_view.gd`
  (`_watch_expression`): symbol suggestions and error spans.
- Console argument hints and the autocomplete popup (CAMPAIGN 2.8). The
  console input is a multi-line `TextEdit`; migrating it is a separate Xebug UI
  task (see §15.1).
- Inspector method-call field and property editing (P-002): type validation
  (`runtime/xebug_inspector.gd`).
- Existing `LineEdit` sites in `ui/xebug_workspace_view.gd` (breakpoint
  condition/log, watch expression) are the first migration targets.

Today these are plain `LineEdit`/`TextEdit` with a hint label. There is no
component that can mark a range as invalid or offer replacements.

### 2.3 First-release scope and definition of done

First release is **M0–M6** (see §19): model, tokenizers, field facade,
CodeEdit backend, overlay, sync libraries/popup, validators/quickfixes, JSON
keys/scalars, links, comparison, statistics, opt-in history, and the pure debug
API/bridge, plus the first Xebug word fields and the first Creatical path/CSV
fields. It does **not** require the first-customer integrations (M7) or the
console input. The full consumer mapping is in §15.7.

| Capability | First release? | Notes |
|---|---|---|
| Path/CSV/word tokenizers | Yes | Round-trip tests are the gate |
| CodeEdit-backed field + overlay + popup | Yes | Single-line and multi-line modes |
| Sync libraries and per-segment bindings | Yes | Async contract is defined but async providers can land later |
| Validators/quickfixes/blocking errors | Yes | Vocabulary, grammar, reference, custom |
| Expression tokenizer | No | Host-supplied or future companion; word tokenizer is not enough |
| JSON tokenizer | Yes (M5) | Keys/scalars, escapes, invalid-JSON diagnostics; no reserialization |
| History | No (M6) | Opt-in; not required for first release |
| `textkit.*` debug commands | No (M6) | Pure debug API first; Xebug bridge later |
| Console input replacement | No | Separate Xebug UI task; suggestions can be attached later |

**Definition of done for the first external field:** the field renders tokens
and diagnostics, offers a fuzzy substitution, preserves raw text, passes
round-trip tests, and blocks save when `block_on_error` is true. The host keeps
its existing `_line()` helper behind a factory until that field is validated.

---

## 3. Isolation and reuse contract

### 3.1 What "zero-dependency" means

Zero-dependency means:

- stock Godot 4.7, GDScript only;
- no engine module, no GDExtension, no C#;
- no third-party addon;
- no runtime requirement on Xebug, XebugDream, DreamEngine, or
  `AutoloadManager`;
- no editor API in core;
- no network access in core.

It does **not** mean "no `Control` classes." The UI layer is allowed to use
stock Godot controls; it simply must not depend on a host.

### 3.2 Layers

| Layer | Owns | May import | Must not import | Runtime requirement |
|---|---|---|---|---|
| **Core** | `model/`, `tokenize/`, `library/`, `validate/`, `history/`, `link/`, `runtime/`, `debug/` | Stock Godot core types: `RefCounted`, `String`, `StringName`, `Dictionary`, `Array`, `FileAccess`, `JSON`, `Callable` | `Xebug*`, `Dream*`, `Node`, `Control`, `SceneTree`, `EditorInterface`, `EditorPlugin`, `@tool` | Headless; no viewport |
| **UI** | `ui/` | TextKit core + stock `Control`, `CodeEdit`, `PopupPanel`, `Window`, `Theme` | `Xebug*`, `Dream*`, editor APIs | Viewport; no host |
| **Xebug bridge** | `packages/XebugCore/bridges/` | TextKit + XebugCore | Must not be imported by TextKit core/UI | Xebug present |
| **Dream bridge** | DreamEngine plugin or `packages/XebugDream/bridges/` | TextKit + Dream* | Must not be imported by TextKit core/UI | DreamEngine present |

The TextKit package itself contains **no** `Xebug*` or `Dream*` references,
including no `host/` subdirectory. Bridges live in the host packages. If a
future distribution needs a host shim inside the package, put it under `host/`
and exclude `host/` from the standalone artifact; the default is package
separation.

### 3.3 Import direction and feature detection

```
Stock Godot 4.7
      ▲
packages/TextKit (core + ui)        no Xebug*, no Dream*
      ▲                  ▲
packages/XebugCore   DreamEngine plugin / XebugDream bridge
      ▲                  ▲
Xebug / XebugDream     Dream content tools
```

Rules:

- `TextKit → stock Godot`;
- `XebugCore → TextKit + Xebug runtime` (bridge only);
- `XebugDream → XebugCore + DreamEngine`;
- no variant imports another variant's files by path;
- core and UI never name a bridge or host class.

**Feature detection.** Do not use `ClassDB.class_exists()` to detect GDScript
`class_name`s; it does not enumerate script classes. Use
`ProjectSettings.get_global_class_list()` or `ResourceLoader.exists(path)` plus
`load()`, and cache the result in the host. The fallback factory must not contain
a hard reference to `TextKitField` in a project where the package is absent.

**Duck-typed host seams.** Host behavior is injected through `Callable`s,
libraries, validators, link resolvers, and an opaque context dictionary. TextKit
never calls `EditorInterface`; a host link resolver does.

### 3.4 Standalone vs bundled guarantees

| Install shape | Contents | Guarantee |
|---|---|---|
| `addons/text_kit/` | Core + UI + tests + debug API | Imports and runs with no Xebug/Dream/editor; no `xebug.*` or `dream.*` symbols |
| `addons/xebug_command_console/text_kit/` | One embedded copy | Xebug bundles TextKit so debug fields work without a second install |
| `addons/xebug_dream/internal/text_kit/` | One embedded copy | Dream bundle is self-contained |
| `addons/xebug_dream/` (adapter) | No TextKit | Requires the Xebug core copy; one-copy rule applies |
| `addons/xebug_command_console/` without TextKit | No TextKit, no TextKit bridge | Host factory falls back to `LineEdit`; no parse errors |

Proof gates for the standalone shape:

- assemble and import with only `addons/text_kit/`;
- run the TextKit test runner headless;
- grep the artifact for `Xebug`, `Dream[A-Z]`, `AutoloadManager`,
  `EditorInterface`, `EditorPlugin`, and `@tool`;
- parse-check core files with stock Godot.

Packaging mechanics and the one-copy gate are specified in P-005.

---

## 4. Package layout, classes, and artifacts

### 4.1 Package decision

**Recommended and adopted:** `packages/TextKit/` is a first-class package with
its own tests, version, README, and standalone artifact. `XebugCore` holds only
a bridge. This is the only layout that makes the no-Xebug guarantee mechanically
provable and gives TextKit an independent release cadence.

Alternative (not adopted): `packages/XebugCore/textkit/` with the same internal
layout and bridge boundary. It reduces assembler work but couples TextKit's
release to Xebug and makes the standalone artifact a subset extraction.

### 4.2 Class inventory

Every class named in this proposal has a file and an owner. "Host-free" means
the file must not reference `Xebug*` or `Dream*`.

| Class | File | Extends | Responsibility | Host-free |
|---|---|---|---|---|
| `TextKitSpan` | `core/model/textkit_span.gd` | `RefCounted` | Start/end offsets, overlap/contains helpers | Yes |
| `TextKitToken` | `core/model/textkit_token.gd` | `RefCounted` | Token record: span, text, kind, segment, resolved value, diagnostics, actions | Yes |
| `TextKitTokenization` | `core/model/textkit_tokenization.gd` | `RefCounted` | Tokenization result: raw text, generation, tokens, gaps, error | Yes |
| `TextKitDiagnostic` | `core/model/textkit_diagnostic.gd` | `RefCounted` | Severity, code, message key, span, quickfixes | Yes |
| `TextKitQuickfix` | `core/model/textkit_quickfix.gd` | `RefCounted` | Label, replacement, span, diagnostic code | Yes |
| `TextKitAction` | `core/model/textkit_action.gd` | `RefCounted` | Action id, label, token kind, callback, enable predicate, order | Yes |
| `TextKitEntry` | `core/model/textkit_entry.gd` | `RefCounted` | Suggestion value, label, description, category, icon key, metadata | Yes |
| `TextKitLibraryBinding` | `core/model/textkit_library_binding.gd` | `RefCounted` | Kind + segment index + library + priority | Yes |
| `TextKitEdit` | `core/model/textkit_edit.gd` | `RefCounted` | Span, replacement, expected generation, label | Yes |
| `TextKitEditPlan` | `core/model/textkit_edit_plan.gd` | `RefCounted` | Ordered edits, validation, apply-to-text helper | Yes |
| `TextKitDescriptor` | `core/model/textkit_descriptor.gd` | `RefCounted` | Field contract: tokenizer, kinds, libraries, bindings, validators, actions, history, field id, freeze/validate | Yes |
| `TextKitValidationContext` | `core/validate/textkit_validation_context.gd` | `RefCounted` | Read-only field/library/diagnostic context for validators | Yes |
| `TextKitFieldRegistry` | `core/runtime/textkit_field_registry.gd` | `RefCounted` | Weak-ref field id registry for debug/inspector | Yes |
| `TextKitTokenKind` | `core/model/textkit_token_kind.gd` | `RefCounted` | `StringName` constants for token kinds | Yes |
| `TextKitDiagnosticCode` | `core/model/textkit_diagnostic_code.gd` | `RefCounted` | Stable diagnostic code constants | Yes |
| `TextKitTokenizer` | `core/tokenize/textkit_tokenizer.gd` | `RefCounted` | Base tokenizer contract and edit-plan helpers | Yes |
| `TextKitPathTokenizer` | `core/tokenize/textkit_path_tokenizer.gd` | `TextKitTokenizer` | `"a.b.c"` segments | Yes |
| `TextKitCsvTokenizer` | `core/tokenize/textkit_csv_tokenizer.gd` | `TextKitTokenizer` | Comma/semicolon lists with quoting/whitespace preservation | Yes |
| `TextKitWordTokenizer` | `core/tokenize/textkit_word_tokenizer.gd` | `TextKitTokenizer` | Whitespace words | Yes |
| `TextKitExpressionTokenizer` | `core/tokenize/textkit_expression_tokenizer.gd` | `TextKitTokenizer` | Deferred/host-supplied expression scanning; not first release | Yes |
| `TextKitJsonTokenizer` | `core/tokenize/textkit_json_tokenizer.gd` | `TextKitTokenizer` | JSON keys/scalars; M5 | Yes |
| `TextKitLibrary` | `core/library/textkit_library.gd` | `RefCounted` | Static/dynamic suggestion source, sync and async contracts | Yes |
| `TextKitArrayLibrary` | `core/library/textkit_array_library.gd` | `TextKitLibrary` | Static array/dictionary source | Yes |
| `TextKitCallableLibrary` | `core/library/textkit_callable_library.gd` | `TextKitLibrary` | Callable provider source | Yes |
| `TextKitFuzzy` | `core/library/textkit_fuzzy.gd` | `RefCounted` | Deterministic prefix/substring/edit-distance ranking | Yes |
| `TextKitValidator` | `core/validate/textkit_validator.gd` | `RefCounted` | Base validator contract, identity, ordering | Yes |
| `TextKitVocabularyValidator` | `core/validate/textkit_vocabulary_validator.gd` | `TextKitValidator` | Membership + "did you mean" quickfix | Yes |
| `TextKitGrammarValidator` | `core/validate/textkit_grammar_validator.gd` | `TextKitValidator` | Segment count, allowed kinds, prefixes, slug rules | Yes |
| `TextKitCrossValidator` | `core/validate/textkit_cross_validator.gd` | `TextKitValidator` | Field/library/reference checks using read-only context | Yes |
| `TextKitCallableValidator` | `core/validate/textkit_callable_validator.gd` | `TextKitValidator` | Project-specific callable rule | Yes |
| `TextKitHistoryStore` | `core/history/textkit_history_store.gd` | `RefCounted` | Opt-in committed-value history, MRU, flush, schema | Yes |
| `TextKitLink` | `core/link/textkit_link.gd` | `RefCounted` | Typed token-to-source reference | Yes |
| `TextKitLinkModel` | `core/link/textkit_link_model.gd` | `RefCounted` | Link resolution through host resolver | Yes |
| `TextKitCompare` | `core/link/textkit_compare.gd` | `RefCounted` | Field-to-field/library token diff | Yes |
| `TextKitStats` | `core/link/textkit_stats.gd` | `RefCounted` | Cheap token stats and validation-dependent coverage stats | Yes |
| `TextKitTextMap` | `core/runtime/textkit_text_map.gd` | `RefCounted` | Offset ↔ line/column and normalization; pure string math | Yes |
| `TextKitGraphemeMap` | `ui/textkit_grapheme_map.gd` | `RefCounted` | Grapheme snapping through the backend's composite-column APIs | UI |
| `TextKitDebugAPI` | `core/debug/textkit_debug_api.gd` | `RefCounted` | Pure debug payloads/commands; no console dependency | Yes |
| `TextKitCore` | `textkit_core.gd` | `RefCounted` | Headless facade: version/features | Yes |
| `TextKitPackage` | `textkit_package.gd` | `RefCounted` | Static presence test (`available()`), capability-gated host bootstrap | Yes |
| `TextKit` | `textkit.gd` | `RefCounted` | Facade: version/features/field factory | UI-aware |
| `TextKitVersion` | `textkit_version.gd` | `RefCounted` | Version and schema constants | Yes |
| `TextKitField` | `ui/textkit_field.gd` | `Control` | Editable field facade around the CodeEdit backend | UI |
| `TextKitLineField` | `ui/textkit_line_field.gd` | `TextKitField` | Single-line defaults over the same backend | UI |
| `TextKitFieldAdapter` | `ui/textkit_field_adapter.gd` | `Control` | LineEdit-shaped signals for migration; optional | UI |
| `TextKitTextBackend` | `ui/textkit_text_backend.gd` | `RefCounted` | Internal backend interface | UI |
| `TextKitCodeEditBackend` | `ui/textkit_code_edit_backend.gd` | `TextKitTextBackend` | `CodeEdit` implementation (v1) | UI |
| `TextKitOverlay` | `ui/textkit_overlay.gd` | `Control` | Diagnostics/affordance drawing | UI |
| `TextKitPopup` | `ui/textkit_popup.gd` | `PopupPanel` | Action menu + fuzzy suggestion list | UI |
| `TextKitTheme` | `ui/textkit_theme.gd` | `RefCounted` | Thin defaults provider using Godot `Theme` items | UI |
| `TextKitSpanGeometry` | `ui/textkit_span_geometry.gd` | `RefCounted` | Span → visible rects, wrap grouping, clipping | UI |
| `TextKitUndoScope` | `ui/textkit_undo_scope.gd` | `RefCounted` | Grouped edits and undo capability query | UI |
| `TextKitActionContext` | `ui/textkit_action_context.gd` | `RefCounted` | Field/token/generation context for action callbacks | UI |
| `TextKitSuggestionController` | `ui/textkit_suggestion_controller.gd` | `RefCounted` | Popup/suggestion state independent of a field | UI |
| `XebugTextKitBridge` | `packages/XebugCore/bridges/xebug_textkit_bridge.gd` | `RefCounted` | Loads/registers the Xebug module when TextKit is present | Host |
| `XebugTextKitModule` | `packages/XebugCore/bridges/xebug_textkit_module.gd` | `XebugModule` | Registers `textkit.*` commands and inspector payloads | Host |
| `XebugTextKitLibrarySource` | `packages/XebugCore/bridges/xebug_textkit_library_source.gd` | `RefCounted` | Adapter over Xebug debug context/stores (duck-typed) | Host |
| `XebugTextKitLinkResolver` | `packages/XebugCore/bridges/xebug_textkit_link_resolver.gd` | `RefCounted` | Resolves token targets to Xebug/editor locations | Host |

`TextKitDescriptorResource` is a future `.tres` adapter for static descriptors;
it is not part of v1 and has no file yet. `TextKitExpressionTokenizer` and
`TextKitJsonTokenizer` are deferred and marked accordingly in the tree and
milestones.

### 4.3 Source tree

```
packages/TextKit/
├── textkit.gd                     class_name TextKit (facade)
├── textkit_core.gd                class_name TextKitCore (headless facade)
├── textkit_package.gd             class_name TextKitPackage (presence test)
├── textkit_version.gd             class_name TextKitVersion
├── core/
│   ├── model/
│   │   ├── textkit_span.gd
│   │   ├── textkit_token.gd
│   │   ├── textkit_tokenization.gd
│   │   ├── textkit_diagnostic.gd
│   │   ├── textkit_quickfix.gd
│   │   ├── textkit_action.gd
│   │   ├── textkit_entry.gd
│   │   ├── textkit_library_binding.gd
│   │   ├── textkit_edit.gd
│   │   ├── textkit_edit_plan.gd
│   │   ├── textkit_descriptor.gd
│   │   ├── textkit_token_kind.gd
│   │   └── textkit_diagnostic_code.gd
│   ├── tokenize/
│   │   ├── textkit_tokenizer.gd
│   │   ├── textkit_path_tokenizer.gd
│   │   ├── textkit_csv_tokenizer.gd
│   │   ├── textkit_word_tokenizer.gd
│   │   ├── textkit_expression_tokenizer.gd   (deferred/host-supplied)
│   │   └── textkit_json_tokenizer.gd         (M5)
│   ├── library/
│   │   ├── textkit_library.gd
│   │   ├── textkit_array_library.gd
│   │   ├── textkit_callable_library.gd
│   │   └── textkit_fuzzy.gd
│   ├── validate/
│   │   ├── textkit_validator.gd
│   │   ├── textkit_validation_context.gd
│   │   ├── textkit_vocabulary_validator.gd
│   │   ├── textkit_grammar_validator.gd
│   │   ├── textkit_cross_validator.gd
│   │   └── textkit_callable_validator.gd
│   ├── history/
│   │   └── textkit_history_store.gd
│   ├── link/
│   │   ├── textkit_link.gd
│   │   ├── textkit_link_model.gd
│   │   ├── textkit_compare.gd
│   │   └── textkit_stats.gd
│   ├── runtime/
│   │   ├── textkit_text_map.gd
│   │   └── textkit_field_registry.gd
│   └── debug/
│       └── textkit_debug_api.gd
├── ui/
│   ├── textkit_field.gd
│   ├── textkit_line_field.gd
│   ├── textkit_field_adapter.gd
│   ├── textkit_text_backend.gd
│   ├── textkit_code_edit_backend.gd
│   ├── textkit_overlay.gd
│   ├── textkit_popup.gd
│   ├── textkit_theme.gd
│   ├── textkit_span_geometry.gd
│   ├── textkit_grapheme_map.gd
│   ├── textkit_undo_scope.gd
│   ├── textkit_action_context.gd
│   └── textkit_suggestion_controller.gd
├── tests/
│   ├── test_runner.gd
│   └── test_runner.tscn
├── README.md
├── TEXTKIT_AUTHORING.md
├── CHANGELOG.md
└── VERSION

packages/XebugCore/
└── bridges/
    ├── xebug_textkit_bridge.gd
    ├── xebug_textkit_module.gd
    ├── xebug_textkit_library_source.gd
    └── xebug_textkit_link_resolver.gd

packages/XebugDream/
└── bridges/
    └── xebug_dream_textkit_bridge.gd
```

`packages/XebugCore/bridges/` is copied only into Xebug artifacts where
TextKit is present. It is excluded when TextKit is stripped for release. The
assembler and checks are specified in P-005.

### 4.4 Artifacts and one-copy rule (summary)

| Artifact | TextKit location | Console bridge |
|---|---|---|
| `textkit-standalone` | `addons/text_kit/` | No |
| `xebug-standalone` | `addons/xebug_command_console/text_kit/` | Yes, `bridges/` |
| `xebug-dream-adapter` | None | Yes if the Xebug core copy is installed |
| `xebug-dream-bundle` | `addons/xebug_dream/internal/text_kit/` | Yes, bundled |

A project may install **at most one** TextKit copy. Installing both
`addons/text_kit/` and a bundled copy causes duplicate `class_name` parse
errors. The full enforcement design, `check_project.sh`, and the negative CI
fixture are in P-005.

---

## 5. Concept model and invariants

### 5.1 Packing box and whole-word tokenizer

Two designer analogies describe the same component:

**Packing box.** The field is a big box; each token is a little box inside it.
Clicking the little box's chevron opens it and shows data the designer chose to
attach; clicking the text places the caret.

**Whole-word tokenizer.** The component splits text into whole-word tokens; each
token is openable and substitutable.

Both reduce to one formal model:

```
Field (raw text)
  └─ Tokenizer ──► TextKitTokenization { text, generation, tokens[], gaps[], error }
                     ├─ Token[0..n]
                     │    ├─ span {start, end}         code-point offsets
                     │    ├─ kind                      path_segment | list_item | word | json_key | json_value
                     │    ├─ segment_index
                     │    ├─ value / resolved
                     │    ├─ diagnostics[]             severity + message + quickfixes
                     │    └─ actions[]                 designer-registered verbs
                     └─ gaps[]                         separators/whitespace between tokens
```

"Opening" a token is an **action menu**: substitute, insert, remove, inspect,
link, compare, show stats. Substitution uses a fuzzy-searchable **library**.
The action set is per token kind and is chosen by the field descriptor, so the
same component serves a path segment, a CSV item, and a JSON key without code
changes.

Clicking token text places the caret. Clicking the token's chevron affordance,
or pressing `Ctrl+Space`, opens the action menu. This keeps typing and
drag-select uninterrupted.

### 5.2 Tokenization model

`TextKitTokenization` is the single result object for a text pass:

```gdscript
class_name TextKitTokenization
extends RefCounted

var text: String = ""
var generation: int = 0
var tokens: Array[TextKitToken] = []
var gaps: Array[TextKitSpan] = []
var error: StringName = &""

func is_valid() -> bool:
	return error.is_empty()

func token_at_offset(offset: int) -> TextKitToken:
	for token: TextKitToken in tokens:
		if token.span.contains(offset):
			return token
	return null
```

`generation` increments whenever the raw text changes. Any token, diagnostic,
quickfix, or async suggestion carries or checks the generation before applying
an edit, so a stale result can never rewrite the wrong span.

### 5.3 Invariants

- `concat(token.text) + concat(gap.text) == raw_text` for every tokenizer
  (round-trip property test).
- Tokenizers are pure and deterministic; no scene tree, no `_process`.
- `text` (raw) is canonical; derived data never mutates it.
- Offsets are code-point indices, matching GDScript `String` and `TextEdit`
  columns. Grapheme boundaries are snapped before edits.
- Tokens are ordered and non-overlapping; gaps are ordered and non-overlapping.
- Substitutions are applied as explicit edits. On `CodeEdit`, a multi-edit
  replacement is wrapped in one `begin_complex_operation()` /
  `end_complex_operation()` pair so it is one undo step. On a backend without
  public undo, the limitation is reported rather than hidden.
- No validator runs on every keystroke for every field; see §11.3.
- No core file references `Xebug*`, `Dream*`, `AutoloadManager`, or an editor
  API.
- History is opt-in; an empty `history_key` disables it.
- No silent truncation: exceeding `max_tokens` or the length budget emits a
  diagnostic instead of dropping text.

### 5.4 Data flow

```
text_changed (coalesced/debounced)
    └─► tokenizer ──► TextKitTokenization (generation++)
                          ├─► overlay draw (current tokens/gaps)
                          ├─► cheap token stats
                          └─► optional debounced validation of committed tokens
                                  └─► diagnostics ──► overlay + blocking state

popup opened
    └─► library suggest / request_suggest ──► entries
            └─► accept ──► TextKitEditPlan ──► backend edit (one undo scope)
                    └─► re-tokenize (generation++)

links / coverage stats / compare
    └─► on demand (commit, action, or debug command), not every keystroke
```

---

## 6. Public API surface

### 6.1 TextKitField

`TextKitField` is a **facade over a text backend**, not a `CodeEdit` subclass.
The v1 backend is `TextKitCodeEditBackend`. Composition is required because
`TextEdit`/`CodeEdit` declare `text_changed()` with no arguments (a GDScript
subclass cannot redeclare it), they have no `text_submitted` signal, and a
wrapper is the only way to expose a stable field API without fighting native
signals.

```gdscript
class_name TextKitField
extends Control

signal text_changed(new_text: String)
signal text_submitted(new_text: String)
signal token_activated(token: TextKitToken)
signal diagnostics_changed(diagnostics: Array[TextKitDiagnostic])
signal validation_failed(errors: Array[TextKitDiagnostic])
signal suggestions_ready(request_id: int, entries: Array[TextKitEntry])
signal popup_opened()
signal popup_closed()
signal blocking_state_changed(blocked: bool)

var text: String:
	get:
		return _get_text()
	set(value):
		set_value(value, false)

var placeholder_text: String = ""
var editable: bool = true

func _init(descriptor: TextKitDescriptor = null) -> void
static func create(descriptor: TextKitDescriptor, options: Dictionary = {}) -> TextKitField

func set_descriptor(descriptor: TextKitDescriptor) -> void
func get_descriptor() -> TextKitDescriptor
func set_value(value: String, emit_text_changed: bool = false) -> void
func get_value() -> String

func get_tokens() -> Array[TextKitToken]
func get_tokenization() -> TextKitTokenization
func get_diagnostics() -> Array[TextKitDiagnostic]
func validate() -> Array[TextKitDiagnostic]
func has_blocking_errors() -> bool
func get_stats() -> TextKitStats
func get_debug_payload() -> Dictionary

func apply_edit_plan(plan: TextKitEditPlan) -> bool
func open_token_at(offset: int) -> void
func open_suggestions() -> void
func close_popup() -> void
func set_read_only(read_only: bool) -> void
func set_history_enabled(enabled: bool) -> void
func commit() -> bool
func dispose() -> void
```

Construction rules:

- `_init()` takes an optional descriptor so `PackedScene.instantiate()`,
  duplication, and `.tscn` serialization work.
- `TextKitField.create(descriptor, options)` is the preferred programmatic
  constructor; it validates the descriptor and returns `null` with
  `push_error()` on a programmer error.
- A `null` descriptor means free text with no tokens or diagnostics.
- The field **freezes** the descriptor on first use (`descriptor.freeze()`);
  mutating a shared descriptor afterward is an error. Per-field variation uses
  `descriptor.clone_for_field()`.
- `set_descriptor()` closes the popup, clears diagnostics/stats/link caches,
  increments the generation, and re-tokenizes.
- Scene-instantiated fields call `set_descriptor()` from `_ready()` or from the
  host; this is documented in README and the class doc comment.
- Setting `.text` does not emit `text_changed` (matching `LineEdit`'s
  programmatic-set behavior); use `set_value(value, true)` when a host wants the
  signal. `set_value()` always refreshes tokens, overlay, and popup state.
- The field owns its overlay/popup children and its debounce timer. The host
  owns libraries, validators, link resolvers, and (optionally) the history
  store.
- `dispose()`/`_exit_tree()` disconnects signals, cancels async requests,
  closes the popup, unregisters from the field registry, and drops weak
  references. It does not free host-owned objects.

Signals are TextKit-native, not a `LineEdit` mirror. See §14.2 for the optional
adapter that restores `LineEdit`-shaped signals for migration.

### 6.2 TextKitDescriptor

`TextKitDescriptor` is a `RefCounted` in v1 so action/library/validator
`Callable`s work without serialization restrictions. A future
`TextKitDescriptorResource` can adapt static presets to `.tres`; it is not part
of v1.

```gdscript
class_name TextKitDescriptor
extends RefCounted

var schema_version: int = 1
var field_id: StringName = &""
var tokenizer: TextKitTokenizer = null
var token_kinds: Array[StringName] = []
var libraries: Dictionary[StringName, TextKitLibrary] = {}
var library_bindings: Array[TextKitLibraryBinding] = []
var validators: Array[TextKitValidator] = []
var actions: Array[TextKitAction] = []
var history_key: StringName = &""          # empty = history disabled (opt-in)
var block_on_error: bool = false
var allow_free_text: bool = true
var max_tokens: int = 0                   # 0 = unlimited
var sensitive: bool = false               # history/log redaction
var context_provider: Callable = Callable()
var link_resolver: Callable = Callable()
var metadata: Dictionary[StringName, Variant] = {}

func freeze() -> void
func is_frozen() -> bool
func clone_for_field() -> TextKitDescriptor
func validate_config() -> Array[String]
func library_for(token: TextKitToken) -> TextKitLibrary
func actions_for(token: TextKitToken) -> Array[TextKitAction]
func get_context() -> Dictionary[StringName, Variant]
```

Rules:

- The descriptor is the whole contract between a field and the component. No
  subclassing is required.
- `actions` is a flat typed array; each `TextKitAction` declares `token_kind`
  and `order`, and `actions_for(token)` filters it. This preserves per-kind
  actions without an untyped dictionary.
- `freeze()` is idempotent; after freezing, setters push an error and do not
  mutate. `clone_for_field()` returns an unfrozen copy for per-field changes.
- `validate_config()` reports descriptor errors (missing tokenizer, unknown
  token kind, binding to a missing library, duplicate action ids) as strings;
  `TextKitField.create()` refuses an invalid descriptor.
- `context_provider` is called with the field to build read-only context data;
  it must be cheap and must not mutate the field.
- `link_resolver` is host-supplied; core never opens a link.
- `sensitive` fields are never recorded in history and are redacted by debug
  output unless the host explicitly reveals them.

### 6.3 TextKitLibrary

```gdscript
class_name TextKitLibrary
extends RefCounted

var id: StringName = &""
var display_name: String = ""
var version: int = 1

func suggest(prefix: String, limit: int) -> Array[TextKitEntry]
func request_suggest(prefix: String, limit: int) -> int
func cancel_request(request_id: int) -> void
func is_async() -> bool
func has(value: String) -> bool
func lookup(value: String) -> TextKitEntry
func validate_config() -> Array[String]
```

`TextKitEntry` is a real class, not an untyped dictionary:

```gdscript
class_name TextKitEntry
extends RefCounted

var value: String = ""
var label: String = ""
var description: String = ""
var category: StringName = &""
var icon_key: StringName = &""       # host/UI resolves the actual icon
var metadata: Dictionary[StringName, Variant] = {}
```

Synchronous `suggest()` is for bounded libraries and must not block beyond the
budget in §18.2. Asynchronous providers use `request_suggest()` and emit
`suggestions_ready(request_id, entries)` from the field/popup. The field cancels
and ignores stale requests on text change, popup close, focus loss, and field
exit. At most one request per field is active; providers marshal to the main
thread.

### 6.4 TextKitValidator and validation context

```gdscript
class_name TextKitValidator
extends RefCounted

func get_id() -> StringName
func get_order() -> int
func validate(tokens: Array[TextKitToken], context: TextKitValidationContext) -> Array[TextKitDiagnostic]
func validate_commit(text: String, context: TextKitValidationContext) -> Array[TextKitDiagnostic]
func validate_config() -> Array[String]
```

```gdscript
class_name TextKitValidationContext
extends RefCounted

var field: Object = null                 # duck-typed; no Control dependency
var descriptor: TextKitDescriptor = null
var raw_text: String = ""
var generation: int = -1
var metadata: Dictionary[StringName, Variant] = {}

func get_field(field_id: StringName) -> Object
func get_library(library_id: StringName) -> TextKitLibrary
func get_last_diagnostics(field_id: StringName) -> Array[TextKitDiagnostic]
```

`validate()` must be pure with respect to the field's text. It may read the
supplied read-only context. It must never call `validate()` recursively on
another field; cross-field checks read that field's last committed diagnostics
or committed value. On an internal failure it returns one `ERROR` diagnostic
with code `validator_failed`; it never returns `null`.

### 6.5 TextKitHistoryStore

```gdscript
class_name TextKitHistoryStore
extends RefCounted

const SCHEMA_VERSION: int = 1

func set_path(path: String) -> void
func set_clock(clock: Callable) -> void
func record(history_key: StringName, value: String) -> void
func recent(history_key: StringName, limit: int) -> Array[String]
func boost(history_key: StringName, value: String) -> void
func clear(history_key: StringName) -> void
func flush() -> void
```

### 6.6 TextKitFieldRegistry

```gdscript
class_name TextKitFieldRegistry
extends RefCounted

func register(field: Object, field_id: StringName) -> bool
func unregister(field_id: StringName) -> void
func get_field(field_id: StringName) -> Object
func list_ids() -> Array[StringName]
func prune() -> void
```

The registry stores `WeakRef`s and is owned by the host, not a global singleton.
Registration is opt-in: the host registers fields with a non-empty
`descriptor.field_id`, or the debug bridge does so explicitly. `dispose()`
unregisters.

### 6.7 Geometry and undo utilities

`TextKitTextMap` (core) converts between raw-string offsets and logical
line/column positions. It is pure string math: it normalizes CRLF/CR to LF the
way `TextEdit` does, counts logical lines, and handles trailing empty lines.
`TextKitGraphemeMap` (UI) snaps offsets to grapheme boundaries using
`get_next_composite_character_column()` /
`get_previous_composite_character_column()` on the backend control.

`TextKitSpanGeometry` (UI) unions `get_rect_at_line_column()` results across a
span, groups them by wrap row, clips offscreen rects, and converts local rects
to global/viewport coordinates for the popup. `get_rect_at_line_column()`
returns a per-grapheme rect and returns `-1` for offscreen lines; the utility
must handle both.

`TextKitUndoScope` (UI) applies an edit plan as one undo step where supported.
For `TextEdit`/`CodeEdit`, wrap `remove_text()` + `insert_text()` in an outer
`begin_complex_operation()` / `end_complex_operation()` pair. `LineEdit` has no
public `undo()`/`redo()` and no complex-operation API; its public path is
`menu_option(MENU_UNDO/MENU_REDO)`, and `set_text()` clears the undo stack. The
utility reports `supports_undo: bool` rather than pretending parity.

### 6.8 Error handling and threading

- No exceptions. Programmer errors use `push_error()`; user errors use
  diagnostics.
- Malformed input never crashes the field; it produces a diagnostic or a safe
  empty tokenization.
- All APIs run on the main thread. Async providers marshal results to the main
  thread before emitting.
- No `_process` polling in tokenizers, validators, or the overlay. Repaint on
  text/scroll/resize/theme/focus signals only.

---

## 7. Data model

### 7.1 Span, token, tokenization, gaps

```gdscript
class_name TextKitSpan
extends RefCounted

var start: int = 0
var end: int = 0

func length() -> int:
	return end - start

func is_valid() -> bool:
	return start >= 0 and end >= start

func contains(offset: int) -> bool:
	return offset >= start and offset < end

func overlaps(other: TextKitSpan) -> bool:
	return start < other.end and other.start < end
```

```gdscript
class_name TextKitToken
extends RefCounted

var span: TextKitSpan = TextKitSpan.new()
var text: String = ""
var kind: StringName = TextKitTokenKind.WORD
var segment_index: int = -1
var resolved: Variant = null
var diagnostics: Array[TextKitDiagnostic] = []
var actions: Array[TextKitAction] = []
```

`TextKitTokenization` holds the ordered `tokens` and `gaps` plus `generation`
and `error` (§5.2). Gaps make the round-trip invariant implementable and let
CSV/path tokenizers preserve separators and whitespace.

### 7.2 Diagnostic, quickfix, severity

```gdscript
class_name TextKitDiagnostic
extends RefCounted

enum Severity { HINT, INFO, WARNING, ERROR }

var span: TextKitSpan = TextKitSpan.new()
var severity: int = Severity.ERROR
var code: StringName = &""
var message_key: StringName = &""
var message: String = ""
var message_args: Array = []
var quickfixes: Array[TextKitQuickfix] = []
```

```gdscript
class_name TextKitQuickfix
extends RefCounted

var label_key: StringName = &""
var label: String = ""
var replacement: String = ""
var span: TextKitSpan = TextKitSpan.new()
var diagnostic_code: StringName = &""
```

"Will not compile" maps to `Severity.ERROR`; a field can declare that any
`ERROR` diagnostic blocks save/export. `message_key` + `message_args` are the
translation path; `message` is the English fallback. Stable codes live in
`TextKitDiagnosticCode` (for example `unknown_value`, `missing_segment`,
`invalid_json`, `validator_failed`).

### 7.3 Action and action context

```gdscript
class_name TextKitAction
extends RefCounted

var id: StringName = &""
var label_key: StringName = &""
var label: String = ""
var token_kind: StringName = &""
var kind: StringName = &"substitute"   # substitute | insert | remove | inspect | link | compare | stats | custom
var callback: Callable = Callable()   # callback(context) -> bool
var enabled_when: Callable = Callable()  # enabled_when(context) -> bool
var order: int = 0
```

`TextKitActionContext` (UI) carries `field`, `token`, `descriptor`,
`raw_text`, and `generation`. A callback returns `true` if it handled the
action; `false` falls through to the default action. Actions run on the main
thread and must check `context.generation` before applying an edit.

### 7.4 Entry and per-segment library binding

```gdscript
class_name TextKitLibraryBinding
extends RefCounted

var kind: StringName = &""
var segment_index: int = -1      # -1 = any segment of this kind
var library: TextKitLibrary = null
var priority: int = 0

func matches(token: TextKitToken) -> bool:
	if kind != &"" and token.kind != kind:
		return false
	if segment_index >= 0 and token.segment_index != segment_index:
		return false
	return true
```

Resolution order: exact `(kind, segment_index)` > `(kind, -1)` >
`descriptor.libraries[kind]` > none. This is what makes a path field bind
position 0 to `{mode, territory, faction}`, position 1 to `{authored}`, and
position 2 to the slug library.

### 7.5 Descriptor fields and typed collections

The descriptor (§6.2) uses typed arrays and typed dictionaries where the
element type is fixed. Magic strings are replaced by constants:

```gdscript
class_name TextKitTokenKind
extends RefCounted

const PATH_SEGMENT: StringName = &"path_segment"
const LIST_ITEM: StringName = &"list_item"
const WORD: StringName = &"word"
const EXPRESSION: StringName = &"expression"
const JSON_KEY: StringName = &"json_key"
const JSON_VALUE: StringName = &"json_value"
```

```gdscript
class_name TextKitDiagnosticCode
extends RefCounted

const UNKNOWN_VALUE: StringName = &"unknown_value"
const MISSING_SEGMENT: StringName = &"missing_segment"
const INVALID_SLUG: StringName = &"invalid_slug"
const INVALID_JSON: StringName = &"invalid_json"
const TOO_MANY_TOKENS: StringName = &"too_many_tokens"
const VALIDATOR_FAILED: StringName = &"validator_failed"
```

### 7.6 Edit and edit plan

```gdscript
class_name TextKitEdit
extends RefCounted

var span: TextKitSpan = TextKitSpan.new()
var replacement: String = ""
var expected_generation: int = -1
var label: String = ""
```

```gdscript
class_name TextKitEditPlan
extends RefCounted

var edits: Array[TextKitEdit] = []
var expected_generation: int = -1

func is_valid_for(generation: int) -> bool
func apply_to_text(text: String) -> String
func sort_descending() -> void
```

Tokenizers provide `plan_replace()`, `plan_insert_after()`, and
`plan_remove()` returning `TextKitEditPlan`. The convenience
`replace_token()`, `insert_after()`, and `remove_token()` methods may return a
new string for headless use; the UI always applies a plan through the backend
so spans, caret, and undo stay coherent.

---

## 8. Tokenizers

### 8.1 Base contract

```gdscript
class_name TextKitTokenizer
extends RefCounted

func get_id() -> StringName
func get_kinds() -> Array[StringName]
func tokenize(text: String, generation: int = 0) -> TextKitTokenization
func plan_replace(token: TextKitToken, replacement: String) -> TextKitEditPlan
func plan_insert_after(token: TextKitToken, fragment: String) -> TextKitEditPlan
func plan_remove(token: TextKitToken) -> TextKitEditPlan
func validate_config() -> Array[String]
```

Tokenizers are pure, deterministic, and stateless. They never touch the scene
tree or the clock. `validate_config()` reports configuration errors before a
field is created. Invalid input produces a `TextKitTokenization` with `error`
set and a best-effort token list; it never crashes.

### 8.2 Path tokenizer

| Property | Rule |
|---|---|
| Separator | `.` (configurable) |
| Example | `mode.authored.race_variant` |
| Kind | `path_segment` |
| Empty segments | Preserved as empty tokens with a `missing_segment` diagnostic; `a..b` is not silently collapsed |
| Leading/trailing separators | Preserved; diagnostic, not truncation |
| Whitespace | Preserved; the token span excludes surrounding whitespace unless the host configures trimming |
| Segment index | 0-based position |

### 8.3 CSV tokenizer

| Property | Rule |
|---|---|
| Separator | `,` by default; `;` configurable |
| Example | `crusher, current` |
| Kind | `list_item` |
| Quoting | Double-quoted items preserve commas and escaped quotes; a quoted item round-trips |
| Whitespace | Surrounding whitespace is preserved; replacing `b` in `"a,  b,c"` does not collapse the spaces around `a` or `c` |
| Empty items | Preserved and diagnosed; no silent deletion |
| Duplicates | Allowed unless a validator forbids them; stats report the count |

If a consumer's vocabulary can contain commas, quoting is required; the
tokenizer does not guess.

### 8.4 Word tokenizer

| Property | Rule |
|---|---|
| Separator | Whitespace |
| Example | `race condition` |
| Kind | `word` |
| Use | Simple whitespace-delimited vocabularies and argument hints |
| Not for | Breakpoint conditions/watch expressions (`a.b(c, "x")`), which need an expression tokenizer |

### 8.5 Expression tokenizer (deferred/host-supplied)

A word tokenizer is not sufficient for expressions. It cannot distinguish
identifiers, member access, calls, string literals, operators, or error spans.
For breakpoint conditions and watch expressions, the host supplies a tokenizer
that implements the `TextKitTokenizer` contract, or a future companion proposal
defines an expression scanner/grammar. TextKit owns the token/diagnostic/popup
contract; it does not own a general expression parser in the first release.

If a host uses a word tokenizer on an expression field, it must accept the
limitation and must not claim expression-aware diagnostics.

### 8.6 JSON tokenizer (later milestone)

JSON support is keys and scalar values only. It does not re-serialize nested
structures. The tokenizer must:

- preserve raw text and key order;
- honor string escapes (`\"`, `\\`, `\uXXXX`) when finding spans;
- replace a string value with correctly escaped text;
- diagnose invalid JSON without rewriting it;
- never reformat numbers, whitespace, or object layout.

JSON fields are staged after path/CSV fields because the first-release pain is
solved without them.

### 8.7 Unicode, grapheme, and offset mapping

- Offsets are code-point indices, matching `String` and `TextEdit` columns.
- `TextKitTextMap` converts offset ↔ logical line/column and normalizes CRLF/CR
  to LF the way `TextEdit` does.
- Tokens snap to grapheme boundaries before edits. Emoji, combining marks, and
  CJK text can span multiple columns; the UI grapheme helper uses
  `get_next_composite_character_column()` /
  `get_previous_composite_character_column()` rather than assuming one column
  per code point.
- Tabs count as one column for `TextEdit` positions; visual geometry comes from
  the control, not from hardcoded character widths.
- RTL/bidi runs are measured through the text server/control; see §14.5.

### 8.8 Determinism and round-trip

- Fuzzy ranking tie-break: score, then exact-case match, then lexicographic,
  then insertion order. Stable sort.
- Case sensitivity is explicit in the descriptor; never lower-case a token
  silently.
- Dictionary iteration order is not a contract; sort where order matters.
- Numbers and JSON key order are never reformatted.
- Property tests: random strings with separators, quotes, escapes, and Unicode;
  `tokenize -> concat(tokens+gaps)` equals raw; `plan -> apply -> re-tokenize`
  equals expected; remove is idempotent; spans are valid and non-overlapping.

---

## 9. Libraries and suggestions

### 9.1 Static and dynamic sources

`TextKitArrayLibrary` wraps a static `Array[String]`, `Array[TextKitEntry]`, or
`Dictionary`; `TextKitCallableLibrary` wraps a host callable. The base
`TextKitLibrary` supports both. `TextKitEntry` is defined in §6.3.

### 9.2 Sync vs async

- Sync libraries are bounded (target 10k candidates, max 50k before prefilter)
  and must not block beyond the budget.
- Async libraries return a request id from `request_suggest()` and deliver
  `suggestions_ready(request_id, entries)` later. The field/popup ignores stale
  ids and cancels on close/text change/focus loss/exit.
- One active request per field; providers marshal to the main thread.
- Timeouts are host-configured; on timeout the popup shows a non-blocking error
  row and keeps the current text.

### 9.3 Per-segment binding

Libraries are bound by `TextKitLibraryBinding` (§7.4), not only by token kind.
Resolution order is exact `(kind, segment_index)` > `(kind, -1)` >
`descriptor.libraries[kind]` > none. The appendix shows a path field with
different libraries per segment.

### 9.4 Ranking, dedupe, MRU, caps

Suggestions are:

- filtered by the current token prefix (not the whole field);
- scored by exact prefix > word-boundary prefix > substring > fuzzy edit
  distance (`TextKitFuzzy`);
- de-duplicated by `value` (case-sensitive by default);
- MRU-boosted from the history store when enabled;
- grouped by `category` in the popup;
- capped (target 20, max 50 entries) with a "more…" row.

### 9.5 One default entry

If a library has exactly one valid entry and the token is empty, the popup shows
that one entry as a non-actionable default chip. This behavior has a dedicated
test; it must not auto-insert without an explicit accept.

---

## 10. Actions and the popup

### 10.1 Default actions

Opening a token (chevron click, `Ctrl+Space`, or keyboard navigation) builds an
action list for that token kind. Default actions:

| Action | Behavior |
|---|---|
| `substitute` | open the fuzzy suggestion list for the token span |
| `insert` | insert a library entry at the caret/token end |
| `remove` | delete the token and clean up its separator |
| `inspect` | show token metadata / library description |
| `link` | open the token's source reference (see §13.1) |
| `compare` | compare this field against a linked field |
| `stats` | show field statistics (see §13.3) |

Designers add domain actions through the descriptor, for example
`"mode_id": [open_related_territory, copy_id]`. Actions are plain callbacks so
the component never needs to know about game types.

### 10.2 Custom actions and context

`TextKitAction.callback(context) -> bool`; `enabled_when(context) -> bool`
controls menu enablement; `order` controls sorting. The context (§7.3) exposes
the field, token, descriptor, raw text, and generation. Duplicate action ids are
a descriptor error. Default and custom actions merge by id; a custom action with
the same id overrides the default.

### 10.3 Popup state machine and ownership

The popup has explicit states: closed, actions, suggestions-loading,
suggestions-ready, empty, error, and one-default-entry. Transitions:

- open on chevron click, `Ctrl+Space`, or keyboard token activation;
- typing continues to filter while open;
- arrows move, `Enter` accepts, `Esc` closes, `Ctrl+Tab` or `Alt+Left/Right`
  cycles categories (`Tab` alone is focus traversal, not category cycling);
- close on focus loss, field scroll, resize, `Esc`, or accepting an action;
- a stale generation cancels the pending edit and re-opens on the current token.

`TextKitPopup` extends `PopupPanel`, which is a `Window`, not a `Control`.
Consequences:

- its position uses viewport/global coordinates, so the anchor rect must be
  transformed from the field's local space;
- it is an embedded subwindow by default and draws on the subwindow canvas
  (layer 1024), above normal CanvasLayers; if a game HUD uses a layer above
  1024, it can draw above the popup, and `embed_subwindows = false` produces a
  native OS window;
- it captures focus/input while open; `exclusive` requires `transient` and
  blocks the parent, so do not use `exclusive` unless the host wants modal
  behavior;
- `mouse_filter` is a `Control` concept and does not apply to the popup window;
- clamp the anchor to the viewport and flip above/below the token when needed.

The popup is owned by the field and freed with it. A `TextKitSuggestionController`
can drive suggestions for a host control that is not a `TextKitField` (for
example the console input) without copying the popup logic.

### 10.4 Keyboard, mouse, and native completion

- Clicking token text places the caret; clicking the chevron or `Ctrl+Space`
  opens the menu.
- The field remains fully typeable; suggestions are additive, never modal.
- The overlay ignores drag-select outside token affordances.
- Every action is keyboard-reachable; document the map.
- TextKit owns the popup. Disable `CodeEdit.code_completion_enabled` and
  `symbol_lookup_on_click` by default so there are not two competing
  completions. A host that explicitly wants native completion must choose one
  owner per shortcut and disable the other.

---

## 11. Validation

### 11.1 Validator contract and context

See §6.4. `validate(tokens, context)` is pure with respect to text; `context` is
typed and read-only. `validate_commit(text, context)` is for whole-value rules
that do not need tokens. Validators declare `get_order()` and stable diagnostic
codes; the field sorts by order and deduplicates by `(code, span)`.

### 11.2 Provided validators

- **Vocabulary** — token must exist in its library; emits `ERROR` plus a
  "did you mean" quickfix from the fuzzy ranker.
- **Grammar** — segment count, allowed kinds per position, required prefix
  (for example `mode.`), character rules for slugs.
- **Cross-field** — compares a token against another field or registry
  (`status == available` requires a runtime-supported id; `home_faction` must
  exist in the faction registry). It reads the other field's committed
  value/last diagnostics and never calls `validate()` recursively.
- **Custom callable** — a project-specific rule with the same contract.

### 11.3 When validation runs

- On commit: focus-out, `Enter`, and token substitution.
- On explicit `validate()` from the host form's VALIDATE button.
- Never mid-token on every keystroke; an incomplete token is not an error.
- Optional debounce (default 250 ms) after typing stops, applied only to
  **committed** tokens.
- Hidden fields and fields without focus do no validation work.

This avoids "squiggle noise" while typing and keeps validation cheap.

### 11.4 Blocking errors and form integration

`ERROR` means the value cannot be loaded or validated by the owning system.
When `descriptor.block_on_error` is true, the field exposes
`has_blocking_errors()` and emits `blocking_state_changed(blocked)`. The
containing form refuses save/export and may show the first blocking diagnostic.
The field never forces a revert or steals focus on error.

### 11.5 Diagnostic codes, dedupe, and failure behavior

- Stable codes live in `TextKitDiagnosticCode`; message text is not a contract.
- Diagnostic order is validator order, then span start, then code.
- Deduplicate identical `(code, span, severity)` diagnostics.
- Cap diagnostics per field (target 32, max 128) and report a `diagnostics_capped`
  info row rather than dropping silently.
- A validator that throws/returns null yields one `validator_failed` error; the
  field keeps the last good diagnostics and does not crash.

---

## 12. History

### 12.1 Opt-in model and ownership

History is **opt-in**. `history_key = &""` (the default) disables persistence.
A non-empty key enables it; fields that share a key share one MRU list.

The host owns the `TextKitHistoryStore` (or uses a lazy store supplied by the
host package). There is no global autoload. The field records only committed,
valid, non-sensitive values. The store is separate from the console's command
history (`user://xebug_history.json`); TextKit does not reuse or migrate console
history.

### 12.2 Schema, caps, flush, migration

- Path: `user://textkit/history.json` (host-overridable).
- Schema: `{ "schema": 1, "entries": { "<key>": [ { "value": "...", "time": 0 } ] } }`.
- Caps: 64 entries per key, 2048 global; MRU order; timestamps are display-only
  and do not affect ranking (or inject a clock for deterministic tests).
- Flush is debounced (500 ms) and coalesced; one writer per store.
- Atomic write (temp + rename) where the platform allows; a corrupt/truncated
  file is discarded, not fatal.
- Future schema versions migrate additively; unknown fields are preserved.

### 12.3 Privacy and redaction

- History is opt-in, project-scoped, and never logged or sent over a debug
  channel unless explicitly requested.
- `descriptor.sensitive = true` disables recording and redacts debug output.
- `textkit.history <key>` prints redacted values by default; `--reveal` is
  required to show raw values and should be treated as a deliberate action.
- No secret detection is attempted; hosts with sensitive fields must use an
  empty `history_key` and `sensitive = true`.

### 12.4 Relationship to console history

TextKit history is field-value history, not command recall. The console keeps
its own history. If the console later uses TextKit suggestions, it may opt into
a TextKit history key for argument recency, but that is a separate host decision.

---

## 13. Links, comparison, and statistics

### 13.1 Links

```gdscript
class_name TextKitLink
extends RefCounted

var kind: StringName = &"resource"   # resource | registry | file | url
var target: String = ""
var line: int = -1
var column: int = -1
var label: String = ""
var metadata: Dictionary[StringName, Variant] = {}
```

`TextKitLinkModel` resolves a token through the descriptor's host-supplied
`link_resolver`. Core never opens a link. Allowed schemes are host-configured;
the default resolver rejects unknown schemes rather than shelling out or
opening arbitrary paths. Debug builds may open the target in the editor; game
builds reveal it in a library panel.

### 13.2 Comparison

`TextKitCompare` takes two fields (or a field and a library/registry) and
produces a token-span diff:

```
{ "same": [...], "missing": [...], "extra": [...], "conflicts": [{span, message}] }
```

Set vs sequence semantics are explicit in the call; duplicates are reported, not
silently collapsed; normalization is opt-in and never applied to raw text.
Comparison is read-only.

### 13.3 Statistics

`TextKitStats` computes:

- cheap token stats on every tokenization: token count, unique tokens,
  duplicate count, per-kind distribution;
- validation-dependent stats on commit or on demand: vocabulary coverage
  (`known / total`), invalid token count by severity, per-library distribution.

Cheap stats never run validators. Coverage/invalid stats reuse the last
validation result rather than re-validating every keystroke.

---

## 14. Presentation and interaction

### 14.1 Field facade and backends

`TextKitField` is a `Control` that owns:

- an internal `TextKitTextBackend` (v1: `TextKitCodeEditBackend`);
- a `TextKitOverlay` child;
- a `TextKitPopup` window child;
- debounce/request state.

The backend interface isolates the field logic from the control:

```gdscript
class_name TextKitTextBackend
extends RefCounted

signal text_changed()
signal caret_moved()
signal selection_changed()
signal scroll_changed()
signal focus_entered()
signal focus_exited()

func get_text() -> String
func set_text(value: String) -> void
func get_caret() -> int
func get_selection() -> TextKitSpan
func apply_edit_plan(plan: TextKitEditPlan) -> bool
func get_rect_for_span(span: TextKitSpan) -> Array[Rect2i]
func grab_focus() -> void
func is_editable() -> bool
func set_editable(value: bool) -> void
```

`TextKitCodeEditBackend` is the only v1 backend. It provides
`get_rect_at_line_column()`, `begin_complex_operation()` /
`end_complex_operation()`, and a reliable undo stack. A `LineEditBackend` is
deferred; `LineEdit` exposes no character-to-pixel API and no public
`undo()`/`redo()`, so it cannot satisfy the diagnostics/undo contract without
extra work.

`TextKitLineField` is a convenience subclass of `TextKitField` that applies
single-line defaults to the same CodeEdit backend: no newline insertion, wrap
off, caret multiple off, context menu off, tab input off, gutters/folding off,
completion off, horizontal scrollbar policy chosen by the host, and
paste/drop/`set_text` sanitization. It is **not** a `LineEdit` subclass.

### 14.2 LineEdit parity adapter and deferred backend

The public API is TextKit-native. It is not a `LineEdit` mirror because
`TextEdit`/`CodeEdit.text_changed` has no argument and cannot be redeclared, and
there is no native `text_submitted`. For migration, `TextKitFieldAdapter`
exposes:

```gdscript
signal text_changed(new_text: String)
signal text_submitted(new_text: String)

func get_control() -> Control
func set_text(value: String) -> void
func get_text() -> String
```

The adapter synthesizes `text_submitted` from Enter handling and rejects
multi-line input at its boundary. It is optional; new code uses the TextKit
signals.

A `LineEditBackend` is a future option only if a host needs the lighter control
and accepts the loss of token geometry/undo. It must pass a parity test before
it ships. The release fallback (plain `LineEdit` when TextKit is absent) is a
host-side factory (§16.2), not a TextKit backend.

### 14.3 Diagnostics overlay and geometry

Diagnostics render in a `TextKitOverlay` child `Control` positioned over the
field. Do not rely on native `LineEdit`/`CodeEdit` decorations; they cannot draw
arbitrary range underlines from GDScript. A GDScript `_draw()` override on
`CodeEdit` also runs after native painting and is a valid alternative, but the
overlay child is preferred because it keeps the field's painting untouched and
is easier to layer with the popup.

The overlay:

- uses `get_rect_at_line_column()` per grapheme and unions the rects across the
  token span;
- groups rects by `get_line_wrap_index_at_column()`;
- clips rects when the line is offscreen (`-1` position) and handles scroll;
- draws a 2 px wavy/solid underline colored by severity;
- draws a small gutter/margin marker for `ERROR`;
- draws a dotted underline + chevron affordance on openable tokens;
- ignores mouse input except on the affordance hit rect;
- repaints on text change, caret move, scroll, resize, theme change, and font
  change; no `_process` polling.

`get_rect_at_line_column()` returns a local, per-grapheme rect with `y` at the
top of the line; it is not a span API and it returns `-1` for offscreen lines.
The geometry utility must do the union/wrap/clip work explicitly.

### 14.4 Theme integration

Use Godot `Theme` custom items on `TextKitField` (`textkit/…` colors, underline
widths, popup row heights) plus a thin `TextKitTheme` defaults provider. Do not
build a parallel theming system. The original non-goal "no layout/theming system
beyond what the fields need" still holds; `TextKitTheme` only supplies defaults
and resolves font/color fallbacks.

### 14.5 Accessibility, i18n, RTL, and IME

- Keyboard map: focus, token navigation, open, select, accept, close,
  next/previous category. `Tab` alone is focus traversal; use `Ctrl+Tab` or
  `Alt+Left/Right` for categories.
- Accessibility metadata: `accessibility_name`, `tooltip_text`, focus order.
  Severity is not color-only; use an icon/pattern and text.
- i18n: diagnostics use `message_key` + `message_args` with an English
  `message` fallback; action labels use translation keys; no hardcoded English
  in core.
- RTL/bidi: respect `Control.layout_direction` and text-server direction; anchor
  the popup at the logical start/end; test Arabic/Hebrew.
- IME: suppress token affordances/diagnostics during composition; commit on
  composition end; do not rewrite the composing text.
- High contrast/reduced motion: theme variants; no required animation.

### 14.6 Undo/redo and edit application

- `TextKitUndoScope` applies an edit plan as one step on `CodeEdit` using an
  outer complex operation.
- `LineEdit` has no public `undo()`/`redo()`; the only public trigger is
  `menu_option(MENU_UNDO/MENU_REDO)`. The adapter/fallback documents this and
  never claims full undo parity.
- `set_text()` on `LineEdit` clears its undo stack; `set_value()` on the
  TextKit field is an explicit refresh and is not expected to be undoable.
- Substitutions preserve the caret and selection where the backend supports it;
  a stale generation is rejected before any edit.

---

## 15. Host integrations

### 15.1 Xebug console

The console input is a multi-line `TextEdit` with custom Tab autocomplete and
history. It is **not** migrated in the first release. CAMPAIGN 2.8 can be
delivered later by attaching a `TextKitSuggestionController` to the existing
input, or by replacing the input after TextKit's multi-line mode, popup, and
undo behavior are proven. The console keeps its own history.

### 15.2 Xebug inspector, logger, breakpoints, and watches

- Breakpoint condition/log and watch expression fields in
  `ui/xebug_workspace_view.gd` migrate after the CodeEdit field and overlay are
  stable.
- Inspector uses `get_debug_payload()` for a read-only token/diagnostic view;
  the inspector duck-types the payload rather than importing TextKit UI.
- Logger validation events use a `textkit` channel; sensitive fields redact.
- All host field sites use a facade/factory so release builds can fall back to
  `LineEdit`.

### 15.3 Xebug module and command contract

TextKit ships its own debug surface so the component is itself debuggable.

**Pure API.** `TextKitDebugAPI` is a `RefCounted` that accepts a
`TextKitFieldRegistry` and an optional `TextKitHistoryStore` and returns
`{ok, command, message, result}` dictionaries. It has no Xebug dependency and
is included in the standalone artifact.

**Xebug bridge.** `XebugTextKitBridge` lives in
`packages/XebugCore/bridges/` and is loaded only when TextKit is present. It
creates `XebugTextKitModule` (extends `XebugModule`) and adds it to the console.
The module registers commands in `_register_commands()` and unregisters them in
`_exit_tree()` via the module base class. It does not live in `modules/`, so a
project without TextKit never parses a module that references TextKit types.

Commands (all return the `{ok, command, message, result}` contract and are
non-destructive):

| Command | Purpose |
|---|---|
| `textkit.fields` | list registered field ids and their descriptors |
| `textkit.tokens [field]` | dump tokens, spans, kinds for a field |
| `textkit.diagnostics [field]` | dump current diagnostics and quickfixes |
| `textkit.suggest <library> <prefix>` | run the fuzzy library for a prefix |
| `textkit.links [field]` | dump token link targets |
| `textkit.stats [field]` | token/coverage/invalid statistics |
| `textkit.compare <field_a> <field_b>` | token-span diff for two fields |
| `textkit.history <key> [--reveal]` | print committed history (redacted unless revealed) |
| `textkit.validate [field]` | force a validation pass and return errors |

If `[field]` is omitted, the focused registered field is used; if none is
focused, the command returns `ok: false` with a helpful message. `textkit.fields`
is the discovery command.

### 15.4 DreamEngine

DreamEngine adopts TextKit as a **plugin/library**, not an engine change. The
companion proposal at
`~/Godot/Projects/DreamEngine/proposals/integration/DREAMENGINE_TEXTKIT_INTEGRATION.md`
defines the vendor pin, optional `DreamTextKitBridge`, capability id, fallback,
and the concrete trigger for a future additive engine primitive. There is no
C++ change in this proposal.

### 15.5 Creatical

Creatical already installs the standalone Xebug addon, so it consumes the
bundled TextKit copy. The Content Editor replaces `_line()` with a
descriptor-driven `TextKitField`; no second copy is vendored while Xebug is
present. If Xebug is stripped from release builds, the editor keeps the
standalone `addons/text_kit/` or uses the host fallback factory. Because the
authoring editor is a development surface, keeping the dependency on the debug
addon is acceptable.

The hazard/tag/quirk vocabularies do not exist yet. TextKit can display
suggestions only after those lists are defined in one shared place (Creatical
constants or a vocabulary resource). This is a prerequisite for the Creatical
rollout, not for the component itself.

### 15.6 Editor vs runtime

TextKit v1 is a runtime/editor-agnostic `Control`. It does not ship an
`EditorPlugin` or an editor dock. If a host uses it in `@tool` scripts, the
host is responsible for editor-safe theme/font handling; core has no `@tool`
annotations. A future editor plugin is a separate proposal.

### 15.7 First-consumer field mapping

| Consumer | Field | Tokenizer | Libraries / validators |
|---|---|---|---|
| Xebug breakpoint panel | Condition | word/expression | symbol suggestions; grammar errors |
| Xebug watch panel | Expression | word/expression | symbol suggestions; eval errors |
| Xebug console | Command line | word | command/alias library; arg hints |
| Creatical | Mode ID | path | segment libraries `{mode,territory,faction}`, `{authored}`, slug; grammar |
| Creatical | Territory ID | path | `{territory}`, `{authored}`, slug; grammar |
| Creatical | Faction ID | path | `{faction}`, `{authored}`, slug; grammar |
| Creatical | Hazards / Hazard pool | CSV | hazard library (must be defined) |
| Creatical | Terrain tags | CSV | tag library (must be defined) |
| Creatical | Scoring quirks | CSV | quirk library (must be defined) |
| Creatical | Home faction | word | faction registry; cross-check |
| Creatical | Home territories | CSV | territory registry; only-if-set cross rule |
| Creatical | Part access / Proficiency | JSON | JSON tokenizer (M5), shape validator |
| Creatical | Legal mods / AI bias | JSON | JSON tokenizer (M5), `LEGAL_MOD_KEYS` validator |

Notes:

- The Xebug condition/watch rows need an expression tokenizer or a
  host-supplied equivalent; the word tokenizer is only a first-release
  placeholder for simple fields.
- The console row is a suggestion-controller integration (CAMPAIGN 2.8), not a
  field replacement in the first release.
- JSON rows are staged after path/CSV; they are not first-release blockers.
- The hazard, tag, and quirk vocabularies do not exist yet. Suggestions require
  those lists in one shared place (Creatical constants or a vocabulary
  resource).

---

## 16. Packaging, rollout, and migration

### 16.1 Artifacts and one-copy enforcement

P-005 is the canonical packaging document. Summary:

- `dist/textkit-standalone/addons/text_kit/` — core + UI + tests + debug API;
- Xebug standalone embeds one copy under `text_kit/`;
- Dream bundle embeds one copy under `internal/text_kit/`;
- Dream adapter carries no TextKit;
- a project may install at most one copy;
- `check_project.sh` (or a `test_matrix.sh` row) rejects a project with both
  `addons/text_kit/` and a bundled copy;
- `xebug.capabilities` reports `textkit_version` and
  `textkit_install` (`bundled | standalone | absent`).

### 16.2 Fallback factory and feature detection

The host factory returns a `LineEdit`-shaped facade when TextKit is absent. It
must not contain a hard `TextKitField` reference in a project without TextKit.
Detect with `ProjectSettings.get_global_class_list()` or
`ResourceLoader.exists(path)` + `load()`, and cache the result. Do not use
`ClassDB.class_exists()` for GDScript classes.

### 16.3 Creatical migration

1. Mode ID / Territory ID / Faction ID path fields.
2. Hazards, Terrain tags, Scoring quirks, Home territories CSV fields.
3. JSON fields after the JSON tokenizer (M5).

Keep the old `_line()` helper behind the factory until each field is validated.
Raw text is the saved value; no data migration is needed.

### 16.4 Existing LineEdit field migration

Use `TextKitFieldAdapter` when a handler expects
`text_changed(new_text)`/`text_submitted(new_text)`. Migrate breakpoint
condition, logpoint, and watch fields first; migrate the console input last.
Keep the old path behind a feature flag/factory so release builds and rollback
are safe.

### 16.5 Install, docs, license, and versioning

Each package ships `README.md` (install, one-copy warning, quick start,
limitations, supported Godot version), `TEXTKIT_AUTHORING.md` (descriptor,
tokenizer, validator, action, async library, history, theming, debug, testing,
fallback), `CHANGELOG.md` with the versioning policy, API doc comments, and
examples. TextKit has an independent semver
(`TextKitVersion.VERSION` and `VERSION`); `BUILD_INFO.json` and
`textkit_install.json` carry `textkit_version` and the source commit. Xebug
declares `TEXTKIT_MIN_VERSION` and the bridge disables itself with a warning if
the installed version is older.

### 16.6 Test matrix

See §20 for suites and P-005 for the CI matrix. Required rows: TextKit-only,
Xebug standalone with TextKit, Xebug without TextKit, Dream bundle, Dream
adapter, duplicate-copy negative, editor import vs runtime, TextKit absent
fallback.

---

## 17. Non-goals

- Not a general application UI framework; no layout/theming system beyond what
  the fields need.
- No automatic rewriting of tokens; no "smart" normalization without an
  explicit edit.
- No multi-caret token editing in the first release.
- No full JSON re-serialization; JSON support is key/value tokenization for
  validation and suggestions only.
- No general expression parser in TextKit core; expression fields use a
  host-supplied tokenizer or a future companion proposal.
- No network-backed libraries in core; dynamic providers are host-supplied.
- No async validation in the first release; validation is commit/debounced.
- No editor plugin, dock, or autoload in core.
- No secret detection; sensitive fields opt out of history and redact debug
  output.
- No changes to the existing command result contract.
- No engine fork or GDExtension for TextKit; DreamEngine consumes it as a
  plugin.

---

## 18. Constraints, performance budgets, and risks

### 18.1 Constraints

- Stock Godot 4.7, GDScript only, zero external dependencies.
- Core (`model/`, `tokenize/`, `library/`, `validate/`, `history/`, `link/`,
  `runtime/`, `debug/`) must parse and test without a viewport and without
  `Control`/`Node`.
- `class_name` must not collide with Xebug or game classes. `TextKit*` is
  currently unused in Xebug and DreamEngine at the time of writing.
- Adding TextKit must not regress the existing suite (158 tests at the time of
  writing; the suite count lives in `planning/BACKLOG.md` and
  `docs/ARCHITECTURE.md`) or the standalone artifact size gate (if one is
  added).
- No `:=` type inference; explicit types and return annotations everywhere,
  matching repository style.
- One-copy rule enforced in artifacts and installed projects (P-005).

### 18.2 Performance budgets

Targets and generous maximums (per the project's measurable-constraint rule):

| Operation | Target | Max | Degradation |
|---|---|---|---|
| Tokenize 1k chars | 0.5 ms | 2 ms | coalesce/debounce 16–50 ms; cap field length |
| Tokenize 32k chars | 8 ms | 32 ms | disable tokens, show warning |
| Fuzzy rank 10k candidates | 2 ms | 8 ms | prefilter by prefix; cap candidates |
| Validation per commit | 4 ms | 16 ms | skip optional validators; cap diagnostics |
| Overlay draw | 1 ms | 4 ms | draw only visible spans; no per-token nodes |
| History write | 1 ms | 5 ms | debounce 500 ms; single writer |
| Popup entries | 20 | 50 | truncate with "more…" |
| Tokens per field | 256 | 1024 | `too_many_tokens` diagnostic |
| Field length | 4k chars | 32k chars | diagnostic/reject with message |

Rules: coalesce tokenization, never validate every keystroke, no `_process`
polling, no per-token `Control` nodes, no full-library scan before prefix
filtering, no unbounded fuzzy distance.

### 18.3 Risks

| Risk | Mitigation |
|---|---|
| Scope balloons into a full editor | Build M0–M6 for breakpoints + one Creatical field first; generalize only after the seam holds |
| Squiggle geometry drifts with theme/font | Use `get_rect_at_line_column()` + font metrics; span union/wrap/clip; scene tests |
| Popup vs caret click conflict | Separate chevron affordance from caret placement; `Ctrl+Space` path |
| Popup is a Window, not a Control | Anchor in global coords; handle embedded/native subwindows, focus, clamping, HUD layers above 1024 |
| Validation noise mid-typing | Commit-only and debounced validation; incomplete tokens are not errors |
| Large libraries stall the frame | Sync bounds + async request ids/cancel + candidate caps |
| Stale token/async result edits wrong span | Generation checks; cancel on text/focus/close/exit |
| Duplicate `class_name` across addons | One-copy rule in artifacts and installed projects; P-005 gates |
| History leaks sensitive values | Opt-in key, `sensitive` flag, redaction, no logging |
| LineEdit undo/geometry limitations | CodeEdit backend first; LineEdit only as fallback; document limitations |
| RTL/IME geometry mistakes | Text-server/control geometry; grapheme snapping; RTL/IME tests |
| Two-backend maintenance | Defer LineEdit backend until a proven need; one backend in v1 |
| Test matrix cost grows | One-copy check is fast and deterministic; Godot import rows are the slow outer layer |

---

## 19. Milestones

| ID | Milestone | Output | Exit |
|---|---|---|---|
| M0 | Model + tokenizers | `core/model/`, `core/tokenize/` | Round-trip property tests for path/CSV/word; spans/gaps/generation |
| M0.5 | Isolation + package skeleton | `packages/TextKit/`, standalone artifact, one-copy checks | TextKit-only import/test with no Xebug/Dream; duplicate-copy negative fails |
| M1 | Field facade + CodeEdit backend + registry | `ui/textkit_field.gd`, `textkit_code_edit_backend.gd`, `textkit_line_field.gd`, `textkit_field_registry.gd` | Scene-safe construction; editable field; tokens exposed; `text_changed`/`text_submitted` parity via signals; registry weak refs |
| M2 | Diagnostics overlay + geometry | `ui/textkit_overlay.gd`, `textkit_span_geometry.gd`, `core/runtime/textkit_text_map.gd` | Error/warning spans at correct rects; wrap/offscreen handling; no input regressions |
| M3 | Libraries + popup (sync first) | `core/library/`, `ui/textkit_popup.gd` | Fuzzy substitution; per-segment bindings; keyboard-first; native completion disabled; async contract defined |
| M4 | Validators + quickfixes | `core/validate/` | Vocabulary/grammar/cross errors; one-click repairs; block-on-error; LineEdit backend decision |
| M5 | JSON tokenizer + links/stats | `core/tokenize/textkit_json_tokenizer.gd`, `core/link/` | JSON key/value diagnostics; token stats; link resolver |
| M6 | History + debug API + Xebug bridge | `core/history/`, `core/debug/`, `packages/XebugCore/bridges/` | Opt-in history; `textkit.*` commands; inspector payload; no TextKit reference when absent |
| M7 | First customers | breakpoint/watch/console + Creatical editor | Both consumers on the same classes; fallback factory proven |

M0–M6 are implemented; M7a (Xebug consumer + fallback factory) is implemented; Creatical integration and the console input remain. The console input is last.
M0 is implemented (2026-11-11): `packages/TextKit/core/` plus a 43-test headless
suite in `packages/TextKit/tests/`, run by `tools/test_textkit.sh`.
M0.5 is implemented (2026-11-11): `dist/textkit-standalone`, embedded copies in
the Xebug standalone and Dream bundle, isolation/class-ownership/marker checks,
the `--installed-project` one-copy gate, and matrix rows for standalone,
no-TextKit, and duplicate-copy rejection.
M1 is implemented (2026-11-11): `TextKitDescriptor`, `TextKitField`,
`TextKitLineField`, `TextKitTextBackend`/`TextKitCodeEditBackend`, and
`TextKitFieldRegistry`; 63 headless tests cover scene-safe construction, tokens,
signals, single-line defaults, descriptor validation, and weak refs.
M2 is implemented (2026-11-11): `TextKitTextMap`, `TextKitGraphemeMap`,
`TextKitSpanGeometry`, `TextKitOverlay`, field diagnostics (`set_diagnostics`,
`diagnostics_changed`, `has_blocking_errors`), and overlay redraw on
text/caret/scroll/resize/theme changes; 84 headless tests.
M3 is implemented (2026-11-11): `TextKitEntry`, `TextKitLibrary`,
`TextKitArrayLibrary`, `TextKitCallableLibrary`, `TextKitFuzzy`,
`TextKitLibraryBinding`, `TextKitPopup`, field suggestion/substitution
(`open_suggestions`, `open_token_at`, `apply_edit_plan`, `set_library`),
per-segment bindings, keyboard navigation, popup states/actions/category
cycling, anchor/clamp helpers, native completion disabled, and the async
request/cancel contract; 128 headless tests.
M4 is implemented (2026-11-11): `TextKitValidator`, `TextKitValidationContext`,
vocabulary/grammar/cross/callable validators, `TextKitDiagnosticCode`, ordered
field validation with host-diagnostic merge, dedupe/caps, `validation_failed`,
block-on-error, and quickfix generation/application via `TextKitEditPlan`;
185 headless tests. **LineEdit backend decision:** CodeEdit remains the only v1
TextKit backend; `LineEdit` is a host-side fallback only, and a TextKit
`LineEditBackend` stays deferred because `LineEdit` has no public
character-to-pixel geometry and no public undo/redo.
M5 is implemented (2026-11-11): `TextKitJsonTokenizer` (keys/scalars, escapes,
invalid JSON, quoted replacements), `TextKitLink`/`TextKitLinkModel`,
`TextKitCompare`, `TextKitStats`, and field `get_link`/`get_links`/`get_stats`;
212 headless tests.
M6 is implemented (2026-11-11): `TextKitHistoryStore` with opt-in field history
(commit recording, per-key/global caps, sensitive skip, corrupt-file recovery),
`TextKitDebugAPI`, `XebugTextKitBridge`/`XebugTextKitModule` with `textkit.*`
commands, library/link adapters, and conditional bridge loading; 225 TextKit
tests and 276 Xebug tests.
M7a is implemented (2026-11-11): `TextKitFieldFactory` config-driven creation,
the `XebugTextField` facade and `XebugTextFieldFactory` LineEdit fallback, and
migration of the Xebug breakpoint condition/log and watch expression fields;
229 TextKit tests and 285 Xebug tests, including the no-TextKit fallback row.
Creatical project integration and console input remain (M7b).

---

## 20. Test plan and CI matrix

### 20.1 Headless suites (no viewport)

Added to `packages/TextKit/tests/` and run by the TextKit runner:

- `textkit_tokenizer_test.gd` — round-trip, spans, gaps, separators, Unicode,
  empty/duplicate tokens, CSV whitespace/quoting, path empty segments, JSON
  escapes.
- `textkit_library_test.gd` — prefix/substring/fuzzy ranking, tie-break,
  dedupe, MRU boost, provider contract, async request id/cancel/timeout,
  one-default-entry.
- `textkit_validate_test.gd` — vocabulary/grammar/cross diagnostics,
  severities, quickfix spans, block-on-error, purity, null/error handling,
  dedupe/caps.
- `textkit_history_test.gd` — opt-in, cap, MRU, corrupt-file recovery, atomic
  flush, redaction, schema migration.
- `textkit_stats_test.gd` — counts, coverage, duplicates, cheap vs
  validation-dependent.
- `textkit_text_map_test.gd` — offset ↔ line/column, CRLF normalization,
  trailing lines, grapheme snapping.
- `textkit_debug_api_test.gd` — pure `{ok, command, message, result}` contract.
- `xebug_textkit_module_test.gd` — registration/unregistration lifecycle,
  command contract, field addressing, redaction (host suite, Xebug present).

### 20.2 Negative, property, and fuzz

- null/absent descriptor; descriptor without tokenizer; invalid binding;
  duplicate action ids; duplicate field ids.
- tokenizer returns out-of-range/overlapping spans; empty text; only
  separators; `max_tokens` exceeded; library returns wrong type; async never
  responds; history corrupt; field freed with pending request; descriptor
  swapped mid-flight; stale token/quickfix; cross-field cycle; validator
  returns null; invalid action callback; invalid link scheme.
- Seeded property tests: random path/CSV/word/expression/JSON strings with
  separators, quotes, escapes, emoji, combining marks, CJK, RTL; 1000 iterations
  per tokenizer.

### 20.3 Scene-level

- Overlay geometry under theme/font/DPI changes; wrapped lines; scroll.
- Popup anchoring, clamping, embedded vs native subwindow, focus loss.
- Click-vs-caret; drag-select; undo/redo after substitution; stale generation.
- Keyboard: `Ctrl+Space`, `Ctrl+Tab`, Enter, Esc, arrows, IME composition.
- RTL/bidi and high-contrast themes.

### 20.4 CI matrix

| Row | Purpose |
|---|---|
| `textkit-standalone` | Import/test with no Xebug/Dream; isolation grep |
| `xebug-standalone` | TextKit bundled; debug bridge and command tests |
| `xebug-no-textkit` | TextKit absent; fallback factory parses/runs; no TextKit bridge |
| `dream-bundle` | Self-contained Dream artifact; TextKit test runner |
| `dream-adapter` | Adapter + Xebug core; no second TextKit copy |
| `duplicate-textkit` (negative) | `check_project.sh` must fail when both copies exist |
| `editor-import` | Editor import and runtime both parse cleanly |

Performance smoke: assert the budgets in §18.2; assert no per-keystroke
validation on hidden fields. Coverage target: 80% lines for core; 100% of
tokenizer edge cases in the tables.

---

## 21. Open questions and decision log

### 21.1 Decisions made in this revision

| Decision | Choice |
|---|---|
| Package location | `packages/TextKit/` first-class |
| Field control | `Control` facade around a `CodeEdit` backend |
| LineEdit | Host fallback only; TextKit `LineEditBackend` deferred |
| Suggestions | TextKit popup owns suggestions; native completion disabled by default |
| Descriptor type | `RefCounted` in v1; `.tres` adapter later |
| History | Opt-in, host-owned/lazy store, separate from console history |
| Async libraries | Request ids, cancellation, one active request per field |
| Field registry | Host-owned weak-ref registry; `descriptor.field_id` opt-in |
| Expression grammar | Host-supplied or future companion; not core v1 |
| Console input | Separate Xebug UI task; console suggestions last |
| Standalone artifact | Ship `textkit-standalone` in the same release; P-005 is the isolation proof |
| DreamEngine | Plugin-first; no engine change now |
| `@tool`/editor usage | Runtime-only v1; editor usage is a later host decision |
| i18n | Message keys + English fallback from day one |

### 21.2 Remaining questions

1. **Resolved by P-005:** the first TextKit release ships the standalone
   artifact; the artifact is the isolation proof. It is not deferred to the
   first non-debug consumer.
2. Who owns the shared hazard/tag/quirk vocabularies — a Creatical constant
   module, a vocabulary resource, or a separate content package?
3. Should `TextKitDescriptor` become a `Resource` for `.tres` presets in v2, or
   stay code-constructed?
4. Is `@tool`/editor usage required in the first release, or is runtime-only
   sufficient? (v1 assumes runtime-only.)
5. Should the console eventually replace its multi-line `TextEdit` with
   TextKit, or only attach a suggestion controller? The recommendation is the
   latter first.

These do not block M0–M2.

---

## Appendix A — Example wiring (design sketch, not final code)

```gdscript
func _build_mode_id_field() -> TextKitField:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"content_editor.mode_id"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	descriptor.token_kinds.append(TextKitTokenKind.PATH_SEGMENT)

	var segment_libraries: Array[TextKitLibraryBinding] = []
	segment_libraries.append(_binding(TextKitTokenKind.PATH_SEGMENT, 0, _root_library()))
	segment_libraries.append(_binding(TextKitTokenKind.PATH_SEGMENT, 1, _authored_library()))
	segment_libraries.append(_binding(TextKitTokenKind.PATH_SEGMENT, 2, _slug_library()))
	descriptor.library_bindings = segment_libraries

	var validators: Array[TextKitValidator] = []
	validators.append(TextKitGrammarValidator.new({"min_segments": 3, "prefix": "mode"}))
	validators.append(TextKitVocabularyValidator.new(TextKitTokenKind.PATH_SEGMENT))
	descriptor.validators = validators

	var actions: Array[TextKitAction] = []
	actions.append(_inspect_action())
	actions.append(_compare_action())
	descriptor.actions = actions

	descriptor.history_key = &"content_editor.mode_id"
	descriptor.block_on_error = true
	descriptor.freeze()

	var field: TextKitField = TextKitField.create(descriptor)
	field.text = "mode.authored.race_variant"
	field.text_changed.connect(_on_mode_id_changed)
	return field


func _binding(kind: StringName, segment_index: int, library: TextKitLibrary) -> TextKitLibraryBinding:
	var binding: TextKitLibraryBinding = TextKitLibraryBinding.new()
	binding.kind = kind
	binding.segment_index = segment_index
	binding.library = library
	return binding
```

## Appendix B — Async library example

```gdscript
class_name HttpVocabularyLibrary
extends TextKitLibrary

signal suggestions_ready(request_id: int, entries: Array[TextKitEntry])

var _next_request_id: int = 1

func is_async() -> bool:
	return true

func request_suggest(prefix: String, limit: int) -> int:
	var request_id: int = _next_request_id
	_next_request_id += 1
	_fetch_async(request_id, prefix, limit)
	return request_id

func cancel_request(request_id: int) -> void:
	_cancelled[request_id] = true

func _fetch_async(request_id: int, prefix: String, limit: int) -> void:
	# Host-specific transport; must marshal back to the main thread.
	pass
```

The field ignores results whose `request_id` is not current or whose generation
no longer matches the tokenization.

## Appendix C — Custom validator and cross-field context

```gdscript
class_name HomeFactionValidator
extends TextKitValidator

func get_id() -> StringName:
	return &"home_faction"

func validate(tokens: Array[TextKitToken], context: TextKitValidationContext) -> Array[TextKitDiagnostic]:
	var diagnostics: Array[TextKitDiagnostic] = []
	var territories_field: Object = context.get_field(&"home_territories")
	if territories_field == null:
		return diagnostics
	var territories: Array[TextKitDiagnostic] = context.get_last_diagnostics(&"home_territories")
	if territories.is_empty():
		return diagnostics
	for token: TextKitToken in tokens:
		if not _faction_is_allowed(token.text, territories_field.get_value()):
			diagnostics.append(_error(token.span, TextKitDiagnosticCode.UNKNOWN_VALUE, "Faction is not in the selected territories."))
	return diagnostics
```

Cross-field validators read committed values/last diagnostics; they never call
`validate()` recursively.

## Appendix D — Fallback factory and feature detection

```gdscript
class_name HostTextFieldFactory
extends RefCounted

static func textkit_available() -> bool:
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if entry.get("class", "") == "TextKitField":
			return true
	return false

static func create(descriptor: Object) -> Control:
	if textkit_available():
		var script: Script = load("res://addons/text_kit/ui/textkit_field.gd")
		var field: Object = script.call("create", descriptor)
		return field as Control
	var fallback: LineEdit = LineEdit.new()
	fallback.placeholder_text = descriptor.get("metadata").get(&"placeholder", "")
	return fallback
```

The fallback path has no static `TextKitField` reference, so a release build
that strips TextKit still parses.

## Appendix E — Xebug module and pure debug API

```gdscript
class_name TextKitDebugAPI
extends RefCounted

var _registry: TextKitFieldRegistry = null
var _history: TextKitHistoryStore = null

func _init(registry: TextKitFieldRegistry, history: TextKitHistoryStore = null) -> void:
	_registry = registry
	_history = history

func tokens(field_id: StringName) -> Dictionary:
	var field: Object = _registry.get_field(field_id)
	if field == null:
		return {"ok": false, "command": "textkit.tokens", "message": "unknown field"}
	return {"ok": true, "command": "textkit.tokens", "message": "", "result": field.get_debug_payload()}
```

`XebugTextKitModule` wraps this API, registers the `textkit.*` commands in
`_register_commands()`, and unregisters them through the `XebugModule` base
class. The standalone artifact ships `TextKitDebugAPI` but not the Xebug
module.

## Appendix F — History schema and migration

```json
{
  "schema": 1,
  "entries": {
    "content_editor.mode_id": [
      { "value": "mode.authored.race_variant", "time": 1762800000 }
    ]
  }
}
```

Migration rules: unknown top-level fields are preserved; missing `schema`
defaults to 1; a corrupt file is discarded with a warning, never fatal; a
schema newer than the code is left untouched and history is disabled for that
session.

## Appendix G — Old-to-new section map

| Old P-004 | Revised location |
|---|---|
| §1 Summary | §1 |
| §2 Problems | §2 |
| §3 Concept model | §5.1–5.2 |
| §4 Architecture | §4 (layout/inventory), §6 (API), §7 (model) |
| §4.1 Data flow | §5.4 |
| §4.2 Invariants | §5.3 |
| §5 Data model | §7 |
| §6 Tokenizers | §8 |
| §7 Libraries | §9 |
| §8 Actions/popup | §10 |
| §9 Validation | §11 |
| §10 History | §12 |
| §11 Links/compare/stats | §13 |
| §12 Presentation | §14 |
| §13 Debug integration | §15.3 |
| §14 Packaging | §4.4 + §16 + P-005 |
| §15 First consumers | §2.3 + §15 |
| §16 Non-goals | §17 |
| §17 Constraints/risks | §18 |
| §18 Milestones | §19 |
| §19 Test plan | §20 |
| §20 Open questions | §21 |
| Appendix A | Appendix A |
