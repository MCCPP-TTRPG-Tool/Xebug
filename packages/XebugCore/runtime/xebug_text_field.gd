## Host-side field facade that works with either a TextKit field or a LineEdit.
##
## Hosts use this facade so release builds can fall back to LineEdit without
## holding a static TextKit reference.
class_name XebugTextField
extends RefCounted

signal text_changed(new_text: String)
signal text_submitted(new_text: String)

var _control: Control = null
var _textkit: bool = false


func _init(control: Control, textkit: bool) -> void:
	_control = control
	_textkit = textkit
	if _control == null:
		return
	if _control.has_signal("text_changed"):
		_control.connect("text_changed", Callable(self, "_on_text_changed"))
	if _control.has_signal("text_submitted"):
		_control.connect("text_submitted", Callable(self, "_on_text_submitted"))


## Returns the underlying control to add to a form.
func get_control() -> Control:
	return _control


## Returns true when the control is a TextKit field.
func is_textkit() -> bool:
	return _textkit


## Field text, forwarded to the underlying control.
var text: String:
	get:
		if _control == null:
			return ""
		if _control.has_method("get_value"):
			return String(_control.call("get_value"))
		return String(_control.get("text"))
	set(value):
		if _control == null:
			return
		if _control.has_method("set_value"):
			_control.call("set_value", value, false)
		else:
			_control.set("text", value)

## Placeholder text, forwarded to the underlying control.
var placeholder_text: String:
	get:
		if _control == null:
			return ""
		return String(_control.get("placeholder_text"))
	set(value):
		if _control != null:
			_control.set("placeholder_text", value)


## Gives focus to the underlying control.
func grab_focus() -> void:
	if _control != null:
		_control.grab_focus()


## Runs host validation when a TextKit field and Xebug bridge are available.
##
## Returns JSON-safe diagnostic dictionaries. A LineEdit fallback has no
## expression-aware diagnostics and returns an empty array.
func validate(context: Object = null) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not _textkit or _control == null or not _control.has_method("validate"):
		return result
	var console: Node = XebugConsole.peek_instance()
	if console == null or not console.has_method("get_textkit_bridge"):
		return result
	var bridge: Variant = console.call("get_textkit_bridge")
	if bridge == null or not bridge.has_method("validate_field"):
		return result
	var raw: Variant = bridge.call("validate_field", _control, context)
	if raw is Array:
		var items: Array = raw
		for item: Variant in items:
			if item is Dictionary:
				result.append(item)
	return result


## Disconnects and frees the underlying control.
func dispose() -> void:
	_disconnect()
	if _control != null:
		_control.queue_free()
	_control = null


func _on_text_changed(new_text: String) -> void:
	text_changed.emit(new_text)


func _on_text_submitted(new_text: String) -> void:
	text_submitted.emit(new_text)


func _disconnect() -> void:
	if _control == null:
		return
	var changed: Callable = Callable(self, "_on_text_changed")
	if _control.has_signal("text_changed") and _control.is_connected("text_changed", changed):
		_control.disconnect("text_changed", changed)
	var submitted: Callable = Callable(self, "_on_text_submitted")
	if _control.has_signal("text_submitted") and _control.is_connected("text_submitted", submitted):
		_control.disconnect("text_submitted", submitted)
