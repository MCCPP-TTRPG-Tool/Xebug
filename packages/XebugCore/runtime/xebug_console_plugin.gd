## Editor plugin entry point for the Xebug console package.
##
## This plugin auto-registers the [code]DEBUG_CONSOLE[/code] input action on enable
## so the console toggle works without manual project settings setup.
## Runtime instantiation is handled lazily by the [XebugConsole] singleton itself.
##
## Provides a [b]Project > Tools > Xebug[/b] submenu containing:
## - A shortcut to the Xebug Console
## - A Lines-of-Code panel with configurable scope toggles and comparison
@tool
extends EditorPlugin

## The toggle action name; matches [constant XebugConsole.ACTION_TOGGLE_CONSOLE].
const TOGGLE_ACTION: StringName = &"DEBUG_CONSOLE"

# ------------------------------------------------------------------ LOC display mode
const LOC_DISPLAY_NOTIFICATION: int = 0
const LOC_DISPLAY_OUTPUT: int = 1
const LOC_DISPLAY_BUTTON: int = 2

# ------------------------------------------------------------------ menu item IDs
const LOC_ID_OPEN_PANEL: int = 100
const SIGNAL_VIZ_ID: int = 200
const DEBUG_WORKSPACE_ID: int = 300

# ------------------------------------------------------------------ member variables

## Submenu shown under Project > Tools > Xebug.
var _xebug_tool_submenu: PopupMenu = null

## Persistent floating panel for Lines of Code settings and actions.
var _loc_panel: Window = null

## Display mode dropdown in the LOC panel.
var _loc_display_option: OptionButton = null

## Maps _loc_config keys to their CheckBox nodes in the panel.
var _loc_checkboxes: Dictionary = {}

## LOC configuration dictionary. Add new filter keys here for extensibility.
var _loc_config: Dictionary = {
	"display_mode": LOC_DISPLAY_NOTIFICATION,
	"count_comments": false,
	"count_blank_lines": false,
	"count_declarations": false,
	"skip_addons": true,
	"count_characters": true,
	"exclude_comment_chars": true,
	"exclude_paths": PackedStringArray(),
	"file_extensions": PackedStringArray(["gd"]),
}

## SignalViz editor dock and canvas.
var _signal_viz_dock: EditorDock = null
var _signal_viz_canvas: Control = null
var _signal_viz_dock_visible: bool = false

## Debug workspace dock and shared context.
var _debug_workspace_dock: EditorDock = null
var _debug_workspace_view: XebugWorkspaceView = null
var _debug_context: XebugDebugContext = null

## Editor debugger bridge (EditorDebuggerPlugin instance).
var _editor_bridge: Object = null

# ------------------------------------------------------------------ lifecycle

## Called when the addon is enabled in the editor.
func _enter_tree() -> void:
	if not InputMap.has_action(TOGGLE_ACTION):
		InputMap.add_action(TOGGLE_ACTION)
		var event: InputEventKey = InputEventKey.new()
		event.keycode = KEY_QUOTELEFT
		InputMap.action_add_event(TOGGLE_ACTION, event)

	_xebug_tool_submenu = PopupMenu.new()
	_xebug_tool_submenu.set_name("XebugSubmenu")
	_xebug_tool_submenu.id_pressed.connect(_on_xebug_submenu_id_pressed)

	_xebug_tool_submenu.add_item("Xebug Console")
	_xebug_tool_submenu.add_separator()
	_xebug_tool_submenu.add_item("Lines of Code...", LOC_ID_OPEN_PANEL)
	_xebug_tool_submenu.add_item("Signal Visualizer", SIGNAL_VIZ_ID)
	_xebug_tool_submenu.add_item("Debug Workspace", DEBUG_WORKSPACE_ID)

	add_tool_submenu_item("Xebug", _xebug_tool_submenu)

	_create_signal_viz_dock()
	_create_editor_bridge()


