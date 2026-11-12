## Grammar validator segment, kind, prefix, and slug tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _context(text: String) -> TextKitValidationContext:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"test.grammar"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	return TextKitValidationContext.new(null, descriptor, text, 1)


func _tokens(text: String) -> Array[TextKitToken]:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	return tokenizer.tokenize(text, 1).tokens


func _codes(diagnostics: Array[TextKitDiagnostic]) -> Array[StringName]:
	var codes: Array[StringName] = []
	for diagnostic: TextKitDiagnostic in diagnostics:
		codes.append(diagnostic.code)
	return codes


func test_min_segments_reports_missing_segment() -> Dictionary:
	var validator: TextKitGrammarValidator = TextKitGrammarValidator.new({"min_segments": 3})
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(
		_tokens("mode.authored"),
		_context("mode.authored")
	)
	if diagnostics.size() != 1 or diagnostics[0].code != TextKitDiagnosticCode.MISSING_SEGMENT:
		return Support.fail("too few segments should report missing_segment")
	if diagnostics[0].span.start != 13 or diagnostics[0].span.end != 13:
		return Support.fail("missing segment span should sit at the end of the text")
	return Support.ok()


func test_max_segments_reports_too_many_tokens() -> Dictionary:
	var validator: TextKitGrammarValidator = TextKitGrammarValidator.new({"max_segments": 3})
	var text: String = "mode.authored.race.extra"
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(_tokens(text), _context(text))
	if diagnostics.size() != 1 or diagnostics[0].code != TextKitDiagnosticCode.TOO_MANY_TOKENS:
		return Support.fail("too many segments should report too_many_tokens")
	if diagnostics[0].span.start != 19 or diagnostics[0].span.end != 24:
		return Support.fail("excess token span wrong")
	return Support.ok()


func test_empty_segment_is_missing_by_default() -> Dictionary:
	var validator: TextKitGrammarValidator = TextKitGrammarValidator.new({"min_segments": 1})
	var text: String = "mode..race"
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(_tokens(text), _context(text))
	if not _codes(diagnostics).has(TextKitDiagnosticCode.MISSING_SEGMENT):
		return Support.fail("empty segment should report missing_segment")
	for diagnostic: TextKitDiagnostic in diagnostics:
		if diagnostic.code == TextKitDiagnosticCode.MISSING_SEGMENT:
			if diagnostic.span.start != 5 or diagnostic.span.end != 5:
				return Support.fail("empty segment span wrong")
	return Support.ok()


func test_allow_empty_segments() -> Dictionary:
	var validator: TextKitGrammarValidator = TextKitGrammarValidator.new({
		"allow_empty_segments": true,
	})
	var text: String = "mode..race"
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(_tokens(text), _context(text))
	if not diagnostics.is_empty():
		return Support.fail("allow_empty_segments should suppress missing-segment diagnostics")
	return Support.ok()


func test_required_prefix_and_quickfix() -> Dictionary:
	var validator: TextKitGrammarValidator = TextKitGrammarValidator.new({"prefix": "mode"})
	var text: String = "other.authored.race"
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(_tokens(text), _context(text))
	if diagnostics.size() != 1 or diagnostics[0].code != TextKitDiagnosticCode.INVALID_PREFIX:
		return Support.fail("wrong prefix should report invalid_prefix")
	if diagnostics[0].quickfixes.is_empty():
		return Support.fail("prefix failure should offer a quickfix")
	var quickfix: TextKitQuickfix = diagnostics[0].quickfixes[0]
	if quickfix.replacement != "mode":
		return Support.fail("prefix quickfix should replace the segment with the prefix")
	if quickfix.span.start != 0 or quickfix.span.end != 5:
		return Support.fail("prefix quickfix span wrong")
	return Support.ok()


