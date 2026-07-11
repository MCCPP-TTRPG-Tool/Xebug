## Tests for XebugLogger commands and overlay.
extends Node


func _init_logger() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	for child: Node in tree.root.get_children():
		if child.name == "XebugLogger":
			return
	var script = load("res://addons/xebug_command_console/xebug_logger.gd")
	if script == null:
		return
	var logger = script.new()
	logger.name = "XebugLogger"
	tree.root.add_child(logger)


func _get_logger() -> XebugLogger:
	_init_logger()
	var inst = XebugLogger.instance()
	return inst


func test_logger_toggle_registered() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("logger.toggle"):
		return {"ok": false, "message": "logger.toggle not registered"}
	return {"ok": true, "message": "logger.toggle registered"}


func test_logger_level_registered() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("logger.level"):
		return {"ok": false, "message": "logger.level not registered"}
	return {"ok": true, "message": "logger.level registered"}


func test_logger_clear_registered() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("logger.clear"):
		return {"ok": false, "message": "logger.clear not registered"}
	return {"ok": true, "message": "logger.clear registered"}


func test_logger_snapshot_registered() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("logger.snapshot"):
		return {"ok": false, "message": "logger.snapshot not registered"}
	return {"ok": true, "message": "logger.snapshot registered"}


func test_logger_add_registered() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("logger.add"):
		return {"ok": false, "message": "logger.add not registered"}
	return {"ok": true, "message": "logger.add registered"}


func test_logger_search_registered() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("logger.search"):
		return {"ok": false, "message": "logger.search not registered"}
	return {"ok": true, "message": "logger.search registered"}


func test_logger_add_command() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("logger.add info test message")
	if not result.get("ok", false):
		return {"ok": false, "message": "logger.add failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "logger.add works"}


func test_logger_add_debug() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("logger.add debug debug message")
	if not result.get("ok", false):
		return {"ok": false, "message": "logger.add debug failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "logger.add debug works"}


func test_logger_add_error() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("logger.add error critical failure")
	if not result.get("ok", false):
		return {"ok": false, "message": "logger.add error failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "logger.add error works"}


func test_logger_level_invalid() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("logger.level bogus")
	if result.get("ok", false):
		return {"ok": false, "message": "logger.level should reject invalid level"}
	return {"ok": true, "message": "logger.level rejects invalid"}


func test_logger_clear() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	console.execute_command("logger.add info pre-clear")
	var result: Dictionary = console.execute_command("logger.clear")
	if not result.get("ok", false):
		return {"ok": false, "message": "logger.clear failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "logger.clear works"}


func test_logger_snapshot() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	console.execute_command("logger.add info snapshot test")
	var result: Dictionary = console.execute_command("logger.snapshot")
	if not result.get("ok", false):
		return {"ok": false, "message": "logger.snapshot failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "logger.snapshot works"}


func test_logger_search() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("logger.search test")
	if not result.get("ok", false):
		return {"ok": false, "message": "logger.search failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "logger.search works"}


func test_logger_search_clear() -> Dictionary:
	_init_logger()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	console.execute_command("logger.search test")
	var result: Dictionary = console.execute_command("logger.search")
	if not result.get("ok", false):
		return {"ok": false, "message": "logger.search clear failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "logger.search clear works"}


func test_logger_api_add_log() -> Dictionary:
	var logger: XebugLogger = _get_logger()
	if logger == null:
		return {"ok": false, "message": "logger instance null"}
	logger.add_log(1, "api test message")  # LEVEL_INFO
	return {"ok": true, "message": "add_log API works"}


func test_logger_api_convenience() -> Dictionary:
	var logger: XebugLogger = _get_logger()
	if logger == null:
		return {"ok": false, "message": "logger instance null"}
	logger.debug("debug via api")
	logger.info("info via api")
	logger.warn("warn via api")
	logger.error("error via api")
	return {"ok": true, "message": "convenience methods work"}
