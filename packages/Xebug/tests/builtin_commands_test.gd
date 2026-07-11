## Tests for built-in commands (help, commands, inspect).
extends Node

func test_help_no_args() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var result: Dictionary = console.execute_command("help")
	if not result.get("ok", false):
		return {"ok": false, "message": "help should return ok=true"}
	if result.get("command", "") != "help":
		return {"ok": false, "message": "help result command should be 'help'"}
	var msg: String = String(result.get("message", ""))
	if msg.is_empty():
		return {"ok": false, "message": "help result message should not be empty"}
	return {"ok": true, "message": "help without args works"}


func test_help_with_command() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var result: Dictionary = console.execute_command("help commands")
	if not result.get("ok", false):
		return {"ok": false, "message": "help for specific command should return ok=true"}
	if not "commands" in String(result.get("message", "")).to_lower():
		return {"ok": false, "message": "help output should mention the command"}
	return {"ok": true, "message": "help with command name works"}


func test_help_unknown() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var result: Dictionary = console.execute_command("help definitely.not.a.real.command")
	if result.get("ok", true):
		return {"ok": false, "message": "help for unknown command should return ok=false"}
	return {"ok": true, "message": "help for unknown command correctly fails"}


func test_commands() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var result: Dictionary = console.execute_command("commands")
	if not result.get("ok", false):
		return {"ok": false, "message": "commands should return ok=true"}
	var names: Array = result.get("commands", [])
	if names.is_empty():
		return {"ok": false, "message": "commands result should include command list"}
	if not "help" in names:
		return {"ok": false, "message": "commands list should include 'help'"}
	if not "commands" in names:
		return {"ok": false, "message": "commands list should include 'commands'"}
	if not "inspect" in names:
		return {"ok": false, "message": "commands list should include 'inspect'"}
	return {"ok": true, "message": "commands lists all built-in"}


func test_inspect() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var result: Dictionary = console.execute_command("inspect help")
	if not result.get("ok", false):
		return {"ok": false, "message": "inspect should return ok=true"}
	var metadata: Dictionary = result.get("metadata", {})
	if metadata.is_empty():
		return {"ok": false, "message": "inspect result should include metadata"}
	if metadata.get("command", "") != "help":
		return {"ok": false, "message": "inspect metadata command should be 'help'"}
	return {"ok": true, "message": "inspect returns correct metadata"}


func test_inspect_no_args() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var result: Dictionary = console.execute_command("inspect")
	if result.get("ok", true):
		return {"ok": false, "message": "inspect without args should return ok=false"}
	return {"ok": true, "message": "inspect without args correctly fails"}


func test_inspect_unknown() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var result: Dictionary = console.execute_command("inspect definitely.not.a.real.command")
	if result.get("ok", true):
		return {"ok": false, "message": "inspect for unknown command should return ok=false"}
	return {"ok": true, "message": "inspect for unknown correctly fails"}
