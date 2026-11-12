## Config-driven TextKit field factory for hosts and external authoring tools.
##
## The config can be built without referencing TextKit classes, which keeps host
## code parse-clean when TextKit is absent. Supported tokenizer ids: `path`,
## `csv`, `word`, and `json`.
class_name TextKitFieldFactory
extends RefCounted


## Creates a TextKit field from [param config], or null for invalid config.
static func create(config: Dictionary) -> Control:
	var tokenizer: TextKitTokenizer = _make_tokenizer(config)
	if tokenizer == null:
		return null
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.tokenizer = tokenizer
	descriptor.token_kinds = tokenizer.get_kinds()
	descriptor.field_id = StringName(str(config.get("field_id", "")))
	descriptor.history_key = StringName(str(config.get("history_key", "")))
	descriptor.block_on_error = bool(config.get("block_on_error", false))
	descriptor.sensitive = bool(config.get("sensitive", false))
	descriptor.max_tokens = int(config.get("max_tokens", 0))
	_apply_libraries(descriptor, config)
	_apply_validators(descriptor, config)
	var resolver: Variant = config.get("link_resolver", Callable())
	if resolver is Callable:
		descriptor.link_resolver = resolver
	var options: Dictionary = {
		"single_line": bool(config.get("single_line", true)),
	}
	var field: TextKitField = TextKitField.create(descriptor, options)
	if field == null:
		return null
	field.placeholder_text = String(config.get("placeholder_text", ""))
	if config.has("text"):
		field.text = String(config.get("text"))
	var history_store: Variant = config.get("history_store", null)
	if history_store is TextKitHistoryStore:
		field.set_history_store(history_store)
	field.set_history_enabled(bool(config.get("history_enabled", true)))
	return field


## Instance wrapper used by hosts that load this script dynamically.
func create_field(config: Dictionary) -> Control:
	return create(config)


static func _make_tokenizer(config: Dictionary) -> TextKitTokenizer:
	var tokenizer_id: String = String(config.get("tokenizer", "word"))
	if tokenizer_id == "path":
		return TextKitPathTokenizer.new(String(config.get("separator", ".")))
	if tokenizer_id == "csv":
		return TextKitCsvTokenizer.new(String(config.get("separator", ",")))
	if tokenizer_id == "word":
		return TextKitWordTokenizer.new()
	if tokenizer_id == "json":
		return TextKitJsonTokenizer.new()
	return null


static func _apply_libraries(descriptor: TextKitDescriptor, config: Dictionary) -> void:
	var libraries: Variant = config.get("libraries", {})
	if libraries is Dictionary:
		var source: Dictionary = libraries
		for key: Variant in source:
			var library: TextKitLibrary = _make_library(source[key], StringName(str(key)))
			if library != null:
				descriptor.libraries[StringName(String(key))] = library
	var bindings: Variant = config.get("library_bindings", [])
	if bindings is Array:
		var source_bindings: Array = bindings
		for item: Variant in source_bindings:
			if item is Dictionary:
				var binding: TextKitLibraryBinding = _make_binding(item)
				if binding != null:
					descriptor.library_bindings.append(binding)


static func _make_library(source: Variant, id: StringName) -> TextKitLibrary:
	if source is TextKitLibrary:
		var existing: TextKitLibrary = source
		if existing.id.is_empty():
			existing.id = id
		return existing
	if not (source is Array):
		return null
	var library: TextKitArrayLibrary = TextKitArrayLibrary.new()
	library.id = id
	var values: Array = source
	for item: Variant in values:
		if item is TextKitEntry:
			library.entries.append(item)
		elif typeof(item) == TYPE_STRING:
			var entry: TextKitEntry = TextKitEntry.new()
			entry.value = String(item)
			library.entries.append(entry)
		elif item is Dictionary:
			var source_entry: Dictionary = item
			var entry: TextKitEntry = TextKitEntry.new()
			entry.value = String(source_entry.get("value", ""))
			entry.label = String(source_entry.get("label", ""))
			entry.description = String(source_entry.get("description", ""))
			library.entries.append(entry)
	return library


static func _make_binding(config: Dictionary) -> TextKitLibraryBinding:
	var binding: TextKitLibraryBinding = TextKitLibraryBinding.new()
	binding.kind = StringName(str(config.get("kind", "")))
	binding.segment_index = int(config.get("segment_index", -1))
	binding.priority = int(config.get("priority", 0))
	var library_id: StringName = StringName(str(config.get("library_id", config.get("id", "binding"))))
	binding.library = _make_library(config.get("library", null), library_id)
	if binding.library == null:
		return null
	return binding


static func _apply_validators(descriptor: TextKitDescriptor, config: Dictionary) -> void:
	var validators: Variant = config.get("validators", [])
	if not (validators is Array):
		return
	var source: Array = validators
	for item: Variant in source:
		if item is TextKitValidator:
			descriptor.validators.append(item)
