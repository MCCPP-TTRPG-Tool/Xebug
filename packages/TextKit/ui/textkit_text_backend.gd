## Internal interface between [TextKitField] and a concrete text control.
class_name TextKitTextBackend
extends RefCounted

## Emitted when the user edits the text.
signal text_changed()
## Emitted when the user submits (Enter).
signal text_submitted()
## Emitted when the caret moves.
signal caret_changed()
## Emitted when the control gains focus.
signal focus_entered()
## Emitted when the control loses focus.
signal focus_exited()


## Returns the underlying control, or null.
func get_control() -> Control:
	return null


## Returns the current raw text.
func get_text() -> String:
	return ""


## Replaces the text without emitting [signal text_changed].
func set_text(_value: String) -> void:
	pass


## Returns the placeholder text.
func get_placeholder_text() -> String:
	return ""


## Sets the placeholder text.
func set_placeholder_text(_value: String) -> void:
	pass


## Gives focus to the backend control.
func grab_focus(_hide_focus: bool = false) -> void:
	pass


## Returns whether the backend is editable.
func is_editable() -> bool:
	return false


## Sets whether the backend is editable.
func set_editable(_value: bool) -> void:
	pass


## Disconnects backend signals.
func dispose() -> void:
	pass
