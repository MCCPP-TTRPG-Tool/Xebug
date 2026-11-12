## Deterministic fuzzy ranking tests for the shared command helper.
##
## The palette and the console suggestion controller both use this helper, so
## the tests exercise the one ranking implementation without TextKit.
extends Node


func test_fuzzy_score_categories_are_ordered() -> Dictionary:
	var exact: int = XebugCommandFuzzy.score_command("alpha", "alpha")
	var prefix: int = XebugCommandFuzzy.score_command("alphabet", "alpha")
	var word: int = XebugCommandFuzzy.score_command("x.alpha", "alpha")
	var substring: int = XebugCommandFuzzy.score_command("xalpha", "alpha")
	var distance: int = XebugCommandFuzzy.score_command("ac", "ab")
	if exact <= prefix:
		return {"ok": false, "message": "exact should outrank prefix"}
	if prefix <= word:
		return {"ok": false, "message": "prefix should outrank word-boundary"}
	if word <= substring:
		return {"ok": false, "message": "word-boundary should outrank substring"}
	if substring <= distance:
		return {"ok": false, "message": "substring should outrank edit distance"}
	if distance < 0:
		return {"ok": false, "message": "edit-distance candidate should match"}
	return {"ok": true, "message": "fuzzy score category order ok"}


func test_fuzzy_rank_is_deterministic() -> Dictionary:
	var commands: Array[String] = ["abd", "abc", "xab"]
	var matches: Array[String] = XebugCommandFuzzy.rank(commands, "ab")
	if matches != ["abc", "abd", "xab"]:
		return {"ok": false, "message": "rank order was %s" % str(matches)}
	var empty: Array[String] = XebugCommandFuzzy.rank(commands, "")
	if empty != ["abc", "abd", "xab"]:
		return {"ok": false, "message": "empty query was not sorted: %s" % str(empty)}
	var limited: Array[String] = XebugCommandFuzzy.rank(commands, "", 2)
	if limited != ["abc", "abd"]:
		return {"ok": false, "message": "limit was not applied: %s" % str(limited)}
	return {"ok": true, "message": "fuzzy rank is deterministic"}


func test_fuzzy_rank_has_no_duplicates() -> Dictionary:
	var commands: Array[String] = ["help", "help", "inspect"]
	var matches: Array[String] = XebugCommandFuzzy.rank(commands, "he")
	if matches != ["help"]:
		return {"ok": false, "message": "duplicate commands were not collapsed: %s" % str(matches)}
	return {"ok": true, "message": "fuzzy rank has no duplicates"}


func test_palette_uses_shared_ranker() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var palette: XebugCommandPalette = XebugCommandPalette.new(console)
	add_child(palette)
	palette.refresh_commands()
	var queries: Array[String] = ["", "he", "dbg", "zzz"]
	for query: String in queries:
		var expected: Array[String] = XebugCommandFuzzy.rank(console.get_registered_commands(), query)
		var actual: Array[String] = palette.matching_commands(query)
		if actual != expected:
			palette.queue_free()
			return {"ok": false, "message": "palette diverged from shared ranker for '%s'" % query}
	palette.queue_free()
	return {"ok": true, "message": "palette delegates to the shared fuzzy ranker"}
