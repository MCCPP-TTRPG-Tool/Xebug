## A one-click repair offered by a diagnostic.
class_name TextKitQuickfix
extends RefCounted

## Translation key for the quickfix label.
var label_key: StringName = &""
## English fallback label.
var label: String = ""
## Replacement text for the quickfix span.
var replacement: String = ""
## Span replaced when the quickfix is applied.
var span: TextKitSpan = TextKitSpan.new()
## Diagnostic code this quickfix repairs.
var diagnostic_code: StringName = &""
