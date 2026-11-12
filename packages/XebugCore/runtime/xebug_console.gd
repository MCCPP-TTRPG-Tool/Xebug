## Xebug runtime command registry and dispatcher singleton.
##
## [XebugConsole] is the runtime singleton exposed by the Xebug package.
## It provides:
## - Command registration with help/usage/provider metadata
## - String command dispatch with normalized result payloads
## - Built-in introspection commands ([code]help[/code], [code]commands[/code], [code]inspect[/code])
## - Provider registration hooks for feature-specific command modules
class_name XebugConsole
extends Node

## Emitted when a command is added or replaced.
## [param command_name] Normalized command key.
signal command_registered(command_name: String)
## Emitted when a command is removed.
## [param command_name] Normalized command key.
signal command_unregistered(command_name: String)
## Emitted after command execution.
## [param command_name] Executed command key.
## [param success] True if result returned [code]ok=true[/code].
signal command_executed(command_name: String, success: bool)
## Emitted when a module is registered via [method register_module].
signal module_registered(module_name: String)
## Emitted when a module is unregistered via [method unregister_module].
signal module_unregistered(module_name: String)

## Default provider label for built-in console commands.
const PROVIDER_CONSOLE: String = "XebugConsole"
## Input action used to toggle the in-game command interface.
const ACTION_TOGGLE_CONSOLE: StringName = &"DEBUG_CONSOLE"
## Maximum number of output lines retained in the in-game console output.
var _max_output_lines: int = 80
## Maximum number of command history items retained.
var _max_history_items: int = 64
## Console overlay CanvasLayer layer value.
var _console_layer_value: int = 300
## Maximum length of a single output line before truncation.
const MAX_LINE_LENGTH: int = 4096
## Path for persisted command history.
const HISTORY_FILE: String = "user://xebug_history.json"
## Token that must be included to confirm execution of destructive commands.
const CONFIRM_FLAG: String = "--confirm"

## Sets the maximum number of output lines retained.
func set_max_output_lines(value: int) -> void:
	_max_output_lines = maxi(value, 1)

## Returns the current output line limit.
func get_max_output_lines() -> int:
	return _max_output_lines

## Sets the maximum number of command history items retained.
func set_max_history_items(value: int) -> void:
	_max_history_items = maxi(value, 1)

## Returns the current command history item limit.
func get_max_history_items() -> int:
	return _max_history_items

## Sets the CanvasLayer layer value for the console overlay.
## Default is 300. Games using high layer values for HUD may need to raise this.
func set_console_layer(value: int) -> void:
	_console_layer_value = value
	if _console_layer != null:
		_console_layer.layer = _console_layer_value

## Returns the current console overlay layer value.
func get_console_layer() -> int:
	return _console_layer_value

## Applies a custom [Theme] to the console panel and all its children.
func set_console_theme(theme: Theme) -> void:
	if _console_panel != null:
		_console_panel.theme = theme

## Overrides the console panel background color.
func set_panel_color(color: Color) -> void:
	if _console_panel != null:
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = color
		_console_panel.add_theme_stylebox_override("panel", style)

## Overrides the output label font.
func set_output_font(font: Font) -> void:
	if _output_label != null:
		_output_label.add_theme_font_override("normal_font", font)

## Console panel top anchor (gap from screen top).
const CONSOLE_PANEL_ANCHOR_TOP: float = 0.04
## Console panel bottom anchor when fully open (40% screen height from 4% top).
const CONSOLE_PANEL_ANCHOR_BOTTOM_FULL: float = 0.44
## Console panel bottom anchor when minimized (title bar only, 5% screen height).
const CONSOLE_PANEL_ANCHOR_BOTTOM_MINI: float = 0.09

## Command registry map: command -> { handler, help, usage, provider }.
var _commands: Dictionary[String, Dictionary] = {}
## In-game console UI root layer.
var _console_layer: CanvasLayer = null
## In-game console panel.
var _console_panel: PanelContainer = null
## In-game output widget.
var _output_label: RichTextLabel = null
## In-game command input widget.
var _input_line: TextEdit = null
## Live command hint/helper label.
var _hint_label: RichTextLabel = null
## Current visibility state of the in-game interface.
var _console_open: bool = false
## Rolling output line buffer.
var _output_lines: PackedStringArray = PackedStringArray()
## Command history for quick re-run.
var _command_history: PackedStringArray = PackedStringArray()
## History cursor index (-1 means no active selection).
var _history_index: int = -1
## Whether the console panel is minimized (body hidden, title strip visible).
var _console_minimized: bool = false
## Whether game inputs may pass through while the console is open and not minimized.
var _input_passthrough_enabled: bool = false
## Fullscreen control that absorbs mouse events when passthrough is disabled.
var _input_blocker: Control = null
## Content body container below the title row (hidden when minimized).
var _content_container: VBoxContainer = null
## Passthrough state toggle button in the console title bar.
var _passthrough_button: Button = null
## Mouse mode captured before the console opened (restored on close/minimize).
var _saved_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
## Search overlay bar containing the search input.
var _search_bar: HBoxContainer = null
## Search input LineEdit for the Ctrl+F overlay.
var _search_input: LineEdit = null
## Active search/filter pattern. Empty string means no filtering.
var _search_pattern: String = ""
## Whether the search overlay bar is visible.
var _search_open: bool = false
## Title bar icon label.
var _title_icon: Label = null
## Resize handle at the bottom edge of the panel.
var _resize_handle: Control = null
## Whether the panel is being dragged by the title bar.
var _is_dragging: bool = false
## Mouse position when drag started (screen coordinates).
var _drag_start_mouse: Vector2 = Vector2.ZERO
## Panel offset_left when drag started.
var _drag_start_left: float = 0.0
## Panel offset_top when drag started.
var _drag_start_top: float = 0.0
## Whether the input TextEdit is in multi-line mode (expanded).
var _multi_line_input: bool = false
## Single-line height for the input TextEdit.
const INPUT_LINE_HEIGHT_SINGLE: int = 30
## Multi-line expanded height for the input TextEdit.
const INPUT_LINE_HEIGHT_MULTI: int = 120
## Whether the panel is being resized via the resize handle.
var _is_resizing: bool = false
## Mouse position when resize started.
var _resize_start_mouse: Vector2 = Vector2.ZERO
## Panel offset_bottom when resize started.
var _resize_start_bottom: float = 0.0

static var _instance_ref: Node = null
static var _instantiation_in_progress: bool = false
## Registered modules by name.
var _modules: Dictionary = {}
## Whether the modules directory has been scanned.
var _modules_scanned: bool = false
## Live optional providers discovered from addon manifests.
var _providers: Array[Object] = []
## Whether addon provider manifests have been scanned.
var _providers_scanned: bool = false
## Runtime side of the editor debug bridge.
var _remote_channel: XebugRemoteChannel = null
## Optional TextKit bridge (present only with TextKit).
var _textkit_bridge: Object = null
## Optional dynamic console suggestion controller (present only with TextKit).
var _suggestion_controller: Object = null

