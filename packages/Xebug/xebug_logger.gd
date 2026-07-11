## Structured in-game log viewer for Xebug.
##
## [XebugLogger] is a lazy singleton that maintains a circular log buffer with
## severity levels and provides an overlay panel to view and filter log entries
## in real time. It registers six commands with [XebugConsole]:
## [code]logger.toggle[/code], [code]logger.level[/code], [code]logger.clear[/code],
## [code]logger.snapshot[/code], [code]logger.add[/code], [code]logger.search[/code].
class_name XebugLogger
extends XebugModule

## Emitted when the logger overlay opens.
signal logger_opened()
## Emitted when the logger overlay closes.
signal logger_closed()
## Emitted when a new log entry is added.
signal log_entry_added(level: String, message: String)


func _init() -> void:
	module_name = "XebugLogger"
	module_version = "1.0.0"
	module_author = "Xebug"
	module_description = "Structured in-game log viewer with severity filtering and search."

const LOGGER_LAYER_DEFAULT: int = 303
const MAX_LOG_ENTRIES: int = 500

const LEVEL_DEBUG: int = 0
const LEVEL_INFO: int = 1
const LEVEL_WARN: int = 2
const LEVEL_ERROR: int = 3

const _LEVEL_NAMES: Dictionary = {
	LEVEL_DEBUG: "DEBUG",
	LEVEL_INFO: "INFO",
	LEVEL_WARN: "WARN",
	LEVEL_ERROR: "ERROR"
}

const _LEVEL_COLORS: Dictionary = {
	LEVEL_DEBUG: "gray",
	LEVEL_INFO: "white",
	LEVEL_WARN: "yellow",
	LEVEL_ERROR: "red"
}

var _logger_layer_value: int = LOGGER_LAYER_DEFAULT

static var _instance_ref: Node = null
static var _instantiation_in_progress: bool = false

var _logger_layer: CanvasLayer = null
var _logger_panel: PanelContainer = null
var _display_label: RichTextLabel = null
var _level_selector: HBoxContainer = null
var _log_buffer: Array[Dictionary] = []
var _log_level: int = LEVEL_DEBUG
var _log_open: bool = false
var _search_pattern: String = ""


static func instance():
	var live_instance = peek_instance()
	if live_instance != null:
		return live_instance

	if _instantiation_in_progress:
		return null

	var scene_tree: SceneTree = Engine.get_main_loop() as SceneTree
	if scene_tree == null or scene_tree.root == null:
		return null

	_instantiation_in_progress = true
	var self_script: GDScript = load("res://addons/xebug_command_console/xebug_logger.gd")
	var new_instance = self_script.new()
	new_instance.name = "XebugLogger"
	_instance_ref = new_instance
	scene_tree.root.add_child(new_instance)
	if _instantiation_in_progress:
		_instantiation_in_progress = false
	return peek_instance()


static func peek_instance():
	if _instance_ref != null and is_instance_valid(_instance_ref):
		return _instance_ref
	_instance_ref = null
	return null


func _ready() -> void:
	_instance_ref = self
	super._ready()
	_instantiation_in_progress = false


func _exit_tree() -> void:
	if _instance_ref == self:
		_instance_ref = null
	_instantiation_in_progress = false
	super._exit_tree()


func _register_commands() -> void:
	register_command("logger.toggle", Callable(self, "_cmd_toggle"),
		"Shows or hides the log viewer overlay.",
		"logger.toggle")
	register_command("logger.level", Callable(self, "_cmd_level"),
		"Sets the minimum severity level to display (debug, info, warn, error).",
		"logger.level <debug|info|warn|error>")
	register_command("logger.clear", Callable(self, "_cmd_clear"),
		"Clears the log buffer.",
		"logger.clear")
	register_command("logger.snapshot", Callable(self, "_cmd_snapshot"),
		"Dumps recent log entries to the console output.",
		"logger.snapshot [count]")
	register_command("logger.add", Callable(self, "_cmd_add"),
		"Adds a log entry manually. Usage: logger.add <level> <message...>",
		"logger.add <debug|info|warn|error> <message>")
	register_command("logger.search", Callable(self, "_cmd_search"),
		"Filters logs by text search. No args clears the filter.",
		"logger.search <text>")


