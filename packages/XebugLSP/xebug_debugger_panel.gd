## Runtime debugger panel consuming the GDScript debug client.
##
## Displays a call stack tree, variable inspector, step-control toolbar,
## and a scrolling output log of [code]print()[/code] calls from the
## debugged game.  All controls are disabled when no debug session is active.
##
## Does [b]not[/b] own a debug client — the plugin bridges user actions
## and feeds data via the public API methods.
class_name XebugDebuggerPanel
extends VBoxContainer

## Emitted when the user presses a step-control button.
signal continue_pressed()
signal step_over_pressed()
signal step_into_pressed()
signal step_out_pressed()
signal pause_pressed()

## Emitted when the user selects a stack frame.
signal stack_frame_selected(frame_index: int)

## Emitted when the user expands a variable to fetch its children.
signal variable_expand_requested(variable_path: String)

const MAX_OUTPUT_LINES: int = 500

var _continue_btn: Button = null
var _step_over_btn: Button = null
var _step_into_btn: Button = null
var _step_out_btn: Button = null
var _pause_btn: Button = null

var _stack_tree: Tree = null
var _variable_tree: Tree = null
var _output_log: RichTextLabel = null

var _output_line_count: int = 0


# ------------------------------------------------------------------ Lifecycle

func _ready() -> void:
	_build_ui()
	set_session_active(false)


func _build_ui() -> void:
	add_theme_constant_override("separation", 4)

	# ---- step toolbar ----
	var toolbar: HBoxContainer = HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 4)

	_continue_btn = _make_tool_button("Continue", continue_pressed)
	_step_over_btn = _make_tool_button("Over", step_over_pressed)
	_step_into_btn = _make_tool_button("Into", step_into_pressed)
	_step_out_btn = _make_tool_button("Out", step_out_pressed)
	_pause_btn = _make_tool_button("Pause", pause_pressed)

	toolbar.add_child(_continue_btn)
	toolbar.add_child(_step_over_btn)
	toolbar.add_child(_step_into_btn)
	toolbar.add_child(_step_out_btn)
	toolbar.add_child(_pause_btn)

	add_child(toolbar)

	# ---- split pane: stack + variables ----
	var split: HSplitContainer = HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL

	# Left: stack
	var stack_box: VBoxContainer = VBoxContainer.new()
	var stack_label: Label = Label.new()
	stack_label.text = "Call Stack"
	stack_box.add_child(stack_label)

	_stack_tree = Tree.new()
	_stack_tree.columns = 1
	_stack_tree.set_column_title(0, "Frame")
	_stack_tree.hide_root = true
	_stack_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stack_tree.item_selected.connect(_on_stack_selected)
	stack_box.add_child(_stack_tree)
	split.add_child(stack_box)

	# Right: variables
	var var_box: VBoxContainer = VBoxContainer.new()
	var var_label: Label = Label.new()
	var_label.text = "Variables"
	var_box.add_child(var_label)

	_variable_tree = Tree.new()
	_variable_tree.columns = 3
	_variable_tree.set_column_title(0, "Name")
	_variable_tree.set_column_title(1, "Value")
	_variable_tree.set_column_title(2, "Type")
	_variable_tree.set_column_expand(0, false)
	_variable_tree.set_column_expand(1, true)
	_variable_tree.set_column_expand(2, false)
	_variable_tree.set_column_custom_minimum_width(0, 120)
	_variable_tree.set_column_custom_minimum_width(2, 80)
	_variable_tree.hide_root = true
	_variable_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_variable_tree.item_collapsed.connect(_on_variable_collapsed)
	var_box.add_child(_variable_tree)
	split.add_child(var_box)

	add_child(split)

	# ---- output log ----
	var out_label: Label = Label.new()
	out_label.text = "Output"
	add_child(out_label)

	_output_log = RichTextLabel.new()
	_output_log.bbcode_enabled = true
	_output_log.scroll_following = true
	_output_log.custom_minimum_size = Vector2(0, 100)
	_output_log.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	add_child(_output_log)


func _make_tool_button(text: String, sig: Signal) -> Button:
	var btn: Button = Button.new()
	btn.text = text
	btn.pressed.connect(func() -> void: sig.emit())
	return btn


# ------------------------------------------------------------------ Public API

## Enables or disables all interactive controls.
func set_session_active(active: bool) -> void:
	_continue_btn.disabled = not active
	_step_over_btn.disabled = not active
	_step_into_btn.disabled = not active
	_step_out_btn.disabled = not active
	_pause_btn.disabled = not active

	if not active:
		clear()


