# TextKit

TextKit is a reusable, token-aware text-input library for Godot 4.7. The raw
string is the source of truth; tokens, gaps, diagnostics, and edit plans are
derived from it.

**Status:** M7 in progress — M0–M6 complete plus the Xebug breakpoint/watch
consumer and the config-driven host factory/fallback. Creatical project
integration and console input remain.

## Install

TextKit is a library, not an editor plugin. Copy the folder:

```
addons/text_kit/
```

Xebug bundles one TextKit copy at
`addons/xebug_command_console/text_kit/`. Install **at most one** copy per
project: two copies produce duplicate `TextKit*` global classes.

## Quick start

```gdscript
var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
var result: TextKitTokenization = tokenizer.tokenize("mode.authored.race_variant", 1)
for token: TextKitToken in result.tokens:
	print(token.resolved)
```

`token.text` is the raw span text; `token.resolved` is the logical value. For
quoted CSV items, the raw token keeps its quotes while `resolved` is unquoted.

## Field quick start

```gdscript
var descriptor: TextKitDescriptor = TextKitDescriptor.new()
descriptor.tokenizer = TextKitPathTokenizer.new()
descriptor.field_id = &"content_editor.mode_id"

var field: TextKitField = TextKitField.create(descriptor)
field.text = "mode.authored.race_variant"
field.text_submitted.connect(func(new_text: String) -> void: print(new_text))
```

Use `TextKitField.create(descriptor, {"single_line": true})` or
`TextKitLineField.new(descriptor)` for a single-line field. The field exposes
`text_changed(new_text)` and `text_submitted(new_text)`; setting `.text`
programmatically does not emit `text_changed`.

## M0–M7 features

- `TextKitSpan`, `TextKitToken`, `TextKitTokenization`, diagnostics, quickfixes,
  actions, edits, and edit plans.
- Path, CSV (quotes/escapes/whitespace), word, and JSON key/value tokenizers.
- Round-trip invariant: tokens + gaps cover the raw text exactly once.
- Generation tracking and stale-edit guards.
- Facades: `TextKit`, `TextKitCore`, `TextKitPackage`, `TextKitVersion`.
- `TextKitField`, `TextKitLineField`, `TextKitTextBackend`,
  `TextKitCodeEditBackend`, `TextKitDescriptor`, and `TextKitFieldRegistry`.
- `TextKitTextMap`, `TextKitGraphemeMap`, `TextKitSpanGeometry`, and
  `TextKitOverlay` for diagnostic geometry.
- `TextKitEntry`, `TextKitLibrary`, `TextKitArrayLibrary`,
  `TextKitCallableLibrary`, `TextKitFuzzy`, `TextKitLibraryBinding`, and
  `TextKitPopup` for suggestions.
- `TextKitValidator`, `TextKitValidationContext`, `TextKitVocabularyValidator`,
  `TextKitGrammarValidator`, `TextKitCrossValidator`, and
  `TextKitCallableValidator` for ordered, read-only validation.
- `TextKitLink`, `TextKitLinkModel`, `TextKitCompare`, and `TextKitStats` for
  links, diffs, and read-only statistics.
- `TextKitHistoryStore`, `TextKitDebugAPI`, and the optional Xebug bridge
  (`textkit.*` commands) for history and debugging.
- `TextKitFieldFactory` for config-driven field creation, plus the Xebug
  `XebugTextField` facade and `XebugTextFieldFactory` fallback.

## Diagnostics

```gdscript
var diagnostic: TextKitDiagnostic = TextKitDiagnostic.new()
diagnostic.span = TextKitSpan.new(0, 2)
diagnostic.severity = TextKitDiagnostic.Severity.ERROR
diagnostic.message = "unknown value"
field.set_diagnostics([diagnostic])
```

The overlay draws severity underlines and an error gutter bar. Host diagnostics
set with `set_diagnostics()` merge with descriptor validators when
`field.validate()` runs; identical code/span/severity rows are deduplicated.
A text change clears stale diagnostics. `field.has_blocking_errors()` is true
only when `descriptor.block_on_error` is set and an ERROR is present.
`TextKitOverlay.set_rect_provider()` supports custom non-TextEdit backends.

## Validation and quickfixes

```gdscript
var validators: Array[TextKitValidator] = []
validators.append(TextKitGrammarValidator.new({"min_segments": 3, "prefix": "mode"}))
validators.append(TextKitVocabularyValidator.new(TextKitTokenKind.PATH_SEGMENT))
descriptor.validators = validators
descriptor.block_on_error = true

var diagnostics: Array[TextKitDiagnostic] = field.validate()
for diagnostic: TextKitDiagnostic in diagnostics:
	for quickfix: TextKitQuickfix in diagnostic.quickfixes:
		print(quickfix.replacement)
```