## Called when the addon is disabled in the editor.
func _exit_tree() -> void:
	remove_tool_menu_item("Xebug")
	if _xebug_tool_submenu:
		if _xebug_tool_submenu.id_pressed.is_connected(_on_xebug_submenu_id_pressed):
			_xebug_tool_submenu.id_pressed.disconnect(_on_xebug_submenu_id_pressed)
		_xebug_tool_submenu.queue_free()
		_xebug_tool_submenu = null
	if _loc_panel and is_instance_valid(_loc_panel):
		_loc_panel.queue_free()
		_loc_panel = null
	_loc_checkboxes.clear()
	if _signal_viz_dock != null:
		remove_dock(_signal_viz_dock)
		_signal_viz_dock.queue_free()
		_signal_viz_dock = null
		_signal_viz_canvas = null
	if _debug_workspace_dock != null:
		remove_dock(_debug_workspace_dock)
		_debug_workspace_dock.queue_free()
		_debug_workspace_dock = null
		_debug_workspace_view = null
		_debug_context = null
	_remove_editor_bridge()

# ------------------------------------------------------------------ submenu handler

func _on_xebug_submenu_id_pressed(id: int) -> void:
	if id == LOC_ID_OPEN_PANEL:
		_open_loc_panel()
	elif id == SIGNAL_VIZ_ID:
		_open_signal_viz_dock()
	elif id == DEBUG_WORKSPACE_ID:
		_open_debug_workspace_dock()

# ------------------------------------------------------------------ LOC panel

func _open_loc_panel() -> void:
	if _loc_panel and is_instance_valid(_loc_panel):
		_loc_panel.show()
		_loc_panel.grab_focus()
		return

	_loc_panel = Window.new()
	_loc_panel.title = "Lines of Code"
	_loc_panel.close_requested.connect(_on_loc_panel_close_requested)
	_loc_panel.wrap_controls = true

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.gui_input.connect(_on_loc_panel_gui_input)

	# ---- display mode ----
	var mode_section: VBoxContainer = VBoxContainer.new()
	mode_section.add_theme_constant_override("separation", 4)

	var mode_label: Label = Label.new()
	mode_label.text = "Display Mode:"
	mode_section.add_child(mode_label)

	_loc_display_option = OptionButton.new()
	_loc_display_option.add_item("Notification", LOC_DISPLAY_NOTIFICATION)
	_loc_display_option.add_item("Output Panel", LOC_DISPLAY_OUTPUT)
	_loc_display_option.add_item("Button Text", LOC_DISPLAY_BUTTON)
	_loc_display_option.select(_loc_config["display_mode"])
	_loc_display_option.item_selected.connect(
		func(idx: int) -> void:
			_loc_config["display_mode"] = idx
	)
	mode_section.add_child(_loc_display_option)
	root.add_child(mode_section)

	# ---- separator ----
	var sep1: HSeparator = HSeparator.new()
	root.add_child(sep1)

	# ---- line counting toggles ----
	var line_section_label: Label = Label.new()
	line_section_label.text = "Line Counting:"
	root.add_child(line_section_label)

	var cb_comments: CheckBox = _add_loc_checkbox(root, "count_comments", "Count Comments")
	var cb_blank: CheckBox = _add_loc_checkbox(root, "count_blank_lines", "Count Blank Lines")
	var cb_decls: CheckBox = _add_loc_checkbox(root, "count_declarations", "Count Declarations (extends/class_name)")
	var cb_addons: CheckBox = _add_loc_checkbox(root, "skip_addons", "Skip Addons")

	# ---- character counting toggles ----
	var sep2: HSeparator = HSeparator.new()
	root.add_child(sep2)

	var char_section_label: Label = Label.new()
	char_section_label.text = "Character Counting:"
	root.add_child(char_section_label)

	var cb_chars: CheckBox = _add_loc_checkbox(root, "count_characters", "Count Characters (excl. whitespace/tabs)")
	var cb_excl_comment_chars: CheckBox = _add_loc_checkbox(root, "exclude_comment_chars", "Exclude Comment Chars")

	# ---- separator ----
	var sep3: HSeparator = HSeparator.new()
	root.add_child(sep3)

	# ---- action buttons ----
	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)

	var run_btn: Button = Button.new()
	run_btn.text = "Count Lines of Code"
	run_btn.pressed.connect(_run_loc_scan)
	btn_row.add_child(run_btn)

	var compare_btn: Button = Button.new()
	compare_btn.text = "Compare Paths..."
	compare_btn.pressed.connect(_open_compare_dialog)
	btn_row.add_child(compare_btn)

	root.add_child(btn_row)

	# ---- settings buttons ----
	var settings_row: HBoxContainer = HBoxContainer.new()
	settings_row.add_theme_constant_override("separation", 8)

	var exclude_btn: Button = Button.new()
	exclude_btn.text = "Edit Exclude Paths..."
	exclude_btn.pressed.connect(_open_exclude_paths_dialog)
	settings_row.add_child(exclude_btn)

	var ext_btn: Button = Button.new()
	ext_btn.text = "Edit File Extensions..."
	ext_btn.pressed.connect(_open_file_extensions_dialog)
	settings_row.add_child(ext_btn)

	root.add_child(settings_row)

	# ---- hint ----
	var hint: Label = Label.new()
	hint.text = "Right-click or press X to dismiss."
	hint.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	root.add_child(hint)

	_loc_panel.add_child(root)
	EditorInterface.get_base_control().add_child(_loc_panel)
	_loc_panel.popup_centered(Vector2(420, 460))


