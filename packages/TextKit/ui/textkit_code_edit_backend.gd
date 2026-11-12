## CodeEdit-backed implementation of [TextKitTextBackend].
class_name TextKitCodeEditBackend
extends TextKitTextBackend

var _edit: CodeEdit = null
## When true, Enter emits [signal text_submitted].
var submit_on_enter: bool = true


## Creates the CodeEdit and connects its signals.
func _init() -> void:
	_edit = CodeEdit.new()
	_edit.code_completion_enabled = false
	_edit.symbol_lookup_on_click = false
	_edit.text_changed.connect(_on_text_changed)
	_edit.caret_changed.connect(_on_caret_changed)
	_edit.focus_entered.connect(_on_focus_entered)
	_edit.focus_exited.connect(_on_focus_exited)
	_edit.gui_input.connect(_on_gui_input)


## Returns the CodeEdit control.
func get_control() -> Control:
	return _edit


## Returns the concrete editor for single-line configuration.
func get_editor() -> CodeEdit:
	return _edit


## Returns the editor text.
func get_text() -> String:
	if _edit == null:
		return ""
	return _edit.text


## Replaces the editor text without emitting text_changed.
func set_text(value: String) -> void:
	if _edit != null:
		_edit.text = value


## Returns the placeholder text.
func get_placeholder_text() -> String:
	if _edit == null:
		return ""
	return _edit.placeholder_text


## Sets the placeholder text.
func set_placeholder_text(value: String) -> void:
	if _edit != null:
		_edit.placeholder_text = value


## Focuses the editor.
func grab_focus(hide_focus: bool = false) -> void:
	if _edit != null:
		_edit.grab_focus(hide_focus)


## Returns whether the editor is editable.
func is_editable() -> bool:
	if _edit == null:
		return false
	return _edit.editable


## Sets whether the editor is editable.
func set_editable(value: bool) -> void:
	if _edit != null:
		_edit.editable = value


## Applies an edit plan as one undoable operation.
func apply_edit_plan(plan: TextKitEditPlan) -> bool:
	if _edit == null or plan == null or plan.is_empty():
		return false
	_edit.begin_complex_operation()
	for edit: TextKitEdit in plan.sorted_descending():
		var from: Vector2i = TextKitTextMap.line_column_at_offset(_edit.text, edit.span.start)
		var to: Vector2i = TextKitTextMap.line_column_at_offset(_edit.text, edit.span.end)
		_edit.remove_text(from.x, from.y, to.x, to.y)
		var insert: Vector2i = TextKitTextMap.line_column_at_offset(_edit.text, edit.span.start)
		_edit.insert_text(edit.replacement, insert.x, insert.y)
	_edit.end_complex_operation()
	return true


## Disconnects the editor signals.
func dispose() -> void:
	if _edit == null:
		return
	_edit.text_changed.disconnect(_on_text_changed)
	_edit.caret_changed.disconnect(_on_caret_changed)
	_edit.focus_entered.disconnect(_on_focus_entered)
	_edit.focus_exited.disconnect(_on_focus_exited)
	_edit.gui_input.disconnect(_on_gui_input)
	_edit = null


## Forwards the editor text_changed signal.
func _on_text_changed() -> void:
	text_changed.emit()


## Forwards the editor caret_changed signal.
func _on_caret_changed() -> void:
	caret_changed.emit()


## Forwards the editor focus_entered signal.
func _on_focus_entered() -> void:
	focus_entered.emit()


## Forwards the editor focus_exited signal.
func _on_focus_exited() -> void:
	focus_exited.emit()


## Submits on Enter when [member submit_on_enter] is enabled.
func _on_gui_input(event: InputEvent) -> void:
	if not submit_on_enter or _edit == null:
		return
	if not (event is InputEventKey):
		return
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode != KEY_ENTER and key.keycode != KEY_KP_ENTER:
		return
	text_submitted.emit()
	_edit.accept_event()
