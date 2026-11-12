# TextKit Authoring Guide

This guide covers the M0–M7 model, tokenizer, field, diagnostics, library,
popup, validator, quickfix, JSON, link, comparison, statistics, history, debug,
and host-factory contracts. Creatical project integration and console input
remain.

## Tokenizer contract

A tokenizer extends `TextKitTokenizer` and implements:

```gdscript
func get_id() -> StringName
func get_kinds() -> Array[StringName]
func tokenize(text: String, generation: int = 0) -> TextKitTokenization
func validate_config() -> Array[String]
```

Tokenizers are pure and deterministic. They do not touch the scene tree or the
clock.

## Tokens and gaps

Each `TextKitToken` has:

- `span` — a half-open code-point range;
- `text` — the raw substring covered by `span`;
- `kind` — a `TextKitTokenKind` constant or a host-defined `StringName`;
- `segment_index` — the path/CSV position, or -1;
- `resolved` — the logical value (trimmed/unquoted).

`TextKitTokenization.build_gaps()` fills `gaps` with the complement of the token
spans. For every tokenizer:

```
concat(token.text) + concat(gap text) == raw text
```

`token.text` is deliberately raw so quoted CSV items round-trip. Use
`token.resolved` for validation and suggestions.

## Edit plans

`TextKitTokenizer.plan_replace()`, `plan_insert_after()`, and `plan_remove()`
return a `TextKitEditPlan`. Apply it through an editor backend so undo/redo can
group the change. `expected_generation` rejects stale edits.

## CSV

The CSV tokenizer supports a configurable one-character separator and quote.
Quoted items preserve commas; doubled quotes escape a quote. Surrounding
whitespace stays in gaps. Unterminated quotes produce the
`unterminated_quote` error but still return a best-effort tokenization.

## Path

The path tokenizer splits on a configurable separator, preserves empty
segments, trims surrounding whitespace into gaps, and records a zero-length
token for empty segments.

## Word

The word tokenizer splits on whitespace only. It is not an expression tokenizer;
calls, member access, and quoted strings need a host-supplied tokenizer.

## Field facade

`TextKitDescriptor` is the field contract. At minimum it needs a tokenizer:

```gdscript
var descriptor: TextKitDescriptor = TextKitDescriptor.new()
descriptor.tokenizer = TextKitPathTokenizer.new()
descriptor.field_id = &"content_editor.mode_id"

var field: TextKitField = TextKitField.create(descriptor)
field.text = "mode.authored.race_variant"
```

- `TextKitField.create(descriptor, {"single_line": true})` returns a
  `TextKitLineField`.
- `field.text` is programmatic: it refreshes tokens but does not emit
  `text_changed`.
- `field.set_value(value, true)` emits `text_changed(new_text)`.
- `field.text_submitted(new_text)` fires on Enter or `commit()`.
- `field.get_tokens()` / `get_tokenization()` expose the current tokenization.
- `field.get_descriptor()` returns the frozen descriptor copy.
- `field.get_editor()` exposes the underlying `CodeEdit` for advanced host
  configuration.
- `TextKitFieldRegistry` stores weak references keyed by `field_id`;
  registration is host-owned and opt-in.

Do not mutate a descriptor after `freeze()`; use `clone_for_field()` for
per-field changes.

## Diagnostics overlay

```gdscript
var diagnostic: TextKitDiagnostic = TextKitDiagnostic.new()
diagnostic.span = TextKitSpan.new(0, 2)
diagnostic.severity = TextKitDiagnostic.Severity.WARNING
diagnostic.message = "check this value"
field.set_diagnostics([diagnostic])
```

- `TextKitOverlay` draws severity underlines and an error gutter bar.
- A text change clears diagnostics; set them again after revalidation.
- `field.diagnostics_changed(diagnostics)` fires when diagnostics change.
- `field.has_blocking_errors()` is true when `block_on_error` is set and an
  ERROR diagnostic exists.
- `TextKitTextMap` maps offsets to line/column; `TextKitSpanGeometry` unions
  per-grapheme rects, merges wrapped rows, and skips offscreen positions.
- `TextKitOverlay.set_rect_provider()` supports non-TextEdit backends.
- The overlay ignores mouse/focus input; it never intercepts typing or
  drag-select.

## Validators and quickfixes

Add validators to `descriptor.validators`. They run in `get_order()` order when
`field.validate()` or `field.commit()` is called:

```gdscript
var validators: Array[TextKitValidator] = []
validators.append(TextKitGrammarValidator.new({"min_segments": 3, "prefix": "mode"}))
validators.append(TextKitVocabularyValidator.new(TextKitTokenKind.PATH_SEGMENT))
descriptor.validators = validators
```

- `TextKitValidationContext` exposes the descriptor, raw text, generation, and
  read-only `get_field()`, `get_library()`, and `get_last_diagnostics()` lookups.
  Put peer fields or libraries in `descriptor.metadata[&"fields"]`,
  `descriptor.metadata[&"libraries"]`, or `descriptor.metadata[&"field_registry"]`.
- `TextKitVocabularyValidator` reports `unknown_value` and attaches fuzzy
  replacement quickfixes from the resolved library.
- `TextKitGrammarValidator` checks segment count, allowed kinds, prefixes, and
  slug rules. Slug and prefix failures can attach sanitizing replacements.
