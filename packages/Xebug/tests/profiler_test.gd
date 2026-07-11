## Tests for XebugProfiler commands and snapshot.
extends Node

func _init_profiler() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	for child: Node in tree.root.get_children():
		if child.name == "XebugProfiler":
			return
	var script = load("res://addons/xebug_command_console/xebug_profiler.gd")
	if script == null:
		return
	var profiler = script.new()
	profiler.name = "XebugProfiler"
	tree.root.add_child(profiler)


func _get_profiler_snapshot() -> Dictionary:
	_init_profiler()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	return console.execute_command("profiler.snapshot")


func test_profiler_toggle_command() -> Dictionary:
	_init_profiler()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("profiler.toggle"):
		return {"ok": false, "message": "profiler.toggle not registered"}
	return {"ok": true, "message": "profiler.toggle registered"}


func test_profiler_snapshot_command() -> Dictionary:
	var result: Dictionary = _get_profiler_snapshot()
	if not result.get("ok", false):
		return {"ok": false, "message": "profiler.snapshot failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "profiler.snapshot works"}


func test_profiler_mode_command() -> Dictionary:
	_init_profiler()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("profiler.mode"):
		return {"ok": false, "message": "profiler.mode not registered"}
	return {"ok": true, "message": "profiler.mode registered"}


func test_profiler_threshold_command() -> Dictionary:
	_init_profiler()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("profiler.threshold"):
		return {"ok": false, "message": "profiler.threshold not registered"}
	return {"ok": true, "message": "profiler.threshold registered"}


func test_profiler_snapshot_has_metrics() -> Dictionary:
	var result: Dictionary = _get_profiler_snapshot()
	var msg: String = result.get("message", "")
	if not msg.contains("FPS"):
		return {"ok": false, "message": "snapshot missing FPS: %s" % msg}
	if not msg.contains("Memory"):
		return {"ok": false, "message": "snapshot missing Memory: %s" % msg}
	if not msg.contains("Nodes"):
		return {"ok": false, "message": "snapshot missing Nodes: %s" % msg}
	return {"ok": true, "message": "snapshot includes metrics"}


func test_profiler_snapshot_returns_ok() -> Dictionary:
	var result: Dictionary = _get_profiler_snapshot()
	if not result.get("ok", false):
		return {"ok": false, "message": "profiler.snapshot returned ok=false"}
	if result.get("command", "") != "profiler.snapshot":
		return {"ok": false, "message": "command field missing or wrong"}
	return {"ok": true, "message": "snapshot result contract valid"}


func test_profiler_toggle_result() -> Dictionary:
	_init_profiler()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("profiler.toggle")
	if not result.get("ok", false):
		return {"ok": false, "message": "toggle returned ok=false"}
	if not result.get("message", "").begins_with("Profiler"):
		return {"ok": false, "message": "unexpected message: %s" % result.get("message", "")}
	return {"ok": true, "message": "toggle works"}


func test_profiler_mode_minimal() -> Dictionary:
	_init_profiler()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("profiler.mode minimal")
	if not result.get("ok", false):
		return {"ok": false, "message": "minimal mode rejected: %s" % result.get("message", "")}
	return {"ok": true, "message": "mode minimal works"}


func test_profiler_mode_full() -> Dictionary:
	_init_profiler()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("profiler.mode full")
	if not result.get("ok", false):
		return {"ok": false, "message": "full mode rejected: %s" % result.get("message", "")}
	return {"ok": true, "message": "mode full works"}


func test_profiler_mode_invalid() -> Dictionary:
	_init_profiler()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("profiler.mode invalid")
	if result.get("ok", true):
		return {"ok": false, "message": "invalid mode should be rejected"}
	return {"ok": true, "message": "invalid mode correctly rejected"}


func test_profiler_mode_no_args() -> Dictionary:
	_init_profiler()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("profiler.mode")
	if result.get("ok", true):
		return {"ok": false, "message": "no-arg mode should show usage"}
	return {"ok": true, "message": "no-arg mode shows usage"}
