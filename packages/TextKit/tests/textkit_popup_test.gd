## Suggestion popup selection tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _entry(value: String) -> TextKitEntry:
	var entry: TextKitEntry = TextKitEntry.new()
	entry.value = value
	entry.label = value
	return entry


func test_set_entries_and_selection() -> Dictionary:
	var popup: TextKitPopup = TextKitPopup.new()
	popup.set_entries([_entry("a"), _entry("b"), _entry("c")])
	if popup.get_entries().size() != 3:
		popup.free()
		return Support.fail("entries were not stored")
	if popup.get_selected_index() != 0:
		popup.free()
		return Support.fail("first entry should be selected")
	popup.move_selection(1)
	if popup.get_selected_index() != 1:
		popup.free()
		return Support.fail("move_selection(1) failed")
	popup.move_selection(1)
	popup.move_selection(1)
	if popup.get_selected_index() != 0:
		popup.free()
		return Support.fail("selection should wrap forward")
	popup.move_selection(-1)
	if popup.get_selected_index() != 2:
		popup.free()
		return Support.fail("selection should wrap backward")
	popup.free()
	return Support.ok()


func test_accept_selected_emits_entry() -> Dictionary:
	var popup: TextKitPopup = TextKitPopup.new()
	popup.set_entries([_entry("a"), _entry("b")])
	popup.move_selection(1)
	var accepted: Array[String] = []
	popup.entry_selected.connect(func(entry: TextKitEntry) -> void: accepted.append(entry.value))
	var result: TextKitEntry = popup.accept_selected()
	if result == null or result.value != "b":
		popup.free()
		return Support.fail("accepted entry wrong")
	if accepted.size() != 1 or accepted[0] != "b":
		popup.free()
		return Support.fail("entry_selected signal wrong")
	popup.free()
	return Support.ok()


func test_empty_entries() -> Dictionary:
	var popup: TextKitPopup = TextKitPopup.new()
	popup.set_entries([])
	if popup.get_selected_entry() != null:
		popup.free()
		return Support.fail("empty popup should have no selection")
	popup.move_selection(1)
	if popup.accept_selected() != null:
		popup.free()
		return Support.fail("empty popup should not accept")
	popup.free()
	return Support.ok()
