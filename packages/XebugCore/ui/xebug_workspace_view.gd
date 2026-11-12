## Debug workspace shared by the runtime overlay and the editor dock.
##
## Tabs: Session, Breakpoints, Watches, Commands. All actions go through
## [XebugDebugContext], so the same view works in both hosts.
class_name XebugWorkspaceView
extends PanelContainer

signal close_requested

const HOST_OVERLAY: int = 0
const HOST_DOCK: int = 1

var _context: XebugDebugContext = null
var _host_mode: int = HOST_OVERLAY

var _status_label: Label = null
var _session_label: RichTextLabel = null
var _palette: XebugCommandPalette = null
var _tabs: TabContainer = null

var _bp_source: LineEdit = null
var _bp_line: SpinBox = null
var _bp_condition: XebugTextField = null
var _bp_hit: SpinBox = null
var _bp_log: XebugTextField = null
var _bp_list: ItemList = null

var _watch_expression: XebugTextField = null
var _watch_label: LineEdit = null
var _watch_base: LineEdit = null
var _watch_node: LineEdit = null
var _watch_property: LineEdit = null
var _watch_list: ItemList = null


func _init(p_context: XebugDebugContext, p_host_mode: int = HOST_OVERLAY) -> void:
	_context = p_context
	_host_mode = p_host_mode
	custom_minimum_size = Vector2(720, 480) if p_host_mode == HOST_OVERLAY else Vector2(420, 260)
	_context.changed.connect(refresh)


func _ready() -> void:
	_apply_style()
	_build_layout()
	refresh()


func _apply_style() -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.075, 0.10, 0.97)
	style.border_color = Color(0.22, 0.35, 0.6, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(6)
	add_theme_stylebox_override("panel", style)


func _build_layout() -> void:
	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)
	add_child(root)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	root.add_child(header)

	var title: Label = Label.new()
	title.text = "Xebug Debug"
	title.add_theme_font_size_override("font_size", 15)
	header.add_child(title)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.modulate = Color(0.75, 0.8, 0.9)
	header.add_child(_status_label)

	var refresh_button: Button = Button.new()
	refresh_button.text = "Refresh"
	refresh_button.pressed.connect(refresh)
	header.add_child(refresh_button)

	if _host_mode == HOST_OVERLAY:
		var close_button: Button = Button.new()
		close_button.text = "Close"
		close_button.pressed.connect(func() -> void: close_requested.emit())
		header.add_child(close_button)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tabs)

	_build_session_tab()
	_build_breakpoints_tab()
	_build_watches_tab()
	_build_commands_tab()


func _build_session_tab() -> void:
	var tab: MarginContainer = MarginContainer.new()
	tab.name = "Session"
	tab.add_theme_constant_override("margin_left", 6)
	tab.add_theme_constant_override("margin_top", 6)
	_session_label = RichTextLabel.new()
	_session_label.bbcode_enabled = false
	_session_label.fit_content = true
	_session_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(_session_label)
	_tabs.add_child(tab)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, "Session")


func _build_breakpoints_tab() -> void:
	var tab: VBoxContainer = VBoxContainer.new()
	tab.name = "Breakpoints"
	tab.add_theme_constant_override("separation", 4)

	var form: GridContainer = GridContainer.new()
	form.columns = 2
	tab.add_child(form)

	_bp_source = LineEdit.new()
	_bp_source.placeholder_text = "res://script.gd"
	form.add_child(_label("Source"))
	form.add_child(_bp_source)

	_bp_line = SpinBox.new()
	_bp_line.min_value = 1
	_bp_line.max_value = 1000000
	_bp_line.value = 1
	form.add_child(_label("Line"))
	form.add_child(_bp_line)

	_bp_condition = XebugTextFieldFactory.create({
		"tokenizer": "expression",
		"single_line": true,
		"placeholder_text": "condition (optional)",
		"field_id": "xebug.bp.condition",
		"context": _context,
	})
	form.add_child(_label("Condition"))
	form.add_child(_bp_condition.get_control())

	_bp_hit = SpinBox.new()
	_bp_hit.min_value = 0
	_bp_hit.max_value = 1000000
	_bp_hit.value = 0
	form.add_child(_label("Hit target"))
	form.add_child(_bp_hit)

	_bp_log = XebugTextFieldFactory.create({
		"tokenizer": "word",
		"single_line": true,
		"placeholder_text": "log message (optional)",
		"field_id": "xebug.bp.log",
	})
	form.add_child(_label("Logpoint"))
	form.add_child(_bp_log.get_control())

	var add_button: Button = Button.new()
	add_button.text = "Add breakpoint"
	add_button.pressed.connect(_on_add_breakpoint)
	tab.add_child(add_button)

	_bp_list = ItemList.new()
	_bp_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(_bp_list)

	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 4)
	tab.add_child(actions)
	actions.add_child(_action_button("Remove", _on_remove_breakpoint))
	actions.add_child(_action_button("Enable", _on_enable_breakpoint))
	actions.add_child(_action_button("Disable", _on_disable_breakpoint))

	_tabs.add_child(tab)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, "Breakpoints")


