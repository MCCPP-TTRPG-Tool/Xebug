## Base validator contract and diagnostic code tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func test_base_validator_defaults() -> Dictionary:
	var validator: TextKitValidator = TextKitValidator.new()
	if validator.get_id() != &"":
		return Support.fail("base validator id should be empty")
	if validator.get_order() != 0:
		return Support.fail("base validator order should be zero")
	if not validator.validate([], null).is_empty():
		return Support.fail("base validate should return an empty array")
	if not validator.validate_commit("", null).is_empty():
		return Support.fail("base validate_commit should return an empty array")
	if not validator.validate_config().is_empty():
		return Support.fail("base validate_config should return an empty array")
	return Support.ok()


func test_failure_contract() -> Dictionary:
	var validator: TextKitValidator = TextKitValidator.new()
	var context: TextKitValidationContext = TextKitValidationContext.new(null, null, "abc", 1)
	var diagnostics: Array[TextKitDiagnostic] = validator._failure(context, "boom")
	if diagnostics.size() != 1:
		return Support.fail("failure should contain exactly one diagnostic")
	var diagnostic: TextKitDiagnostic = diagnostics[0]
	if diagnostic.severity != TextKitDiagnostic.Severity.ERROR:
		return Support.fail("failure should be an ERROR")
	if diagnostic.code != TextKitDiagnosticCode.VALIDATOR_FAILED:
		return Support.fail("failure code should be validator_failed")
	if diagnostic.span.start != 3 or diagnostic.span.end != 3:
		return Support.fail("failure span should sit at the end of the raw text")
	return Support.ok()


func test_diagnostic_code_constants_are_stable() -> Dictionary:
	if TextKitDiagnosticCode.UNKNOWN_VALUE != &"unknown_value":
		return Support.fail("unknown_value code changed")
	if TextKitDiagnosticCode.MISSING_SEGMENT != &"missing_segment":
		return Support.fail("missing_segment code changed")
	if TextKitDiagnosticCode.INVALID_SLUG != &"invalid_slug":
		return Support.fail("invalid_slug code changed")
	if TextKitDiagnosticCode.INVALID_JSON != &"invalid_json":
		return Support.fail("invalid_json code changed")
	if TextKitDiagnosticCode.TOO_MANY_TOKENS != &"too_many_tokens":
		return Support.fail("too_many_tokens code changed")
	if TextKitDiagnosticCode.VALIDATOR_FAILED != &"validator_failed":
		return Support.fail("validator_failed code changed")
	if TextKitDiagnosticCode.DIAGNOSTICS_CAPPED != &"diagnostics_capped":
		return Support.fail("diagnostics_capped code changed")
	return Support.ok()


func test_descriptor_rejects_bad_validators() -> Dictionary:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.tokenizer = TextKitPathTokenizer.new()
	descriptor.validators.append(TextKitValidator.new())
	if descriptor.validate_config().is_empty():
		return Support.fail("a validator without an id should be invalid")

	var first: TextKitVocabularyValidator = TextKitVocabularyValidator.new(&"path_segment")
	first.id = &"duplicate"
	var second: TextKitVocabularyValidator = TextKitVocabularyValidator.new(&"path_segment")
	second.id = &"duplicate"
	descriptor.validators.clear()
	descriptor.validators.append(first)
	descriptor.validators.append(second)
	if descriptor.validate_config().is_empty():
		return Support.fail("duplicate validator ids should be invalid")
	return Support.ok()


func test_descriptor_copies_validators_on_clone() -> Dictionary:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.tokenizer = TextKitPathTokenizer.new()
	var validator: TextKitVocabularyValidator = TextKitVocabularyValidator.new(&"path_segment")
	validator.id = &"vocab"
	descriptor.validators.append(validator)
	var clone: TextKitDescriptor = descriptor.clone_for_field()
	if clone.validators.size() != 1 or clone.validators[0] != validator:
		return Support.fail("clone should copy validators")
	return Support.ok()


func _warning_rule(
	_tokens: Array[TextKitToken],
	_context: TextKitValidationContext
) -> Array[TextKitDiagnostic]:
	var diagnostic: TextKitDiagnostic = TextKitDiagnostic.new()
	diagnostic.span = TextKitSpan.new(0, 1)
	diagnostic.severity = TextKitDiagnostic.Severity.WARNING
	diagnostic.code = &"custom_warning"
	diagnostic.message = "custom warning"
	var diagnostics: Array[TextKitDiagnostic] = []
	diagnostics.append(diagnostic)
	return diagnostics


func _null_rule(
	_tokens: Array[TextKitToken],
	_context: TextKitValidationContext
) -> Variant:
	return null


func test_callable_validator_returns_host_diagnostics() -> Dictionary:
	var validator: TextKitCallableValidator = TextKitCallableValidator.new(
		Callable(self, "_warning_rule")
	)
	var context: TextKitValidationContext = TextKitValidationContext.new()
	var diagnostics: Array[TextKitDiagnostic] = validator.validate([], context)
	if diagnostics.size() != 1 or diagnostics[0].code != &"custom_warning":
		return Support.fail("callable validator should return host diagnostics")
	if diagnostics[0].severity != TextKitDiagnostic.Severity.WARNING:
		return Support.fail("callable diagnostic severity was not preserved")
	return Support.ok()


func test_callable_validator_null_result_fails_cleanly() -> Dictionary:
	var validator: TextKitCallableValidator = TextKitCallableValidator.new(
		Callable(self, "_null_rule")
	)
	var context: TextKitValidationContext = TextKitValidationContext.new()
	var diagnostics: Array[TextKitDiagnostic] = validator.validate([], context)
	if diagnostics.size() != 1 or diagnostics[0].code != TextKitDiagnosticCode.VALIDATOR_FAILED:
		return Support.fail("null callable result should produce validator_failed")
	return Support.ok()


func test_callable_validator_requires_rule() -> Dictionary:
	var validator: TextKitCallableValidator = TextKitCallableValidator.new()
	if validator.validate_config().is_empty():
		return Support.fail("callable validator without a rule should be invalid")
	var valid: TextKitCallableValidator = TextKitCallableValidator.new(
		Callable(self, "_warning_rule")
	)
	if not valid.validate_config().is_empty():
		return Support.fail("valid callable validator should not report errors")
	return Support.ok()
