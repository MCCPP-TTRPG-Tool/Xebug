## Host field facade/fallback tests.
extends Node


func test_factory_returns_textkit_or_lineedit() -> Dictionary:
	var field: XebugTextField = XebugTextFieldFactory.create({
		"tokenizer": "word",
		"single_line": true,
		"placeholder_text": "hint",
		"text": "hello",
	})
	if field == null:
		return {"ok": false, "message": "factory returned null"}
	if field.text != "hello":
		field.get_control().free()
		return {"ok": false, "message": "facade text wrong"}
	if field.placeholder_text != "hint":
		field.get_control().free()
		return {"ok": false, "message": "facade placeholder wrong"}
	var available: bool = XebugTextFieldFactory.is_textkit_available()
	if available and not field.is_textkit():
		field.get_control().free()
		return {"ok": false, "message": "TextKit present but facade used fallback"}
	if not available and field.is_textkit():
		field.get_control().free()
		return {"ok": false, "message": "TextKit absent but facade used TextKit"}
	if available:
		if not field.get_control().has_method("get_tokens"):
			field.get_control().free()
			return {"ok": false, "message": "TextKit control missing get_tokens"}
	elif not (field.get_control() is LineEdit):
		field.get_control().free()
		return {"ok": false, "message": "fallback control is not LineEdit"}
	field.get_control().free()
	return {"ok": true, "message": "factory facade/fallback ok"}
