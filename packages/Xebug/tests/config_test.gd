## Tests for configuration setters, signal emission, and output API.
extends Node

var _sig_fired_registered: bool = false
var _sig_fired_unregistered: bool = false


func _on_registered(_name: String) -> void:
	_sig_fired_registered = true


func _on_unregistered(_name: String) -> void:
	_sig_fired_unregistered = true


func test_set_max_output_lines() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.set_max_output_lines(50)
	console.set_max_output_lines(10)
	return {"ok": true, "message": "set_max_output_lines accepted values"}


func test_set_max_output_lines_clamps_to_one() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.set_max_output_lines(0)
	if console.get_max_output_lines() < 1:
		return {"ok": false, "message": "set_max_output_lines(0) should clamp to >= 1"}
	return {"ok": true, "message": "set_max_output_lines clamps to minimum of 1"}


func test_set_max_history_items() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.set_max_history_items(20)
	return {"ok": true, "message": "set_max_history_items accepted value"}


func test_set_console_layer() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.set_console_layer(500)
	if console.get_console_layer() != 500:
		return {"ok": false, "message": "get_console_layer() should return 500 after set"}
	return {"ok": true, "message": "set/get_console_layer works"}


func test_signal_command_registered_fires() -> Dictionary:
	_sig_fired_registered = false
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.command_registered.connect(_on_registered)
	console.register_command("test.sig", Callable(self, "_dummy"), "", "", "TestProvider")
	console.unregister_command("test.sig")
	if not _sig_fired_registered:
		return {"ok": false, "message": "command_registered signal did not fire"}
	return {"ok": true, "message": "command_registered signal fired correctly"}


func test_signal_command_unregistered_fires() -> Dictionary:
	_sig_fired_unregistered = false
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.sig2", Callable(self, "_dummy"), "", "", "TestProvider")
	console.command_unregistered.connect(_on_unregistered)
	console.unregister_command("test.sig2")
	if not _sig_fired_unregistered:
		return {"ok": false, "message": "command_unregistered signal did not fire"}
	return {"ok": true, "message": "command_unregistered signal fired correctly"}


func test_parse_command_line_empty_quotes() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.eq", Callable(self, "_dummy"), "", "", "TestProvider")
	var result: Dictionary = console.execute_command('test.eq ""')
	console.unregister_command("test.eq")
	if not result.get("ok", false):
		return {"ok": false, "message": "empty quoted string should not crash"}
	return {"ok": true, "message": "empty quoted string handled"}


func test_parse_command_line_unclosed_quote() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.register_command("test.uq", Callable(self, "_capture_args"), "", "", "TestProvider")
	var result: Dictionary = console.execute_command('test.uq "unclosed')
	console.unregister_command("test.uq")
	if not result.get("ok", false):
		return {"ok": false, "message": "unclosed quote should not crash"}
	var args: Array = result.get("args", [])
	if args.size() != 1:
		return {"ok": false, "message": "unclosed quote should produce 1 arg, got %d" % args.size()}
	if String(args[0]) != "unclosed":
		return {"ok": false, "message": "unclosed quote should capture text without quote mark"}
	return {"ok": true, "message": "unclosed quote handled without error"}


func test_public_append_output_line() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.append_output_line("test line")
	return {"ok": true, "message": "append_output_line completed without error"}


func test_public_clear_output_lines() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.clear_output_lines()
	return {"ok": true, "message": "clear_output_lines completed without error"}


func test_set_console_theme() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var theme: Theme = Theme.new()
	console.set_console_theme(theme)
	return {"ok": true, "message": "set_console_theme completed without error"}


func test_set_panel_color() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	console.set_panel_color(Color.RED)
	console.set_panel_color(Color(0.1, 0.2, 0.3))
	return {"ok": true, "message": "set_panel_color accepted multiple colors"}


func test_set_output_font() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var font: SystemFont = SystemFont.new()
	console.set_output_font(font)
	return {"ok": true, "message": "set_output_font completed without error"}


func test_theme_api_chain() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var theme: Theme = Theme.new()
	console.set_console_theme(theme)
	console.set_panel_color(Color.DARK_GREEN)
	var font: SystemFont = SystemFont.new()
	font.font_size = 14
	console.set_output_font(font)
	return {"ok": true, "message": "theme API chain works"}


func test_resize_handle_exists() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	if console._resize_handle == null:
		return {"ok": false, "message": "resize handle is null"}
	return {"ok": true, "message": "resize handle exists"}


func test_resize_handle_anchors() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	var handle: Control = console._resize_handle
	if handle == null:
		return {"ok": false, "message": "resize handle is null"}
	if not is_equal_approx(handle.anchor_left, 0.02):
		return {"ok": false, "message": "handle anchor_left should be 0.02, got %.6f" % handle.anchor_left}
	if not is_equal_approx(handle.anchor_right, 0.98):
		return {"ok": false, "message": "handle anchor_right should be 0.98, got %.6f" % handle.anchor_right}
	if handle.offset_top != -4:
		return {"ok": false, "message": "handle offset_top should be -4, got %d" % handle.offset_top}
	if handle.offset_bottom != 4:
		return {"ok": false, "message": "handle offset_bottom should be 4, got %d" % handle.offset_bottom}
	return {"ok": true, "message": "resize handle anchors correct"}


func test_drag_state_initialized() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	if console._is_dragging:
		return {"ok": false, "message": "_is_dragging should start false"}
	if console._is_resizing:
		return {"ok": false, "message": "_is_resizing should start false"}
	if console._drag_start_mouse != Vector2.ZERO:
		return {"ok": false, "message": "_drag_start_mouse should start zero"}
	return {"ok": true, "message": "drag/resize state initialized"}


func test_drag_handler_no_crash() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	# Synthetic mouse press in title bar area.
	var mb: InputEventMouseButton = InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	mb.global_position = Vector2(100, 50)
	console._on_panel_gui_input(mb)
	# Synthetic mouse motion.
	var mm: InputEventMouseMotion = InputEventMouseMotion.new()
	mm.global_position = Vector2(150, 80)
	console._on_panel_gui_input(mm)
	# Release.
	mb = InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = false
	console._on_panel_gui_input(mb)
	return {"ok": true, "message": "drag handler responds to mock events"}


func test_resize_handler_no_crash() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "instance null"}
	# Synthetic mouse press on resize handle.
	var mb: InputEventMouseButton = InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	mb.global_position = Vector2(200, 400)
	console._on_resize_handle_input(mb)
	# Synthetic mouse motion (drag down).
	var mm: InputEventMouseMotion = InputEventMouseMotion.new()
	mm.global_position = Vector2(200, 450)
	console._on_resize_handle_input(mm)
	# Release.
	mb = InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = false
	console._on_resize_handle_input(mb)
	return {"ok": true, "message": "resize handler responds to mock events"}


func _dummy(_args: PackedStringArray) -> Dictionary:
	return {"ok": true, "command": "test.dummy", "message": "dummy"}


func _capture_args(args: PackedStringArray) -> Dictionary:
	return {"ok": true, "command": "test.capture", "message": "captured %d args" % args.size(), "args": args}
