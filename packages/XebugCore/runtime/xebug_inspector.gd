## Runtime scene tree inspector companion for Xebug.
##
## [XebugInspector] is a lazy singleton that provides a collapsible tree overlay
## showing the live scene hierarchy. Selecting a node displays its properties.
## It registers three commands with [XebugConsole]: [code]inspect.scene[/code],
## [code]inspect.path[/code], and [code]inspect.property[/code].
class_name XebugInspector
extends XebugModule

## Emitted when the inspector overlay opens.
signal inspector_opened()
## Emitted when the inspector overlay closes.
signal inspector_closed()
## Emitted when a node is selected in the tree.
signal node_selected(node_path: String)

const INSPECTOR_LAYER_DEFAULT: int = 301
const MAX_DISPLAY_NODES: int = 1000
const REFRESH_INTERVAL: float = 1.0
const MAX_PROPERTY_VALUE_LENGTH: int = 200

## Escapes BBCode special characters to prevent injection.
static func _bbcode_escape(text: String) -> String:
	return text.replace("[", "[lb]").replace("]", "[rb]")

var _inspector_layer_value: int = INSPECTOR_LAYER_DEFAULT

static var _instance_ref: XebugInspector = null
static var _instantiation_in_progress: bool = false

var _inspector_layer: CanvasLayer = null
var _inspector_panel: PanelContainer = null
var _scene_tree_widget: Tree = null
var _path_display: Label = null
var _property_display: RichTextLabel = null
var _method_input: LineEdit = null

var _inspector_open: bool = false
var _refresh_timer: Timer = null
var _populated_node_count: int = 0

var _last_selected_path: String = ""
var _edit_history: Array[Dictionary] = []


static func instance():
	var live_instance: XebugInspector = peek_instance()
	if live_instance != null:
		return live_instance

	if _instantiation_in_progress:
		return null

	var scene_tree: SceneTree = Engine.get_main_loop() as SceneTree
	if scene_tree == null or scene_tree.root == null:
		return null

	_instantiation_in_progress = true
	var new_instance: Node = XebugInspector.new()
	new_instance.name = "XebugInspector"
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


func _init() -> void:
	module_name = "XebugInspector"
	module_version = "1.0.0"
	module_author = "XenoLoaf"
	module_description = "Scene tree browser with property display and method calling."


func _ready() -> void:
	_instance_ref = self
	super._ready()
	_instantiation_in_progress = false


func _exit_tree() -> void:
	_stop_refresh_timer()
	if _instance_ref == self:
		_instance_ref = null
	_instantiation_in_progress = false
	super._exit_tree()


func _register_commands() -> void:
	register_command("inspect.scene", Callable(self, "_cmd_inspect_scene"),
		"Opens the scene inspector tree overlay.",
		"inspect.scene")
	register_command("inspect.path", Callable(self, "_cmd_inspect_path"),
		"Jumps to and selects a specific node by path.",
		"inspect.path <node_path>")
	register_command("inspect.property", Callable(self, "_cmd_inspect_property"),
		"Reads a single property from a node by path.",
		"inspect.property <node_path> <property_name>")
	register_command("inspect.set", Callable(self, "_cmd_inspect_set"),
		"Writes a property on a node. Requires --confirm.",
		"inspect.set <node_path> <property_name> <value> --confirm")
	register_command("inspect.undo", Callable(self, "_cmd_inspect_undo"),
		"Reverts the most recent inspect.set edit.",
		"inspect.undo")
	var console: XebugConsole = XebugConsole.peek_instance()
	if console != null:
		console.set_command_permission("inspect.set", "destructive")


func _cmd_inspect_scene(_args: PackedStringArray) -> Dictionary:
	_set_inspector_open(true)
	return {"ok": true, "command": "inspect.scene", "message": "Scene inspector opened."}


func _cmd_inspect_path(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "command": "inspect.path", "message": "Usage: inspect.path <node_path>"}
	_set_inspector_open(true)
	var target_path: String = args[0]
	var found: bool = _select_node_by_path(target_path)
	if found:
		return {"ok": true, "command": "inspect.path", "message": "Selected node: %s" % target_path}
	return {"ok": false, "command": "inspect.path", "message": "Node not found: %s" % target_path}


