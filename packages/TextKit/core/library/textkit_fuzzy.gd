## Deterministic fuzzy ranking for suggestion entries.
##
## Ranking categories, best first: exact value, case-insensitive exact prefix,
## word-boundary prefix, substring, label match, and edit distance. Ties break
## by case-sensitive prefix, lexicographic value, then insertion order.
class_name TextKitFuzzy
extends RefCounted

## Characters that begin a new word for word-boundary matching.
const WORD_SEPARATORS: String = " _-./:\\@,"

const SCORE_EXACT: int = 1000
const SCORE_EXACT_INSENSITIVE: int = 900
const SCORE_PREFIX: int = 800
const SCORE_WORD_PREFIX: int = 700
const SCORE_SUBSTRING: int = 600
const SCORE_LABEL_EXACT: int = 550
const SCORE_LABEL_PREFIX: int = 500
const SCORE_LABEL_WORD_PREFIX: int = 450
const SCORE_LABEL_SUBSTRING: int = 400
const SCORE_EDIT_DISTANCE: int = 300
const SCORE_MRU_BOOST: int = 50


## Returns entries ranked for [param prefix].
##
## Results are de-duplicated by [member TextKitEntry.value] (case-sensitive,
## first occurrence wins). Empty prefixes preserve insertion order.
static func rank(
	entries: Array[TextKitEntry],
	prefix: String,
	limit: int = 0,
	recent: Array[String] = []
) -> Array[TextKitEntry]:
	var result: Array[TextKitEntry] = []
	var seen: Dictionary[String, bool] = {}
	if prefix.is_empty():
		for entry: TextKitEntry in entries:
			if entry == null or entry.value.is_empty() or seen.has(entry.value):
				continue
			seen[entry.value] = true
			result.append(entry)
			if limit > 0 and result.size() >= limit:
				break
		return result

	var lower_prefix: String = prefix.to_lower()
	var recent_set: Dictionary[String, bool] = {}
	for value: String in recent:
		recent_set[value] = true

	var records: Array[Dictionary] = []
	for index: int in range(entries.size()):
		var entry: TextKitEntry = entries[index]
		if entry == null or entry.value.is_empty() or seen.has(entry.value):
			continue
		seen[entry.value] = true
		var score: int = _score(entry.value, entry.label, lower_prefix, prefix)
		if score < 0:
			continue
		if recent_set.has(entry.value):
			score += SCORE_MRU_BOOST
		records.append({
			"entry": entry,
			"score": score,
			"exact_case": entry.value.begins_with(prefix),
			"value": entry.value,
			"index": index,
		})
	records.sort_custom(_compare_records)

	for record: Dictionary in records:
		if limit > 0 and result.size() >= limit:
			break
		result.append(record["entry"])
	return result


## Returns a deterministic score for one entry, or -1 when it does not match.
static func score(value: String, label: String, prefix: String) -> int:
	return _score(value, label, prefix.to_lower(), prefix)


static func _score(value: String, label: String, lower_prefix: String, prefix: String) -> int:
	var lower_value: String = value.to_lower()
	if value == prefix:
		return SCORE_EXACT
	if lower_value == lower_prefix:
		return SCORE_EXACT_INSENSITIVE
	if lower_value.begins_with(lower_prefix):
		return SCORE_PREFIX
	if _word_prefix_match(lower_value, lower_prefix):
		return SCORE_WORD_PREFIX
	var substring_index: int = lower_value.find(lower_prefix)
	if substring_index >= 0:
		return SCORE_SUBSTRING - mini(substring_index, 99)

	var lower_label: String = label.to_lower()
	if not lower_label.is_empty():
		if lower_label == lower_prefix:
			return SCORE_LABEL_EXACT
		if lower_label.begins_with(lower_prefix):
			return SCORE_LABEL_PREFIX
		if _word_prefix_match(lower_label, lower_prefix):
			return SCORE_LABEL_WORD_PREFIX
		var label_index: int = lower_label.find(lower_prefix)
		if label_index >= 0:
			return SCORE_LABEL_SUBSTRING - mini(label_index, 99)

	var max_distance: int = maxi(1, mini(3, lower_prefix.length() / 3))
	var distance: int = _levenshtein(lower_value, lower_prefix)
	if distance <= max_distance:
		return SCORE_EDIT_DISTANCE - distance * 10
	return -1


static func _compare_records(a: Dictionary, b: Dictionary) -> bool:
	var a_score: int = int(a.get("score", 0))
	var b_score: int = int(b.get("score", 0))
	if a_score != b_score:
		return a_score > b_score
	var a_case: bool = bool(a.get("exact_case", false))
	var b_case: bool = bool(b.get("exact_case", false))
	if a_case != b_case:
		return a_case
	var a_value: String = String(a.get("value", ""))
	var b_value: String = String(b.get("value", ""))
	if a_value != b_value:
		return a_value < b_value
	return int(a.get("index", 0)) < int(b.get("index", 0))


static func _word_prefix_match(value: String, prefix: String) -> bool:
	if prefix.is_empty():
		return false
	for index: int in range(1, value.length()):
		if not WORD_SEPARATORS.contains(value.substr(index - 1, 1)):
			continue
		if value.substr(index).begins_with(prefix):
			return true
	return false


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
