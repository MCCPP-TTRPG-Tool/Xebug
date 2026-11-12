## Callable validator for project-specific rules.
##
## The injected callable follows the validator contract and returns an array of
## [TextKitDiagnostic]. A null/non-array result becomes one
## [code]validator_failed[/code] error instead of crashing the field.
class_name TextKitCallableValidator
extends TextKitValidator

## Rule callback: rule(tokens, context) -> Array[TextKitDiagnostic].
var rule: Callable = Callable()
## Optional whole-value rule: commit_rule(text, context) -> Array[TextKitDiagnostic].
var commit_rule: Callable = Callable()
## Stable validator id.
var id: StringName = &"callable"
## Validator sort order.
var order: int = 40


## Creates a callable validator from a rule and optional configuration.
func _init(p_rule: Callable = Callable(), p_options: Dictionary = {}) -> void:
	rule = p_rule
	_apply_options(p_options)


## Returns the stable validator id.
func get_id() -> StringName:
	return id


## Returns the validator sort order.
func get_order() -> int:
	return order


## Invokes [member rule] and normalizes its diagnostics.
func validate(
	tokens: Array[TextKitToken],
	context: TextKitValidationContext
) -> Array[TextKitDiagnostic]:
	if not rule.is_valid():
		return _failure(context, "callable validator rule is not valid")
	var result: Variant = _invoke(rule, tokens, context)
	return _normalize(result, context)


## Invokes [member commit_rule] when configured.
func validate_commit(
	text: String,
	context: TextKitValidationContext
) -> Array[TextKitDiagnostic]:
	if not commit_rule.is_valid():
		var diagnostics: Array[TextKitDiagnostic] = []
		return diagnostics
	var result: Variant = _invoke(commit_rule, text, context)
	return _normalize(result, context)


## Returns configuration errors.
func validate_config() -> Array[String]:
	var errors: Array[String] = []
	if String(id).strip_edges().is_empty():
		errors.append("callable validator id is required")
	if not rule.is_valid():
		errors.append("callable validator rule is required")
	if commit_rule.is_valid() and commit_rule.get_argument_count() > 2:
		errors.append("commit_rule must accept at most two arguments")
	if rule.is_valid() and rule.get_argument_count() > 2:
		errors.append("rule must accept at most two arguments")
	return errors


## Calls [param callable] with the argument count it declares.
func _invoke(
	callable: Callable,
	first: Variant,
	second: Variant
) -> Variant:
	var count: int = callable.get_argument_count()
	if count == 0:
		return callable.call()
	if count == 1:
		return callable.call(first)
	return callable.call(first, second)


## Converts [param result] into a typed diagnostic array or a failure result.
func _normalize(
	result: Variant,
	context: TextKitValidationContext
) -> Array[TextKitDiagnostic]:
	var diagnostics: Array[TextKitDiagnostic] = []
	if result == null:
		return _failure(context, "callable validator returned null")
	if not result is Array:
		return _failure(context, "callable validator returned a non-array result")
	var items: Array = result
	for item: Variant in items:
		var diagnostic: TextKitDiagnostic = _to_diagnostic(item)
		if diagnostic == null:
			return _failure(context, "callable validator returned an invalid diagnostic")
		diagnostics.append(diagnostic)
	return diagnostics


## Converts a diagnostic or diagnostic dictionary to a typed diagnostic.
func _to_diagnostic(item: Variant) -> TextKitDiagnostic:
	if item is TextKitDiagnostic:
		return item
	if not item is Dictionary:
		return null
	var source: Dictionary = item
	var diagnostic: TextKitDiagnostic = TextKitDiagnostic.new()
	var span_source: Variant = source.get("span", null)
	if span_source is TextKitSpan:
		diagnostic.span = span_source
	elif span_source is Dictionary:
		var span_map: Dictionary = span_source
		diagnostic.span = TextKitSpan.new(
			int(span_map.get("start", 0)),
			int(span_map.get("end", 0))
		)
	diagnostic.severity = int(source.get("severity", TextKitDiagnostic.Severity.ERROR))
	diagnostic.code = StringName(source.get("code", &""))
	diagnostic.message_key = StringName(source.get("message_key", &""))
	diagnostic.message = str(source.get("message", ""))
	var args: Variant = source.get("message_args", null)
	if args is Array:
		diagnostic.message_args = args
	return diagnostic


## Copies recognized option keys from [param options].
func _apply_options(options: Dictionary) -> void:
	var configured_rule: Variant = _option(options, "rule", null)
	if configured_rule is Callable:
		rule = configured_rule
	var configured_commit: Variant = _option(options, "commit_rule", null)
	if configured_commit is Callable:
		commit_rule = configured_commit
	var configured_id: Variant = _option(options, "id", null)
	if configured_id != null:
		id = StringName(str(configured_id))
	var configured_order: Variant = _option(options, "order", null)
	if configured_order != null:
		order = int(configured_order)


## Reads an option by [String] or [StringName] key.
func _option(options: Dictionary, key: String, fallback: Variant) -> Variant:
	if options.has(key):
		return options[key]
	var name_key: StringName = StringName(key)
	if options.has(name_key):
		return options[name_key]
	return fallback
