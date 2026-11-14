# P-006: TextKit Ecosystem Feedback (consumer integration study)

**Status:** Proposed - consumer feedback + feature requests (2026-11-11)
**Date:** 2026-11-11
**Owner:** TBD (TextKit maintainer)
**Source:** an integration study by a consumer project (the **Aurex** TTRPG host).
No TextKit code was modified.
**Related:** `proposals/P-004-textkit-token-field.md` · `P-005-textkit-package-isolation.md` ·
`packages/TextKit/README.md` · `TEXTKIT_AUTHORING.md` ·
`~/Agentic_TTRPG/docs/designs/textkit-ttrpg-fields.md` ·
`~/Agentic_TTRPG/docs/engine/host-symlink-trap.md`.

---

## 1. Why this document exists

TextKit is already consumed by the debugger, and a third consumer
(the Aurex TTRPG host) evaluated it for its Godot text fields. The integration study
found the library **fundamentally sound**: the model, round-trip invariant, tokenizers,
validators, fuzzy ranking, and history are the right shapes, and the 229-test suite is a
real asset. It also found a set of **general** gaps and a few **truth-of-documentation**
drifts that will bite every consumer, not just this one.

This document is deliberately **not** a request to make TextKit a TTRPG tool. It is a
list of changes that are useful to **any** host, ordered by priority, with the evidence
from the study. Even if the TTRPG host never ships a TextKit field, these are worth
folding in - the projects are siblings in the same ecosystem.

## 2. What already works (keep these)

- **Raw text is canonical; everything else derives.** The `tokens + gaps == raw`
  invariant and `generation`/stale-edit guard are the correct foundation
  (`core/model/textkit_tokenization.gd`, `core/model/textkit_edit_plan.gd`).
- **Purity and isolation.** Core is host-free; the standalone artifact has no
  `Xebug*`/editor references. This is why the package can be consumed at all.
- **Path/CSV/word/JSON tokenizers** cover the common authoring shapes, with honest
  round-trip semantics (quotes, escapes, empty segments, whitespace in gaps).
- **Validation is read-only and explicit.** Validators never rewrite; quickfixes are
  suggestions applied through an edit plan. This is the right contract.
- **Deterministic fuzzy ranking** with explicit tie-breaks; async library contract with
  stale-request cancellation.
- **A real field factory + fallback pattern** (`TextKitFieldFactory`, the Xebug
  `XebugTextFieldFactory` fallback), which is the template other hosts copy.

## 3. P0: correctness, truth, and packaging

These are cheap and prevent real breakage. None changes the architecture.

### P0.1 Reconcile the docs with the built API

`P-004` still describes `TextKitDescriptor.actions`, `context_provider`,
`actions_for()`, and `get_context()`; the class has none of them
(`core/model/textkit_descriptor.gd:9-38`). The field signals differ too (no
`token_activated`, no `blocking_state_changed`). The README claims “typing continues to
filter” and a handful of classes that are not in the package (`TextKitTheme`,
`TextKitFieldAdapter`, `TextKitUndoScope`, `TextKitActionContext`,
`TextKitSuggestionController`). **Request:** mark P-004’s unbuilt classes as
`(proposed/not built)` and add a short “implemented API” delta table at the top of
`TEXTKIT_AUTHORING.md`; make the README’s behavior claims match the field.

### P0.2 Make `TextKitPackage.available()` honest

It unconditionally returns `true` once loaded (`textkit_package.gd:13-14`). It is used as
a **presence probe** in the host-bootstrap pattern, so the name over-promises.
**Request:** either implement the probe (cached
`ProjectSettings.get_global_class_list()` / `ResourceLoader.exists()` + `load()`) or
rename it to `loaded()` and add a separate `detect()`; document that a host that must
survive TextKit-absent must probe *before* loading it.

### P0.3 Enforce the descriptor fields the API already declares

