## Tests for XebugScriptAnalyzer commands.
extends Node

const TEST_SCRIPT_PATH: String = "res://addons/xebug_command_console/xebug_console.gd"

func _init_analyzer() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	for child: Node in tree.root.get_children():
		if child.name == "XebugScriptAnalyzer":
			return
	var script = load("res://addons/xebug_command_console/xebug_script_analyzer.gd")
	if script == null:
		return
	var analyzer = script.new()
	analyzer.name = "XebugScriptAnalyzer"
	tree.root.add_child(analyzer)


func test_script_info_command_registered() -> Dictionary:
	_init_analyzer()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("script.info"):
		return {"ok": false, "message": "script.info not registered"}
	return {"ok": true, "message": "script.info registered"}


func test_script_list_funcs_registered() -> Dictionary:
	_init_analyzer()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("script.list_funcs"):
		return {"ok": false, "message": "script.list_funcs not registered"}
	return {"ok": true, "message": "script.list_funcs registered"}


func test_script_list_signals_registered() -> Dictionary:
	_init_analyzer()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("script.list_signals"):
		return {"ok": false, "message": "script.list_signals not registered"}
	return {"ok": true, "message": "script.list_signals registered"}


func test_script_list_vars_registered() -> Dictionary:
	_init_analyzer()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("script.list_vars"):
		return {"ok": false, "message": "script.list_vars not registered"}
	return {"ok": true, "message": "script.list_vars registered"}


func test_script_hierarchy_registered() -> Dictionary:
	_init_analyzer()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("script.hierarchy"):
		return {"ok": false, "message": "script.hierarchy not registered"}
	return {"ok": true, "message": "script.hierarchy registered"}


func test_script_clear_cache_registered() -> Dictionary:
	_init_analyzer()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	if not console.has_command("script.clear_cache"):
		return {"ok": false, "message": "script.clear_cache not registered"}
	return {"ok": true, "message": "script.clear_cache registered"}


func test_script_info_no_args() -> Dictionary:
	_init_analyzer()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("script.info")
	if result.get("ok", true):
		return {"ok": false, "message": "script.info without args should return ok=false"}
	return {"ok": true, "message": "no-args correctly rejected"}


func test_script_info_on_console() -> Dictionary:
	_init_analyzer()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("script.info " + TEST_SCRIPT_PATH)
	if not result.get("ok", false):
		return {"ok": false, "message": "script.info failed: %s" % result.get("message", "")}
	var msg: String = result.get("message", "")
	if msg.find("Functions") == -1:
		return {"ok": false, "message": "info missing Functions: %s" % msg}
	return {"ok": true, "message": "script.info parsed console.gd"}


func test_script_list_funcs_on_console() -> Dictionary:
	_init_analyzer()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("script.list_funcs " + TEST_SCRIPT_PATH)
	if not result.get("ok", false):
		return {"ok": false, "message": "script.list_funcs failed: %s" % result.get("message", "")}
	var msg: String = result.get("message", "")
	if msg.find("register_command") == -1:
		return {"ok": false, "message": "list_funcs missing register_command: %s" % msg}
	return {"ok": true, "message": "list_funcs found functions"}


func test_script_list_vars_on_console() -> Dictionary:
	_init_analyzer()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("script.list_vars " + TEST_SCRIPT_PATH)
	if not result.get("ok", false):
		return {"ok": false, "message": "script.list_vars failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "list_vars found variables"}


func test_script_clear_cache_executes() -> Dictionary:
	_init_analyzer()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("script.clear_cache")
	if not result.get("ok", false):
		return {"ok": false, "message": "script.clear_cache failed: %s" % result.get("message", "")}
	return {"ok": true, "message": "clear_cache works"}


func test_script_hierarchy_on_console() -> Dictionary:
	_init_analyzer()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("script.hierarchy " + TEST_SCRIPT_PATH)
	if not result.get("ok", false):
		return {"ok": false, "message": "script.hierarchy failed: %s" % result.get("message", "")}
	var msg: String = result.get("message", "")
	if msg.find("Node") == -1 and msg.find("Object") == -1:
		return {"ok": false, "message": "hierarchy should include Node or Object: %s" % msg}
	return {"ok": true, "message": "hierarchy resolved"}


func test_script_info_missing_file() -> Dictionary:
	_init_analyzer()
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var result: Dictionary = console.execute_command("script.info res://nonexistent_file.gd")
	if result.get("ok", true):
		return {"ok": false, "message": "missing file should return ok=false"}
	return {"ok": true, "message": "missing file correctly rejected"}
