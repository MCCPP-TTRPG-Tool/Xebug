## Span geometry tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func test_span_length_and_validity() -> Dictionary:
	var span: TextKitSpan = TextKitSpan.new(2, 5)
	if span.length() != 3:
		return Support.fail("expected length 3, got %d" % span.length())
	if not span.is_valid():
		return Support.fail("span should be valid")
	if span.is_empty():
		return Support.fail("span should not be empty")
	return Support.ok()


func test_span_contains_and_overlaps() -> Dictionary:
	var span: TextKitSpan = TextKitSpan.new(2, 5)
	if not span.contains(2):
		return Support.fail("span should contain start")
	if span.contains(5):
		return Support.fail("span is half-open; end should not be contained")
	var overlap: TextKitSpan = TextKitSpan.new(4, 7)
	if not span.overlaps(overlap):
		return Support.fail("spans should overlap")
	var adjacent: TextKitSpan = TextKitSpan.new(5, 7)
	if span.overlaps(adjacent):
		return Support.fail("adjacent spans should not overlap")
	return Support.ok()


func test_span_slice_and_clamp() -> Dictionary:
	var span: TextKitSpan = TextKitSpan.new(1, 99)
	if span.slice("abcd") != "bcd":
		return Support.fail("slice should clamp to text length")
	var empty: TextKitSpan = TextKitSpan.new(3, 3)
	if not empty.is_empty():
		return Support.fail("zero-length span should be empty")
	if not empty.slice("abcd").is_empty():
		return Support.fail("empty span should slice to empty string")
	var invalid: TextKitSpan = TextKitSpan.new(4, 2)
	if invalid.is_valid():
		return Support.fail("inverted span should be invalid")
	return Support.ok()


func test_span_duplicate_is_independent() -> Dictionary:
	var span: TextKitSpan = TextKitSpan.new(1, 2)
	var copy: TextKitSpan = span.duplicate_span()
	copy.end = 3
	if span.end != 2:
		return Support.fail("duplicate should not mutate the original")
	return Support.ok()