`max_tokens`, `allow_free_text`, and `token_kinds` are declared
(`textkit_descriptor.gd:15,19,21`) but the field does not enforce them; `freeze()` is
advisory (public vars remain writable). **Request:** enforce (or remove) them and test:
`max_tokens` emits `too_many_tokens` (never silent truncation), `allow_free_text=false`
diagnoses out-of-vocabulary runs, `token_kinds` rejects unexpected kinds. Make `freeze()`
actually immutable or rename it `mark_frozen()`.

### P0.4 The one-copy checker must follow symlinks

`tools/check_addons.sh` uses `find … -type d -name 'text_kit'` and
`find … -name 'textkit_install.json'` without `-L` (`check_addons.sh:116,123`). A
symlinked install (which is exactly how a host vendors sibling addons) is invisible:
the check reports “no TextKit installed” and passes. Worse, an embedded copy reached
through a symlinked plugin is also missed. **Request:**
- `find -L` (or resolve candidates with `readlink -f`) for both counts;
- dedupe by **resolved target** (one physical copy via two paths is one; two distinct
  targets is a failure);
- the same treatment for the `*textkit*bridge*.gd` count (`:130`);
- a **false-negative fixture**: a project whose only `text_kit` is behind a symlink must
  report exactly one; a symlinked + real pair must fail.
Ground: `P-005` §4.2; evidence: `~/Agentic_TTRPG/docs/engine/host-symlink-trap.md`.

### P0.5 Sensitive-field redaction beyond history

`sensitive` currently suppresses history recording, but `TextKitDebugAPI.tokens`/
`diagnostics` return `get_debug_payload()` including raw text and tokens for sensitive
fields. **Request:** redact token text/diagnostics (or gate them behind an explicit
`reveal` like history already does) and add a test. A password/secret field is the
obvious target.

### P0.6 Stable artifact metadata

The embedded Xebug copy’s marker says `"artifact":"standalone"`, not
`"xebug-standalone"`; three TextKit source commits are in circulation (`7a3654e`,
`345a0f0`, `b262b28`). **Request:** one artifact-name vocabulary, and have the assembler
write the source commit it actually copied (it already accepts one). This is the only way
a consumer can pin/refresh safely.

### P0.7 History global cap is not a true LRU

The global trim removes entries from “the last dictionary key”, not the least-recently
used value (`textkit_history_store.gd:187-202`). **Request:** either implement a real
global LRU or document the approximation; add a global-cap test.

## 4. P1: general-purpose capabilities (the high-value gaps)

These are the requests that would make TextKit useful to *more* than the debugger.

### P1.1 A first-class expression tokenizer (the biggest gap)

Expression fields are everywhere (debugger watch/conditions, game guards/constraints,
query languages), yet **core has no expression tokenizer** (`P-004` §8.5 explicitly
defers it; Xebug supplies one in `XebugCore/bridges/`). Every consumer re-implements
the same scanner, and the word tokenizer is explicitly not enough. **Request:** ship
either:
- a **configurable expression tokenizer** in core (`textkit_expression_tokenizer.gd`)
  with kinds `identifier`, `member`, `call`, `string`, `number`, `operator`, `paren`,
  `unknown`, a configurable operator set, and diagnostics for unbalanced delimiters /
  unterminated strings; or
- a small `text_kit_expressions` companion package with the same contract, so the core
  stays lean.
Xebug’s scanner (`XebugTextKitExpressionTokenizer`) is a good conservative reference;
its token *kinds* are Xebug-specific, so the core version should expose a generic set.

### P1.2 Command / shell and bracket/sigil tokenizers

Console/DSL inputs are a large class (debugger console, game command lines, authoring
tools). **Request:** a `TextKitCommandTokenizer` (verb + args + a trailing `where`-style
clause) and a `TextKitBracketedTokenizer`/`TextKitReferenceTokenizer` that understands
nested `@[name]`, `#[label]`, `$[…]` groups. These are small scanners and make TextKit
immediately useful to every tool with a CLI-ish field.

