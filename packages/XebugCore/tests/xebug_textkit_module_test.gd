## TextKit bridge lifecycle across present/absent TextKit builds.
##
## This test intentionally uses no static TextKit types so it also parses and
## passes in the xebug-no-textkit matrix row.
extends Node


func _textkit_present() -> bool:
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if String(entry.get("class", "")) == "TextKitField":
			return true
	return false


func test_bridge_presence_matches_textkit() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var present: bool = _textkit_present()
	var bridge: Object = console.get_textkit_bridge()
	var has_command: bool = console.has_command("textkit.fields")
	if present and bridge == null:
		return {"ok": false, "message": "TextKit bridge did not load"}
	if not present and bridge != null:
		return {"ok": false, "message": "TextKit bridge loaded without TextKit"}
	if present and not has_command:
		return {"ok": false, "message": "textkit.fields was not registered"}
	if not present and has_command:
		return {"ok": false, "message": "textkit.fields registered without TextKit"}
	return {"ok": true, "message": "bridge presence matches TextKit"}


func test_textkit_fields_command_contract() -> Dictionary:
	if not _textkit_present():
		return {"ok": true, "message": "TextKit absent; skipped"}
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("textkit.fields")
	if not bool(result.get("ok", false)):
		return {"ok": false, "message": "textkit.fields failed: %s" % String(result.get("message", ""))}
	if not result.has("result"):
		return {"ok": false, "message": "textkit.fields missing result payload"}
	return {"ok": true, "message": "textkit.fields contract ok"}
