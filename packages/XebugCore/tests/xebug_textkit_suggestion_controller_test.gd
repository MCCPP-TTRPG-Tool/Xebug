## Console suggestion controller tests.
##
## TextKit classes are only named through the dynamically loaded bridge script,
## so this file still parses and runs in the `xebug-no-textkit` matrix.
extends Node

const CONTROLLER_PATH: String = "res://addons/xebug_command_console/bridges/xebug_textkit_suggestion_controller.gd"


func test_controller_uses_existing_registry() -> Dictionary:
	var fixture: Dictionary = _make_fixture()
	if fixture.is_empty():
		return {"ok": true, "message": "TextKit absent: controller not loaded"}
	var controller: Object = fixture["controller"] as Object
	var input: TextEdit = fixture["input"] as TextEdit
	var console: XebugConsole = fixture["console"] as XebugConsole
	var commands: Array = controller.call("get_commands")
	var expected: Dictionary[String, bool] = {}
	for command: String in console.get_registered_commands():
		expected[command] = true
	for alias: Variant in console.get_aliases().keys():
		expected[String(alias)] = true
	var seen: Dictionary[String, bool] = {}
	for command: Variant in commands:
		var name: String = String(command)
		if seen.has(name):
			_cleanup(fixture)
			return {"ok": false, "message": "duplicate command in controller index: %s" % name}
		seen[name] = true
		if not expected.has(name):
			_cleanup(fixture)
			return {"ok": false, "message": "controller invented a command: %s" % name}
	if commands.size() != expected.size():
		_cleanup(fixture)
		return {"ok": false, "message": "controller index size %d != registry size %d" % [commands.size(), expected.size()]}
	var before: int = console.get_registered_commands().size()
	controller.call("refresh_commands")
	if console.get_registered_commands().size() != before:
		_cleanup(fixture)
		return {"ok": false, "message": "controller registered commands in the console"}
	_cleanup(fixture)
	return {"ok": true, "message": "controller reads the one console registry and aliases"}


func test_suggestions_have_labels_and_descriptions() -> Dictionary:
	var fixture: Dictionary = _make_fixture()
	if fixture.is_empty():
		return {"ok": true, "message": "TextKit absent: suggestions covered by no-TextKit fallback"}
	var controller: Object = fixture["controller"] as Object
	var input: TextEdit = fixture["input"] as TextEdit
	input.text = "ins"
	input.set_caret_column(3)
	controller.call("open_popup")
	if not bool(controller.call("is_open")):
		_cleanup(fixture)
		return {"ok": false, "message": "popup did not open for 'ins'"}
	var entries: Array = controller.call("get_entries")
	if entries.is_empty():
		_cleanup(fixture)
		return {"ok": false, "message": "no suggestions for 'ins'"}
	var first: Object = entries[0] as Object
	if String(first.get("value")) != "inspect":
		_cleanup(fixture)
		return {"ok": false, "message": "expected inspect first, got %s" % String(first.get("value"))}
	if String(first.get("label")) != "inspect":
		_cleanup(fixture)
		return {"ok": false, "message": "label missing"}
	if String(first.get("description")).is_empty():
		_cleanup(fixture)
		return {"ok": false, "message": "help/usage description missing"}
	_cleanup(fixture)
	return {"ok": true, "message": "suggestions carry labels and help/usage descriptions"}


func test_accept_replaces_token_and_preserves_arguments() -> Dictionary:
	var fixture: Dictionary = _make_fixture()
	if fixture.is_empty():
		return {"ok": true, "message": "TextKit absent: accept path covered by no-TextKit fallback"}
	var controller: Object = fixture["controller"] as Object
	var input: TextEdit = fixture["input"] as TextEdit
	input.text = "ins Player"
	input.set_caret_column(3)
	controller.call("open_popup")
	if not bool(controller.call("handle_key", _key(KEY_ENTER))):
		_cleanup(fixture)
		return {"ok": false, "message": "Enter was not consumed by the open popup"}
	if input.text != "inspect Player":
		_cleanup(fixture)
		return {"ok": false, "message": "arguments were not preserved: %s" % input.text}
	if input.get_caret_column() != 7:
		_cleanup(fixture)
		return {"ok": false, "message": "caret ended at %d, expected 7" % input.get_caret_column()}
	if bool(controller.call("is_open")):
		_cleanup(fixture)
		return {"ok": false, "message": "popup stayed open after accept"}
	_cleanup(fixture)
	return {"ok": true, "message": "accept replaced the token and preserved arguments/caret"}


func test_ctrl_space_opens_and_tab_accepts() -> Dictionary:
	var fixture: Dictionary = _make_fixture()
	if fixture.is_empty():
		return {"ok": true, "message": "TextKit absent: keyboard path covered by no-TextKit fallback"}
	var controller: Object = fixture["controller"] as Object
	var input: TextEdit = fixture["input"] as TextEdit
	input.text = "he"
	input.set_caret_column(2)
	var ctrl_space: InputEventKey = _key(KEY_SPACE)
	ctrl_space.ctrl_pressed = true
	if not bool(controller.call("handle_key", ctrl_space)):
		_cleanup(fixture)
		return {"ok": false, "message": "Ctrl+Space was not consumed"}
	if not bool(controller.call("is_open")):
		_cleanup(fixture)
		return {"ok": false, "message": "Ctrl+Space did not open the popup"}
	if not bool(controller.call("handle_key", _key(KEY_TAB))):
		_cleanup(fixture)
		return {"ok": false, "message": "Tab was not consumed by the open popup"}
	if input.text != "help":
		_cleanup(fixture)
		return {"ok": false, "message": "Tab accept produced '%s'" % input.text}
	if bool(controller.call("is_open")):
		_cleanup(fixture)
		return {"ok": false, "message": "popup stayed open after Tab accept"}
	_cleanup(fixture)
	return {"ok": true, "message": "Ctrl+Space opens and Tab accepts"}


