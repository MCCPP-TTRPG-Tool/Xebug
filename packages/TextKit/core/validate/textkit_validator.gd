## Base contract for a TextKit validator.
##
## A validator is pure with respect to the field text: it reads the supplied
## tokens and read-only [TextKitValidationContext] and returns diagnostics. It
## must never call [method TextKitField.validate] recursively on another field.
## On an internal failure it returns one [code]validator_failed[/code] error and
## never returns [code]null[/code].
class_name TextKitValidator
extends RefCounted

## Returns the stable validator id used for descriptor duplicate checks.
func get_id() -> StringName:
	return &""

## Returns the sort order; lower values run first.
func get_order() -> int:
	return 0

## Validates [param tokens] against read-only [param context].
func validate(
	_tokens: Array[TextKitToken],
	_context: TextKitValidationContext
) -> Array[TextKitDiagnostic]:
	var diagnostics: Array[TextKitDiagnostic] = []
	return diagnostics

## Validates the whole raw [param text] against read-only [param context].
func validate_commit(
	_text: String,
	_context: TextKitValidationContext
) -> Array[TextKitDiagnostic]:
	var diagnostics: Array[TextKitDiagnostic] = []
	return diagnostics

## Returns configuration errors, or an empty array when valid.
func validate_config() -> Array[String]:
	var errors: Array[String] = []
	return errors

## Builds a diagnostic for a validator result.
func _diagnostic(
	span: TextKitSpan,
	severity: int,
	code: StringName,
	message: String
) -> TextKitDiagnostic:
	var diagnostic: TextKitDiagnostic = TextKitDiagnostic.new()
	diagnostic.span = span if span != null else TextKitSpan.new()
	diagnostic.severity = severity
	diagnostic.code = code
	diagnostic.message_key = code
	diagnostic.message = message
	return diagnostic

## Builds a quickfix for a diagnostic.
func _quickfix(
	span: TextKitSpan,
	replacement: String,
	diagnostic_code: StringName,
	label: String
) -> TextKitQuickfix:
	var quickfix: TextKitQuickfix = TextKitQuickfix.new()
	quickfix.span = span if span != null else TextKitSpan.new()
	quickfix.replacement = replacement
	quickfix.diagnostic_code = diagnostic_code
	quickfix.label = label
	quickfix.label_key = &"textkit.quickfix.replace"
	return quickfix

## Builds the single failure result required by the validator contract.
func _failure(context: TextKitValidationContext, message: String) -> Array[TextKitDiagnostic]:
	var raw_text: String = ""
	if context != null:
		raw_text = context.raw_text
	var span: TextKitSpan = TextKitSpan.new(raw_text.length(), raw_text.length())
	var diagnostics: Array[TextKitDiagnostic] = []
	diagnostics.append(
		_diagnostic(span, TextKitDiagnostic.Severity.ERROR, TextKitDiagnosticCode.VALIDATOR_FAILED, message)
	)
	return diagnostics

## Returns the logical value for [param token].
func _token_value(token: TextKitToken) -> String:
	if token == null:
		return ""
	if token.resolved != null:
		return str(token.resolved)
	return token.text