func _cmd_inspect_property(args: PackedStringArray) -> Dictionary:
	if args.size() < 2:
		return {"ok": false, "command": "inspect.property", "message": "Usage: inspect.property <node_path> <property_name>"}
	var node_path_str: String = args[0]
	var prop_name: String = args[1]
	var root: Window = _get_scene_root()
	if root == null:
		return {"ok": false, "command": "inspect.property", "message": "Scene tree root not available."}
	var node: Node = root.get_node_or_null(NodePath(node_path_str))
	if node == null:
		return {"ok": false, "command": "inspect.property", "message": "Node not found: %s" % node_path_str}
	if not prop_name in node:
		return {"ok": false, "command": "inspect.property", "message": "Property '%s' not found on %s" % [prop_name, node_path_str]}
	var value: Variant = node.get(prop_name)
	var value_str: String = _format_value(value)
	return {"ok": true, "command": "inspect.property", "message": "%s.%s = %s" % [node_path_str, prop_name, value_str]}


func _cmd_inspect_set(args: PackedStringArray) -> Dictionary:
	if args.size() < 3:
		return {"ok": false, "command": "inspect.set",
			"message": "Usage: inspect.set <node_path> <property_name> <value> --confirm"}
	var node_path_str: String = args[0]
	var prop_name: String = args[1]
	var text: String = ""
	for i: int in range(2, args.size()):
		if not text.is_empty():
			text += " "
		text += args[i]
	var root: Window = _get_scene_root()
	if root == null:
		return {"ok": false, "command": "inspect.set", "message": "Scene tree root not available."}
	var node: Node = root.get_node_or_null(NodePath(node_path_str))
	if node == null:
		return {"ok": false, "command": "inspect.set", "message": "Node not found: %s" % node_path_str}
	if not (prop_name in node):
		return {"ok": false, "command": "inspect.set", "message": "Property '%s' not found on %s" % [prop_name, node_path_str]}
	var old_value: Variant = node.get(prop_name)
	var coerced: Dictionary = _coerce_value(old_value, text)
	if not bool(coerced.get("ok", false)):
		return {"ok": false, "command": "inspect.set", "message": String(coerced.get("error", "Invalid value."))}
	var new_value: Variant = coerced.get("value", null)
	_edit_history.append({
		"instance_id": node.get_instance_id(),
		"property": prop_name,
		"old": old_value,
		"new": new_value,
	})
	if _edit_history.size() > 50:
		_edit_history.pop_front()
	node.set(prop_name, new_value)
	return {"ok": true, "command": "inspect.set",
		"message": "Set %s.%s = %s (was %s)." % [
			node_path_str, prop_name, _format_value(new_value), _format_value(old_value)]}


func _cmd_inspect_undo(_args: PackedStringArray) -> Dictionary:
	if _edit_history.is_empty():
		return {"ok": false, "command": "inspect.undo", "message": "Nothing to undo."}
	var entry: Dictionary = _edit_history.pop_back()
	var node: Object = instance_from_id(int(entry.get("instance_id", 0)))
	if node == null or not is_instance_valid(node) or not (node is Node):
		return {"ok": false, "command": "inspect.undo", "message": "Edited node no longer exists."}
	var prop_name: String = String(entry.get("property", ""))
	var old_value: Variant = entry.get("old", null)
	if not (prop_name in node):
		return {"ok": false, "command": "inspect.undo", "message": "Property no longer exists: %s" % prop_name}
	node.set(prop_name, old_value)
	return {"ok": true, "command": "inspect.undo",
		"message": "Reverted %s to %s." % [prop_name, _format_value(old_value)]}


