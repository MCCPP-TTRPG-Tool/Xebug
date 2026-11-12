## Field-level validator integration: order, merge, caps, and blocking.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")

class FixedValidator:
	extends TextKitValidator

	var id: StringName = &"fixed"
	var order: int = 0
	var diagnostics: Array[TextKitDiagnostic] = []

	func _init(
		p_id: StringName = &"fixed",
		p_order: int = 0,
		p_diagnostics: Array[TextKitDiagnostic] = []
	) -> void:
		id = p_id
		order = p_order
		diagnostics = p_diagnostics

	func get_id() -> StringName:
		return id

	func get_order() -> int:
		return order

	func validate(
		_tokens: Array[TextKitToken],
		_context: TextKitValidationContext
	) -> Array[TextKitDiagnostic]:
		return diagnostics


class CounterValidator:
	extends TextKitValidator

	var id: StringName = &"counter"
	var order: int = 1
	var calls: Array[String] = []

	func get_id() -> StringName:
		return id

	func get_order() -> int:
		return order

	func validate(
		_tokens: Array[TextKitToken],
		_context: TextKitValidationContext
	) -> Array[TextKitDiagnostic]:
		calls.append("validate")
		return []

	func validate_commit(
		_text: String,
		_context: TextKitValidationContext
	) -> Array[TextKitDiagnostic]:
		calls.append("commit")
		return []


func _descriptor(block: bool = false) -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"test.field_validation"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	descriptor.block_on_error = block
	return descriptor


func _diagnostic(
	code: StringName,
	start: int,
	end: int,
	severity: int = TextKitDiagnostic.Severity.ERROR
) -> TextKitDiagnostic:
	var diagnostic: TextKitDiagnostic = TextKitDiagnostic.new()
	diagnostic.code = code
	diagnostic.span = TextKitSpan.new(start, end)
	diagnostic.severity = severity
	diagnostic.message = String(code)
	return diagnostic


func test_validators_run_in_order() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor()
	var late: FixedValidator = FixedValidator.new(
		&"late",
		20,
		[_diagnostic(&"late_code", 0, 1)]
	)
	var early: FixedValidator = FixedValidator.new(
		&"early",
		10,
		[_diagnostic(&"early_code", 0, 1)]
	)
	descriptor.validators.append(late)
	descriptor.validators.append(early)
	var field: TextKitField = TextKitField.create(descriptor)
	field.text = "abc"
	var diagnostics: Array[TextKitDiagnostic] = field.validate()
	field.free()
	if diagnostics.size() != 2:
		return Support.fail("expected two diagnostics")
	if diagnostics[0].code != &"early_code":
		return Support.fail("lower validator order should run first")
	if diagnostics[1].code != &"late_code":
		return Support.fail("higher validator order should run last")
	return Support.ok()


func test_token_and_commit_passes_both_run() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor()
	var counter: CounterValidator = CounterValidator.new()
	descriptor.validators.append(counter)
	var field: TextKitField = TextKitField.create(descriptor)
	field.text = "abc"
	field.validate()
	field.free()
	if counter.calls.size() != 2:
		return Support.fail("token and commit passes should both run")
	if not counter.calls.has("validate") or not counter.calls.has("commit"):
		return Support.fail("validator passes were not recorded: %s" % str(counter.calls))
	return Support.ok()


func test_block_on_error_and_validation_failed_signal() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor(true)
	var validator: FixedValidator = FixedValidator.new(
		&"error",
		1,
		[_diagnostic(&"bad", 0, 1)]
	)
	descriptor.validators.append(validator)
	var field: TextKitField = TextKitField.create(descriptor)
	field.text = "abc"
	var failed: Array = []
	field.validation_failed.connect(
		func(errors: Array[TextKitDiagnostic]) -> void: failed.append(errors.size())
	)
	field.validate()
	if not field.has_blocking_errors():
		field.free()
		return Support.fail("ERROR should block when block_on_error is true")
	if failed.size() != 1 or int(failed[0]) != 1:
		field.free()
		return Support.fail("validation_failed should emit blocking errors")
	field.free()

	var unblocked: TextKitDescriptor = _descriptor(false)
	var unblocked_validator: FixedValidator = FixedValidator.new(
		&"error",
		1,
		[_diagnostic(&"bad", 0, 1)]
	)
	unblocked.validators.append(unblocked_validator)
	var open_field: TextKitField = TextKitField.create(unblocked)
	open_field.text = "abc"
	open_field.validate()
	if open_field.has_blocking_errors():
		open_field.free()
		return Support.fail("block_on_error=false should never report blocking")
	open_field.free()
	return Support.ok()


func test_host_and_validator_diagnostics_dedupe() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor()
	var validator: FixedValidator = FixedValidator.new(
		&"validator",
		1,
		[_diagnostic(&"duplicate", 0, 1), _diagnostic(&"only_validator", 2, 3)]
	)
	descriptor.validators.append(validator)
	var field: TextKitField = TextKitField.create(descriptor)
	field.text = "abc"
	field.set_diagnostics([_diagnostic(&"duplicate", 0, 1)])
	var diagnostics: Array[TextKitDiagnostic] = field.validate()
	field.free()
	if diagnostics.size() != 2:
		return Support.fail("duplicate diagnostics should collapse: got %d" % diagnostics.size())
	var duplicate_count: int = 0
	for diagnostic: TextKitDiagnostic in diagnostics:
		if diagnostic.code == &"duplicate":
			duplicate_count += 1
	if duplicate_count != 1:
		return Support.fail("host/validator duplicate should appear once")
	return Support.ok()


