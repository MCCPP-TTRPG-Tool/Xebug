## A half-open code-point range [start, end) in a raw text field.
##
## Spans are the shared geometry primitive for tokens, gaps, diagnostics, and
## edit plans. They never carry a reference to the source text; call [method slice]
## with the raw string when the text is needed.
class_name TextKitSpan
extends RefCounted

## Inclusive character offset where the span starts.
var start: int = 0
## Exclusive character offset where the span ends.
var end: int = 0


## Creates a span. Both offsets default to zero.
func _init(p_start: int = 0, p_end: int = 0) -> void:
	start = p_start
	end = p_end


## Returns the number of code points in the span.
func length() -> int:
	return end - start


## Returns true when the span covers no characters.
func is_empty() -> bool:
	return end <= start


## Returns true when the span has a non-negative start and is not inverted.
func is_valid() -> bool:
	return start >= 0 and end >= start


## Returns true when [param offset] is inside [code][start, end)[/code].
func contains(offset: int) -> bool:
	return offset >= start and offset < end


## Returns true when this span and [param other] share at least one character.
func overlaps(other: TextKitSpan) -> bool:
	if other == null:
		return false
	return start < other.end and other.start < end


## Returns the raw substring covered by this span, clamped to [param text].
func slice(text: String) -> String:
	if not is_valid() or start >= text.length():
		return ""
	var clamped_end: int = mini(end, text.length())
	return text.substr(start, clamped_end - start)


## Returns an independent copy of this span.
func duplicate_span() -> TextKitSpan:
	return TextKitSpan.new(start, end)