func _add_loc_checkbox(parent: Control, config_key: String, label_text: String) -> CheckBox:
	var cb: CheckBox = CheckBox.new()
	cb.text = label_text
	cb.button_pressed = _loc_config[config_key]
	cb.toggled.connect(_on_loc_checkbox_toggled.bind(config_key))
	parent.add_child(cb)
	_loc_checkboxes[config_key] = cb
	return cb


func _on_loc_checkbox_toggled(pressed: bool, config_key: String) -> void:
	_loc_config[config_key] = pressed


func _on_loc_panel_close_requested() -> void:
	if _loc_panel:
		_loc_panel.hide()


func _on_loc_panel_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if _loc_panel:
				_loc_panel.hide()

# ------------------------------------------------------------------ LOC scan

func _run_loc_scan() -> void:
	var result: Dictionary = _scan_directory("res://")
	_show_loc_result(result)


func _scan_directory(path: String) -> Dictionary:
	var total: Dictionary = {"lines": 0, "chars": 0, "files": 0}
	var dir: DirAccess = DirAccess.open(path)
	if not dir:
		push_warning("Xebug LOC: could not open directory: " + path)
		return total
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	var exclude_paths: PackedStringArray = _loc_config["exclude_paths"]
	var extensions: PackedStringArray = _loc_config["file_extensions"]

	while file_name != "":
		if dir.current_is_dir():
			if file_name.begins_with("."):
				file_name = dir.get_next()
				continue
			if _loc_config["skip_addons"] and file_name == "addons":
				file_name = dir.get_next()
				continue
			var full_subdir: String = path.path_join(file_name)
			var is_excluded: bool = false
			for excluded in exclude_paths:
				if full_subdir.begins_with(excluded):
					is_excluded = true
					break
			if not is_excluded:
				var sub_result: Dictionary = _scan_directory(full_subdir)
				total["lines"] += sub_result["lines"]
				total["chars"] += sub_result["chars"]
				total["files"] += sub_result["files"]
		else:
			var ext: String = file_name.get_extension()
			var ext_ok: bool = false
			for allowed in extensions:
				if ext == allowed:
					ext_ok = true
					break
			if ext_ok:
				var full_path: String = path.path_join(file_name)
				var file_result: Dictionary = _count_file_metrics(full_path)
				total["lines"] += file_result["lines"]
				total["chars"] += file_result["chars"]
				total["files"] += 1

		file_name = dir.get_next()
	dir.list_dir_end()
	return total


func _count_file_metrics(script_path: String) -> Dictionary:
	var lines: int = 0
	var chars: int = 0
	var file: FileAccess = FileAccess.open(script_path, FileAccess.READ)
	if not file:
		return {"lines": 0, "chars": 0}
	while not file.eof_reached():
		var next_line: String = file.get_line()
		if _should_count_line(next_line):
			lines += 1
		if _should_count_chars(next_line):
			for ch in next_line:
				if ch != " " and ch != "\t":
					chars += 1
	file.close()
	return {"lines": lines, "chars": chars}


