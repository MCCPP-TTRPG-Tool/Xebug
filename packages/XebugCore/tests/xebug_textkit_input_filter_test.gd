## Xebug expression-field input filter: attach, blocked/allowed composition, and
## the row-3 undo-grouping limitation.
##
## Deliberately uses no static TextKit or bridge types so it also parses and
## passes in the xebug-no-textkit matrix row. The filter is reached through the
## public factory path and is only exercised when TextKit is present.
extends Node


func _console() -> XebugConsole:
	return XebugConsole.instance()


func _textkit_present() -> bool:
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if String(entry.get("class", "")) == "TextKitField":
			return true
	return false


func _expression_control(field_id: String) -> Control:
	var context: XebugDebugContext = XebugDebugContext.new(_console())
	var field: XebugTextField = XebugTextFieldFactory.create({
		"tokenizer": "expression",
		"single_line": true,
		"placeholder_text": field_id,
		"field_id": StringName(field_id),
		"context": context,
	})
	if field == null:
		return null
	return field.get_control()


## Drives one reactive edit: seed [param base], insert [param inserted] at
## [param at], then dispatch the control's `text_changed`: the surface the
## filter reacts to (scripted edits do not emit it in this build).
func _drive(control: Control, base: String, inserted: String, at: int) -> void:
	var editor: CodeEdit = control.call("get_editor") as CodeEdit
	if editor == null:
		return
	editor.text = ""
	if not base.is_empty():
		editor.insert_text(base, 0, 0)
	editor.set_caret_line(0)
	editor.set_caret_column(at)
	if not inserted.is_empty():
		editor.insert_text(inserted, 0, at)
		editor.set_caret_column(at + inserted.length())
	control.emit_signal("text_changed", control.call("get_value"))


func _value(control: Control) -> String:
	return String(control.call("get_value"))


func _editor(control: Control) -> CodeEdit:
	return control.call("get_editor") as CodeEdit


func test_expression_filter_blocks_control_characters() -> Dictionary:
	if not _textkit_present():
		return {"ok": true, "message": "TextKit absent; skipped"}
	var control: Control = _expression_control("test.input_filter.control")
	if control == null or _editor(control) == null:
		return {"ok": false, "message": "expression field is not TextKit-backed"}
	_drive(control, "a", String.chr(0x01) + "b", 1)
	var filtered: String = _value(control)
	control.free()
	if filtered != "ab":
		return {"ok": false, "message": "control character survived: %s" % filtered}
	return {"ok": true, "message": "control character blocked"}


func test_expression_filter_blocks_newlines() -> Dictionary:
	if not _textkit_present():
		return {"ok": true, "message": "TextKit absent; skipped"}
	var control: Control = _expression_control("test.input_filter.newline")
	if control == null or _editor(control) == null:
		return {"ok": false, "message": "expression field is not TextKit-backed"}
	_drive(control, "a", "\nb", 1)
	var filtered: String = _value(control)
	control.free()
	if filtered != "ab":
		return {"ok": false, "message": "newline survived: %s" % filtered}
	return {"ok": true, "message": "newline blocked"}


func test_expression_filter_allows_operators_and_identifiers() -> Dictionary:
	if not _textkit_present():
		return {"ok": true, "message": "TextKit absent; skipped"}
	var control: Control = _expression_control("test.input_filter.allow")
	if control == null or _editor(control) == null:
		return {"ok": false, "message": "expression field is not TextKit-backed"}
	var expression: String = "hp >= 10 and name == \"x\""
	_drive(control, "", expression, 0)
	var filtered: String = _value(control)
	control.free()
	if filtered != expression:
		return {"ok": false, "message": "allowed expression was rewritten: %s" % filtered}
	return {"ok": true, "message": "operators and identifiers pass unchanged"}


func test_expression_filter_undo_grouping_limitation() -> Dictionary:
	if not _textkit_present():
		return {"ok": true, "message": "TextKit absent; skipped"}
	var control: Control = _expression_control("test.input_filter.undo")
	var editor: CodeEdit = _editor(control)
	if editor == null:
		control.free()
		return {"ok": false, "message": "expression field is not TextKit-backed"}
	_drive(control, "a", String.chr(0x01) + "b", 1)
	var filtered: String = _value(control)
	var native: bool = editor.has_method("set_input_filter")
	editor.undo()
	var after_undo: String = _value(control)
	control.free()
	if filtered != "ab":
		return {"ok": false, "message": "control character survived before undo"}
	if native:
		# The preventive hook rejected the control character before commit, so
		# the user's allowed "b" insert is one action; one undo removes it.
		if after_undo != "a":
			return {"ok": false, "message": "native one undo was not one step, got %s" % after_undo}
		return {"ok": true, "message": "native hook keeps one undo step (blocked run never committed)"}
	if not after_undo.contains(String.chr(0x01)):
		return {"ok": false, "message": "expected one undo to restore the blocked run (row 3), got %s" % after_undo}
	return {"ok": true, "message": "row-3 undo grouping limit reproduced (one undo restores the blocked run)"}


func test_workspace_condition_and_watch_fields_are_filtered() -> Dictionary:
	if not _textkit_present():
		return {"ok": true, "message": "TextKit absent; skipped"}
	var context: XebugDebugContext = XebugDebugContext.new(_console())
	var view: XebugWorkspaceView = XebugWorkspaceView.new(context, XebugWorkspaceView.HOST_DOCK)
	add_child(view)
	var condition_facade: Variant = view.get("_bp_condition")
	var watch_facade: Variant = view.get("_watch_expression")
	if not (condition_facade is XebugTextField) or not (watch_facade is XebugTextField):
		view.queue_free()
		return {"ok": false, "message": "workspace condition/watch are not smart-field facades"}
	var condition: Control = (condition_facade as XebugTextField).get_control()
	var watch: Control = (watch_facade as XebugTextField).get_control()
	_drive(condition, "a", String.chr(0x01) + "b", 1)
	_drive(watch, "a", "\nb", 1)
	var condition_value: String = _value(condition)
	var watch_value: String = _value(watch)
	view.queue_free()
	if condition_value != "ab" or watch_value != "ab":
		return {"ok": false, "message": "workspace fields were not filtered (%s / %s)" % [condition_value, watch_value]}
	return {"ok": true, "message": "condition and watch fields block control characters and newlines"}


func test_no_textkit_expression_fallback_is_unfiltered() -> Dictionary:
	if _textkit_present():
		return {"ok": true, "message": "TextKit present; skipped"}
	var field: XebugTextField = XebugTextFieldFactory.create({
		"tokenizer": "expression",
		"single_line": true,
		"placeholder_text": "fallback",
		"field_id": "test.input_filter.fallback",
	})
	if field == null or field.is_textkit():
		return {"ok": false, "message": "expected a LineEdit fallback"}
	if not (field.get_control() is LineEdit):
		return {"ok": false, "message": "fallback control is not a LineEdit"}
	field.get_control().free()
	return {"ok": true, "message": "no-TextKit fallback has no TextKit filter"}
