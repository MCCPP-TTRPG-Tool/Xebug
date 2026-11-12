## Vocabulary validator membership, severity, and quickfix tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _library(values: Array[String]) -> TextKitArrayLibrary:
	var library: TextKitArrayLibrary = TextKitArrayLibrary.new()
	for value: String in values:
		var entry: TextKitEntry = TextKitEntry.new()
		entry.value = value
		library.entries.append(entry)
	return library


func _descriptor(library: TextKitLibrary = null) -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"test.vocabulary"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	if library != null:
		descriptor.libraries[TextKitTokenKind.PATH_SEGMENT] = library
	return descriptor


func _context(descriptor: TextKitDescriptor, text: String) -> TextKitValidationContext:
	return TextKitValidationContext.new(null, descriptor, text, 1)


func _tokens(text: String) -> Array[TextKitToken]:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	return tokenizer.tokenize(text, 1).tokens


func test_unknown_value_is_an_error_with_quickfix() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor(_library(["mode", "model"]))
	var validator: TextKitVocabularyValidator = TextKitVocabularyValidator.new(TextKitTokenKind.PATH_SEGMENT)
	var tokens: Array[TextKitToken] = _tokens("modd")
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(tokens, _context(descriptor, "modd"))
	if diagnostics.size() != 1:
		return Support.fail("expected one unknown-value diagnostic")
	var diagnostic: TextKitDiagnostic = diagnostics[0]
	if diagnostic.severity != TextKitDiagnostic.Severity.ERROR:
		return Support.fail("unknown value should be an ERROR")
	if diagnostic.code != TextKitDiagnosticCode.UNKNOWN_VALUE:
		return Support.fail("unknown value code wrong")
	if diagnostic.span.start != 0 or diagnostic.span.end != 4:
		return Support.fail("diagnostic span should cover the token")
	if diagnostic.quickfixes.is_empty():
		return Support.fail("unknown value should offer a quickfix")
	var quickfix: TextKitQuickfix = diagnostic.quickfixes[0]
	if quickfix.span.start != 0 or quickfix.span.end != 4:
		return Support.fail("quickfix span should cover the token")
	if quickfix.diagnostic_code != TextKitDiagnosticCode.UNKNOWN_VALUE:
		return Support.fail("quickfix diagnostic code wrong")
	if quickfix.replacement != "mode" and quickfix.replacement != "model":
		return Support.fail("quickfix replacement should come from the library")
	return Support.ok()


func test_known_value_has_no_diagnostic() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor(_library(["mode"]))
	var validator: TextKitVocabularyValidator = TextKitVocabularyValidator.new(TextKitTokenKind.PATH_SEGMENT)
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(
		_tokens("mode"),
		_context(descriptor, "mode")
	)
	if not diagnostics.is_empty():
		return Support.fail("known value should not produce a diagnostic")
	return Support.ok()


func test_custom_severity() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor(_library(["mode"]))
	var validator: TextKitVocabularyValidator = TextKitVocabularyValidator.new({
		"kind": TextKitTokenKind.PATH_SEGMENT,
		"severity": TextKitDiagnostic.Severity.WARNING,
	})
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(
		_tokens("modd"),
		_context(descriptor, "modd")
	)
	if diagnostics.size() != 1 or diagnostics[0].severity != TextKitDiagnostic.Severity.WARNING:
		return Support.fail("custom severity was not applied")
	return Support.ok()


func test_kind_filter_skips_other_tokens() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor(_library(["mode"]))
	var validator: TextKitVocabularyValidator = TextKitVocabularyValidator.new(TextKitTokenKind.WORD)
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var tokens: Array[TextKitToken] = tokenizer.tokenize("modd", 1).tokens
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(tokens, _context(descriptor, "modd"))
	if not diagnostics.is_empty():
		return Support.fail("kind filter should skip path tokens")
	return Support.ok()


func test_missing_library_skips_membership() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor()
	var validator: TextKitVocabularyValidator = TextKitVocabularyValidator.new(TextKitTokenKind.PATH_SEGMENT)
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(
		_tokens("modd"),
		_context(descriptor, "modd")
	)
	if not diagnostics.is_empty():
		return Support.fail("missing library should not report unknown values")
	return Support.ok()


func test_empty_tokens_are_skipped_by_default() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor(_library(["mode", "race"]))
	var validator: TextKitVocabularyValidator = TextKitVocabularyValidator.new(TextKitTokenKind.PATH_SEGMENT)
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(
		_tokens("mode..race"),
		_context(descriptor, "mode..race")
	)
	if not diagnostics.is_empty():
		return Support.fail("empty tokens should be skipped by default")
	return Support.ok()


func test_quickfix_limit() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor(_library(["mode", "model", "modem", "modest"]))
	var validator: TextKitVocabularyValidator = TextKitVocabularyValidator.new({
		"kind": TextKitTokenKind.PATH_SEGMENT,
		"max_quickfixes": 1,
	})
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(
		_tokens("modd"),
		_context(descriptor, "modd")
	)
	if diagnostics.size() != 1 or diagnostics[0].quickfixes.size() != 1:
		return Support.fail("max_quickfixes was not respected")
	return Support.ok()


func test_null_inputs_fail_cleanly() -> Dictionary:
	var validator: TextKitVocabularyValidator = TextKitVocabularyValidator.new(TextKitTokenKind.PATH_SEGMENT)
	var empty: Array[TextKitToken] = []
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(empty, null)
	if diagnostics.size() != 1 or diagnostics[0].code != TextKitDiagnosticCode.VALIDATOR_FAILED:
		return Support.fail("null context should produce one validator_failed error")
	return Support.ok()


func test_config_errors() -> Dictionary:
	var validator: TextKitVocabularyValidator = TextKitVocabularyValidator.new({
		"id": "",
		"suggestion_limit": 0,
		"max_quickfixes": -1,
	})
	var errors: Array[String] = validator.validate_config()
	if errors.is_empty():
		return Support.fail("invalid vocabulary config should report errors")
	var valid: TextKitVocabularyValidator = TextKitVocabularyValidator.new(TextKitTokenKind.PATH_SEGMENT)
	if not valid.validate_config().is_empty():
		return Support.fail("valid vocabulary config should not report errors")
	return Support.ok()


func test_validation_is_pure() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor(_library(["mode"]))
	var text: String = "modd.authored"
	var tokens: Array[TextKitToken] = _tokens(text)
	var context: TextKitValidationContext = _context(descriptor, text)
	var token_text: String = tokens[0].text
	var token_start: int = tokens[0].span.start
	var validator: TextKitVocabularyValidator = TextKitVocabularyValidator.new(TextKitTokenKind.PATH_SEGMENT)
	validator.validate(tokens, context)
	if tokens[0].text != token_text or tokens[0].span.start != token_start:
		return Support.fail("validator mutated a token")
	if context.raw_text != text:
		return Support.fail("validator mutated the context text")
	return Support.ok()
