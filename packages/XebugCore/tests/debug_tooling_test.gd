## Tests for the core debug tooling module and the inspector write path.
extends Node

const TEST_NODE_NAME: String = "__XebugDebugToolingNode"


func _console() -> XebugConsole:
	return XebugConsole.instance()


func _make_node() -> Node2D:
	var existing: Node = _console().get_tree().root.get_node_or_null(NodePath(TEST_NODE_NAME))
	if existing != null:
		existing.free()
	var node: Node2D = Node2D.new()
	node.name = TEST_NODE_NAME
	node.position = Vector2(3.0, 4.0)
	_console().get_tree().root.add_child(node)
	return node


func _cleanup_node() -> void:
	var node: Node = _console().get_tree().root.get_node_or_null(NodePath(TEST_NODE_NAME))
	if node != null:
		node.free()


func _reset_state() -> void:
	_console().execute_command("dbg.watch.clear")
	_console().execute_command("break.clear")


func test_debug_commands_registered() -> Dictionary:
	var console: XebugConsole = _console()
	for command: String in [
		"xebug.capabilities", "dbg.session", "dbg.eval", "dbg.watch.add",
		"dbg.watch.list", "dbg.watch.remove", "dbg.watch.clear", "dbg.watch.eval",
		"dbg.watch.poll", "watch.property", "log.point", "break.list",
		"break.set", "break.remove", "break.clear", "break.enable",
		"break.disable", "break.status",
		"debug.status", "debug.pause", "debug.resume",
		"debug.step_in", "debug.step_over", "debug.step_out", "debug.run_to",
		"debug.stack", "debug.locals", "debug.members", "debug.globals",
		"debug.eval_frame", "debug.watch.add", "debug.watch.list",
		"debug.watch.remove", "debug.watch.clear",
	]:
		if not console.has_command(command):
			return {"ok": false, "message": "missing command: %s" % command}
	return {"ok": true, "message": "all debug commands registered"}


func test_capabilities_reports_watch_support() -> Dictionary:
	var result: Dictionary = _console().execute_command("xebug.capabilities")
	if not bool(result.get("ok", false)):
		return {"ok": false, "message": "capabilities failed"}
	var caps: Array = result.get("capabilities", [])
	if not caps.has("watch.expression"):
		return {"ok": false, "message": "watch.expression missing from capabilities"}
	if not caps.has("breakpoint.metadata"):
		return {"ok": false, "message": "breakpoint.metadata missing from capabilities"}
	if not (caps.has("debug_build") or caps.has("release_build")):
		return {"ok": false, "message": "build mode missing from capabilities"}
	return {"ok": true, "message": "capabilities include watch/breakpoint/build support"}


func test_eval_expression_on_node() -> Dictionary:
	_make_node()
	var result: Dictionary = _console().execute_command(
		"dbg.eval \"position.x\" --on /root/%s" % TEST_NODE_NAME)
	_cleanup_node()
	if not bool(result.get("ok", false)):
		return {"ok": false, "message": "eval failed: %s" % result.get("message", "")}
	if not String(result.get("message", "")).contains("3"):
		return {"ok": false, "message": "unexpected eval result: %s" % result.get("message", "")}
	return {"ok": true, "message": "expression evaluated against node"}


func test_watch_add_eval_remove() -> Dictionary:
	_reset_state()
	_make_node()
	var add: Dictionary = _console().execute_command(
		"dbg.watch.add \"position.y\" py --on /root/%s" % TEST_NODE_NAME)
	if not bool(add.get("ok", false)):
		_cleanup_node()
		return {"ok": false, "message": "watch add failed"}
	var evaluate: Dictionary = _console().execute_command("dbg.watch.eval")
	if not bool(evaluate.get("ok", false)):
		_cleanup_node()
		return {"ok": false, "message": "watch eval failed"}
	var list: Dictionary = _console().execute_command("dbg.watch.list")
	var watches: Array = list.get("watches", [])
	var remove: Dictionary = _console().execute_command("dbg.watch.remove 1")
	_cleanup_node()
	if watches.size() != 1:
		return {"ok": false, "message": "expected 1 watch, got %d" % watches.size()}
	if not bool(remove.get("ok", false)):
		return {"ok": false, "message": "watch remove failed"}
	if int(_console().execute_command("dbg.watch.list").get("watches", []).size()) != 0:
		return {"ok": false, "message": "watch not removed"}
	return {"ok": true, "message": "watch add/eval/list/remove works"}


func test_property_watch_detects_change() -> Dictionary:
	_reset_state()
	var node: Node2D = _make_node()
	var console: XebugConsole = _console()
	console.execute_command("watch.property /root/%s position" % TEST_NODE_NAME)
	var module: Node = console.get_module("XebugDebugger")
	if module == null:
		_cleanup_node()
		return {"ok": false, "message": "XebugDebugger module not found"}
	module.call("_poll_once", console)
	node.position = Vector2(50.0, 60.0)
	module.call("_poll_once", console)
	var store: Object = module.get("_watch_store")
	var watches: Array = store.call("all")
	_cleanup_node()
	if watches.is_empty():
		return {"ok": false, "message": "no watches"}
	var hits: int = watches[0].get("hits")
	if hits < 1:
		return {"ok": false, "message": "property change not detected (hits=%d)" % hits}
	return {"ok": true, "message": "property watch detected change"}


