## Editor side of the Xebug debug bridge.
##
## Editor-only script (no class_name) registered through
## EditorPlugin.add_debugger_plugin(). Adds a session tab with a remote command
## prompt and displays responses/events from [XebugRemoteChannel].
@tool
extends EditorDebuggerPlugin

const PREFIX: String = "xebug"

var _sessions: Dictionary = {}
var _next_seq: int = 1
var _builtin_breakpoints: Dictionary = {}


func _has_capture(p_prefix: String) -> bool:
	return p_prefix == PREFIX


func _capture(p_message: String, p_data: Array, p_session_id: int) -> bool:
	var suffix: String = _suffix(p_message)
	if suffix == "res":
		_handle_response(p_data, p_session_id)
		return true
	if suffix == "evt":
		_handle_event(p_data, p_session_id)
		return true
	return false


func _setup_session(p_session_id: int) -> void:
	var session: EditorDebuggerSession = get_session(p_session_id)
	if session == null:
		return
	var panel: VBoxContainer = _build_panel(p_session_id)
	session.add_session_tab(panel)
	_sessions[p_session_id] = {
		"session": session,
		"panel": panel,
		"status": panel.get_meta("status_label"),
		"output": panel.get_meta("output_label"),
	}
	_connect_session(session, p_session_id)
	_set_status(p_session_id, "connected")
	_refresh_bp_labels()
	_send(p_session_id, "session", {})


func _build_panel(p_session_id: int) -> VBoxContainer:
	var panel: VBoxContainer = VBoxContainer.new()
	panel.name = "Xebug"

	var status: Label = Label.new()
	status.text = "Xebug: connecting…"
	panel.add_child(status)

	var controls: HBoxContainer = HBoxContainer.new()
	panel.add_child(controls)
	controls.add_child(_control_button("Continue", p_session_id, "continue"))
	controls.add_child(_control_button("Step Over", p_session_id, "next"))
	controls.add_child(_control_button("Step In", p_session_id, "step"))
	controls.add_child(_control_button("Step Out", p_session_id, "out"))
	controls.add_child(_control_button("Pause", p_session_id, "break"))

	var bp_label: Label = Label.new()
	panel.add_child(bp_label)

	var row: HBoxContainer = HBoxContainer.new()
	panel.add_child(row)

	var input: LineEdit = LineEdit.new()
	input.placeholder_text = "console command (e.g. dbg.session)"
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(input)

	var send: Button = Button.new()
	send.text = "Send"
	row.add_child(send)

	var output: RichTextLabel = RichTextLabel.new()
	output.fit_content = false
	output.scroll_following = true
	output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(output)

	panel.set_meta("status_label", status)
	panel.set_meta("output_label", output)
	panel.set_meta("bp_label", bp_label)
	send.pressed.connect(func() -> void: _on_send(p_session_id, input))
	input.text_submitted.connect(func(_text: String) -> void: _on_send(p_session_id, input))
	return panel


func _on_send(p_session_id: int, p_input: LineEdit) -> void:
	var command: String = p_input.text.strip_edges()
	if command.is_empty():
		return
	_append(p_session_id, "> " + command)
	p_input.text = ""
	_send(p_session_id, "exec", {"command": command})


func _control_button(p_text: String, p_session_id: int, p_command: String) -> Button:
	var button: Button = Button.new()
	button.text = p_text
	button.pressed.connect(func() -> void: _send_bare(p_session_id, p_command))
	return button


func _send_bare(p_session_id: int, p_command: String) -> void:
	var entry: Dictionary = _sessions.get(p_session_id, {})
	if entry.is_empty():
		return
	var session: EditorDebuggerSession = entry["session"]
	if session == null:
		return
	session.send_message(p_command, [])
	_append(p_session_id, "[ctrl] " + p_command)


