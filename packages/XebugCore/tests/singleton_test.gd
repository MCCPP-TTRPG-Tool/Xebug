## Tests for the XebugConsole lazy singleton lifecycle.
extends Node

func test_instance_returns_valid() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance() returned null"}
	if not is_instance_valid(console):
		return {"ok": false, "message": "instance() returned invalid object"}
	return {"ok": true, "message": "instance() returns valid XebugConsole"}


func test_instance_is_singleton() -> Dictionary:
	var first: XebugConsole = XebugConsole.instance()
	var second: XebugConsole = XebugConsole.instance()
	if first != second:
		return {"ok": false, "message": "multiple instance() calls should return same object"}
	return {"ok": true, "message": "instance() returns singleton"}


func test_peek_instance_after_instance() -> Dictionary:
	XebugConsole.instance()
	var peeked: XebugConsole = XebugConsole.peek_instance()
	if peeked == null:
		return {"ok": false, "message": "peek_instance() returned null after instance() was called"}
	return {"ok": true, "message": "peek_instance() returns the singleton after instance()"}


func test_instance_has_builtin_commands() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	if not console.has_command("help"):
		return {"ok": false, "message": "built-in 'help' command not registered"}
	if not console.has_command("commands"):
		return {"ok": false, "message": "built-in 'commands' command not registered"}
	if not console.has_command("inspect"):
		return {"ok": false, "message": "built-in 'inspect' command not registered"}
	return {"ok": true, "message": "all built-in commands present"}


func test_get_registered_commands() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var commands: Array[String] = console.get_registered_commands()
	if commands.is_empty():
		return {"ok": false, "message": "get_registered_commands should not be empty"}
	if not "help" in commands:
		return {"ok": false, "message": "get_registered_commands should include 'help'"}
	return {"ok": true, "message": "get_registered_commands returns all commands"}


func test_get_command_metadata() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var metadata: Dictionary = console.get_command_metadata("help")
	if metadata.is_empty():
		return {"ok": false, "message": "metadata for 'help' should not be empty"}
	if not metadata.has("help"):
		return {"ok": false, "message": "metadata should have 'help' key"}
	if not metadata.has("usage"):
		return {"ok": false, "message": "metadata should have 'usage' key"}
	if not metadata.has("provider"):
		return {"ok": false, "message": "metadata should have 'provider' key"}
	return {"ok": true, "message": "get_command_metadata returns all expected keys"}


func test_get_command_metadata_unknown() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var metadata: Dictionary = console.get_command_metadata("does.not.exist")
	if not metadata.is_empty():
		return {"ok": false, "message": "metadata for unknown command should be empty"}
	return {"ok": true, "message": "unknown command metadata returns empty dict"}
