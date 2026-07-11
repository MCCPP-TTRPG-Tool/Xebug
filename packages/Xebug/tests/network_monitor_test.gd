## Tests for XebugNetworkMonitor commands.
extends Node


func _init_monitor() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	for child: Node in tree.root.get_children():
		if child.name == "XebugNetworkMonitor":
			return
	var script = load("res://addons/xebug_command_console/xebug_network_monitor.gd")
	if script == null:
		return
	var monitor = script.new()
	monitor.name = "XebugNetworkMonitor"
	tree.root.add_child(monitor)


func test_net_toggle_registered() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("net.toggle"):
		return {"ok": false, "message": "net.toggle not registered"}
	return {"ok": true, "message": "net.toggle registered"}


func test_net_snapshot_registered() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("net.snapshot"):
		return {"ok": false, "message": "net.snapshot not registered"}
	return {"ok": true, "message": "net.snapshot registered"}


func test_net_clear_registered() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("net.clear"):
		return {"ok": false, "message": "net.clear not registered"}
	return {"ok": true, "message": "net.clear registered"}


func test_net_status_registered() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("net.status"):
		return {"ok": false, "message": "net.status not registered"}
	return {"ok": true, "message": "net.status registered"}


func test_net_log_registered() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("net.log"):
		return {"ok": false, "message": "net.log not registered"}
	return {"ok": true, "message": "net.log registered"}


func test_net_status_executes() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("net.status")
	if not result.get("ok", false):
		return {"ok": false, "message": "net.status failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "net.status works"}


func test_net_log_command() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("net.log RPC test rpc call")
	if not result.get("ok", false):
		return {"ok": false, "message": "net.log failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "net.log works"}


func test_net_clear_empty() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("net.clear")
	if not result.get("ok", false):
		return {"ok": false, "message": "net.clear failed"}
	return {"ok": true, "message": "net.clear works"}


func test_net_snapshot_empty() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("net.snapshot")
	if not result.get("ok", false):
		return {"ok": false, "message": "net.snapshot failed on empty"}
	return {"ok": true, "message": "net.snapshot empty works"}


func test_net_toggle_command() -> Dictionary:
	_init_monitor()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("net.toggle")
	if not result.get("ok", false):
		return {"ok": false, "message": "net.toggle failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "net.toggle works"}
