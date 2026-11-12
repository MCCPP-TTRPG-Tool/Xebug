## TextKitField facade, tokenization, and signal tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _path_descriptor() -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"test.path"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	return descriptor


func test_scene_safe_construction() -> Dictionary:
	var field: TextKitField = TextKitField.new()
	if field.get_editor() == null:
		field.free()
		return Support.fail("field should create a CodeEdit backend")
	field.free()
	return Support.ok()


func test_create_with_descriptor_and_tokens() -> Dictionary:
	var field: TextKitField = TextKitField.create(_path_descriptor())
	if field == null:
		return Support.fail("create returned null")
	field.set_value("a.b", false)
	if field.get_tokens().size() != 2:
		field.free()
		return Support.fail("expected 2 tokens, got %d" % field.get_tokens().size())
	if field.get_tokenization().text != "a.b":
		field.free()
		return Support.fail("tokenization text wrong")
	if field.get_tokenization().generation != field.get_generation():
		field.free()
		return Support.fail("generation mismatch")
	field.free()
	return Support.ok()


func test_text_changed_signal() -> Dictionary:
	var field: TextKitField = TextKitField.create(_path_descriptor())
	var values: Array[String] = []
	field.text_changed.connect(func(new_text: String) -> void: values.append(new_text))
	field.set_value("x.y", true)
	if values.size() != 1 or values[0] != "x.y":
		field.free()
		return Support.fail("text_changed signal wrong: %s" % str(values))
	field.free()
	return Support.ok()


func test_text_submitted_signal() -> Dictionary:
	var field: TextKitField = TextKitField.create(_path_descriptor())
	field.text = "a.b"
	var values: Array[String] = []
	field.text_submitted.connect(func(new_text: String) -> void: values.append(new_text))
	if not field.commit():
		field.free()
		return Support.fail("commit should return true")
	if values.size() != 1 or values[0] != "a.b":
		field.free()
		return Support.fail("text_submitted signal wrong: %s" % str(values))
	field.free()
	return Support.ok()


func test_editable_and_placeholder() -> Dictionary:
	var field: TextKitField = TextKitField.create(_path_descriptor())
	field.placeholder_text = "hint"
	field.editable = false
	if field.get_editor().placeholder_text != "hint":
		field.free()
		return Support.fail("placeholder not forwarded")
	if field.get_editor().editable:
		field.free()
		return Support.fail("editable not forwarded")
	field.free()
	return Support.ok()


func test_set_descriptor_rebuilds_tokens() -> Dictionary:
	var field: TextKitField = TextKitField.new()
	field.set_value("a.b", false)
	if not field.get_tokens().is_empty():
		field.free()
		return Support.fail("free-text field should have no tokens")
	field.set_descriptor(_path_descriptor())
	if field.get_tokens().size() != 2:
		field.free()
		return Support.fail("set_descriptor should rebuild tokens")
	field.free()
	return Support.ok()


func test_create_invalid_descriptor_returns_null() -> Dictionary:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	var field: TextKitField = TextKitField.create(descriptor)
	if field != null:
		field.free()
		return Support.fail("invalid descriptor should return null")
	return Support.ok()


func test_backend_text_change_refreshes() -> Dictionary:
	var field: TextKitField = TextKitField.create(_path_descriptor())
	field.get_editor().text = "a.b"
	field.get_editor().text_changed.emit()
	if field.get_tokens().size() != 2:
		field.free()
		return Support.fail("backend text change should refresh tokens")
	field.free()
	return Support.ok()
