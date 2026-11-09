## Tests for the debug workspace context and UI components.
extends Node


func _console() -> XebugConsole:
	return XebugConsole.instance()


func _reset_state() -> void:
	_console().execute_command("dbg.watch.clear")
	_console().execute_command("break.clear")


func test_context_resolves_debugger() -> Dictionary:
	var context: XebugDebugContext = XebugDebugContext.new(_console())
	if not context.available():
		return {"ok": false, "message": "debugger module not resolved"}
	if context.watch_store() == null:
		return {"ok": false, "message": "watch store missing"}
	if context.breakpoint_store() == null:
		return {"ok": false, "message": "breakpoint store missing"}
	return {"ok": true, "message": "context resolved stores"}


func test_command_palette_filters() -> Dictionary:
	var palette: XebugCommandPalette = XebugCommandPalette.new(_console())
	add_child(palette)
	var matches: Array[String] = palette.matching_commands("dbg")
	var has_debug: bool = matches.has("dbg.eval") or matches.has("dbg.ui")
	var all_matches: Array[String] = palette.matching_commands("")
	palette.queue_free()
	if not has_debug:
		return {"ok": false, "message": "dbg commands missing from palette"}
	if all_matches.size() < 10:
		return {"ok": false, "message": "palette index is incomplete"}
	return {"ok": true, "message": "palette indexes and filters commands"}


func test_workspace_instantiates() -> Dictionary:
	var context: XebugDebugContext = XebugDebugContext.new(_console())
	var view: XebugWorkspaceView = XebugWorkspaceView.new(context, XebugWorkspaceView.HOST_DOCK)
	add_child(view)
	view.refresh()
	var child_count: int = view.get_child_count()
	view.queue_free()
	if child_count == 0:
		return {"ok": false, "message": "workspace built no children"}
	return {"ok": true, "message": "workspace instantiates"}


func test_workspace_breakpoint_actions() -> Dictionary:
	_reset_state()
	var context: XebugDebugContext = XebugDebugContext.new(_console())
	var view: XebugWorkspaceView = XebugWorkspaceView.new(context, XebugWorkspaceView.HOST_DOCK)
	add_child(view)
	var bp_id: int = context.add_breakpoint("res://ui_test.gd", 5, "hp > 0", 2, "hp")
	var size_before: int = context.breakpoint_store().size()
	context.remove_breakpoint(bp_id)
	var size_after: int = context.breakpoint_store().size()
	view.queue_free()
	if bp_id <= 0:
		return {"ok": false, "message": "breakpoint was not added"}
	if size_before != 1 or size_after != 0:
		return {"ok": false, "message": "breakpoint store did not update"}
	return {"ok": true, "message": "workspace context mutates breakpoints"}


func test_overlay_toggle() -> Dictionary:
	var overlay: XebugDebugOverlay = XebugDebugOverlay.new(_console())
	add_child(overlay)
	overlay.open()
	var opened: bool = overlay.is_open()
	overlay.close()
	var closed: bool = not overlay.is_open()
	overlay.queue_free()
	if not opened:
		return {"ok": false, "message": "overlay did not open"}
	if not closed:
		return {"ok": false, "message": "overlay did not close"}
	return {"ok": true, "message": "overlay opens and closes"}