func _build_watches_tab() -> void:
	var tab: VBoxContainer = VBoxContainer.new()
	tab.name = "Watches"
	tab.add_theme_constant_override("separation", 4)

	var form: GridContainer = GridContainer.new()
	form.columns = 2
	tab.add_child(form)

	_watch_expression = XebugTextFieldFactory.create({
		"tokenizer": "expression",
		"single_line": true,
		"placeholder_text": "expression (e.g. health < 50)",
		"field_id": "xebug.watch.expression",
		"context": _context,
	})
	form.add_child(_label("Expression"))
	form.add_child(_watch_expression.get_control())

	_watch_label = LineEdit.new()
	_watch_label.placeholder_text = "label (optional)"
	form.add_child(_label("Label"))
	form.add_child(_watch_label)

	_watch_base = LineEdit.new()
	_watch_base.placeholder_text = "/root/Player (optional)"
	form.add_child(_label("Base node"))
	form.add_child(_watch_base)

	_watch_node = LineEdit.new()
	_watch_node.placeholder_text = "/root/Player"
	form.add_child(_label("Property node"))
	form.add_child(_watch_node)

	_watch_property = LineEdit.new()
	_watch_property.placeholder_text = "health"
	form.add_child(_label("Property"))
	form.add_child(_watch_property)

	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 4)
	tab.add_child(buttons)
	var add_expression: Button = Button.new()
	add_expression.text = "Add expression"
	add_expression.pressed.connect(_on_add_expression_watch)
	buttons.add_child(add_expression)
	var add_property: Button = Button.new()
	add_property.text = "Add property watch"
	add_property.pressed.connect(_on_add_property_watch)
	buttons.add_child(add_property)

	_watch_list = ItemList.new()
	_watch_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab.add_child(_watch_list)

	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 4)
	tab.add_child(actions)
	actions.add_child(_action_button("Remove", _on_remove_watch))
	actions.add_child(_action_button("Evaluate", _on_evaluate_watches))

	_tabs.add_child(tab)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, "Watches")


func _build_commands_tab() -> void:
	_palette = XebugCommandPalette.new(_context.console)
	_tabs.add_child(_palette)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, "Commands")


func _label(p_text: String) -> Label:
	var label: Label = Label.new()
	label.text = p_text
	label.modulate = Color(0.75, 0.8, 0.9)
	return label


func _action_button(p_text: String, p_callable: Callable) -> Button:
	var button: Button = Button.new()
	button.text = p_text
	button.pressed.connect(p_callable)
	return button


## Refreshes every panel from the live context.
func refresh() -> void:
	if _context == null:
		return
	var available: bool = _context.available()
	_status_label.text = "ready" if available else "debugger unavailable"
	_refresh_session()
	_refresh_breakpoints()
	_refresh_watches()
	if _palette != null:
		_palette.refresh_commands()


## Focuses the command palette.
func open_palette() -> void:
	if _palette == null:
		return
	_tabs.current_tab = _tabs.get_tab_count() - 1
	_palette.open()


func _refresh_session() -> void:
	if _session_label == null:
		return
	var session: Dictionary = _context.session()
	var caps: Array[String] = _context.capabilities()
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Engine debugger : %s" % ("active" if bool(session.get("engine_debugger", false)) else "inactive"))
	lines.append("Console         : %s" % ("open" if bool(session.get("console_active", false)) else "closed"))
	lines.append("Watches         : %d" % int(session.get("watches", 0)))
	lines.append("Breakpoints     : %d" % int(session.get("breakpoints", 0)))
	lines.append("")
	lines.append("Capabilities:")
	for cap: String in caps:
		lines.append("  " + cap)
	_session_label.text = "\n".join(lines)


func _refresh_breakpoints() -> void:
	if _bp_list == null:
		return
	_bp_list.clear()
	var store: XebugBreakpointStore = _context.breakpoint_store()
	if store == null:
		return
	for bp: XebugBreakpoint in store.all():
		var extras: PackedStringArray = PackedStringArray()
		if not bp.condition.is_empty():
			extras.append("when " + bp.condition)
		if bp.hit_target > 0:
			extras.append("hit>=%d" % bp.hit_target)
		if not bp.log_message.is_empty():
			extras.append("log " + bp.log_message)
		var suffix: String = "" if extras.is_empty() else " {%s}" % ", ".join(extras)
		var index: int = _bp_list.add_item("#%d [%s] %s:%d%s" % [
			bp.id, "on" if bp.enabled else "off", bp.source, bp.line, suffix])
		_bp_list.set_item_metadata(index, bp.id)


