## Tokenizes a comma/semicolon-separated list.
##
## Supports double-quoted items and doubled-quote escapes. Raw token text keeps
## the quotes so the round-trip invariant holds; [member TextKitToken.resolved]
## carries the unquoted value. Surrounding whitespace stays in the gaps.
class_name TextKitCsvTokenizer
extends TextKitTokenizer

## Item separator. Must be exactly one character.
var separator: String = ","
## Quote character. Must be exactly one character.
var quote: String = "\""


## Creates a CSV tokenizer with [param p_separator] and [param p_quote].
func _init(p_separator: String = ",", p_quote: String = "\"") -> void:
	separator = p_separator
	quote = p_quote


## Returns the stable tokenizer id.
func get_id() -> StringName:
	return &"csv"


## Returns the token kinds produced by this tokenizer.
func get_kinds() -> Array[StringName]:
	var kinds: Array[StringName] = [TextKitTokenKind.LIST_ITEM]
	return kinds


## Tokenizes [param text] into list-item tokens.
func tokenize(text: String, generation: int = 0) -> TextKitTokenization:
	var result: TextKitTokenization = TextKitTokenization.new()
	result.text = text
	result.generation = generation
	if not _config_ok(result):
		return result

	var item_start: int = 0
	var item_index: int = 0
	var index: int = 0
	var in_quotes: bool = false
	var after_quote: bool = false
	var quoted: bool = false
	var seen_content: bool = false
	var value: String = ""

	while index < text.length():
		var character: String = text.substr(index, 1)

		if in_quotes:
			if character == quote:
				if _is_escaped_quote(text, index):
					value += quote
					index += 2
					continue
				in_quotes = false
				after_quote = true
				index += 1
				continue
			value += character
			index += 1
			continue

		if character == separator:
			result.tokens.append(_make_token(text, item_start, index, value, quoted, item_index))
			item_index += 1
			item_start = index + 1
			value = ""
			quoted = false
			seen_content = false
			after_quote = false
			index += 1
			continue

		if after_quote:
			if _is_space(character):
				index += 1
				continue
			value += character
			after_quote = false
			seen_content = true
			index += 1
			continue

		if character == quote and not seen_content:
			in_quotes = true
			quoted = true
			value = ""
			index += 1
			continue

		if not _is_space(character):
			seen_content = true
		value += character
		index += 1

	if in_quotes:
		result.error = &"unterminated_quote"
	result.tokens.append(_make_token(text, item_start, text.length(), value, quoted, item_index))
	result.build_gaps()
	return result


## Returns configuration errors for invalid separator/quote lengths.
func validate_config() -> Array[String]:
	var errors: Array[String] = []
	if separator.length() != 1:
		errors.append("CSV separator must be exactly one character")
	if quote.length() != 1:
		errors.append("CSV quote must be exactly one character")
	return errors


## Returns false and records a tokenization error when config is invalid.
func _config_ok(result: TextKitTokenization) -> bool:
	if separator.length() != 1:
		result.error = &"invalid_separator"
		return false
	if quote.length() != 1:
		result.error = &"invalid_quote"
		return false
	return true


## Builds a trimmed token for one raw CSV item.
func _make_token(
	text: String,
	raw_start: int,
	raw_end: int,
	value: String,
	quoted: bool,
	item_index: int
) -> TextKitToken:
	var raw: String = text.substr(raw_start, raw_end - raw_start)
	var trimmed_raw: String = raw.strip_edges()
	var span_start: int = raw_start
	var span_end: int = raw_start
	if not trimmed_raw.is_empty():
		span_start = raw_start + raw.find(trimmed_raw)
		span_end = span_start + trimmed_raw.length()

	var token: TextKitToken = TextKitToken.new()
	token.span = TextKitSpan.new(span_start, span_end)
	token.text = text.substr(span_start, span_end - span_start)
	token.kind = TextKitTokenKind.LIST_ITEM
	token.segment_index = item_index
	token.resolved = value if quoted else value.strip_edges()
	return token


## Returns true when the quote at [param index] is doubled.
func _is_escaped_quote(text: String, index: int) -> bool:
	if index + 1 >= text.length():
		return false
	return text.substr(index + 1, 1) == quote


## Returns true when [param character] is whitespace.
func _is_space(character: String) -> bool:
	return character.strip_edges().is_empty()
