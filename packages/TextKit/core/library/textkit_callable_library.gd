## A library backed by a host callable.
##
## The provider receives [code](prefix, limit)[/code] and may return an [Array]
## of [String], [TextKitEntry], or entry dictionaries. Results are normalized,
## de-duplicated, and ranked by [TextKitFuzzy].
class_name TextKitCallableLibrary
extends TextKitLibrary

## Provider callback: provider(prefix, limit) -> Array of entries/strings/dicts.
var provider: Callable = Callable()
## Upper bound passed to [member provider] when a broad lookup needs one.
var lookup_limit: int = 1000


## Creates a library around [param p_provider].
func _init(p_provider: Callable = Callable()) -> void:
	provider = p_provider


## Returns ranked entries from the provider.
func suggest(prefix: String, limit: int) -> Array[TextKitEntry]:
	var entries: Array[TextKitEntry] = []
	if not provider.is_valid():
		return entries
	var result: Variant = provider.call(prefix, limit)
	for item: Variant in _result_items(result):
		var entry: TextKitEntry = _to_entry(item)
		if entry != null:
			entries.append(entry)
	return TextKitFuzzy.rank(entries, prefix, limit)


## Returns true when [param value] is present.
func has(value: String) -> bool:
	return lookup(value) != null


## Returns the exact entry for [param value], or null.
func lookup(value: String) -> TextKitEntry:
	for entry: TextKitEntry in suggest(value, lookup_limit):
		if entry.value == value:
			return entry
	return null


## Returns configuration errors.
func validate_config() -> Array[String]:
	var errors: Array[String] = []
	if not provider.is_valid():
		errors.append("provider callable is required")
	return errors


static func _result_items(result: Variant) -> Array:
	var items: Array = []
	if result is Array:
		return result
	if result is PackedStringArray:
		for item: String in result:
			items.append(item)
		return items
	if result is Dictionary:
		for key: Variant in result:
			var value: Variant = result[key]
			if value is Dictionary:
				var entry: Dictionary = value
				if not entry.has("value"):
					entry["value"] = String(key)
				items.append(entry)
			elif value is TextKitEntry:
				var typed: TextKitEntry = value
				if typed.value.is_empty():
					typed.value = String(key)
				items.append(typed)
			elif value is String or value is StringName:
				items.append({"value": String(key), "label": String(value)})
			else:
				items.append(String(key))
		return items
	return items


static func _to_entry(item: Variant) -> TextKitEntry:
	if item is TextKitEntry:
		return item
	if item is String:
		return TextKitEntry.new(String(item))
	if item is StringName:
		return TextKitEntry.new(String(item))
	if item is Dictionary:
		var source: Dictionary = item
		var entry: TextKitEntry = TextKitEntry.new()
		entry.value = String(source.get("value", ""))
		entry.label = String(source.get("label", ""))
		entry.description = String(source.get("description", ""))
		entry.category = StringName(source.get("category", &""))
		entry.icon_key = StringName(source.get("icon_key", &""))
		var metadata: Variant = source.get("metadata", null)
		if metadata is Dictionary:
			for metadata_key: Variant in metadata:
				entry.metadata[StringName(metadata_key)] = metadata[metadata_key]
		return entry
	return null