## Populates the call stack tree from the [code]get_stack_dump[/code] response.
func update_stack(stack: Array) -> void:
	_stack_tree.clear()
	if stack.is_empty():
		return

	var root: TreeItem = _stack_tree.create_item()
	for i: int in range(stack.size()):
		var frame: Variant = stack[i]
		if not frame is Dictionary:
			continue
		var f: Dictionary = frame as Dictionary
		var func_name: String = f.get("function", "?") as String
		var file: String = f.get("file", "") as String
		var line: int = f.get("line", -1) as int

		var item: TreeItem = _stack_tree.create_item(root)
		item.set_text(0, "%d. %s  (%s:%d)" % [i, func_name, file.get_file(), line + 1])
		item.set_metadata(0, {"frame_index": i, "file": file, "line": line})

	# Auto-select top frame.
	if root.get_first_child() != null:
		root.get_first_child().select(0)
		_on_stack_selected()


## Populates the variable inspector from a [code]get_variable[/code] response.
## [param parent_item] The tree item under which to add variables (null for root).
## [param variables] Array of variable dictionaries.
func update_variables(parent_item: TreeItem, variables: Array) -> void:
	# Clear existing children of parent_item (or whole tree if null).
	if parent_item == null:
		_variable_tree.clear()
		var root: TreeItem = _variable_tree.create_item()
		for v: Variant in variables:
			if v is Dictionary:
				_add_variable_item(root, v as Dictionary)
	else:
		_clear_children(parent_item)
		for v: Variant in variables:
			if v is Dictionary:
				_add_variable_item(parent_item, v as Dictionary)


## Appends a line of text to the output log.
func append_output(text: String) -> void:
	_output_log.append_text(text)
	_output_line_count += 1
	if _output_line_count > MAX_OUTPUT_LINES:
		_trim_output()


## Resets all displays.
func clear() -> void:
	_stack_tree.clear()
	_variable_tree.clear()
	_output_log.clear()
	_output_line_count = 0


# ------------------------------------------------------------------ Internal: variable tree

func _add_variable_item(parent: TreeItem, data: Dictionary) -> TreeItem:
	var name: String = data.get("name", "") as String
	var value: Variant = data.get("value", "")
	var type_str: String = data.get("type", "") as String
	var sub_values: Variant = data.get("sub_values", null)

	var item: TreeItem = _variable_tree.create_item(parent)
	item.set_text(0, name)
	item.set_text(1, str(value))
	item.set_text(2, type_str)
	item.set_metadata(0, {"name": name, "path": name})

	# Add children eagerly if sub_values are provided.
	if sub_values != null:
		if sub_values is Array:
			for sv: Variant in (sub_values as Array):
				if sv is Dictionary:
					var sv_dict: Dictionary = sv as Dictionary
					var child: TreeItem = _add_variable_item(item, sv_dict)
					# Prepend parent path.
					child.set_metadata(0, {"name": sv_dict.get("name", ""), "path": name + "." + (sv_dict.get("name", "") as String)})
		elif sub_values is Dictionary:
			for key: String in (sub_values as Dictionary):
				var child_data: Dictionary = {
					"name": key,
					"value": str((sub_values as Dictionary).get(key, "")),
					"type": "",
				}
				var child: TreeItem = _add_variable_item(item, child_data)
				child.set_metadata(0, {"name": key, "path": name + "." + key})

	# Color-code by type.
	match type_str:
		"int", "float": item.set_custom_color(1, Color(0.6, 0.8, 1.0))
		"String", "StringName": item.set_custom_color(1, Color(0.8, 0.9, 0.6))
		"bool": item.set_custom_color(1, Color(1.0, 0.7, 0.4))
		"Vector2", "Vector3", "Vector4": item.set_custom_color(1, Color(0.7, 0.8, 1.0))
		"Color": item.set_custom_color(1, Color(0.9, 0.7, 1.0))
		"nil", "Nil", "null": item.set_custom_color(1, Color(0.5, 0.5, 0.5))

	return item


func _clear_children(item: TreeItem) -> void:
	var child: TreeItem = item.get_first_child()
	while child != null:
		var next_child: TreeItem = child.get_next()
		item.remove_child(child)
		child = next_child


# ------------------------------------------------------------------ Internal: interactions

func _on_stack_selected() -> void:
	var selected: TreeItem = _stack_tree.get_selected()
	if selected == null:
		return
	var meta: Variant = selected.get_metadata(0)
	if meta is Dictionary:
		var m: Dictionary = meta
		stack_frame_selected.emit(m.get("frame_index", 0) as int)


func _on_variable_collapsed(_item: TreeItem) -> void:
	pass  # Expanding handled by stack_frame_selected → variable_expand_requested.


# ------------------------------------------------------------------ Internal: output trimming

func _trim_output() -> void:
	var text: String = _output_log.text
	var lines: PackedStringArray = text.split("\n")
	var excess: int = lines.size() - MAX_OUTPUT_LINES
	if excess <= 0:
		return
	var keep: PackedStringArray = PackedStringArray()
	for i: int in range(excess, lines.size()):
		keep.append(lines[i])
	_output_log.text = "\n".join(keep)
	_output_line_count = keep.size()
