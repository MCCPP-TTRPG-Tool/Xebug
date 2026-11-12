## Tokenizes dot-separated path segments while preserving separators/whitespace.
class_name TextKitPathTokenizer
extends TextKitTokenizer

## Segment separator. Must not be empty.
var separator: String = "."


## Creates a path tokenizer with [param p_separator].
func _init(p_separator: String = ".") -> void:
	separator = p_separator


## Returns the stable tokenizer id.
func get_id() -> StringName:
	return &"path"


## Returns the token kinds produced by this tokenizer.
func get_kinds() -> Array[StringName]:
	var kinds: Array[StringName] = [TextKitTokenKind.PATH_SEGMENT]
	return kinds


## Tokenizes [param text] into trimmed path-segment tokens.
func tokenize(text: String, generation: int = 0) -> TextKitTokenization:
	var result: TextKitTokenization = TextKitTokenization.new()
	result.text = text
	result.generation = generation
	if separator.is_empty():
		result.error = &"invalid_separator"
		return result

	var segment_start: int = 0
	var segment_index: int = 0
	while true:
		var separator_index: int = text.find(separator, segment_start)
		var segment_end: int = separator_index if separator_index >= 0 else text.length()
		result.tokens.append(_make_token(text, segment_start, segment_end, segment_index))
		if separator_index < 0:
			break
		segment_start = separator_index + separator.length()
		segment_index += 1

	result.build_gaps()
	return result


## Returns configuration errors for an empty separator.
func validate_config() -> Array[String]:
	var errors: Array[String] = []
	if separator.is_empty():
		errors.append("path separator must not be empty")
	return errors


## Builds a trimmed token for one path segment.
func _make_token(text: String, segment_start: int, segment_end: int, segment_index: int) -> TextKitToken:
	var raw: String = text.substr(segment_start, segment_end - segment_start)
	var trimmed: String = raw.strip_edges()
	var span_start: int = segment_start
	var span_end: int = segment_start
	if not trimmed.is_empty():
		span_start = segment_start + raw.find(trimmed)
		span_end = span_start + trimmed.length()

	var token: TextKitToken = TextKitToken.new()
	token.span = TextKitSpan.new(span_start, span_end)
	token.text = text.substr(span_start, span_end - span_start)
	token.kind = TextKitTokenKind.PATH_SEGMENT
	token.segment_index = segment_index
	token.resolved = token.text
	return token