func _should_count_line(line: String) -> bool:
	var stripped: String = line.strip_edges()
	if stripped.is_empty():
		return _loc_config["count_blank_lines"]
	if stripped.begins_with("#"):
		return _loc_config["count_comments"]
	if stripped.begins_with("extends") or stripped.begins_with("class_name"):
		return _loc_config["count_declarations"]
	return true


func _should_count_chars(line: String) -> bool:
	if not _loc_config["count_characters"]:
		return false
	var stripped: String = line.strip_edges()
	if stripped.is_empty():
		return false
	if _loc_config["exclude_comment_chars"] and stripped.begins_with("#"):
		return false
	return true


func _show_loc_result(result: Dictionary, title_override: String = "") -> void:
	var lines: int = result["lines"]
	var chars: int = result["chars"]
	var files: int = result["files"]
	var display_mode: int = _loc_config["display_mode"]
	var title: String = title_override if title_override != "" else "Lines of Code"

	var body: String = str(files) + " files\n" + str(lines) + " lines of code"
	if _loc_config["count_characters"]:
		body += "\n" + str(chars) + " characters (excl. whitespace)"

	match display_mode:
		LOC_DISPLAY_OUTPUT:
			print("Xebug LOC: " + body.replace("\n", " | "))
		LOC_DISPLAY_BUTTON:
			var submenu: PopupMenu = _xebug_tool_submenu
			if submenu:
				var idx: int = submenu.get_item_index(LOC_ID_OPEN_PANEL)
				if idx >= 0:
					submenu.set_item_text(idx, "LOC: " + str(lines))
		_:
			var dialog: AcceptDialog = AcceptDialog.new()
			dialog.title = title
			dialog.dialog_text = body
			EditorInterface.get_base_control().add_child(dialog)
			dialog.popup_centered()
			dialog.close_requested.connect(dialog.queue_free)
			dialog.confirmed.connect(dialog.queue_free)

# ------------------------------------------------------------------ compare dialog

func _open_compare_dialog() -> void:
	var dialog: AcceptDialog = AcceptDialog.new()
	dialog.title = "Compare Paths"
	dialog.ok_button_text = "Close"

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)

	# Path A row
	var row_a: HBoxContainer = HBoxContainer.new()
	row_a.add_theme_constant_override("separation", 6)
	var label_a: Label = Label.new()
	label_a.text = "Path A:"
	var path_a_edit: LineEdit = LineEdit.new()
	path_a_edit.placeholder_text = "res://"
	path_a_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_a.add_child(label_a)
	row_a.add_child(path_a_edit)
	root.add_child(row_a)

	# Path B row
	var row_b: HBoxContainer = HBoxContainer.new()
	row_b.add_theme_constant_override("separation", 6)
	var label_b: Label = Label.new()
	label_b.text = "Path B:"
	var path_b_edit: LineEdit = LineEdit.new()
	path_b_edit.placeholder_text = "res://"
	path_b_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_b.add_child(label_b)
	row_b.add_child(path_b_edit)
	root.add_child(row_b)

	# Compare button
	var compare_btn: Button = Button.new()
	compare_btn.text = "Compare"
	root.add_child(compare_btn)

	# Results row (two labels side by side)
	var results_row: HBoxContainer = HBoxContainer.new()
	results_row.add_theme_constant_override("separation", 16)

	var result_a_label: Label = Label.new()
	result_a_label.text = "(Path A)"
	result_a_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result_a_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	var result_b_label: Label = Label.new()
	result_b_label.text = "(Path B)"
	result_b_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result_b_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	results_row.add_child(result_a_label)
	results_row.add_child(result_b_label)
	root.add_child(results_row)

	dialog.add_child(root)
	EditorInterface.get_base_control().add_child(dialog)
	dialog.close_requested.connect(dialog.queue_free)
	dialog.confirmed.connect(dialog.queue_free)

	compare_btn.pressed.connect(
		func() -> void:
			var res_a: Dictionary = _scan_directory(path_a_edit.text.strip_edges())
			var res_b: Dictionary = _scan_directory(path_b_edit.text.strip_edges())

			var name_a: String = path_a_edit.text.strip_edges()
			if name_a == "": name_a = "Path A"
			var name_b: String = path_b_edit.text.strip_edges()
			if name_b == "": name_b = "Path B"

			result_a_label.text = _format_scan_result(name_a, res_a)
			result_b_label.text = _format_scan_result(name_b, res_b)
	)

	dialog.popup_centered(Vector2(520, 380))


