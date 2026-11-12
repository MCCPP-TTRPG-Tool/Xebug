## Popup state machine, action menu, and placement tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _entry(value: String) -> TextKitEntry:
	return TextKitEntry.new(value, value)


func _key(keycode: int, pressed: bool = true) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.pressed = pressed
	event.keycode = keycode
	return event


func test_initial_state_is_closed() -> Dictionary:
	var popup: TextKitPopup = TextKitPopup.new()
	if popup.get_state() != TextKitPopup.State.CLOSED:
		popup.free()
		return Support.fail("new popup should be closed")
	if popup.get_state_name() != &"closed":
		popup.free()
		return Support.fail("closed state name wrong")
	popup.free()
	return Support.ok()


func test_loading_empty_and_error_states() -> Dictionary:
	var popup: TextKitPopup = TextKitPopup.new()
	popup.set_loading("waiting")
	if popup.get_state() != TextKitPopup.State.SUGGESTIONS_LOADING:
		popup.free()
		return Support.fail("loading state missing")
	if popup.get_status_text() != "waiting":
		popup.free()
		return Support.fail("loading message missing")
	popup.set_entries([])
	if popup.get_state() != TextKitPopup.State.EMPTY:
		popup.free()
		return Support.fail("empty state missing")
	popup.set_error("boom")
	if popup.get_state() != TextKitPopup.State.ERROR:
		popup.free()
		return Support.fail("error state missing")
	if popup.get_error_message() != "boom":
		popup.free()
		return Support.fail("error message missing")
	popup.free()
	return Support.ok()


func test_one_default_entry_is_not_actionable() -> Dictionary:
	var popup: TextKitPopup = TextKitPopup.new()
	var entry: TextKitEntry = _entry("only")
	popup.set_one_default_entry(entry)
	if popup.get_state() != TextKitPopup.State.ONE_DEFAULT_ENTRY:
		popup.free()
		return Support.fail("one-default state missing")
	if not popup.is_default_entry() or popup.get_entries().size() != 1:
		popup.free()
		return Support.fail("default entry was not stored")
	if popup.get_selected_entry() != null or popup.get_selected_index() != -1:
		popup.free()
		return Support.fail("default chip must not be selectable")
	if popup.accept_selected() != null:
		popup.free()
		return Support.fail("default chip must not auto-accept")
	var accepted: Array[String] = []
	popup.entry_accepted.connect(func(value: TextKitEntry) -> void: accepted.append(value.value))
	if popup.accept_default() != entry or accepted != ["only"]:
		popup.free()
		return Support.fail("explicit default accept failed")
	popup.free()
	return Support.ok()


func test_action_menu_and_callback() -> Dictionary:
	var popup: TextKitPopup = TextKitPopup.new()
	var calls: Array[String] = []
	var action: TextKitAction = TextKitAction.new()
	action.id = &"inspect"
	action.label = "Inspect"
	action.callback = func(context: Dictionary) -> bool:
		calls.append(String(context.get("field", "")))
		return true
	var disabled: TextKitAction = TextKitAction.new()
	disabled.id = &"disabled"
	disabled.enabled_when = func(_context: Dictionary) -> bool:
		return false
	popup.set_actions([action, disabled], {"field": "hero"})
	if popup.get_state() != TextKitPopup.State.ACTIONS:
		popup.free()
		return Support.fail("actions state missing")
	if popup.get_selected_action() != action:
		popup.free()
		return Support.fail("first enabled action should be selected")
	popup.move_selection(1)
	if popup.get_selected_action() != action:
		popup.free()
		return Support.fail("disabled action should be skipped")
	if popup.accept_action() != action or calls != ["hero"]:
		popup.free()
		return Support.fail("action callback did not run")
	popup.free()
	return Support.ok()


func test_keyboard_navigation_and_cancel() -> Dictionary:
	var popup: TextKitPopup = TextKitPopup.new()
	popup.set_entries([_entry("a"), _entry("b")])
	if not popup.handle_key(_key(KEY_DOWN)):
		popup.free()
		return Support.fail("Down should be consumed")
	if popup.get_selected_index() != 1:
		popup.free()
		return Support.fail("Down did not move selection")
	var cancelled: Array[int] = [0]
	popup.cancelled.connect(func() -> void: cancelled[0] += 1)
	if not popup.handle_key(_key(KEY_ESCAPE)):
		popup.free()
		return Support.fail("Escape should be consumed")
	if cancelled[0] != 1 or popup.get_state() != TextKitPopup.State.CLOSED:
		popup.free()
		return Support.fail("Escape should cancel and close")
	popup.free()
	return Support.ok()


func test_category_cycling() -> Dictionary:
	var popup: TextKitPopup = TextKitPopup.new()
	var first: TextKitEntry = _entry("alpha")
	first.category = &"letters"
	var second: TextKitEntry = _entry("beta")
	second.category = &"greek"
	popup.set_entries([first, second])
	popup.cycle_category(1)
	if popup.get_selected_entry() != second:
		popup.free()
		return Support.fail("category cycle should select the next category")
	popup.free()
	return Support.ok()


func test_anchor_flips_and_clamps() -> Dictionary:
	var viewport: Rect2 = Rect2(0, 0, 800, 600)
	var below: Rect2i = TextKitPopup.anchor_rect(
		Rect2(100, 100, 20, 20),
		viewport,
		Vector2i(200, 100)
	)
	if below.position.y <= 100:
		return Support.fail("popup should open below the anchor")
	var above: Rect2i = TextKitPopup.anchor_rect(
		Rect2(100, 560, 20, 20),
		viewport,
		Vector2i(200, 100)
	)
	if above.position.y >= 560:
		return Support.fail("popup should flip above near the bottom")
	if above.end.y > viewport.end.y:
		return Support.fail("flipped popup should stay in the viewport")
	var right: Rect2i = TextKitPopup.anchor_rect(
		Rect2(790, 100, 20, 20),
		viewport,
		Vector2i(200, 100)
	)
	if right.end.x > viewport.end.x:
		return Support.fail("popup should clamp to the right edge")
	return Support.ok()


func test_show_for_anchor_without_tree_is_safe() -> Dictionary:
	var popup: TextKitPopup = TextKitPopup.new()
	popup.set_entries([_entry("a")])
	popup.show_for_anchor(Rect2(10, 10, 20, 20), Rect2(0, 0, 500, 300))
	if popup.get_state() != TextKitPopup.State.SUGGESTIONS_READY:
		popup.free()
		return Support.fail("showing should not change content state")
	popup.free()
	return Support.ok()
