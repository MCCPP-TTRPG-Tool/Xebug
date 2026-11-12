## TextKitLineField single-line configuration tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _path_descriptor() -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"test.line"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	return descriptor


func test_single_line_defaults() -> Dictionary:
	var field: TextKitLineField = TextKitLineField.new(_path_descriptor())
	var edit: CodeEdit = field.get_editor()
	if edit == null:
		field.free()
		return Support.fail("line field should create a CodeEdit")
	if edit.caret_multiple:
		field.free()
		return Support.fail("caret_multiple should be disabled")
	if edit.context_menu_enabled:
		field.free()
		return Support.fail("context menu should be disabled")
	if edit.tab_input_mode:
		field.free()
		return Support.fail("tab input should be disabled")
	if edit.code_completion_enabled:
		field.free()
		return Support.fail("code completion should be disabled")
	if edit.symbol_lookup_on_click:
		field.free()
		return Support.fail("symbol lookup should be disabled")
	if edit.auto_brace_completion_enabled:
		field.free()
		return Support.fail("brace completion should be disabled")
	if edit.line_folding:
		field.free()
		return Support.fail("line folding should be disabled")
	if edit.gutters_draw_line_numbers:
		field.free()
		return Support.fail("line numbers should be disabled")
	if edit.wrap_mode != TextEdit.LINE_WRAPPING_NONE:
		field.free()
		return Support.fail("wrap mode should be none")
	field.free()
	return Support.ok()


func test_single_line_sanitizes_newlines() -> Dictionary:
	var field: TextKitLineField = TextKitLineField.new(_path_descriptor())
	field.text = "a\nb"
	if field.get_value() != "a b":
		field.free()
		return Support.fail("newline should be replaced with a space")
	field.free()
	return Support.ok()


func test_create_single_line_option() -> Dictionary:
	var field: TextKitField = TextKitField.create(_path_descriptor(), {"single_line": true})
	if field == null:
		return Support.fail("create returned null")
	if not (field is TextKitLineField):
		field.free()
		return Support.fail("single_line option should return TextKitLineField")
	field.free()
	return Support.ok()
