## Pure offset <-> line/column mapping for TextKit fields.
##
## TextEdit normalizes CRLF/CR to LF. This helper does the same so token
## offsets and editor positions agree.
class_name TextKitTextMap
extends RefCounted


## Normalizes CRLF/CR line endings to LF.
static func normalize(text: String) -> String:
	return text.replace("\r\n", "\n").replace("\r", "\n")


## Returns the logical line/column for a code-point offset.
static func line_column_at_offset(text: String, offset: int) -> Vector2i:
	var normalized: String = normalize(text)
	var clamped: int = clampi(offset, 0, normalized.length())
	var line: int = 0
	var column: int = 0
	for index: int in range(clamped):
		if normalized.substr(index, 1) == "\n":
			line += 1
			column = 0
		else:
			column += 1
	return Vector2i(line, column)


## Returns the code-point offset for a line/column, clamped to the line.
static func offset_at_line_column(text: String, line: int, column: int) -> int:
	var normalized: String = normalize(text)
	var target_line: int = maxi(line, 0)
	var current_line: int = 0
	var index: int = 0
	while index < normalized.length() and current_line < target_line:
		if normalized.substr(index, 1) == "\n":
			current_line += 1
		index += 1
	if current_line < target_line:
		return normalized.length()
	var line_start: int = index
	var line_end: int = normalized.find("\n", line_start)
	if line_end < 0:
		line_end = normalized.length()
	return line_start + clampi(column, 0, line_end - line_start)


## Returns the number of logical lines (empty text is one line).
static func line_count(text: String) -> int:
	var normalized: String = normalize(text)
	return normalized.count("\n") + 1


## Returns the text of [param line], or an empty string when out of range.
static func line_text(text: String, line: int) -> String:
	var normalized: String = normalize(text)
	var target_line: int = maxi(line, 0)
	var lines: PackedStringArray = normalized.split("\n", true)
	if target_line >= lines.size():
		return ""
	return lines[target_line]