### P1.3 Composable / nested tokenization

A command contains an expression; a DSL line contains references and enums. Today a
consumer must build a monolithic tokenizer. **Request:** a `TextKitCompositeTokenizer`
(or a delegation contract) that runs an outer tokenizer and can delegate a token span to
an inner tokenizer, preserving the round-trip invariant. This is the general solution to
“command + expression + references” without a new tokenizer per language.

### P1.4 Wire the action model into the field

`TextKitAction` exists and `TextKitPopup.set_actions()` works, but `TextKitField` never
reads descriptor actions and has no token menu (the P-004 `actions`/`context_provider`
were never built). **Request:** add the token action menu end-to-end (substitute /
insert / remove / inspect / link / compare / stats / custom), driven by
`descriptor.actions_for(token)` and a `context_provider`; keep “click text = caret,
chevron/Ctrl+Space = menu”. This turns the field from “tokens + diagnostics” into the
packing-box the proposal described.

### P1.5 Finish the popup UX

The README says typing filters the popup; the field has no typing-filter path, no
focus-loss cancel, no async timeout, and no host-configurable suggestion cap
(`SUGGESTION_MAX_LIMIT` is declared but unused). **Request:** implement type-to-filter
(or correct the README), cancel on focus loss, a configurable timeout with a non-blocking
error row, and wire the cap. Also consider not grabbing focus so aggressively on
`show_at()`: embedded subwindow focus is a common host complaint.

### P1.6 Complete the field factory

`TextKitFieldFactory` is the right seam but silently drops half the config: it ignores
validator *config dictionaries*, `quote` (CSV), `allow_free_text`, `token_kinds`,
`metadata`, and actions; library dictionaries lose `category`/`icon_key`/`metadata`; it
cannot bind an existing descriptor library by id. **Request:** accept the full descriptor
surface (or document the subset explicitly), so a config-driven host can express what the
class API can.

### P1.7 Field-registry lifecycle

The registry stores weak refs but the field never auto-registers/unregisters; every host
writes the same glue. **Request:** an opt-in `auto_register` field flag (or
`TextKitFieldRegistry.attach(field)`) that unregisters in `dispose()`.

### P1.8 A `LineEdit`-shaped adapter (proposed but absent)

`TextKitFieldAdapter` is in P-004’s inventory but not in the package. Migration from
`LineEdit` is a real consumer pain (hosts branch on `is LineEdit`). **Request:** ship the
adapter with `text_changed`/`text_submitted`/`focus_exited` forwarding and a
`supports_undo`/`supports_geometry` capability report, so hosts can swap one control
without rewriting call sites.

### P1.9 Feature flags for the extras

`has_feature()` covers model/tokenizers/validation but not `history`, `debug`, `actions`,
`async`. **Request:** add flags so a host can capability-gate without loading the class.

## 5. P2: scale and portability

### P2.1 A compact / lightweight backend

Every field creates a `CodeEdit` and a `PopupPanel` (“a `Window`”) in `_init`
(`textkit_field.gd:85-115`). For a settings panel with dozens of fields, that is heavy.
`P-004`/`M4` deliberately deferred a `LineEdit` backend because geometry and public undo
are missing. **Request:** either a **compact mode** that uses `LineEdit` and explicitly
reports “no token geometry / no grouped undo” (the honest degradation the docs already
describe), or a documented `TextKitField` option that shares one popup/overlay across a
form. This is the main blocker to “use it for all fields”.

### P2.2 A document / multi-line mode

TextKit is a **field**; DSL/console documents are multi-line and benefit from per-line
tokenization, diagnostics, and folding. **Request:** either a `TextKitDocument` (a
`CodeEdit`-backed document with per-line tokenization and a diagnostic overlay) or an
explicit “out of scope” statement plus a recommended composition pattern. Consumers
currently have to choose between a field and a raw `CodeEdit`.

