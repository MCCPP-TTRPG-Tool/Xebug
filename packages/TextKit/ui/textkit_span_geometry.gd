## Converts token/diagnostic spans into visible editor rects.
class_name TextKitSpanGeometry
extends RefCounted


## Returns merged, visible rects for [param span] in [param editor].
static func rects_for_span(editor: TextEdit, text: String, span: TextKitSpan) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if editor == null:
		return rects
	return rects_for_span_with_provider(
		text,
		span,
		func(line: int, column: int) -> Rect2i:
			return editor.get_rect_at_line_column(line, column)
	)


## Returns merged rects using [param provider] instead of a live editor.
##
## The provider takes [code](line, column)[/code] and returns a local
## [Rect2i]; a negative position means the position is offscreen and is skipped.
static func rects_for_span_with_provider(
	text: String,
	span: TextKitSpan,
	provider: Callable
) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if span == null or not provider.is_valid():
		return rects
	var normalized: String = TextKitTextMap.normalize(text)
	var start: int = clampi(span.start, 0, normalized.length())
	var end: int = clampi(span.end, 0, normalized.length())
	if end <= start:
		return rects
	for offset: int in range(start, end):
		var position: Vector2i = TextKitTextMap.line_column_at_offset(normalized, offset)
		var value: Variant = provider.call(position.x, position.y)
		var rect: Rect2i = value
		if rect.position.x < 0 or rect.position.y < 0:
			continue
		rects.append(Rect2(Vector2(rect.position), Vector2(rect.size)))
	return merge_rects(rects)


## Merges adjacent rects on the same visual row.
static func merge_rects(rects: Array[Rect2]) -> Array[Rect2]:
	var merged: Array[Rect2] = []
	for rect: Rect2 in rects:
		var found: bool = false
		for index: int in range(merged.size()):
			var current: Rect2 = merged[index]
			if absf(current.position.y - rect.position.y) > 1.0:
				continue
			var current_right: float = current.position.x + current.size.x
			var rect_right: float = rect.position.x + rect.size.x
			if rect.position.x <= current_right + 1.0 and rect_right >= current.position.x - 1.0:
				var left: float = minf(current.position.x, rect.position.x)
				var right: float = maxf(current_right, rect_right)
				merged[index] = Rect2(
					left,
					current.position.y,
					right - left,
					maxf(current.size.y, rect.size.y)
				)
				found = true
				break
		if not found:
			merged.append(rect)
	return merged
