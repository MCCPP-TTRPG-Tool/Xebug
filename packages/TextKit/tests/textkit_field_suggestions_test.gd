## Field suggestion popup and substitution tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")

class FakeAsyncLibrary:
	extends TextKitLibrary

	var cancelled: int = -1

	func is_async() -> bool:
		return true

	func request_suggest(_prefix: String, _limit: int) -> int:
		return 7

	func cancel_request(request_id: int) -> void:
		cancelled = request_id


func _entry(value: String) -> TextKitEntry:
	var entry: TextKitEntry = TextKitEntry.new()
	entry.value = value
	return entry


func _library(values: Array[String]) -> TextKitArrayLibrary:
	var library: TextKitArrayLibrary = TextKitArrayLibrary.new()
	for value: String in values:
		library.entries.append(_entry(value))
	return library


func _descriptor(library: TextKitLibrary) -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"test.suggestions"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	descriptor.libraries[TextKitTokenKind.PATH_SEGMENT] = library
	return descriptor


func test_open_and_accept_suggestion() -> Dictionary:
	var field: TextKitField = TextKitField.create(_descriptor(_library(["mode", "model"])))
	field.text = "mod"
	field.get_editor().set_caret_line(0)
	field.get_editor().set_caret_column(3)
	field.open_suggestions()
	var popup: TextKitPopup = field.get_popup()
	if popup == null or popup.get_entries().is_empty():
		field.free()
		return Support.fail("popup should contain suggestions")
	if popup.get_selected_entry().value != "mode":
		field.free()
		return Support.fail("mode should be selected first")
	popup.accept_selected()
	if field.get_value() != "mode":
		field.free()
		return Support.fail("suggestion was not substituted")
	field.free()
	return Support.ok()


func test_per_segment_binding() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor(_library(["mode"]))
	var authored: TextKitLibraryBinding = TextKitLibraryBinding.new()
	authored.kind = TextKitTokenKind.PATH_SEGMENT
	authored.segment_index = 1
	authored.library = _library(["authored"])
	authored.priority = 10
	descriptor.library_bindings.append(authored)

	var field: TextKitField = TextKitField.create(descriptor)
	field.text = "mode.authore"
	field.get_editor().set_caret_line(0)
	field.get_editor().set_caret_column(12)
	field.open_suggestions()
	var popup: TextKitPopup = field.get_popup()
	if popup == null or popup.get_entries().is_empty():
		field.free()
		return Support.fail("segment binding should provide entries")
	if popup.get_selected_entry().value != "authored":
		field.free()
		return Support.fail("bound segment library was not used")
	popup.accept_selected()
	if field.get_value() != "mode.authored":
		field.free()
		return Support.fail("per-segment substitution failed")
	field.free()
	return Support.ok()


func test_apply_edit_plan() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor(_library(["x"]))
	var field: TextKitField = TextKitField.create(descriptor)
	field.text = "a.b"
	var token: TextKitToken = field.get_tokens()[0]
	var plan: TextKitEditPlan = descriptor.tokenizer.plan_replace(
		token, "x", field.get_generation()
	)
	if not field.apply_edit_plan(plan):
		field.free()
		return Support.fail("apply_edit_plan returned false")
	if field.get_value() != "x.b":
		field.free()
		return Support.fail("edit plan applied wrong")
	if field.get_tokens().size() != 2:
		field.free()
		return Support.fail("tokens were not refreshed after edit")
	field.free()
	return Support.ok()


func test_native_completion_disabled() -> Dictionary:
	var field: TextKitField = TextKitField.create(_descriptor(_library(["mode"])))
	if field.get_editor().code_completion_enabled:
		field.free()
		return Support.fail("native code completion should be disabled")
	if field.get_editor().symbol_lookup_on_click:
		field.free()
		return Support.fail("symbol lookup should be disabled")
	field.free()
	return Support.ok()


func test_close_popup() -> Dictionary:
	var field: TextKitField = TextKitField.create(_descriptor(_library(["mode"])))
	field.text = "mod"
	field.get_editor().set_caret_column(3)
	field.open_suggestions()
	field.close_popup()
	if field.get_popup().is_open():
		field.free()
		return Support.fail("close_popup should hide the popup")
	field.free()
	return Support.ok()


func test_keyboard_navigation_and_accept() -> Dictionary:
	var field: TextKitField = TextKitField.create(_descriptor(_library(["mode", "model"])))
	add_child(field)
	field.size = Vector2(400, 60)
	field.text = "mod"
	field.get_editor().set_caret_line(0)
	field.get_editor().set_caret_column(3)
	field.open_suggestions()
	var popup: TextKitPopup = field.get_popup()
	if not popup.is_open():
		field.free()
		return Support.fail("popup did not open")
	var down: InputEventKey = InputEventKey.new()
	down.pressed = true
	down.keycode = KEY_DOWN
	field.get_editor().gui_input.emit(down)
	if popup.get_selected_index() != 1:
		field.free()
		return Support.fail("Down did not move the selection")
	var enter: InputEventKey = InputEventKey.new()
	enter.pressed = true
	enter.keycode = KEY_ENTER
	field.get_editor().gui_input.emit(enter)
	if field.get_value() != "model":
		field.free()
		return Support.fail("Enter did not accept the selected suggestion")
	field.free()
	return Support.ok()


func test_async_library_fills_popup() -> Dictionary:
	var library: FakeAsyncLibrary = FakeAsyncLibrary.new()
	var field: TextKitField = TextKitField.create(_descriptor(library))
	add_child(field)
	field.size = Vector2(400, 60)
	field.text = "mod"
	field.get_editor().set_caret_line(0)
	field.get_editor().set_caret_column(3)
	field.open_suggestions()
	var popup: TextKitPopup = field.get_popup()
	if not popup.is_open():
		field.free()
		return Support.fail("popup did not open for async library")
	if not popup.get_entries().is_empty():
		field.free()
		return Support.fail("async popup should start empty")
	library.notify_suggestions(7, [_entry("mode")])
	if popup.get_entries().size() != 1:
		field.free()
		return Support.fail("async result did not fill the popup")
	popup.accept_selected()
	if field.get_value() != "mode":
		field.free()
		return Support.fail("async suggestion was not substituted")
	field.free()
	return Support.ok()