func _format_scan_result(label: String, result: Dictionary) -> String:
	var out: String = label + "\n"
	out += str(result["files"]) + " files\n"
	out += str(result["lines"]) + " lines\n"
	if _loc_config["count_characters"]:
		out += str(result["chars"]) + " chars"
	return out

# ------------------------------------------------------------------ settings dialogs

func _open_exclude_paths_dialog() -> void:
	var dialog: AcceptDialog = AcceptDialog.new()
	dialog.title = "Exclude Paths (one per line)"
	dialog.ok_button_text = "Save"

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 8)

	var text_edit: TextEdit = TextEdit.new()
	text_edit.custom_minimum_size = Vector2(400, 200)
	var paths: PackedStringArray = _loc_config["exclude_paths"]
	var joined: String = ""
	for path in paths:
		joined += path + "\n"
	text_edit.text = joined
	vbox.add_child(text_edit)

	var hint: Label = Label.new()
	hint.text = "Paths starting with any listed prefix will be skipped. res:// is implied."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(hint)

	dialog.add_child(vbox)
	EditorInterface.get_base_control().add_child(dialog)
	dialog.close_requested.connect(dialog.queue_free)
	dialog.confirmed.connect(_on_exclude_paths_saved.bind(text_edit, dialog))

	dialog.popup_centered(Vector2(450, 320))


func _on_exclude_paths_saved(text_edit: TextEdit, dialog: AcceptDialog) -> void:
	var raw: String = text_edit.text.strip_edges()
	if raw.is_empty():
		_loc_config["exclude_paths"] = PackedStringArray()
	else:
		var lines: PackedStringArray = raw.split("\n")
		var cleaned: PackedStringArray = PackedStringArray()
		for line in lines:
			var s: String = line.strip_edges()
			if not s.is_empty():
				cleaned.append(s)
		_loc_config["exclude_paths"] = cleaned
	dialog.queue_free()


func _open_file_extensions_dialog() -> void:
	var dialog: AcceptDialog = AcceptDialog.new()
	dialog.title = "File Extensions (one per line)"
	dialog.ok_button_text = "Save"

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 8)

	var text_edit: TextEdit = TextEdit.new()
	text_edit.custom_minimum_size = Vector2(300, 150)
	var exts: PackedStringArray = _loc_config["file_extensions"]
	var joined: String = ""
	for ext in exts:
		joined += ext + "\n"
	text_edit.text = joined
	vbox.add_child(text_edit)

	var hint: Label = Label.new()
	hint.text = "Only files matching one of these extensions will be counted."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(hint)

	dialog.add_child(vbox)
	EditorInterface.get_base_control().add_child(dialog)
	dialog.close_requested.connect(dialog.queue_free)
	dialog.confirmed.connect(_on_file_extensions_saved.bind(text_edit, dialog))

	dialog.popup_centered(Vector2(350, 250))


func _on_file_extensions_saved(text_edit: TextEdit, dialog: AcceptDialog) -> void:
	var raw: String = text_edit.text.strip_edges()
	if raw.is_empty():
		_loc_config["file_extensions"] = PackedStringArray(["gd"])
	else:
		var lines: PackedStringArray = raw.split("\n")
		var cleaned: PackedStringArray = PackedStringArray()
		for line in lines:
			var s: String = line.strip_edges().trim_prefix(".")
			if not s.is_empty():
				cleaned.append(s)
		_loc_config["file_extensions"] = cleaned
	dialog.queue_free()


# ── Signal Visualizer Dock ────────────────────────────────────────


func _create_signal_viz_dock() -> void:
	_signal_viz_canvas = _build_signal_viz_panel()

	_signal_viz_dock = EditorDock.new()
	_signal_viz_dock.title = "Signal Visualizer"
	_signal_viz_dock.default_slot = EditorDock.DOCK_SLOT_BOTTOM
	_signal_viz_dock.add_child(_signal_viz_canvas)
	add_dock(_signal_viz_dock)
	_signal_viz_dock.visible = false


