## Cross-field/reference validator backed by a read-only context.
##
## A token value must exist in a peer field's committed value, a referenced
## library, or an explicit allowed-value set. The validator reads peer values
## and last diagnostics only; it never calls another field's
## [code]validate()[/code].
class_name TextKitCrossValidator
extends TextKitValidator

## Token kind to validate; empty validates every token.
var kind: StringName = &""
## Peer field id resolved through [method TextKitValidationContext.get_field].
var field_id: StringName = &""
## Library id resolved through [method TextKitValidationContext.get_library].
var library_id: StringName = &""
## Explicit values accepted in addition to the field/library reference.
var allowed_values: Array[String] = []
## Optional separator used to split a peer field value into allowed values.
var separator: String = ""
## Severity used for reference failures.
var severity: int = TextKitDiagnostic.Severity.ERROR
## Whether a missing referenced field/library is a validator failure.
var require_reference: bool = false
## Maximum number of quickfixes attached to one diagnostic.
var max_quickfixes: int = 3
## Optional custom diagnostic message.
var message: String = ""
## Stable validator id.
var id: StringName = &"cross"
## Validator sort order.
var order: int = 30


## Creates a cross validator from an options dictionary.
func _init(p_options: Dictionary = {}) -> void:
	_apply_options(p_options)


## Returns the stable validator id.
func get_id() -> StringName:
	return id


## Returns the validator sort order.
func get_order() -> int:
	return order


## Validates tokens against peer values, a library, or explicit allowed values.
func validate(
	tokens: Array[TextKitToken],
	context: TextKitValidationContext
) -> Array[TextKitDiagnostic]:
	var diagnostics: Array[TextKitDiagnostic] = []
	if tokens == null:
		return _failure(context, "cross validator received null tokens")
	if context == null:
		return _failure(context, "cross validator received a null context")

	var reference_field: Object = null
	if not field_id.is_empty():
		reference_field = context.get_field(field_id)
		if reference_field == null:
			if require_reference:
				return _failure(context, "Reference field '%s' is not available." % String(field_id))
	var reference_library: TextKitLibrary = null
	if not library_id.is_empty():
		reference_library = context.get_library(library_id)
		if reference_library == null and require_reference:
			return _failure(context, "Reference library '%s' is not available." % String(library_id))

	var allowed: Array[String] = _allowed_values(reference_field)
	if allowed.is_empty() and reference_library == null:
		return diagnostics

	for token: TextKitToken in tokens:
		if token == null:
			continue
		if not kind.is_empty() and token.kind != kind:
			continue
		var value: String = _token_value(token)
		if value.is_empty():
			continue
		if not _is_allowed(value, allowed, reference_library):
			var diagnostic: TextKitDiagnostic = _reference_diagnostic(token, value)
			_append_quickfixes(diagnostic, token, value, allowed, reference_library)
			diagnostics.append(diagnostic)
	return diagnostics


## Returns configuration errors.
func validate_config() -> Array[String]:
	var errors: Array[String] = []
	if String(id).strip_edges().is_empty():
		errors.append("cross validator id is required")
	if field_id.is_empty() and library_id.is_empty() and allowed_values.is_empty():
		errors.append("cross validator requires a field, library, or allowed values")
	var field_text: String = String(field_id)
	if not field_text.is_empty() and field_text.strip_edges().is_empty():
		errors.append("field_id must not be whitespace")
	var library_text: String = String(library_id)
	if not library_text.is_empty() and library_text.strip_edges().is_empty():
		errors.append("library_id must not be whitespace")
	if max_quickfixes < 0:
		errors.append("max_quickfixes must be >= 0")
	return errors


## Returns the explicit and peer-field allowed values.
func _allowed_values(reference_field: Object) -> Array[String]:
	var values: Array[String] = []
	for value: String in allowed_values:
		if not value.is_empty() and not values.has(value):
			values.append(value)
	if reference_field == null or not reference_field.has_method("get_value"):
		return values
	var raw: Variant = reference_field.call("get_value")
	var text: String = str(raw)
	if text.is_empty():
		return values
	if separator.is_empty():
		if not values.has(text):
			values.append(text)
		return values
	for part: String in text.split(separator, true):
		var trimmed: String = part.strip_edges()
		if not trimmed.is_empty() and not values.has(trimmed):
			values.append(trimmed)
	return values


## Returns true when [param value] passes every configured reference check.
func _is_allowed(
	value: String,
	allowed: Array[String],
	reference_library: TextKitLibrary
) -> bool:
	if not allowed.is_empty() and not allowed.has(value):
		return false
	if reference_library != null and not reference_library.has(value):
		return false
	return true


