## Headless tests for [SignalVizLayout] world-space geometry.
##
## Covers viewport independence, deterministic hub order, arrow direction and
## deduplication, hit-test priority, lookup helpers, bounds, and empty-model
## safety.
extends Node


const LAYOUT_PATH: String = "res://addons/xebug_command_console/scripts/signal_viz_layout.gd"


class FakeModel extends RefCounted:
	var _files: Array[Dictionary] = []
	var _signals: Array[Dictionary] = []
	var _edges: Array[Dictionary] = []

	func _init(p_files: Array, p_signals: Array, p_edges: Array) -> void:
		for file: Variant in p_files:
			if file is Dictionary:
				_files.append(file as Dictionary)
		for sig: Variant in p_signals:
			if sig is Dictionary:
				_signals.append(sig as Dictionary)
		for edge: Variant in p_edges:
			if edge is Dictionary:
				_edges.append(edge as Dictionary)

	func files() -> Array[Dictionary]:
		return _files

	func signals() -> Array[Dictionary]:
		return _signals

	func edges() -> Array[Dictionary]:
		return _edges

	func generation() -> int:
		return 1


func _new_layout() -> RefCounted:
	var script: GDScript = load(LAYOUT_PATH) as GDScript
	if script == null:
		return null
	return script.new() as RefCounted


func _sample_files() -> Array:
	return [
		{
			"path": "res://scripts/a.gd",
			"type": "gdscript",
			"signal_count": 2,
			"connection_count": 1
		},
		{
			"path": "res://scripts/b.gd",
			"type": "gdscript",
			"signal_count": 1,
			"connection_count": 0
		},
		{
			"path": "res://scenes/main.tscn",
			"type": "tscn",
			"signal_count": 0,
			"connection_count": 1
		}
	]


func _sample_signals() -> Array:
	return [
		{"name": "tick", "state": "healthy", "builtin": false},
		{"name": "boom", "state": "broken", "builtin": false},
		{"name": "orphan", "state": "orphaned", "builtin": false}
	]


func _sample_edges() -> Array:
	return [
		{"kind": "declared", "signal_name": "tick", "file": "res://scripts/a.gd", "line": 1},
		{"kind": "connected", "signal_name": "tick", "file": "res://scripts/a.gd", "line": 2},
		{"kind": "emitted", "signal_name": "tick", "file": "res://scripts/b.gd", "line": 3},
		{"kind": "broken", "signal_name": "boom", "file": "res://scripts/a.gd", "line": 4}
	]


func _sample_model() -> FakeModel:
	return FakeModel.new(_sample_files(), _sample_signals(), _sample_edges())


func test_viewport_independent_anchors() -> Dictionary:
	var layout: RefCounted = _new_layout()
	if layout == null:
		return {"ok": false, "message": "could not load layout"}

	layout.call("rebuild", _sample_model(), {})
	var row_before: Vector2 = layout.call("row_anchor", 1) as Vector2
	var rect_before: Rect2 = layout.call("row_rect", 1) as Rect2
	var tree_before: float = float(layout.call("tree_width"))

	layout.call("rebuild", _sample_model(), {})
	var row_after: Vector2 = layout.call("row_anchor", 1) as Vector2
	var rect_after: Rect2 = layout.call("row_rect", 1) as Rect2
	var tree_after: float = float(layout.call("tree_width"))

	if row_before != row_after:
		return {"ok": false, "message": "row anchor moved: %s vs %s" % [row_before, row_after]}
	if rect_before.size != rect_after.size:
		return {"ok": false, "message": "row content width changed on rebuild"}
	if tree_before != tree_after:
		return {"ok": false, "message": "tree width changed on rebuild"}
	for prop: Dictionary in layout.get_property_list():
		if String(prop.get("name", "")) == "size":
			return {"ok": false, "message": "layout exposes a viewport size property"}
	return {"ok": true, "message": "anchors and content widths are viewport independent"}


func test_hub_order_is_deterministic() -> Dictionary:
	var layout: RefCounted = _new_layout()
	if layout == null:
		return {"ok": false, "message": "could not load layout"}

	layout.call("rebuild", _sample_model(), {})
	var names: Array[String] = []
	var rects_before: Array[Rect2] = []
	for hub: Variant in layout.call("hubs") as Array:
		var hub_dict: Dictionary = hub as Dictionary
		names.append(String(hub_dict.get("signal_name", "")))
		rects_before.append(hub_dict.get("rect", Rect2()) as Rect2)

	if names != ["boom", "orphan", "tick"]:
		return {"ok": false, "message": "unexpected hub order: %s" % [names]}

	layout.call("rebuild", _sample_model(), {})
	var rects_after: Array[Rect2] = []
	for hub: Variant in layout.call("hubs") as Array:
		rects_after.append((hub as Dictionary).get("rect", Rect2()) as Rect2)

	if rects_before != rects_after:
		return {"ok": false, "message": "hub positions changed on rebuild"}
	return {"ok": true, "message": "hub order and positions are stable"}


