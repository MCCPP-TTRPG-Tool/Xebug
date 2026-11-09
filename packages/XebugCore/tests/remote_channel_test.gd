## Tests for the runtime side of the editor bridge.
extends Node


func _channel() -> XebugRemoteChannel:
	return XebugConsole.instance().get_remote_channel()


func test_exec_request_runs_command() -> Dictionary:
	var channel: XebugRemoteChannel = _channel()
	if channel == null:
		return {"ok": false, "message": "remote channel missing"}
	var response: Dictionary = channel.handle_request({
		"seq": 1, "op": "exec", "args": {"command": "dbg.session"},
	})
	if not bool(response.get("ok", false)):
		return {"ok": false, "message": "exec failed: %s" % response.get("message", "")}
	if int(response.get("reply_to", -1)) != 1:
		return {"ok": false, "message": "reply_to mismatch"}
	return {"ok": true, "message": "exec request runs commands"}


func test_session_request() -> Dictionary:
	var channel: XebugRemoteChannel = _channel()
	var response: Dictionary = channel.handle_request({"seq": 2, "op": "session"})
	if not bool(response.get("ok", false)):
		return {"ok": false, "message": "session request failed"}
	var data: Dictionary = response.get("data", {})
	if not data.has("session"):
		return {"ok": false, "message": "session data missing"}
	return {"ok": true, "message": "session request returns state"}


func test_eval_request() -> Dictionary:
	var channel: XebugRemoteChannel = _channel()
	var response: Dictionary = channel.handle_request({
		"seq": 3, "op": "eval", "args": {"expression": "1 + 1"},
	})
	if not bool(response.get("ok", false)):
		return {"ok": false, "message": "eval failed: %s" % response.get("message", "")}
	if String(response.get("message", "")) != "2":
		return {"ok": false, "message": "unexpected eval result: %s" % response.get("message", "")}
	return {"ok": true, "message": "eval request evaluates expressions"}


func test_ping_and_unknown_op() -> Dictionary:
	var channel: XebugRemoteChannel = _channel()
	var ping: Dictionary = channel.handle_request({"seq": 4, "op": "ping"})
	if not bool(ping.get("ok", false)) or String(ping.get("message", "")) != "pong":
		return {"ok": false, "message": "ping failed"}
	var unknown: Dictionary = channel.handle_request({"seq": 5, "op": "nope"})
	if bool(unknown.get("ok", true)):
		return {"ok": false, "message": "unknown op should fail"}
	return {"ok": true, "message": "ping and error handling work"}


func test_debug_status_reports_inactive() -> Dictionary:
	var result: Dictionary = XebugConsole.instance().execute_command("debug.status")
	if not bool(result.get("ok", false)):
		return {"ok": false, "message": "debug.status failed"}
	var data: Dictionary = result.get("data", {})
	if bool(data.get("active", true)):
		return {"ok": false, "message": "engine debugger should be inactive in headless tests"}
	return {"ok": true, "message": "debug.status reports inactive"}


func test_debug_step_requires_active_debugger() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	for command: String in ["debug.pause", "debug.step_in", "debug.step_over", "debug.step_out"]:
		var result: Dictionary = console.execute_command(command)
		if bool(result.get("ok", true)):
			return {"ok": false, "message": "%s should fail without an active debugger" % command}
	return {"ok": true, "message": "stepping commands gate on an active debugger"}