### P2.3 A declarative grammar descriptor

A host in another runtime (C++/Python/JS) cannot use the GDScript classes. A
`TextKitGrammar` JSON (token kinds, separators, bracket pairs, validator ids, library
ids) would let a consumer mirror the tokenizer/validator contract elsewhere and keep the
**words** in one place while the **widgets** stay per-runtime. This is directly useful to
the Aurex shared-grammar plan (`docs/designs/textkit-ttrpg-fields.md` §7).

### P2.4 Headless conformance fixtures for custom tokenizers/validators

Hosts extend TextKit with their own tokenizers and validators; there is no shared way to
prove they honor the round-trip/generation/span contract. **Request:** a tiny fixture
format + a `textkit_conformance` runner (input text → expected tokens/gaps/diagnostics)
that consumers can run in CI.

### P2.5 A headless CLI

A `textkit tokenize|validate|compare|suggest <text>` CLI (over `TextKitCore`, no
viewport) would make the package testable and scriptable outside Godot scenes, and would
help consumers build fixtures.

### P2.6 Accessibility / IME / RTL / mobile matrix

The suite is headless and provider-based; there are no real scene-level font/DPI/RTL/IME/
mobile tests. **Request:** at least a documented test matrix and a smoke scene; note the
known `TextServer`/composite-column constraints.

### P2.7 Vendoring discipline

Add a `VENDOR.md` template and a `textkit update`/`refresh` command that copies the
artifact **and** re-records the source commit, and a `--version` report from
`check_addons.sh`. The ecosystem already has three drifting copies; this is the cheap fix.

## 6. What the consumer can contribute

The Aurex study produced reusable pieces; we are happy to donate them if they fit:

1. **`TtrpgExpressionTokenizer`**: a generic `#[…]`/guard scanner (atoms, `@`/`#`,
   `stat:`/`has:`, `&&`/`||`/`!`, parens) usable as the seed of P1.1.
2. **`TtrpgCommandTokenizer`**: the `$[verb @[target] where expr]` shape, a seed for
   P1.2/P1.3.
3. **A `check_addons.sh` patch** for `find -L` + resolved-target dedupe (P0.4).
4. **Conformance fixtures** from the TTRPG grammar (round-trip, empty segments,
   whitespace, quoted values) for P2.4.
5. **A `TextKitDocument` design sketch** (per-line tokenization) if P2.2 is wanted.

## 7. Priority

| Priority | Items | Why now |
|---|---|---|
| **P0** | docs truth · `available()` · declared-field enforcement · symlink-safe one-copy check · sensitive redaction · artifact metadata · history LRU | cheap; prevents false confidence and duplicate-class failures |
| **P1** | expression tokenizer · command/sigil tokenizers · composable tokenizers · action menu · popup UX · factory completeness · registry lifecycle · LineEdit adapter · feature flags | unlocks the broadest set of consumers |
| **P2** | compact backend · document mode · declarative grammar · conformance fixtures · CLI · a11y matrix · vendoring discipline | scale/portability |

## 8. Open questions for the TextKit owner

1. Should the **expression tokenizer** live in core (P1.1) or a companion package? The
   core is deliberately lean; a companion keeps the package boundary clean but adds an
   install decision.
2. Is the **compact/`LineEdit` backend** (P2.1) still deferred, or is a “no geometry, no
   grouped undo” mode acceptable? This determines whether TextKit can serve large
   settings panels.
3. Should `TextKitPackage.available()` become a real probe (P0.2), or is the intended
   contract “the host detects before loading” and the method should be renamed?
4. Is a **document mode** (P2.2) in scope, or should TextKit stay a field and explicitly
   point DSL editors at a `CodeEdit` composition?
5. Who owns the **one-copy checker** fix (P0.4): TextKit/P-005 or the Xebug tooling
   owner? It is the difference between a gate and a false sense of safety.
