## Compares two field values by token, with set or ordered semantics.
class_name TextKitCompare
extends RefCounted


## Compares [param left] and [param right] using [param tokenizer].
##
## Returns [code]same[/code], [code]missing[/code], [code]extra[/code],
## [code]conflicts[/code], and duplicate lists. Set semantics are the default;
## [param ordered] adds position conflicts for values present on both sides.
static func compare(
	left: String,
	right: String,
	tokenizer: TextKitTokenizer,
	ordered: bool = false
) -> Dictionary:
	var left_values: Array[String] = _values(tokenizer.tokenize(left, 0))
	var right_values: Array[String] = _values(tokenizer.tokenize(right, 0))
	var left_unique: Array[String] = _unique(left_values)
	var right_unique: Array[String] = _unique(right_values)
	var right_set: Dictionary[String, bool] = {}
	for value: String in right_unique:
		right_set[value] = true
	var left_set: Dictionary[String, bool] = {}
	for value: String in left_unique:
		left_set[value] = true

	var same: Array[String] = []
	var missing: Array[String] = []
	var extra: Array[String] = []
	for value: String in left_unique:
		if right_set.has(value):
			same.append(value)
		else:
			missing.append(value)
	for value: String in right_unique:
		if not left_set.has(value):
			extra.append(value)

	var conflicts: Array[Dictionary] = []
	if ordered:
		for left_index: int in range(left_values.size()):
			var value: String = left_values[left_index]
			var right_index: int = right_values.find(value)
			if right_index >= 0 and left_index != right_index:
				conflicts.append({
					"value": value,
					"left_index": left_index,
					"right_index": right_index,
				})

	return {
		"same": same,
		"missing": missing,
		"extra": extra,
		"conflicts": conflicts,
		"duplicates": {
			"left": _duplicates(left_values),
			"right": _duplicates(right_values),
		},
	}


static func _values(tokenization: TextKitTokenization) -> Array[String]:
	var values: Array[String] = []
	for token: TextKitToken in tokenization.tokens:
		var value: String = token.text
		if token.resolved != null:
			value = String(token.resolved)
		if not value.is_empty():
			values.append(value)
	return values


static func _unique(values: Array[String]) -> Array[String]:
	var result: Array[String] = []
	var seen: Dictionary[String, bool] = {}
	for value: String in values:
		if seen.has(value):
			continue
		seen[value] = true
		result.append(value)
	return result


static func _duplicates(values: Array[String]) -> Array[String]:
	var counts: Dictionary[String, int] = {}
	for value: String in values:
		counts[value] = int(counts.get(value, 0)) + 1
	var result: Array[String] = []
	for value: String in values:
		if int(counts.get(value, 0)) > 1 and not result.has(value):
			result.append(value)
	return result
