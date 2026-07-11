## Real-time input event monitor for Xebug.
##
## [XebugInputMonitor] is a lazy singleton that captures and displays keyboard,
## mouse, and joypad input events in a live overlay. It registers four commands
## with [XebugConsole]: [code]input.toggle[/code], [code]input.snapshot[/code],
## [code]input.clear[/code], [code]input.filter[/code].
class_name XebugInputMonitor
extends XebugModule

## Emitted when the input monitor overlay opens.
signal input_monitor_opened()
## Emitted when the input monitor overlay closes.
signal input_monitor_closed()
## Emitted when an input event is captured.
signal event_captured(event_type: String, details: String)


func _init() -> void:
	module_name = "XebugInputMonitor"
	module_version = "1.0.0"
	module_author = "Xebug"
	module_description = "Real-time input event capture and monitoring for keyboard, mouse, and joypad."

const INPUT_LAYER_DEFAULT: int = 304
const MAX_EVENT_ENTRIES: int = 200

var _input_layer_value: int = INPUT_LAYER_DEFAULT

static var _instance_ref: Node = null
static var _instantiation_in_progress: bool = false

var _input_layer: CanvasLayer = null
var _input_panel: PanelContainer = null
var _display_label: RichTextLabel = null

var _input_open: bool = false
var _event_buffer: Array[Dictionary] = []
var _filter_keyboard: bool = true
var _filter_mouse_button: bool = true
var _filter_mouse_motion: bool = false
var _filter_joypad: bool = true
var _capture_enabled: bool = false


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
	var self_script: GDScript = load("res://addons/xebug_command_console/xebug_input_monitor.gd")
	var new_instance = self_script.new()
	new_instance.name = "XebugInputMonitor"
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
	set_process_input(false)
	super._exit_tree()


func _register_commands() -> void:
	register_command("input.toggle", Callable(self, "_cmd_toggle"),
		"Shows or hides the input event overlay and enables/disables capture.",
		"input.toggle")
	register_command("input.snapshot", Callable(self, "_cmd_snapshot"),
		"Dumps recent input events to the console output.",
		"input.snapshot [count]")
	register_command("input.clear", Callable(self, "_cmd_clear"),
		"Clears the event buffer.",
		"input.clear")
	register_command("input.filter", Callable(self, "_cmd_filter"),
		"Sets which event types to capture: kb, mouse_btn, mouse_move, joypad. Use 'all' or 'none'.",
		"input.filter <kb|mouse_btn|mouse_move|joypad|all|none> [on|off]")


func _build_ui() -> void:
	_input_layer = CanvasLayer.new()
	_input_layer.name = "XebugInputMonitorLayer"
	_input_layer.layer = _input_layer_value
	_input_layer.hide()
	add_child(_input_layer)

	_input_panel = PanelContainer.new()
	_input_panel.name = "InputPanel"
	_input_panel.anchor_left = 0.02
	_input_panel.anchor_top = 0.46
	_input_panel.anchor_right = 0.40
	_input_panel.anchor_bottom = 0.96
	_input_panel.offset_left = 0
	_input_panel.offset_top = 0
	_input_panel.offset_right = 0
	_input_panel.offset_bottom = 0
	_input_layer.add_child(_input_panel)

	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.05, 0.05, 0.10, 0.92)
	_input_panel.add_theme_stylebox_override("panel", panel_style)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 4)
	_input_panel.add_child(margin)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 4)
	margin.add_child(root_vbox)

	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	root_vbox.add_child(title_row)

	var title_label: Label = Label.new()
	title_label.text = "[b]Input Monitor[/b]"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title_label)

	var status_label: Label = Label.new()
	status_label.text = "%d events" % _event_buffer.size()
	title_row.add_child(status_label)

	var close_btn: Button = Button.new()
	close_btn.text = "\u2715"
	close_btn.tooltip_text = "Close input monitor"
	close_btn.pressed.connect(func() -> void: _set_input_open(false))
	title_row.add_child(close_btn)

	_display_label = RichTextLabel.new()
	_display_label.fit_content = false
	_display_label.custom_minimum_size = Vector2(0, 500)
	_display_label.scroll_following = true
	_display_label.bbcode_enabled = true
	root_vbox.add_child(_display_label)


func _set_input_open(value: bool) -> void:
	_input_open = value
	_capture_enabled = value
	set_process_input(value)
	if _input_layer != null:
		_input_layer.visible = _input_open
	if _input_open:
		input_monitor_opened.emit()
		_render_events()
	else:
		input_monitor_closed.emit()


func _input(event: InputEvent) -> void:
	if not _capture_enabled:
		return
	_record_event(event)
	_render_events()


