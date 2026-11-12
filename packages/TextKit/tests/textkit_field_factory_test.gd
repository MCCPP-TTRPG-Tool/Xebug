## Config-driven TextKit field factory tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func test_path_config_creates_field() -> Dictionary:
	var field: Control = TextKitFieldFactory.create({
		"tokenizer": "path",
		"single_line": true,
		"field_id": "test.factory",
		"placeholder_text": "path",
		"text": "a.b",
		"libraries": {
			"path_segment": ["a", "b"],
		},
	})
	if not (field is TextKitField):
		if field != null:
			field.free()
		return Support.fail("factory did not create a TextKit field")
	var textkit_field: TextKitField = field
	if textkit_field.get_tokens().size() != 2:
		textkit_field.free()
		return Support.fail("factory field tokens wrong")
	if textkit_field.placeholder_text != "path":
		textkit_field.free()
		return Support.fail("factory placeholder wrong")
	textkit_field.free()
	return Support.ok()


func test_single_line_option() -> Dictionary:
	var field: Control = TextKitFieldFactory.create({
		"tokenizer": "word",
		"single_line": true,
		"text": "hello",
	})
	if not (field is TextKitLineField):
		if field != null:
			field.free()
		return Support.fail("single_line config should create TextKitLineField")
	field.free()
	return Support.ok()


func test_csv_and_json_tokenizers() -> Dictionary:
	var csv_field: Control = TextKitFieldFactory.create({"tokenizer": "csv", "text": "a,b"})
	if not (csv_field is TextKitField):
		if csv_field != null:
			csv_field.free()
		return Support.fail("CSV config failed")
	if (csv_field as TextKitField).get_tokens().size() != 2:
		csv_field.free()
		return Support.fail("CSV tokens wrong")
	var json_field: Control = TextKitFieldFactory.create({"tokenizer": "json", "text": "{\"a\": 1}"})
	if not (json_field is TextKitField):
		csv_field.free()
		if json_field != null:
			json_field.free()
		return Support.fail("JSON config failed")
	if (json_field as TextKitField).get_tokens().size() != 2:
		csv_field.free()
		json_field.free()
		return Support.fail("JSON tokens wrong")
	csv_field.free()
	json_field.free()
	return Support.ok()


func test_unknown_tokenizer_returns_null() -> Dictionary:
	if TextKitFieldFactory.create({"tokenizer": "yaml"}) != null:
		return Support.fail("unknown tokenizer should return null")
	return Support.ok()
