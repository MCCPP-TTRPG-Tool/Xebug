## Deterministic fuzzy ranking tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _entry(value: String, label: String = "") -> TextKitEntry:
	var entry: TextKitEntry = TextKitEntry.new()
	entry.value = value
	entry.label = label
	return entry


func _values(entries: Array[TextKitEntry]) -> Array[String]:
	var values: Array[String] = []
	for entry: TextKitEntry in entries:
		values.append(entry.value)
	return values


func test_ranking_categories() -> Dictionary:
	var entries: Array[TextKitEntry] = [
		_entry("no"),
		_entry("xmo"),
		_entry("alpha_mode"),
		_entry("mode"),
		_entry("mo"),
	]
	var ranked: Array[TextKitEntry] = TextKitFuzzy.rank(entries, "mo", 10)
	var values: Array[String] = _values(ranked)
	var expected: Array[String] = ["mo", "mode", "alpha_mode", "xmo", "no"]
	if values != expected:
		return Support.fail("unexpected order: %s" % str(values))
	return Support.ok()


func test_exact_case_breaks_ties() -> Dictionary:
	var ranked: Array[TextKitEntry] = TextKitFuzzy.rank(
		[_entry("Foo"), _entry("foo")],
		"foo",
		10
	)
	if ranked[0].value != "foo":
		return Support.fail("case-sensitive prefix match should win")
	return Support.ok()


func test_lexicographic_breaks_ties() -> Dictionary:
	var ranked: Array[TextKitEntry] = TextKitFuzzy.rank(
		[_entry("ac"), _entry("ab")],
		"a",
		10
	)
	if ranked[0].value != "ab" or ranked[1].value != "ac":
		return Support.fail("lexicographic tie-break failed")
	return Support.ok()


func test_empty_prefix_preserves_insertion_order() -> Dictionary:
	var ranked: Array[TextKitEntry] = TextKitFuzzy.rank(
		[_entry("z"), _entry("a"), _entry("m")],
		"",
		10
	)
	var values: Array[String] = _values(ranked)
	if values != ["z", "a", "m"]:
		return Support.fail("empty prefix should preserve insertion order")
	return Support.ok()


func test_dedupe_keeps_first_insertion() -> Dictionary:
	var first: TextKitEntry = _entry("mode")
	first.label = "first"
	var ranked: Array[TextKitEntry] = TextKitFuzzy.rank(
		[first, _entry("mode"), _entry("model")],
		"mo",
		10
	)
	if ranked.size() != 2 or ranked[0] != first:
		return Support.fail("duplicate values should not be repeated")
	return Support.ok()


func test_limit_is_applied_after_ranking() -> Dictionary:
	var ranked: Array[TextKitEntry] = TextKitFuzzy.rank(
		[_entry("model"), _entry("mode"), _entry("mo")],
		"mo",
		2
	)
	var values: Array[String] = _values(ranked)
	if values != ["mo", "mode"]:
		return Support.fail("limit should keep the top ranked entries: %s" % str(values))
	return Support.ok()


func test_word_boundary_match() -> Dictionary:
	var ranked: Array[TextKitEntry] = TextKitFuzzy.rank(
		[_entry("alpha_mode"), _entry("model")],
		"mode",
		10
	)
	if ranked[0].value != "model":
		return Support.fail("direct prefix should outrank a word-boundary match")
	return Support.ok()


func test_edit_distance_match() -> Dictionary:
	var ranked: Array[TextKitEntry] = TextKitFuzzy.rank(
		[_entry("mode"), _entry("xxxx")],
		"modf",
		10
	)
	if ranked.size() != 1 or ranked[0].value != "mode":
		return Support.fail("one-edit typo should still match")
	return Support.ok()


func test_score_categories_are_monotonic() -> Dictionary:
	var exact: int = TextKitFuzzy.score("mode", "", "mode")
	var prefix: int = TextKitFuzzy.score("model", "", "mode")
	var word: int = TextKitFuzzy.score("alpha_mode", "", "mode")
	var substring: int = TextKitFuzzy.score("xmode", "", "mode")
	var distance: int = TextKitFuzzy.score("modf", "", "mode")
	if not (exact > prefix and prefix > word and word > substring and substring > distance):
		return Support.fail("score categories are not monotonic")
	return Support.ok()
