## Tokenizes JSON keys and scalar values without reserializing the document.
##
## The tokenizer is a scanner, not a full parser. It preserves raw text, key
## order, escapes, number formatting, and whitespace. Malformed JSON produces a
## best-effort tokenization plus the `invalid_json` error, never a rewrite.
class_name TextKitJsonTokenizer
extends TextKitTokenizer


## Returns the stable tokenizer id.
func get_id() -> StringName:
	return &"json"


## Returns the JSON key and value token kinds.
func get_kinds() -> Array[StringName]:
	var kinds: Array[StringName] = [
		TextKitTokenKind.JSON_KEY,
		TextKitTokenKind.JSON_VALUE,
	]
	return kinds


## Tokenizes [param text] into JSON key/value tokens.
func tokenize(text: String, generation: int = 0) -> TextKitTokenization:
	var result: TextKitTokenization = TextKitTokenization.new()
	result.text = text
	result.generation = generation
	if text.strip_edges().is_empty():
		result.error = &"invalid_json"
		result.build_gaps()
		return result

	var index: int = 0
	var expecting_value: bool = false
	while index < text.length():
		var character: String = text.substr(index, 1)
		if _is_space(character):
			index += 1
			continue

		if character == "\"":
			var read: Dictionary = _read_string(text, index)
			var token: TextKitToken = read["token"]
			if not bool(read.get("closed", false)):
				result.error = &"invalid_json"
			var lookahead: int = token.span.end
			while lookahead < text.length() and _is_space(text.substr(lookahead, 1)):
				lookahead += 1
			var is_key: bool = lookahead < text.length() and text.substr(lookahead, 1) == ":"
			token.kind = TextKitTokenKind.JSON_KEY if is_key else TextKitTokenKind.JSON_VALUE
			token.resolved = _unescape(token.text)
			result.tokens.append(token)
			if not is_key:
				expecting_value = false
			index = token.span.end
			continue

		if character == "-" or _is_digit(character):
			var number_start: int = index
			index += 1
			while index < text.length() and _is_number_char(text.substr(index, 1)):
				index += 1
			var number_token: TextKitToken = TextKitToken.new()
			number_token.span = TextKitSpan.new(number_start, index)
			number_token.text = text.substr(number_start, index - number_start)
			number_token.kind = TextKitTokenKind.JSON_VALUE
			number_token.resolved = number_token.text
			result.tokens.append(number_token)
			expecting_value = false
			continue

		if text.substr(index, 4) == "true":
			_append_literal(result, text, index, 4, true)
			expecting_value = false
			index += 4
			continue
		if text.substr(index, 5) == "false":
			_append_literal(result, text, index, 5, false)
			expecting_value = false
			index += 5
			continue
		if text.substr(index, 4) == "null":
			_append_literal(result, text, index, 4, null)
			expecting_value = false
			index += 4
			continue

		if "{}[]:,".contains(character):
			if character == ":":
				expecting_value = true
			elif character == ",":
				if expecting_value:
					result.error = &"invalid_json"
				expecting_value = false
			elif character == "}" or character == "]":
				if expecting_value:
					result.error = &"invalid_json"
				expecting_value = false
			elif character == "{" or character == "[":
				expecting_value = false
			index += 1
			continue

		result.error = &"invalid_json"
		index += 1

	if expecting_value:
		result.error = &"invalid_json"
	result.build_gaps()
	return result


## Returns a correctly escaped JSON string literal for [param value].
static func quote(value: String) -> String:
	var escaped: String = "\""
	for index: int in range(value.length()):
		var code: int = value.unicode_at(index)
		var character: String = value.substr(index, 1)
		if character == "\"":
			escaped += "\\\""
		elif character == "\\":
			escaped += "\\\\"
		elif character == "\n":
			escaped += "\\n"
		elif character == "\r":
			escaped += "\\r"
		elif character == "\t":
			escaped += "\\t"
		elif character == "\b":
			escaped += "\\b"
		elif character == "\f":
			escaped += "\\f"
		elif code < 32:
			escaped += "\\u%04x" % code
		else:
			escaped += character
	return escaped + "\""


## Replaces keys and string values with a quoted/escaped replacement.
func plan_replace(
	token: TextKitToken,
	replacement: String,
	generation: int = -1
) -> TextKitEditPlan:
	var formatted: String = replacement
	if token != null:
		if token.kind == TextKitTokenKind.JSON_KEY:
			formatted = quote(replacement)
		elif token.kind == TextKitTokenKind.JSON_VALUE and token.text.begins_with("\""):
			formatted = quote(replacement)
	return super.plan_replace(token, formatted, generation)


## Reads a JSON string and returns [code]{token, closed}[/code].
func _read_string(text: String, start: int) -> Dictionary:
	var index: int = start + 1
	var escaped: bool = false
	var closed: bool = false
	while index < text.length():
		var character: String = text.substr(index, 1)
		if escaped:
			escaped = false
			index += 1
			continue
		if character == "\\":
			escaped = true
			index += 1
			continue
		if character == "\"":
			index += 1
			closed = true
			break
		index += 1
	var token: TextKitToken = TextKitToken.new()
	token.span = TextKitSpan.new(start, index)
	token.text = text.substr(start, index - start)
	token.kind = TextKitTokenKind.JSON_VALUE
	token.resolved = _unescape(token.text)
	return {"token": token, "closed": closed}


## Appends a boolean/null literal token.
func _append_literal(
	result: TextKitTokenization,
	text: String,
	start: int,
	length: int,
	value: Variant
) -> void:
	var token: TextKitToken = TextKitToken.new()
	token.span = TextKitSpan.new(start, start + length)
	token.text = text.substr(start, length)
	token.kind = TextKitTokenKind.JSON_VALUE
	token.resolved = value
	result.tokens.append(token)


## Decodes JSON string escapes.
func _unescape(raw: String) -> String:
	if not raw.begins_with("\""):
		return raw
	var inner: String = raw.substr(1)
	if inner.ends_with("\""):
		inner = inner.substr(0, inner.length() - 1)
	var result: String = ""
	var index: int = 0
	while index < inner.length():
		var character: String = inner.substr(index, 1)
		if character != "\\":
			result += character
			index += 1
			continue
		if index + 1 >= inner.length():
			result += "\\"
			break
		var escape_character: String = inner.substr(index + 1, 1)
		match escape_character:
			"\"":
				result += "\""
				index += 2
			"\\":
				result += "\\"
				index += 2
			"/":
				result += "/"
				index += 2
			"b":
				result += "\b"
				index += 2
			"f":
				result += "\f"
				index += 2
			"n":
				result += "\n"
				index += 2
			"r":
				result += "\r"
				index += 2
			"t":
				result += "\t"
				index += 2
			"u":
				if index + 5 >= inner.length():
					result += escape_character
					index += 2
					continue
				var code: int = inner.substr(index + 2, 4).hex_to_int()
				index += 6
				if code >= 0xD800 and code <= 0xDBFF and index + 5 < inner.length():
					if inner.substr(index, 2) == "\\u":
						var low: int = inner.substr(index + 2, 4).hex_to_int()
						if low >= 0xDC00 and low <= 0xDFFF:
							code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
							index += 6
				result += String.chr(code)
			_:
				result += escape_character
				index += 2
	return result


## Returns true for whitespace.
func _is_space(character: String) -> bool:
	return character.strip_edges().is_empty()


## Returns true for a decimal digit.
func _is_digit(character: String) -> bool:
	return "0123456789".contains(character)


## Returns true for a number character.
func _is_number_char(character: String) -> bool:
	return "0123456789.eE+-".contains(character)
