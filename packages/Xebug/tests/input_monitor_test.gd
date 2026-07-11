## Tests for XebugInputMonitor commands.
extends Node


func _init_monitor() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	for child: Node in tree.root.get_children():
		if child.name == "XebugInputMonitor":
			return
	var script = load("res://addons/xebug_command_console/xebug_input_monitor.gd")
	if script == null:
		return
	var monitor = script.new()
	monitor.name = "XebugInputMonitor"
	tree.root.add_child(monitor)


func test_input_toggle_registered() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("input.toggle"):
		return {"ok": false, "message": "input.toggle not registered"}
	return {"ok": true, "message": "input.toggle registered"}


func test_input_snapshot_registered() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("input.snapshot"):
		return {"ok": false, "message": "input.snapshot not registered"}
	return {"ok": true, "message": "input.snapshot registered"}


func test_input_clear_registered() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("input.clear"):
		return {"ok": false, "message": "input.clear not registered"}
	return {"ok": true, "message": "input.clear registered"}


func test_input_filter_registered() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("input.filter"):
		return {"ok": false, "message": "input.filter not registered"}
	return {"ok": true, "message": "input.filter registered"}


func test_input_snapshot_empty() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("input.snapshot")
	if not result.get("ok", false):
		return {"ok": false, "message": "input.snapshot failed on empty buffer"}
	return {"ok": true, "message": "input.snapshot empty works"}


func test_input_clear_empty() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("input.clear")
	if not result.get("ok", false):
		return {"ok": false, "message": "input.clear failed"}
	return {"ok": true, "message": "input.clear works on empty"}


func test_input_filter_no_args() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("input.filter")
	if not result.get("ok", false):
		return {"ok": false, "message": "input.filter no-args failed"}
	return {"ok": true, "message": "input.filter status works"}


func test_input_filter_all() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("input.filter all on")
	if not result.get("ok", false):
		return {"ok": false, "message": "input.filter all failed"}
	return {"ok": true, "message": "input.filter all works"}


func test_input_filter_invalid() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("input.filter bogus")
	if result.get("ok", false):
		return {"ok": false, "message": "input.filter should reject invalid"}
	return {"ok": true, "message": "input.filter rejects invalid"}


func test_input_toggle_command() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("input.toggle")
	if not result.get("ok", false):
		return {"ok": false, "message": "input.toggle failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "input.toggle works"}