func test_arrow_directions() -> Dictionary:
	var layout: RefCounted = _new_layout()
	if layout == null:
		return {"ok": false, "message": "could not load layout"}
	layout.call("rebuild", _sample_model(), {})

	var directions: Dictionary = {}
	for arrow: Variant in layout.call("arrows") as Array:
		var a: Dictionary = arrow as Dictionary
		directions[String(a.get("kind", ""))] = {
			"from": String(a.get("from_kind", "")),
			"to": String(a.get("to_kind", ""))
		}

	var expected: Dictionary = {
		"declared": {"from": "row", "to": "hub"},
		"connected": {"from": "hub", "to": "row"},
		"emitted": {"from": "row", "to": "hub"},
		"broken": {"from": "row", "to": "hub"}
	}
	for kind: String in expected:
		if not directions.has(kind):
			return {"ok": false, "message": "missing arrow kind: %s" % kind}
		var actual: Dictionary = directions[kind]
		if actual != expected[kind]:
			return {"ok": false, "message": "wrong direction for %s: %s" % [kind, actual]}
	return {"ok": true, "message": "all four arrow directions are correct"}


func test_no_duplicate_arrows() -> Dictionary:
	var layout: RefCounted = _new_layout()
	if layout == null:
		return {"ok": false, "message": "could not load layout"}

	var edges: Array = _sample_edges()
	edges.append({"kind": "declared", "signal_name": "tick", "file": "res://scripts/a.gd", "line": 1})
	var model: FakeModel = FakeModel.new(_sample_files(), _sample_signals(), edges)
	layout.call("rebuild", model, {})

	var keys: Dictionary = {}
	var declared_count: int = 0
	for arrow: Variant in layout.call("arrows") as Array:
		var a: Dictionary = arrow as Dictionary
		if String(a.get("kind", "")) == "declared":
			declared_count += 1
		var key: String = "%s|%d|%d" % [
			String(a.get("kind", "")),
			int(a.get("from_index", -1)),
			int(a.get("to_index", -1))
		]
		if keys.has(key):
			return {"ok": false, "message": "duplicate arrow key: %s" % key}
		keys[key] = true

	if declared_count != 1:
		return {"ok": false, "message": "duplicate declared edges produced %d arrows" % declared_count}
	return {"ok": true, "message": "identical arrows are deduplicated"}


func test_hit_test_rows_have_priority() -> Dictionary:
	var layout: RefCounted = _new_layout()
	if layout == null:
		return {"ok": false, "message": "could not load layout"}
	layout.call("rebuild", _sample_model(), {})

	var rows: Array = layout.call("rows") as Array
	for i: int in range(rows.size()):
		var rect: Rect2 = layout.call("row_rect", i) as Rect2
		var hit: Dictionary = layout.call("hit_test", rect.get_center()) as Dictionary
		if String(hit.get("kind", "")) != "row":
			return {"ok": false, "message": "row %d not hit as row: %s" % [i, hit]}
		if int(hit.get("index", -1)) != i:
			return {"ok": false, "message": "row %d hit index mismatch: %s" % [i, hit]}
	return {"ok": true, "message": "every row center resolves to its row"}


func test_hit_test_row_and_hub() -> Dictionary:
	var layout: RefCounted = _new_layout()
	if layout == null:
		return {"ok": false, "message": "could not load layout"}
	layout.call("rebuild", _sample_model(), {})

	var row_index: int = int(layout.call("row_index_for_path", "res://scripts/a.gd"))
	if row_index < 0:
		return {"ok": false, "message": "sample row missing"}
	var row_rect: Rect2 = layout.call("row_rect", row_index) as Rect2
	var row_hit: Dictionary = layout.call("hit_test", row_rect.get_center()) as Dictionary
	if String(row_hit.get("kind", "")) != "row":
		return {"ok": false, "message": "row hit kind was %s" % row_hit.get("kind", "")}
	if String(row_hit.get("key", "")) != "res://scripts/a.gd":
		return {"ok": false, "message": "row hit key was %s" % row_hit.get("key", "")}

	var hub_index: int = int(layout.call("hub_index_for_signal", "tick"))
	if hub_index < 0:
		return {"ok": false, "message": "sample hub missing"}
	var hub_rect: Rect2 = layout.call("hub_rect", hub_index) as Rect2
	var hub_hit: Dictionary = layout.call("hit_test", hub_rect.get_center()) as Dictionary
	if String(hub_hit.get("kind", "")) != "hub":
		return {"ok": false, "message": "hub hit kind was %s" % hub_hit.get("kind", "")}
	if String(hub_hit.get("key", "")) != "tick":
		return {"ok": false, "message": "hub hit key was %s" % hub_hit.get("key", "")}
	return {"ok": true, "message": "row and hub hit-tests resolve to the right keys"}