func _send(p_session_id: int, p_op: String, p_args: Dictionary) -> int:
	var entry: Dictionary = _sessions.get(p_session_id, {})
	if entry.is_empty():
		return -1
	var session: EditorDebuggerSession = entry["session"]
	if session == null:
		return -1
	var seq: int = _next_seq
	_next_seq += 1
	session.send_message("%s:req" % PREFIX, [{
		"v": 1,
		"seq": seq,
		"op": p_op,
		"args": p_args,
	}])
	return seq


func _handle_response(p_data: Array, p_session_id: int) -> void:
	var payload: Dictionary = _first_payload(p_data)
	if payload.is_empty():
		return
	var ok: bool = bool(payload.get("ok", false))
	_append(p_session_id, "%s %s" % ["OK" if ok else "ERR", String(payload.get("message", ""))])
	if not ok:
		_set_status(p_session_id, "error")


func _handle_event(p_data: Array, p_session_id: int) -> void:
	var payload: Dictionary = _first_payload(p_data)
	if payload.is_empty():
		return
	var event: String = String(payload.get("event", ""))
	var data: Variant = payload.get("data", null)
	if event == "command" and data is Dictionary:
		var command_data: Dictionary = data as Dictionary
		_append(p_session_id, "[cmd] %s %s" % [
			String(command_data.get("command", "?")),
			"ok" if bool(command_data.get("success", false)) else "failed",
		])
	elif event == "hello":
		_set_status(p_session_id, "attached")
	else:
		_append(p_session_id, "[event] %s" % event)


func _connect_session(p_session: EditorDebuggerSession, p_session_id: int) -> void:
	p_session.started.connect(func() -> void: _set_status(p_session_id, "running"))
	p_session.stopped.connect(func() -> void: _set_status(p_session_id, "stopped"))
	p_session.breaked.connect(func(_can_debug: bool) -> void: _set_status(p_session_id, "paused"))
	p_session.continued.connect(func() -> void: _set_status(p_session_id, "running"))


func _append(p_session_id: int, p_text: String) -> void:
	var entry: Dictionary = _sessions.get(p_session_id, {})
	if entry.is_empty():
		return
	var output: RichTextLabel = entry.get("output", null)
	if output != null:
		output.append_text(p_text + "\n")


func _set_status(p_session_id: int, p_text: String) -> void:
	var entry: Dictionary = _sessions.get(p_session_id, {})
	if entry.is_empty():
		return
	var status: Label = entry.get("status", null)
	if status != null:
		status.text = "Xebug: " + p_text


func _first_payload(p_data: Array) -> Dictionary:
	if p_data.is_empty():
		return {}
	if p_data[0] is Dictionary:
		return p_data[0] as Dictionary
	return {}


func _suffix(p_message: String) -> String:
	var separator: int = p_message.rfind(":")
	if separator >= 0:
		return p_message.substr(separator + 1)
	return p_message


## Mirrors built-in breakpoint changes for later two-way sync.
func _breakpoint_set_in_tree(p_script: Script, p_line: int, p_enabled: bool) -> void:
	if p_script == null:
		return
	_builtin_breakpoints["%s:%d" % [p_script.resource_path, p_line]] = p_enabled
	_refresh_bp_labels()


## Clears the mirrored built-in breakpoint cache.
func _breakpoints_cleared_in_tree() -> void:
	_builtin_breakpoints.clear()
	_refresh_bp_labels()


func _refresh_bp_labels() -> void:
	for entry: Variant in _sessions.values():
		if not (entry is Dictionary):
			continue
		var panel: VBoxContainer = (entry as Dictionary).get("panel", null)
		if panel == null:
			continue
		var label: Label = panel.get_meta("bp_label", null)
		if label != null:
			label.text = "Built-in breakpoints: %d" % _builtin_breakpoints.size()


## Returns the mirrored built-in breakpoints (path:line -> enabled).
func get_builtin_breakpoints() -> Dictionary:
	return _builtin_breakpoints