- `TextKitCrossValidator` compares tokens with a peer field, library, or explicit
  allowed values. It reads committed values and last diagnostics only; it never
  calls another field's `validate()`.
- `TextKitCallableValidator` wraps a host `rule(tokens, context)` and an optional
  `commit_rule(text, context)`.
- Validators are pure with respect to text. They never rewrite the field; apply a
  `TextKitQuickfix` explicitly through `TextKitEditPlan`.
- Diagnostics are ordered by validator order, span, and code, deduplicated by
  `(code, span, severity)`, and capped at 32 (host override up to 128) with a
  `diagnostics_capped` INFO row.
- `descriptor.block_on_error` controls `has_blocking_errors()`,
  `validation_failed`, and the boolean result of `commit()`.

## Libraries and suggestions

`TextKitArrayLibrary` accepts an array of strings, an array of `TextKitEntry`,
or a dictionary keyed by value. `TextKitCallableLibrary` wraps a
`provider(prefix, limit)` callable. `TextKitFuzzy.rank()` is deterministic:
exact match, prefix, word-boundary prefix, substring, label match, then edit
distance, with case, lexicographic, and insertion-order tie-breaks.

```gdscript
var library: TextKitArrayLibrary = TextKitArrayLibrary.new(["mode", "model"])
descriptor.libraries[TextKitTokenKind.PATH_SEGMENT] = library

var binding: TextKitLibraryBinding = TextKitLibraryBinding.new()
binding.kind = TextKitTokenKind.PATH_SEGMENT
binding.segment_index = 1
binding.library = TextKitArrayLibrary.new(["authored"])
descriptor.library_bindings.append(binding)
```

- `field.open_suggestions()` opens the popup for the token at the caret.
- `field.set_library(library)` overrides descriptor libraries for one field.
- Typing while the popup is open filters and cancels stale async requests.
- Accepting an entry replaces the token through `TextKitEditPlan`.
- Async libraries implement `is_async()`, `request_suggest()`,
  `cancel_request()`, and emit `suggestions_ready(request_id, entries)`.
- `TextKitPopup` can be used without a field; it exposes explicit states,
  actions, category cycling, and anchor/clamp helpers.

## JSON, links, and statistics

- `TextKitJsonTokenizer` scans keys and scalar values; it preserves raw text,
  key order, escapes, numbers, and whitespace. Malformed JSON reports
  `invalid_json` with a best-effort tokenization. `plan_replace()` quotes and
  escapes keys and string values; numbers and literals stay raw.
- Links resolve through `descriptor.link_resolver(token, descriptor)`, which
  returns a `TextKitLink` or a dictionary. Core never opens a link; unsupported
  kinds are rejected.
- `field.get_link(token)`, `field.get_links()`, and `field.get_stats()` expose
  links and read-only statistics. `TextKitStats` reports token/unique/duplicate
  counts, library coverage, severity counts, and per-kind/per-library
  distributions.
- `TextKitCompare.compare(left, right, tokenizer, ordered)` reports `same`,
  `missing`, `extra`, `conflicts`, and duplicate lists.

## History and debug

- History is opt-in: set `descriptor.history_key` and give the field a
  `TextKitHistoryStore` with `field.set_history_store(store)`.
- `field.commit()` records only committed, valid, non-sensitive values.
  `set_history_enabled(false)` disables recording per field.
- The store defaults to `user://textkit/history.json`, caps per key/global,
  discards corrupt files, and exposes `record`/`recent`/`boost`/`clear`/`flush`.
- `TextKitDebugAPI` is a pure headless surface for fields, tokens, diagnostics,
  suggestions, links, stats, comparison, history (redacted by default), and
  validation.
- The optional Xebug bridge registers `textkit.*` commands only when TextKit is
  present; a TextKit-absent build does not load or parse it.

## Host factory and fallback

`TextKitFieldFactory.create(config)` builds a field from plain data:

```gdscript
var field: Control = TextKitFieldFactory.create({
	"tokenizer": "path",
	"field_id": "content_editor.mode_id",
	"libraries": {"path_segment": ["mode", "territory", "faction"]},
	"single_line": true,
	"placeholder_text": "mode.authored.id",
})
```

Config keys include `tokenizer` (`path`/`csv`/`word`/`json`), `separator`,
`libraries`, `library_bindings`, `validators`, `field_id`, `history_key`,
`block_on_error`, `sensitive`, `single_line`, `placeholder_text`, `text`, and
`link_resolver`.

The Xebug host uses `XebugTextFieldFactory.create(config)`, which returns an
`XebugTextField` facade over a TextKit field when available or a plain
`LineEdit` otherwise. The fallback is proven in the `xebug-no-textkit` matrix
row. The same config can be used by Creatical; console input remains a separate
integration (last).

## Adding a tokenizer

1. Extend `TextKitTokenizer`.
2. Implement `get_id()`, `get_kinds()`, and `tokenize()`.
3. Call `build_gaps()` before returning.
4. Add round-trip, span, empty-segment, and whitespace tests.
5. Keep the file under `packages/TextKit/core/tokenize/`.

## Tests

Add suites under `packages/TextKit/tests/` with a `_test.gd` suffix. The headless
runner discovers `test_*` methods returning
`{"ok": bool, "message": String}`.

```bash
tools/test_textkit.sh
```
