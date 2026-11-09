## Shared debug-workspace context: resolves the console, the debugger module,
## and the live watch/breakpoint stores. UI panels consume this instead of
## calling singletons directly.
class_name XebugDebugContext
extends RefCounted

signal changed

var console: XebugConsole = null
var debugger: Node = null


func _init(p_console: XebugConsole) -> void:
	console = p_console
	_resolve()


func _resolve() -> void:
	if console == null:
		return
	debugger = console.get_module("XebugDebugger")


## Returns true when the debugger module is available.
func available() -> bool:
	if debugger == null:
		_resolve()
	return debugger != null


## Returns the live watch store, or null.
func watch_store() -> XebugWatchStore:
	if not available():
		return null
	return debugger.call("get_watch_store")


## Returns the live breakpoint store, or null.
func breakpoint_store() -> XebugBreakpointStore:
	if not available():
		return null
	return debugger.call("get_breakpoint_store")


## Returns the current session state.
func session() -> Dictionary:
	if not available():
		return {}
	return debugger.call("get_session_state")


## Returns the current capability ids.
func capabilities() -> Array[String]:
	var caps: Array[String] = []
	if console == null:
		return caps
	var result: Dictionary = console.execute_command("xebug.capabilities")
	var raw: Variant = result.get("capabilities", [])
	if raw is Array:
		for cap: Variant in raw:
			caps.append(String(cap))
	return caps


## Registers an expression watch and returns its id.
func add_expression_watch(p_expression: String, p_label: String = "", p_base_path: String = "") -> int:
	if not available():
		return 0
	var watch_id: int = int(debugger.call("add_expression_watch", p_expression, p_label, p_base_path))
	changed.emit()
	return watch_id


## Adds a property watchpoint and returns its id.
func add_property_watch(p_node_path: String, p_property: String, p_condition: String = "") -> int:
	if not available():
		return 0
	var watch_id: int = int(debugger.call("add_property_watch", p_node_path, p_property, p_condition))
	changed.emit()
	return watch_id


## Removes a watch by id.
func remove_watch(p_id: int) -> bool:
	if not available():
		return false
	var removed: bool = bool(debugger.call("remove_watch", p_id))
	if removed:
		changed.emit()
	return removed


## Adds a breakpoint and returns its id.
func add_breakpoint(p_source: String, p_line: int, p_condition: String = "", p_hit_target: int = 0, p_log_message: String = "") -> int:
	if not available():
		return 0
	var bp_id: int = int(debugger.call("add_breakpoint", p_source, p_line, p_condition, p_hit_target, p_log_message))
	changed.emit()
	return bp_id


## Removes a breakpoint by id.
func remove_breakpoint(p_id: int) -> bool:
	if not available():
		return false
	var removed: bool = bool(debugger.call("remove_breakpoint", p_id))
	if removed:
		changed.emit()
	return removed


## Enables or disables a breakpoint by id.
func set_breakpoint_enabled(p_id: int, p_enabled: bool) -> bool:
	if not available():
		return false
	var ok: bool = bool(debugger.call("set_breakpoint_enabled", p_id, p_enabled))
	if ok:
		changed.emit()
	return ok


## Evaluates the watch set and returns the formatted output.
func evaluate_watches() -> String:
	if console == null:
		return ""
	var result: Dictionary = console.execute_command("dbg.watch.eval")
	changed.emit()
	return String(result.get("message", ""))
