## Conservative expression tokenizer supplied by the Xebug host.
##
## This is not a full GDScript expression parser. It splits identifiers, dots,
## numbers, string literals, operators, and parentheses so breakpoint conditions
## and watch expressions get spans and basic diagnostics. Unknown grammar is
## reported by [XebugTextKitValidator]; TextKit still owns the field contract.
class_name XebugTextKitExpressionTokenizer
extends TextKitTokenizer

## Identifier token kind (also used by the symbol library).
const KIND_IDENTIFIER: StringName = &"expression_identifier"
## Member-access dot token kind.
const KIND_DOT: StringName = &"expression_dot"
## Operator token kind.
const KIND_OPERATOR: StringName = &"expression_operator"
## Numeric literal token kind.
const KIND_NUMBER: StringName = &"expression_number"
## Closed string literal token kind.
const KIND_STRING: StringName = &"expression_string"
## Unterminated string literal token kind.
const KIND_STRING_UNTERMINATED: StringName = &"expression_string_unterminated"
## Parenthesis, bracket, or brace token kind.
const KIND_PAREN: StringName = &"expression_paren"
## Unrecognized character token kind.
const KIND_UNKNOWN: StringName = &"expression_unknown"

const OPERATORS: PackedStringArray = [
	"<<=", ">>=",
	"==", "!=", "<=", ">=", "&&", "||", "**", ":=", "+=", "-=", "*=", "/=",
	"%=", "<<", ">>", "->", "..",
	"+", "-", "*", "/", "%", "<", ">", "!", "=", "&", "|", "^", "~", "?",
	":", ",", ";",
]


## Returns the stable tokenizer id.
func get_id() -> StringName:
	return &"xebug.expression"


## Returns the token kinds this tokenizer can produce.
func get_kinds() -> Array[StringName]:
	var kinds: Array[StringName] = [
		KIND_IDENTIFIER,
		KIND_DOT,
		KIND_OPERATOR,
		KIND_NUMBER,
		KIND_STRING,
		KIND_STRING_UNTERMINATED,
		KIND_PAREN,
		KIND_UNKNOWN,
	]
	return kinds


## Tokenizes [param text] into expression-oriented tokens.
func tokenize(text: String, generation: int = 0) -> TextKitTokenization:
	var result: TextKitTokenization = TextKitTokenization.new()
	result.text = text
	result.generation = generation

	var index: int = 0
	while index < text.length():
		var character: String = text.substr(index, 1)
		if _is_space(character):
			index += 1
			continue

		var start: int = index
		if character == "\"" or character == "'":
			index = _scan_string(text, index, character, result)
			continue
		if _is_digit(character):
			index = _scan_number(text, index, result)
			continue
		if _is_identifier_start(character):
			index = _scan_identifier(text, index, result)
			continue
		if _is_paren(character):
			index += 1
			_append_token(result, start, index, KIND_PAREN, character)
			continue

		var matched_operator: String = _match_operator(text, index)
		if not matched_operator.is_empty():
			index += matched_operator.length()
			_append_token(result, start, index, KIND_OPERATOR, matched_operator)
			continue
		if character == ".":
			index += 1
			_append_token(result, start, index, KIND_DOT, character)
			continue

		index += 1
		_append_token(result, start, index, KIND_UNKNOWN, character)

	result.build_gaps()
	return result


## Scans a quoted string, returning the next index.
func _scan_string(
	text: String,
	start: int,
	quote: String,
	result: TextKitTokenization
) -> int:
	var index: int = start + 1
	var closed: bool = false
	while index < text.length():
		var character: String = text.substr(index, 1)
		if character == "\\":
			index += 2
			if index > text.length():
				index = text.length()
			continue
		if character == quote:
			index += 1
			closed = true
			break
		index += 1

	var raw: String = text.substr(start, index - start)
	var resolved: String = raw
	if closed and raw.length() >= 2:
		resolved = raw.substr(1, raw.length() - 2)
	var kind: StringName = KIND_STRING if closed else KIND_STRING_UNTERMINATED
	_append_token(result, start, index, kind, resolved, raw)
	return index


## Scans a numeric literal, returning the next index.
func _scan_number(text: String, start: int, result: TextKitTokenization) -> int:
	var index: int = start
	while index < text.length() and _is_digit(text.substr(index, 1)):
		index += 1
	if index < text.length() and text.substr(index, 1) == ".":
		var next_index: int = index + 1
		if next_index < text.length() and _is_digit(text.substr(next_index, 1)):
			index = next_index
			while index < text.length() and _is_digit(text.substr(index, 1)):
				index += 1
	if index < text.length():
		var exponent: String = text.substr(index, 1).to_lower()
		if exponent == "e":
			var probe: int = index + 1
			if probe < text.length():
				var sign_character: String = text.substr(probe, 1)
				if sign_character == "+" or sign_character == "-":
					probe += 1
				if probe < text.length() and _is_digit(text.substr(probe, 1)):
					index = probe
					while index < text.length() and _is_digit(text.substr(index, 1)):
						index += 1
	var raw: String = text.substr(start, index - start)
	_append_token(result, start, index, KIND_NUMBER, raw, raw)
	return index


## Scans an identifier, returning the next index.
func _scan_identifier(text: String, start: int, result: TextKitTokenization) -> int:
	var index: int = start + 1
	while index < text.length() and _is_identifier_part(text.substr(index, 1)):
		index += 1
	var raw: String = text.substr(start, index - start)
	_append_token(result, start, index, KIND_IDENTIFIER, raw, raw)
	return index


## Appends one token to [param result].
func _append_token(
	result: TextKitTokenization,
	start: int,
	end: int,
	kind: StringName,
	resolved: String,
	raw: String = ""
) -> void:
	var token: TextKitToken = TextKitToken.new()
	token.span = TextKitSpan.new(start, end)
	token.text = raw if not raw.is_empty() else result.text.substr(start, end - start)
	token.kind = kind
	token.segment_index = -1
	token.resolved = resolved
	token.actions = []
	result.tokens.append(token)


## Returns the longest operator starting at [param index], or an empty string.
func _match_operator(text: String, index: int) -> String:
	for operator: String in OPERATORS:
		if text.substr(index, operator.length()) == operator:
			return operator
	return ""


## Returns true for whitespace.
func _is_space(character: String) -> bool:
	return character == " " or character == "\t" \
		or character == "\n" or character == "\r"


## Returns true for decimal digits.
func _is_digit(character: String) -> bool:
	return character >= "0" and character <= "9"


## Returns true when [param character] may start an identifier.
func _is_identifier_start(character: String) -> bool:
	return _is_letter(character) or character == "_" or character == "$"


## Returns true when [param character] may continue an identifier.
func _is_identifier_part(character: String) -> bool:
	return _is_identifier_start(character) or _is_digit(character)


## Returns true for ASCII letters.
func _is_letter(character: String) -> bool:
	return (character >= "a" and character <= "z") \
		or (character >= "A" and character <= "Z")


## Returns true for grouping punctuation.
func _is_paren(character: String) -> bool:
	return character == "(" or character == ")" \
		or character == "[" or character == "]" \
		or character == "{" or character == "}"
