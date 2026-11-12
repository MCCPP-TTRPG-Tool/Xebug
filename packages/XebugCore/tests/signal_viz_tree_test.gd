## Tests for [SignalVizTree] building, flattening, expansion, and anchors.
extends Node


func _sample_scan() -> Dictionary:
	return {
		"scan_count": 4,
		"file_count": 4,
		"files": [
			{
				"path": "res://a.gd",
				"type": "gdscript",
				"declared": [{"name": "tick", "params": "", "line": 1}],
				"connections": [{"signal_name": "tick", "target_method": "_on_tick", "line": 2, "file": "res://a.gd"}],
				"emits": [],
				"functions": [{"name": "_on_tick", "line": 3}]
			},
			{
				"path": "res://scenes/main.tscn",
				"type": "tscn",
				"declared": [],
				"connections": [{"signal_name": "tick", "target_method": "_on_tick", "line": 2, "file": "res://scenes/main.tscn", "source": "tscn"}],
				"emits": [],
				"functions": []
			},
			{
				"path": "res://scripts/b.gd",
				"type": "gdscript",
				"declared": [
					{"name": "p1", "params": "", "line": 1},
					{"name": "p2", "params": "", "line": 2}
				],
				"connections": [
					{"signal_name": "p1", "target_method": "_on_p1", "line": 4, "file": "res://scripts/b.gd"},
					{"signal_name": "p2", "target_method": "_on_p2", "line": 5, "file": "res://scripts/b.gd"}
				],
				"emits": [],
				"functions": []
			},
			{
				"path": "res://scripts/deep/c.gd",
				"type": "gdscript",
				"declared": [],
				"connections": [{"signal_name": "p2", "target_method": "_on_p2", "line": 6, "file": "res://scripts/deep/c.gd"}],
				"emits": [],
				"functions": []
			}
		]
	}


func _model() -> SignalVizModel:
	return SignalVizModel.from_scan(_sample_scan(), {})


func _row_for(rows: Array[Dictionary], path: String) -> Dictionary:
	for row: Dictionary in rows:
		if String(row.get("path", "")) == path:
			return row
	return {}


func test_root_row() -> Dictionary:
	var root: Dictionary = SignalVizTree.build(_model())
	if String(root.get("path", "")) != "res://":
		return {"ok": false, "message": "root path = %s" % String(root.get("path", ""))}
	if String(root.get("name", "")) != "res://":
		return {"ok": false, "message": "root name = %s" % String(root.get("name", ""))}
	if not bool(root.get("is_dir", false)):
		return {"ok": false, "message": "root must be a directory"}
	if bool(root.get("is_file", true)):
		return {"ok": false, "message": "root must not be a file"}
	var rows: Array[Dictionary] = SignalVizTree.flatten(root, SignalVizTree.default_expansion(root))
	if rows.is_empty() or String(rows[0].get("path", "")) != "res://" or int(rows[0].get("depth", -1)) != 0:
		return {"ok": false, "message": "root is not flattened row 0 at depth 0"}
	return {"ok": true, "message": "root row correct"}


func test_default_expansion_all_dirs() -> Dictionary:
	var root: Dictionary = SignalVizTree.build(_model())
	var expansion: Dictionary = SignalVizTree.default_expansion(root)
	var expected: PackedStringArray = PackedStringArray([
		"res://", "res://scenes", "res://scripts", "res://scripts/deep"
	])
	if expansion.size() != expected.size():
		return {"ok": false, "message": "expansion keys = %s" % [expansion.keys()]}
	for path: String in expected:
		if not expansion.has(path):
			return {"ok": false, "message": "missing expansion key %s" % path}
		if not bool(expansion[path]):
			return {"ok": false, "message": "expansion not true for %s" % path}
	return {"ok": true, "message": "all directories expanded by default"}


func test_flatten_includes_root_and_all_nodes() -> Dictionary:
	var root: Dictionary = SignalVizTree.build(_model())
	var rows: Array[Dictionary] = SignalVizTree.flatten(root, SignalVizTree.default_expansion(root))
	if rows.size() != 8:
		return {"ok": false, "message": "expected 8 rows, got %d" % rows.size()}
	if String(rows[0].get("path", "")) != "res://":
		return {"ok": false, "message": "row 0 is not the root"}
	return {"ok": true, "message": "flatten emitted every node including root"}