## Command aliases mapping alias_name → command_name.
var _aliases: Dictionary = {}
## Command permissions mapping command_name → permission_level ("safe", "risky", "destructive").
var _permissions: Dictionary = {}


## Returns the current singleton instance, lazily creating it on the scene-tree root.
##
## [return] The singleton Node instance, or [code]null[/code] if unavailable.
static func instance() -> Node:
	var live_instance: Node = peek_instance()
	if live_instance != null:
		return live_instance

	if _instantiation_in_progress:
		return null

	var scene_tree: SceneTree = Engine.get_main_loop() as SceneTree
	if scene_tree == null or scene_tree.root == null:
		return null

	_instantiation_in_progress = true
	var new_instance: Node = XebugConsole.new()
	new_instance.name = "XebugConsole"
	_instance_ref = new_instance
	scene_tree.root.add_child(new_instance)
	if _instantiation_in_progress:
		_instantiation_in_progress = false
	return peek_instance()


static func peek_instance() -> Node:
	if _instance_ref != null and is_instance_valid(_instance_ref):
		return _instance_ref
	_instance_ref = null
	return null


## Registers this singleton and default commands.
func _ready() -> void:
	_instance_ref = self
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_builtin_commands()
	_scan_modules()
	_scan_providers()
	_load_history()
	_load_textkit_bridge()
	_remote_channel = XebugRemoteChannel.new(self)
	if not Engine.is_editor_hint():
		set_process_input(true)
		set_process_unhandled_input(true)
		_build_in_game_console_ui()
		_load_suggestion_controller()
	_instantiation_in_progress = false


func _exit_tree() -> void:
	_save_history()
	_unload_suggestion_controller()
	_unload_textkit_bridge()
	for provider: Object in _providers:
		if provider.has_method("shutdown"):
			provider.call("shutdown")
	_providers.clear()
	if _remote_channel != null:
		_remote_channel.shutdown()
		_remote_channel = null
	if _instance_ref == self:
		_instance_ref = null
	_instantiation_in_progress = false


## Returns the editor-bridge channel, or null.
func get_remote_channel() -> XebugRemoteChannel:
	return _remote_channel


## Returns the optional TextKit bridge, or null when TextKit is absent.
func get_textkit_bridge() -> Object:
	return _textkit_bridge


## Returns the optional console suggestion controller, or null when absent.
##
## The controller is loaded dynamically only when TextKit is present. Without
## it the console keeps its own Tab autocomplete and hint label.
func get_suggestion_controller() -> Object:
	return _suggestion_controller


## Loads the TextKit-backed suggestion controller for the console input.
func _load_suggestion_controller() -> void:
	if _suggestion_controller != null or _input_line == null or not _textkit_present():
		return
	var controller_path: String = _find_suggestion_controller_path()
	if controller_path.is_empty():
		return
	var script: GDScript = load(controller_path) as GDScript
	if script == null:
		return
	var controller: Object = script.new()
	if controller == null or not controller.has_method("attach"):
		return
	if bool(controller.call("attach", _input_line, self)):
		_suggestion_controller = controller


## Unloads the suggestion controller and detaches it from the input.
func _unload_suggestion_controller() -> void:
	if _suggestion_controller != null and _suggestion_controller.has_method("detach"):
		_suggestion_controller.call("detach")
	_suggestion_controller = null


## Closes any open suggestion popup.
func _close_suggestions() -> void:
	if _suggestion_controller != null and _suggestion_controller.has_method("close_popup"):
		_suggestion_controller.call("close_popup")


## Loads the TextKit bridge only when TextKit classes are present.
func _load_textkit_bridge() -> void:
	if _textkit_bridge != null or not _textkit_present():
		return
	var bridge_path: String = _find_textkit_bridge_path()
	if bridge_path.is_empty():
		return
	var script: GDScript = load(bridge_path) as GDScript
	if script == null:
		return
	var bridge: Object = script.new()
	if bridge == null or not bridge.has_method("register"):
		return
	if bool(bridge.call("register", self)):
		_textkit_bridge = bridge


## Unloads the TextKit bridge when present.
func _unload_textkit_bridge() -> void:
	if _textkit_bridge != null and _textkit_bridge.has_method("unregister"):
		_textkit_bridge.call("unregister")
	_textkit_bridge = null


## Returns true when TextKit classes are registered in this project.
func _textkit_present() -> bool:
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if String(entry.get("class", "")) == "TextKitField":
			return true
	return false


## Finds the bridge next to the assembled addon or the core package layout.
func _find_textkit_bridge_path() -> String:
	var script_path: String = get_script().resource_path
	if script_path.is_empty():
		return ""
	var base: String = script_path.get_base_dir()
	var candidates: Array[String] = [
		base.path_join("bridges/xebug_textkit_bridge.gd"),
		base.get_base_dir().path_join("bridges/xebug_textkit_bridge.gd"),
	]
	for candidate: String in candidates:
		if ResourceLoader.exists(candidate):
			return candidate
	return ""


## Finds the suggestion controller next to the assembled addon or core package.
func _find_suggestion_controller_path() -> String:
	var script_path: String = get_script().resource_path
	if script_path.is_empty():
		return ""
	var base: String = script_path.get_base_dir()
	var candidates: Array[String] = [
		base.path_join("bridges/xebug_textkit_suggestion_controller.gd"),
		base.get_base_dir().path_join("bridges/xebug_textkit_suggestion_controller.gd"),
	]
	for candidate: String in candidates:
		if ResourceLoader.exists(candidate):
			return candidate
	return ""


## Registers (or replaces) a command handler.
##
## [param command_name] Command key (normalized to lowercase).
## [param handler] Callable that accepts [code]PackedStringArray args[/code].
## [param help_text] Human-readable command description.
## [param usage_text] Usage text shown in docs/help output.
## [param provider_name] Provider name label for command metadata.
## [return] True when command registration succeeds.
func register_command(command_name: String, handler: Callable, help_text: String = "", usage_text: String = "", provider_name: String = "") -> bool:
	var normalized_name: String = command_name.strip_edges().to_lower()
	if normalized_name.is_empty():
		push_error("XebugConsole: command name cannot be empty")
		return false
	if not handler.is_valid():
		push_error("XebugConsole: handler for '%s' is invalid" % normalized_name)
		return false

	var resolved_provider: String = provider_name.strip_edges()
	if resolved_provider.is_empty():
		resolved_provider = PROVIDER_CONSOLE

	_commands[normalized_name] = {
		"handler": handler,
		"help": help_text,
		"usage": usage_text,
		"provider": resolved_provider
	}
	command_registered.emit(normalized_name)
	return true


## Unregisters a command by name.
##
## [param command_name] Command key.
## [return] True when command existed and was removed.
func unregister_command(command_name: String) -> bool:
	var normalized_name: String = command_name.strip_edges().to_lower()
	if not _commands.has(normalized_name):
		return false
	_commands.erase(normalized_name)
	command_unregistered.emit(normalized_name)
	return true


## Checks if a command is registered.
##
## [param command_name] Command key.
## [return] True if command exists.
func has_command(command_name: String) -> bool:
	return _commands.has(command_name.strip_edges().to_lower())