func test_bounds_non_empty_for_sample() -> Dictionary:
	var layout: RefCounted = _new_layout()
	if layout == null:
		return {"ok": false, "message": "could not load layout"}
	layout.call("rebuild", _sample_model(), {})

	var bounds: Rect2 = layout.call("bounds") as Rect2
	if not bounds.has_area():
		return {"ok": false, "message": "bounds has no area: %s" % bounds}
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return {"ok": false, "message": "bounds size is degenerate: %s" % bounds.size}
	return {"ok": true, "message": "bounds cover the sample layout"}


func test_tree_width_is_positive() -> Dictionary:
	var layout: RefCounted = _new_layout()
	if layout == null:
		return {"ok": false, "message": "could not load layout"}
	layout.call("rebuild", _sample_model(), {})

	var width: float = float(layout.call("tree_width"))
	if width <= 0.0:
		return {"ok": false, "message": "tree width is not positive: %f" % width}
	var hubs: Array = layout.call("hubs") as Array
	if hubs.is_empty():
		return {"ok": false, "message": "sample produced no hubs"}
	var first_hub: Dictionary = hubs[0] as Dictionary
	var hub_rect: Rect2 = first_hub.get("rect", Rect2()) as Rect2
	if hub_rect.position.x <= width:
		return {"ok": false, "message": "hubs do not start after the tree gutter"}
	return {"ok": true, "message": "tree width is positive and hubs follow the gutter"}


func test_empty_model_is_safe() -> Dictionary:
	var layout: RefCounted = _new_layout()
	if layout == null:
		return {"ok": false, "message": "could not load layout"}
	layout.call("rebuild", FakeModel.new([], [], []), {})

	if not (layout.call("rows") as Array).is_empty():
		return {"ok": false, "message": "empty model produced rows"}
	if not (layout.call("hubs") as Array).is_empty():
		return {"ok": false, "message": "empty model produced hubs"}
	if not (layout.call("arrows") as Array).is_empty():
		return {"ok": false, "message": "empty model produced arrows"}
	if float(layout.call("tree_width")) != 0.0:
		return {"ok": false, "message": "empty model has nonzero tree width"}
	var bounds: Rect2 = layout.call("bounds") as Rect2
	if bounds != Rect2():
		return {"ok": false, "message": "empty model bounds were %s" % bounds}
	return {"ok": true, "message": "empty model is handled safely"}


func test_row_index_for_path_lookup() -> Dictionary:
	var layout: RefCounted = _new_layout()
	if layout == null:
		return {"ok": false, "message": "could not load layout"}
	layout.call("rebuild", _sample_model(), {})

	var index: int = int(layout.call("row_index_for_path", "res://scripts/b.gd"))
	if index < 0:
		return {"ok": false, "message": "known path was not found"}
	if int(layout.call("row_index_for_path", "res://missing.gd")) != -1:
		return {"ok": false, "message": "unknown path did not return -1"}
	return {"ok": true, "message": "row path lookup works"}


func test_hub_index_for_signal_lookup() -> Dictionary:
	var layout: RefCounted = _new_layout()
	if layout == null:
		return {"ok": false, "message": "could not load layout"}
	layout.call("rebuild", _sample_model(), {})

	var index: int = int(layout.call("hub_index_for_signal", "orphan"))
	if index < 0:
		return {"ok": false, "message": "known signal was not found"}
	if int(layout.call("hub_index_for_signal", "missing")) != -1:
		return {"ok": false, "message": "unknown signal did not return -1"}
	return {"ok": true, "message": "hub signal lookup works"}


func test_version_increments_on_rebuild() -> Dictionary:
	var layout: RefCounted = _new_layout()
	if layout == null:
		return {"ok": false, "message": "could not load layout"}

	var before: int = int(layout.call("version"))
	layout.call("rebuild", _sample_model(), {})
	var after_first: int = int(layout.call("version"))
	layout.call("rebuild", _sample_model(), {})
	var after_second: int = int(layout.call("version"))

	if after_first <= before:
		return {"ok": false, "message": "version did not increment"}
	if after_second <= after_first:
		return {"ok": false, "message": "version did not keep incrementing"}
	return {"ok": true, "message": "version increments on each rebuild"}
