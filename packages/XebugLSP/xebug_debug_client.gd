## Debug client for Godot's built-in GDScript debug server (port 6006).
##
## Wraps [XebugLspTransport] + [XebugJsonRpc] into a session-aware client
## that handles breakpoint management, execution control, and runtime
## introspection.  The debug protocol is push-based and stateful — a new
## session begins on [code]debug_enter[/code] and ends on [code]debug_exit[/code].
##
## [b]Usage:[/b]
## [codeblock]
##   var debug: XebugDebugClient = XebugDebugClient.new()
##   add_child(debug)
##   debug.debug_session_started.connect(_on_session_start)
##   debug.output_received.connect(_on_game_print)
##   debug.request_completed.connect(_on_result)
##   debug.connect_to_debug()
##   # After debug_session_started:
##   debug.set_breakpoint("res://main.gd", 42)
##   debug.continue_execution()
## [/codeblock]
##
## [b]Godot must be launched with:[/b]
## [code]godot --editor --debug-server tcp://127.0.0.1:6006[/code]
class_name XebugDebugClient
extends Node

## Emitted when the debugger attaches to a running game session.
signal debug_session_started()

## Emitted when the debugger detaches or the game stops.
signal debug_session_ended()

## Emitted for every [code]print()[/code] call from the debugged project.
## [param text] The printed string, with trailing newline removed.
signal output_received(text: String)

## Emitted on transport failure or unexpected disconnect.
signal debug_error(message: String)

## Emitted when a non-session-control request receives a response.
## [param id] The request ID returned by the feature method.
## [param result] [code]{ok: bool, result?: Dictionary, error?: String}[/code].
signal request_completed(id: int, result: Dictionary)

## Debug server host (always loopback).
const DEBUG_HOST: String = "127.0.0.1"
## Godot's default debug server port.
const DEBUG_PORT: int = 6006

## Lifecycle state.
enum State {
	DISCONNECTED,
	CONNECTING,
	CONNECTED,
	SESSION_ACTIVE,
	ERROR,
}

## The bound transport.
var _transport: XebugLspTransport = null

## The JSON-RPC 2.0 router.
var _rpc: XebugJsonRpc = null

## Current lifecycle state.
var _state: State = State.DISCONNECTED

## Locally tracked breakpoints so they can be re-sent on session start.
var _breakpoints: Array[Dictionary] = []


# ------------------------------------------------------------------ Lifecycle

## Opens a TCP connection to the debug server and begins listening for
## session notifications.
func connect_to_debug() -> void:
	if _state != State.DISCONNECTED:
		shutdown()

	_transport = XebugLspTransport.new()
	_transport.name = "DebugTransport"
	add_child(_transport)

	_rpc = XebugJsonRpc.new()
	_rpc.name = "DebugRpc"
	add_child(_rpc)

	_rpc.set_transport(_transport)
	_rpc.register_method_handler("debug_enter", _on_debug_enter)
	_rpc.register_method_handler("debug_exit", _on_debug_exit)
	_rpc.register_method_handler("output", _on_output)

	_transport.connected.connect(_on_transport_connected)
	_transport.error.connect(_on_transport_error)
	_transport.disconnected.connect(_on_transport_disconnected)
	_rpc.request_completed.connect(_on_rpc_completed)

	_state = State.CONNECTING
	_transport.connect_to_host(DEBUG_HOST, DEBUG_PORT)


## Closes the debug connection, frees child nodes, and resets state.
func shutdown() -> void:
	if _rpc != null and is_instance_valid(_rpc):
		_rpc.set_transport(null)
		_rpc.queue_free()
		_rpc = null
	if _transport != null and is_instance_valid(_transport):
		_transport.close_connection()
		_transport.queue_free()
		_transport = null
	_state = State.DISCONNECTED
	_breakpoints.clear()


## Returns [code]true[/code] when the transport is connected (any state after CONNECTING).
func is_endpoint_connected() -> bool:
	return _state == State.CONNECTED or _state == State.SESSION_ACTIVE


## Returns [code]true[/code] when a debug session is currently active.
func is_session_active() -> bool:
	return _state == State.SESSION_ACTIVE


# ------------------------------------------------------------------ Breakpoint management

## Sets a breakpoint at [param file]:[param line].
##
## Both the server and the local tracking list are updated.
## Returns the request ID for matching the response.
func set_breakpoint(file: String, line: int) -> int:
	_breakpoints.append({"file": file, "line": line})
	if _rpc == null:
		return -1
	return _rpc.send_request("set_breakpoint", {"file": file, "line": line})