func test_allowed_kinds() -> Dictionary:
	var validator: TextKitGrammarValidator = TextKitGrammarValidator.new({
		"allowed_kinds": [TextKitTokenKind.PATH_SEGMENT],
	})
	var tokenizer: TextKitWordTokenizer = TextKitWordTokenizer.new()
	var text: String = "alpha beta"
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(
		tokenizer.tokenize(text, 1).tokens,
		_context(text)
	)
	if diagnostics.size() != 2:
		return Support.fail("both word tokens should fail the kind rule")
	for diagnostic: TextKitDiagnostic in diagnostics:
		if diagnostic.code != TextKitDiagnosticCode.INVALID_KIND:
			return Support.fail("allowed-kind failure code wrong")
	return Support.ok()


func test_position_kinds() -> Dictionary:
	var validator: TextKitGrammarValidator = TextKitGrammarValidator.new({
		"position_kinds": {1: TextKitTokenKind.WORD},
	})
	var text: String = "mode.authored.race"
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(_tokens(text), _context(text))
	if diagnostics.size() != 1 or diagnostics[0].code != TextKitDiagnosticCode.INVALID_KIND:
		return Support.fail("position kind mismatch should report invalid_kind")
	if diagnostics[0].span.start != 5 or diagnostics[0].span.end != 13:
		return Support.fail("position kind span wrong")
	return Support.ok()


func test_slug_rules_and_quickfix() -> Dictionary:
	var validator: TextKitGrammarValidator = TextKitGrammarValidator.new({"slug": true})
	var text: String = "mode.Bad Slug.race"
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(_tokens(text), _context(text))
	if diagnostics.size() != 1 or diagnostics[0].code != TextKitDiagnosticCode.INVALID_SLUG:
		return Support.fail("invalid slug should report invalid_slug")
	if diagnostics[0].quickfixes.is_empty():
		return Support.fail("invalid slug should offer a sanitizing quickfix")
	var quickfix: TextKitQuickfix = diagnostics[0].quickfixes[0]
	if quickfix.replacement != "bad_slug":
		return Support.fail("slug quickfix replacement wrong: %s" % quickfix.replacement)
	if quickfix.diagnostic_code != TextKitDiagnosticCode.INVALID_SLUG:
		return Support.fail("slug quickfix diagnostic code wrong")
	return Support.ok()


func test_slug_segment_indices() -> Dictionary:
	var validator: TextKitGrammarValidator = TextKitGrammarValidator.new({
		"slug_segments": [1],
	})
	var valid_text: String = "Mode.authored.race"
	if not validator.validate(_tokens(valid_text), _context(valid_text)).is_empty():
		return Support.fail("only the configured slug segment should be checked")
	var invalid_text: String = "mode.Bad Slug.race"
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(
		_tokens(invalid_text),
		_context(invalid_text)
	)
	if diagnostics.size() != 1 or diagnostics[0].code != TextKitDiagnosticCode.INVALID_SLUG:
		return Support.fail("configured slug segment should be checked")
	return Support.ok()


func test_null_inputs_fail_cleanly() -> Dictionary:
	var validator: TextKitGrammarValidator = TextKitGrammarValidator.new({"min_segments": 1})
	var empty: Array[TextKitToken] = []
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(empty, null)
	if diagnostics.size() != 1 or diagnostics[0].code != TextKitDiagnosticCode.VALIDATOR_FAILED:
		return Support.fail("null context should produce one validator_failed error")
	return Support.ok()


func test_config_errors() -> Dictionary:
	var validator: TextKitGrammarValidator = TextKitGrammarValidator.new({
		"id": "",
		"min_segments": -1,
		"max_segments": -2,
		"slug_pattern": "(",
		"slug_segments": [-1],
	})
	var errors: Array[String] = validator.validate_config()
	if errors.is_empty():
		return Support.fail("invalid grammar config should report errors")
	var valid: TextKitGrammarValidator = TextKitGrammarValidator.new({"min_segments": 1})
	if not valid.validate_config().is_empty():
		return Support.fail("valid grammar config should not report errors")
	return Support.ok()
