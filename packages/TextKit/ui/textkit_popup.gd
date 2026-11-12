## A keyboard-first action menu and suggestion popup for TextKit fields.
##
## [PopupPanel] is a [Window], not a [Control]: [method show_at] uses global
## viewport coordinates and works for both embedded and native subwindows. The
## popup has explicit states and can be constructed and driven without being
## shown, which keeps it testable in a headless suite.
class_name TextKitPopup
extends PopupPanel

## Popup states. [constant State.CLOSED] is the only state where input is off.
enum State {
	CLOSED,
	ACTIONS,
	SUGGESTIONS_LOADING,
	SUGGESTIONS_READY,
	EMPTY,
	ERROR,
	ONE_DEFAULT_ENTRY,
}

## Emitted when an entry is accepted.
signal entry_selected(entry: TextKitEntry)
## Emitted with [signal entry_selected] for hosts that prefer the newer name.
signal entry_accepted(entry: TextKitEntry)
## Emitted when the highlighted suggestion changes.
signal suggestion_highlighted(entry: TextKitEntry)
## Emitted when an action is accepted.
signal action_selected(action: TextKitAction)
## Emitted when the popup is dismissed without an acceptance.
signal cancelled()
## Emitted after the popup closes for any reason.
signal closed()
## Emitted when [member state] changes.
signal state_changed(state: int)

const DEFAULT_SIZE: Vector2i = Vector2i(280, 200)
const SCREEN_MARGIN: int = 4
const ROW_HEADER: int = 0
const ROW_ENTRY: int = 1
const ROW_ACTION: int = 2
const ROW_TEXT: int = 3

var _state: int = State.CLOSED
var _entries: Array[TextKitEntry] = []
var _actions: Array[TextKitAction] = []
var _action_context: Dictionary = {}
var _rows: Array[Dictionary] = []
var _categories: Array[StringName] = []
var _selected_entry_index: int = -1
var _selected_action_index: int = -1
var _selected_row: int = -1
var _default_entry: TextKitEntry = null
var _error_message: String = ""
var _has_more: bool = false
var _accepting: bool = false

var _header: Label = null
var _list: ItemList = null
var _status: Label = null


## Builds the popup UI. The popup is not shown.
func _init() -> void:
	transient = true
	exclusive = false
	unresizable = true
	size = DEFAULT_SIZE
	title = "TextKit"
	popup_hide.connect(_on_popup_hide)
	close_requested.connect(_on_close_requested)

	var margin: MarginContainer = MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)

	var layout: VBoxContainer = VBoxContainer.new()
	margin.add_child(layout)

	_header = Label.new()
	layout.add_child(_header)

	_list = ItemList.new()
	_list.focus_mode = Control.FOCUS_ALL
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_activated.connect(_on_item_activated)
	_list.item_selected.connect(_on_item_selected)
	_list.gui_input.connect(_on_list_gui_input)
	layout.add_child(_list)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(_status)
	_update_header("Suggestions")


## Returns the current state.
func get_state() -> int:
	return _state


## Returns the state as a stable lowercase name.
func get_state_name() -> StringName:
	match _state:
		State.ACTIONS:
			return &"actions"
		State.SUGGESTIONS_LOADING:
			return &"suggestions-loading"
		State.SUGGESTIONS_READY:
			return &"suggestions-ready"
		State.EMPTY:
			return &"empty"
		State.ERROR:
			return &"error"
		State.ONE_DEFAULT_ENTRY:
			return &"one-default-entry"
		_:
			return &"closed"


## Returns the current entries.
func get_entries() -> Array[TextKitEntry]:
	return _entries


## Returns the current actions.
func get_actions() -> Array[TextKitAction]:
	return _actions


## Returns the error message shown in [constant State.ERROR].
func get_error_message() -> String:
	return _error_message


## Returns the status row text (used by tests).
func get_status_text() -> String:
	if _status == null:
		return ""
	return _status.text


## Returns the suggestion list control.
func get_list_control() -> ItemList:
	return _list


## Returns true when the popup is visible.
func is_open() -> bool:
	return visible


## Returns true when the popup runs as a native OS subwindow.
##
## Embedded subwindows use viewport coordinates; native subwindows use screen
## coordinates. [method show_for_anchor] consistently takes global coordinates
## from the field so hosts can pass either anchor space.
func is_native_subwindow() -> bool:
	return is_inside_tree() and not is_embedded()


## Returns true when the one-default-entry chip is active.
func is_default_entry() -> bool:
	return _default_entry != null