## Registers a command alias.
## [param alias_name] Short-form name (e.g. "ls").
## [param target_command] Full command name (e.g. "commands").
func register_alias(alias_name: String, target_command: String) -> void:
	var normalized_alias: String = alias_name.strip_edges().to_lower()
	var normalized_target: String = target_command.strip_edges().to_lower()
	if normalized_alias.is_empty() or normalized_target.is_empty():
		return
	_aliases[normalized_alias] = normalized_target


## Removes a command alias.
func unregister_alias(alias_name: String) -> void:
	_aliases.erase(alias_name.strip_edges().to_lower())


## Returns all registered aliases.
func get_aliases() -> Dictionary:
	return _aliases.duplicate()


## Sets the permission level for a command.
## [param level] One of "safe", "risky", or "destructive".
func set_command_permission(command_name: String, level: String) -> void:
	_permissions[command_name.strip_edges().to_lower()] = level.to_lower()


## Returns the permission level for a command (defaults to "safe").
func get_command_permission(command_name: String) -> String:
	var key: String = command_name.strip_edges().to_lower()
	if _permissions.has(key):
		return _permissions[key]
	return "safe"


## Returns all registered command names.
## [return] Array of normalized command keys.
func get_registered_commands() -> Array[String]:
	return _commands.keys()


## Returns metadata for a registered command.
##
## [param command_name] Command key.
## [return] Dictionary containing command/help/usage/provider, or empty if not found.
func get_command_metadata(command_name: String) -> Dictionary:
	var normalized_name: String = command_name.strip_edges().to_lower()
	if not _commands.has(normalized_name):
		return {}
	var entry: Dictionary = _commands[normalized_name]
	return {
		"command": normalized_name,
		"help": String(entry.get("help", "")),
		"usage": String(entry.get("usage", "")),
		"provider": String(entry.get("provider", ""))
	}


## Registers a module node with the console registry.
## Called automatically by the module during initialization.
## Uses duck typing — the node must provide [code]module_name[/code]
## and [code]get_module_info()[/code].
## [param module_node] The module instance.
## [return] True if the module was registered successfully.
func register_module(module_node: Node) -> bool:
	if not is_instance_valid(module_node):
		push_warning("XebugConsole: cannot register invalid module node")
		return false
	var mod_name: String = module_node.get("module_name") as String
	if mod_name.is_empty():
		push_warning("XebugConsole: module node has no module_name, skipping registration")
		return false
	_modules[mod_name] = module_node
	module_registered.emit(mod_name)
	return true


## Unregisters a module from the console registry.
## Called automatically by the module during teardown.
## [param module_name] Name of the module to remove.
## [return] True if the module was found and removed.
func unregister_module(module_name: String) -> bool:
	if not _modules.has(module_name):
		return false
	_modules.erase(module_name)
	module_unregistered.emit(module_name)
	return true


## Returns a module node by name, or [code]null[/code].
func get_module(module_name: String) -> Node:
	return _modules.get(module_name, null)


## Returns the names of all registered modules.
func get_modules() -> Array[String]:
	return _modules.keys()


## Checks if a module is registered.
func has_module(module_name: String) -> bool:
	return _modules.has(module_name)


## Returns structured metadata for a registered module (via duck-typed [code]get_module_info()[/code]).
func get_module_info(module_name: String) -> Dictionary:
	var mod: Node = get_module(module_name)
	if mod == null or not mod.has_method("get_module_info"):
		return {}
	return mod.call("get_module_info")


## Returns structured metadata for all registered modules.
func get_all_module_info() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for mod: Node in _modules.values():
		if mod.has_method("get_module_info"):
			result.append(mod.call("get_module_info"))
	return result


## Scans the modules directory and instantiates any compatible module scripts found.
## Only runs once.  Safe to call multiple times.
## Module scripts must provide [code]module_name[/code] and
## [code]register_command()[/code] to be recognized.
func _scan_modules() -> void:
	if _modules_scanned:
		return
	_modules_scanned = true

	var modules_path: String = get_script().resource_path.get_base_dir().path_join("modules")
	var dir: DirAccess = DirAccess.open(modules_path)
	if dir == null:
		return

	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if not file_name.begins_with(".") and file_name.ends_with(".gd"):
			var full_path: String = modules_path.path_join(file_name)
			var script: GDScript = load(full_path) as GDScript
			if script != null and script.can_instantiate():
				var instance: Object = script.new()
				if instance != null and instance is Node and instance.has_method("register_command") and instance.get("module_name") != null:
					var module_node: Node = instance as Node
					var mod_name: String = module_node.get("module_name") as String
					if not mod_name.is_empty():
						module_node.name = "XebugModule_%s" % mod_name
						add_child(module_node)
		file_name = dir.get_next()
	dir.list_dir_end()


## Scans addon roots for `xebug_provider.tres` manifests and activates them.
## Only runs once.  Providers must expose `is_available()` and `register(console)`.
func _scan_providers() -> void:
	if _providers_scanned:
		return
	_providers_scanned = true

	var addons_root: String = "res://addons"
	var dir: DirAccess = DirAccess.open(addons_root)
	if dir == null:
		return

	var found: Array[Dictionary] = []
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if dir.current_is_dir() and not entry.begins_with("."):
			var manifest_path: String = addons_root.path_join(entry).path_join("xebug_provider.tres")
			if ResourceLoader.exists(manifest_path):
				var manifest: XebugProviderManifest = load(manifest_path) as XebugProviderManifest
				if manifest != null and manifest.provider_script != null:
					found.append({"manifest": manifest, "path": manifest_path})
		entry = dir.get_next()
	dir.list_dir_end()

	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left: XebugProviderManifest = a["manifest"] as XebugProviderManifest
		var right: XebugProviderManifest = b["manifest"] as XebugProviderManifest
		return left.priority < right.priority
	)
	for item: Dictionary in found:
		_activate_provider(item["manifest"] as XebugProviderManifest)


func _activate_provider(manifest: XebugProviderManifest) -> void:
	var provider: Object = manifest.provider_script.new()
	if provider == null:
		return
	if not provider.has_method("is_available") or not provider.has_method("register"):
		push_warning("Xebug: provider %s is missing is_available()/register()." % String(manifest.provider_id))
		return
	if not bool(provider.call("is_available")):
		return
	if provider.get("provider_id") == null:
		provider.set("provider_id", manifest.provider_id)
	provider.call("register", self)
	_providers.append(provider)
	if provider is Node:
		var provider_node: Node = provider as Node
		provider_node.name = "XebugProvider_%s" % String(manifest.provider_id)
		add_child(provider_node)


## Returns a live optional provider by id, or null.
func get_provider(provider_id: String) -> Object:
	for provider: Object in _providers:
		var live_id: Variant = provider.get("provider_id")
		if live_id != null and String(live_id) == provider_id:
			return provider
	return null


## Returns all live optional providers.
func get_providers() -> Array[Object]:
	return _providers


