## Fuzzy command palette for the debug workspace.
##
## Every registered console command is discoverable and executable through the
## normal dispatch path, so aliases and permissions are preserved.
class_name XebugCommandPalette
extends PanelContainer

var _console: XebugConsole = null
var _input: LineEdit = null
var _list: ItemList = null
var _commands: Array[String] = []


func _init(p_console: XebugConsole) -> void:
	_console = p_console
	custom_minimum_size = Vector2(460, 280)


func _ready() -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.12, 0.98)
	style.border_color = Color(0.25, 0.45, 0.8, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	add_theme_stylebox_override("panel", style)

	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	add_child(box)

	var title: Label = Label.new()
	title.text = "Command Palette"
	box.add_child(title)

	_input = LineEdit.new()
	_input.placeholder_text = "Type a command…"
	_input.text_changed.connect(_on_text_changed)
	_input.text_submitted.connect(_on_text_submitted)
	box.add_child(_input)

	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_activated.connect(_on_item_activated)
	box.add_child(_list)

	_refresh_commands()


## Opens the palette and focuses the filter field.
func open() -> void:
	_refresh_commands()
	_filter("")
	_input.grab_focus()


## Rebuilds the command index from the registry.
func refresh_commands() -> void:
	_refresh_commands()


## Closes the palette.
func close() -> void:
	visible = false


func _refresh_commands() -> void:
	_commands.clear()
	if _console == null:
		return
	for command: String in _console.get_registered_commands():
		_commands.append(command)
	_commands.sort()


func _filter(p_text: String) -> void:
	var matches: Array[String] = matching_commands(p_text)
	_list.clear()
	for command: String in matches:
		var index: int = _list.add_item(command)
		_list.set_item_metadata(index, command)
	if _list.item_count > 0:
		_list.select(0)


## Returns commands matching [param p_text], prefix matches first.
func matching_commands(p_text: String) -> Array[String]:
	var query: String = p_text.strip_edges().to_lower()
	var matches: Array[String] = []
	for command: String in _commands:
		var lowered: String = command.to_lower()
		if query.is_empty() or lowered.contains(query):
			matches.append(command)
	matches.sort_custom(func(a: String, b: String) -> bool:
		var a_prefix: bool = a.to_lower().begins_with(query)
		var b_prefix: bool = b.to_lower().begins_with(query)
		if a_prefix != b_prefix:
			return a_prefix
		return a < b
	)
	return matches


func _on_text_changed(p_text: String) -> void:
	_filter(p_text)


func _on_text_submitted(_p_text: String) -> void:
	_execute_selected()


func _on_item_activated(p_index: int) -> void:
	_execute_index(p_index)


func _execute_selected() -> void:
	var selected: PackedInt32Array = _list.get_selected_items()
	if selected.is_empty():
		return
	_execute_index(selected[0])


func _execute_index(p_index: int) -> void:
	if p_index < 0 or p_index >= _list.item_count:
		return
	var command: Variant = _list.get_item_metadata(p_index)
	if command != null and _console != null:
		_console.execute_command(String(command))
