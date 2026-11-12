## Host-side factory for Xebug smart fields.
##
## The factory is only loaded by [XebugTextKitBridge] when TextKit is present.
## It builds expression and free-text descriptors, supplies the host tokenizer
## and validator, and turns diagnostics into Xebug-friendly dictionaries.
## Always-loaded Xebug UI never links these types; it falls back to [LineEdit].
class_name XebugTextKitFieldFactory
extends RefCounted

const DESCRIPTOR_SYMBOLS: StringName = &"symbols"
const FIELD_KIND: StringName = &"smart_field"


## Creates a smart field for [param field_id].
static func create_field(
	field_id: StringName,
	placeholder: String,
	expression: bool,
	context: Object = null
) -> TextKitLineField:
	if expression:
		return create_expression_field(field_id, placeholder, context)
	return create_log_field(field_id, placeholder)


## Creates a field from a plain-data host config.
##
## Supported tokenizer ids are [code]expression[/code] and [code]word[/code].
static func create_from_config(config: Dictionary) -> Object:
	var tokenizer_id: String = String(config.get("tokenizer", "word"))
	var field_id: StringName = StringName(str(config.get("field_id", "")))
	var placeholder: String = String(config.get("placeholder_text", ""))
	if tokenizer_id == "expression":
		return create_expression_field(field_id, placeholder, config.get("context", null))
	if tokenizer_id == "word":
		return create_log_field(field_id, placeholder)
	return null


## Creates an expression field with tokenizer, symbols, and validator.
static func create_expression_field(
	field_id: StringName,
	placeholder: String,
	context: Object = null
) -> TextKitLineField:
	var tokenizer: XebugTextKitExpressionTokenizer = XebugTextKitExpressionTokenizer.new()
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = field_id
	descriptor.tokenizer = tokenizer
	descriptor.token_kinds = tokenizer.get_kinds()
	descriptor.allow_free_text = true
	descriptor.block_on_error = false
	descriptor.metadata[FIELD_KIND] = &"expression"

	var symbols: Array[String] = collect_symbols(context)
	var validator: XebugTextKitValidator = XebugTextKitValidator.new()
	validator.symbols = symbols
	validator.check_unknown_symbols = not symbols.is_empty()
	descriptor.validators.append(validator)
	descriptor.metadata[DESCRIPTOR_SYMBOLS] = symbols

	var library: TextKitArrayLibrary = XebugTextKitLibrarySource.from_values(
		library_values(symbols),
		&"xebug.expression.symbols"
	)
	descriptor.libraries[XebugTextKitExpressionTokenizer.KIND_IDENTIFIER] = library

	var field: TextKitLineField = TextKitLineField.new(descriptor)
	field.placeholder_text = placeholder
	XebugTextKitInputFilter.attach_expression(field)
	return field


## Creates a free-text log field. It makes no expression-diagnostic claims.
static func create_log_field(field_id: StringName, placeholder: String) -> TextKitLineField:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = field_id
	descriptor.tokenizer = TextKitWordTokenizer.new()
	descriptor.token_kinds = descriptor.tokenizer.get_kinds()
	descriptor.allow_free_text = true
	descriptor.block_on_error = false
	descriptor.metadata[FIELD_KIND] = &"log"

	var field: TextKitLineField = TextKitLineField.new(descriptor)
	field.placeholder_text = placeholder
	return field


## Refreshes symbols and the suggestion library for an existing field.
static func refresh_symbols(field: Object, context: Object) -> void:
	if field == null or not field.has_method("get_descriptor"):
		return
	var descriptor: TextKitDescriptor = field.call("get_descriptor") as TextKitDescriptor
	if descriptor == null:
		return
	var symbols: Array[String] = collect_symbols(context)
	for validator: TextKitValidator in descriptor.validators:
		if validator is XebugTextKitValidator:
			var expression_validator: XebugTextKitValidator = validator
			expression_validator.symbols = symbols
			expression_validator.check_unknown_symbols = not symbols.is_empty()
	descriptor.metadata[DESCRIPTOR_SYMBOLS] = symbols
	descriptor.libraries[XebugTextKitExpressionTokenizer.KIND_IDENTIFIER] = \
		XebugTextKitLibrarySource.from_values(
			library_values(symbols),
			&"xebug.expression.symbols"
		)


