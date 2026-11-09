## Runtime side of the Xebug editor bridge.
##
## Registers a custom `xebug:` capture on Godot's debug protocol and executes
## console requests sent by the editor plugin. No fork or extra socket required;
## the channel only functions while a debugger session is attached.
class_name XebugRemoteChannel
extends RefCounted

const PREFIX: String = "xebug"

var _console: XebugConsole = null
var _registered: bool = false


func _init(p_console: XebugConsole) -> void:
	_console = p_console
	_register()


func _register() -> void:
	if _registered:
		return
	EngineDebugger.register_message_capture(PREFIX, Callable(self, "_on_capture"))
	_registered = true
	if _console != null and not _console.command_executed.is_connected(_on_command_executed):
		_console.command_executed.connect(_on_command_executed)


## Unregisters the capture and disconnects signals.
func shutdown() -> void:
	if _console != null and _console.command_executed.is_connected(_on_command_executed):
		_console.command_executed.disconnect(_on_command_executed)
	if _registered:
		EngineDebugger.unregister_message_capture(PREFIX)
		_registered = false


## Returns true when a debugger session is attached.
func is_attached() -> bool:
	return EngineDebugger.is_active()


## Handles one request payload and returns a response payload.
func handle_request(p_payload: Dictionary) -> Dictionary:
	var seq: int = int(p_payload.get("seq", 0))
	var op: String = String(p_payload.get("op", ""))
	var args: Dictionary = p_payload.get("args", {}) if p_payload.get("args") is Dictionary else {}
	match op:
		"exec":
			return _handle_exec(seq, args)
		"session":
			return _response(seq, _console.execute_command("dbg.session"))
		"ping":
			return {"v": 1, "seq": seq, "reply_to": seq, "ok": true, "message": "pong", "data": {"attached": is_attached()}}
		"eval":
			return _handle_eval(seq, args)
		_:
			return {"v": 1, "seq": seq, "reply_to": seq, "ok": false, "message": "Unknown op: %s" % op}


## Sends an asynchronous event to the editor.
func send_event(p_event: String, p_data: Variant = null) -> void:
	_send("evt", {"v": 1, "event": p_event, "data": p_data})


func _handle_exec(p_seq: int, p_args: Dictionary) -> Dictionary:
	if _console == null:
		return {"v": 1, "seq": p_seq, "reply_to": p_seq, "ok": false, "message": "Console unavailable."}
	var command: String = String(p_args.get("command", ""))
	if command.strip_edges().is_empty():
		return {"v": 1, "seq": p_seq, "reply_to": p_seq, "ok": false, "message": "Empty command."}
	return _response(p_seq, _console.execute_command(command))


func _handle_eval(p_seq: int, p_args: Dictionary) -> Dictionary:
	var expression: String = String(p_args.get("expression", ""))
	var base_path: String = String(p_args.get("on", ""))
	if expression.strip_edges().is_empty():
		return {"v": 1, "seq": p_seq, "reply_to": p_seq, "ok": false, "message": "Empty expression."}
	if _console == null:
		return {"v": 1, "seq": p_seq, "reply_to": p_seq, "ok": false, "message": "Console unavailable."}
	var debugger: Node = _console.get_module("XebugDebugger")
	if debugger == null:
		return {"v": 1, "seq": p_seq, "reply_to": p_seq, "ok": false, "message": "Debugger module unavailable."}
	var value: XebugDebugValue = debugger.call("evaluate", expression, base_path)
	return {
		"v": 1, "seq": p_seq, "reply_to": p_seq, "ok": value.error.is_empty(),
		"message": value.preview if value.error.is_empty() else value.error,
		"data": value.to_dictionary(),
	}


func _response(p_seq: int, p_result: Dictionary) -> Dictionary:
	return {
		"v": 1,
		"seq": p_seq,
		"reply_to": p_seq,
		"ok": bool(p_result.get("ok", false)),
		"message": String(p_result.get("message", "")),
		"data": p_result,
	}


func _on_capture(p_message: String, p_data: Array) -> bool:
	var suffix: String = p_message
	var separator: int = p_message.rfind(":")
	if separator >= 0:
		suffix = p_message.substr(separator + 1)
	var payload: Dictionary = {}
	if not p_data.is_empty() and p_data[0] is Dictionary:
		payload = p_data[0] as Dictionary
	if suffix == "req":
		var response: Dictionary = handle_request(payload)
		_send("res", response)
		return true
	if suffix == "ping":
		_send("res", {"v": 1, "seq": int(payload.get("seq", 0)), "ok": true, "message": "pong"})
		return true
	return false


func _on_command_executed(p_command: String, p_success: bool) -> void:
	send_event("command", {"command": p_command, "success": p_success})


func _send(p_kind: String, p_payload: Dictionary) -> void:
	if not EngineDebugger.is_active():
		return
	EngineDebugger.send_message("%s:%s" % [PREFIX, p_kind], [p_payload])