func _coerce_value(current: Variant, text: String) -> Dictionary:
	var trimmed: String = text.strip_edges()
	match typeof(current):
		TYPE_BOOL:
			var lowered: String = trimmed.to_lower()
			if lowered in ["true", "1", "yes", "on"]:
				return {"ok": true, "value": true}
			if lowered in ["false", "0", "no", "off"]:
				return {"ok": true, "value": false}
			return {"ok": false, "error": "Expected a boolean (true/false)."}
		TYPE_INT:
			if not trimmed.is_valid_int():
				return {"ok": false, "error": "Expected an integer."}
			return {"ok": true, "value": int(trimmed)}
		TYPE_FLOAT:
			if not trimmed.is_valid_float():
				return {"ok": false, "error": "Expected a number."}
			return {"ok": true, "value": float(trimmed)}
		TYPE_STRING:
			return {"ok": true, "value": trimmed}
		TYPE_STRING_NAME:
			return {"ok": true, "value": StringName(trimmed)}
		_:
			var parsed: Variant = str_to_var(trimmed)
			if parsed == null and trimmed != "null":
				return {"ok": false, "error": "Could not parse value for type %s." % type_string(typeof(current))}
			return {"ok": true, "value": parsed}


func _get_scene_root() -> Window:
	var scene_tree: SceneTree = Engine.get_main_loop() as SceneTree
	if scene_tree == null:
		return null
	return scene_tree.root


func _build_ui() -> void:
	if _inspector_layer != null:
		return

	var root: Window = _get_scene_root()
	if root == null:
		return

	_inspector_layer = CanvasLayer.new()
	_inspector_layer.name = "XebugInspectorLayer"
	_inspector_layer.layer = _inspector_layer_value
	add_child(_inspector_layer)

	_inspector_panel = PanelContainer.new()
	_inspector_panel.name = "XebugInspectorPanel"
	_inspector_panel.visible = false
	_inspector_panel.anchor_left = 0.02
	_inspector_panel.anchor_right = 0.98
	_inspector_panel.anchor_top = 0.02
	_inspector_panel.anchor_bottom = 0.98
	_inspector_panel.offset_left = 0
	_inspector_panel.offset_top = 0
	_inspector_panel.offset_right = 0
	_inspector_panel.offset_bottom = 0
	_inspector_layer.add_child(_inspector_panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_inspector_panel.add_child(margin)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 6)
	margin.add_child(root_vbox)

	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(title_row)

	var title_label: Label = Label.new()
	title_label.text = "Scene Inspector"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title_label)

	_path_display = Label.new()
	_path_display.text = ""
	_path_display.mouse_filter = Control.MOUSE_FILTER_PASS
	_path_display.clip_text = true
	title_row.add_child(_path_display)

	var close_button: Button = Button.new()
	close_button.text = "X"
	close_button.tooltip_text = "Close inspector."
	close_button.pressed.connect(_on_close_pressed)
	title_row.add_child(close_button)

	_scene_tree_widget = Tree.new()
	_scene_tree_widget.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scene_tree_widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scene_tree_widget.columns = 2
	_scene_tree_widget.set_column_title(0, "Node")
	_scene_tree_widget.set_column_title(1, "Type")
	_scene_tree_widget.set_column_expand(0, true)
	_scene_tree_widget.set_column_expand(1, false)
	_scene_tree_widget.item_selected.connect(_on_tree_item_selected)
	_scene_tree_widget.allow_reselect = true
	_scene_tree_widget.allow_search = false
	_scene_tree_widget.hide_root = true
	root_vbox.add_child(_scene_tree_widget)

	var separator: HSeparator = HSeparator.new()
	root_vbox.add_child(separator)

	var prop_header: HBoxContainer = HBoxContainer.new()
	root_vbox.add_child(prop_header)

	var prop_label: Label = Label.new()
	prop_label.text = "Properties:"
	prop_header.add_child(prop_label)

	var method_label: Label = Label.new()
	method_label.text = "  |  Call method:"
	prop_header.add_child(method_label)

	_method_input = LineEdit.new()
	_method_input.placeholder_text = "method_name arg1 arg2..."
	_method_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_method_input.text_submitted.connect(_on_method_submitted)
	prop_header.add_child(_method_input)

	_property_display = RichTextLabel.new()
	_property_display.bbcode_enabled = true
	_property_display.custom_minimum_size = Vector2(0, 180)
	_property_display.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_property_display.scroll_following = true
	root_vbox.add_child(_property_display)

	_refresh_timer = Timer.new()
	_refresh_timer.name = "InspectorRefreshTimer"
	_refresh_timer.wait_time = REFRESH_INTERVAL
	_refresh_timer.timeout.connect(_on_refresh_timer_timeout)
	_refresh_timer.one_shot = false
	add_child(_refresh_timer)


