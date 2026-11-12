## Grapheme-boundary helpers for TextKit geometry.
class_name TextKitGraphemeMap
extends RefCounted


## Returns the next grapheme boundary at or after [param column].
static func snap_forward(editor: TextEdit, line: int, column: int) -> int:
	if editor == null:
		return column
	return editor.get_next_composite_character_column(line, column)


## Returns the previous grapheme boundary at or before [param column].
static func snap_backward(editor: TextEdit, line: int, column: int) -> int:
	if editor == null:
		return column
	return editor.get_previous_composite_character_column(line, column)


## Moves a raw offset forward to the next grapheme boundary.
static func snap_offset_forward(editor: TextEdit, text: String, offset: int) -> int:
	if editor == null:
		return clampi(offset, 0, text.length())
	var normalized: String = TextKitTextMap.normalize(text)
	var clamped: int = clampi(offset, 0, normalized.length())
	var position: Vector2i = TextKitTextMap.line_column_at_offset(normalized, clamped)
	var snapped: int = snap_forward(editor, position.x, position.y)
	return TextKitTextMap.offset_at_line_column(normalized, position.x, snapped)


## Moves a raw offset backward to the previous grapheme boundary.
static func snap_offset_backward(editor: TextEdit, text: String, offset: int) -> int:
	if editor == null:
		return clampi(offset, 0, text.length())
	var normalized: String = TextKitTextMap.normalize(text)
	var clamped: int = clampi(offset, 0, normalized.length())
	var position: Vector2i = TextKitTextMap.line_column_at_offset(normalized, clamped)
	var snapped: int = snap_backward(editor, position.x, position.y)
	return TextKitTextMap.offset_at_line_column(normalized, position.x, snapped)
