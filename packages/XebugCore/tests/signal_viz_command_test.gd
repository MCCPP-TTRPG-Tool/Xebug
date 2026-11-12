## Integration tests for the public signal.* command surface.
##
## These run against the auto-registered [XebugSignalViz] module and verify the
## command contract, graph toggle, filter/reset, and JSON export.
extends Node

const EXPECTED_COMMANDS: Array[String] = [
	"signal.list",
	"signal.info",
	"signal.connections",
	"signal.incoming",
	"signal.scan",
	"signal.watch",
	"signal.unwatch",
	"signal.watching",
	"signal.audit",
	"signal.orphans",
	"signal.verify",
	"signal.viz",
	"signal.viz.rescan",
	"signal.viz.filter",
	"signal.viz.focus",
	"signal.viz.reset",
	"signal.viz.export",
]


func _console() -> XebugConsole:
	return XebugConsole.instance()


func test_signal_commands_registered() -> Dictionary:
	var console: XebugConsole = _console()
	if console == null:
		return {"ok": false, "message": "console unavailable"}
	var missing: Array[String] = []
	for command_name: String in EXPECTED_COMMANDS:
		if not console.has_command(command_name):
			missing.append(command_name)
	if not missing.is_empty():
		return {"ok": false, "message": "missing commands: %s" % [missing]}
	return {"ok": true, "message": "%d signal commands registered" % EXPECTED_COMMANDS.size()}


func test_signal_viz_toggle_contract() -> Dictionary:
	var console: XebugConsole = _console()
	if console == null:
		return {"ok": false, "message": "console unavailable"}
	var opened: Dictionary = console.execute_command("signal.viz")
	if not bool(opened.get("ok", false)):
		return {"ok": false, "message": "open failed: %s" % opened.get("message", "")}
	if String(opened.get("command", "")) != "signal.viz":
		return {"ok": false, "message": "wrong command field: %s" % opened.get("command", "")}
	if not opened.has("message"):
		return {"ok": false, "message": "missing message field"}
	var closed: Dictionary = console.execute_command("signal.viz")
	if not bool(closed.get("ok", false)):
		return {"ok": false, "message": "close failed: %s" % closed.get("message", "")}
	return {"ok": true, "message": "signal.viz toggles with the expected contract"}


func test_signal_viz_filter_and_reset() -> Dictionary:
	var console: XebugConsole = _console()
	if console == null:
		return {"ok": false, "message": "console unavailable"}
	var filtered: Dictionary = console.execute_command("signal.viz.filter tick")
	if not bool(filtered.get("ok", false)):
		return {"ok": false, "message": "filter failed: %s" % filtered.get("message", "")}
	if String(filtered.get("command", "")) != "signal.viz.filter":
		return {"ok": false, "message": "wrong command field"}
	var reset: Dictionary = console.execute_command("signal.viz.reset")
	if not bool(reset.get("ok", false)):
		return {"ok": false, "message": "reset failed: %s" % reset.get("message", "")}
	return {"ok": true, "message": "filter and reset accepted"}


func test_signal_viz_export_writes_json() -> Dictionary:
	var console: XebugConsole = _console()
	if console == null:
		return {"ok": false, "message": "console unavailable"}
	var path: String = "user://xebug_signal_viz_test.json"
	var exported: Dictionary = console.execute_command("signal.viz.export %s" % path)
	if not bool(exported.get("ok", false)):
		return {"ok": false, "message": "export failed: %s" % exported.get("message", "")}
	if not FileAccess.file_exists(path):
		return {"ok": false, "message": "export file was not written"}
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	var directory: DirAccess = DirAccess.open("user://")
	if directory != null:
		directory.remove("xebug_signal_viz_test.json")
	if not (parsed is Dictionary):
		return {"ok": false, "message": "export is not valid JSON"}
	var payload: Dictionary = parsed as Dictionary
	if not payload.has("signals") or not payload.has("files"):
		return {"ok": false, "message": "export missing signals/files"}
	return {"ok": true, "message": "export produced valid JSON"}


func test_signal_viz_focus_row_and_hub() -> Dictionary:
	var console: XebugConsole = _console()
	if console == null:
		return {"ok": false, "message": "console unavailable"}
	var row_result: Dictionary = console.execute_command(
		"signal.viz.focus res://addons/xebug_command_console/scripts/signal_viz_canvas.gd"
	)
	if not bool(row_result.get("ok", false)):
		return {"ok": false, "message": "row focus failed: %s" % row_result.get("message", "")}
	var hub_result: Dictionary = console.execute_command("signal.viz.focus tick")
	if not bool(hub_result.get("ok", false)):
		return {"ok": false, "message": "hub focus failed: %s" % hub_result.get("message", "")}
	return {"ok": true, "message": "focus accepted a row path and a signal name"}