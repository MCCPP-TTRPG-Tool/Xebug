## Cross-field/reference validator tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")

class FakeField:
	extends RefCounted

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


func _library(values: Array[String]) -> TextKitArrayLibrary:
	var library: TextKitArrayLibrary = TextKitArrayLibrary.new()
	for value: String in values:
		var entry: TextKitEntry = TextKitEntry.new()
		entry.value = value
		library.entries.append(entry)
	return library


func _context(text: String) -> TextKitValidationContext:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"test.cross"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	return TextKitValidationContext.new(null, descriptor, text, 1)


func _tokens(text: String) -> Array[TextKitToken]:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	return tokenizer.tokenize(text, 1).tokens


func test_library_reference_and_quickfix() -> Dictionary:
	var context: TextKitValidationContext = _context("modd")
	context.metadata[&"libraries"] = {&"modes": _library(["mode", "model"])}
	var validator: TextKitCrossValidator = TextKitCrossValidator.new({
		"library_id": &"modes",
		"kind": TextKitTokenKind.PATH_SEGMENT,
	})
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(
		_tokens("modd"),
		context
	)
	if diagnostics.size() != 1 or diagnostics[0].code != TextKitDiagnosticCode.UNKNOWN_VALUE:
		return Support.fail("library reference should report unknown_value")
	if diagnostics[0].span.start != 0 or diagnostics[0].span.end != 4:
		return Support.fail("library reference span wrong")
	if diagnostics[0].quickfixes.is_empty():
		return Support.fail("library reference should offer a quickfix")
	if diagnostics[0].quickfixes[0].replacement != "mode" and diagnostics[0].quickfixes[0].replacement != "model":
		return Support.fail("library quickfix replacement wrong")
	return Support.ok()


func test_peer_field_reference_with_separator() -> Dictionary:
	var peer: FakeField = FakeField.new()
	peer.value = "mode,other"
	var context: TextKitValidationContext = _context("mode.missing")
	context.metadata[&"fields"] = {&"test.peer": peer}
	var validator: TextKitCrossValidator = TextKitCrossValidator.new({
		"field_id": &"test.peer",
		"separator": ",",
		"kind": TextKitTokenKind.PATH_SEGMENT,
	})
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(
		_tokens("mode.missing"),
		context
	)
	if diagnostics.size() != 1:
		return Support.fail("only the missing peer value should fail")
	if diagnostics[0].span.start != 5 or diagnostics[0].span.end != 12:
		return Support.fail("peer reference span wrong")
	return Support.ok()


func test_explicit_allowed_values() -> Dictionary:
	var validator: TextKitCrossValidator = TextKitCrossValidator.new({
		"allowed_values": ["mode"],
		"kind": TextKitTokenKind.PATH_SEGMENT,
	})
	var context: TextKitValidationContext = _context("modd")
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(_tokens("modd"), context)
	if diagnostics.size() != 1 or diagnostics[0].code != TextKitDiagnosticCode.UNKNOWN_VALUE:
		return Support.fail("explicit allowed values should be enforced")
	if diagnostics[0].quickfixes.is_empty() or diagnostics[0].quickfixes[0].replacement != "mode":
		return Support.fail("explicit allowed values should produce a quickfix")
	return Support.ok()


func test_missing_peer_is_optional_by_default() -> Dictionary:
	var validator: TextKitCrossValidator = TextKitCrossValidator.new({
		"field_id": &"test.missing",
		"kind": TextKitTokenKind.PATH_SEGMENT,
	})
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(
		_tokens("mode"),
		_context("mode")
	)
	if not diagnostics.is_empty():
		return Support.fail("missing optional peer should not produce diagnostics")
	return Support.ok()


func test_required_peer_failure_is_clean() -> Dictionary:
	var validator: TextKitCrossValidator = TextKitCrossValidator.new({
		"field_id": &"test.missing",
		"require_reference": true,
	})
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(
		_tokens("mode"),
		_context("mode")
	)
	if diagnostics.size() != 1 or diagnostics[0].code != TextKitDiagnosticCode.VALIDATOR_FAILED:
		return Support.fail("missing required peer should produce validator_failed")
	return Support.ok()


func test_peer_is_never_validated_recursively() -> Dictionary:
	var peer: FakeField = FakeField.new()
	peer.value = "mode"
	var context: TextKitValidationContext = _context("mode")
	context.metadata[&"fields"] = {&"test.peer": peer}
	var validator: TextKitCrossValidator = TextKitCrossValidator.new({
		"field_id": &"test.peer",
		"kind": TextKitTokenKind.PATH_SEGMENT,
	})
	validator.validate(_tokens("mode"), context)
	context.get_last_diagnostics(&"test.peer")
	if peer.validate_calls != 0:
		return Support.fail("cross validator must not call peer validate()")
	return Support.ok()


func test_null_inputs_fail_cleanly() -> Dictionary:
	var validator: TextKitCrossValidator = TextKitCrossValidator.new({"allowed_values": ["mode"]})
	var empty: Array[TextKitToken] = []
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(empty, null)
	if diagnostics.size() != 1 or diagnostics[0].code != TextKitDiagnosticCode.VALIDATOR_FAILED:
		return Support.fail("null context should produce validator_failed")
	return Support.ok()


func test_config_errors() -> Dictionary:
	var validator: TextKitCrossValidator = TextKitCrossValidator.new({"id": "", "max_quickfixes": -1})
	var errors: Array[String] = validator.validate_config()
	if errors.is_empty():
		return Support.fail("cross validator without a reference should be invalid")
	var valid: TextKitCrossValidator = TextKitCrossValidator.new({"allowed_values": ["mode"]})
	if not valid.validate_config().is_empty():
		return Support.fail("valid cross config should not report errors")
	return Support.ok()