## Replaces the popup contents with an action menu.
func set_actions(actions: Array[TextKitAction], context: Dictionary = {}) -> void:
	_entries.clear()
	_actions.clear()
	_categories.clear()
	_default_entry = null
	_error_message = ""
	_has_more = false
	_action_context = context.duplicate()
	var records: Array[Dictionary] = []
	for index: int in range(actions.size()):
		var action: TextKitAction = actions[index]
		if action != null:
			records.append({"action": action, "index": index})
	records.sort_custom(_compare_action_records)
	for record: Dictionary in records:
		_actions.append(record["action"])
	_selected_entry_index = -1
	_selected_action_index = -1
	_selected_row = -1
	_rebuild_actions()
	_update_header("Actions")
	if _actions.is_empty():
		_set_state(State.EMPTY)
		_status.text = "No actions"
	else:
		_set_state(State.ACTIONS)
		_status.text = "%d action(s)" % _actions.size()
		_select_first()


## Replaces the popup contents with ready suggestions.
func set_entries(entries: Array[TextKitEntry], has_more: bool = false) -> void:
	_actions.clear()
	_categories.clear()
	_default_entry = null
	_error_message = ""
	_has_more = has_more
	_entries = _dedupe_entries(entries)
	_selected_entry_index = -1
	_selected_action_index = -1
	_selected_row = -1
	_rebuild_entries()
	_update_header("Suggestions")
	if _entries.is_empty():
		_set_state(State.EMPTY)
		_status.text = "No suggestions"
	else:
		_set_state(State.SUGGESTIONS_READY)
		_status.text = "%d suggestion(s)" % _entries.size()
		_select_first()


## Shows exactly one entry as a non-actionable default chip.
##
## The entry is never inserted automatically; call [method accept_default] only
## after an explicit user accept.
func set_one_default_entry(entry: TextKitEntry) -> void:
	if entry == null:
		set_entries([])
		return
	_actions.clear()
	_categories.clear()
	_error_message = ""
	_has_more = false
	_entries = [entry]
	_default_entry = entry
	_selected_entry_index = -1
	_selected_action_index = -1
	_selected_row = -1
	_rebuild_entries()
	_update_header("Default")
	_set_state(State.ONE_DEFAULT_ENTRY)
	_status.text = "1 default entry"
	if _list != null:
		_list.deselect_all()


## Puts the popup into [constant State.SUGGESTIONS_LOADING].
func set_loading(message: String = "Loading suggestions...") -> void:
	_entries.clear()
	_actions.clear()
	_categories.clear()
	_default_entry = null
	_error_message = ""
	_has_more = false
	_rows.clear()
	_selected_entry_index = -1
	_selected_action_index = -1
	_selected_row = -1
	if _list != null:
		_list.clear()
	_update_header("Suggestions")
	_status.text = message
	_set_state(State.SUGGESTIONS_LOADING)


## Puts the popup into [constant State.ERROR] with [param message].
func set_error(message: String) -> void:
	_entries.clear()
	_actions.clear()
	_categories.clear()
	_default_entry = null
	_error_message = message
	_has_more = false
	_rows.clear()
	_selected_entry_index = -1
	_selected_action_index = -1
	_selected_row = -1
	if _list != null:
		_list.clear()
	_update_header("Error")
	_status.text = message
	_set_state(State.ERROR)


## Returns the selected entry index, or -1.
func get_selected_index() -> int:
	return _selected_entry_index


## Returns the selected action index, or -1.
func get_selected_action_index() -> int:
	return _selected_action_index


## Returns the selected entry, or null.
func get_selected_entry() -> TextKitEntry:
	if _selected_entry_index < 0 or _selected_entry_index >= _entries.size():
		return null
	return _entries[_selected_entry_index]


## Returns the selected action, or null.
func get_selected_action() -> TextKitAction:
	if _selected_action_index < 0 or _selected_action_index >= _actions.size():
		return null
	return _actions[_selected_action_index]


## Moves the selection by [param delta], wrapping at the ends.
func move_selection(delta: int) -> void:
	if _rows.is_empty() or delta == 0:
		return
	var current: int = _selected_row
	if current < 0 or current >= _rows.size():
		current = -1
	var step: int = 1 if delta > 0 else -1
	var remaining: int = absi(delta)
	while remaining > 0:
		var index: int = current
		var found: bool = false
		for _attempt: int in range(_rows.size()):
			index = wrapi(index + step, 0, _rows.size())
			if bool(_rows[index].get("selectable", false)):
				found = true
				break
		if not found:
			return
		current = index
		remaining -= 1
	_select_row(current)


