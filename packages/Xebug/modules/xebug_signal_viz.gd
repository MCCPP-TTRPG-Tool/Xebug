## Runtime signal introspection and monitoring module for Xebug.
##
## [XebugSignalViz] provides commands to list, inspect, and watch signals
## on live nodes. Uses Godot's native [method Object.get_signal_list],
## [method Object.get_signal_connection_list], and [method Object.get_incoming_connections]
## for efficient runtime extraction — no static file parsing required.
##
## Registered commands:
## [code]signal.list[/code], [code]signal.info[/code], [code]signal.connections[/code],
## [code]signal.incoming[/code], [code]signal.scan[/code],
## [code]signal.watch[/code], [code]signal.unwatch[/code], [code]signal.watching[/code],
## [code]signal.audit[/code], [code]signal.orphans[/code], [code]signal.verify[/code].
class_name XebugSignalViz
extends XebugModule


func _init() -> void:
	module_name = "XebugSignalViz"
	module_version = "0.1.0"
	module_author = "HexKey Engine"
	module_description = "Runtime signal introspection, live emission monitoring, and static signal audit."

const SIGNAL_VIZ_LAYER_DEFAULT: int = 304


var _viz_layer_value: int = SIGNAL_VIZ_LAYER_DEFAULT

var _viz_layer: CanvasLayer = null
var _viz_panel: PanelContainer = null
var _display_label: RichTextLabel = null
var _viz_open: bool = false

var _watched_signals: Dictionary = {}
var _emission_log: Array[Dictionary] = []
const MAX_LOG_ENTRIES: int = 200

var _extractor: SignalSourceTools = null
var _audit_cache: Dictionary = {}
var _audit_cache_valid: bool = false

var _viz_canvas: SignalVizCanvas = null
var _viz_canvas_layer: CanvasLayer = null
var _canvas_open: bool = false


static var _instance_ref: Node = null
static var _instantiation_in_progress: bool = false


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
	var self_script: GDScript = load("res://addons/xebug_command_console/modules/xebug_signal_viz.gd") as GDScript
	if self_script == null:
		_instantiation_in_progress = false
		return null
	var new_instance: Node = self_script.new()
	new_instance.name = "XebugSignalViz"
	_instance_ref = new_instance
	scene_tree.root.add_child(new_instance)
	_instantiation_in_progress = false
	return peek_instance()


static func peek_instance() -> Node:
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
	_unwatch_all()
	super._exit_tree()


func _register_commands() -> void:
	register_command("signal.list", Callable(self, "_cmd_list"),
		"Lists all signals on a node. Defaults to scene root.",
		"signal.list [node_path]")
	register_command("signal.info", Callable(self, "_cmd_info"),
		"Shows detailed info about a specific signal on a node.",
		"signal.info <signal_name> [node_path]")
	register_command("signal.connections", Callable(self, "_cmd_connections"),
		"Lists all connections bound to a signal on a node.",
		"signal.connections <signal_name> [node_path]")
	register_command("signal.incoming", Callable(self, "_cmd_incoming"),
		"Lists all incoming signal connections to a node.",
		"signal.incoming [node_path]")
	register_command("signal.scan", Callable(self, "_cmd_scan"),
		"Recursively scans a node tree and reports all signals and connections.",
		"signal.scan [node_path]")
	register_command("signal.watch", Callable(self, "_cmd_watch"),
		"Watches a signal for live emissions. Prints to console and overlay.",
		"signal.watch <signal_name> [node_path]")
	register_command("signal.unwatch", Callable(self, "_cmd_unwatch"),
		"Stops watching a signal. Use '*' to unwatch all.",
		"signal.unwatch <signal_name|*> [node_path]")
	register_command("signal.watching", Callable(self, "_cmd_watching"),
		"Lists all currently watched signals and emission counts.",
		"signal.watching")
	register_command("signal.audit", Callable(self, "_cmd_audit"),
		"Scans project files and reports healthy, orphaned, and broken signal connections.",
		"signal.audit [dir_path]")
	register_command("signal.orphans", Callable(self, "_cmd_orphans"),
		"Lists signals declared in scripts but never connected or emitted.",
		"signal.orphans")
	register_command("signal.verify", Callable(self, "_cmd_verify"),
		"Traces a signal across all files: who declares it, who connects, who emits.",
		"signal.verify <signal_name>")
	register_command("signal.viz", Callable(self, "_cmd_viz"),
		"Opens the zoomable signal visualization canvas.",
		"signal.viz")