Validators run in `get_order()` order, then diagnostics are ordered by span and
code, deduplicated, and capped (32 by default, 128 hard maximum) with a
`diagnostics_capped` INFO row. Vocabulary and cross-reference failures attach
`TextKitQuickfix` replacements; applying a fix is always an explicit host edit
through `TextKitEditPlan`, never an automatic rewrite. `commit()` validates and
returns false while blocking errors exist.

## JSON, links, and statistics

```gdscript
var json: TextKitJsonTokenizer = TextKitJsonTokenizer.new()
var tokenization: TextKitTokenization = json.tokenize("{\"allow_tags\": [\"x\"]}")

var link: TextKitLink = field.get_link(field.get_tokens()[0])
var stats: TextKitStats = field.get_stats()
var diff: Dictionary = TextKitCompare.compare("a.b", "a.c", TextKitPathTokenizer.new())
```

The JSON tokenizer scans keys and scalar values only; it preserves raw text,
key order, escapes, number formatting, and whitespace, and reports
`invalid_json` without rewriting. `plan_replace()` quotes and escapes keys and
string values. Links resolve through `descriptor.link_resolver(token,
descriptor) -> TextKitLink/Dictionary`; core never opens a link. `TextKitStats`
reports token/unique/duplicate counts, library coverage, severity counts, and
per-kind/per-library distributions. `TextKitCompare` reports `same`, `missing`,
`extra`, ordered `conflicts`, and duplicates.

## History and debug

```gdscript
var history: TextKitHistoryStore = TextKitHistoryStore.new()
field.set_history_store(history)
descriptor.history_key = &"content_editor.mode_id"
field.commit() # records only committed, valid, non-sensitive values
```

History is opt-in: an empty `history_key` disables it, `sensitive` fields are
never recorded, and `set_history_enabled(false)` disables it per field. The store
persists to `user://textkit/history.json` by default, caps per key/global, and
defensively discards corrupt files. `TextKitDebugAPI` is a pure headless surface
for fields, tokens, diagnostics, suggestions, links, stats, comparison, history
(redacted by default), and validation. The optional Xebug bridge registers
`textkit.*` commands only when TextKit is present; a TextKit-absent build never
loads or parses the bridge.

## First customers and fallback

```gdscript
var field: Control = TextKitFieldFactory.create({
	"tokenizer": "path",
	"field_id": "content_editor.mode_id",
	"libraries": {"path_segment": ["mode", "territory", "faction"]},
})
```

Xebug's breakpoint condition/log and watch expression fields use the
`XebugTextField` facade; it selects a TextKit field when present and a plain
`LineEdit` otherwise. The fallback path is exercised by the
`xebug-no-textkit` matrix row. Creatical can use the same `TextKitFieldFactory`
config, and the console input remains a separate integration (last, per the
design).

## Backend decision

CodeEdit is the only v1 TextKit backend. A `LineEdit`-based TextKit backend
remains deferred because `LineEdit` has no public character-to-pixel geometry
and no public undo/redo. Hosts that strip TextKit use a plain `LineEdit`
fallback; they do not get token geometry or TextKit undo grouping.

## Libraries and suggestions

```gdscript
var library: TextKitArrayLibrary = TextKitArrayLibrary.new()
var mode: TextKitEntry = TextKitEntry.new()
mode.value = "mode"
library.entries.append(mode)

var descriptor: TextKitDescriptor = TextKitDescriptor.new()
descriptor.tokenizer = TextKitPathTokenizer.new()
descriptor.libraries[TextKitTokenKind.PATH_SEGMENT] = library

var field: TextKitField = TextKitField.create(descriptor)
field.text = "mod"
field.get_editor().set_caret_column(3)
field.open_suggestions()
```

The popup is keyboard-first: Up/Down moves, Enter accepts, Esc closes. Typing
continues to filter. Accepting a suggestion replaces the token through an edit
plan, so it is one undoable edit on the CodeEdit backend. `TextKitLibraryBinding`
adds per-segment libraries; a higher `priority` wins. Async libraries implement
`is_async()`, `request_suggest()`, `cancel_request()`, and emit
`suggestions_ready(request_id, entries)`; stale request ids are ignored. Native
CodeEdit completion and symbol lookup are disabled so TextKit owns suggestions.

## Packaging

`tools/assemble_addons.sh textkit` builds
`dist/textkit-standalone/addons/text_kit/`. The Xebug standalone embeds one copy
at `text_kit/`; the Dream bundle embeds one under `internal/text_kit/`; the Dream
adapter carries none. `tools/check_addons.sh` enforces isolation and marker
counts, and `--installed-project <dir>` rejects a project with two copies.

## Tests

From the Xebug repository:

```bash
tools/test_textkit.sh
```

The suite is headless and has no Xebug or DreamEngine dependency. It currently
runs 229 tests.

## Supported versions

Godot 4.7 (GDScript only, no external dependencies).