func _on_close_pressed() -> void:
	_set_inspector_open(false)


func _set_inspector_open(value: bool) -> void:
	if _inspector_open == value:
		return
	_inspector_open = value
	if _inspector_panel != null:
		_inspector_panel.visible = value
	if _inspector_open:
		_populate_tree()
		_start_refresh_timer()
		inspector_opened.emit()
	else:
		_stop_refresh_timer()
		inspector_closed.emit()


func _toggle_inspector() -> void:
	_set_inspector_open(not _inspector_open)


func _start_refresh_timer() -> void:
	if _refresh_timer != null and not _refresh_timer.is_inside_tree():
		add_child(_refresh_timer)
	if _refresh_timer != null:
		_refresh_timer.start()


func _stop_refresh_timer() -> void:
	if _refresh_timer != null:
		_refresh_timer.stop()


func _on_refresh_timer_timeout() -> void:
	if not _inspector_open:
		_stop_refresh_timer()
		return
	var prev_path: String = _last_selected_path
	_populate_tree()
	if not prev_path.is_empty():
		_select_node_by_path(prev_path)


func _populate_tree() -> void:
	if _scene_tree_widget == null:
		return
	_scene_tree_widget.clear()
	_populated_node_count = 0

	var root: Window = _get_scene_root()
	if root == null:
		return

	var root_item: TreeItem = _scene_tree_widget.create_item()
	root_item.set_text(0, "/root (" + root.name + ")")
	root_item.set_text(1, "Window")
	root_item.set_metadata(0, "/root")
	root_item.set_selectable(0, false)

	_populated_node_count = 1
	var children: Array[Node] = root.get_children()
	for child: Node in children:
		_populate_tree_recursive(root_item, child)


func _populate_tree_recursive(parent_item: TreeItem, node: Node) -> void:
	if _populated_node_count >= MAX_DISPLAY_NODES:
		return
	if not is_instance_valid(node):
		return

	var item: TreeItem = _scene_tree_widget.create_item(parent_item)
	item.set_text(0, node.name)
	item.set_text(1, node.get_class())
	var node_path: NodePath = node.get_path()
	item.set_metadata(0, node_path)
	_populated_node_count += 1

	var children: Array[Node] = node.get_children()
	for child: Node in children:
		_populate_tree_recursive(item, child)


func _on_tree_item_selected() -> void:
	var selected: TreeItem = _scene_tree_widget.get_selected()
	if selected == null:
		return
	var path_data: Variant = selected.get_metadata(0)
	if path_data == null:
		return

	var node_path_str: String = String(path_data)
	_last_selected_path = node_path_str
	_path_display.text = node_path_str
	_display_properties(node_path_str)
	node_selected.emit(node_path_str)


func _select_node_by_path(target_path: String) -> bool:
	if _scene_tree_widget == null:
		return false
	var root: Window = _get_scene_root()
	if root == null:
		return false
	var node: Node = root.get_node_or_null(NodePath(target_path))
	if node == null:
		return false

	_populate_tree()
	var found: TreeItem = _find_tree_item_by_path(_scene_tree_widget.get_root(), target_path)
	if found != null:
		found.select(0)
		_scene_tree_widget.scroll_to_item(found)
		_last_selected_path = target_path
		_path_display.text = target_path
		_display_properties(target_path)
		node_selected.emit(target_path)
		return true
	return false