func _build_ui() -> void:
	_viz_layer = CanvasLayer.new()
	_viz_layer.name = "XebugSignalVizLayer"
	_viz_layer.layer = _viz_layer_value
	_viz_layer.hide()
	add_child(_viz_layer)

	_viz_panel = PanelContainer.new()
	_viz_panel.name = "SignalVizPanel"
	_viz_panel.anchor_left = 0.55
	_viz_panel.anchor_top = 0.05
	_viz_panel.anchor_right = 0.98
	_viz_panel.anchor_bottom = 0.50
	_viz_layer.add_child(_viz_panel)

	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.05, 0.06, 0.10, 0.90)
	_viz_panel.add_theme_stylebox_override("panel", panel_style)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 4)
	_viz_panel.add_child(margin)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 4)
	margin.add_child(root_vbox)

	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	root_vbox.add_child(title_row)

	var title_label: Label = Label.new()
	title_label.text = "[b]Signal Viz[/b]"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title_label)

	var close_btn: Button = Button.new()
	close_btn.text = "\u2715"
	close_btn.tooltip_text = "Close signal viz overlay"
	close_btn.pressed.connect(func() -> void: _set_viz_open(false))
	title_row.add_child(close_btn)

	_display_label = RichTextLabel.new()
	_display_label.fit_content = false
	_display_label.custom_minimum_size = Vector2(0, 200)
	_display_label.scroll_following = true
	_display_label.bbcode_enabled = true
	root_vbox.add_child(_display_label)

	var canvas_layer: CanvasLayer = CanvasLayer.new()
	canvas_layer.name = "XebugSignalVizCanvasLayer"
	canvas_layer.layer = _viz_layer_value + 2
	canvas_layer.hide()
	add_child(canvas_layer)
	_viz_canvas_layer = canvas_layer

	_viz_canvas = SignalVizCanvas.new()
	_viz_canvas.name = "SignalVizCanvas"
	_viz_canvas.anchor_right = 1.0
	_viz_canvas.anchor_bottom = 1.0
	canvas_layer.add_child(_viz_canvas)


# ── UI helpers ──────────────────────────────────────────────────────


func _set_viz_open(value: bool) -> void:
	_viz_open = value
	_canvas_open = value
	if _viz_layer != null:
		_viz_layer.visible = _viz_open
	if _viz_canvas_layer != null:
		_viz_canvas_layer.visible = _canvas_open
	if _viz_open:
		_render_display()


func _render_display() -> void:
	if _display_label == null:
		return
	if _watched_signals.is_empty():
		_display_label.text = "[color=gray]No signals watched. Use [code]signal.watch[/code] to start monitoring.[/color]"
		return
	var lines: Array[String] = []
	lines.append("[b]Watched Signals[/b]")
	for watch_key: String in _watched_signals:
		var watch: Dictionary = _watched_signals[watch_key]
		var count: int = int(watch.get("count", 0))
		var node_path: String = String(watch.get("node_path", "?"))
		var signal_name: String = String(watch.get("signal_name", "?"))
		var last_arg_str: String = String(watch.get("last_args", ""))
		lines.append("[color=cyan]%s[/color] @ [color=white]%s[/color]" % [signal_name, node_path])
		lines.append("  [color=gray]emissions: %d[/color]" % count)
		if not last_arg_str.is_empty():
			lines.append("  [color=gray]last: %s[/color]" % last_arg_str)
	_display_label.text = "\n".join(lines)


# ── Node resolution ─────────────────────────────────────────────────


func _resolve_node(args: PackedStringArray, arg_index: int) -> Node:
	var node: Node = null
	if args.size() > arg_index:
		var path: String = args[arg_index]
		var scene_tree: SceneTree = Engine.get_main_loop() as SceneTree
		if scene_tree != null and scene_tree.root != null:
			if path == "." or path == "/root" or path.is_empty():
				node = scene_tree.root
			elif path.begins_with("/root/"):
				node = scene_tree.root.get_node_or_null(path.trim_prefix("/root/"))
			else:
				node = scene_tree.root.get_node_or_null(path)
	if node == null:
		var scene_tree: SceneTree = Engine.get_main_loop() as SceneTree
		if scene_tree != null:
			node = scene_tree.root
	return node


# ── Signal helpers ──────────────────────────────────────────────────


func _format_signal_args(args: Array) -> String:
	var parts: Array[String] = []
	for arg: Dictionary in args:
		var arg_name: String = String(arg.get("name", "?"))
		var arg_type: int = int(arg.get("type", TYPE_NIL))
		var type_name: String = _type_name(arg_type)
		parts.append("%s: %s" % [arg_name, type_name])
	return ", ".join(parts)


