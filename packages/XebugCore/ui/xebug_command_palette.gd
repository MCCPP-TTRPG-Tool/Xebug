## Fuzzy command palette for the debug workspace.
##
## Every registered console command is discoverable and executable through the
## normal dispatch path, so aliases and permissions are preserved.
class_name XebugCommandPalette
extends PanelContainer

const SCORE_EXACT: int = 1000
const SCORE_PREFIX: int = 800
const SCORE_WORD_PREFIX: int = 600
const SCORE_SUBSTRING: int = 400
const SCORE_EDIT_DISTANCE: int = 200
const WORD_SEPARATORS: String = " ._-/:\\@,"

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


## Returns commands ranked for [param p_text].
##
## Ranking categories, best first: exact, prefix, word-boundary prefix,
## substring, and edit distance. Equal scores break by case-sensitive prefix,
## then lexicographic command name, so results are deterministic.
func matching_commands(p_text: String) -> Array[String]:
	var query: String = p_text.strip_edges()
	if query.is_empty():
		var all_commands: Array[String] = _commands.duplicate()
		all_commands.sort()
		return all_commands

	var records: Array[Dictionary] = []
	for index: int in range(_commands.size()):
		var command: String = _commands[index]
		var score: int = score_command(command, query)
		if score < 0:
			continue
		records.append({
			"command": command,
			"score": score,
			"exact_case": command.begins_with(query),
			"index": index,
		})
	records.sort_custom(_compare_records)

	var matches: Array[String] = []
	for record: Dictionary in records:
		matches.append(String(record.get("command", "")))
	return matches


## Returns the deterministic fuzzy score for [param command], or -1.
static func score_command(command: String, query: String) -> int:
	var trimmed: String = query.strip_edges()
	if trimmed.is_empty():
		return 0
	var lowered: String = command.to_lower()
	var lowered_query: String = trimmed.to_lower()
	if command == trimmed:
		return SCORE_EXACT
	if lowered.begins_with(lowered_query):
		return SCORE_PREFIX
	if _word_prefix_match(lowered, lowered_query):
		return SCORE_WORD_PREFIX
	var substring_index: int = lowered.find(lowered_query)
	if substring_index >= 0:
		return SCORE_SUBSTRING - mini(substring_index, 99)
	var max_distance: int = maxi(1, mini(3, lowered_query.length() / 3))
	var distance: int = _levenshtein(lowered, lowered_query)
	if distance <= max_distance:
		return SCORE_EDIT_DISTANCE - distance * 10
	return -1


## Sorts fuzzy records by score, case-sensitive prefix, and command name.
static func _compare_records(a: Dictionary, b: Dictionary) -> bool:
	var a_score: int = int(a.get("score", 0))
	var b_score: int = int(b.get("score", 0))
	if a_score != b_score:
		return a_score > b_score
	var a_case: bool = bool(a.get("exact_case", false))
	var b_case: bool = bool(b.get("exact_case", false))
	if a_case != b_case:
		return a_case
	var a_command: String = String(a.get("command", ""))
	var b_command: String = String(b.get("command", ""))
	if a_command != b_command:
		return a_command < b_command
	return int(a.get("index", 0)) < int(b.get("index", 0))


## Returns true when [param query] starts a word inside [param value].
static func _word_prefix_match(value: String, query: String) -> bool:
	if query.is_empty():
		return false
	for index: int in range(1, value.length()):
		if not WORD_SEPARATORS.contains(value.substr(index - 1, 1)):
			continue
		if value.substr(index).begins_with(query):
			return true
	return false


## Returns the Levenshtein distance between [param a] and [param b].
static func _levenshtein(a: String, b: String) -> int:
	var previous: PackedInt32Array = PackedInt32Array()
	for column: int in range(b.length() + 1):
		previous.append(column)
	for row: int in range(1, a.length() + 1):
		var current: PackedInt32Array = PackedInt32Array()
		current.append(row)
		for column: int in range(1, b.length() + 1):
			var cost: int = 0 if a.substr(row - 1, 1) == b.substr(column - 1, 1) else 1
			var insert_cost: int = current[column - 1] + 1
			var delete_cost: int = previous[column] + 1
			var replace_cost: int = previous[column - 1] + cost
			current.append(mini(insert_cost, mini(delete_cost, replace_cost)))
		previous = current
	return previous[b.length()]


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
