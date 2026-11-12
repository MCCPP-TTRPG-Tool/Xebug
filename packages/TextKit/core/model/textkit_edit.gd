## One explicit text replacement.
##
## Edits are applied through an editor backend so undo/redo can group them.
## [member expected_generation] lets the field reject stale edits.
class_name TextKitEdit
extends RefCounted

## Span replaced by this edit.
var span: TextKitSpan = TextKitSpan.new()
## Replacement text.
var replacement: String = ""
## Tokenization generation this edit was planned against; -1 accepts any.
var expected_generation: int = -1
## Optional human-readable label for undo history.
var label: String = ""


## Creates an edit. All arguments are optional; the span defaults to empty.
func _init(
	p_span: TextKitSpan = null,
	p_replacement: String = "",
	p_expected_generation: int = -1,
	p_label: String = ""
) -> void:
	span = p_span if p_span != null else TextKitSpan.new()
	replacement = p_replacement
	expected_generation = p_expected_generation
	label = p_label
