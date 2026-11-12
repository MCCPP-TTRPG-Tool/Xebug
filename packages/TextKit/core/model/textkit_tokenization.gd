## The result of one tokenizer pass over a field's raw text.
class_name TextKitTokenization
extends RefCounted

## Raw field text this tokenization describes.
var text: String = ""
## Text generation that produced this tokenization.
var generation: int = 0
## Ordered, non-overlapping tokens.
var tokens: Array[TextKitToken] = []
## Ordered spans covering every character not covered by a token.
var gaps: Array[TextKitSpan] = []
## Stable error code; empty when tokenization succeeded.
var error: StringName = &""


## Returns true when tokenization completed without a tokenizer error.
func is_valid() -> bool:
	return error.is_empty()


## Returns the token containing [param offset], or null.
func token_at_offset(offset: int) -> TextKitToken:
	for token: TextKitToken in tokens:
		if token.span.contains(offset):
			return token
	return null


## Recomputes [member gaps] as the complement of [member tokens].
##
## Tokenizers call this after producing tokens. Gaps include separators,
## whitespace, and any other characters between tokens, so
## [code]concat(token.text) + concat(gap text) == text[/code].
func build_gaps() -> void:
	gaps.clear()
	var cursor: int = 0
	for token: TextKitToken in tokens:
		if token.span.start > cursor:
			gaps.append(TextKitSpan.new(cursor, token.span.start))
		cursor = maxi(cursor, token.span.end)
	if cursor < text.length():
		gaps.append(TextKitSpan.new(cursor, text.length()))


## Returns the raw text of all gaps in order.
func gaps_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for gap: TextKitSpan in gaps:
		parts.append(gap.slice(text))
	return "".join(parts)
