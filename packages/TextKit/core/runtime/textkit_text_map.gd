## Pure offset <-> line/column mapping for TextKit fields.
##
## TextEdit normalizes CRLF/CR to LF. This helper does the same so token
## offsets and editor positions agree.
##
## Line-start offsets are cached for the most recent text, so repeated lookups
## (including a full-field sweep) are O(log n) each after one O(n) build. The
## cache is keyed by the raw text; [method rebuild] precomputes it explicitly
## when the caller already knows which text is active.
class_name TextKitTextMap
extends RefCounted

static var _cached_source: String = ""
static var _cached_normalized: String = ""
static var _cached_line_starts: PackedInt32Array = PackedInt32Array()
static var _cache_valid: bool = false


## Normalizes CRLF/CR line endings to LF.
static func normalize(text: String) -> String:
	return text.replace("\r\n", "\n").replace("\r", "\n")


## Precomputes the line-start cache for [param text].
##
## Optional: lookups build the cache on first use. Call this when the active
## text is known ahead of time and the first lookup's build cost matters.
static func rebuild(text: String) -> void:
	_cached_source = text
	_cached_normalized = normalize(text)
	_cached_line_starts = _build_line_starts(_cached_normalized)
	_cache_valid = true


## Returns the logical line/column for a code-point offset.
static func line_column_at_offset(text: String, offset: int) -> Vector2i:
	_ensure_cache(text)
	var clamped: int = clampi(offset, 0, _cached_normalized.length())
	var line: int = _line_index_for_offset(_cached_line_starts, clamped)
	return Vector2i(line, clamped - _cached_line_starts[line])


## Returns the code-point offset for a line/column, clamped to the line.
static func offset_at_line_column(text: String, line: int, column: int) -> int:
	_ensure_cache(text)
	var target_line: int = maxi(line, 0)
	if target_line >= _cached_line_starts.size():
		return _cached_normalized.length()
	var line_start: int = _cached_line_starts[target_line]
	var line_end: int = _cached_normalized.length()
	if target_line + 1 < _cached_line_starts.size():
		line_end = _cached_line_starts[target_line + 1] - 1
	return line_start + clampi(column, 0, line_end - line_start)


## Returns the number of logical lines (empty text is one line).
static func line_count(text: String) -> int:
	_ensure_cache(text)
	return _cached_line_starts.size()


## Returns the text of [param line], or an empty string when out of range.
static func line_text(text: String, line: int) -> String:
	_ensure_cache(text)
	var target_line: int = maxi(line, 0)
	if target_line >= _cached_line_starts.size():
		return ""
	var line_start: int = _cached_line_starts[target_line]
	var line_end: int = _cached_normalized.length()
	if target_line + 1 < _cached_line_starts.size():
		line_end = _cached_line_starts[target_line + 1] - 1
	return _cached_normalized.substr(line_start, line_end - line_start)


## Rebuilds the cache when [param text] is not the cached text.
static func _ensure_cache(text: String) -> void:
	if _cache_valid and text == _cached_source:
		return
	rebuild(text)


## Builds the normalized-text offsets at which each line starts.
static func _build_line_starts(normalized: String) -> PackedInt32Array:
	var starts: PackedInt32Array = PackedInt32Array()
	starts.append(0)
	var index: int = normalized.find("\n", 0)
	while index >= 0:
		starts.append(index + 1)
		index = normalized.find("\n", index + 1)
	return starts


## Returns the index of the last line start at or before [param offset].
static func _line_index_for_offset(starts: PackedInt32Array, offset: int) -> int:
	var low: int = 0
	var high: int = starts.size() - 1
	while low < high:
		var mid: int = (low + high + 1) >> 1
		if starts[mid] <= offset:
			low = mid
		else:
			high = mid - 1
	return low