## Cycles to the next or previous category.
func cycle_category(delta: int) -> void:
	if _entries.is_empty() or _categories.size() <= 1:
		return
	var current_category: StringName = &""
	var current_entry: TextKitEntry = get_selected_entry()
	if current_entry != null:
		current_category = current_entry.category
	var category_index: int = _categories.find(current_category)
	var step: int = 1 if delta >= 0 else -1
	for _attempt: int in range(_categories.size()):
		category_index = wrapi(category_index + step, 0, _categories.size())
		var target: int = _first_entry_index_for_category(_categories[category_index])
		if target >= 0:
			_select_entry(target)
			return


## Accepts the selected entry and closes the popup.
##
## Returns the accepted entry, or null when nothing is selectable.
func accept_selected() -> TextKitEntry:
	if _state == State.ONE_DEFAULT_ENTRY:
		return null
	var entry: TextKitEntry = get_selected_entry()
	if entry == null:
		return null
	_accepting = true
	entry_selected.emit(entry)
	entry_accepted.emit(entry)
	_close_for_accept()
	_accepting = false
	return entry


## Accepts the one-default-entry chip and closes the popup.
func accept_default() -> TextKitEntry:
	var entry: TextKitEntry = _default_entry
	if entry == null:
		return null
	_accepting = true
	entry_selected.emit(entry)
	entry_accepted.emit(entry)
	_close_for_accept()
	_accepting = false
	return entry


## Accepts the selected action and closes the popup unless its callback returns
## false.
func accept_action() -> TextKitAction:
	var action: TextKitAction = get_selected_action()
	if action == null:
		return null
	if not _is_action_enabled(action):
		return null
	if action.callback.is_valid():
		var result: Variant = action.callback.call(_action_context)
		if result is bool and not bool(result):
			return action
	_accepting = true
	action_selected.emit(action)
	_close_for_accept()
	_accepting = false
	return action