func _record_event(event: InputEvent) -> void:
	var entry: Dictionary = {"type": "", "details": ""}
	var frame: int = Engine.get_process_frames()

	if event is InputEventKey:
		if not _filter_keyboard:
			return
		var ke: InputEventKey = event
		if ke.echo:
			return
		var action: String = "press" if ke.pressed else "release"
		var mods: String = _format_modifiers(ke)
		var key_label: String = ke.as_text_key_label() if not ke.key_label == 0 else OS.get_keycode_string(ke.keycode)
		entry["type"] = "Key"
		entry["details"] = "%s %s%s frame=%d" % [action, key_label, mods, frame]
	elif event is InputEventMouseButton:
		if not _filter_mouse_button:
			return
		var mb: InputEventMouseButton = event
		var action: String = "press" if mb.pressed else "release"
		var btn_names: Dictionary = {
			MOUSE_BUTTON_LEFT: "LMB",
			MOUSE_BUTTON_RIGHT: "RMB",
			MOUSE_BUTTON_MIDDLE: "MMB",
			MOUSE_BUTTON_WHEEL_UP: "WheelUp",
			MOUSE_BUTTON_WHEEL_DOWN: "WheelDown",
			MOUSE_BUTTON_XBUTTON1: "X1",
			MOUSE_BUTTON_XBUTTON2: "X2"
		}
		var btn_name: String = String(btn_names.get(mb.button_index, "Btn%d" % mb.button_index))
		entry["type"] = "Mouse"
		entry["details"] = "%s %s @(%.0f,%.0f) frame=%d" % [action, btn_name, mb.position.x, mb.position.y, frame]
	elif event is InputEventMouseMotion:
		if not _filter_mouse_motion:
			return
		var mm: InputEventMouseMotion = event
		entry["type"] = "MouseMove"
		entry["details"] = "(%.0f,%.0f) rel(%.1f,%.1f) frame=%d" % [mm.position.x, mm.position.y, mm.relative.x, mm.relative.y, frame]
	elif event is InputEventJoypadButton:
		if not _filter_joypad:
			return
		var jb: InputEventJoypadButton = event
		var action: String = "press" if jb.pressed else "release"
		entry["type"] = "JoyBtn"
		entry["details"] = "%s btn=%d dev=%d frame=%d" % [action, jb.button_index, jb.device, frame]
	elif event is InputEventJoypadMotion:
		if not _filter_joypad:
			return
		var jm: InputEventJoypadMotion = event
		entry["type"] = "JoyAxis"
		entry["details"] = "axis=%d val=%.3f dev=%d frame=%d" % [jm.axis, jm.axis_value, jm.device, frame]
	else:
		return

	_event_buffer.append(entry)
	if _event_buffer.size() > MAX_EVENT_ENTRIES:
		_event_buffer.remove_at(0)


func _format_modifiers(ke: InputEventKey) -> String:
	var mods: Array[String] = []
	if ke.shift_pressed:
		mods.append("Shift")
	if ke.ctrl_pressed:
		mods.append("Ctrl")
	if ke.alt_pressed:
		mods.append("Alt")
	if ke.meta_pressed:
		mods.append("Meta")
	if mods.is_empty():
		return ""
	return " +" + "+".join(mods)


func _render_events() -> void:
	if _display_label == null:
		return

	if _event_buffer.is_empty():
		_display_label.text = "[color=gray]No input events captured yet.[/color]"
		return

	var lines: Array[String] = []
	for entry: Dictionary in _event_buffer:
		var etype: String = String(entry.get("type", ""))
		var details: String = String(entry.get("details", "")).replace("[", "[lb]").replace("]", "[rb]")
		var color: String = "white"
		match etype:
			"Key": color = "white"
			"Mouse": color = "cyan"
			"MouseMove": color = "gray"
			"JoyBtn", "JoyAxis": color = "yellow"
		lines.append("[color=%s][%s][/color] %s" % [color, etype, details])

	_display_label.text = "\n".join(lines)


# ── Command Handlers ────────────────────────────────────────────────


## Toggles the input monitor overlay and capture.
func _cmd_toggle(_args: PackedStringArray) -> Dictionary:
	_set_input_open(not _input_open)
	var action: String = "opened" if _input_open else "closed"
	return {"ok": true, "command": "input.toggle", "message": "Input monitor %s." % action}


## Dumps recent input events to the console.
func _cmd_snapshot(args: PackedStringArray) -> Dictionary:
	var count: int = min(_event_buffer.size(), 20)
	if not args.is_empty():
		count = clampi(int(args[0]), 1, min(_event_buffer.size(), 100))
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "command": "input.snapshot", "message": "Console not available."}
	var start: int = maxi(_event_buffer.size() - count, 0)
	for i in range(start, _event_buffer.size()):
		var entry: Dictionary = _event_buffer[i]
		var etype: String = String(entry.get("type", "?"))
		var details: String = String(entry.get("details", ""))
		console.append_output_line("[color=gray][%s][/color] %s" % [etype, details])
	return {"ok": true, "command": "input.snapshot",
		"message": "Dumped %d input events to console." % count}


## Clears the event buffer.
func _cmd_clear(_args: PackedStringArray) -> Dictionary:
	var count: int = _event_buffer.size()
	_event_buffer.clear()
	_render_events()
	return {"ok": true, "command": "input.clear", "message": "Cleared %d input events." % count}


## Sets event type filters.
func _cmd_filter(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		var status: String = "kb=%s mouse_btn=%s mouse_move=%s joypad=%s" % [
			"on" if _filter_keyboard else "off",
			"on" if _filter_mouse_button else "off",
			"on" if _filter_mouse_motion else "off",
			"on" if _filter_joypad else "off"
		]
		return {"ok": true, "command": "input.filter", "message": "Filters: %s" % status}

	var filter_type: String = args[0].to_lower()
	var enable: bool = true
	if args.size() > 1:
		var arg1: String = args[1].to_lower()
		if arg1 == "off" or arg1 == "false" or arg1 == "0":
			enable = false

	match filter_type:
		"kb":
			_filter_keyboard = enable
		"mouse_btn":
			_filter_mouse_button = enable
		"mouse_move":
			_filter_mouse_motion = enable
		"joypad":
			_filter_joypad = enable
		"all":
			_filter_keyboard = enable
			_filter_mouse_button = enable
			_filter_mouse_motion = enable
			_filter_joypad = enable
		"none":
			_filter_keyboard = false
			_filter_mouse_button = false
			_filter_mouse_motion = false
			_filter_joypad = false
		_:
			return {"ok": false, "command": "input.filter",
				"message": "Unknown filter '%s'. Use: kb, mouse_btn, mouse_move, joypad, all, none." % filter_type}

	return {"ok": true, "command": "input.filter",
		"message": "Filter '%s' set to %s." % [filter_type, "on" if enable else "off"]}
