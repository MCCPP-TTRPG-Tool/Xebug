# TextKit Changelog

## 0.1.0 — 2026-11-11 (M0–M7 partial)

- Added the model: span, token kind, token, tokenization, diagnostic,
  quickfix, action, edit, and edit plan.
- Added path, CSV, and word tokenizers.
- Added package facades (`TextKit`, `TextKitCore`, `TextKitPackage`,
  `TextKitVersion`).
- Added the standalone `textkit-standalone` artifact, embedded copies in the
  Xebug standalone and Dream bundle, isolation/class-ownership/marker checks,
  and the `--installed-project` one-copy gate.
- Added the field facade (`TextKitField`, `TextKitLineField`), CodeEdit backend,
  descriptor, and weak-reference field registry.
- Added `TextKitTextMap`, `TextKitGraphemeMap`, `TextKitSpanGeometry`, and
  `TextKitOverlay`; field diagnostics and overlay redraw on text/caret/scroll/
  resize/theme changes.
- Added `TextKitEntry`, `TextKitLibrary`, `TextKitArrayLibrary`,
  `TextKitCallableLibrary`, `TextKitFuzzy`, `TextKitLibraryBinding`, and
  `TextKitPopup`; field suggestions/substitution, per-segment bindings,
  keyboard navigation, native completion disabled, and the async contract.
- Added `TextKitValidator`, `TextKitValidationContext`,
  `TextKitVocabularyValidator`, `TextKitGrammarValidator`,
  `TextKitCrossValidator`, `TextKitCallableValidator`, and
  `TextKitDiagnosticCode`; ordered validation, host/validator diagnostic merge,
  dedupe/caps, blocking errors, and `TextKitQuickfix` repair suggestions.
- Added `TextKitJsonTokenizer` (keys/scalars, escapes, invalid JSON, quoted
  replacements), `TextKitLink`/`TextKitLinkModel`, `TextKitCompare`, and
  `TextKitStats`; field `get_link`/`get_links`/`get_stats`.
- Added `TextKitHistoryStore` and opt-in field history (commit recording,
  per-key/global caps, sensitive skip, corrupt-file recovery),
  `TextKitDebugAPI`, and the optional `XebugTextKitBridge`/module with
  `textkit.*` commands loaded only when TextKit is present.
- Added `TextKitFieldFactory` (config-driven fields) and the Xebug
  `XebugTextField` facade/`XebugTextFieldFactory` fallback; migrated the Xebug
  breakpoint condition/log and watch expression fields. Creatical project
  integration and console input remain.
- Added 229 headless round-trip/span/edit/field/registry/geometry/diagnostic/
  library/popup/suggestion/validation/quickfix/JSON/link/compare/stats/history/
  debug/factory tests.
- M4 decision: CodeEdit remains the only v1 backend; a TextKit `LineEdit`
  backend is deferred and `LineEdit` remains a host-side fallback only.
- Creatical project integration and console input remain (M7 continuation).