## Parses a command line into tokens, respecting double-quoted strings as single tokens.
## Unclosed quotes are treated as literal characters.
static func _parse_command_line(input: String) -> PackedStringArray:
	var tokens: PackedStringArray = PackedStringArray()
	var current: String = ""
	var in_quote: bool = false
	var i: int = 0
	var len: int = input.length()

	while i < len:
		var ch: String = input[i]
		if ch == '"':
			in_quote = not in_quote
		elif (ch == ' ' or ch == '\n' or ch == '\r') and not in_quote:
			if not current.is_empty():
				tokens.append(current)
				current = ""
		else:
			current += ch
		i += 1

	if not current.is_empty():
		tokens.append(current)

	return tokens


## Escapes BBCode special characters to prevent injection in the output label.
static func _bbcode_escape(text: String) -> String:
	return text.replace("[", "[lb]").replace("]", "[rb]")


## Parses and executes a command line.
##
## The parser splits input by spaces where first token is command and remaining
## tokens are passed to the handler as [code]PackedStringArray args[/code].
## Double-quoted strings are treated as single tokens regardless of internal spaces.
##
## [param command_line] Raw command line text.
## [return] Normalized result dictionary with [code]ok[/code]/[code]command[/code]/[code]message[/code].
func execute_command(command_line: String) -> Dictionary:
	var normalized: String = command_line.strip_edges()
	if normalized.is_empty():
		return _error_result("", "Empty command")

	var parts: PackedStringArray = _parse_command_line(normalized)
	if parts.is_empty():
		return _error_result("", "Empty command")

	var command_name: String = parts[0].to_lower()

	# Resolve alias to actual command name.
	if _aliases.has(command_name):
		command_name = _aliases[command_name]

	if not _commands.has(command_name):
		return _error_result(command_name, "Unknown command '%s'. Use 'help' to list commands." % command_name)

	var args: PackedStringArray = PackedStringArray()
	if parts.size() > 1:
		for i in range(1, parts.size()):
			args.append(parts[i])

	var entry: Dictionary = _commands[command_name]

	# Enforce destructive command confirmation.
	var permission: String = _permissions.get(command_name, "safe")
	if permission == "destructive":
		var has_confirm: bool = false
		var stripped_args: PackedStringArray = PackedStringArray()
		for arg: String in args:
			if arg == CONFIRM_FLAG:
				has_confirm = true
			else:
				stripped_args.append(arg)
		if not has_confirm:
			return _error_result(command_name, "Command '%s' is destructive. Add '%s' to confirm execution." % [command_name, CONFIRM_FLAG])
		args = stripped_args

	var handler: Callable = entry.get("handler", Callable())
	if not handler.is_valid():
		return _error_result(command_name, "Invalid handler for command '%s'." % command_name)

	var result: Variant = handler.call(args)
	var wrapped: Dictionary = _normalize_command_result(command_name, result)
	command_executed.emit(command_name, bool(wrapped.get("ok", false)))
	return wrapped


## Handles runtime input for toggling and interacting with the in-game console UI.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed(ACTION_TOGGLE_CONSOLE, false):
		_toggle_console()
		if get_viewport() != null:
			get_viewport().set_input_as_handled()
		return

	if not _console_open:
		return

	if not _console_minimized and _suggestion_controller != null:
		if _suggestion_controller.has_method("handle_key"):
			if bool(_suggestion_controller.call("handle_key", event)):
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
				return

	if event is InputEventKey:
		var key_event: InputEventKey = event
		if not key_event.pressed or key_event.echo:
			return
		match key_event.keycode:
			KEY_TAB:
				if not _console_minimized:
					_apply_autocomplete()
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
				return
			KEY_ESCAPE:
				if _console_minimized:
					_set_console_open(false)
				else:
					_set_console_minimized(true)
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
				return
			KEY_UP:
				if not _console_minimized:
					_recall_history(-1)
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
				return
			KEY_DOWN:
				if not _console_minimized:
					_recall_history(1)
				if get_viewport() != null:
					get_viewport().set_input_as_handled()
				return

		# Modifier-key shortcuts.
		if key_event.keycode == KEY_F and key_event.ctrl_pressed:
			if not _console_minimized:
				_set_search_visible(not _search_open)
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return


## Returns [code]true[/code] when the console is actively open, not minimized, and input
## blocking is enabled. Use this in game systems that poll [code]Input[/code] directly
## (e.g. [method _physics_process]-based movement) to skip processing while the console
## has focus, since those bypasses [method _unhandled_input] swallowing.
func is_console_active() -> bool:
	return _console_open and not _console_minimized and not _input_passthrough_enabled


## Absorbs all unhandled input while the console is open and blocking is active.
## Runs AFTER GUI input, so [LineEdit] typing is unaffected while game
## [method Node._unhandled_input] handlers are blocked.
## Note: does not block [code]Input.is_action_pressed()[/code] polling;
## mouse camera look is handled separately via mouse mode.
func _unhandled_input(_event: InputEvent) -> void:
	if _console_open and not _console_minimized and not _input_passthrough_enabled:
		if get_viewport() != null:
			get_viewport().set_input_as_handled()


