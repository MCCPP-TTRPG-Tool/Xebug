## TextKitTextMap offset/line/column tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func test_normalize_line_endings() -> Dictionary:
	if TextKitTextMap.normalize("a\r\nb\rc") != "a\nb\nc":
		return Support.fail("CRLF/CR normalization wrong")
	return Support.ok()


func test_line_column_at_offset() -> Dictionary:
	var text: String = "ab\ncd"
	if TextKitTextMap.line_column_at_offset(text, 0) != Vector2i(0, 0):
		return Support.fail("offset 0 wrong")
	if TextKitTextMap.line_column_at_offset(text, 1) != Vector2i(0, 1):
		return Support.fail("offset 1 wrong")
	if TextKitTextMap.line_column_at_offset(text, 2) != Vector2i(0, 2):
		return Support.fail("offset 2 wrong")
	if TextKitTextMap.line_column_at_offset(text, 3) != Vector2i(1, 0):
		return Support.fail("offset 3 wrong")
	if TextKitTextMap.line_column_at_offset(text, 4) != Vector2i(1, 1):
		return Support.fail("offset 4 wrong")
	if TextKitTextMap.line_column_at_offset(text, 5) != Vector2i(1, 2):
		return Support.fail("offset 5 wrong")
	return Support.ok()


func test_offset_at_line_column() -> Dictionary:
	var text: String = "ab\ncd"
	if TextKitTextMap.offset_at_line_column(text, 0, 2) != 2:
		return Support.fail("line 0 col 2 wrong")
	if TextKitTextMap.offset_at_line_column(text, 1, 0) != 3:
		return Support.fail("line 1 col 0 wrong")
	if TextKitTextMap.offset_at_line_column(text, 1, 1) != 4:
		return Support.fail("line 1 col 1 wrong")
	if TextKitTextMap.offset_at_line_column(text, 1, 99) != 5:
		return Support.fail("column should clamp to line end")
	if TextKitTextMap.offset_at_line_column(text, 99, 0) != text.length():
		return Support.fail("line should clamp to text end")
	return Support.ok()


func test_offset_round_trip() -> Dictionary:
	var text: String = "ab\ncd"
	for offset: int in range(text.length() + 1):
		var position: Vector2i = TextKitTextMap.line_column_at_offset(text, offset)
		var mapped: int = TextKitTextMap.offset_at_line_column(text, position.x, position.y)
		if mapped != offset:
			return Support.fail("round-trip failed at %d -> %s -> %d" % [offset, str(position), mapped])
	return Support.ok()


func test_line_count() -> Dictionary:
	if TextKitTextMap.line_count("") != 1:
		return Support.fail("empty text should be one line")
	if TextKitTextMap.line_count("a") != 1:
		return Support.fail("single line count wrong")
	if TextKitTextMap.line_count("a\n") != 2:
		return Support.fail("trailing newline should add a line")
	if TextKitTextMap.line_count("a\nb") != 2:
		return Support.fail("two-line count wrong")
	return Support.ok()


func test_line_text() -> Dictionary:
	var text: String = "a\nb"
	if TextKitTextMap.line_text(text, 0) != "a":
		return Support.fail("line 0 text wrong")
	if TextKitTextMap.line_text(text, 1) != "b":
		return Support.fail("line 1 text wrong")
	if not TextKitTextMap.line_text(text, 2).is_empty():
		return Support.fail("out-of-range line should be empty")
	return Support.ok()


func test_clamps_negative_inputs() -> Dictionary:
	if TextKitTextMap.line_column_at_offset("abc", -5) != Vector2i(0, 0):
		return Support.fail("negative offset should clamp")
	if TextKitTextMap.offset_at_line_column("abc", -1, -1) != 0:
		return Support.fail("negative line/column should clamp")
	return Support.ok()