func test_diagnostic_cap_adds_info_row() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor()
	descriptor.metadata[&"diagnostic_limit"] = 5
	var generated: Array[TextKitDiagnostic] = []
	for index: int in range(10):
		generated.append(_diagnostic(StringName("e%d" % index), index, index + 1))
	var validator: FixedValidator = FixedValidator.new(&"many", 1, generated)
	descriptor.validators.append(validator)
	var field: TextKitField = TextKitField.create(descriptor)
	field.text = "abcdefghij"
	var diagnostics: Array[TextKitDiagnostic] = field.validate()
	field.free()
	if diagnostics.size() != 6:
		return Support.fail("cap should keep 5 rows plus one info row, got %d" % diagnostics.size())
	var last: TextKitDiagnostic = diagnostics[diagnostics.size() - 1]
	if last.code != TextKitDiagnosticCode.DIAGNOSTICS_CAPPED:
		return Support.fail("capped result should include a diagnostics_capped row")
	if last.severity != TextKitDiagnostic.Severity.INFO:
		return Support.fail("capped row should be INFO")
	return Support.ok()


func _null_rule(
	_tokens: Array[TextKitToken],
	_context: TextKitValidationContext
) -> Variant:
	return null


func test_null_validator_result_is_failure() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor()
	var validator: TextKitCallableValidator = TextKitCallableValidator.new(Callable(self, "_null_rule"))
	descriptor.validators.append(validator)
	var field: TextKitField = TextKitField.create(descriptor)
	field.text = "abc"
	var diagnostics: Array[TextKitDiagnostic] = field.validate()
	field.free()
	if diagnostics.size() != 1:
		return Support.fail("null validator result should produce one diagnostic")
	if diagnostics[0].code != TextKitDiagnosticCode.VALIDATOR_FAILED:
		return Support.fail("null validator result should be validator_failed")
	return Support.ok()


func test_text_change_clears_validator_diagnostics() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor()
	var validator: FixedValidator = FixedValidator.new(
		&"error",
		1,
		[_diagnostic(&"bad", 0, 1)]
	)
	descriptor.validators.append(validator)
	var field: TextKitField = TextKitField.create(descriptor)
	field.text = "abc"
	field.validate()
	if field.get_diagnostics().is_empty():
		field.free()
		return Support.fail("validation should populate diagnostics")
	field.set_value("xyz", false)
	if not field.get_diagnostics().is_empty():
		field.free()
		return Support.fail("text change should clear stale validator diagnostics")
	field.free()
	return Support.ok()


func test_commit_returns_blocking_state() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor(true)
	var validator: FixedValidator = FixedValidator.new(
		&"error",
		1,
		[_diagnostic(&"bad", 0, 1)]
	)
	descriptor.validators.append(validator)
	var field: TextKitField = TextKitField.create(descriptor)
	field.text = "abc"
	var submitted: Array[String] = []
	field.text_submitted.connect(func(text: String) -> void: submitted.append(text))
	if field.commit():
		field.free()
		return Support.fail("commit should fail when blocking errors exist")
	if submitted.size() != 1 or submitted[0] != "abc":
		field.free()
		return Support.fail("commit should still emit text_submitted")
	field.free()
	return Support.ok()


func test_validate_without_validators_keeps_host_diagnostics() -> Dictionary:
	var field: TextKitField = TextKitField.create(_descriptor())
	field.text = "abc"
	field.set_diagnostics([_diagnostic(&"host", 0, 1, TextKitDiagnostic.Severity.WARNING)])
	var diagnostics: Array[TextKitDiagnostic] = field.validate()
	field.free()
	if diagnostics.size() != 1 or diagnostics[0].code != &"host":
		return Support.fail("host diagnostics should survive validation with no validators")
	return Support.ok()


func test_cross_validator_never_validates_peer_field() -> Dictionary:
	var peer_descriptor: TextKitDescriptor = TextKitDescriptor.new()
	peer_descriptor.field_id = &"test.peer"
	peer_descriptor.tokenizer = TextKitPathTokenizer.new()
	var peer_counter: CounterValidator = CounterValidator.new()
	peer_counter.id = &"peer_counter"
	peer_descriptor.validators.append(peer_counter)
	var peer: TextKitField = TextKitField.create(peer_descriptor)
	peer.text = "mode"

	var descriptor: TextKitDescriptor = _descriptor()
	descriptor.metadata[&"fields"] = {&"test.peer": peer}
	var cross: TextKitCrossValidator = TextKitCrossValidator.new({
		"field_id": &"test.peer",
		"kind": TextKitTokenKind.PATH_SEGMENT,
	})
	descriptor.validators.append(cross)
	var field: TextKitField = TextKitField.create(descriptor)
	field.text = "missing"
	var diagnostics: Array[TextKitDiagnostic] = field.validate()
	field.free()
	peer.free()
	if diagnostics.is_empty():
		return Support.fail("cross validator should report a missing reference")
	if not peer_counter.calls.is_empty():
		return Support.fail("field validation must not run the peer field's validators")
	return Support.ok()