func test_breakpoint_store_lifecycle() -> Dictionary:
	_reset_state()
	var console: XebugConsole = _console()
	var set_result: Dictionary = console.execute_command(
		"break.set res://sample.gd 12 --condition \"hp > 10\" --hit 3 --log \"hp\"")
	if not bool(set_result.get("ok", false)):
		return {"ok": false, "message": "break.set failed"}
	var list: Dictionary = console.execute_command("break.list")
	var bps: Array = list.get("breakpoints", [])
	if bps.size() != 1:
		return {"ok": false, "message": "expected 1 breakpoint, got %d" % bps.size()}
	var bp: Dictionary = bps[0]
	if String(bp.get("condition", "")) != "hp > 10":
		return {"ok": false, "message": "condition not stored"}
	if int(bp.get("hit_target", 0)) != 3:
		return {"ok": false, "message": "hit target not stored"}
	var status: Dictionary = console.execute_command("break.status")
	if bool(status.get("engine_active", false)):
		return {"ok": false, "message": "engine should be inactive in headless test"}
	var remove: Dictionary = console.execute_command("break.remove 1")
	if not bool(remove.get("ok", false)):
		return {"ok": false, "message": "break.remove failed"}
	if int(console.execute_command("break.list").get("breakpoints", []).size()) != 0:
		return {"ok": false, "message": "breakpoint not removed"}
	return {"ok": true, "message": "breakpoint store lifecycle works"}


func test_inspect_set_and_undo() -> Dictionary:
	var inspector: Node = XebugInspector.instance()
	if inspector == null:
		return {"ok": false, "message": "inspector unavailable"}
	var node: Node2D = _make_node()
	var console: XebugConsole = _console()
	var set_result: Dictionary = console.execute_command(
		"inspect.set /root/%s position \"Vector2(9, 8)\" --confirm" % TEST_NODE_NAME)
	if not bool(set_result.get("ok", false)):
		_cleanup_node()
		return {"ok": false, "message": "inspect.set failed: %s" % set_result.get("message", "")}
	if node.position != Vector2(9.0, 8.0):
		_cleanup_node()
		return {"ok": false, "message": "property was not written"}
	var undo: Dictionary = console.execute_command("inspect.undo")
	if not bool(undo.get("ok", false)):
		_cleanup_node()
		return {"ok": false, "message": "inspect.undo failed"}
	var restored: Vector2 = node.position
	_cleanup_node()
	if restored != Vector2(3.0, 4.0):
		return {"ok": false, "message": "undo did not restore the original value"}
	return {"ok": true, "message": "inspect.set + undo works"}


func test_no_dream_commands_without_engine() -> Dictionary:
	var console: XebugConsole = _console()
	if console.has_command("dream.status"):
		return {"ok": false, "message": "dream.status registered without DreamEngine"}
	for provider: Object in console.get_providers():
		var provider_id: Variant = provider.get("provider_id")
		if provider_id != null and String(provider_id) == "dream":
			return {"ok": false, "message": "dream provider active without DreamEngine"}
	return {"ok": true, "message": "Dream provider absent without DreamEngine"}


func test_debug_run_to_requires_active_debugger() -> Dictionary:
	var result: Dictionary = _console().execute_command("debug.run_to res://sample.gd 10")
	if bool(result.get("ok", true)):
		return {"ok": false, "message": "debug.run_to should fail without an active debugger"}
	return {"ok": true, "message": "run-to-line gates on an active debugger"}


func test_debug_stack_requires_native_debugger() -> Dictionary:
	var result: Dictionary = _console().execute_command("debug.stack")
	if bool(result.get("ok", true)):
		return {"ok": false, "message": "debug.stack should fail without an active native debugger"}
	return {"ok": true, "message": "stack inspection gates on native debugger"}


func test_native_watch_registry() -> Dictionary:
	if not EngineDebugger.has_method("add_watch"):
		return {"ok": true, "message": "native watchpoints not built (skipped)"}
	var console: XebugConsole = _console()
	var add: Dictionary = console.execute_command("debug.watch.add \"value\" --break")
	if not bool(add.get("ok", false)):
		return {"ok": false, "message": "debug.watch.add failed: %s" % add.get("message", "")}
	var watch_id: int = int(add.get("id", 0))
	var list: Dictionary = console.execute_command("debug.watch.list")
	var watches: Array = list.get("watches", [])
	if watches.is_empty():
		return {"ok": false, "message": "watch registry is empty after add"}
	var remove: Dictionary = console.execute_command("debug.watch.remove %d" % watch_id)
	if not bool(remove.get("ok", false)):
		console.execute_command("debug.watch.clear")
		return {"ok": false, "message": "debug.watch.remove failed"}
	console.execute_command("debug.watch.clear")
	return {"ok": true, "message": "native watch registry works"}


func test_eval_blocks_unsafe_tokens() -> Dictionary:
	var result: Dictionary = _console().execute_command("dbg.eval \"OS.get_name()\"")
	if bool(result.get("ok", true)):
		return {"ok": false, "message": "unsafe expression should be blocked"}
	if not String(result.get("message", "")).contains("blocked identifier"):
		return {"ok": false, "message": "blocked expression did not explain why"}
	return {"ok": true, "message": "unsafe expression blocked"}


func test_eval_allows_safe_expression() -> Dictionary:
	var result: Dictionary = _console().execute_command("dbg.eval \"1 + 1\"")
	if not bool(result.get("ok", false)):
		return {"ok": false, "message": "safe expression failed: %s" % result.get("message", "")}
	if not String(result.get("message", "")).contains("2"):
		return {"ok": false, "message": "safe expression returned wrong value"}
	return {"ok": true, "message": "safe expression evaluates"}