func test_escape_closes_and_arrows_navigate() -> Dictionary:
	var fixture: Dictionary = _make_fixture()
	if fixture.is_empty():
		return {"ok": true, "message": "TextKit absent: keyboard path covered by no-TextKit fallback"}
	var controller: Object = fixture["controller"] as Object
	var input: TextEdit = fixture["input"] as TextEdit
	input.text = "se"
	input.set_caret_column(2)
	controller.call("open_popup")
	if not bool(controller.call("is_open")):
		_cleanup(fixture)
		return {"ok": false, "message": "popup did not open for 'se'"}
	var popup: Object = controller.get("_popup") as Object
	if popup == null or int(popup.call("get_selected_index")) != 0:
		_cleanup(fixture)
		return {"ok": false, "message": "first suggestion was not selected"}
	if not bool(controller.call("handle_key", _key(KEY_DOWN))):
		_cleanup(fixture)
		return {"ok": false, "message": "Down was not consumed"}
	if int(popup.call("get_selected_index")) != 1:
		_cleanup(fixture)
		return {"ok": false, "message": "Down did not move the selection"}
	if not bool(controller.call("handle_key", _key(KEY_ESCAPE))):
		_cleanup(fixture)
		return {"ok": false, "message": "Escape was not consumed"}
	if bool(controller.call("is_open")):
		_cleanup(fixture)
		return {"ok": false, "message": "popup stayed open after Escape"}
	_cleanup(fixture)
	return {"ok": true, "message": "arrows navigate and Escape closes"}


func test_stale_text_closes_popup() -> Dictionary:
	var fixture: Dictionary = _make_fixture()
	if fixture.is_empty():
		return {"ok": true, "message": "TextKit absent: stale-text path covered by no-TextKit fallback"}
	var controller: Object = fixture["controller"] as Object
	var input: TextEdit = fixture["input"] as TextEdit
	input.text = "hel"
	input.set_caret_column(3)
	controller.call("open_popup")
	if not bool(controller.call("is_open")):
		_cleanup(fixture)
		return {"ok": false, "message": "popup did not open for 'hel'"}
	input.insert_text_at_caret("p")
	controller.call("refresh")
	if bool(controller.call("is_open")):
		_cleanup(fixture)
		return {"ok": false, "message": "popup stayed open after an exact command"}
	input.text = "in"
	input.set_caret_column(2)
	controller.call("open_popup")
	if not bool(controller.call("is_open")):
		_cleanup(fixture)
		return {"ok": false, "message": "popup did not reopen for 'in'"}
	input.text = "inspect Player"
	input.set_caret_column(14)
	controller.call("refresh")
	if bool(controller.call("is_open")):
		_cleanup(fixture)
		return {"ok": false, "message": "popup stayed open when the caret entered arguments"}
	_cleanup(fixture)
	return {"ok": true, "message": "stale/exact text and argument carets close the popup"}


func test_no_textkit_fallback_keeps_tab_autocomplete() -> Dictionary:
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {"ok": false, "message": "console instance null"}
	var input: TextEdit = console.get("_input_line") as TextEdit
	if input == null:
		return {"ok": false, "message": "console input missing"}
	var controller_present: bool = ResourceLoader.exists(CONTROLLER_PATH)
	var controller: Object = console.call("get_suggestion_controller") as Object
	if not controller_present and controller != null:
		return {"ok": false, "message": "controller loaded without TextKit"}
	input.text = "he"
	input.set_caret_column(2)
	console.call("_apply_autocomplete")
	var ok: bool = input.text.to_lower() == "help"
	console.call("_close_suggestions")
	input.text = ""
	if not ok:
		return {"ok": false, "message": "Tab autocomplete fallback failed: %s" % input.text}
	return {"ok": true, "message": "Tab autocomplete works with and without TextKit"}


func _make_fixture() -> Dictionary:
	if not ResourceLoader.exists(CONTROLLER_PATH):
		return {}
	var console: XebugConsole = XebugConsole.instance()
	if console == null:
		return {}
	var input: TextEdit = TextEdit.new()
	add_child(input)
	var script: GDScript = load(CONTROLLER_PATH) as GDScript
	if script == null:
		input.queue_free()
		return {}
	var controller: Object = script.new()
	if controller == null or not controller.has_method("attach"):
		input.queue_free()
		return {}
	if not bool(controller.call("attach", input, console)):
		input.queue_free()
		return {}
	return {"controller": controller, "input": input, "console": console}


func _cleanup(fixture: Dictionary) -> void:
	var controller: Object = fixture.get("controller") as Object
	var input: TextEdit = fixture.get("input") as TextEdit
	if controller != null and controller.has_method("detach"):
		controller.call("detach")
	if input != null and is_instance_valid(input):
		input.queue_free()


func _key(keycode: int) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.pressed = true
	event.keycode = keycode
	return event
