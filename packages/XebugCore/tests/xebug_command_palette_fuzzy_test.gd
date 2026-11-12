## Deterministic fuzzy ranking tests for the command palette.
##
## Uses only the palette's registry and pure scorer; no TextKit dependency.
extends Node


func test_fuzzy_score_categories_are_ordered() -> Dictionary:
	var exact: int = XebugCommandPalette.score_command("alpha", "alpha")
	var prefix: int = XebugCommandPalette.score_command("alphabet", "alpha")
	var word: int = XebugCommandPalette.score_command("x.alpha", "alpha")
	var substring: int = XebugCommandPalette.score_command("xalpha", "alpha")
	var distance: int = XebugCommandPalette.score_command("ac", "ab")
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


func test_fuzzy_tie_break_is_deterministic() -> Dictionary:
	var palette: XebugCommandPalette = XebugCommandPalette.new(null)
	var commands: Array[String] = ["abd", "abc", "xab"]
	palette.set("_commands", commands)
	var matches: Array[String] = palette.matching_commands("ab")
	palette.queue_free()
	if matches != ["abc", "abd", "xab"]:
		return {"ok": false, "message": "tie-break/ranking order was %s" % str(matches)}
	var repeated: Array[String] = commands.duplicate()
	repeated.sort()
	if repeated != ["abc", "abd", "xab"]:
		return {"ok": false, "message": "unexpected control order"}
	return {"ok": true, "message": "fuzzy tie-break is deterministic"}


func test_palette_ranks_registered_commands() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var palette: XebugCommandPalette = XebugCommandPalette.new(console)
	add_child(palette)
	var matches: Array[String] = palette.matching_commands("dbg")
	var all_matches: Array[String] = palette.matching_commands("")
	palette.queue_free()
	if matches.is_empty():
		return {"ok": false, "message": "no fuzzy matches for dbg"}
	if not matches[0].to_lower().begins_with("dbg"):
		return {"ok": false, "message": "prefix match was not ranked first: %s" % matches[0]}
	if all_matches.size() < 10:
		return {"ok": false, "message": "palette index is incomplete"}
	var seen: Dictionary[String, bool] = {}
	for command: String in all_matches:
		if seen.has(command):
			return {"ok": false, "message": "duplicate command in palette index: %s" % command}
		seen[command] = true
	return {"ok": true, "message": "palette fuzzy ranking uses the one command registry"}
