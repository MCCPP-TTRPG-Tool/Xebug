## Xebug module exposing TextKit fields through `textkit.*` commands.
class_name XebugTextKitModule
extends XebugModule

## Field registry used by the debug API.
var registry: TextKitFieldRegistry = null
## History store used by the debug API.
var history: TextKitHistoryStore = null

var _api: TextKitDebugAPI = null


func _init() -> void:
	module_name = "TextKit"
	module_version = TextKitVersion.VERSION
	module_author = "Xebug"
	module_description = "TextKit field inspection, suggestions, validation, links, and stats."


func _register_commands() -> void:
	if registry == null:
		registry = TextKitFieldRegistry.new()
	_api = TextKitDebugAPI.new(registry, history)
	register_command("textkit.fields", Callable(self, "_cmd_fields"),
		"Lists registered TextKit fields.", "textkit.fields")
	register_command("textkit.tokens", Callable(self, "_cmd_tokens"),
		"Dumps tokens for a field.", "textkit.tokens [field]")
	register_command("textkit.diagnostics", Callable(self, "_cmd_diagnostics"),
		"Dumps diagnostics for a field.", "textkit.diagnostics [field]")
	register_command("textkit.suggest", Callable(self, "_cmd_suggest"),
		"Runs a library prefix query.", "textkit.suggest <library> <prefix> [limit]")
	register_command("textkit.links", Callable(self, "_cmd_links"),
		"Dumps links for a field.", "textkit.links [field]")
	register_command("textkit.stats", Callable(self, "_cmd_stats"),
		"Dumps token/diagnostic statistics.", "textkit.stats [field]")
	register_command("textkit.compare", Callable(self, "_cmd_compare"),
		"Compares two fields.", "textkit.compare <field_a> <field_b>")
	register_command("textkit.history", Callable(self, "_cmd_history"),
		"Prints history values (redacted by default).", "textkit.history <key> [--reveal]")
	register_command("textkit.validate", Callable(self, "_cmd_validate"),
		"Runs validation for a field.", "textkit.validate [field]")


func _cmd_fields(_args: PackedStringArray) -> Dictionary:
	return _api.fields()


func _cmd_tokens(args: PackedStringArray) -> Dictionary:
	return _api.tokens(_field_id(args))


func _cmd_diagnostics(args: PackedStringArray) -> Dictionary:
	return _api.diagnostics(_field_id(args))


func _cmd_suggest(args: PackedStringArray) -> Dictionary:
	if args.size() < 2:
		return _usage("textkit.suggest", "textkit.suggest <library> <prefix> [limit]")
	var limit: int = 20
	if args.size() >= 3:
		limit = int(args[2])
	return _api.suggest(StringName(args[0]), args[1], limit)


func _cmd_links(args: PackedStringArray) -> Dictionary:
	return _api.links(_field_id(args))


func _cmd_stats(args: PackedStringArray) -> Dictionary:
	return _api.stats(_field_id(args))


func _cmd_compare(args: PackedStringArray) -> Dictionary:
	if args.size() < 2:
		return _usage("textkit.compare", "textkit.compare <field_a> <field_b>")
	return _api.compare(StringName(args[0]), StringName(args[1]))


func _cmd_history(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _usage("textkit.history", "textkit.history <key> [--reveal]")
	var reveal: bool = args.has("--reveal")
	return _api.history(StringName(args[0]), reveal)


func _cmd_validate(args: PackedStringArray) -> Dictionary:
	return _api.validate(_field_id(args))


func _field_id(args: PackedStringArray) -> StringName:
	if not args.is_empty():
		return StringName(args[0])
	var ids: Array[StringName] = registry.list_ids()
	if ids.is_empty():
		return &""
	return ids[0]


func _usage(command: String, usage: String) -> Dictionary:
	return {
		"ok": false,
		"command": command,
		"message": "Usage: %s" % usage,
	}
