## Tests for [SignalVizBoard] grouping, filtering, selection, and focus.
extends Node


func _sample_scan() -> Dictionary:
	return {
		"files": [
			{
				"path": "res://player.gd",
				"type": "gdscript",
				"declared": [
					{"name": "health_changed", "params": "", "line": 3},
					{"name": "damage_taken", "params": "", "line": 4},
					{"name": "unused_hook", "params": "", "line": 5},
					{"name": "pressed", "params": "", "line": 6}
				],
				"connections": [
					{
						"signal_name": "health_changed",
						"target_method": "_on_health_changed",
						"line": 10,
						"file": "res://player.gd"
					},
					{
						"signal_name": "pressed",
						"target_method": "_on_pressed",
						"line": 11,
						"file": "res://player.gd"
					}
				],
				"emits": [
					{"signal_name": "pressed", "line": 12, "is_emit_signal": false}
				],
				"functions": []
			},
			{
				"path": "res://hud.gd",
				"type": "gdscript",
				"declared": [],
				"connections": [],
				"emits": [],
				"functions": []
			}
		]
	}


func _sample_report() -> Dictionary:
	return {
		"healthy": [],
		"orphaned": [],
		"broken": [{
			"signal_name": "damage_taken",
			"file": "res://hud.gd",
			"line": 20,
			"target_method": "_on_damage_taken",
			"reason": "Missing target method."
		}]
	}


func _model() -> SignalVizModel:
	return SignalVizModel.from_scan(_sample_scan(), _sample_report())


func _new_board() -> SignalVizBoard:
	return SignalVizBoard.new()


func _finish(board: SignalVizBoard, result: Dictionary) -> Dictionary:
	if board != null:
		if board.get_parent() != null:
			board.get_parent().remove_child(board)
		board.free()
	return result


func _card_for(parent: Node, signal_name: String) -> PanelContainer:
	for node: Node in parent.find_children("*", "PanelContainer", true, false):
		if not node.has_meta("signal_name"):
			continue
		if String(node.get_meta("signal_name")) == signal_name:
			return node as PanelContainer
	return null


func _section_for(parent: Node, state: String) -> VBoxContainer:
	var content: Node = parent.get_node_or_null("Content")
	if content == null:
		return null
	for child: Node in content.get_children():
		if not child.has_meta("section_state"):
			continue
		if String(child.get_meta("section_state")) == state:
			return child as VBoxContainer
	return null


func _collect_text(node: Node, parts: PackedStringArray) -> void:
	if node is Label:
		parts.append((node as Label).text)
	elif node is RichTextLabel:
		parts.append((node as RichTextLabel).text)
	for child: Node in node.get_children():
		_collect_text(child, parts)