func _build_in_game_console_ui() -> void:
	if _console_layer != null:
		return

	_console_layer = CanvasLayer.new()
	_console_layer.name = "XebugConsoleLayer"
	_console_layer.layer = _console_layer_value
	add_child(_console_layer)

	# Transparent panel-area blocker: absorbs mouse events over the console panel
	# when passthrough is off. Clicks outside the panel area reach the game.
	_input_blocker = Control.new()
	_input_blocker.name = "DebugConsoleInputBlocker"
	_input_blocker.anchor_left = 0.02
	_input_blocker.anchor_top = CONSOLE_PANEL_ANCHOR_TOP
	_input_blocker.anchor_right = 0.98
	_input_blocker.anchor_bottom = CONSOLE_PANEL_ANCHOR_BOTTOM_FULL
	_input_blocker.offset_left = 0
	_input_blocker.offset_top = 0
	_input_blocker.offset_right = 0
	_input_blocker.offset_bottom = 0
	_input_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	_input_blocker.visible = false
	_console_layer.add_child(_input_blocker)
	# The panel is added after the blocker so it renders on top.

	_console_panel = PanelContainer.new()
	_console_panel.name = "XebugConsolePanel"
	_console_panel.visible = false
	_console_panel.anchor_left = 0.02
	_console_panel.anchor_top = CONSOLE_PANEL_ANCHOR_TOP
	_console_panel.anchor_right = 0.98
	_console_panel.anchor_bottom = CONSOLE_PANEL_ANCHOR_BOTTOM_FULL
	_console_panel.offset_left = 0
	_console_panel.offset_top = 0
	_console_panel.offset_right = 0
	_console_panel.offset_bottom = 0
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.15, 0.15, 0.17)
	_console_panel.add_theme_stylebox_override("panel", panel_style)
	_console_panel.gui_input.connect(_on_panel_gui_input)
	_console_layer.add_child(_console_panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 4)
	_console_panel.add_child(margin)

	var panel_root: VBoxContainer = VBoxContainer.new()
	panel_root.add_theme_constant_override("separation", 4)
	margin.add_child(panel_root)

	# Title row: icon, title label, control buttons.
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	panel_root.add_child(title_row)

	_title_icon = Label.new()
	_title_icon.text = "\u25B8"  # ▸ character as console icon
	_title_icon.add_theme_color_override("font_color", Color(0.3, 0.8, 0.3))
	title_row.add_child(_title_icon)

	var title_label: Label = Label.new()
	title_label.text = "Xebug Console  |  Enter: run  |  Up/Down: history  |  Tab: complete  |  Esc: minimize"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.clip_text = true
	title_row.add_child(title_label)

	_passthrough_button = Button.new()
	_passthrough_button.text = "\u21C4"  # ⇄ passthrough icon
	_passthrough_button.tooltip_text = "Toggle input passthrough — when ON, game receives inputs while console is open."
	_passthrough_button.pressed.connect(toggle_passthrough)
	title_row.add_child(_passthrough_button)

	var minimize_button: Button = Button.new()
	minimize_button.text = "\u23D0"  # ⏐ minimize icon
	minimize_button.tooltip_text = "Minimize (keeps runtime debug active).\nPress / or Esc to restore."
	minimize_button.pressed.connect(func() -> void: _set_console_minimized(true))
	title_row.add_child(minimize_button)

	var close_button: Button = Button.new()
	close_button.text = "\u2715"  # ✕ close icon
	close_button.tooltip_text = "Close console fully."
	close_button.pressed.connect(func() -> void: _set_console_open(false))
	title_row.add_child(close_button)

	# Invisible resize handle at the bottom edge of the panel.
	_resize_handle = Control.new()
	_resize_handle.name = "ResizeHandle"
	_resize_handle.anchor_left = 0.02
	_resize_handle.anchor_top = CONSOLE_PANEL_ANCHOR_BOTTOM_FULL
	_resize_handle.anchor_right = 0.98
	_resize_handle.anchor_bottom = CONSOLE_PANEL_ANCHOR_BOTTOM_FULL
	_resize_handle.offset_top = -4
	_resize_handle.offset_bottom = 4
	_resize_handle.mouse_default_cursor_shape = Control.CURSOR_VSPLIT
	_resize_handle.mouse_filter = Control.MOUSE_FILTER_STOP
	_resize_handle.gui_input.connect(_on_resize_handle_input)
	_console_layer.add_child(_resize_handle)

	# Content area: hidden when minimized.
	_content_container = VBoxContainer.new()
	_content_container.add_theme_constant_override("separation", 6)
	panel_root.add_child(_content_container)

	_output_label = RichTextLabel.new()
	_output_label.fit_content = false
	_output_label.custom_minimum_size = Vector2(0, 380)
	_output_label.scroll_following = true
	_output_label.bbcode_enabled = true
	_content_container.add_child(_output_label)

	_input_line = TextEdit.new()
	_input_line.placeholder_text = "Type a command (Tab = autocomplete), e.g. help, commands, inspect"
	_input_line.custom_minimum_size = Vector2(0, 30)
	_input_line.text_changed.connect(_on_input_text_changed)
	_input_line.gui_input.connect(_on_input_gui_input)
	_content_container.add_child(_input_line)

	_hint_label = RichTextLabel.new()
	_hint_label.fit_content = true
	_hint_label.scroll_active = false
	_hint_label.bbcode_enabled = true
	_hint_label.meta_clicked.connect(_on_hint_meta_clicked)
	_content_container.add_child(_hint_label)

	# Search overlay bar: hidden by default, shown on Ctrl+F.
	_search_bar = HBoxContainer.new()
	_search_bar.name = "SearchBar"
	_search_bar.hide()
	var search_icon: Label = Label.new()
	search_icon.text = "Search:"
	_search_bar.add_child(search_icon)
	_search_input = LineEdit.new()
	_search_input.placeholder_text = "Filter output (regex)..."
	_search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_input.text_changed.connect(_on_search_text_changed)
	_search_input.gui_input.connect(_on_search_input_gui_input)
	_search_bar.add_child(_search_input)
	var search_close: Button = Button.new()
	search_close.text = "\u2715"  # ✕
	search_close.pressed.connect(_close_search)
	_search_bar.add_child(search_close)
	_content_container.add_child(_search_bar)

	_append_output_line("Console ready.  /: toggle  Esc: minimize  _: minimize  X: close  BLOCK INPUT/PASS THRU: toggle input lock")
	_update_command_hint("")


func _toggle_console() -> void:
	if not _console_open:
		_set_console_open(true)
		return
	if _console_minimized:
		_set_console_minimized(false)
	else:
		_set_console_minimized(true)


func _set_console_open(value: bool) -> void:
	var was_fully_active: bool = _console_open and not _console_minimized
	_console_open = value
	_console_minimized = false
	_apply_mouse_mode_for_state(was_fully_active)
	_update_console_visibility()
	if _console_open:
		if _input_line != null:
			_input_line.grab_focus()
			_input_line.select_all()
			_update_command_hint(_input_line.text)


## Minimizes or restores the console body without closing the session.
## Minimized state: title bar remains visible; content is hidden.
## All runtime debug state is unaffected.
func _set_console_minimized(value: bool) -> void:
	if not _console_open:
		return
	var was_fully_active: bool = not _console_minimized
	_console_minimized = value
	_apply_mouse_mode_for_state(was_fully_active)
	_update_console_visibility()
	if not _console_minimized:
		if _input_line != null:
			_input_line.grab_focus()
			_input_line.select_all()
			_update_command_hint(_input_line.text)


## Toggles input passthrough.
## When passthrough is OFF (default), keyboard and mouse inputs are blocked from
## reaching the game while the console is open and not minimized.
## When ON, the console is transparent to game input.
func toggle_passthrough() -> void:
	_input_passthrough_enabled = not _input_passthrough_enabled
	_update_console_visibility()


## Saves or restores mouse mode based on the console's fully-active state.
## Fully active = open AND not minimized.
## On becoming fully active: saves the current [member Input.mouse_mode] and
## sets [constant Input.MOUSE_MODE_VISIBLE] so cursor is usable.
## On leaving fully active: restores the saved mode.
func _apply_mouse_mode_for_state(was_fully_active: bool) -> void:
	var is_fully_active: bool = _console_open and not _console_minimized
	if is_fully_active and not was_fully_active:
		_saved_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not is_fully_active and was_fully_active:
		Input.mouse_mode = _saved_mouse_mode


func _update_console_visibility() -> void:
	var bottom_anchor: float = CONSOLE_PANEL_ANCHOR_BOTTOM_MINI if _console_minimized else CONSOLE_PANEL_ANCHOR_BOTTOM_FULL
	if _console_panel != null:
		_console_panel.visible = _console_open
		if _console_open:
			_console_panel.anchor_bottom = bottom_anchor
	if _content_container != null:
		_content_container.visible = not _console_minimized
	if _input_blocker != null:
		_input_blocker.visible = _console_open and not _console_minimized and not _input_passthrough_enabled
		if _input_blocker.visible:
			_input_blocker.anchor_bottom = CONSOLE_PANEL_ANCHOR_BOTTOM_FULL
	if _resize_handle != null:
		_resize_handle.visible = _console_open and not _console_minimized
		if _console_open:
			_resize_handle.anchor_bottom = bottom_anchor
	if not _console_open or _console_minimized:
		_close_suggestions()
		if _input_line != null:
			_input_line.release_focus()
	_update_passthrough_button()