func _type_name(type_id: int) -> String:
	const names: Dictionary = {
		TYPE_NIL: "nil",
		TYPE_BOOL: "bool",
		TYPE_INT: "int",
		TYPE_FLOAT: "float",
		TYPE_STRING: "String",
		TYPE_VECTOR2: "Vector2",
		TYPE_VECTOR2I: "Vector2i",
		TYPE_RECT2: "Rect2",
		TYPE_VECTOR3: "Vector3",
		TYPE_TRANSFORM2D: "Transform2D",
		TYPE_VECTOR4: "Vector4",
		TYPE_COLOR: "Color",
		TYPE_NODE_PATH: "NodePath",
		TYPE_OBJECT: "Object",
		TYPE_ARRAY: "Array",
		TYPE_DICTIONARY: "Dictionary",
		TYPE_CALLABLE: "Callable",
		TYPE_SIGNAL: "Signal",
	}
	var name: String = String(names.get(type_id, "Variant"))
	return name


func _format_connection_flags(flags: int) -> String:
	var parts: Array[String] = []
	if flags & CONNECT_DEFERRED:
		parts.append("DEFERRED")
	if flags & CONNECT_PERSIST:
		parts.append("PERSIST")
	if flags & CONNECT_ONE_SHOT:
		parts.append("ONE_SHOT")
	if flags & CONNECT_REFERENCE_COUNTED:
		parts.append("REF_COUNTED")
	if parts.is_empty():
		return "DEFAULT"
	return "|".join(parts)


func _format_callable(cb: Callable) -> String:
	return str(cb)


# ── Watch logic ─────────────────────────────────────────────────────


func _watch_key(node_path: String, signal_name: String) -> String:
	return "%s::%s" % [node_path, signal_name]


func _on_watched_emission(signal_name: String, node_path: String) -> void:
	var key: String = _watch_key(node_path, signal_name)
	var watch: Dictionary = _watched_signals.get(key, {})
	if watch.is_empty():
		return
	watch["count"] = int(watch.get("count", 0)) + 1
	_watched_signals[key] = watch
	_log_emission(node_path, signal_name, watch["count"])
	_render_display()


func _log_emission(node_path: String, signal_name: String, count: int) -> void:
	var entry: Dictionary = {
		"node_path": node_path,
		"signal_name": signal_name,
		"count": count,
		"timestamp": Time.get_time_string_from_system(),
		"frame": Engine.get_process_frames()
	}
	_emission_log.append(entry)
	if _emission_log.size() > MAX_LOG_ENTRIES:
		_emission_log.remove_at(0)
	var console: XebugConsole = XebugConsole.peek_instance()
	if console != null and console.is_console_active():
		console.append_output_line("[color=cyan][signal][/color] %s emitted @ [color=white]%s[/color] (#%d)" % [signal_name, node_path, count])


func _watch_signal(node: Node, signal_name: String) -> bool:
	var node_path: String = node.get_path() as String
	var key: String = _watch_key(node_path, signal_name)
	if _watched_signals.has(key):
		return false

	if not node.has_signal(signal_name):
		return false

	var sig: Signal = Signal(node, signal_name)
	var err: int = sig.connect(_make_watch_callable(signal_name, node_path), CONNECT_REFERENCE_COUNTED)
	if err != OK:
		push_warning("XebugSignalViz: Failed to connect to %s::%s (err=%d)" % [node_path, signal_name, err])
		return false

	_watched_signals[key] = {
		"node_path": node_path,
		"signal_name": signal_name,
		"node_ref": weakref(node),
		"count": 0,
		"last_args": ""
	}
	_render_display()
	return true


func _make_watch_callable(signal_name: String, node_path: String) -> Callable:
	return func(
		_arg1: Variant = null, _arg2: Variant = null, _arg3: Variant = null,
		_arg4: Variant = null, _arg5: Variant = null
	) -> void:
		_on_watched_emission(signal_name, node_path)


func _unwatch_signal(node_path: String, signal_name: String) -> bool:
	var key: String = _watch_key(node_path, signal_name)
	var watch: Dictionary = _watched_signals.get(key, {})
	if watch.is_empty():
		return false
	var node_ref: WeakRef = watch.get("node_ref") as WeakRef
	if node_ref != null:
		var node: Node = node_ref.get_ref() as Node
		if node != null and node.has_signal(signal_name):
			var sig: Signal = Signal(node, signal_name)
			sig.disconnect(_make_watch_callable(signal_name, node_path))
	_watched_signals.erase(key)
	_render_display()
	return true


func _unwatch_all() -> void:
	for key: String in _watched_signals.keys():
		var watch: Dictionary = _watched_signals[key]
		var node_path: String = String(watch.get("node_path", ""))
		var signal_name: String = String(watch.get("signal_name", ""))
		_unwatch_signal(node_path, signal_name)
	_watched_signals.clear()


func _collect_watched_by_path(node_path: String) -> Array[String]:
	var result: Array[String] = []
	var prefix: String = "%s::" % node_path
	for key: String in _watched_signals:
		if key.begins_with(prefix):
			result.append(key.trim_prefix(prefix))
	return result