func _text_of(node: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	_collect_text(node, parts)
	return "\n".join(parts)


func test_set_model_builds_cards() -> Dictionary:
	var board: SignalVizBoard = _new_board()
	add_child(board)
	board.set_model(_model())
	if board.card_count() != 4:
		return _finish(board, {"ok": false, "message": "card_count = %d, expected 4" % board.card_count()})
	if board.section_count() != 3:
		return _finish(board, {"ok": false, "message": "section_count = %d, expected 3" % board.section_count()})
	for signal_name: String in ["damage_taken", "unused_hook", "health_changed", "pressed"]:
		if _card_for(board, signal_name) == null:
			return _finish(board, {"ok": false, "message": "missing card for %s" % signal_name})
	return _finish(board, {"ok": true, "message": "model built 4 cards in 3 sections"})


func test_sections_ordered_with_counts() -> Dictionary:
	var board: SignalVizBoard = _new_board()
	add_child(board)
	board.set_model(_model())
	var content: Node = board.get_node_or_null("Content")
	if content == null:
		return _finish(board, {"ok": false, "message": "missing Content container"})

	var states: PackedStringArray = PackedStringArray()
	for child: Node in content.get_children():
		if child.has_meta("section_state") and child.visible:
			states.append(String(child.get_meta("section_state")))
	var expected: PackedStringArray = PackedStringArray(["broken", "orphaned", "healthy"])
	if states != expected:
		return _finish(board, {"ok": false, "message": "visible section order = %s" % states})

	var broken: VBoxContainer = _section_for(board, "broken")
	var orphaned: VBoxContainer = _section_for(board, "orphaned")
	var healthy: VBoxContainer = _section_for(board, "healthy")
	if broken == null or orphaned == null or healthy == null:
		return _finish(board, {"ok": false, "message": "one or more sections missing"})
	if (broken.get_node("Header") as Label).text != "BROKEN (1)":
		return _finish(board, {"ok": false, "message": "broken header = %s" % (broken.get_node("Header") as Label).text})
	if (orphaned.get_node("Header") as Label).text != "ORPHANED (1)":
		return _finish(board, {"ok": false, "message": "orphaned header = %s" % (orphaned.get_node("Header") as Label).text})
	if (healthy.get_node("Header") as Label).text != "HEALTHY (2)":
		return _finish(board, {"ok": false, "message": "healthy header = %s" % (healthy.get_node("Header") as Label).text})
	return _finish(board, {"ok": true, "message": "sections ordered broken, orphaned, healthy"})


func test_counts_reflect_filters() -> Dictionary:
	var board: SignalVizBoard = _new_board()
	add_child(board)
	board.set_model(_model())

	var filter: SignalVizFilter = SignalVizFilter.new()
	filter.show_orphaned = false
	board.set_filter(filter)
	if board.card_count() != 3 or board.section_count() != 2:
		return _finish(board, {"ok": false, "message": "after hiding orphans: %d cards, %d sections" % [board.card_count(), board.section_count()]})

	filter.show_broken = false
	board.set_filter(filter)
	if board.card_count() != 2 or board.section_count() != 1:
		return _finish(board, {"ok": false, "message": "after hiding broken: %d cards, %d sections" % [board.card_count(), board.section_count()]})

	filter.signal_query = "pressed"
	board.set_filter(filter)
	if board.card_count() != 2 or board.section_count() != 1:
		return _finish(board, {"ok": false, "message": "search must not hide cards: %d cards, %d sections" % [board.card_count(), board.section_count()]})
	return _finish(board, {"ok": true, "message": "counts track category filters only"})


func test_broken_card_shows_marker_and_target() -> Dictionary:
	var board: SignalVizBoard = _new_board()
	add_child(board)
	board.set_model(_model())
	var card: PanelContainer = _card_for(board, "damage_taken")
	if card == null:
		return _finish(board, {"ok": false, "message": "missing broken card"})
	var text: String = _text_of(card)
	if not text.contains("!"):
		return _finish(board, {"ok": false, "message": "broken card text lacks '!' marker: %s" % text})
	if not text.contains("_on_damage_taken"):
		return _finish(board, {"ok": false, "message": "broken card text lacks target method: %s" % text})
	if not text.contains("BROKEN"):
		return _finish(board, {"ok": false, "message": "broken card text lacks state label: %s" % text})
	return _finish(board, {"ok": true, "message": "broken card carries marker and target method"})


func test_click_selects_and_emits() -> Dictionary:
	var board: SignalVizBoard = _new_board()
	add_child(board)
	board.set_model(_model())
	var card: PanelContainer = _card_for(board, "pressed")
	if card == null:
		return _finish(board, {"ok": false, "message": "missing pressed card"})

	var seen: Array[String] = []
	var handler: Callable = func(name: String) -> void: seen.append(name)
	board.signal_selected.connect(handler)

	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	card.gui_input.emit(event)

	board.signal_selected.disconnect(handler)
	if seen.size() != 1 or seen[0] != "pressed":
		return _finish(board, {"ok": false, "message": "signal_selected emitted %s" % [seen]})
	if board.selected_signal() != "pressed":
		return _finish(board, {"ok": false, "message": "selected_signal = %s" % board.selected_signal()})
	return _finish(board, {"ok": true, "message": "click selected and emitted the signal name"})


func test_focus_signal_selects() -> Dictionary:
	var board: SignalVizBoard = _new_board()
	add_child(board)
	board.set_model(_model())
	board.focus_signal("health_changed")
	if board.selected_signal() != "health_changed":
		return _finish(board, {"ok": false, "message": "selected_signal = %s" % board.selected_signal()})
	var card: PanelContainer = _card_for(board, "health_changed")
	if card == null or not bool(card.get_meta("selected", false)):
		return _finish(board, {"ok": false, "message": "focused card not marked selected"})
	return _finish(board, {"ok": true, "message": "focus_signal selected the card"})


func test_search_spotlight_dims_without_removing() -> Dictionary:
	var board: SignalVizBoard = _new_board()
	add_child(board)
	board.set_model(_model())
	var filter: SignalVizFilter = SignalVizFilter.new()
	filter.signal_query = "pressed"
	board.set_filter(filter)

	var non_match: PanelContainer = _card_for(board, "unused_hook")
	if non_match == null:
		return _finish(board, {"ok": false, "message": "non-matching card was removed"})
	if not non_match.visible:
		return _finish(board, {"ok": false, "message": "non-matching card was hidden"})
	if absf(non_match.modulate.a - 0.22) > 0.01:
		return _finish(board, {"ok": false, "message": "non-match alpha = %.3f" % non_match.modulate.a})

	var match_card: PanelContainer = _card_for(board, "pressed")
	if match_card == null or match_card.modulate.a < 0.99:
		return _finish(board, {"ok": false, "message": "matching card was dimmed"})
	if board.card_count() != 4:
		return _finish(board, {"ok": false, "message": "card_count = %d after spotlight" % board.card_count()})
	return _finish(board, {"ok": true, "message": "spotlight dimmed without removing cards"})


func test_category_filter_hides_card_and_section() -> Dictionary:
	var board: SignalVizBoard = _new_board()
	add_child(board)
	board.set_model(_model())
	var filter: SignalVizFilter = SignalVizFilter.new()
	filter.show_broken = false
	board.set_filter(filter)

	var card: PanelContainer = _card_for(board, "damage_taken")
	if card == null:
		return _finish(board, {"ok": false, "message": "broken card missing from tree"})
	if card.visible:
		return _finish(board, {"ok": false, "message": "broken card still visible"})
	var section: VBoxContainer = _section_for(board, "broken")
	if section == null or section.visible:
		return _finish(board, {"ok": false, "message": "empty broken section still visible"})
	if board.card_count() != 3:
		return _finish(board, {"ok": false, "message": "card_count = %d" % board.card_count()})
	if board.section_count() != 2:
		return _finish(board, {"ok": false, "message": "section_count = %d" % board.section_count()})
	return _finish(board, {"ok": true, "message": "category filter hid card and empty section"})


func test_search_matches_related_file_paths() -> Dictionary:
	var board: SignalVizBoard = _new_board()
	add_child(board)
	board.set_model(_model())
	var filter: SignalVizFilter = SignalVizFilter.new()
	filter.file_query = "hud.gd"
	board.set_filter(filter)
	var broken_alpha: float = board.card_alpha("damage_taken")
	var unrelated_alpha: float = board.card_alpha("health_changed")
	var result: Dictionary = _finish(board, {"ok": true, "message": "spotlight by file"})
	if broken_alpha <= unrelated_alpha:
		result = {
			"ok": false,
			"message": "file match did not spotlight its card: %.2f vs %.2f" % [
				broken_alpha, unrelated_alpha
			]
		}
	return result
