## Multiplayer network monitor for Xebug.
##
## [XebugNetworkMonitor] is a lazy singleton that tracks multiplayer peer events,
## provides an overlay displaying connection status, and logs RPC activity.
## It registers five commands with [XebugConsole]: [code]net.toggle[/code],
## [code]net.snapshot[/code], [code]net.clear[/code], [code]net.status[/code],
## [code]net.log[/code].
class_name XebugNetworkMonitor
extends XebugModule

## Emitted when the network monitor overlay opens.
signal net_monitor_opened()
## Emitted when the network monitor overlay closes.
signal net_monitor_closed()


func _init() -> void:
	module_name = "XebugNetworkMonitor"
	module_version = "1.0.0"
	module_author = "Xebug"
	module_description = "Multiplayer network monitor tracking peer events, connection status, and RPC activity."

const NET_LAYER_DEFAULT: int = 305
const MAX_EVENT_ENTRIES: int = 200

var _net_layer_value: int = NET_LAYER_DEFAULT

static var _instance_ref: Node = null
static var _instantiation_in_progress: bool = false

var _net_layer: CanvasLayer = null
var _net_panel: PanelContainer = null
var _display_label: RichTextLabel = null

var _net_open: bool = false
var _event_buffer: Array[Dictionary] = []
var _multiplayer_connected: bool = false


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
	var self_script: GDScript = load("res://addons/xebug_command_console/xebug_network_monitor.gd")
	var new_instance: Node = self_script.new()
	new_instance.name = "XebugNetworkMonitor"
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


func _ready() -> void:
	_instance_ref = self
	super._ready()
	_connect_multiplayer_signals()
	_instantiation_in_progress = false


func _exit_tree() -> void:
	_disconnect_multiplayer_signals()
	if _instance_ref == self:
		_instance_ref = null
	_instantiation_in_progress = false
	super._exit_tree()


func _connect_multiplayer_signals() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var mp: MultiplayerAPI = tree.get_multiplayer()
	if mp == null:
		return
	if not mp.connected_to_server.is_connected(_on_connected_to_server):
		mp.connected_to_server.connect(_on_connected_to_server)
	if not mp.connection_failed.is_connected(_on_connection_failed):
		mp.connection_failed.connect(_on_connection_failed)
	if not mp.server_disconnected.is_connected(_on_server_disconnected):
		mp.server_disconnected.connect(_on_server_disconnected)
	if not mp.peer_connected.is_connected(_on_peer_connected):
		mp.peer_connected.connect(_on_peer_connected)
	if not mp.peer_disconnected.is_connected(_on_peer_disconnected):
		mp.peer_disconnected.connect(_on_peer_disconnected)


func _disconnect_multiplayer_signals() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var mp: MultiplayerAPI = tree.get_multiplayer()
	if mp == null:
		return
	if mp.connected_to_server.is_connected(_on_connected_to_server):
		mp.connected_to_server.disconnect(_on_connected_to_server)
	if mp.connection_failed.is_connected(_on_connection_failed):
		mp.connection_failed.disconnect(_on_connection_failed)
	if mp.server_disconnected.is_connected(_on_server_disconnected):
		mp.server_disconnected.disconnect(_on_server_disconnected)
	if mp.peer_connected.is_connected(_on_peer_connected):
		mp.peer_connected.disconnect(_on_peer_connected)
	if mp.peer_disconnected.is_connected(_on_peer_disconnected):
		mp.peer_disconnected.disconnect(_on_peer_disconnected)


func _add_event(etype: String, message: String) -> void:
	var entry: Dictionary = {
		"type": etype,
		"message": message,
		"timestamp": Time.get_time_string_from_system(),
		"frame": Engine.get_process_frames()
	}
	_event_buffer.append(entry)
	if _event_buffer.size() > MAX_EVENT_ENTRIES:
		_event_buffer.remove_at(0)
	_render_events()


func _on_connected_to_server() -> void:
	_multiplayer_connected = true
	_add_event("CONNECT", "Connected to server.")


func _on_connection_failed() -> void:
	_multiplayer_connected = false
	_add_event("FAIL", "Connection failed.")


func _on_server_disconnected() -> void:
	_multiplayer_connected = false
	_add_event("DISCONNECT", "Disconnected from server.")


func _on_peer_connected(id: int) -> void:
	_add_event("PEER+", "Peer %d joined." % id)


func _on_peer_disconnected(id: int) -> void:
	_add_event("PEER-", "Peer %d left." % id)


func _register_commands() -> void:
	register_command("net.toggle", Callable(self, "_cmd_toggle"),
		"Shows or hides the network monitor overlay.",
		"net.toggle")
	register_command("net.snapshot", Callable(self, "_cmd_snapshot"),
		"Dumps recent network events to the console output.",
		"net.snapshot [count]")
	register_command("net.clear", Callable(self, "_cmd_clear"),
		"Clears the network event buffer.",
		"net.clear")
	register_command("net.status", Callable(self, "_cmd_status"),
		"Shows the current multiplayer and connection status.",
		"net.status")
	register_command("net.log", Callable(self, "_cmd_log"),
		"Manually logs a network event. Usage: net.log <rpc|custom> <message...>",
		"net.log <type> <message>")


