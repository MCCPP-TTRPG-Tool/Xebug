## A library backed by static entries.
##
## The source may be an [Array] of [String], [TextKitEntry], or entry
## dictionaries, or a [Dictionary] whose keys are values and whose values are
## labels, entries, or entry dictionaries.
class_name TextKitArrayLibrary
extends TextKitLibrary

## Source entries in insertion order.
var entries: Array[TextKitEntry] = []


## Creates a library from [param source], or an empty library when null.
func _init(source: Variant = null) -> void:
	if source != null:
		set_source(source)


## Replaces entries from an array, packed string array, or dictionary.
func set_source(source: Variant) -> void:
	entries.clear()
	if source is Dictionary:
		set_dictionary(source)
	elif source is PackedStringArray:
		for item: String in source:
			append_item(item)
	elif source is Array:
		for item: Variant in source:
			append_item(item)


## Replaces entries from an array of strings, entries, or dictionaries.
func set_entries(source: Array) -> void:
	entries.clear()
	for item: Variant in source:
		append_item(item)


## Replaces entries from a dictionary keyed by value.
func set_dictionary(source: Dictionary) -> void:
	entries.clear()
	for key: Variant in source:
		var entry: TextKitEntry = _dictionary_entry(String(key), source[key])
		if entry != null:
			entries.append(entry)


## Appends one source item, converting it to a [TextKitEntry].
func append_item(item: Variant) -> void:
	var entry: TextKitEntry = _to_entry(item)
	if entry != null:
		entries.append(entry)


## Returns ranked entries for [param prefix].
func suggest(prefix: String, limit: int) -> Array[TextKitEntry]:
	return TextKitFuzzy.rank(entries, prefix, limit)


## Returns true when [param value] is present.
func has(value: String) -> bool:
	return lookup(value) != null


## Returns the exact entry for [param value], or null.
func lookup(value: String) -> TextKitEntry:
	for entry: TextKitEntry in entries:
		if entry != null and entry.value == value:
			return entry
	return null


## Returns configuration errors.
func validate_config() -> Array[String]:
	var errors: Array[String] = []
	for entry: TextKitEntry in entries:
		if entry == null:
			errors.append("array library contains a null entry")
			break
	return errors


static func _to_entry(item: Variant) -> TextKitEntry:
	if item is TextKitEntry:
		return item
	if item is String:
		return TextKitEntry.new(String(item))
	if item is StringName:
		return TextKitEntry.new(String(item))
	if item is Dictionary:
		return _dictionary_entry("", item)
	return null


static func _dictionary_entry(key: String, value: Variant) -> TextKitEntry:
	if value is TextKitEntry:
		var typed: TextKitEntry = value
		if typed.value.is_empty():
			typed.value = key
		return typed
	if value is Dictionary:
		var source: Dictionary = value
		var entry: TextKitEntry = TextKitEntry.new()
		entry.value = String(source.get("value", key))
		entry.label = String(source.get("label", ""))
		entry.description = String(source.get("description", ""))
		entry.category = StringName(source.get("category", &""))
		entry.icon_key = StringName(source.get("icon_key", &""))
		var metadata: Variant = source.get("metadata", null)
		if metadata is Dictionary:
			for metadata_key: Variant in metadata:
				entry.metadata[StringName(metadata_key)] = metadata[metadata_key]
		return entry
	if value is String:
		return TextKitEntry.new(key, String(value))
	if value is StringName:
		return TextKitEntry.new(key, String(value))
	if value == null:
		return TextKitEntry.new(key)
	return TextKitEntry.new(key, str(value))