func _build_ui() -> void:
	_logger_layer = CanvasLayer.new()
	_logger_layer.name = "XebugLoggerLayer"
	_logger_layer.layer = _logger_layer_value
	_logger_layer.hide()
	add_child(_logger_layer)

	_logger_panel = PanelContainer.new()
	_logger_panel.name = "LoggerPanel"
	_logger_panel.anchor_left = 0.02
	_logger_panel.anchor_top = 0.46
	_logger_panel.anchor_right = 0.98
	_logger_panel.anchor_bottom = 0.96
	_logger_panel.offset_left = 0
	_logger_panel.offset_top = 0
	_logger_panel.offset_right = 0
	_logger_panel.offset_bottom = 0
	_logger_layer.add_child(_logger_panel)

	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.08, 0.08, 0.12, 0.92)
	_logger_panel.add_theme_stylebox_override("panel", panel_style)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 4)
	_logger_panel.add_child(margin)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 4)
	margin.add_child(root_vbox)

	# Title bar with close button.
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	root_vbox.add_child(title_row)

	var title_label: Label = Label.new()
	title_label.text = "[b]Xebug Logger[/b]"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title_label)

	# Severity filter buttons.
	var debug_btn: Button = Button.new()
	debug_btn.text = "DEBUG"
	debug_btn.tooltip_text = "Show DEBUG and above"
	debug_btn.pressed.connect(func() -> void: _set_log_level(LEVEL_DEBUG))
	title_row.add_child(debug_btn)

	var info_btn: Button = Button.new()
	info_btn.text = "INFO"
	info_btn.tooltip_text = "Show INFO and above"
	info_btn.pressed.connect(func() -> void: _set_log_level(LEVEL_INFO))
	title_row.add_child(info_btn)

	var warn_btn: Button = Button.new()
	warn_btn.text = "WARN"
	warn_btn.tooltip_text = "Show WARN and above"
	warn_btn.pressed.connect(func() -> void: _set_log_level(LEVEL_WARN))
	title_row.add_child(warn_btn)

	var error_btn: Button = Button.new()
	error_btn.text = "ERROR"
	error_btn.tooltip_text = "Show ERROR only"
	error_btn.pressed.connect(func() -> void: _set_log_level(LEVEL_ERROR))
	title_row.add_child(error_btn)

	var close_btn: Button = Button.new()
	close_btn.text = "\u2715"
	close_btn.tooltip_text = "Close logger overlay"
	close_btn.pressed.connect(func() -> void: _set_logger_open(false))
	title_row.add_child(close_btn)

	# Log display area.
	_display_label = RichTextLabel.new()
	_display_label.fit_content = false
	_display_label.custom_minimum_size = Vector2(0, 600)
	_display_label.scroll_following = true
	_display_label.bbcode_enabled = true
	root_vbox.add_child(_display_label)

	# Build level selector reference for button highlighting.
	_level_selector = title_row


func _set_log_level(level: int) -> void:
	_log_level = level
	_render_logs()


func _set_logger_open(value: bool) -> void:
	_log_open = value
	if _logger_layer != null:
		_logger_layer.visible = _log_open
	if _log_open:
		logger_opened.emit()
		_render_logs()
	else:
		logger_closed.emit()


func _level_name(level: int) -> String:
	return String(_LEVEL_NAMES.get(level, "DEBUG"))


func _level_color(level: int) -> String:
	return String(_LEVEL_COLORS.get(level, "white"))


## Adds a log entry at the given severity level.
## [param level] Severity: LEVEL_DEBUG, LEVEL_INFO, LEVEL_WARN, LEVEL_ERROR.
## [param message] Human-readable log text.
func add_log(level: int, message: String) -> void:
	var entry: Dictionary = {
		"level": level,
		"message": message,
		"timestamp": Time.get_time_string_from_system(),
		"frame": Engine.get_process_frames()
	}
	_log_buffer.append(entry)
	if _log_buffer.size() > MAX_LOG_ENTRIES:
		_log_buffer.remove_at(0)
	log_entry_added.emit(_level_name(level), message)
	_render_logs()


## Convenience: adds a DEBUG log entry.
func debug(message: String) -> void:
	add_log(LEVEL_DEBUG, message)


## Convenience: adds an INFO log entry.
func info(message: String) -> void:
	add_log(LEVEL_INFO, message)


## Convenience: adds a WARN log entry.
func warn(message: String) -> void:
	add_log(LEVEL_WARN, message)


## Convenience: adds an ERROR log entry.
func error(message: String) -> void:
	add_log(LEVEL_ERROR, message)


