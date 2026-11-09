## Tests for result normalization (handlers returning various types).
extends Node

func test_dictionary_result() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.dict", Callable(self, "_return_dict"), "", "", "TestProvider")
	var result: Dictionary = console.execute_command("test.dict")
	console.unregister_command("test.dict")
	if not result.get("ok", false):
		return {"ok": false, "message": "dict result should have ok=true"}
	if result.get("message", "") != "custom message":
		return {"ok": false, "message": "dict result should preserve custom message"}
	return {"ok": true, "message": "dictionary result correctly normalized"}


func test_string_result() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.str", Callable(self, "_return_string"), "", "", "TestProvider")
	var result: Dictionary = console.execute_command("test.str")
	console.unregister_command("test.str")
	if not result.get("ok", false):
		return {"ok": false, "message": "string result should be wrapped as ok=true"}
	return {"ok": true, "message": "string result correctly wrapped"}


func test_bool_result() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.bool", Callable(self, "_return_bool"), "", "", "TestProvider")
	var result: Dictionary = console.execute_command("test.bool")
	console.unregister_command("test.bool")
	if not result.get("ok", false):
		return {"ok": false, "message": "bool true result should be ok=true"}
	return {"ok": true, "message": "boolean result correctly wrapped"}


func test_result_missing_command_key() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.nocommand", Callable(self, "_return_no_command"), "", "", "TestProvider")
	var result: Dictionary = console.execute_command("test.nocommand")
	console.unregister_command("test.nocommand")
	if result.get("command", "") != "test.nocommand":
		return {"ok": false, "message": "missing command key should be filled from dispatch"}
	return {"ok": true, "message": "missing command key correctly filled"}


func test_result_missing_ok_key() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.nook", Callable(self, "_return_no_ok"), "", "", "TestProvider")
	var result: Dictionary = console.execute_command("test.nook")
	console.unregister_command("test.nook")
	if not result.get("ok", false):
		return {"ok": false, "message": "missing ok key should default to true"}
	if result.get("message", "") != "no ok key":
		return {"ok": false, "message": "message should be preserved"}
	return {"ok": true, "message": "missing ok key correctly defaulted to true"}


func _return_dict(_args: PackedStringArray) -> Dictionary:
	return {"ok": true, "command": "test.dict", "message": "custom message"}


func _return_string(_args: PackedStringArray) -> String:
	return "plain string result"


func _return_bool(_args: PackedStringArray) -> bool:
	return true


func _return_no_command(_args: PackedStringArray) -> Dictionary:
	return {"ok": true, "message": "no command key"}


func _return_no_ok(_args: PackedStringArray) -> Dictionary:
	return {"command": "test.nook", "message": "no ok key"}
