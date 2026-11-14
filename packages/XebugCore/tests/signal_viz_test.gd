## Tests for the Signal Visualizer canvas and its path/anchor contract.
##
## Covers the P-001 acceptance criteria that can be checked headlessly:
## view-transform round trip, cursor-anchored zoom, path-key consistency
## (arrows actually get built), and rename-sweep string hygiene.
extends Node

const CANVAS_PATH: String = "res://addons/xebug/scripts/signal_viz_canvas.gd"
const MODULE_PATH: String = "res://addons/xebug/modules/xebug_signal_viz.gd"
const PLUGIN_PATH: String = "res://addons/xebug/xebug_console_plugin.gd"


func _new_canvas() -> Control:
	var script: GDScript = load(CANVAS_PATH) as GDScript
	if script == null:
		return null
	return script.new() as Control


func _sample_tree() -> Dictionary:
	return {
		"name": "res://",
		"path": "res://",
		"is_dir": true,
		"is_file": false,
		"file_type": "",
		"children": [{
			"name": "a.gd",
			"path": "res://a.gd",
			"is_dir": false,
			"is_file": true,
			"file_type": "gdscript",
			"children": [],
			"signal_count": 1,
			"connection_count": 1
		}],
		"signal_count": 0,
		"connection_count": 0
	}


func _sample_scan() -> Dictionary:
	return {
		"files": [{
			"path": "res://a.gd",
			"type": "gdscript",
			"declared": [{"signal_name": "tick"}],
			"connections": [{"signal_name": "tick"}],
			"emits": [{"signal_name": "tick"}]
		}]
	}


func _sample_audit() -> Dictionary:
	return {
		"healthy": [{
			"signal_name": "tick",
			"declared_in": [{"file": "res://a.gd"}]
		}],
		"orphaned": [],
		"broken": []
	}


func test_view_transform_round_trip() -> Dictionary:
	var canvas: Control = _new_canvas()
	if canvas == null:
		return {"ok": false, "message": "could not load canvas script"}
	canvas.set("_zoom", 1.75)
	canvas.set("_view_offset", Vector2(42.0, -17.0))
	var world: Vector2 = Vector2(130.0, 88.0)
	var screen: Vector2 = canvas.call("_world_to_screen", world)
	var round_trip: Vector2 = canvas.call("_screen_to_world", screen)
	canvas.free()
	if round_trip.distance_to(world) > 0.001:
		return {"ok": false, "message": "round trip drifted: %s vs %s" % [round_trip, world]}
	return {"ok": true, "message": "view transform round-trips"}


func test_zoom_anchor_stays_under_cursor() -> Dictionary:
	var canvas: Control = _new_canvas()
	if canvas == null:
		return {"ok": false, "message": "could not load canvas script"}
	canvas.set("_zoom", 1.0)
	canvas.set("_view_offset", Vector2(15.0, 25.0))
	var cursor: Vector2 = Vector2(240.0, 160.0)
	var world_before: Vector2 = canvas.call("_screen_to_world", cursor)
	canvas.call("_zoom_at", cursor, 1.6)
	var screen_after: Vector2 = canvas.call("_world_to_screen", world_before)
	canvas.free()
	if screen_after.distance_to(cursor) > 0.001:
		return {"ok": false, "message": "cursor anchor moved: %s vs %s" % [screen_after, cursor]}
	return {"ok": true, "message": "cursor stays anchored while zooming"}


func test_tree_paths_are_plain_res_paths() -> Dictionary:
	var canvas: Control = _new_canvas()
	if canvas == null:
		return {"ok": false, "message": "could not load canvas script"}
	canvas.call("set_tree_data", _sample_tree())
	var rows: Array = canvas.get("_flat_rows") as Array
	canvas.free()
	if rows.is_empty():
		return {"ok": false, "message": "flat list is empty"}
	var found_path: String = ""
	for row: Variant in rows:
		var row_dict: Dictionary = row as Dictionary
		if String(row_dict.get("name", "")) == "a.gd":
			found_path = String(row_dict.get("path", ""))
			break
	if found_path != "res://a.gd":
		return {"ok": false, "message": "unexpected tree path: %s" % found_path}
	return {"ok": true, "message": "tree path is plain res://"}


