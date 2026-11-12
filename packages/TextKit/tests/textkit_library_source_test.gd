## Library source variants and field stale-request tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")

class AsyncLibrary:
	extends TextKitLibrary

	var last_request_id: int = -1
	var cancelled_ids: Array[int] = []

	func is_async() -> bool:
		return true

	func request_suggest(_prefix: String, _limit: int) -> int:
		last_request_id = allocate_request_id()
		return last_request_id

	func cancel_request(request_id: int) -> void:
		cancelled_ids.append(request_id)
		super.cancel_request(request_id)


func _entry(value: String, label: String = "") -> TextKitEntry:
	return TextKitEntry.new(value, label)


func _path_descriptor() -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"test.library_source"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	return descriptor


func test_array_library_dictionary_source() -> Dictionary:
	var library: TextKitArrayLibrary = TextKitArrayLibrary.new({
		"mode": "Mode",
		"map": {"label": "Map", "description": "A map"},
	})
	if library.entries.size() != 2:
		return Support.fail("dictionary source should create two entries")
	var mode: TextKitEntry = library.lookup("mode")
	if mode == null or mode.label != "Mode":
		return Support.fail("dictionary label was not applied")
	var map_entry: TextKitEntry = library.lookup("map")
	if map_entry == null or map_entry.description != "A map":
		return Support.fail("dictionary entry fields were not applied")
	return Support.ok()


func test_array_library_entry_source() -> Dictionary:
	var source: Array[TextKitEntry] = [_entry("mode"), _entry("model")]
	var library: TextKitArrayLibrary = TextKitArrayLibrary.new(source)
	if library.entries.size() != 2 or library.lookup("model") == null:
		return Support.fail("entry array source was not applied")
	return Support.ok()


func test_callable_library_dictionary_result() -> Dictionary:
	var library: TextKitCallableLibrary = TextKitCallableLibrary.new(
		func(_prefix: String, _limit: int) -> Dictionary:
			return {"mode": "Mode", "model": "Model"}
	)
	var entries: Array[TextKitEntry] = library.suggest("mo", 10)
	if entries.size() != 2:
		return Support.fail("dictionary provider result was not normalized")
	if library.lookup("mode") == null or library.lookup("mode").label != "Mode":
		return Support.fail("dictionary provider labels were lost")
	return Support.ok()


func test_cancelled_async_result_is_suppressed() -> Dictionary:
	var library: TextKitLibrary = TextKitLibrary.new()
	var received: Array[int] = []
	library.suggestions_ready.connect(
		func(request_id: int, _entries: Array[TextKitEntry]) -> void:
			received.append(request_id)
	)
	var request_id: int = library.allocate_request_id()
	library.cancel_request(request_id)
	library.notify_suggestions(request_id, [_entry("mode")])
	if not received.is_empty():
		return Support.fail("cancelled result should not be emitted")
	if not library.is_cancelled(request_id):
		return Support.fail("request should be marked cancelled")
	return Support.ok()


func test_field_cancels_stale_async_request() -> Dictionary:
	var library: AsyncLibrary = AsyncLibrary.new()
	var field: TextKitField = TextKitField.create(_path_descriptor())
	field.set_library(library)
	field.text = "mod"
	field.get_editor().set_caret_line(0)
	field.get_editor().set_caret_column(3)
	if not field.open_suggestions():
		field.free()
		return Support.fail("async suggestions should open")
	var request_id: int = library.last_request_id
	if request_id <= 0:
		field.free()
		return Support.fail("async library should allocate a request id")
	field.set_value("other", false)
	if not library.cancelled_ids.has(request_id):
		field.free()
		return Support.fail("text change should cancel the pending request")
	library.notify_suggestions(request_id, [_entry("mode")])
	if not field.get_popup().get_entries().is_empty():
		field.free()
		return Support.fail("stale async result should be ignored")
	field.free()
	return Support.ok()


func test_field_library_override_wins() -> Dictionary:
	var descriptor: TextKitDescriptor = _path_descriptor()
	descriptor.libraries[TextKitTokenKind.PATH_SEGMENT] = TextKitArrayLibrary.new(["descriptor"])
	var override: TextKitArrayLibrary = TextKitArrayLibrary.new(["override"])
	var field: TextKitField = TextKitField.create(descriptor)
	field.set_library(override)
	field.text = "ove"
	field.get_editor().set_caret_column(3)
	field.open_suggestions()
	var entries: Array[TextKitEntry] = field.get_popup().get_entries()
	if entries.is_empty() or entries[0].value != "override":
		field.free()
		return Support.fail("explicit library override should win")
	field.free()
	return Support.ok()


func test_exact_binding_wins_over_generic_priority() -> Dictionary:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.tokenizer = TextKitPathTokenizer.new()
	var direct: TextKitArrayLibrary = TextKitArrayLibrary.new(["direct"])
	var exact_library: TextKitArrayLibrary = TextKitArrayLibrary.new(["exact"])
	descriptor.libraries[TextKitTokenKind.PATH_SEGMENT] = direct
	var generic: TextKitLibraryBinding = TextKitLibraryBinding.new(
		TextKitTokenKind.PATH_SEGMENT, -1, TextKitArrayLibrary.new(["generic"]), 100
	)
	var exact: TextKitLibraryBinding = TextKitLibraryBinding.new(
		TextKitTokenKind.PATH_SEGMENT, 1, exact_library, 0
	)
	descriptor.library_bindings.append(generic)
	descriptor.library_bindings.append(exact)
	var token: TextKitToken = TextKitToken.new()
	token.kind = TextKitTokenKind.PATH_SEGMENT
	token.segment_index = 1
	if descriptor.library_for(token) != exact_library:
		return Support.fail("exact segment binding should beat generic priority")
	token.segment_index = 0
	if descriptor.library_for(token) != generic.library:
		return Support.fail("generic binding should apply when no exact binding matches")
	return Support.ok()
