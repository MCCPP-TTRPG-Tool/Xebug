## Xebug smart-field host, expression tokenizer/validator, and fallback tests.
##
## This file deliberately uses no static TextKit types so it also parses and
## passes in the xebug-no-textkit matrix row. Bridge calls are skipped when
## TextKit is absent.
extends Node


func _console() -> XebugConsole:
	return XebugConsole.instance()


func _textkit_present() -> bool:
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if String(entry.get("class", "")) == "TextKitField":
			return true
	return false


func _bridge() -> Object:
	var console: XebugConsole = _console()
	if console == null:
		return null
	return console.get_textkit_bridge()


func _codes(diagnostics: Array) -> Array[String]:
	var codes: Array[String] = []
	for item: Variant in diagnostics:
		if not item is Dictionary:
			continue
		var diagnostic: Dictionary = item
		codes.append(String(diagnostic.get("code", "")))
	return codes


func test_expression_factory_uses_textkit_when_present() -> Dictionary:
	if not _textkit_present():
		return {"ok": true, "message": "TextKit absent; skipped"}
	var context: XebugDebugContext = XebugDebugContext.new(_console())
	var field: XebugTextField = XebugTextFieldFactory.create({
		"tokenizer": "expression",
		"single_line": true,
		"placeholder_text": "condition",
		"field_id": "test.expression.factory",
		"context": context,
	})
	if field == null:
		return {"ok": false, "message": "factory returned null"}
	if not field.is_textkit():
		field.get_control().free()
		return {"ok": false, "message": "TextKit present but expression field used fallback"}
	if not field.get_control().has_method("get_tokens"):
		field.get_control().free()
		return {"ok": false, "message": "expression field control is not token-aware"}
	if field.placeholder_text != "condition":
		field.get_control().free()
		return {"ok": false, "message": "expression placeholder wrong"}
	field.text = "hp > (10"
	var diagnostics: Array[Dictionary] = field.validate(context)
	if not _codes(diagnostics).has("xebug_expression_unbalanced"):
		field.get_control().free()
		return {"ok": false, "message": "unbalanced expression was not diagnosed"}
	field.get_control().free()
	return {"ok": true, "message": "expression factory, tokenizer, and validator ok"}


func test_expression_tokenizer_kinds() -> Dictionary:
	var bridge: Object = _bridge()
	if bridge == null:
		return {"ok": true, "message": "TextKit absent; skipped"}
	var text: String = "hp >= 10 and name == \"x\""
	var tokens: Array = bridge.call("tokenize_expression", text)
	if tokens.size() < 6:
		return {"ok": false, "message": "tokenizer produced too few tokens"}
	var kinds: Dictionary[String, bool] = {}
	for item: Variant in tokens:
		if not item is Dictionary:
			return {"ok": false, "message": "tokenizer produced a non-dictionary token"}
		var token: Dictionary = item
		kinds[String(token.get("kind", ""))] = true
		var start: int = int(token.get("start", -1))
		var end: int = int(token.get("end", -1))
		if start < 0 or end <= start or end > text.length():
			return {"ok": false, "message": "token span out of range"}
	for kind: String in [
		"expression_identifier",
		"expression_operator",
		"expression_number",
		"expression_string",
	]:
		if not kinds.has(kind):
			return {"ok": false, "message": "missing token kind %s" % kind}
	return {"ok": true, "message": "expression token kinds ok"}


func test_expression_validator_balance_and_symbols() -> Dictionary:
	var bridge: Object = _bridge()
	if bridge == null:
		return {"ok": true, "message": "TextKit absent; skipped"}
	var symbols: Array[String] = ["hp"]

	var balanced: Array = bridge.call("validate_expression", "hp > 10", symbols)
	if not balanced.is_empty():
		return {"ok": false, "message": "valid expression produced diagnostics"}

	var unbalanced: Array = bridge.call("validate_expression", "hp > (10", symbols)
	if not _codes(unbalanced).has("xebug_expression_unbalanced"):
		return {"ok": false, "message": "missing unbalanced diagnostic"}

	var unknown: Array = bridge.call("validate_expression", "health > 10", symbols)
	if not _codes(unknown).has("xebug_expression_unknown_symbol"):
		return {"ok": false, "message": "missing unknown-symbol diagnostic"}

	var member: Array = bridge.call("validate_expression", "hp.value > 10", symbols)
	if _codes(member).has("xebug_expression_unknown_symbol"):
		return {"ok": false, "message": "member name should not be an unknown symbol"}

	var call_name: Array = bridge.call("validate_expression", "print(hp)", symbols)
	if _codes(call_name).has("xebug_expression_unknown_symbol"):
		return {"ok": false, "message": "call name should not be an unknown symbol"}

	var unterminated: Array = bridge.call("validate_expression", "hp == \"x", symbols)
	if not _codes(unterminated).has("xebug_expression_unterminated_string"):
		return {"ok": false, "message": "missing unterminated-string diagnostic"}

	return {"ok": true, "message": "expression validation diagnostics ok"}


func test_workspace_expression_fields_follow_textkit() -> Dictionary:
	var context: XebugDebugContext = XebugDebugContext.new(_console())
	var view: XebugWorkspaceView = XebugWorkspaceView.new(context, XebugWorkspaceView.HOST_DOCK)
	add_child(view)
	var condition: Variant = view.get("_bp_condition")
	var log_field: Variant = view.get("_bp_log")
	var watch: Variant = view.get("_watch_expression")
	view.queue_free()
	if not (condition is XebugTextField) or not (log_field is XebugTextField) \
			or not (watch is XebugTextField):
		return {"ok": false, "message": "workspace fields are not smart-field facades"}
	var condition_field: XebugTextField = condition
	var log_facade: XebugTextField = log_field
	var watch_field: XebugTextField = watch
	var present: bool = _textkit_present()
	if present:
		if not condition_field.is_textkit():
			return {"ok": false, "message": "condition did not use TextKit"}
		if not watch_field.is_textkit():
			return {"ok": false, "message": "watch did not use TextKit"}
	else:
		if condition_field.is_textkit() or watch_field.is_textkit():
			return {"ok": false, "message": "TextKit absent but expression fields used TextKit"}
		if not (condition_field.get_control() is LineEdit):
			return {"ok": false, "message": "condition did not fall back to LineEdit"}
		if not (watch_field.get_control() is LineEdit):
			return {"ok": false, "message": "watch did not fall back to LineEdit"}
	if log_facade.get_control() == null:
		return {"ok": false, "message": "log field has no control"}
	return {"ok": true, "message": "workspace expression fields follow TextKit presence"}


func test_no_textkit_expression_fallback() -> Dictionary:
	if _textkit_present():
		return {"ok": true, "message": "TextKit present; skipped"}
	var field: XebugTextField = XebugTextFieldFactory.create({
		"tokenizer": "expression",
		"single_line": true,
		"placeholder_text": "condition",
		"field_id": "test.no.textkit",
	})
	if field == null:
		return {"ok": false, "message": "fallback factory returned null"}
	if field.is_textkit():
		field.get_control().free()
		return {"ok": false, "message": "fallback claims TextKit"}
	if not (field.get_control() is LineEdit):
		field.get_control().free()
		return {"ok": false, "message": "fallback control is not LineEdit"}
	if not field.validate(null).is_empty():
		field.get_control().free()
		return {"ok": false, "message": "fallback should not report expression diagnostics"}
	field.get_control().free()
	return {"ok": true, "message": "no-TextKit LineEdit fallback ok"}
