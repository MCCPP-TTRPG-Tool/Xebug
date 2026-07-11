## Tests for XebugInspector commands accessed through XebugConsole.
extends Node

func _init_inspector() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	for child: Node in tree.root.get_children():
		if child.name == "XebugInspector":
			return
	var script: GDScript = load("res://addons/xebug_command_console/xebug_inspector.gd")
	if script == null:
		return
	var inspector = script.new()
	inspector.name = "XebugInspector"
	tree.root.add_child(inspector)


func test_inspect_scene_command() -> Dictionary:
	_init_inspector()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("inspect.scene")
	if not result.get("ok", false):
		return {"ok": false, "message": "inspect.scene should return ok=true"}
	return {"ok": true, "message": "inspect.scene command works"}


func test_inspect_path_no_args() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("inspect.path")
	if result.get("ok", true):
		return {"ok": false, "message": "inspect.path without args should return ok=false"}
	return {"ok": true, "message": "inspect.path no-args correctly rejected"}


func test_inspect_property_command() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("inspect.property /root name")
	if not result.get("ok", false):
		return {"ok": false, "message": "inspect.property should work for /root name, got: %s" % result.get("message", "")}
	return {"ok": true, "message": "inspect.property command works"}


func test_inspect_property_no_args() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("inspect.property")
	if result.get("ok", true):
		return {"ok": false, "message": "inspect.property without args should return ok=false"}
	return {"ok": true, "message": "inspect.property no-args correctly rejected"}


func test_inspect_property_missing_node() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("inspect.property /root/NodeThatDoesNotExist12345 x")
	if result.get("ok", true):
		return {"ok": false, "message": "inspect.property for missing node should return ok=false"}
	return {"ok": true, "message": "inspect.property missing node correctly rejected"}


func test_inspect_property_missing_prop() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("inspect.property /root definitelyNotAProperty")
	if result.get("ok", false):
		return {"ok": false, "message": "inspect.property with <2 args should return ok=false"}
	return {"ok": true, "message": "inspect.property with only path correctly rejected"}