func _update_passthrough_button() -> void:
	if _passthrough_button == null:
		return
	if _input_passthrough_enabled:
		_passthrough_button.text = "\u21C4"  # ⇄
		_passthrough_button.tooltip_text = "Input Passthrough: ON — game receives inputs while console is open.\nClick to block game input."
		_passthrough_button.add_theme_color_override("font_color", Color(1, 0.6, 0.2))
		if _console_panel != null:
			var style: StyleBoxFlat = StyleBoxFlat.new()
			style.bg_color = Color(0.35, 0.2, 0.05)
			_console_panel.add_theme_stylebox_override("panel", style)
	else:
		_passthrough_button.text = "\u21C4"  # ⇄
		_passthrough_button.tooltip_text = "Input Passthrough: OFF — game inputs blocked while console is open.\nClick to allow game inputs."
		_passthrough_button.add_theme_color_override("font_color", Color(1, 1, 1))
		if _console_panel != null:
			var style: StyleBoxFlat = StyleBoxFlat.new()
			style.bg_color = Color(0.15, 0.15, 0.17)
			_console_panel.add_theme_stylebox_override("panel", style)


## Handles title-bar dragging via panel-level input.
## The title bar hit region is the top 38 px of the panel content area.
func _on_panel_gui_input(event: InputEvent) -> void:
	if _console_panel == null:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and not _is_dragging:
				# Only start drag if click is in the title bar area (top 38 px).
				var local_pos: Vector2 = _console_panel.get_local_mouse_position()
				if local_pos.y > 38:
					return
				_is_dragging = true
				_drag_start_mouse = mb.global_position
				_drag_start_left = _console_panel.offset_left
				_drag_start_top = _console_panel.offset_top
			elif not mb.pressed:
				_is_dragging = false

	if event is InputEventMouseMotion and _is_dragging:
		var mm: InputEventMouseMotion = event
		var delta: Vector2 = mm.global_position - _drag_start_mouse
		_console_panel.offset_left = _drag_start_left + delta.x
		_console_panel.offset_top = _drag_start_top + delta.y
		if _input_blocker != null:
			_input_blocker.offset_left = _console_panel.offset_left
			_input_blocker.offset_top = _console_panel.offset_top
		if _resize_handle != null:
			_resize_handle.offset_left = _console_panel.offset_left


func _on_resize_handle_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and not _is_resizing:
				_is_resizing = true
				_resize_start_mouse = mb.global_position
				if _console_panel != null:
					# Convert anchor-based bottom to offset-based by capturing the current
					# effective pixel bottom and zeroing anchor_bottom.
					_resize_start_bottom = _console_panel.offset_bottom
			elif not mb.pressed:
				_is_resizing = false

	if event is InputEventMouseMotion and _is_resizing:
		var mm: InputEventMouseMotion = event
		var delta_y: float = mm.global_position.y - _resize_start_mouse.y
		if _console_panel != null:
			_console_panel.offset_bottom = _resize_start_bottom + delta_y
			if _resize_handle != null:
				_resize_handle.offset_top = _console_panel.offset_bottom - 4
				_resize_handle.offset_bottom = _console_panel.offset_bottom + 4


func _on_input_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke: InputEventKey = event
	if not ke.pressed or ke.echo:
		return
	if ke.keycode != KEY_ENTER:
		return

	if ke.shift_pressed:
		# Shift+Enter: insert newline and expand input for multi-line editing.
		if _input_line != null:
			var pos: int = _input_line.caret_column
			var txt: String = _input_line.text
			_input_line.text = txt.substr(0, pos) + "\n" + txt.substr(pos)
			_input_line.set_caret_column(pos + 1)
		return

	# Enter alone: submit the command.
	var text: String = _input_line.text if _input_line != null else ""
	var command_line: String = text.strip_edges()
	_input_line.text = ""
	if _multi_line_input:
		_multi_line_input = false
		_input_line.custom_minimum_size = Vector2(0, INPUT_LINE_HEIGHT_SINGLE)
	if command_line.is_empty():
		return

	_record_history(command_line)
	_append_output_line("[color=gray]&gt; %s[/color]" % _bbcode_escape(command_line))
	var result: Dictionary = execute_command(command_line)
	var ok: bool = bool(result.get("ok", false))
	var color: String = "green" if ok else "red"
	var marker: String = "OK" if ok else "ERR"
	var message: String = _bbcode_escape(String(result.get("message", "")))
	_append_output_line("[color=%s][%s][/color] %s" % [color, marker, message])
	_update_command_hint("")


## Submits the current input text (called from [method _on_input_gui_input] on Enter).
## Kept for backward compatibility if called directly by command providers.
func _on_input_submitted(text: String) -> void:
	if _input_line != null:
		_input_line.text = ""



## Persists command history to [code]user://[/code] as JSON.
func _save_history() -> void:
	var file: FileAccess = FileAccess.open(HISTORY_FILE, FileAccess.WRITE)
	if file == null:
		return
	var data: Array = []
	for i in range(_command_history.size()):
		data.append(_command_history[i])
	file.store_string(JSON.stringify(data))
	file.close()


## Loads command history from [code]user://[/code] JSON file.
func _load_history() -> void:
	var file: FileAccess = FileAccess.open(HISTORY_FILE, FileAccess.READ)
	if file == null:
		return
	var text: String = file.get_as_text()
	file.close()
	if text.is_empty():
		return
	var json: JSON = JSON.new()
	var parse_result: int = json.parse(text)
	if parse_result != OK:
		return
	var data: Variant = json.data
	if data is not Array:
		return
	_command_history.clear()
	for entry: Variant in data:
		if typeof(entry) == TYPE_STRING:
			var s: String = entry
			_command_history.append(s)
			if _command_history.size() >= _max_history_items:
				break


func _record_history(command_line: String) -> void:
	_command_history.append(command_line)
	if _command_history.size() > _max_history_items:
		_command_history.remove_at(0)
	_history_index = -1


func _cmd_history_clear(_args: PackedStringArray) -> Dictionary:
	_command_history.clear()
	_history_index = -1
	_save_history()
	return {"ok": true, "command": "history.clear", "message": "Command history cleared."}