func _find_tree_item_by_path(parent: TreeItem, target: String) -> TreeItem:
	if parent == null:
		return null
	var item: TreeItem = parent.get_first_child()
	while item != null:
		var meta: Variant = item.get_metadata(0)
		if meta != null and String(meta) == target:
			return item
		var found: TreeItem = _find_tree_item_by_path(item, target)
		if found != null:
			return found
		item = item.get_next()
	return null


func _display_properties(node_path_str: String) -> void:
	if _property_display == null:
		return
	var root: Window = _get_scene_root()
	if root == null:
		_property_display.text = "[color=red]Scene tree root not available.[/color]"
		return
	var node: Node = root.get_node_or_null(NodePath(node_path_str))
	if node == null or not is_instance_valid(node):
		_property_display.text = "[color=red]Node no longer exists.[/color]"
		return

	var props: Array[Dictionary] = node.get_property_list()
	var lines: PackedStringArray = PackedStringArray()
	for prop: Dictionary in props:
		var usage: int = prop.get("usage", 0)
		if usage & PROPERTY_USAGE_INTERNAL:
			continue
		if usage & PROPERTY_USAGE_GROUP:
			continue
		if usage & PROPERTY_USAGE_SUBGROUP:
			continue
		var prop_name: String = String(prop.get("name", ""))
		if prop_name.is_empty() or prop_name == "script":
			continue

		var value: Variant = node.get(prop_name)
		var value_str: String = _format_value(value)
		var type_name: String = _type_name(prop.get("type", TYPE_NIL))
		lines.append("[color=gray]%s[/color] [color=#666666]%s[/color] [color=#cccccc]%s[/color]" % [
			_bbcode_escape(prop_name),
			type_name,
			value_str
		])

	if lines.is_empty():
		_property_display.text = "[color=gray]No editable properties.[/color]"
	else:
		_property_display.text = "\n".join(lines)


func _format_value(value: Variant) -> String:
	match typeof(value):
		TYPE_STRING:
			var s: String = str(value)
			if s.length() > MAX_PROPERTY_VALUE_LENGTH:
				s = s.substr(0, MAX_PROPERTY_VALUE_LENGTH) + "..."
			return "\"" + _bbcode_escape(s) + "\""
		TYPE_VECTOR2:
			var v: Vector2 = value
			return "(%.2f, %.2f)" % [v.x, v.y]
		TYPE_VECTOR3:
			var v: Vector3 = value
			return "(%.2f, %.2f, %.2f)" % [v.x, v.y, v.z]
		TYPE_VECTOR4:
			var v: Vector4 = value
			return "(%.2f, %.2f, %.2f, %.2f)" % [v.x, v.y, v.z, v.w]
		TYPE_COLOR:
			var c: Color = value
			return "#" + c.to_html(false)
		TYPE_RECT2:
			var r: Rect2 = value
			return "(%.2f, %.2f, %.2f, %.2f)" % [r.position.x, r.position.y, r.size.x, r.size.y]
		TYPE_NODE_PATH:
			return str(value)
		TYPE_OBJECT:
			if value == null:
				return "null"
			if value is Resource:
				var res_path: String = value.resource_path if value.has_method("get_path") else ""
				if not res_path.is_empty():
					return "[Resource: %s]" % res_path.get_file()
				return "[Resource]"
			if value is Node:
				return "[Node: %s]" % value.name
			return "[Object: %s]" % value.get_class()
		TYPE_ARRAY:
			var arr: Array = value
			return "[Array: %d elements]" % arr.size()
		TYPE_DICTIONARY:
			var d: Dictionary = value
			return "[Dictionary: %d keys]" % d.size()
		_:
			var s: String = str(value)
			if s.length() > MAX_PROPERTY_VALUE_LENGTH:
				s = s.substr(0, MAX_PROPERTY_VALUE_LENGTH) + "..."
			return s