## Collects known root identifiers from the Xebug debug context when available.
static func collect_symbols(context: Object) -> Array[String]:
	var symbols: Array[String] = []
	if context == null:
		return symbols
	var console_object: Variant = context.get("console")
	if console_object == null or not console_object.has_method("execute_command"):
		return symbols

	var seen: Dictionary[String, bool] = {}
	for command: String in ["debug.locals", "debug.members", "debug.globals"]:
		var result_variant: Variant = console_object.call("execute_command", command)
		if not result_variant is Dictionary:
			continue
		var result: Dictionary = result_variant
		var vars_variant: Variant = result.get("vars", [])
		if not vars_variant is Array:
			continue
		var vars: Array = vars_variant
		for entry_variant: Variant in vars:
			if not entry_variant is Dictionary:
				continue
			var entry: Dictionary = entry_variant
			var name: String = String(entry.get("name", "")).strip_edges()
			if name.is_empty() or seen.has(name):
				continue
			seen[name] = true
			symbols.append(name)
	symbols.sort()
	return symbols


## Returns the host keywords and literals included in suggestions.
static func known_keywords() -> Array[String]:
	var keywords: Array[String] = []
	for keyword: String in XebugTextKitValidator.KEYWORDS:
		keywords.append(keyword)
	return keywords


## Returns keywords plus [param symbols], de-duplicated and stable.
static func library_values(symbols: Array[String]) -> Array[String]:
	var values: Array[String] = []
	var seen: Dictionary[String, bool] = {}
	for keyword: String in known_keywords():
		_seen_append(values, seen, keyword)
	for symbol: String in symbols:
		_seen_append(values, seen, symbol)
	return values


## Converts TextKit diagnostics into JSON-safe dictionaries.
static func diagnostics_to_dictionaries(diagnostics: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Variant in diagnostics:
		if not item is TextKitDiagnostic:
			continue
		var diagnostic: TextKitDiagnostic = item
		var quickfixes: Array[Dictionary] = []
		for quickfix: TextKitQuickfix in diagnostic.quickfixes:
			quickfixes.append({
				"label": quickfix.label,
				"replacement": quickfix.replacement,
				"start": quickfix.span.start,
				"end": quickfix.span.end,
				"code": String(quickfix.diagnostic_code),
			})
		result.append({
			"code": String(diagnostic.code),
			"severity": diagnostic.severity,
			"message": diagnostic.message,
			"message_key": String(diagnostic.message_key),
			"start": diagnostic.span.start,
			"end": diagnostic.span.end,
			"quickfixes": quickfixes,
		})
	return result


## Tokenizes [param text] with the host expression tokenizer.
static func tokenize_expression(text: String) -> Array[Dictionary]:
	var tokenizer: XebugTextKitExpressionTokenizer = XebugTextKitExpressionTokenizer.new()
	var tokenization: TextKitTokenization = tokenizer.tokenize(text, 1)
	var result: Array[Dictionary] = []
	for token: TextKitToken in tokenization.tokens:
		result.append({
			"text": token.text,
			"resolved": token.resolved,
			"kind": String(token.kind),
			"start": token.span.start,
			"end": token.span.end,
			"segment_index": token.segment_index,
		})
	return result


## Validates [param text] with optional [param symbols].
static func validate_expression(text: String, symbols: Array[String]) -> Array[Dictionary]:
	var tokenizer: XebugTextKitExpressionTokenizer = XebugTextKitExpressionTokenizer.new()
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"xebug.expression.test"
	descriptor.tokenizer = tokenizer
	descriptor.token_kinds = tokenizer.get_kinds()
	descriptor.allow_free_text = true

	var validator: XebugTextKitValidator = XebugTextKitValidator.new()
	validator.symbols = symbols
	validator.check_unknown_symbols = not symbols.is_empty()
	descriptor.validators.append(validator)

	var tokenization: TextKitTokenization = tokenizer.tokenize(text, 1)
	var context: TextKitValidationContext = TextKitValidationContext.new(
		null, descriptor, text, 1
	)
	var diagnostics: Array[TextKitDiagnostic] = validator.validate(tokenization.tokens, context)
	return diagnostics_to_dictionaries(diagnostics)


## Appends [param value] to [param values] unless it was already seen.
static func _seen_append(
	values: Array[String],
	seen: Dictionary[String, bool],
	value: String
) -> void:
	if value.is_empty() or seen.has(value):
		return
	seen[value] = true
	values.append(value)
