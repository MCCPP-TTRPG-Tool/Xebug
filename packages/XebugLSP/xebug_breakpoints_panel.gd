## Breakpoint management panel for the GDScript debug client.
##
## Displays a checkable list of all breakpoints.  Users can add, remove,
## enable/disable, and clear breakpoints.  Double-clicking an entry
## navigates the script editor to the breakpoint location.
##
## Does [b]not[/b] own a debug client — the plugin bridges user actions
## to [XebugDebugClient] methods and feeds data via [method set_breakpoints].
class_name XebugBreakpointsPanel
extends VBoxContainer

## Emitted when the user adds a breakpoint via the inline form.
signal breakpoint_added(file: String, line: int)

## Emitted when the user removes a breakpoint.
signal breakpoint_removed(file: String, line: int)

## Emitted when the user toggles a breakpoint enabled/disabled.
signal breakpoint_toggled(file: String, line: int, enabled: bool)

## Emitted when the user clicks an entry to navigate.
signal open_file_requested(file: String, line: int)

## Emitted when the user requests clearing all breakpoints.
signal clear_all_requested()

var _tree: Tree = null
var _file_input: LineEdit = null
var _line_input: SpinBox = null


# ------------------------------------------------------------------ Lifecycle

func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	add_theme_constant_override("separation", 4)

	# ---- add form ----
	var add_row: HBoxContainer = HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 4)

	_file_input = LineEdit.new()
	_file_input.placeholder_text = "res://path/to/script.gd"
	_file_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_row.add_child(_file_input)

	var line_label: Label = Label.new()
	line_label.text = "Line:"
	add_row.add_child(line_label)

	_line_input = SpinBox.new()
	_line_input.min_value = 1
	_line_input.max_value = 999999
	_line_input.value = 1
	_line_input.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_row.add_child(_line_input)

	var add_btn: Button = Button.new()
	add_btn.text = "Add"
	add_btn.pressed.connect(_on_add_pressed)
	add_row.add_child(add_btn)

	add_child(add_row)

	# ---- action buttons ----
	var action_row: HBoxContainer = HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 4)

	var enable_all_btn: Button = Button.new()
	enable_all_btn.text = "Enable All"
	enable_all_btn.pressed.connect(_on_enable_all)
	action_row.add_child(enable_all_btn)

	var disable_all_btn: Button = Button.new()
	disable_all_btn.text = "Disable All"
	disable_all_btn.pressed.connect(_on_disable_all)
	action_row.add_child(disable_all_btn)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_row.add_child(spacer)

	var clear_btn: Button = Button.new()
	clear_btn.text = "Clear All"
	clear_btn.pressed.connect(_on_clear_all)
	action_row.add_child(clear_btn)

	add_child(action_row)

	# ---- tree ----
	_tree = Tree.new()
	_tree.columns = 3
	_tree.set_column_title(0, "")
	_tree.set_column_title(1, "File")
	_tree.set_column_title(2, "Line")
	_tree.set_column_expand(0, false)
	_tree.set_column_expand(1, true)
	_tree.set_column_expand(2, false)
	_tree.set_column_custom_minimum_width(0, 28)
	_tree.set_column_custom_minimum_width(2, 56)
	_tree.hide_root = true
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.item_activated.connect(_on_item_activated)
	add_child(_tree)


# ------------------------------------------------------------------ Public API

## Rebuilds the breakpoint list from an array of [code]{file, line}[/code] dictionaries.
func set_breakpoints(breakpoints: Array) -> void:
	_tree.clear()
	if breakpoints.is_empty():
		return

	var root: TreeItem = _tree.create_item()
	var sorted: Array = _sort_breakpoints(breakpoints)

	for bp: Variant in sorted:
		if not bp is Dictionary:
			continue
		var bp_dict: Dictionary = bp as Dictionary
		var file: String = bp_dict.get("file", "") as String
		var line: int = bp_dict.get("line", 0) as int
		_add_tree_item(root, file, line, true)


## Selects the breakpoint matching [param file]:[param line] if it exists.
func select_breakpoint(file: String, line: int) -> void:
	var root: TreeItem = _tree.get_root()
	if root == null:
		return
	var item: TreeItem = root.get_first_child()
	while item != null:
		var meta: Variant = item.get_metadata(0)
		if meta is Dictionary:
			var m: Dictionary = meta
			if m.get("file", "") == file and m.get("line", -1) == line:
				item.select(0)
				return
		item = item.get_next()


# ------------------------------------------------------------------ Internal: tree items

func _add_tree_item(parent: TreeItem, file: String, line: int, checked: bool) -> TreeItem:
	var item: TreeItem = _tree.create_item(parent)
	item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
	item.set_checked(0, checked)
	item.set_text(1, file)
	item.set_text(2, str(line))
	item.set_metadata(0, {"file": file, "line": line, "checked": checked})
	item.set_editable(0, true)
	return item


func _sort_breakpoints(breakpoints: Array) -> Array:
	var result: Array = breakpoints.duplicate()
	result.sort_custom(func(a: Variant, b: Variant) -> bool:
		var file_a: String = (a as Dictionary).get("file", "") as String
		var file_b: String = (b as Dictionary).get("file", "") as String
		if file_a < file_b:
			return true
		if file_a > file_b:
			return false
		var line_a: int = (a as Dictionary).get("line", 0) as int
		var line_b: int = (b as Dictionary).get("line", 0) as int
		return line_a < line_b
	)
	return result


# ------------------------------------------------------------------ Internal: interactions

func _on_add_pressed() -> void:
	var file: String = _file_input.text.strip_edges()
	if file.is_empty():
		return
	var line: int = _line_input.value as int
	_file_input.clear()
	breakpoint_added.emit(file, line - 1)  # Convert to 0-based.


func _on_item_activated() -> void:
	var selected: TreeItem = _tree.get_selected()
	if selected == null:
		return
	var meta: Variant = selected.get_metadata(0)
	if meta is Dictionary:
		var m: Dictionary = meta
		open_file_requested.emit(m.get("file", "") as String, m.get("line", 0) as int)


func _on_enable_all() -> void:
	_toggle_all(true)


func _on_disable_all() -> void:
	_toggle_all(false)


func _on_clear_all() -> void:
	clear_all_requested.emit()


func _toggle_all(checked: bool) -> void:
	var root: TreeItem = _tree.get_root()
	if root == null:
		return
	var item: TreeItem = root.get_first_child()
	while item != null:
		item.set_checked(0, checked)
		item = item.get_next()


func _process(_delta: float) -> void:
	# Detect checkbox toggles by polling metadata vs checked state.
	var root: TreeItem = _tree.get_root()
	if root == null:
		return
	var item: TreeItem = root.get_first_child()
	while item != null:
		var checked: bool = item.is_checked(0)
		var meta: Variant = item.get_metadata(0)
		if meta is Dictionary:
			var m: Dictionary = meta
			var was_checked: bool = m.get("checked", false)
			if checked != was_checked:
				m["checked"] = checked
				item.set_metadata(0, m)
				breakpoint_toggled.emit(
					m.get("file", "") as String,
					m.get("line", 0) as int,
					checked
				)
		item = item.get_next()