# ── Scan helpers ────────────────────────────────────────────────────


func _scan_node_signals(node: Node) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var signal_list: Array[Dictionary] = node.get_signal_list()
	for sig_def: Dictionary in signal_list:
		var sig_name: String = String(sig_def.get("name", ""))
		var conn_list: Array[Dictionary] = node.get_signal_connection_list(sig_name)
		var inbound: Array[Dictionary] = node.get_incoming_connections()
		result.append({
			"name": sig_name,
			"args": _format_signal_args(sig_def.get("args", [])),
			"outgoing_count": conn_list.size(),
			"outgoing": conn_list,
			"incoming": _filter_incoming_for_signal(inbound, sig_name)
		})
	return result


func _filter_incoming_for_signal(incoming: Array[Dictionary], signal_name: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for conn: Dictionary in incoming:
		var source_signal: String = String(conn.get("signal", ""))
		if source_signal == signal_name:
			result.append(conn)
	return result


func _scan_tree(node: Node, depth: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var signal_list: Array[Dictionary] = node.get_signal_list()
	var node_path: String = node.get_path() as String
	var node_type: String = node.get_class()

	var signal_summary: Array[Dictionary] = []
	for sig_def: Dictionary in signal_list:
		var sig_name: String = String(sig_def.get("name", ""))
		var conn_list: Array[Dictionary] = node.get_signal_connection_list(sig_name)
		signal_summary.append({
			"name": sig_name,
			"arg_count": conn_list.size()
		})

	var inbound_count: int = node.get_incoming_connections().size()

	result.append({
		"path": node_path,
		"type": node_type,
		"depth": depth,
		"signal_count": signal_list.size(),
		"signals": signal_summary,
		"incoming_connections": inbound_count
	})

	for child: Node in node.get_children():
		result.append_array(_scan_tree(child, depth + 1))

	return result


# ── Command Handlers ────────────────────────────────────────────────


## Lists all signals on a node.
func _cmd_list(args: PackedStringArray) -> Dictionary:
	var node: Node = _resolve_node(args, 0)
	var node_path: String = node.get_path() as String
	var signal_list: Array[Dictionary] = node.get_signal_list()

	var console: XebugConsole = XebugConsole.peek_instance()
	if console == null:
		return {"ok": false, "command": "signal.list", "message": "Console not available."}

	if signal_list.is_empty():
		console.append_output_line("No signals on %s" % node_path)
		return {"ok": true, "command": "signal.list", "message": "No signals found on %s." % node_path}

	console.append_output_line("[b]Signals on %s[/b] (%s)" % [node_path, node.get_class()])
	for sig_def: Dictionary in signal_list:
		var sig_name: String = String(sig_def.get("name", ""))
		var args_str: String = _format_signal_args(sig_def.get("args", []))
		var conn_count: int = node.get_signal_connection_list(sig_name).size()
		if args_str.is_empty():
			console.append_output_line("  [color=yellow]%s[/color] ([color=gray]%d connections[/color])" % [sig_name, conn_count])
		else:
			console.append_output_line("  [color=yellow]%s[/color](%s) ([color=gray]%d connections[/color])" % [sig_name, args_str, conn_count])

	return {"ok": true, "command": "signal.list", "message": "Listed %d signals on %s." % [signal_list.size(), node_path]}


## Shows detailed info about a specific signal.
func _cmd_info(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "command": "signal.info", "message": "Usage: signal.info <signal_name> [node_path]"}
	var signal_name: String = args[0]
	var node: Node = _resolve_node(args, 1)
	var node_path: String = node.get_path() as String

	if not node.has_signal(signal_name):
		return {"ok": false, "command": "signal.info", "message": "Signal '%s' not found on %s." % [signal_name, node_path]}

	var console: XebugConsole = XebugConsole.peek_instance()
	if console == null:
		return {"ok": false, "command": "signal.info", "message": "Console not available."}

	var signal_list: Array[Dictionary] = node.get_signal_list()
	var sig_def: Dictionary = {}
	for s: Dictionary in signal_list:
		if String(s.get("name", "")) == signal_name:
			sig_def = s
			break

	var args_str: String = _format_signal_args(sig_def.get("args", []))
	var conn_list: Array[Dictionary] = node.get_signal_connection_list(signal_name)

	console.append_output_line("[b]Signal:[/b] [color=yellow]%s%s[/color] on %s (%s)" % [signal_name, "(" + args_str + ")" if not args_str.is_empty() else "", node_path, node.get_class()])
	console.append_output_line("  [b]Connections:[/b] %d" % conn_list.size())
	for conn: Dictionary in conn_list:
		var cb: Callable = conn.get("callable") as Callable
		var flags: int = int(conn.get("flags", 0))
		console.append_output_line("    -> %s [%s]" % [_format_callable(cb), _format_connection_flags(flags)])

	var watched_key: String = _watch_key(node_path, signal_name)
	if _watched_signals.has(watched_key):
		var count: int = int(_watched_signals[watched_key].get("count", 0))
		console.append_output_line("  [b]Watched:[/b] yes (%d emissions)" % count)

	return {"ok": true, "command": "signal.info", "message": "Signal info for %s on %s." % [signal_name, node_path]}


## Lists connections bound to a signal.
func _cmd_connections(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "command": "signal.connections", "message": "Usage: signal.connections <signal_name> [node_path]"}
	var signal_name: String = args[0]
	var node: Node = _resolve_node(args, 1)
	var node_path: String = node.get_path() as String

	if not node.has_signal(signal_name):
		return {"ok": false, "command": "signal.connections", "message": "Signal '%s' not found on %s." % [signal_name, node_path]}

	var console: XebugConsole = XebugConsole.peek_instance()
	if console == null:
		return {"ok": false, "command": "signal.connections", "message": "Console not available."}

	var conn_list: Array[Dictionary] = node.get_signal_connection_list(signal_name)

	if conn_list.is_empty():
		console.append_output_line("No connections for %s on %s." % [signal_name, node_path])
		return {"ok": true, "command": "signal.connections", "message": "No connections for %s." % signal_name}

	console.append_output_line("[b]%s[/b] connections on %s:" % [signal_name, node_path])
	for i: int in range(conn_list.size()):
		var conn: Dictionary = conn_list[i]
		var cb: Callable = conn.get("callable") as Callable
		var flags: int = int(conn.get("flags", 0))
		console.append_output_line("  [%d] %s [color=gray]%s[/color]" % [i, _format_callable(cb), _format_connection_flags(flags)])

	var incoming: Array[Dictionary] = node.get_incoming_connections()
	var has_inbound: bool = false
	for inc: Dictionary in incoming:
		if String(inc.get("signal", "")) == signal_name:
			has_inbound = true
			break
	if has_inbound:
		console.append_output_line("  [color=green](has incoming connections)[/color]")

	return {"ok": true, "command": "signal.connections", "message": "Found %d connections for %s." % [conn_list.size(), signal_name]}


## Lists incoming signal connections to a node.
func _cmd_incoming(args: PackedStringArray) -> Dictionary:
	var node: Node = _resolve_node(args, 0)
	var node_path: String = node.get_path() as String
	var incoming: Array[Dictionary] = node.get_incoming_connections()

	var console: XebugConsole = XebugConsole.peek_instance()
	if console == null:
		return {"ok": false, "command": "signal.incoming", "message": "Console not available."}

	if incoming.is_empty():
		console.append_output_line("No incoming connections to %s (%s)." % [node_path, node.get_class()])
		return {"ok": true, "command": "signal.incoming", "message": "No incoming connections to %s." % node_path}

	console.append_output_line("[b]Incoming connections to %s[/b] (%s):" % [node_path, node.get_class()])
	for conn: Dictionary in incoming:
		var signal_name: String = String(conn.get("signal", "?"))
		var source_id: int = int(conn.get("id", -1))
		var source: Object = instance_from_id(source_id) as Object
		var source_path: String = "?"
		if source is Node:
			source_path = (source as Node).get_path() as String
		elif source != null:
			source_path = str(source)
		var cb: Callable = conn.get("callable") as Callable
		console.append_output_line("  [color=yellow]%s[/color] <- [color=white]%s[/color] [color=gray]-> %s[/color]" % [signal_name, source_path, _format_callable(cb)])

	return {"ok": true, "command": "signal.incoming", "message": "Found %d incoming connections." % incoming.size()}


## Recursively scans a node tree for all signals and connections.
func _cmd_scan(args: PackedStringArray) -> Dictionary:
	var node: Node = _resolve_node(args, 0)
	var node_path: String = node.get_path() as String
	var tree: Array[Dictionary] = _scan_tree(node, 0)

	var console: XebugConsole = XebugConsole.peek_instance()
	if console == null:
		return {"ok": false, "command": "signal.scan", "message": "Console not available."}

	var total_signals: int = 0
	var total_incoming: int = 0
	var node_count: int = tree.size()

	for entry: Dictionary in tree:
		total_signals += int(entry.get("signal_count", 0))
		total_incoming += int(entry.get("incoming_connections", 0))

	console.append_output_line("[b]Signal Scan: %s[/b]" % node_path)
	console.append_output_line("  Nodes: %d, Total signals: %d, Total incoming connections: %d" % [node_count, total_signals, total_incoming])
	console.append_output_line("")
	for entry: Dictionary in tree:
		var indent: String = "  ".repeat(int(entry.get("depth", 0)))
		var path_str: String = String(entry.get("path", "?"))
		var type_str: String = String(entry.get("type", "?"))
		var sig_count: int = int(entry.get("signal_count", 0))
		var inc_count: int = int(entry.get("incoming_connections", 0))
		var sig_list: Array[Dictionary] = entry.get("signals", [])
		if sig_count == 0 and inc_count == 0:
			continue
		console.append_output_line("%s[color=white]%s[/color] [color=gray](%s)[/color] [color=yellow]%d signals[/color]" % [indent, path_str, type_str, sig_count])
		for sig: Dictionary in sig_list:
			console.append_output_line("%s  [color=yellow]%s[/color] [color=gray](%d conn)[/color]" % [indent, String(sig.get("name", "?")), int(sig.get("arg_count", 0))])
		if inc_count > 0:
			console.append_output_line("%s  [color=green]%d incoming[/color]" % [indent, inc_count])

	return {"ok": true, "command": "signal.scan",
		"message": "Scanned %d nodes, %d signals, %d incoming connections." % [node_count, total_signals, total_incoming]}


## Watches a signal for live emissions.
func _cmd_watch(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "command": "signal.watch", "message": "Usage: signal.watch <signal_name> [node_path]"}
	var signal_name: String = args[0]
	var node: Node = _resolve_node(args, 1)
	var node_path: String = node.get_path() as String

	if _watch_signal(node, signal_name):
		_set_viz_open(true)
		return {"ok": true, "command": "signal.watch", "message": "Watching %s on %s." % [signal_name, node_path]}
	else:
		var key: String = _watch_key(node_path, signal_name)
		if _watched_signals.has(key):
			return {"ok": true, "command": "signal.watch", "message": "Already watching %s on %s." % [signal_name, node_path]}
		return {"ok": false, "command": "signal.watch", "message": "Signal '%s' not found on %s." % [signal_name, node_path]}


## Stops watching a signal. Use '*' to unwatch all.
func _cmd_unwatch(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "command": "signal.unwatch", "message": "Usage: signal.unwatch <signal_name|*> [node_path]"}
	var signal_name: String = args[0]
	var node: Node = _resolve_node(args, 1)
	var node_path: String = node.get_path() as String

	if signal_name == "*":
		var names: Array[String] = _collect_watched_by_path(node_path)
		if names.is_empty():
			return {"ok": true, "command": "signal.unwatch", "message": "No watched signals on %s." % node_path}
		for name: String in names:
			_unwatch_signal(node_path, name)
		return {"ok": true, "command": "signal.unwatch", "message": "Unwatched %d signals on %s." % [names.size(), node_path]}

	if _unwatch_signal(node_path, signal_name):
		return {"ok": true, "command": "signal.unwatch", "message": "Unwatched %s on %s." % [signal_name, node_path]}
	else:
		return {"ok": false, "command": "signal.unwatch", "message": "Not watching %s on %s." % [signal_name, node_path]}


## Lists all currently watched signals.
func _cmd_watching(_args: PackedStringArray) -> Dictionary:
	var console: XebugConsole = XebugConsole.peek_instance()
	if console == null:
		return {"ok": false, "command": "signal.watching", "message": "Console not available."}

	if _watched_signals.is_empty():
		console.append_output_line("No signals being watched.")
		return {"ok": true, "command": "signal.watching", "message": "No signals watched."}

	console.append_output_line("[b]Watched Signals[/b] (%d):" % _watched_signals.size())
	for watch_key: String in _watched_signals:
		var watch: Dictionary = _watched_signals[watch_key]
		var count: int = int(watch.get("count", 0))
		var np: String = String(watch.get("node_path", "?"))
		var sn: String = String(watch.get("signal_name", "?"))
		console.append_output_line("  [color=cyan]%s[/color] @ [color=white]%s[/color] [color=gray](%d emissions)[/color]" % [sn, np, count])

	return {"ok": true, "command": "signal.watching", "message": "%d signals watched." % _watched_signals.size()}


# ── Static Audit Commands ───────────────────────────────────────────


func _ensure_extractor() -> SignalSourceTools:
	if _extractor == null:
		_extractor = SignalSourceTools.new()
	return _extractor


func _get_cached_audit() -> Dictionary:
	if _audit_cache_valid:
		return _audit_cache
	var ext: SignalSourceTools = _ensure_extractor()
	var scan: Dictionary = ext.scan_project()
	var auditor: SignalHealthAudit = SignalHealthAudit.new()
	_audit_cache = auditor.audit(scan)
	_audit_cache_valid = true
	return _audit_cache


## Scans project files and reports signal audit results.
func _cmd_audit(args: PackedStringArray) -> Dictionary:
	var console: XebugConsole = XebugConsole.peek_instance()
	if console == null:
		return {"ok": false, "command": "signal.audit", "message": "Console not available."}

	var ext: SignalSourceTools = _ensure_extractor()
	var scan: Dictionary
	if args.is_empty():
		scan = ext.scan_project()
	else:
		scan = ext.scan_directory(args[0], true)

	var auditor: SignalHealthAudit = SignalHealthAudit.new()
	var report: Dictionary = auditor.audit(scan)
	_audit_cache = report
	_audit_cache_valid = true

	var summary: Dictionary = report.get("summary", {})

	console.append_output_line("[b]Signal Audit Report[/b]")
	console.append_output_line("  Files scanned: %d | Signals: %d | Connections: %d | Emits: %d" % [
		int(summary.get("files_scanned", 0)),
		int(summary.get("total_signals", 0)),
		int(summary.get("total_connections", 0)),
		int(summary.get("total_emits", 0))
	])

	var healthy: Array = report.get("healthy", [])
	var orphaned: Array = report.get("orphaned", [])
	var broken: Array = report.get("broken", [])

	if not healthy.is_empty():
		console.append_output_line("\n[color=green][b]Healthy[/b] (%d):[/color]" % healthy.size())
		for entry: Dictionary in healthy:
			console.append_output_line("  [color=green]%s[/color] [color=gray](%d connections, %d emits)[/color]" % [
				String(entry.get("signal_name", "?")),
				int(entry.get("connection_count", 0)),
				int(entry.get("emit_count", 0))
			])

	if not orphaned.is_empty():
		console.append_output_line("\n[color=yellow][b]Orphaned[/b] (%d):[/color]" % orphaned.size())
		for entry: Dictionary in orphaned:
			var decls: Array = entry.get("declared_in", [])
			var locations: Array[String] = []
			for d: Dictionary in decls:
				locations.append("%s:%d" % [String(d.get("file", "?")), int(d.get("line", 0))])
			console.append_output_line("  [color=yellow]%s[/color] [color=gray]— %s[/color] — %s" % [
				String(entry.get("signal_name", "?")),
				String(entry.get("reason", "")),
				", ".join(locations)
			])

	if not broken.is_empty():
		console.append_output_line("\n[color=red][b]Broken[/b] (%d):[/color]" % broken.size())
		for entry: Dictionary in broken:
			if entry.has("reason") and entry.has("file"):
				console.append_output_line("  [color=red]%s[/color] @ %s:%d → [color=red]%s[/color] — %s" % [
					String(entry.get("signal_name", "?")),
					String(entry.get("file", "?")),
					int(entry.get("line", 0)),
					String(entry.get("target_method", "?")),
					String(entry.get("reason", ""))
				])

	return {"ok": true, "command": "signal.audit",
		"message": "Audited %d files. %d healthy, %d orphaned, %d broken." % [
			int(summary.get("files_scanned", 0)),
			int(summary.get("total_healthy", 0)),
			int(summary.get("total_orphaned", 0)),
			int(summary.get("total_broken", 0))
		]}


## Lists only orphaned signals (declared but never used).
func _cmd_orphans(_args: PackedStringArray) -> Dictionary:
	var console: XebugConsole = XebugConsole.peek_instance()
	if console == null:
		return {"ok": false, "command": "signal.orphans", "message": "Console not available."}

	var report: Dictionary = _get_cached_audit()
	var orphaned: Array = report.get("orphaned", [])

	if orphaned.is_empty():
		console.append_output_line("[color=green]No orphaned signals found.[/color]")
		return {"ok": true, "command": "signal.orphans", "message": "No orphaned signals."}

	console.append_output_line("[b]Orphaned Signals[/b] (%d):" % orphaned.size())
	for entry: Dictionary in orphaned:
		var decls: Array = entry.get("declared_in", [])
		var locations: Array[String] = []
		for d: Dictionary in decls:
			locations.append("%s:%d" % [String(d.get("file", "?")), int(d.get("line", 0))])
		console.append_output_line("  [color=yellow]%s[/color] — %s — %s" % [
			String(entry.get("signal_name", "?")),
			String(entry.get("reason", "")),
			", ".join(locations)
		])

	return {"ok": true, "command": "signal.orphans", "message": "%d orphaned signals." % orphaned.size()}


## Traces a specific signal across all scanned files.
func _cmd_verify(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "command": "signal.verify", "message": "Usage: signal.verify <signal_name>"}

	var signal_name: String = args[0]
	var console: XebugConsole = XebugConsole.peek_instance()
	if console == null:
		return {"ok": false, "command": "signal.verify", "message": "Console not available."}

	var ext: SignalSourceTools = _ensure_extractor()
	var scan: Dictionary = ext.scan_project()
	var auditor: SignalHealthAudit = SignalHealthAudit.new()
	var trace: Dictionary = auditor.trace_signal(signal_name, scan)

	var declared: Array = trace.get("declared_in", [])
	var connected: Array = trace.get("connected_from", [])
	var emitted: Array = trace.get("emitted_from", [])

	console.append_output_line("[b]Signal Trace:[/b] [color=cyan]%s[/color]" % signal_name)

	if declared.is_empty():
		console.append_output_line("  [color=red]Not declared in any scanned file.[/color]")
	else:
		console.append_output_line("  [b]Declared in:[/b]")
		for d: Dictionary in declared:
			console.append_output_line("    %s:%d %s" % [
				String(d.get("file", "?")),
				int(d.get("line", 0)),
				"(%s)" % String(d.get("params", "")) if not String(d.get("params", "")).is_empty() else ""
			])

	if not connected.is_empty():
		console.append_output_line("  [b]Connected from:[/b]")
		for c: Dictionary in connected:
			console.append_output_line("    [color=green]%s:%d[/color] → %s" % [
				String(c.get("file", "?")),
				int(c.get("line", 0)),
				String(c.get("target_method", "?"))
			])

	if not emitted.is_empty():
		console.append_output_line("  [b]Emitted from:[/b]")
		for e: Dictionary in emitted:
			var method: String = "emit_signal()" if bool(e.get("is_emit_signal", false)) else ".emit()"
			console.append_output_line("    [color=orange]%s:%d[/color] [color=gray](%s)[/color]" % [
				String(e.get("file", "?")),
				int(e.get("line", 0)),
				method
			])

	return {"ok": true, "command": "signal.verify",
		"message": "Traced %s: %d decls, %d connections, %d emits." % [
			signal_name, declared.size(), connected.size(), emitted.size()
		]}


# ── Canvas View Command ──────────────────────────────────────────────


## Opens the zoomable signal visualization canvas with project tree overlay.
func _cmd_viz(_args: PackedStringArray) -> Dictionary:
	if _viz_canvas == null:
		return {"ok": false, "command": "signal.viz", "message": "Canvas not initialized."}

	_set_viz_open(not _viz_open)

	if _viz_open:
		var scan: Dictionary = _get_cached_scan()
		var tree: Dictionary = _build_filesystem_tree(scan)
		_viz_canvas.set_tree_data(tree)
		var audit: Dictionary = _get_cached_audit()
		_viz_canvas.set_signal_data(audit, scan)

	return {"ok": true, "command": "signal.viz",
		"message": "Canvas %s." % ("opened" if _viz_open else "closed")}


func _get_cached_scan() -> Dictionary:
	var ext: SignalSourceTools = _ensure_extractor()
	return ext.scan_project()


func _build_filesystem_tree(scan: Dictionary) -> Dictionary:
	var root: Dictionary = {
		"name": "res://",
		"path": "res://",
		"is_dir": true,
		"is_file": false,
		"file_type": "",
		"children": [],
		"signal_count": 0,
		"connection_count": 0
	}

	var path_to_node: Dictionary = {"res://": root}

	for file_scan: Dictionary in scan.get("files", []):
		var file_path: String = String(file_scan.get("path", ""))
		if file_path.is_empty():
			continue
		var rel: String = file_path.trim_prefix("res://")

		var decl_count: int = file_scan.get("declared", []).size()
		var conn_count: int = file_scan.get("connections", []).size()
		var file_type: String = String(file_scan.get("type", ""))

		_ensure_path(root, path_to_node, rel, decl_count, conn_count, file_type)

	return root


func _ensure_path(root: Dictionary, cache: Dictionary, rel_path: String, sig_count: int, conn_count: int, file_type: String) -> void:
	var parts: PackedStringArray = rel_path.split("/", false)
	var current: Dictionary = root
	var built_path: String = "res://"

	for i: int in range(parts.size()):
		var part: String = parts[i]
		built_path = "%s%s%s" % [built_path, "" if built_path.ends_with("/") else "/", part]
		var is_last: bool = i == parts.size() - 1

		if is_last:
			var file_node: Dictionary = {
				"name": part,
				"path": built_path,
				"is_dir": false,
				"is_file": true,
				"file_type": file_type,
				"children": [],
				"signal_count": sig_count,
				"connection_count": conn_count
			}
			current["children"].append(file_node)
			cache[built_path] = file_node
		else:
			if not cache.has(built_path):
				var dir_node: Dictionary = {
					"name": part,
					"path": built_path,
					"is_dir": true,
					"is_file": false,
					"file_type": "",
					"children": [],
					"signal_count": 0,
					"connection_count": 0
				}
				current["children"].append(dir_node)
				cache[built_path] = dir_node
			current = cache[built_path]
