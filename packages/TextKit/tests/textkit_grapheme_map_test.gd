## Grapheme helper tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func test_ascii_snapping() -> Dictionary:
	var editor: CodeEdit = CodeEdit.new()
	add_child(editor)
	editor.text = "abc"
	if TextKitGraphemeMap.snap_forward(editor, 0, 1) != 2:
		editor.free()
		return Support.fail("ASCII forward boundary should be 2")
	if TextKitGraphemeMap.snap_backward(editor, 0, 1) != 0:
		editor.free()
		return Support.fail("ASCII backward boundary should be 0")
	editor.free()
	return Support.ok()


func test_offset_snapping() -> Dictionary:
	var editor: CodeEdit = CodeEdit.new()
	add_child(editor)
	editor.text = "abc"
	if TextKitGraphemeMap.snap_offset_forward(editor, "abc", 1) != 2:
		editor.free()
		return Support.fail("offset forward boundary wrong")
	if TextKitGraphemeMap.snap_offset_backward(editor, "abc", 1) != 0:
		editor.free()
		return Support.fail("offset backward boundary wrong")
	editor.free()
	return Support.ok()


func test_null_editor_clamps() -> Dictionary:
	if TextKitGraphemeMap.snap_offset_forward(null, "abc", 99) != 3:
		return Support.fail("null editor should clamp to text length")
	if TextKitGraphemeMap.snap_offset_backward(null, "abc", -2) != 0:
		return Support.fail("null editor should clamp negative offsets")
	return Support.ok()