func _type_name(type: int) -> String:
	match type:
		TYPE_NIL:
			return "nil"
		TYPE_BOOL:
			return "bool"
		TYPE_INT:
			return "int"
		TYPE_FLOAT:
			return "float"
		TYPE_STRING:
			return "String"
		TYPE_VECTOR2:
			return "Vector2"
		TYPE_VECTOR2I:
			return "Vector2i"
		TYPE_VECTOR3:
			return "Vector3"
		TYPE_VECTOR3I:
			return "Vector3i"
		TYPE_VECTOR4:
			return "Vector4"
		TYPE_VECTOR4I:
			return "Vector4i"
		TYPE_COLOR:
			return "Color"
		TYPE_RECT2:
			return "Rect2"
		TYPE_RECT2I:
			return "Rect2i"
		TYPE_TRANSFORM2D:
			return "Transform2D"
		TYPE_TRANSFORM3D:
			return "Transform3D"
		TYPE_NODE_PATH:
			return "NodePath"
		TYPE_RID:
			return "RID"
		TYPE_OBJECT:
			return "Object"
		TYPE_ARRAY:
			return "Array"
		TYPE_DICTIONARY:
			return "Dictionary"
		TYPE_PACKED_BYTE_ARRAY:
			return "PackedByteArray"
		TYPE_PACKED_INT32_ARRAY:
			return "PackedInt32Array"
		TYPE_PACKED_INT64_ARRAY:
			return "PackedInt64Array"
		TYPE_PACKED_FLOAT32_ARRAY:
			return "PackedFloat32Array"
		TYPE_PACKED_FLOAT64_ARRAY:
			return "PackedFloat64Array"
		TYPE_PACKED_STRING_ARRAY:
			return "PackedStringArray"
		TYPE_PACKED_VECTOR2_ARRAY:
			return "PackedVector2Array"
		TYPE_PACKED_VECTOR3_ARRAY:
			return "PackedVector3Array"
		TYPE_PACKED_COLOR_ARRAY:
			return "PackedColorArray"
		_:
			return "unknown"


func _on_method_submitted(text: String) -> void:
	var trimmed: String = text.strip_edges()
	if _method_input != null:
		_method_input.clear()
	if trimmed.is_empty():
		return
	if _last_selected_path.is_empty():
		_append_to_console("No node selected.", false)
		return

	var root: Window = _get_scene_root()
	if root == null:
		_append_to_console("Scene tree root not available.", false)
		return
	var node: Node = root.get_node_or_null(NodePath(_last_selected_path))
	if node == null or not is_instance_valid(node):
		_append_to_console("Selected node no longer exists.", false)
		return

	var parts: PackedStringArray = _split_method_call(trimmed)
	if parts.is_empty():
		return
	var method_name: String = parts[0]
	var method_args: Array = []
	for i in range(1, parts.size()):
		method_args.append(parts[i])

	if not node.has_method(method_name):
		_append_to_console("Method '%s' not found on %s." % [method_name, _last_selected_path], false)
		return

	var callable: Callable = Callable(node, method_name)
	if not callable.is_valid():
		_append_to_console("Callable for '%s' is invalid." % method_name, false)
		return

	var call_result: Variant = callable.call(method_args)
	var result_str: String = _format_value(call_result)
	var console_msg: String = "%s.%s(%s) = %s" % [_last_selected_path, method_name, ", ".join(parts.slice(1)), result_str]
	_append_to_console(console_msg, true)


func _split_method_call(text: String) -> PackedStringArray:
	var tokens: PackedStringArray = PackedStringArray()
	var current: String = ""
	var in_quote: bool = false
	var i: int = 0
	while i < text.length():
		var ch: String = text[i]
		if ch == '"':
			in_quote = not in_quote
		elif ch == ' ' and not in_quote:
			if not current.is_empty():
				tokens.append(current)
				current = ""
		else:
			current += ch
		i += 1
	if not current.is_empty():
		tokens.append(current)
	return tokens


func _append_to_console(message: String, ok: bool) -> void:
	var console: XebugConsole = XebugConsole.peek_instance()
	if console == null:
		return
	var color: String = "green" if ok else "red"
	var marker: String = "OK" if ok else "ERR"
	console.append_output_line("[color=%s][%s][/color] %s" % [color, marker, message])
