## Tests for command registration and unregistration.
extends Node

func test_register_valid() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "XebugConsole.instance() returned null"}
	var ok: bool = console.register_command("test.valid", Callable(self, "_dummy_handler"), "A test command", "test.valid", "TestProvider")
	if not ok:
		return {"ok": false, "message": "register_command returned false for valid input"}
	if not console.has_command("test.valid"):
		return {"ok": false, "message": "has_command returned false after registration"}
	console.unregister_command("test.valid")
	return {"ok": true, "message": "registered, verified, and unregistered"}


func test_register_empty_name() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var ok: bool = console.register_command("", Callable(self, "_dummy_handler"), "", "", "")
	if ok:
		return {"ok": false, "message": "register_command should return false for empty name"}
	return {"ok": true, "message": "empty name correctly rejected"}


func test_register_case_insensitive() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("Test.Case", Callable(self, "_dummy_handler"), "", "", "TestProvider")
	var has_lower: bool = console.has_command("test.case")
	var has_upper: bool = console.has_command("TEST.CASE")
	console.unregister_command("test.case")
	if not has_lower:
		return {"ok": false, "message": "has_command('test.case') should match 'Test.Case'"}
	if not has_upper:
		return {"ok": false, "message": "has_command('TEST.CASE') should match 'Test.Case'"}
	return {"ok": true, "message": "case-insensitive lookup works"}


func test_unregister_nonexistent() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var ok: bool = console.unregister_command("does.not.exist")
	if ok:
		return {"ok": false, "message": "unregister should return false for nonexistent command"}
	return {"ok": true, "message": "nonexistent unregister correctly returned false"}


func test_register_invalid_handler() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var invalid: Callable = Callable()
	var ok: bool = console.register_command("test.bad_handler", invalid, "", "", "")
	if ok:
		return {"ok": false, "message": "register_command should reject invalid Callable"}
	return {"ok": true, "message": "invalid handler correctly rejected"}


func test_duplicate_registration_replaces() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.replace", Callable(self, "_dummy_handler"), "old", "old", "A")
	console.register_command("test.replace", Callable(self, "_dummy_handler"), "new", "new", "B")
	var metadata: Dictionary = console.get_command_metadata("test.replace")
	console.unregister_command("test.replace")
	if metadata.get("help", "") != "new":
		return {"ok": false, "message": "duplicate registration did not replace help text"}
	if metadata.get("provider", "") != "B":
		return {"ok": false, "message": "duplicate registration did not replace provider"}
	return {"ok": true, "message": "duplicate registration correctly replaced entry"}


func _dummy_handler(_args: PackedStringArray) -> Dictionary:
	return {"ok": true, "command": "test.dummy", "message": "dummy"}