## Handles a key event, returning true when it was consumed.
func handle_key(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return false
	match key.keycode:
		KEY_ESCAPE:
			_cancel()
			return true
		KEY_UP:
			move_selection(-1)
			return true
		KEY_DOWN:
			move_selection(1)
			return true
		KEY_PAGEUP:
			move_selection(-5)
			return true
		KEY_PAGEDOWN:
			move_selection(5)
			return true
		KEY_HOME:
			move_selection(-_rows.size())
			return true
		KEY_END:
			move_selection(_rows.size())
			return true
		KEY_ENTER, KEY_KP_ENTER:
			_accept_current()
			return true
		KEY_SPACE:
			if _state == State.ONE_DEFAULT_ENTRY:
				accept_default()
				return true
			return false
		KEY_TAB:
			if key.ctrl_pressed:
				cycle_category(1)
				return true
			return false
		KEY_LEFT:
			if key.alt_pressed:
				cycle_category(-1)
				return true
			return false
		KEY_RIGHT:
			if key.alt_pressed:
				cycle_category(1)
				return true
			return false
	return false


## Shows the popup at [param rect] in global coordinates.
func show_at(rect: Rect2i) -> void:
	var clamped: Rect2i = clamp_rect(rect, _viewport_rect())
	size = clamped.size
	if not is_inside_tree():
		return
	popup(clamped)
	if _list != null:
		_list.grab_focus()


## Shows the popup next to [param anchor] in global coordinates.
##
## The popup flips above the anchor when there is not enough room below and is
## clamped to [param viewport_rect]. An empty viewport rect means the popup's
## own viewport, falling back to the anchor rect when not in a tree.
func show_for_anchor(anchor: Rect2, viewport_rect: Rect2 = Rect2()) -> void:
	var viewport: Rect2 = viewport_rect
	if viewport.size.x <= 0.0 or viewport.size.y <= 0.0:
		viewport = _viewport_rect()
	if viewport.size.x <= 0.0 or viewport.size.y <= 0.0:
		viewport = Rect2(anchor.position, anchor.size)
	var target: Rect2i = anchor_rect(anchor, viewport, size)
	show_at(target)


## Closes the popup and emits [signal cancelled] when it was open.
func close_popup() -> void:
	if visible:
		hide()
		return
	if _state == State.CLOSED:
		return
	_set_state(State.CLOSED)
	cancelled.emit()
	closed.emit()


## Returns a clamped popup rect for [param anchor].
static func anchor_rect(
	anchor: Rect2,
	viewport: Rect2,
	popup_size: Vector2i,
	margin: int = SCREEN_MARGIN
) -> Rect2i:
	var width: int = maxi(popup_size.x, 1)
	var height: int = maxi(popup_size.y, 1)
	var x: int = int(anchor.position.x)
	var y: int = int(anchor.position.y + anchor.size.y)
	var viewport_bottom: float = viewport.position.y + viewport.size.y
	var viewport_top: float = viewport.position.y
	if float(y + height) > viewport_bottom - margin:
		y = int(anchor.position.y) - height
	if float(y) < viewport_top + margin:
		y = int(anchor.position.y + anchor.size.y)
	return clamp_rect(Rect2i(Vector2i(x, y), Vector2i(width, height)), viewport, margin)


## Clamps [param rect] inside [param viewport].
static func clamp_rect(
	rect: Rect2i,
	viewport: Rect2,
	margin: int = SCREEN_MARGIN
) -> Rect2i:
	if viewport.size.x <= 0.0 or viewport.size.y <= 0.0:
		return rect
	var min_x: int = int(viewport.position.x) + margin
	var min_y: int = int(viewport.position.y) + margin
	var max_x: int = int(viewport.position.x + viewport.size.x) - rect.size.x - margin
	var max_y: int = int(viewport.position.y + viewport.size.y) - rect.size.y - margin
	var x: int = clampi(rect.position.x, mini(min_x, max_x), maxi(min_x, max_x))
	var y: int = clampi(rect.position.y, mini(min_y, max_y), maxi(min_y, max_y))
	return Rect2i(Vector2i(x, y), rect.size)


## Routes keyboard input from the popup window.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not handle_key(event):
		return
	if is_inside_tree():
		get_viewport().set_input_as_handled()


## Handles keys when the item list has focus.
func _on_list_gui_input(event: InputEvent) -> void:
	if handle_key(event) and _list != null:
		_list.accept_event()


## Accepts the current row for the active state.
func _accept_current() -> void:
	if _state == State.ACTIONS:
		accept_action()
		return
	if _state == State.ONE_DEFAULT_ENTRY:
		accept_default()
		return
	accept_selected()


## Emits cancellation and closes.
func _cancel() -> void:
	_accepting = false
	if visible:
		hide()
		return
	if _state == State.CLOSED:
		return
	_set_state(State.CLOSED)
	cancelled.emit()
	closed.emit()


## Closes after an acceptance without emitting [signal cancelled].
func _close_for_accept() -> void:
	if _state == State.CLOSED:
		return
	if visible:
		hide()
	else:
		_set_state(State.CLOSED)
		closed.emit()


## Rebuilds the list for the current actions.
func _rebuild_actions() -> void:
	_rows.clear()
	if _list == null:
		return
	_list.clear()
	for index: int in range(_actions.size()):
		var action: TextKitAction = _actions[index]
		var item_index: int = _list.add_item(_action_label(action))
		var enabled: bool = _is_action_enabled(action)
		_list.set_item_disabled(item_index, not enabled)
		_rows.append({
			"kind": ROW_ACTION,
			"index": index,
			"item": item_index,
			"selectable": enabled,
		})


## Rebuilds the list for the current entries, grouped by category.
func _rebuild_entries() -> void:
	_rows.clear()
	_categories.clear()
	if _list == null:
		return
	_list.clear()
	var current_category: StringName = &""
	var has_category: bool = false
	for index: int in range(_entries.size()):
		var entry: TextKitEntry = _entries[index]
		if entry.category != current_category:
			current_category = entry.category
			has_category = not current_category.is_empty()
			if has_category:
				var header_index: int = _list.add_item(String(current_category))
				_list.set_item_disabled(header_index, true)
				_rows.append({
					"kind": ROW_HEADER,
					"index": -1,
					"item": header_index,
					"selectable": false,
				})
				if not _categories.has(current_category):
					_categories.append(current_category)
		var item_index: int = _list.add_item(entry.display_label())
		if not entry.description.is_empty():
			_list.set_item_tooltip(item_index, entry.description)
		var selectable: bool = _default_entry == null
		if not selectable:
			_list.set_item_disabled(item_index, true)
		_rows.append({
			"kind": ROW_ENTRY,
			"index": index,
			"item": item_index,
			"selectable": selectable,
		})
	if _has_more:
		var more_index: int = _list.add_item("More...")
		_list.set_item_disabled(more_index, true)
		_rows.append({
			"kind": ROW_TEXT,
			"index": -1,
			"item": more_index,
			"selectable": false,
		})


## Sorts action records by [member TextKitAction.order] then insertion order.
static func _compare_action_records(a: Dictionary, b: Dictionary) -> bool:
	var a_action: TextKitAction = a.get("action")
	var b_action: TextKitAction = b.get("action")
	if a_action.order != b_action.order:
		return a_action.order < b_action.order
	return int(a.get("index", 0)) < int(b.get("index", 0))


## Returns the first entry index in [param category].
func _first_entry_index_for_category(category: StringName) -> int:
	for index: int in range(_entries.size()):
		if _entries[index].category == category:
			return index
	return -1


## Selects the first selectable row.
func _select_first() -> void:
	for index: int in range(_rows.size()):
		if bool(_rows[index].get("selectable", false)):
			_select_row(index)
			return


## Selects [param row] and updates the entry/action indices.
func _select_row(row: int) -> void:
	if row < 0 or row >= _rows.size():
		return
	if not bool(_rows[row].get("selectable", false)):
		return
	_selected_row = row
	if _list != null and int(_rows[row].get("item", -1)) >= 0:
		_list.select(int(_rows[row].get("item", -1)))
		_list.ensure_current_is_visible()
	var kind: int = int(_rows[row].get("kind", ROW_TEXT))
	if kind == ROW_ENTRY:
		_selected_entry_index = int(_rows[row].get("index", -1))
		_selected_action_index = -1
		var entry: TextKitEntry = get_selected_entry()
		if entry != null:
			suggestion_highlighted.emit(entry)
	elif kind == ROW_ACTION:
		_selected_entry_index = -1
		_selected_action_index = int(_rows[row].get("index", -1))


## Selects the row for [param entry_index].
func _select_entry(entry_index: int) -> void:
	for row: int in range(_rows.size()):
		if int(_rows[row].get("kind", ROW_TEXT)) != ROW_ENTRY:
			continue
		if int(_rows[row].get("index", -1)) == entry_index:
			_select_row(row)
			return


## Returns true when [param action] is enabled by its predicate.
func _is_action_enabled(action: TextKitAction) -> bool:
	if not action.enabled_when.is_valid():
		return true
	return bool(action.enabled_when.call(_action_context))


## Returns the display label for [param action].
func _action_label(action: TextKitAction) -> String:
	if not action.label.is_empty():
		return action.label
	var key: String = String(action.label_key)
	if not key.is_empty():
		return key
	return String(action.id)


## Sets the header text when the label exists.
func _update_header(text: String) -> void:
	if _header != null:
		_header.text = text


## Returns entries with null/duplicate values removed.
func _dedupe_entries(entries: Array[TextKitEntry]) -> Array[TextKitEntry]:
	var result: Array[TextKitEntry] = []
	var seen: Dictionary[String, bool] = {}
	for entry: TextKitEntry in entries:
		if entry == null or seen.has(entry.value):
			continue
		seen[entry.value] = true
		result.append(entry)
	return result


## Handles [signal PopupPanel.popup_hide].
func _on_popup_hide() -> void:
	var was_open: bool = _state != State.CLOSED
	_set_state(State.CLOSED)
	if not was_open:
		return
	if not _accepting:
		cancelled.emit()
	closed.emit()


## Handles a native close request.
func _on_close_requested() -> void:
	_cancel()


## Handles mouse activation of a row.
func _on_item_activated(item_index: int) -> void:
	for row: int in range(_rows.size()):
		if int(_rows[row].get("item", -1)) != item_index:
			continue
		if not bool(_rows[row].get("selectable", false)):
			return
		_select_row(row)
		if int(_rows[row].get("kind", ROW_TEXT)) == ROW_ACTION:
			accept_action()
		else:
			accept_selected()
		return


## Handles mouse selection of a row.
func _on_item_selected(item_index: int) -> void:
	for row: int in range(_rows.size()):
		if int(_rows[row].get("item", -1)) == item_index:
			if bool(_rows[row].get("selectable", false)):
				_select_row(row)
			return


## Sets [member state] and emits [signal state_changed].
func _set_state(new_state: int) -> void:
	if _state == new_state:
		return
	_state = new_state
	state_changed.emit(_state)


## Returns the visible viewport rect, or an empty rect when not in a tree.
func _viewport_rect() -> Rect2:
	if not is_inside_tree():
		return Rect2()
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return Rect2()
	return viewport.get_visible_rect()
