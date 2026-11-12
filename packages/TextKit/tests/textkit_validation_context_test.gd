## Validation context field/library/diagnostic resolution tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")

class FakeField:
	extends RefCounted

	var field_id: StringName = &""
	var value: String = ""
	var diagnostics: Array[TextKitDiagnostic] = []
	var validate_calls: int = 0

	func get_value() -> String:
		return value

	func get_diagnostics() -> Array[TextKitDiagnostic]:
		return diagnostics

	func validate() -> Array[TextKitDiagnostic]:
		validate_calls += 1
		return diagnostics


func _descriptor(field_id: StringName = &"test.context") -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = field_id
	descriptor.tokenizer = TextKitPathTokenizer.new()
	return descriptor


func _diagnostic(code: StringName) -> TextKitDiagnostic:
	var diagnostic: TextKitDiagnostic = TextKitDiagnostic.new()
	diagnostic.code = code
	diagnostic.message = String(code)
	return diagnostic


func test_resolves_own_field_by_id() -> Dictionary:
	var field: FakeField = FakeField.new()
	field.field_id = &"test.context"
	var context: TextKitValidationContext = TextKitValidationContext.new()
	context.field = field
	context.descriptor = _descriptor()
	if context.get_field(&"test.context") != field:
		return Support.fail("context should resolve its own field")
	if context.get_field(&"test.other") != null:
		return Support.fail("unknown field id should return null")
	return Support.ok()


func test_resolves_peer_field_from_metadata() -> Dictionary:
	var peer: FakeField = FakeField.new()
	peer.field_id = &"test.peer"
	peer.value = "available"
	var context: TextKitValidationContext = TextKitValidationContext.new()
	context.metadata[&"fields"] = {&"test.peer": peer}
	if context.get_field(&"test.peer") != peer:
		return Support.fail("metadata fields map should resolve a peer")
	if context.get_field(&"missing") != null:
		return Support.fail("missing peer should return null")
	return Support.ok()


func test_resolves_peer_field_from_registry() -> Dictionary:
	var peer: FakeField = FakeField.new()
	var registry: TextKitFieldRegistry = TextKitFieldRegistry.new()
	registry.register(peer, &"test.registered")
	var context: TextKitValidationContext = TextKitValidationContext.new()
	context.metadata[&"field_registry"] = registry
	if context.get_field(&"test.registered") != peer:
		return Support.fail("field registry should resolve a peer")
	registry.unregister(&"test.registered")
	return Support.ok()


func test_resolves_libraries_from_metadata_and_descriptor() -> Dictionary:
	var metadata_library: TextKitArrayLibrary = TextKitArrayLibrary.new(["mode"])
	var descriptor_library: TextKitArrayLibrary = TextKitArrayLibrary.new(["authored"])
	var id_library: TextKitArrayLibrary = TextKitArrayLibrary.new(["race"])
	id_library.id = &"races"
	var descriptor: TextKitDescriptor = _descriptor()
	descriptor.libraries[&"authored"] = descriptor_library
	descriptor.libraries[&"kind_slot"] = id_library
	var context: TextKitValidationContext = TextKitValidationContext.new()
	context.descriptor = descriptor
	context.metadata[&"libraries"] = {&"modes": metadata_library}
	if context.get_library(&"modes") != metadata_library:
		return Support.fail("metadata libraries map should resolve a library")
	if context.get_library(&"authored") != descriptor_library:
		return Support.fail("descriptor libraries should resolve by id")
	if context.get_library(&"races") != id_library:
		return Support.fail("descriptor libraries should resolve by library.id")
	if context.get_library(&"missing") != null:
		return Support.fail("missing library should return null")
	return Support.ok()


func test_last_diagnostics_does_not_validate() -> Dictionary:
	var peer: FakeField = FakeField.new()
	peer.diagnostics.append(_diagnostic(&"peer_error"))
	var context: TextKitValidationContext = TextKitValidationContext.new()
	context.metadata[&"fields"] = {&"test.peer": peer}
	var diagnostics: Array[TextKitDiagnostic] = context.get_last_diagnostics(&"test.peer")
	if diagnostics.size() != 1 or diagnostics[0].code != &"peer_error":
		return Support.fail("last diagnostics should be copied from the peer")
	if peer.validate_calls != 0:
		return Support.fail("get_last_diagnostics must not call validate()")
	if not context.get_last_diagnostics(&"missing").is_empty():
		return Support.fail("missing peer should return an empty array")
	return Support.ok()


func test_context_keeps_generation_and_raw_text() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor()
	var context: TextKitValidationContext = TextKitValidationContext.new(
		null,
		descriptor,
		"mode.authored",
		7,
		{&"origin": &"test"}
	)
	if context.descriptor != descriptor:
		return Support.fail("descriptor was not stored")
	if context.raw_text != "mode.authored" or context.generation != 7:
		return Support.fail("raw text or generation was not stored")
	if context.metadata.get(&"origin", &"") != &"test":
		return Support.fail("metadata constructor argument was not copied")
	return Support.ok()