## Removes a breakpoint at [param file]:[param line].
##
## Returns the request ID.  If the breakpoint was not tracked locally,
## the request is still sent to the server.
func remove_breakpoint(file: String, line: int) -> int:
	_remove_tracked_breakpoint(file, line)
	if _rpc == null:
		return -1
	return _rpc.send_request("remove_breakpoint", {"file": file, "line": line})


## Requests the server's list of active breakpoints.
## Returns the request ID.
func list_breakpoints() -> int:
	if _rpc == null:
		return -1
	return _rpc.send_request("list_breakpoints", {})


## Returns a copy of the locally tracked breakpoint list.
func get_tracked_breakpoints() -> Array:
	return _breakpoints.duplicate()


## Removes all breakpoints locally and sends remove requests to the server.
func clear_breakpoints() -> void:
	if _rpc != null:
		for bp: Dictionary in _breakpoints.duplicate():
			_rpc.send_request("remove_breakpoint", {"file": bp.get("file", ""), "line": bp.get("line", 0)})
	_breakpoints.clear()


## Re-sends every locally tracked breakpoint to the server.
##
## Called automatically when [signal debug_session_started] fires.
## May also be called manually after a reconnect.
func resend_all_breakpoints() -> void:
	if _rpc == null:
		return
	for bp: Dictionary in _breakpoints:
		_rpc.send_request("set_breakpoint", {"file": bp.get("file", ""), "line": bp.get("line", 0)})


# ------------------------------------------------------------------ Execution control

## Resumes execution.  Response arrives when execution pauses again.
func continue_execution() -> int:
	if _rpc == null:
		return -1
	return _rpc.send_request("continue", {})


## Steps to the next line, staying in the current function.
func step_over() -> int:
	if _rpc == null:
		return -1
	return _rpc.send_request("step_over", {})


## Steps into the function call on the current line.
func step_into() -> int:
	if _rpc == null:
		return -1
	return _rpc.send_request("step_into", {})


## Steps out of the current function, returning to the caller.
func step_out() -> int:
	if _rpc == null:
		return -1
	return _rpc.send_request("step_out", {})


## Pauses execution at the current position.
func pause() -> int:
	if _rpc == null:
		return -1
	return _rpc.send_request("pause", {})


# ------------------------------------------------------------------ Runtime introspection

## Requests the current call stack.
func get_stack_dump() -> int:
	if _rpc == null:
		return -1
	return _rpc.send_request("get_stack_dump", {})


## Inspects a variable by path.
##
## [param variable_path] Dot-separated path, e.g. [code]"self.position.x"[/code].
func get_variable(variable_path: String) -> int:
	if _rpc == null:
		return -1
	return _rpc.send_request("get_variable", {"path": variable_path})


## Requests a deep-inspection of an object by path.
func inspect_object(object_path: String) -> int:
	if _rpc == null:
		return -1
	return _rpc.send_request("inspect_object", {"path": object_path})


# ------------------------------------------------------------------ Internal: transport callbacks

func _on_transport_connected() -> void:
	_state = State.CONNECTED


func _on_transport_error(message: String) -> void:
	_state = State.ERROR
	debug_error.emit(message)


func _on_transport_disconnected() -> void:
	if _state != State.DISCONNECTED and _state != State.ERROR:
		_state = State.ERROR
		debug_error.emit("Debug transport disconnected unexpectedly")


# ------------------------------------------------------------------ Internal: RPC routing

func _on_rpc_completed(id: int, result: Dictionary) -> void:
	request_completed.emit(id, result)


# ------------------------------------------------------------------ Internal: server notification handlers

func _on_debug_enter(_method: String, _params: Dictionary) -> void:
	_state = State.SESSION_ACTIVE
	resend_all_breakpoints()
	debug_session_started.emit()


func _on_debug_exit(_method: String, _params: Dictionary) -> void:
	var was_active: bool = _state == State.SESSION_ACTIVE
	_state = State.CONNECTED
	if was_active:
		debug_session_ended.emit()


func _on_output(_method: String, params: Dictionary) -> void:
	var text: Variant = params.get("output", "")
	var text_str: String = text as String
	output_received.emit(text_str)


# ------------------------------------------------------------------ Internal: helpers

func _remove_tracked_breakpoint(file: String, line: int) -> void:
	var filtered: Array[Dictionary] = []
	for bp: Dictionary in _breakpoints:
		if bp.get("file", "") != file or bp.get("line", -1) != line:
			filtered.append(bp)
	_breakpoints = filtered
