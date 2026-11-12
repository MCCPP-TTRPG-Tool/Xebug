## Pure TextKit debug API tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _library(values: Array[String]) -> TextKitArrayLibrary:
	var library: TextKitArrayLibrary = TextKitArrayLibrary.new()
	for value: String in values:
		var entry: TextKitEntry = TextKitEntry.new()
		entry.value = value
		library.entries.append(entry)
	return library


func _descriptor(field_id: StringName) -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = field_id
	descriptor.tokenizer = TextKitPathTokenizer.new()
	descriptor.libraries[TextKitTokenKind.PATH_SEGMENT] = _library(["a", "b"])
	descriptor.link_resolver = Callable(self, "_resolver")
	var validators: Array[TextKitValidator] = []
	validators.append(TextKitVocabularyValidator.new(TextKitTokenKind.PATH_SEGMENT))
	descriptor.validators = validators
	return descriptor


func _resolver(token: TextKitToken, _descriptor: TextKitDescriptor) -> Dictionary:
	return {"kind": "registry", "target": token.text}


func _setup() -> Dictionary:
	var registry: TextKitFieldRegistry = TextKitFieldRegistry.new()
	var main: TextKitField = TextKitField.create(_descriptor(&"main"))
	main.text = "a.z"
	var other: TextKitField = TextKitField.create(_descriptor(&"other"))
	other.text = "a.c"
	registry.register(main, &"main")
	registry.register(other, &"other")
	var history: TextKitHistoryStore = TextKitHistoryStore.new("user://textkit_debug_history.json")
	DirAccess.remove_absolute("user://textkit_debug_history.json")
	history.record(&"debug", "secret")
	var api: TextKitDebugAPI = TextKitDebugAPI.new(registry, history)
	return {"registry": registry, "main": main, "other": other, "api": api}


func _teardown(context: Dictionary) -> void:
	var main: TextKitField = context["main"]
	var other: TextKitField = context["other"]
	main.free()
	other.free()
	DirAccess.remove_absolute("user://textkit_debug_history.json")


func test_fields_and_tokens() -> Dictionary:
	var context: Dictionary = _setup()
	var api: TextKitDebugAPI = context["api"]
	var fields_result: Dictionary = api.fields()
	if not fields_result.get("ok", false):
		_teardown(context)
		return Support.fail("fields failed")
	var fields: Array = fields_result.get("result", [])
	if fields.size() != 2:
		_teardown(context)
		return Support.fail("expected two fields")
	var tokens_result: Dictionary = api.tokens(&"main")
	var payload: Dictionary = tokens_result.get("result", {})
	if (payload.get("tokens", []) as Array).size() != 2:
		_teardown(context)
		return Support.fail("token payload wrong")
	_teardown(context)
	return Support.ok()


func test_diagnostics_and_validate() -> Dictionary:
	var context: Dictionary = _setup()
	var api: TextKitDebugAPI = context["api"]
	var validate_result: Dictionary = api.validate(&"main")
	if (validate_result.get("result", []) as Array).size() != 1:
		_teardown(context)
		return Support.fail("validate result wrong")
	var diagnostics_result: Dictionary = api.diagnostics(&"main")
	if (diagnostics_result.get("result", []) as Array).size() != 1:
		_teardown(context)
		return Support.fail("diagnostics result wrong")
	_teardown(context)
	return Support.ok()


func test_suggest_links_stats_compare() -> Dictionary:
	var context: Dictionary = _setup()
	var api: TextKitDebugAPI = context["api"]
	var suggest_result: Dictionary = api.suggest(&"path_segment", "a")
	var entries: Array = suggest_result.get("result", [])
	if entries.is_empty() or entries[0].get("value", "") != "a":
		_teardown(context)
		return Support.fail("suggest result wrong")
	var links_result: Dictionary = api.links(&"main")
	if (links_result.get("result", []) as Array).size() != 2:
		_teardown(context)
		return Support.fail("links result wrong")
	var stats_result: Dictionary = api.stats(&"main")
	if int((stats_result.get("result", {}) as Dictionary).get("tokens", 0)) != 2:
		_teardown(context)
		return Support.fail("stats result wrong")
	var compare_result: Dictionary = api.compare(&"main", &"other")
	var comparison: Dictionary = compare_result.get("result", {})
	if comparison.get("same", []) != ["a"] or comparison.get("missing", []) != ["z"]:
		_teardown(context)
		return Support.fail("compare result wrong")
	_teardown(context)
	return Support.ok()


func test_history_redaction() -> Dictionary:
	var context: Dictionary = _setup()
	var api: TextKitDebugAPI = context["api"]
	var redacted: Dictionary = api.history(&"debug")
	var redacted_result: Dictionary = redacted.get("result", {})
	if not bool(redacted_result.get("redacted", false)):
		_teardown(context)
		return Support.fail("history should be redacted by default")
	var revealed: Dictionary = api.history(&"debug", true)
	var revealed_result: Dictionary = revealed.get("result", {})
	if revealed_result.get("values", []) != ["secret"]:
		_teardown(context)
		return Support.fail("revealed history wrong")
	_teardown(context)
	return Support.ok()


func test_missing_field() -> Dictionary:
	var context: Dictionary = _setup()
	var api: TextKitDebugAPI = context["api"]
	var result: Dictionary = api.tokens(&"missing")
	if bool(result.get("ok", true)):
		_teardown(context)
		return Support.fail("missing field should fail")
	_teardown(context)
	return Support.ok()


func test_field_debug_payload() -> Dictionary:
	var context: Dictionary = _setup()
	var main: TextKitField = context["main"]
	var payload: Dictionary = main.get_debug_payload()
	if String(payload.get("field_id", "")) != "main":
		_teardown(context)
		return Support.fail("payload field id wrong")
	if (payload.get("tokens", []) as Array).size() != 2:
		_teardown(context)
		return Support.fail("payload tokens wrong")
	_teardown(context)
	return Support.ok()
