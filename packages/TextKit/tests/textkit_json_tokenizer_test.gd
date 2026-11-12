## JSON tokenizer tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _tokenizer() -> TextKitJsonTokenizer:
	return TextKitJsonTokenizer.new()


func test_keys_and_values() -> Dictionary:
	var text: String = "{\"allow_tags\": [\"x\", \"y\"], \"enabled\": true, \"count\": 3}"
	var result: TextKitTokenization = _tokenizer().tokenize(text, 1)
	if result.error != &"":
		return Support.fail("valid JSON reported an error")
	if result.tokens.size() != 7:
		return Support.fail("expected 7 key/value tokens, got %d" % result.tokens.size())
	if result.tokens[0].kind != TextKitTokenKind.JSON_KEY:
		return Support.fail("first token should be a key")
	if not Support.resolved_ok(result.tokens[0], "allow_tags"):
		return Support.fail("key resolution wrong")
	if result.tokens[1].kind != TextKitTokenKind.JSON_VALUE:
		return Support.fail("array string should be a value")
	if not Support.resolved_ok(result.tokens[1], "x"):
		return Support.fail("string value resolution wrong")
	if not Support.resolved_ok(result.tokens[5], "count"):
		return Support.fail("count key resolution wrong")
	if not Support.resolved_ok(result.tokens[6], "3"):
		return Support.fail("number value should keep raw text")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_escaped_string() -> Dictionary:
	var text: String = "{\"name\": \"a\\\"b\\\\c\\n\"}"
	var result: TextKitTokenization = _tokenizer().tokenize(text, 1)
	if result.tokens.size() != 2:
		return Support.fail("expected key and value")
	if not Support.resolved_ok(result.tokens[1], "a\"b\\c\n"):
		return Support.fail("escape resolution wrong: %s" % str(result.tokens[1].resolved))
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_nested_objects() -> Dictionary:
	var text: String = "{\"outer\": {\"inner\": 1}}"
	var result: TextKitTokenization = _tokenizer().tokenize(text, 1)
	if result.tokens.size() != 3:
		return Support.fail("expected outer/inner keys and a value")
	if not Support.resolved_ok(result.tokens[0], "outer"):
		return Support.fail("outer key wrong")
	if not Support.resolved_ok(result.tokens[1], "inner"):
		return Support.fail("inner key wrong")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_invalid_missing_value_reports_error() -> Dictionary:
	var result: TextKitTokenization = _tokenizer().tokenize("{\"a\": }", 1)
	if result.error != &"invalid_json":
		return Support.fail("expected invalid_json")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_unterminated_string_reports_error() -> Dictionary:
	var result: TextKitTokenization = _tokenizer().tokenize("{\"a\": \"unterminated", 1)
	if result.error != &"invalid_json":
		return Support.fail("expected invalid_json")
	if result.tokens.is_empty():
		return Support.fail("expected a best-effort token")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_empty_text_reports_error() -> Dictionary:
	var result: TextKitTokenization = _tokenizer().tokenize("", 1)
	if result.error != &"invalid_json":
		return Support.fail("empty text should be invalid JSON")
	if not result.tokens.is_empty():
		return Support.fail("empty text should have no tokens")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_plan_replace_quotes_keys_and_strings() -> Dictionary:
	var tokenizer: TextKitJsonTokenizer = _tokenizer()
	var result: TextKitTokenization = tokenizer.tokenize("{\"a\": \"x\", \"n\": 1}", 1)
	var key_plan: TextKitEditPlan = tokenizer.plan_replace(result.tokens[0], "b")
	var text_after_key: String = key_plan.apply_to_text(result.text)
	if text_after_key != "{\"b\": \"x\", \"n\": 1}":
		return Support.fail("key replacement was not quoted")
	var value_plan: TextKitEditPlan = tokenizer.plan_replace(result.tokens[1], "y")
	var text_after_value: String = value_plan.apply_to_text(result.text)
	if text_after_value != "{\"a\": \"y\", \"n\": 1}":
		return Support.fail("string value replacement was not quoted")
	var number_plan: TextKitEditPlan = tokenizer.plan_replace(result.tokens[3], "2")
	var text_after_number: String = number_plan.apply_to_text(result.text)
	if text_after_number != "{\"a\": \"x\", \"n\": 2}":
		return Support.fail("number replacement should stay raw")
	return Support.ok()


func test_quote_round_trip() -> Dictionary:
	var value: String = "a\"b\\c\n"
	var quoted: String = TextKitJsonTokenizer.quote(value)
	var result: TextKitTokenization = _tokenizer().tokenize("{\"k\": %s}" % quoted, 1)
	if not Support.resolved_ok(result.tokens[1], value):
		return Support.fail("quoted value did not round-trip")
	return Support.ok()


func test_unicode_escape() -> Dictionary:
	var result: TextKitTokenization = _tokenizer().tokenize("{\"k\": \"\\u263A\"}", 1)
	if not Support.resolved_ok(result.tokens[1], "☺"):
		return Support.fail("unicode escape resolution wrong")
	return Support.ok()


func test_key_with_whitespace() -> Dictionary:
	var result: TextKitTokenization = _tokenizer().tokenize("\"key\" : 1", 1)
	if result.tokens.is_empty():
		return Support.fail("expected tokens")
	if result.tokens[0].kind != TextKitTokenKind.JSON_KEY:
		return Support.fail("whitespace before colon should still be a key")
	return Support.ok()


func test_vocabulary_validator_on_json_values() -> Dictionary:
	var library: TextKitArrayLibrary = TextKitArrayLibrary.new()
	for value: String in ["x", "y"]:
		var entry: TextKitEntry = TextKitEntry.new()
		entry.value = value
		library.entries.append(entry)
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.tokenizer = TextKitJsonTokenizer.new()
	descriptor.libraries[TextKitTokenKind.JSON_VALUE] = library
	var text: String = "{\"a\": \"x\", \"b\": \"z\"}"
	var tokens: Array[TextKitToken] = descriptor.tokenizer.tokenize(text, 1).tokens
	var context: TextKitValidationContext = TextKitValidationContext.new(null, descriptor, text, 1)
	var validator: TextKitVocabularyValidator = TextKitVocabularyValidator.new(TextKitTokenKind.JSON_VALUE)
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(tokens, context)
	if diagnostics.size() != 1:
		return Support.fail("expected one unknown JSON value diagnostic, got %d" % diagnostics.size())
	if diagnostics[0].code != TextKitDiagnosticCode.UNKNOWN_VALUE:
		return Support.fail("JSON value diagnostic code wrong")
	return Support.ok()
