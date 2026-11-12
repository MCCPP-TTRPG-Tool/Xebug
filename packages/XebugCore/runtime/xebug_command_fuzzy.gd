## Shared deterministic fuzzy ranking for command names.
##
## Used by both the command palette and the console suggestion controller so a
## query ranks identically everywhere. There is no command registry here: the
## caller supplies the command names it already owns.
class_name XebugCommandFuzzy
extends RefCounted

## Exact command match.
const SCORE_EXACT: int = 1000
## Case-insensitive prefix match.
const SCORE_PREFIX: int = 800
## Match at a word boundary.
const SCORE_WORD_PREFIX: int = 600
## Substring match.
const SCORE_SUBSTRING: int = 400
## Small edit-distance match.
const SCORE_EDIT_DISTANCE: int = 200
## Characters that begin a new word for word-boundary matching.
const WORD_SEPARATORS: String = " ._-/:\\@,"


## Returns [param commands] ranked for [param query].
##
## Ranking categories, best first: exact, prefix, word-boundary prefix,
## substring, and edit distance. Equal scores break by case-sensitive prefix,
## then lexicographic command name. An empty query returns a sorted copy. A
## positive [param limit] bounds the result.
static func rank(
	commands: Array[String],
	query: String,
	limit: int = 0
) -> Array[String]:
	var trimmed: String = query.strip_edges()
	var seen: Dictionary[String, bool] = {}
	if trimmed.is_empty():
		var all_commands: Array[String] = []
		for command: String in commands:
			if seen.has(command):
				continue
			seen[command] = true
			all_commands.append(command)
		all_commands.sort()
		if limit > 0 and all_commands.size() > limit:
			all_commands.resize(limit)
		return all_commands

	var records: Array[Dictionary] = []
	for index: int in range(commands.size()):
		var command: String = commands[index]
		if seen.has(command):
			continue
		seen[command] = true
		var score: int = score_command(command, trimmed)
		if score < 0:
			continue
		records.append({
			"command": command,
			"score": score,
			"exact_case": command.begins_with(trimmed),
			"index": index,
		})
	records.sort_custom(_compare_records)

	var matches: Array[String] = []
	for record: Dictionary in records:
		if limit > 0 and matches.size() >= limit:
			break
		matches.append(String(record.get("command", "")))
	return matches


## Returns the deterministic fuzzy score for [param command], or -1.
static func score_command(command: String, query: String) -> int:
	var trimmed: String = query.strip_edges()
	if trimmed.is_empty():
		return 0
	var lowered: String = command.to_lower()
	var lowered_query: String = trimmed.to_lower()
	if command == trimmed:
		return SCORE_EXACT
	if lowered.begins_with(lowered_query):
		return SCORE_PREFIX
	if _word_prefix_match(lowered, lowered_query):
		return SCORE_WORD_PREFIX
	var substring_index: int = lowered.find(lowered_query)
	if substring_index >= 0:
		return SCORE_SUBSTRING - mini(substring_index, 99)
	var max_distance: int = maxi(1, mini(3, lowered_query.length() / 3))
	var distance: int = _levenshtein(lowered, lowered_query)
	if distance <= max_distance:
		return SCORE_EDIT_DISTANCE - distance * 10
	return -1


## Sorts fuzzy records by score, case-sensitive prefix, and command name.
static func _compare_records(a: Dictionary, b: Dictionary) -> bool:
	var a_score: int = int(a.get("score", 0))
	var b_score: int = int(b.get("score", 0))
	if a_score != b_score:
		return a_score > b_score
	var a_case: bool = bool(a.get("exact_case", false))
	var b_case: bool = bool(b.get("exact_case", false))
	if a_case != b_case:
		return a_case
	var a_command: String = String(a.get("command", ""))
	var b_command: String = String(b.get("command", ""))
	if a_command != b_command:
		return a_command < b_command
	return int(a.get("index", 0)) < int(b.get("index", 0))


## Returns true when [param query] starts a word inside [param value].
static func _word_prefix_match(value: String, query: String) -> bool:
	if query.is_empty():
		return false
	for index: int in range(1, value.length()):
		if not WORD_SEPARATORS.contains(value.substr(index - 1, 1)):
			continue
		if value.substr(index).begins_with(query):
			return true
	return false


## Returns the Levenshtein distance between [param a] and [param b].
static func _levenshtein(a: String, b: String) -> int:
	var previous: PackedInt32Array = PackedInt32Array()
	for column: int in range(b.length() + 1):
		previous.append(column)
	for row: int in range(1, a.length() + 1):
		var current: PackedInt32Array = PackedInt32Array()
		current.append(row)
		for column: int in range(1, b.length() + 1):
			var cost: int = 0 if a.substr(row - 1, 1) == b.substr(column - 1, 1) else 1
			var insert_cost: int = current[column - 1] + 1
			var delete_cost: int = previous[column] + 1
			var replace_cost: int = previous[column - 1] + cost
			current.append(mini(insert_cost, mini(delete_cost, replace_cost)))
		previous = current
	return previous[b.length()]