func test_deterministic_child_order() -> Dictionary:
	var root: Dictionary = SignalVizTree.build(_model())
	var rows: Array[Dictionary] = SignalVizTree.flatten(root, SignalVizTree.default_expansion(root))
	var actual: PackedStringArray = PackedStringArray()
	for row: Dictionary in rows:
		actual.append(String(row.get("name", "")))
	var expected: PackedStringArray = PackedStringArray([
		"res://", "scenes", "main.tscn", "scripts", "deep", "c.gd", "b.gd", "a.gd"
	])
	if actual != expected:
		return {"ok": false, "message": "order was %s" % actual}
	return {"ok": true, "message": "directory-first alphabetical order"}


func test_anchors_map_paths() -> Dictionary:
	var root: Dictionary = SignalVizTree.build(_model())
	var rows: Array[Dictionary] = SignalVizTree.flatten(root, SignalVizTree.default_expansion(root))
	var anchors: Dictionary = SignalVizTree.anchors(rows)
	for index: int in range(rows.size()):
		var path: String = String(rows[index].get("path", ""))
		if not anchors.has(path):
			return {"ok": false, "message": "anchor missing for %s" % path}
		if int(anchors[path]) != index:
			return {"ok": false, "message": "anchor for %s = %d" % [path, int(anchors[path])]}
	return {"ok": true, "message": "anchors map every row path"}


func test_counts_preserved_and_aggregated() -> Dictionary:
	var root: Dictionary = SignalVizTree.build(_model())
	var rows: Array[Dictionary] = SignalVizTree.flatten(root, SignalVizTree.default_expansion(root))
	var a: Dictionary = _row_for(rows, "res://a.gd")
	if int(a.get("signal_count", -1)) != 1 or int(a.get("connection_count", -1)) != 1:
		return {"ok": false, "message": "a.gd counts lost"}
	var b: Dictionary = _row_for(rows, "res://scripts/b.gd")
	if int(b.get("signal_count", -1)) != 2 or int(b.get("connection_count", -1)) != 2:
		return {"ok": false, "message": "b.gd counts lost"}
	var scripts: Dictionary = _row_for(rows, "res://scripts")
	if int(scripts.get("signal_count", -1)) != 2 or int(scripts.get("connection_count", -1)) != 3:
		return {"ok": false, "message": "scripts aggregate counts wrong"}
	var root_row: Dictionary = rows[0]
	if int(root_row.get("signal_count", -1)) != 3 or int(root_row.get("connection_count", -1)) != 5:
		return {"ok": false, "message": "root aggregate counts wrong"}
	return {"ok": true, "message": "counts preserved and aggregated"}


func test_collapsed_flatten_hides_children() -> Dictionary:
	var root: Dictionary = SignalVizTree.build(_model())
	var rows: Array[Dictionary] = SignalVizTree.flatten(root, {"res://": true})
	var paths: PackedStringArray = PackedStringArray()
	for row: Dictionary in rows:
		paths.append(String(row.get("path", "")))
	var expected: PackedStringArray = PackedStringArray([
		"res://", "res://scenes", "res://scripts", "res://a.gd"
	])
	if paths != expected:
		return {"ok": false, "message": "collapsed rows were %s" % paths}
	return {"ok": true, "message": "root-only expansion hides subdirectory children"}


func test_last_flags() -> Dictionary:
	var root: Dictionary = SignalVizTree.build(_model())
	var rows: Array[Dictionary] = SignalVizTree.flatten(root, SignalVizTree.default_expansion(root))
	var a: Dictionary = _row_for(rows, "res://a.gd")
	if not bool(a.get("last", false)):
		return {"ok": false, "message": "a.gd should be the last root child"}
	var scenes: Dictionary = _row_for(rows, "res://scenes")
	if bool(scenes.get("last", true)):
		return {"ok": false, "message": "scenes should not be last"}
	var main_scene: Dictionary = _row_for(rows, "res://scenes/main.tscn")
	if not bool(main_scene.get("last", false)):
		return {"ok": false, "message": "main.tscn should be the last scenes child"}
	return {"ok": true, "message": "last flags correct"}


func test_paths_preserved() -> Dictionary:
	var root: Dictionary = SignalVizTree.build(_model())
	var rows: Array[Dictionary] = SignalVizTree.flatten(root, SignalVizTree.default_expansion(root))
	for path: String in ["res://scenes/main.tscn", "res://scripts/deep/c.gd"]:
		var row: Dictionary = _row_for(rows, path)
		if row.is_empty():
			return {"ok": false, "message": "path not preserved: %s" % path}
		if String(row.get("file_type", "")) == "":
			return {"ok": false, "message": "file_type missing for %s" % path}
	return {"ok": true, "message": "file paths preserve res:// form"}