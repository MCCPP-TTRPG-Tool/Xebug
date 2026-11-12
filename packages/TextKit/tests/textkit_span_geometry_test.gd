## Span-to-rect geometry tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _provider(line: int, column: int) -> Rect2i:
	return Rect2i(column * 10, line * 20, 10, 20)


func _offscreen_provider(line: int, column: int) -> Rect2i:
	if column == 1:
		return Rect2i(-1, -1, 0, 0)
	return Rect2i(column * 10, line * 20, 10, 20)


func test_single_line_span_merges() -> Dictionary:
	var rects: Array[Rect2] = TextKitSpanGeometry.rects_for_span_with_provider(
		"abc", TextKitSpan.new(0, 3), Callable(self, "_provider")
	)
	if rects.size() != 1:
		return Support.fail("expected 1 merged rect, got %d" % rects.size())
	if rects[0] != Rect2(0, 0, 30, 20):
		return Support.fail("merged rect wrong: %s" % str(rects[0]))
	return Support.ok()


func test_multiline_span_splits_by_row() -> Dictionary:
	var rects: Array[Rect2] = TextKitSpanGeometry.rects_for_span_with_provider(
		"ab\ncd", TextKitSpan.new(0, 5), Callable(self, "_provider")
	)
	if rects.size() != 2:
		return Support.fail("expected 2 row rects, got %d" % rects.size())
	return Support.ok()


func test_offscreen_rects_are_skipped() -> Dictionary:
	var rects: Array[Rect2] = TextKitSpanGeometry.rects_for_span_with_provider(
		"abc", TextKitSpan.new(0, 2), Callable(self, "_offscreen_provider")
	)
	if rects.size() != 1:
		return Support.fail("offscreen rect should be skipped")
	return Support.ok()


func test_empty_and_invalid_spans() -> Dictionary:
	var empty: Array[Rect2] = TextKitSpanGeometry.rects_for_span_with_provider(
		"abc", TextKitSpan.new(1, 1), Callable(self, "_provider")
	)
	if not empty.is_empty():
		return Support.fail("empty span should produce no rects")
	var invalid: Array[Rect2] = TextKitSpanGeometry.rects_for_span_with_provider(
		"abc", TextKitSpan.new(3, 1), Callable(self, "_provider")
	)
	if not invalid.is_empty():
		return Support.fail("inverted span should produce no rects")
	return Support.ok()


func test_merge_rects_adjacent_and_rows() -> Dictionary:
	var adjacent: Array[Rect2] = [Rect2(0, 0, 10, 20), Rect2(10, 0, 10, 20)]
	var merged: Array[Rect2] = TextKitSpanGeometry.merge_rects(adjacent)
	if merged.size() != 1 or merged[0] != Rect2(0, 0, 20, 20):
		return Support.fail("adjacent rects should merge")
	var rows: Array[Rect2] = [Rect2(0, 0, 10, 20), Rect2(0, 20, 10, 20)]
	var row_merged: Array[Rect2] = TextKitSpanGeometry.merge_rects(rows)
	if row_merged.size() != 2:
		return Support.fail("different rows should not merge")
	return Support.ok()


func test_many_span_batch_is_correct_and_bounded() -> Dictionary:
	var text: String = "a".repeat(1000)
	var spans: Array[TextKitSpan] = []
	for index: int in range(200):
		spans.append(TextKitSpan.new(index * 5, index * 5 + 5))
	var started: int = Time.get_ticks_usec()
	for index: int in range(spans.size()):
		var rects: Array[Rect2] = TextKitSpanGeometry.rects_for_span_with_provider(
			text, spans[index], Callable(self, "_provider")
		)
		if rects.size() != 1:
			return Support.fail("span %d produced %d rects" % [index, rects.size()])
		var expected: Rect2 = Rect2(index * 5 * 10, 0, 50, 20)
		if rects[0] != expected:
			return Support.fail("span %d rect %s != %s" % [index, str(rects[0]), str(expected)])
	var elapsed: int = Time.get_ticks_usec() - started
	if elapsed > 20000:
		return Support.fail("200-span batch too slow (O(n^2) regression): %d us" % elapsed)
	return Support.ok()


func test_merge_1000_rows_is_bounded() -> Dictionary:
	var rects: Array[Rect2] = []
	for index: int in range(1000):
		rects.append(Rect2(0, index * 20, 8, 20))
	var started: int = Time.get_ticks_usec()
	var merged: Array[Rect2] = TextKitSpanGeometry.merge_rects(rects)
	var elapsed: int = Time.get_ticks_usec() - started
	if merged.size() != 1000:
		return Support.fail("expected 1000 row rects, got %d" % merged.size())
	if elapsed > 10000:
		return Support.fail("1000-row merge too slow (O(k^2) regression): %d us" % elapsed)
	return Support.ok()


func test_merge_unsorted_preserves_first_match_order() -> Dictionary:
	var rects: Array[Rect2] = [
		Rect2(0, 0, 10, 20),
		Rect2(20, 0, 10, 20),
		Rect2(5, 0, 20, 20),
	]
	var merged: Array[Rect2] = TextKitSpanGeometry.merge_rects(rects)
	if merged.size() != 2:
		return Support.fail("unsorted bridge should keep 2 groups, got %d" % merged.size())
	if merged[0] != Rect2(0, 0, 25, 20) or merged[1] != Rect2(20, 0, 10, 20):
		return Support.fail("unsorted first-match order changed: %s" % str(merged))
	return Support.ok()


func test_merge_mixed_row_tolerance_uses_exact_fallback() -> Dictionary:
	var rects: Array[Rect2] = [Rect2(0, 0, 10, 20), Rect2(10, 1, 10, 20)]
	var merged: Array[Rect2] = TextKitSpanGeometry.merge_rects(rects)
	if merged.size() != 1 or merged[0] != Rect2(0, 0, 20, 20):
		return Support.fail("1px row tolerance should still merge: %s" % str(merged))
	return Support.ok()