func _render_logs() -> void:
	if _display_label == null:
		return

	if _log_buffer.is_empty():
		_display_label.text = "[color=gray]No log entries yet.[/color]"
		return

	var lines: Array[String] = []
	var visible_count: int = 0
	var total_count: int = _log_buffer.size()

	for entry: Dictionary in _log_buffer:
		var level: int = int(entry.get("level", LEVEL_INFO))
		var message: String = String(entry.get("message", ""))
		if level < _log_level:
			continue
		if not _search_pattern.is_empty():
			if not message.to_lower().contains(_search_pattern.to_lower()):
				continue
		var timestamp: String = String(entry.get("timestamp", ""))
		var frame: int = int(entry.get("frame", 0))
		var color: String = _level_color(level)
		var name: String = _level_name(level)
		var escaped_message: String = message.replace("[", "[lb]").replace("]", "[rb]")
		lines.append("[color=%s][%s][/color] [color=gray]%s f%d[/color] %s" % [
			color, name, timestamp, frame, escaped_message
		])
		visible_count += 1

	if not _search_pattern.is_empty():
		lines.insert(0, "[color=gray]Search '%s': %d of %d entries[/color]" % [
			_search_pattern.replace("[", "[lb]").replace("]", "[rb]"),
			visible_count, total_count
		])
	elif visible_count < total_count:
		lines.insert(0, "[color=gray]Showing %d of %d entries (level %s+)[/color]" % [
			visible_count, total_count, _level_name(_log_level)
		])

	_display_label.text = "\n".join(lines)


# ── Command Handlers ────────────────────────────────────────────────


## Toggles the log viewer overlay.
func _cmd_toggle(_args: PackedStringArray) -> Dictionary:
	_set_logger_open(not _log_open)
	var action: String = "opened" if _log_open else "closed"
	return {"ok": true, "command": "logger.toggle", "message": "Logger overlay %s." % action}


## Sets the minimum display severity level.
func _cmd_level(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "command": "logger.level",
			"message": "Usage: logger.level <debug|info|warn|error>. Current: %s" % _level_name(_log_level)}
	var level_str: String = args[0].to_lower()
	var level_map: Dictionary = {
		"debug": LEVEL_DEBUG,
		"info": LEVEL_INFO,
		"warn": LEVEL_WARN,
		"error": LEVEL_ERROR
	}
	if not level_map.has(level_str):
		return {"ok": false, "command": "logger.level",
			"message": "Invalid level '%s'. Use debug, info, warn, or error." % level_str}
	_set_log_level(int(level_map[level_str]))
	return {"ok": true, "command": "logger.level",
		"message": "Log level set to %s." % level_str.to_upper()}


## Clears the log buffer.
func _cmd_clear(_args: PackedStringArray) -> Dictionary:
	var count: int = _log_buffer.size()
	_log_buffer.clear()
	_render_logs()
	return {"ok": true, "command": "logger.clear", "message": "Cleared %d log entries." % count}


## Dumps the most recent log entries to the console output.
func _cmd_snapshot(args: PackedStringArray) -> Dictionary:
	var count: int = min(_log_buffer.size(), 20)
	if not args.is_empty():
		count = clampi(int(args[0]), 1, min(_log_buffer.size(), 100))
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "command": "logger.snapshot", "message": "Console not available."}
	var start: int = maxi(_log_buffer.size() - count, 0)
	for i in range(start, _log_buffer.size()):
		var entry: Dictionary = _log_buffer[i]
		var level: int = int(entry.get("level", LEVEL_INFO))
		var message: String = String(entry.get("message", ""))
		var color: String = _level_color(level)
		console.append_output_line("[color=%s][%s][/color] %s" % [_level_name(level), _level_name(level), message])
	return {"ok": true, "command": "logger.snapshot",
		"message": "Dumped %d log entries to console." % count}


## Adds a log entry via console command.
func _cmd_add(args: PackedStringArray) -> Dictionary:
	if args.size() < 2:
		return {"ok": false, "command": "logger.add",
			"message": "Usage: logger.add <debug|info|warn|error> <message...>"}
	var level_str: String = args[0].to_lower()
	var level_map: Dictionary = {
		"debug": LEVEL_DEBUG,
		"info": LEVEL_INFO,
		"warn": LEVEL_WARN,
		"error": LEVEL_ERROR
	}
	if not level_map.has(level_str):
		return {"ok": false, "command": "logger.add",
			"message": "Invalid level '%s'. Use debug, info, warn, or error." % level_str}
	var level: int = int(level_map[level_str])
	var msg_parts: Array[String] = []
	for i in range(1, args.size()):
		msg_parts.append(args[i])
	add_log(level, " ".join(msg_parts))
	return {"ok": true, "command": "logger.add",
		"message": "Added %s log entry." % level_str.to_upper()}


## Searches/filters log entries by text.
func _cmd_search(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		_search_pattern = ""
		_render_logs()
		return {"ok": true, "command": "logger.search", "message": "Search filter cleared."}
	_search_pattern = " ".join(args)
	_render_logs()
	return {"ok": true, "command": "logger.search",
		"message": "Searching for '%s'." % _search_pattern}