## Built-in search command — filters output lines with a regex pattern.
func _cmd_search(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _cmd_search_clear(args)
	_search_pattern = " ".join(args)
	_render_output()
	return {"ok": true, "command": "search", "message": "Filtering output with pattern '%s'." % _search_pattern}


## Built-in search.clear command — clears the output filter.
func _cmd_search_clear(_args: PackedStringArray) -> Dictionary:
	var was_filtered: bool = not _search_pattern.is_empty()
	_search_pattern = ""
	if was_filtered:
		_render_output()
	return {"ok": true, "command": "search.clear", "message": "Output filter cleared."}


func _recall_history(direction: int) -> void:
	if _input_line == null or _command_history.is_empty():
		return
	if _history_index < 0:
		_history_index = _command_history.size()
	_history_index = clampi(_history_index + direction, 0, _command_history.size())
	if _history_index >= _command_history.size():
		_input_line.text = ""
		_input_line.set_caret_column(_input_line.text.length())
		return
	_input_line.text = _command_history[_history_index]
	_input_line.set_caret_column(_input_line.text.length())


func _append_output_line(line: String) -> void:
	var safe_line: String = line
	if safe_line.length() > MAX_LINE_LENGTH:
		safe_line = safe_line.substr(0, MAX_LINE_LENGTH) + "..."
	var at_bottom: bool = _is_output_at_bottom()
	_output_lines.append(safe_line)
	if _output_lines.size() > _max_output_lines:
		_output_lines.remove_at(0)
	_render_output(at_bottom)


## Checks whether the output scroll position is at the bottom.
func _is_output_at_bottom() -> bool:
	if _output_label == null:
		return true
	var scroll_bar: ScrollBar = _output_label.get_v_scroll_bar()
	if scroll_bar == null:
		return true
	return scroll_bar.value >= scroll_bar.max_value - 1.0


## Renders the output label from [member _output_lines], applying any active
## [member _search_pattern] filter.
func _render_output(at_bottom: bool = false) -> void:
	if _output_label == null:
		return
	if _search_pattern.is_empty():
		_output_label.text = "\n".join(_output_lines)
	else:
		var filtered: PackedStringArray = PackedStringArray()
		var regex: RegEx = RegEx.create_from_string(_search_pattern)
		if regex == null:
			_output_label.text = "\n".join(_output_lines)
			return
		var total: int = _output_lines.size()
		for line: String in _output_lines:
			if regex.search(line) != null:
				filtered.append(line)
		var header: String = "[color=gray]Filtered: %d of %d lines[/color]" % [filtered.size(), total]
		filtered.insert(0, header)
		_output_label.text = "\n".join(filtered)
	if at_bottom:
		_output_label.scroll_to_line(_output_label.get_line_count() - 1)


## Shows or hides the search overlay bar.
func _set_search_visible(visible: bool) -> void:
	if _search_bar == null:
		return
	_search_open = visible
	if visible:
		_search_bar.show()
		if _search_input != null:
			_search_input.grab_focus()
	else:
		_search_bar.hide()
		_search_pattern = ""
		_render_output()
		if _input_line != null:
			_input_line.grab_focus()


## Closes the search overlay and clears the filter.
func _close_search() -> void:
	_set_search_visible(false)


## Called when the search input text changes — updates the filter pattern.
func _on_search_text_changed() -> void:
	if _search_input == null:
		return
	_search_pattern = _search_input.text
	_render_output()


## Handles input on the search input field — Esc closes the search bar.
func _on_search_input_gui_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke: InputEventKey = event
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			_close_search()


## Appends a line to the in-game console output buffer.
##
## Public external API for tools/systems that want to mirror runtime logs
## into the command console panel.
func append_output_line(line: String) -> void:
	var safe_line: String = _bbcode_escape(line)
	_append_output_line(safe_line)


## Appends multiple lines to the in-game console output buffer.
func append_output_lines(lines: PackedStringArray) -> void:
	for line: String in lines:
		var safe_line: String = _bbcode_escape(line)
		_append_output_line(safe_line)


## Clears all in-game console output lines.
func clear_output_lines() -> void:
	_output_lines.clear()
	if _output_label != null:
		_output_label.text = ""


func _on_input_text_changed() -> void:
	var new_text: String = _input_line.text
	_update_command_hint(new_text)
	# Auto-expand input height when multi-line content is detected.
	if _input_line == null:
		return
	var has_newline: bool = "\n" in new_text
	if has_newline and not _multi_line_input:
		_multi_line_input = true
		_input_line.custom_minimum_size = Vector2(0, INPUT_LINE_HEIGHT_MULTI)
	elif not has_newline and _multi_line_input:
		_multi_line_input = false
		_input_line.custom_minimum_size = Vector2(0, INPUT_LINE_HEIGHT_SINGLE)


func _apply_autocomplete() -> void:
	if _input_line == null:
		return

	var text: String = _input_line.text
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty() or text.ends_with(" "):
		return

	var parts: PackedStringArray = trimmed.split(" ", false)
	if parts.is_empty():
		return

	var command_token: String = parts[0].to_lower()
	if command_token.is_empty():
		return

	var matches: Array[String] = _find_command_matches(command_token)
	if matches.is_empty():
		return

	parts[0] = matches[0]
	var rebuilt: String = " ".join(parts)
	_input_line.text = rebuilt
	_input_line.set_caret_column(rebuilt.length())
	_update_command_hint(rebuilt)


func _update_command_hint(text: String) -> void:
	if _hint_label == null:
		return

	var normalized: String = text.strip_edges()
	if normalized.is_empty():
		var names: Array[String] = get_registered_commands()
		names.sort()
		var preview: Array[String] = names.slice(0, mini(8, names.size()))
		_hint_label.text = "Hint: Start typing a command. Examples: %s" % ", ".join(preview)
		return

	var parts: PackedStringArray = normalized.split(" ", false)
	if parts.is_empty():
		_hint_label.text = ""
		return

	var command_token: String = parts[0].to_lower()
	if _commands.has(command_token):
		var metadata: Dictionary = get_command_metadata(command_token)
		var usage: String = String(metadata.get("usage", ""))
		var help: String = String(metadata.get("help", "No help available."))
		# Build hint with clickable argument chips from the usage template.
		var hint_parts: Array[String] = []
		hint_parts.append("[b]%s[/b]" % _bbcode_escape(command_token))
		if not usage.is_empty():
			var tokens: PackedStringArray = _parse_usage_tokens(usage)
			for token: String in tokens:
				hint_parts.append("[url=%s]%s[/url]" % [_bbcode_escape(token), _bbcode_escape(token)])
		hint_parts.append("\u2014 %s" % _bbcode_escape(help))
		_hint_label.text = "  ".join(hint_parts)
		return

	var matches: Array[String] = _find_command_matches(command_token)
	if matches.is_empty():
		_hint_label.text = "No matches for '%s'. Type 'help' to list commands." % command_token
		return

	_hint_label.text = "Matches: %s" % ", ".join(matches.slice(0, mini(8, matches.size())))


## Parses a usage string like [code]"inspect <command>"[/code] or [code]"set <key> <value>"[/code]
## into individual argument tokens (without brackets).
func _parse_usage_tokens(usage: String) -> PackedStringArray:
	var tokens: PackedStringArray = PackedStringArray()
	# Match <arg> and [arg] patterns (optional or required args).
	var regex: RegEx = RegEx.create_from_string("[\\[<]([^\\]>]+)[\\]>]")
	if regex == null:
		return tokens
	for match in regex.search_all(usage):
		tokens.append(match.get_string(1))
	return tokens


## Handles clicks on argument chip links in the hint label.
## Inserts the clicked token text into the input line at the cursor position.
func _on_hint_meta_clicked(meta: Variant) -> void:
	if _input_line == null or typeof(meta) != TYPE_STRING:
		return
	var token: String = meta
	var cursor_pos: int = _input_line.caret_column
	var current_text: String = _input_line.text
	var before: String = current_text.substr(0, cursor_pos).strip_edges()
	var after: String = current_text.substr(cursor_pos).strip_edges()
	var insertion: String = ""
	if before.is_empty() or before.ends_with(" "):
		insertion = token
	else:
		insertion = " " + token
	_input_line.text = before + insertion + (" " + after if not after.is_empty() else "")
	_input_line.set_caret_column((before + insertion).length())
	_input_line.grab_focus()
	_update_command_hint(_input_line.text)


func _find_command_matches(prefix: String) -> Array[String]:
	var lowered: String = prefix.to_lower()
	var names: Array[String] = get_registered_commands()
	var matches: Array[String] = []
	for command_name: String in names:
		if command_name.begins_with(lowered):
			matches.append(command_name)
	matches.sort()
	return matches


## Registers built-in console introspection commands.
func _register_builtin_commands() -> void:
	register_command("help", Callable(self , "_cmd_help"), "Lists commands or command details.", "help [command]", PROVIDER_CONSOLE)
	register_command("commands", Callable(self , "_cmd_commands"), "Lists registered command names.", "commands", PROVIDER_CONSOLE)
	register_command("inspect", Callable(self , "_cmd_inspect"), "Shows command metadata (help, usage, provider).", "inspect <command>", PROVIDER_CONSOLE)
	register_command("history.clear", Callable(self , "_cmd_history_clear"), "Clears the command history (in-memory and persisted).", "history.clear", PROVIDER_CONSOLE)
	register_command("search", Callable(self , "_cmd_search"), "Filters output with a regex pattern. No args clears the filter.", "search <regex>", PROVIDER_CONSOLE)
	register_command("search.clear", Callable(self , "_cmd_search_clear"), "Clears the active output filter.", "search.clear", PROVIDER_CONSOLE)
	register_command("modules", Callable(self , "_cmd_modules"), "Lists registered modules and their commands.", "modules [module_name]", PROVIDER_CONSOLE)
	register_command("providers", Callable(self , "_cmd_providers"), "Lists command providers and command counts.", "providers", PROVIDER_CONSOLE)


## Built-in help command.
##
## [param args] Optional command key for detailed help.
## [return] Help result dictionary.
func _cmd_help(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		var names: Array[String] = get_registered_commands()
		names.sort()
		return {
			"ok": true,
			"command": "help",
			"message": "Registered commands: %s" % ", ".join(names)
		}

	var command_name: String = args[0].to_lower()
	if not _commands.has(command_name):
		return _error_result("help", "Command '%s' is not registered." % command_name)

	var metadata: Dictionary = get_command_metadata(command_name)
	return {
		"ok": true,
		"command": "help",
		"message": "%s\nUsage: %s\nProvider: %s" % [
			String(metadata.get("help", "No help available.")),
			String(metadata.get("usage", "n/a")),
			String(metadata.get("provider", "n/a"))
		],
		"metadata": metadata
	}


## Built-in commands listing command.
##
## [param _args] Unused.
## [return] Command list result dictionary.
func _cmd_commands(_args: PackedStringArray) -> Dictionary:
	var names: Array[String] = get_registered_commands()
	names.sort()
	return {
		"ok": true,
		"command": "commands",
		"message": "Registered commands: %s" % ", ".join(names),
		"commands": names
	}


## Built-in command metadata inspector.
##
## [param args] Expects one argument: command key.
## [return] Command metadata result dictionary.
func _cmd_inspect(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _error_result("inspect", "Usage: inspect <command>")
	var metadata: Dictionary = get_command_metadata(args[0])
	if metadata.is_empty():
		return _error_result("inspect", "Command '%s' is not registered." % args[0])
	return {
		"ok": true,
		"command": "inspect",
		"message": "Metadata for '%s'" % String(metadata.get("command", "")),
		"metadata": metadata
	}


## Built-in module listing and introspection.
##
## [param args] Optional module name for detail view.
func _cmd_modules(args: PackedStringArray) -> Dictionary:
	if not args.is_empty():
		var info: Dictionary = get_module_info(args[0])
		if info.is_empty():
			return _error_result("modules", "Module '%s' is not registered." % args[0])
		return {
			"ok": true,
			"command": "modules",
			"message": "%s v%s — %s (%d commands)" % [info.get("name"), info.get("version"), info.get("description"), info.get("command_count")],
			"module": info
		}

	var all_info: Array[Dictionary] = get_all_module_info()
	if all_info.is_empty():
		return {
			"ok": true,
			"command": "modules",
			"message": "No modules registered.  Drop a module script in the addon's modules/ directory to add one.",
			"modules": []
		}

	var lines: PackedStringArray = PackedStringArray()
	lines.append("Registered modules (%d):" % all_info.size())
	for info: Dictionary in all_info:
		lines.append("  %s v%s — %s (%d commands)" % [info.get("name"), info.get("version"), info.get("description"), info.get("command_count")])

	return {
		"ok": true,
		"command": "modules",
		"message": "\n".join(lines),
		"modules": all_info
	}


## Built-in provider listing and introspection.
func _cmd_providers(_args: PackedStringArray) -> Dictionary:
	var provider_counts: Dictionary = {}
	for cmd_name: String in _commands.keys():
		var entry: Dictionary = _commands[cmd_name]
		var provider: String = entry.get("provider", PROVIDER_CONSOLE)
		if not provider_counts.has(provider):
			provider_counts[provider] = PackedStringArray()
		(provider_counts[provider] as PackedStringArray).append(cmd_name)

	var providers_array: Array[Dictionary] = []
	var total_commands: int = 0
	for provider: String in provider_counts.keys():
		var cmds: PackedStringArray = provider_counts[provider]
		total_commands += cmds.size()
		providers_array.append({
			"name": provider,
			"command_count": cmds.size(),
			"commands": cmds
		})

	var lines: PackedStringArray = PackedStringArray()
	lines.append("Providers (%d) — %d total commands:" % [provider_counts.size(), total_commands])
	for info: Dictionary in providers_array:
		lines.append("  %s: %d commands" % [info.get("name"), info.get("command_count")])

	return {
		"ok": true,
		"command": "providers",
		"message": "\n".join(lines),
		"providers": providers_array,
		"total_commands": total_commands,
	}


## Normalizes arbitrary handler output into standard result dictionary shape.
##
## [param command_name] Executed command key.
## [param result] Raw handler return value.
## [return] Normalized success dictionary.
func _normalize_command_result(command_name: String, result: Variant) -> Dictionary:
	if result is Dictionary:
		var data: Dictionary = result
		if not data.has("command"):
			data["command"] = command_name
		if not data.has("ok"):
			data["ok"] = true
		if not data.has("message"):
			data["message"] = "OK"
		return data
	return {
		"ok": true,
		"command": command_name,
		"message": "OK",
		"result": result
	}


## Builds standardized error result dictionary.
##
## [param command_name] Command key.
## [param message] Human-readable error message.
## [return] Error dictionary payload.
func _error_result(command_name: String, message: String) -> Dictionary:
	return {
		"ok": false,
		"command": command_name,
		"message": message
	}