## Builds the reference diagnostic for [param token].
func _reference_diagnostic(token: TextKitToken, value: String) -> TextKitDiagnostic:
	var text: String = message
	if text.is_empty():
		text = "Value '%s' is not a valid reference." % value
	var diagnostic: TextKitDiagnostic = _diagnostic(
		token.span,
		severity,
		TextKitDiagnosticCode.UNKNOWN_VALUE,
		text
	)
	diagnostic.message_args = [value]
	return diagnostic


## Appends library and allowed-value quickfixes to [param diagnostic].
func _append_quickfixes(
	diagnostic: TextKitDiagnostic,
	token: TextKitToken,
	value: String,
	allowed: Array[String],
	reference_library: TextKitLibrary
) -> void:
	if max_quickfixes <= 0:
		return
	if reference_library != null:
		var suggestions: Array[TextKitEntry] = reference_library.suggest(value, 5)
		for entry: TextKitEntry in suggestions:
			if entry == null or entry.value.is_empty() or entry.value == value:
				continue
			_append_quickfix(diagnostic, token, entry.value)
			if diagnostic.quickfixes.size() >= max_quickfixes:
				return
	if allowed.is_empty():
		return
	var entries: Array[TextKitEntry] = []
	for candidate: String in allowed:
		entries.append(TextKitEntry.new(candidate))
	var ranked: Array[TextKitEntry] = TextKitFuzzy.rank(entries, value, 5)
	for entry: TextKitEntry in ranked:
		if entry == null or entry.value == value:
			continue
		_append_quickfix(diagnostic, token, entry.value)
		if diagnostic.quickfixes.size() >= max_quickfixes:
			return


## Appends one quickfix unless the same replacement already exists.
func _append_quickfix(
	diagnostic: TextKitDiagnostic,
	token: TextKitToken,
	replacement: String
) -> void:
	for existing: TextKitQuickfix in diagnostic.quickfixes:
		if existing != null and existing.replacement == replacement:
			return
	diagnostic.quickfixes.append(
		_quickfix(
			token.span,
			replacement,
			TextKitDiagnosticCode.UNKNOWN_VALUE,
			"Replace with '%s'" % replacement
		)
	)


## Copies recognized option keys from [param options].
func _apply_options(options: Dictionary) -> void:
	var configured_kind: Variant = _option(options, "kind", null)
	if configured_kind == null:
		configured_kind = _option(options, "token_kind", null)
	if configured_kind != null:
		kind = StringName(str(configured_kind))
	var configured_field: Variant = _option(options, "field_id", null)
	if configured_field == null:
		configured_field = _option(options, "field", null)
	if configured_field == null:
		configured_field = _option(options, "reference_field", null)
	if configured_field != null:
		field_id = StringName(str(configured_field))
	var configured_library: Variant = _option(options, "library_id", null)
	if configured_library == null:
		configured_library = _option(options, "library", null)
	if configured_library == null:
		configured_library = _option(options, "reference_library", null)
	if configured_library != null:
		library_id = StringName(str(configured_library))
	var configured_allowed: Variant = _option(options, "allowed_values", null)
	if configured_allowed == null:
		configured_allowed = _option(options, "allowed", null)
	if configured_allowed is Array:
		_read_values(configured_allowed)
	elif configured_allowed is PackedStringArray:
		var packed: PackedStringArray = configured_allowed
		var values: Array = []
		for item: String in packed:
			values.append(item)
		_read_values(values)
	var configured_separator: Variant = _option(options, "separator", null)
	if configured_separator == null:
		configured_separator = _option(options, "split", null)
	if configured_separator != null:
		separator = str(configured_separator)
	var configured_severity: Variant = _option(options, "severity", null)
	if configured_severity != null:
		severity = int(configured_severity)
	var configured_require: Variant = _option(options, "require_reference", null)
	if configured_require != null:
		require_reference = bool(configured_require)
	var configured_quickfixes: Variant = _option(options, "max_quickfixes", null)
	if configured_quickfixes != null:
		max_quickfixes = int(configured_quickfixes)
	var configured_message: Variant = _option(options, "message", null)
	if configured_message != null:
		message = str(configured_message)
	var configured_id: Variant = _option(options, "id", null)
	if configured_id != null:
		id = StringName(str(configured_id))
	var configured_order: Variant = _option(options, "order", null)
	if configured_order != null:
		order = int(configured_order)


## Copies string-like items from [param source] into [member allowed_values].
func _read_values(source: Array) -> void:
	allowed_values.clear()
	for item: Variant in source:
		var value: String = str(item)
		if not value.is_empty() and not allowed_values.has(value):
			allowed_values.append(value)


## Reads an option by [String] or [StringName] key.
func _option(options: Dictionary, key: String, fallback: Variant) -> Variant:
	if options.has(key):
		return options[key]
	var name_key: StringName = StringName(key)
	if options.has(name_key):
		return options[name_key]
	return fallback
