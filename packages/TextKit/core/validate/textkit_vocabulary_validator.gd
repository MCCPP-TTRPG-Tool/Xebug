## Vocabulary validator: token values must exist in their resolved library.
##
## Emits [constant TextKitDiagnosticCode.UNKNOWN_VALUE] with a "did you mean"
## [TextKitQuickfix] built from the library's fuzzy suggestion ranking.
class_name TextKitVocabularyValidator
extends TextKitValidator

## Token kind to validate; empty validates every token.
var kind: StringName = &""
## Explicit library override; null uses the descriptor's per-token library.
var library: TextKitLibrary = null
## Severity used for membership failures.
var severity: int = TextKitDiagnostic.Severity.ERROR
## Number of suggestions requested for quickfix generation.
var suggestion_limit: int = 5
## Maximum number of quickfixes attached to one diagnostic.
var max_quickfixes: int = 3
## Whether empty tokens are skipped instead of reported as unknown.
var skip_empty: bool = true
## Stable validator id.
var id: StringName = &"vocabulary"
## Validator sort order.
var order: int = 20


## Creates a vocabulary validator from a kind or an options dictionary.
func _init(p_config: Variant = null, p_options: Dictionary = {}) -> void:
	if p_config is Dictionary:
		_apply_options(p_config)
	elif p_config != null:
		kind = StringName(str(p_config))
	if not p_options.is_empty():
		_apply_options(p_options)


## Returns the stable validator id.
func get_id() -> StringName:
	return id


## Returns the validator sort order.
func get_order() -> int:
	return order


## Validates token membership and attaches fuzzy quickfixes.
func validate(
	tokens: Array[TextKitToken],
	context: TextKitValidationContext
) -> Array[TextKitDiagnostic]:
	var diagnostics: Array[TextKitDiagnostic] = []
	if tokens == null:
		return _failure(context, "vocabulary validator received null tokens")
	if context == null:
		return _failure(context, "vocabulary validator received a null context")
	for token: TextKitToken in tokens:
		if token == null:
			continue
		if not kind.is_empty() and token.kind != kind:
			continue
		var value: String = _token_value(token)
		if value.is_empty() and skip_empty:
			continue
		var resolved_library: TextKitLibrary = _library_for(token, context)
		if resolved_library == null:
			continue
		if resolved_library.has(value):
			continue
		var diagnostic: TextKitDiagnostic = _diagnostic(
			token.span,
			severity,
			TextKitDiagnosticCode.UNKNOWN_VALUE,
			"Unknown value '%s'." % value
		)
		diagnostic.message_args = [value]
		_append_quickfixes(diagnostic, token, value, resolved_library)
		diagnostics.append(diagnostic)
	return diagnostics


## Returns configuration errors.
func validate_config() -> Array[String]:
	var errors: Array[String] = []
	if String(id).strip_edges().is_empty():
		errors.append("vocabulary validator id is required")
	if suggestion_limit < 1:
		errors.append("suggestion_limit must be >= 1")
	if max_quickfixes < 0:
		errors.append("max_quickfixes must be >= 0")
	if library != null:
		errors.append_array(library.validate_config())
	return errors


## Returns the explicit or descriptor-resolved library for [param token].
func _library_for(token: TextKitToken, context: TextKitValidationContext) -> TextKitLibrary:
	if library != null:
		return library
	if context.descriptor != null:
		return context.descriptor.library_for(token)
	return null


## Appends fuzzy replacement quickfixes to [param diagnostic].
func _append_quickfixes(
	diagnostic: TextKitDiagnostic,
	token: TextKitToken,
	value: String,
	resolved_library: TextKitLibrary
) -> void:
	if max_quickfixes <= 0:
		return
	var suggestions: Array[TextKitEntry] = resolved_library.suggest(value, suggestion_limit)
	for entry: TextKitEntry in suggestions:
		if entry == null or entry.value.is_empty() or entry.value == value:
			continue
		diagnostic.quickfixes.append(
			_quickfix(
				token.span,
				entry.value,
				TextKitDiagnosticCode.UNKNOWN_VALUE,
				"Replace with '%s'" % entry.value
			)
		)
		if diagnostic.quickfixes.size() >= max_quickfixes:
			return


## Copies recognized option keys from [param options].
func _apply_options(options: Dictionary) -> void:
	var configured_kind: Variant = _option(options, "kind", null)
	if configured_kind == null:
		configured_kind = _option(options, "token_kind", null)
	if configured_kind != null:
		kind = StringName(str(configured_kind))
	var configured_library: Variant = _option(options, "library", null)
	if configured_library is TextKitLibrary:
		library = configured_library
	var configured_severity: Variant = _option(options, "severity", null)
	if configured_severity != null:
		severity = int(configured_severity)
	var configured_limit: Variant = _option(options, "suggestion_limit", null)
	if configured_limit != null:
		suggestion_limit = int(configured_limit)
	var configured_quickfixes: Variant = _option(options, "max_quickfixes", null)
	if configured_quickfixes != null:
		max_quickfixes = int(configured_quickfixes)
	var configured_skip_empty: Variant = _option(options, "skip_empty", null)
	if configured_skip_empty != null:
		skip_empty = bool(configured_skip_empty)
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
