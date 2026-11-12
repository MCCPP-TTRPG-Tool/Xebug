## An ordered set of explicit edits for one text change.
class_name TextKitEditPlan
extends RefCounted

## Edits that make up this plan.
var edits: Array[TextKitEdit] = []
## Tokenization generation this plan was built against; -1 accepts any.
var expected_generation: int = -1


## Creates an empty plan for [param p_expected_generation].
func _init(p_expected_generation: int = -1) -> void:
	expected_generation = p_expected_generation


## Returns true when the plan contains no edits.
func is_empty() -> bool:
	return edits.is_empty()


## Adds one edit to the plan.
func add_edit(
	span: TextKitSpan,
	replacement: String,
	generation: int = -1,
	label: String = ""
) -> void:
	edits.append(TextKitEdit.new(span, replacement, generation, label))


## Returns true when every edit is valid for [param generation].
func is_valid_for(generation: int) -> bool:
	if expected_generation >= 0 and expected_generation != generation:
		return false
	for edit: TextKitEdit in edits:
		if not edit.span.is_valid():
			return false
		if edit.expected_generation >= 0 and edit.expected_generation != generation:
			return false
	return true


## Returns edits copied into a new array and sorted by descending start offset.
func sorted_descending() -> Array[TextKitEdit]:
	var result: Array[TextKitEdit] = []
	for edit: TextKitEdit in edits:
		result.append(edit)
	result.sort_custom(_sort_descending)
	return result


## Applies every edit to [param text] without mutating the original string.
func apply_to_text(text: String) -> String:
	var result: String = text
	for edit: TextKitEdit in sorted_descending():
		var start: int = clampi(edit.span.start, 0, result.length())
		var end: int = clampi(edit.span.end, start, result.length())
		result = result.substr(0, start) + edit.replacement + result.substr(end)
	return result


## Returns true when [param a] starts after [param b], for descending sort.
func _sort_descending(a: TextKitEdit, b: TextKitEdit) -> bool:
	return a.span.start > b.span.start
