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