func _refresh_watches() -> void:
	if _watch_list == null:
		return
	_watch_list.clear()
	var store: XebugWatchStore = _context.watch_store()
	if store == null:
		return
	for watch: XebugWatch in store.all():
		var value: String = watch.last_preview if not watch.last_preview.is_empty() else "<not evaluated>"
		var index: int = _watch_list.add_item("#%d [%s] %s = %s" % [
			watch.id, watch.kind, watch.label, value])
		_watch_list.set_item_metadata(index, watch.id)


func _on_add_breakpoint() -> void:
	var source: String = _bp_source.text.strip_edges()
	if source.is_empty():
		_status_label.text = "source is required"
		return
	var condition: String = _bp_condition.text.strip_edges()
	var diagnostics: Array[Dictionary] = _bp_condition.validate(_context)
	var bp_id: int = _context.add_breakpoint(
		source, int(_bp_line.value), condition,
		int(_bp_hit.value), _bp_log.text.strip_edges())
	if bp_id > 0:
		_status_label.text = _diagnostic_status("breakpoint #%d added" % bp_id, diagnostics)
	else:
		_status_label.text = "debugger unavailable"
	refresh()


func _on_remove_breakpoint() -> void:
	var bp_id: int = _selected_id(_bp_list)
	if bp_id >= 0:
		_context.remove_breakpoint(bp_id)
		refresh()


func _on_enable_breakpoint() -> void:
	_set_selected_breakpoint_enabled(true)


func _on_disable_breakpoint() -> void:
	_set_selected_breakpoint_enabled(false)


func _set_selected_breakpoint_enabled(p_enabled: bool) -> void:
	var bp_id: int = _selected_id(_bp_list)
	if bp_id >= 0:
		_context.set_breakpoint_enabled(bp_id, p_enabled)
		refresh()


func _on_add_expression_watch() -> void:
	var expression: String = _watch_expression.text.strip_edges()
	if expression.is_empty():
		_status_label.text = "expression is required"
		return
	var diagnostics: Array[Dictionary] = _watch_expression.validate(_context)
	var watch_id: int = _context.add_expression_watch(
		expression, _watch_label.text.strip_edges(), _watch_base.text.strip_edges())
	if watch_id > 0:
		_status_label.text = _diagnostic_status("watch #%d added" % watch_id, diagnostics)
	else:
		_status_label.text = "debugger unavailable"
	refresh()


func _on_add_property_watch() -> void:
	var node_path: String = _watch_node.text.strip_edges()
	var property: String = _watch_property.text.strip_edges()
	if node_path.is_empty() or property.is_empty():
		_status_label.text = "node path and property are required"
		return
	var watch_id: int = _context.add_property_watch(node_path, property)
	if watch_id > 0:
		_status_label.text = "watch #%d added" % watch_id
	else:
		_status_label.text = "debugger unavailable"
	refresh()


func _on_remove_watch() -> void:
	var watch_id: int = _selected_id(_watch_list)
	if watch_id >= 0:
		_context.remove_watch(watch_id)
		refresh()


func _on_evaluate_watches() -> void:
	_status_label.text = "evaluated"
	_context.evaluate_watches()
	refresh()


## Appends a diagnostic summary to [param p_message] when needed.
func _diagnostic_status(p_message: String, p_diagnostics: Array[Dictionary]) -> String:
	if p_diagnostics.is_empty():
		return p_message
	var errors: int = 0
	var warnings: int = 0
	for diagnostic: Dictionary in p_diagnostics:
		var severity: int = int(diagnostic.get("severity", 2))
		if severity >= 3:
			errors += 1
		elif severity >= 2:
			warnings += 1
	var parts: PackedStringArray = PackedStringArray()
	if errors > 0:
		parts.append("%d error(s)" % errors)
	if warnings > 0:
		parts.append("%d warning(s)" % warnings)
	if parts.is_empty():
		return p_message
	return "%s (%s)" % [p_message, ", ".join(parts)]


func _selected_id(p_list: ItemList) -> int:
	var selected: PackedInt32Array = p_list.get_selected_items()
	if selected.is_empty():
		return -1
	var metadata: Variant = p_list.get_item_metadata(selected[0])
	return int(metadata) if metadata != null else -1
