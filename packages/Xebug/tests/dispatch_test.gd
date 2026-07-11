## Tests for command dispatch and argument passing.
extends Node

func test_execute_valid() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.echo", Callable(self, "_cmd_echo"), "", "test.echo <text>", "TestProvider")
	var result: Dictionary = console.execute_command("test.echo hello world")
	console.unregister_command("test.echo")
	if not result.get("ok", false):
		return {"ok": false, "message": "execute_command returned ok=false for valid command"}
	if result.get("command", "") != "test.echo":
		return {"ok": false, "message": "result.command should be 'test.echo'"}
	return {"ok": true, "message": "valid command executed"}


func test_execute_unknown() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var result: Dictionary = console.execute_command("completely.bogus.command.name")
	if result.get("ok", true):
		return {"ok": false, "message": "unknown command should return ok=false"}
	if result.get("command", "") != "completely.bogus.command.name":
		return {"ok": false, "message": "result.command should match the attempted command"}
	return {"ok": true, "message": "unknown command correctly rejected"}


func test_execute_empty() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var result: Dictionary = console.execute_command("")
	if result.get("ok", true):
		return {"ok": false, "message": "empty command should return ok=false"}
	return {"ok": true, "message": "empty command correctly rejected"}


func test_execute_whitespace() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var result: Dictionary = console.execute_command("   ")
	if result.get("ok", true):
		return {"ok": false, "message": "whitespace-only command should return ok=false"}
	return {"ok": true, "message": "whitespace-only command correctly rejected"}


func test_quoted_args() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.say", Callable(self, "_cmd_capture_args"), "", "test.say <text>", "TestProvider")
	var result: Dictionary = console.execute_command('test.say "hello world"')
	console.unregister_command("test.say")
	if not result.get("ok", false):
		return {"ok": false, "message": "command with quoted args failed"}
	var captured: Array = result.get("args", [])
	if captured.size() != 1:
		return {"ok": false, "message": "quoted args should produce 1 argument, got %d" % captured.size()}
	if captured[0] != "hello world":
		return {"ok": false, "message": "quoted arg should be 'hello world', got '%s'" % String(captured[0])}
	return {"ok": true, "message": "quoted args correctly parsed"}


func test_multiple_args() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.multi", Callable(self, "_cmd_capture_args"), "", "test.multi <a> <b> <c>", "TestProvider")
	var result: Dictionary = console.execute_command("test.multi alpha beta gamma")
	console.unregister_command("test.multi")
	var captured: Array = result.get("args", [])
	if captured.size() != 3:
		return {"ok": false, "message": "expected 3 args, got %d" % captured.size()}
	if captured[0] != "alpha" or captured[1] != "beta" or captured[2] != "gamma":
		return {"ok": false, "message": "args do not match input"}
	return {"ok": true, "message": "multiple args correctly passed"}


func test_case_insensitive_dispatch() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.CaseTest", Callable(self, "_cmd_echo"), "", "", "TestProvider")
	var result: Dictionary = console.execute_command("TEST.casetest")
	console.unregister_command("test.casetest")
	if not result.get("ok", false):
		return {"ok": false, "message": "case-insensitive dispatch failed"}
	return {"ok": true, "message": "case-insensitive dispatch works"}


func test_destructive_blocked_without_confirm() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.danger", Callable(self, "_cmd_echo"), "", "", "TestProvider")
	console.set_command_permission("test.danger", "destructive")
	var result: Dictionary = console.execute_command("test.danger boom")
	console.unregister_command("test.danger")
	if result.get("ok", true):
		return {"ok": false, "message": "destructive command without --confirm should be blocked"}
	var message: String = str(result.get("message", ""))
	if not "--confirm" in message:
		return {"ok": false, "message": "error message should mention --confirm flag"}
	return {"ok": true, "message": "destructive command blocked without --confirm"}


func test_destructive_allowed_with_confirm() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.danger2", Callable(self, "_cmd_echo"), "", "", "TestProvider")
	console.set_command_permission("test.danger2", "destructive")
	var result: Dictionary = console.execute_command("test.danger2 all --confirm")
	console.unregister_command("test.danger2")
	if not result.get("ok", false):
		return {"ok": false, "message": "destructive command with --confirm should execute: %s" % str(result.get("message", ""))}
	return {"ok": true, "message": "destructive command allowed with --confirm"}


func test_safe_command_always_allowed() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.safecmd", Callable(self, "_cmd_echo"), "", "", "TestProvider")
	# Default permission is "safe" — should not block.
	var result: Dictionary = console.execute_command("test.safecmd hello")
	console.unregister_command("test.safecmd")
	if not result.get("ok", false):
		return {"ok": false, "message": "safe command should execute without --confirm"}
	return {"ok": true, "message": "safe command executes normally"}


func test_confirm_flag_stripped_from_args() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.strip", Callable(self, "_cmd_capture_args"), "", "", "TestProvider")
	console.set_command_permission("test.strip", "destructive")
	var result: Dictionary = console.execute_command("test.strip arg1 --confirm arg2")
	console.unregister_command("test.strip")
	if not result.get("ok", false):
		return {"ok": false, "message": "destructive with --confirm should succeed"}
	var captured: Array = result.get("args", [])
	# --confirm should be stripped; only arg1 and arg2 should remain.
	var has_confirm: bool = false
	for arg in captured:
		if str(arg) == "--confirm":
			has_confirm = true
			break
	if has_confirm:
		return {"ok": false, "message": "--confirm should be stripped from handler args"}
	if captured.size() != 2:
		return {"ok": false, "message": "expected 2 args after stripping --confirm, got %d" % captured.size()}
	if str(captured[0]) != "arg1" or str(captured[1]) != "arg2":
		return {"ok": false, "message": "args mismatch after stripping --confirm"}
	return {"ok": true, "message": "--confirm flag stripped from handler args"}


func test_get_command_permission_default() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	# Unset permission should default to "safe".
	var level: String = console.get_command_permission("nonexistent.command")
	if level != "safe":
		return {"ok": false, "message": "default permission should be 'safe', got '%s'" % level}
	return {"ok": true, "message": "default permission is safe"}


func test_set_get_command_permission() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.set_command_permission("test.perm", "risky")
	var level: String = console.get_command_permission("test.perm")
	if level != "risky":
		return {"ok": false, "message": "expected 'risky', got '%s'" % level}
	console.set_command_permission("test.perm", "destructive")
	level = console.get_command_permission("test.perm")
	if level != "destructive":
		return {"ok": false, "message": "expected 'destructive', got '%s'" % level}
	return {"ok": true, "message": "set/get command permission works"}


func _cmd_echo(args: PackedStringArray) -> Dictionary:
	return {"ok": true, "command": "test.echo", "message": " ".join(PackedStringArray(args))}


func _cmd_capture_args(args: PackedStringArray) -> Dictionary:
	return {"ok": true, "command": "test.capture", "message": "captured %d args" % args.size(), "args": args}