func test_arrows_build_from_matching_paths() -> Dictionary:
	var canvas: Control = _new_canvas()
	if canvas == null:
		return {"ok": false, "message": "could not load canvas script"}
	canvas.call("set_tree_data", _sample_tree())
	canvas.call("set_signal_data", _sample_audit(), _sample_scan())
	var anchors: Dictionary = canvas.get("_file_anchors") as Dictionary
	var arrows: Array = canvas.get("_arrows") as Array
	var anchored: bool = anchors.has("res://a.gd")
	var arrow_count: int = arrows.size()
	canvas.free()
	if not anchored:
		return {"ok": false, "message": "file path was not anchored: %s" % [anchors.keys()]}
	if arrow_count < 1:
		return {"ok": false, "message": "no arrows built from matching paths"}
	return {"ok": true, "message": "%d arrows built" % arrow_count}


func test_no_private_engine_references() -> Dictionary:
	# The public repo must not name the private engine. The needle is assembled
	# at runtime so this guard does not itself embed the token.
	var forbidden: String = "Dre" + "am"
	var damaged: Array[String] = []
	for path: String in [MODULE_PATH, PLUGIN_PATH]:
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file == null:
			return {"ok": false, "message": "could not open %s" % path}
		var text: String = file.get_as_text()
		file.close()
		if text.contains(forbidden):
			damaged.append(path)
	if not damaged.is_empty():
		return {"ok": false, "message": "private engine reference in %s" % [damaged]}
	return {"ok": true, "message": "no private engine references"}


func _nested_scan() -> Dictionary:
	return {
		"files": [{
			"path": "res://scripts/a.gd",
			"type": "gdscript",
			"declared": [{"name": "tick", "line": 3}],
			"connections": [{"signal_name": "tick", "line": 8, "target_method": "_on_tick"}],
			"emits": [{"signal_name": "tick", "line": 12}],
			"functions": [{"name": "_on_tick", "line": 8}]
		}]
	}


func _nested_audit() -> Dictionary:
	return {
		"healthy": [{
			"signal_name": "tick",
			"declared_in": [{"file": "res://scripts/a.gd", "line": 3}],
			"connection_count": 1,
			"emit_count": 1
		}],
		"orphaned": [],
		"broken": []
	}


func test_snapshot_atomically_expands_and_routes() -> Dictionary:
	var canvas: Control = _new_canvas()
	if canvas == null:
		return {"ok": false, "message": "could not load canvas script"}
	canvas.call("set_signal_data", _nested_audit(), _nested_scan())
	var rows: Array = canvas.get("_flat_rows") as Array
	var arrows: Array = canvas.get("_arrows") as Array
	var found_deep_file: bool = false
	for row: Variant in rows:
		if String((row as Dictionary).get("path", "")) == "res://scripts/a.gd":
			found_deep_file = true
			break
	var first_count: int = arrows.size()
	canvas.call("set_signal_data", _nested_audit(), _nested_scan())
	var second_count: int = (canvas.get("_arrows") as Array).size()
	canvas.free()
	if not found_deep_file:
		return {"ok": false, "message": "nested file was not expanded by default"}
	if first_count < 1:
		return {"ok": false, "message": "no arrows were built"}
	if second_count != first_count:
		return {"ok": false, "message": "snapshot rebuild was not deterministic"}
	return {"ok": true, "message": "snapshot expands dirs and rebuilds deterministically"}


func test_snapshot_does_not_depend_on_setter_order() -> Dictionary:
	var canvas: Control = _new_canvas()
	if canvas == null:
		return {"ok": false, "message": "could not load canvas script"}
	canvas.call("set_signal_data", _nested_audit(), _nested_scan())
	canvas.call("set_tree_data", _sample_tree())
	var rows: Array = canvas.get("_flat_rows") as Array
	var anchors: Dictionary = canvas.get("_file_anchors") as Dictionary
	canvas.free()
	if rows.is_empty():
		return {"ok": false, "message": "rows were cleared by the legacy tree setter"}
	if not anchors.has("res://scripts/a.gd"):
		return {"ok": false, "message": "file anchor missing after out-of-order setters"}
	return {"ok": true, "message": "snapshot remains valid regardless of setter order"}
