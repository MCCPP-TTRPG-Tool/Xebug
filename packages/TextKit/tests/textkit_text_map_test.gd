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


func test_large_field_sweep_matches_reference() -> Dictionary:
	var text: String = _make_text(10000)
	var expected_line: int = 0
	var expected_column: int = 0
	var started: int = Time.get_ticks_usec()
	for offset: int in range(text.length() + 1):
		var actual: Vector2i = TextKitTextMap.line_column_at_offset(text, offset)
		if actual != Vector2i(expected_line, expected_column):
			return Support.fail("large sweep mismatch at %d: %s" % [offset, str(actual)])
		if offset < text.length() and text.unicode_at(offset) == 10:
			expected_line += 1
			expected_column = 0
		else:
			expected_column += 1
	var elapsed: int = Time.get_ticks_usec() - started
	if elapsed > 1500000:
		return Support.fail("10k sweep too slow (O(n^2) regression): %d us" % elapsed)
	return Support.ok()


func test_crlf_sweep_matches_normalized_offsets() -> Dictionary:
	var raw: String = "ab\r\ncd\r\nef"
	var normalized: String = TextKitTextMap.normalize(raw)
	if TextKitTextMap.line_count(raw) != 3:
		return Support.fail("CRLF line count wrong")
	for offset: int in range(normalized.length() + 1):
		var expected: Vector2i = _reference_position(normalized, offset)
		var actual: Vector2i = TextKitTextMap.line_column_at_offset(raw, offset)
		if actual != expected:
			return Support.fail("CRLF offset %d: %s != %s" % [offset, str(actual), str(expected)])
		if TextKitTextMap.offset_at_line_column(raw, expected.x, expected.y) != offset:
			return Support.fail("CRLF round-trip failed at %d" % offset)
	return Support.ok()


func test_trailing_newline_stays_last_empty_line() -> Dictionary:
	if TextKitTextMap.line_column_at_offset("a\n", 2) != Vector2i(1, 0):
		return Support.fail("offset after trailing newline should be line 1, column 0")
	if TextKitTextMap.offset_at_line_column("a\n", 1, 0) != 2:
		return Support.fail("trailing empty line should start at text end")
	if not TextKitTextMap.line_text("a\n", 1).is_empty():
		return Support.fail("trailing empty line should have empty text")
	return Support.ok()


func test_cache_tracks_text_switches() -> Dictionary:
	var first: String = "a\nbc"
	var second: String = "ab\nc"
	if TextKitTextMap.line_column_at_offset(first, 2) != Vector2i(1, 0):
		return Support.fail("first text cache wrong")
	if TextKitTextMap.line_column_at_offset(second, 2) != Vector2i(0, 2):
		return Support.fail("same-length text switch reused stale cache")
	if TextKitTextMap.line_column_at_offset(first, 2) != Vector2i(1, 0):
		return Support.fail("switching back reused stale cache")
	TextKitTextMap.rebuild(second)
	if TextKitTextMap.line_count(second) != 2:
		return Support.fail("explicit rebuild wrong")
	return Support.ok()


func _reference_position(normalized: String, offset: int) -> Vector2i:
	var line: int = 0
	var column: int = 0
	for index: int in range(clampi(offset, 0, normalized.length())):
		if normalized.unicode_at(index) == 10:
			line += 1
			column = 0
		else:
			column += 1
	return Vector2i(line, column)


func _make_text(length: int) -> String:
	var unit: String = "segment token value node path here"
	var parts: PackedStringArray = PackedStringArray()
	while true:
		parts.append(unit)
		var joined: String = "\n".join(parts)
		if joined.length() >= length:
			return joined.substr(0, length)
	return ""
