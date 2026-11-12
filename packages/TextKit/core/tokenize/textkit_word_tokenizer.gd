## Tokenizes whitespace-delimited words.
##
## This tokenizer is for simple vocabularies and argument hints. It is not an
## expression tokenizer: calls, member access, and quoted strings need a
## host-supplied expression tokenizer.
class_name TextKitWordTokenizer
extends TextKitTokenizer


## Returns the stable tokenizer id.
func get_id() -> StringName:
	return &"word"


## Returns the token kinds produced by this tokenizer.
func get_kinds() -> Array[StringName]:
	var kinds: Array[StringName] = [TextKitTokenKind.WORD]
	return kinds


## Tokenizes [param text] into whitespace-separated words.
func tokenize(text: String, generation: int = 0) -> TextKitTokenization:
	var result: TextKitTokenization = TextKitTokenization.new()
	result.text = text
	result.generation = generation

	var index: int = 0
	var word_index: int = 0
	while index < text.length():
		while index < text.length() and _is_space(text, index):
			index += 1
		if index >= text.length():
			break

		var word_start: int = index
		while index < text.length() and not _is_space(text, index):
			index += 1

		var token: TextKitToken = TextKitToken.new()
		token.span = TextKitSpan.new(word_start, index)
		token.text = text.substr(word_start, index - word_start)
		token.kind = TextKitTokenKind.WORD
		token.segment_index = word_index
		token.resolved = token.text
		result.tokens.append(token)
		word_index += 1

	result.build_gaps()
	return result


## Returns true when the character at [param index] is whitespace.
func _is_space(text: String, index: int) -> bool:
	return text.substr(index, 1).strip_edges().is_empty()