func _open_signal_viz_dock() -> void:
	if _signal_viz_dock == null:
		return
	_signal_viz_dock.visible = true
	_refresh_signal_viz()


# ── Debug Workspace Dock ──────────────────────────────────────────


func _create_editor_bridge() -> void:
	var path: String = get_script().resource_path.get_base_dir().path_join("editor/xebug_editor_bridge.gd")
	if not ResourceLoader.exists(path):
		return
	var script: GDScript = load(path) as GDScript
	if script == null:
		return
	_editor_bridge = script.new()
	if _editor_bridge is EditorDebuggerPlugin:
		add_debugger_plugin(_editor_bridge as EditorDebuggerPlugin)


func _remove_editor_bridge() -> void:
	if _editor_bridge is EditorDebuggerPlugin:
		remove_debugger_plugin(_editor_bridge as EditorDebuggerPlugin)
	_editor_bridge = null


func _open_debug_workspace_dock() -> void:
	if _debug_workspace_dock == null:
		_create_debug_workspace_dock()
	if _debug_workspace_dock == null:
		return
	_debug_workspace_dock.visible = true
	if _debug_workspace_view != null:
		_debug_workspace_view.refresh()


func _create_debug_workspace_dock() -> void:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		push_warning("Xebug: could not create the editor debug console.")
		return
	_debug_context = XebugDebugContext.new(console)
	_debug_workspace_view = XebugWorkspaceView.new(_debug_context, XebugWorkspaceView.HOST_DOCK)
	_debug_workspace_dock = EditorDock.new()
	_debug_workspace_dock.title = "Xebug Debug"
	_debug_workspace_dock.default_slot = EditorDock.DOCK_SLOT_BOTTOM
	_debug_workspace_dock.add_child(_debug_workspace_view)
	add_dock(_debug_workspace_dock)
	_debug_workspace_dock.visible = false


func _build_signal_viz_panel() -> Control:
	var canvas: Control = SignalVizCanvas.new()
	canvas.name = "SignalVizCanvas"
	canvas.anchor_right = 1.0
	canvas.anchor_bottom = 1.0

	return canvas


func _refresh_signal_viz() -> void:
	if _signal_viz_canvas == null:
		return
	if not _signal_viz_canvas.has_method("set_tree_data"):
		return

	var tools: SignalSourceTools = SignalSourceTools.new()
	var scan: Dictionary = tools.scan_project()
	var tree: Dictionary = _build_tree_from_scan(scan, tools)
	var auditor: SignalHealthAudit = SignalHealthAudit.new()
	var audit_report: Dictionary = auditor.audit(scan)

	_signal_viz_canvas.call("set_tree_data", tree)
	_signal_viz_canvas.call("set_signal_data", audit_report, scan)


func _build_tree_from_scan(scan: Dictionary, _tools: RefCounted) -> Dictionary:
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

	var cache: Dictionary = {"res://": root}

	for file_scan: Dictionary in scan.get("files", []):
		var file_path: String = String(file_scan.get("path", ""))
		if file_path.is_empty():
			continue
		var rel: String = file_path.trim_prefix("res://")
		var parts: PackedStringArray = rel.split("/", false)
		var current: Dictionary = root
		var built: String = "res://"

		for i: int in range(parts.size()):
			var part: String = parts[i]
			built = "%s%s%s" % [built, "" if built.ends_with("/") else "/", part]
			var is_last: bool = i == parts.size() - 1

			if is_last:
				var node: Dictionary = {
					"name": part,
					"path": built,
					"is_dir": false,
					"is_file": true,
					"file_type": String(file_scan.get("type", "")),
					"children": [],
					"signal_count": file_scan.get("declared", []).size(),
					"connection_count": file_scan.get("connections", []).size()
				}
				current["children"].append(node)
			else:
				if not cache.has(built):
					var dir_node: Dictionary = {
						"name": part,
						"path": built,
						"is_dir": true,
						"is_file": false,
						"file_type": "",
						"children": [],
						"signal_count": 0,
						"connection_count": 0
					}
					current["children"].append(dir_node)
					cache[built] = dir_node
				current = cache[built]

	return root
