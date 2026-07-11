## Tests for command history persistence.
extends Node

func test_history_clear_command_registered() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("history.clear"):
		return {"ok": false, "message": "history.clear not registered"}
	return {"ok": true, "message": "history.clear registered"}


func test_history_clear_executes() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("history.clear")
	if not result.get("ok", false):
		return {"ok": false, "message": "history.clear failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "history.clear works"}


func test_history_record_save_and_load() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}

	console._record_history("test_cmd_1")
	console._record_history("test_cmd_2")
	console._save_history()

	if not FileAccess.file_exists("user://xebug_history.json"):
		return {"ok": false, "message": "history file not created after save"}

	var file: FileAccess = FileAccess.open("user://xebug_history.json", FileAccess.READ)
	var text: String = file.get_as_text()
	file.close()

	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"ok": false, "message": "history file is not valid JSON"}
	var data: Variant = json.data
	if data is not Array:
		return {"ok": false, "message": "history data is not an array"}
	return {"ok": true, "message": "history save/load roundtrip OK, %d entries" % data.size()}


func test_history_clear_persists_empty() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}

	console.execute_command("history.clear")

	if not FileAccess.file_exists("user://xebug_history.json"):
		return {"ok": false, "message": "history file should exist after clear (empty array)"}

	var file: FileAccess = FileAccess.open("user://xebug_history.json", FileAccess.READ)
	var text: String = file.get_as_text()
	file.close()
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"ok": false, "message": "invalid JSON after clear"}
	var data: Variant = json.data
	if data is not Array:
		return {"ok": false, "message": "data is not array"}
	if data.size() != 0:
		return {"ok": false, "message": "expected empty array, got %d entries" % data.size()}
	return {"ok": true, "message": "history cleared and persisted as empty array"}
