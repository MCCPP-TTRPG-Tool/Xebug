## Conservative expression validator supplied by the Xebug host.
##
## It checks parentheses/brackets/braces balance, unterminated strings,
## unrecognized characters, and (when the host supplies symbols) unknown root
## identifiers. Member names after a dot and call names are intentionally not
## checked, because the host cannot resolve them without an evaluator.
class_name XebugTextKitValidator
extends TextKitValidator

## Diagnostic code for an identifier not present in the host symbol set.
const CODE_UNKNOWN_SYMBOL: StringName = &"xebug_expression_unknown_symbol"
## Diagnostic code for an unbalanced grouping character.
const CODE_UNBALANCED: StringName = &"xebug_expression_unbalanced"
## Diagnostic code for an unterminated string literal.
const CODE_UNTERMINATED_STRING: StringName = &"xebug_expression_unterminated_string"
## Diagnostic code for an unrecognized character.
const CODE_UNKNOWN_CHARACTER: StringName = &"xebug_expression_unknown_character"

const KEYWORDS: Array[String] = [
	"and", "or", "not", "in", "is",
	"true", "false", "null", "self",
	"PI", "TAU", "INF", "NAN",
]

## Known root identifiers. Empty disables unknown-symbol diagnostics.
var symbols: Array[String] = []
## Whether unknown root identifiers are reported.
var check_unknown_symbols: bool = false
## Stable validator id.
var id: StringName = &"xebug.expression"
## Validator sort order.
var order: int = 20
## Severity for unknown symbols.
var unknown_symbol_severity: int = TextKitDiagnostic.Severity.WARNING
## Severity for unbalanced grouping characters.
var balance_severity: int = TextKitDiagnostic.Severity.ERROR
## Severity for unterminated strings.
var string_severity: int = TextKitDiagnostic.Severity.ERROR
## Severity for unrecognized characters.
var unknown_character_severity: int = TextKitDiagnostic.Severity.WARNING


## Returns the stable validator id.
func get_id() -> StringName:
	return id


## Returns the validator sort order.
func get_order() -> int:
	return order


## Validates expression [param tokens] against [param context].
func validate(
	tokens: Array[TextKitToken],
	context: TextKitValidationContext
) -> Array[TextKitDiagnostic]:
	var diagnostics: Array[TextKitDiagnostic] = []
	if tokens == null:
		return _failure(context, "expression validator received null tokens")
	if context == null:
		return _failure(context, "expression validator received a null context")

	var known: Dictionary[String, bool] = {}
	for symbol: String in symbols:
		known[symbol] = true
	for keyword: String in KEYWORDS:
		known[keyword] = true

	var open_stack: Array[TextKitToken] = []
	for index: int in range(tokens.size()):
		var token: TextKitToken = tokens[index]
		if token == null:
			continue
		if token.kind == XebugTextKitExpressionTokenizer.KIND_STRING_UNTERMINATED:
			diagnostics.append(_diagnostic(
				token.span,
				string_severity,
				CODE_UNTERMINATED_STRING,
				"Unterminated string literal."
			))
			continue
		if token.kind == XebugTextKitExpressionTokenizer.KIND_UNKNOWN:
			diagnostics.append(_diagnostic(
				token.span,
				unknown_character_severity,
				CODE_UNKNOWN_CHARACTER,
				"Unrecognized character '%s' in expression." % token.text
			))
			continue
		if token.kind == XebugTextKitExpressionTokenizer.KIND_PAREN:
			_collect_balance(token, open_stack, diagnostics)
			continue
		if not check_unknown_symbols:
			continue
		if token.kind != XebugTextKitExpressionTokenizer.KIND_IDENTIFIER:
			continue
		if known.has(token.text):
			continue
		if _is_member_name(tokens, index):
			continue
		if _is_call_name(tokens, index):
			continue
		diagnostics.append(_diagnostic(
			token.span,
			unknown_symbol_severity,
			CODE_UNKNOWN_SYMBOL,
			"Unknown symbol '%s'; the host did not provide it." % token.text
		))

	for token: TextKitToken in open_stack:
		diagnostics.append(_diagnostic(
			token.span,
			balance_severity,
			CODE_UNBALANCED,
			"Unclosed '%s'." % token.text
		))
	return diagnostics


## Returns configuration errors.
func validate_config() -> Array[String]:
	var errors: Array[String] = []
	if String(id).strip_edges().is_empty():
		errors.append("expression validator id is required")
	if order < 0:
		errors.append("expression validator order must be >= 0")
	for symbol: String in symbols:
		if symbol.strip_edges().is_empty():
			errors.append("expression validator symbols must not contain empty names")
			break
	return errors


## Tracks one grouping token and reports mismatches immediately.
func _collect_balance(
	token: TextKitToken,
	open_stack: Array[TextKitToken],
	diagnostics: Array[TextKitDiagnostic]
) -> void:
	var text: String = token.text
	if _is_opener(text):
		open_stack.append(token)
		return
	if not _is_closer(text):
		return
	if open_stack.is_empty():
		diagnostics.append(_diagnostic(
			token.span,
			balance_severity,
			CODE_UNBALANCED,
			"Unexpected closing '%s'." % text
		))
		return
	var opener: TextKitToken = open_stack[open_stack.size() - 1]
	if _closer_for(opener.text) != text:
		diagnostics.append(_diagnostic(
			token.span,
			balance_severity,
			CODE_UNBALANCED,
			"Closing '%s' does not match '%s'." % [text, opener.text]
		))
		return
	open_stack.remove_at(open_stack.size() - 1)


## Returns true when [param index] is an identifier after a dot.
func _is_member_name(tokens: Array[TextKitToken], index: int) -> bool:
	if index <= 0:
		return false
	var previous: TextKitToken = tokens[index - 1]
	return previous != null and previous.kind == XebugTextKitExpressionTokenizer.KIND_DOT


## Returns true when [param index] is an identifier followed by '('.
func _is_call_name(tokens: Array[TextKitToken], index: int) -> bool:
	if index + 1 >= tokens.size():
		return false
	var following: TextKitToken = tokens[index + 1]
	return following != null \
		and following.kind == XebugTextKitExpressionTokenizer.KIND_PAREN \
		and following.text == "("


## Returns true for an opening grouping character.
func _is_opener(character: String) -> bool:
	return character == "(" or character == "[" or character == "{"


## Returns true for a closing grouping character.
func _is_closer(character: String) -> bool:
	return character == ")" or character == "]" or character == "}"


## Returns the closing character paired with [param opener].
func _closer_for(opener: String) -> String:
	match opener:
		"(":
			return ")"
		"[":
			return "]"
		"{":
			return "}"
	return ""