func _build_ui() -> void:
	_net_layer = CanvasLayer.new()
	_net_layer.name = "XebugNetworkMonitorLayer"
	_net_layer.layer = _net_layer_value
	_net_layer.hide()
	add_child(_net_layer)

	_net_panel = PanelContainer.new()
	_net_panel.name = "NetworkPanel"
	_net_panel.anchor_left = 0.60
	_net_panel.anchor_top = 0.46
	_net_panel.anchor_right = 0.98
	_net_panel.anchor_bottom = 0.96
	_net_panel.offset_left = 0
	_net_panel.offset_top = 0
	_net_panel.offset_right = 0
	_net_panel.offset_bottom = 0
	_net_layer.add_child(_net_panel)

	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.05, 0.08, 0.05, 0.92)
	_net_panel.add_theme_stylebox_override("panel", panel_style)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_bottom", 4)
	_net_panel.add_child(margin)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 4)
	margin.add_child(root_vbox)

	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	root_vbox.add_child(title_row)

	var title_label: Label = Label.new()
	title_label.text = "[b]Network Monitor[/b]"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title_label)

	var status_label: Label = Label.new()
	status_label.text = "Pending..."
	title_row.add_child(status_label)

	var close_btn: Button = Button.new()
	close_btn.text = "\u2715"
	close_btn.tooltip_text = "Close network monitor"
	close_btn.pressed.connect(func() -> void: _set_net_open(false))
	title_row.add_child(close_btn)

	_display_label = RichTextLabel.new()
	_display_label.fit_content = false
	_display_label.custom_minimum_size = Vector2(0, 500)
	_display_label.scroll_following = true
	_display_label.bbcode_enabled = true
	root_vbox.add_child(_display_label)


func _set_net_open(value: bool) -> void:
	_net_open = value
	if _net_layer != null:
		_net_layer.visible = _net_open
	if _net_open:
		net_monitor_opened.emit()
		_render_events()
	else:
		net_monitor_closed.emit()


func _render_events() -> void:
	if _display_label == null:
		return

	if _event_buffer.is_empty():
		_display_label.text = "[color=gray]No network events yet.[/color]"
		return

	var lines: Array[String] = []
	for entry: Dictionary in _event_buffer:
		var etype: String = String(entry.get("type", ""))
		var message: String = String(entry.get("message", "")).replace("[", "[lb]").replace("]", "[rb]")
		var timestamp: String = String(entry.get("timestamp", ""))
		var color: String = "white"
		match etype:
			"CONNECT": color = "green"
			"FAIL": color = "red"
			"DISCONNECT": color = "orange"
			"PEER+": color = "green"
			"PEER-": color = "yellow"
			"RPC": color = "cyan"
		lines.append("[color=%s][%s][/color] [color=gray]%s[/color] %s" % [color, etype, timestamp, message])

	_display_label.text = "\n".join(lines)


# ── Command Handlers ────────────────────────────────────────────────


## Toggles the network monitor overlay.
func _cmd_toggle(_args: PackedStringArray) -> Dictionary:
	_set_net_open(not _net_open)
	var action: String = "opened" if _net_open else "closed"
	return {"ok": true, "command": "net.toggle", "message": "Network monitor %s." % action}


## Dumps recent network events to the console.
func _cmd_snapshot(args: PackedStringArray) -> Dictionary:
	var count: int = min(_event_buffer.size(), 20)
	if not args.is_empty():
		count = clampi(int(args[0]), 1, min(_event_buffer.size(), 100))
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "command": "net.snapshot", "message": "Console not available."}
	var start: int = maxi(_event_buffer.size() - count, 0)
	for i in range(start, _event_buffer.size()):
		var entry: Dictionary = _event_buffer[i]
		var etype: String = String(entry.get("type", "?"))
		var message: String = String(entry.get("message", ""))
		console.append_output_line("[color=gray][%s][/color] %s" % [etype, message])
	return {"ok": true, "command": "net.snapshot",
		"message": "Dumped %d network events to console." % count}


## Clears the network event buffer.
func _cmd_clear(_args: PackedStringArray) -> Dictionary:
	var count: int = _event_buffer.size()
	_event_buffer.clear()
	_render_events()
	return {"ok": true, "command": "net.clear", "message": "Cleared %d network events." % count}


## Shows the current multiplayer status.
func _cmd_status(_args: PackedStringArray) -> Dictionary:
	var tree: SceneTree = get_tree()
	if tree == null:
		return {"ok": false, "command": "net.status", "message": "Scene tree not available."}
	var mp: MultiplayerAPI = tree.get_multiplayer()
	if mp == null:
		return {"ok": true, "command": "net.status",
			"message": "No MultiplayerAPI instance. Multiplayer not configured."}
	var mp_connected: bool = mp.has_multiplayer_peer()
	var peer_count: int = 0
	if mp_connected:
		var peer: MultiplayerPeer = mp.multiplayer_peer
		if peer != null:
			peer_count = peer.get_unique_id()  # This gives the local peer ID, not count
	var status: String = "Multiplayer: %s | Connected: %s | Events buffered: %d" % [
		"active" if mp_connected else "inactive",
		"yes" if _multiplayer_connected else "no",
		_event_buffer.size()
	]
	return {"ok": true, "command": "net.status", "message": status}


## Manually logs a network event.
func _cmd_log(args: PackedStringArray) -> Dictionary:
	if args.size() < 2:
		return {"ok": false, "command": "net.log",
			"message": "Usage: net.log <type> <message...>"}
	var etype: String = args[0].to_upper()
	var msg_parts: Array[String] = []
	for i in range(1, args.size()):
		msg_parts.append(args[i])
	_add_event(etype, " ".join(msg_parts))
	return {"ok": true, "command": "net.log", "message": "Logged %s event." % etype}
