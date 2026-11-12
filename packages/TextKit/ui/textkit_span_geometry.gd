## Converts token/diagnostic spans into visible editor rects.
class_name TextKitSpanGeometry
extends RefCounted

static var _cached_source: String = ""
static var _cached_normalized: String = ""
static var _cache_valid: bool = false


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
	var normalized: String = _normalized_for(text)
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
##
## Sorted rect runs (the order span geometry produces: non-decreasing row, then
## column) use a single linear scan. Arbitrary input falls back to the original
## first-match scan so public ordering and grouping stay unchanged.
static func merge_rects(rects: Array[Rect2]) -> Array[Rect2]:
	if rects.size() <= 1:
		return rects.duplicate()
	if _is_sorted_run(rects):
		return _merge_sorted_run(rects)
	return _merge_first_match(rects)


## Returns the normalized text, rebuilding the one-entry cache when needed.
static func _normalized_for(text: String) -> String:
	if _cache_valid and text == _cached_source:
		return _cached_normalized
	_cached_source = text
	_cached_normalized = TextKitTextMap.normalize(text)
	_cache_valid = true
	return _cached_normalized


## Returns true when rows never decrease and same-row columns never decrease.
##
## A row gap of exactly 1.0 is treated as unsorted because the legacy merge
## matches rows within 1.0; sending that case through the exact fallback keeps
## the fuzzy-row contract identical.
static func _is_sorted_run(rects: Array[Rect2]) -> bool:
	for index: int in range(1, rects.size()):
		var previous: Rect2 = rects[index - 1]
		var current: Rect2 = rects[index]
		var row_delta: float = current.position.y - previous.position.y
		if row_delta < 0.0:
			return false
		if row_delta > 0.0 and row_delta <= 1.0:
			return false
		if row_delta == 0.0 and current.position.x < previous.position.x:
			return false
	return true


## Linear merge for sorted rect runs: only the trailing row can still match.
##
## Accumulates the current group's edges and builds one [Rect2] per merged row
## instead of rewriting the array element for every input rect.
static func _merge_sorted_run(rects: Array[Rect2]) -> Array[Rect2]:
	var merged: Array[Rect2] = []
	var has_current: bool = false
	var left: float = 0.0
	var top: float = 0.0
	var right: float = 0.0
	var height: float = 0.0
	for rect: Rect2 in rects:
		var rect_right: float = rect.position.x + rect.size.x
		if not has_current:
			left = rect.position.x
			top = rect.position.y
			right = rect_right
			height = rect.size.y
			has_current = true
			continue
		var touches: bool = (
			absf(top - rect.position.y) <= 1.0
			and rect.position.x <= right + 1.0
			and rect_right >= left - 1.0
		)
		if touches:
			left = minf(left, rect.position.x)
			right = maxf(right, rect_right)
			height = maxf(height, rect.size.y)
			continue
		merged.append(Rect2(left, top, right - left, height))
		left = rect.position.x
		top = rect.position.y
		right = rect_right
		height = rect.size.y
	if has_current:
		merged.append(Rect2(left, top, right - left, height))
	return merged


## Exact legacy merge for unsorted input: first matching group in input order.
static func _merge_first_match(rects: Array[Rect2]) -> Array[Rect2]:
	var merged: Array[Rect2] = []
	for rect: Rect2 in rects:
		var found: bool = false
		for index: int in range(merged.size()):
			var current: Rect2 = merged[index]
			if not _same_row_or_touching(current, rect):
				continue
			merged[index] = _union(current, rect)
			found = true
			break
		if not found:
			merged.append(rect)
	return merged


## Returns true when two rects share a row (within 1 px) and touch/overlap.
static func _same_row_or_touching(current: Rect2, rect: Rect2) -> bool:
	if absf(current.position.y - rect.position.y) > 1.0:
		return false
	var current_right: float = current.position.x + current.size.x
	var rect_right: float = rect.position.x + rect.size.x
	return rect.position.x <= current_right + 1.0 and rect_right >= current.position.x - 1.0


## Unions two touching rects, keeping [param current]'s row and max height.
static func _union(current: Rect2, rect: Rect2) -> Rect2:
	var current_right: float = current.position.x + current.size.x
	var rect_right: float = rect.position.x + rect.size.x
	var left: float = minf(current.position.x, rect.position.x)
	var right: float = maxf(current_right, rect_right)
	return Rect2(
		left,
		current.position.y,
		right - left,
		maxf(current.size.y, rect.size.y)
	)