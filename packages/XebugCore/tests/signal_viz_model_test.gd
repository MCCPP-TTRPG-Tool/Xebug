## Tests for [SignalVizModel] normalization, states, dedup, and lookups.
extends Node


func _sample_scan() -> Dictionary:
	return {
		"scan_count": 2,
		"file_count": 2,
		"files": [
			{
				"path": "res://a.gd",
				"type": "gdscript",
				"declared": [
					{"name": "tick", "params": "", "line": 1},
					{"name": "unused_signal", "params": "", "line": 2},
					{"name": "hit", "params": "target", "line": 3},
					{"name": "summed", "params": "", "line": 4}
				],
				"connections": [
					{"signal_name": "tick", "target_method": "_on_tick", "line": 10, "file": "res://a.gd"},
					{"signal_name": "hit", "target_method": "missing_method", "line": 11, "file": "res://a.gd"},
					{"signal_name": "hit", "target_method": "missing_method", "line": 11, "file": "res://a.gd"}
				],
				"emits": [
					{"signal_name": "tick", "line": 20, "is_emit_signal": false}
				],
				"functions": [
					{"name": "_on_tick", "line": 30},
					{"name": "_process", "line": 31}
				]
			},
			{
				"path": "res://b.gd",
				"type": "gdscript",
				"declared": [],
				"connections": [
					{"signal_name": "pressed", "target_method": "_on_pressed", "line": 5, "file": "res://b.gd"}
				],
				"emits": [
					{"signal_name": "tick", "line": 6, "is_emit_signal": true}
				],
				"functions": [
					{"name": "_on_pressed", "line": 9}
				]
			}
		]
	}


func _sample_report() -> Dictionary:
	return {
		"healthy": [{
			"signal_name": "tick",
			"declared_in": [{"file": "res://a.gd", "line": 1, "params": ""}],
			"connection_count": 1,
			"emit_count": 2
		}],
		"orphaned": [{
			"signal_name": "unused_signal",
			"declared_in": [{"file": "res://a.gd", "line": 2, "params": ""}],
			"reason": "Declared but never connected or emitted."
		}],
		"broken": [
			{
				"signal_name": "hit",
				"file": "res://a.gd",
				"line": 11,
				"target_method": "missing_method",
				"reason": "Method missing."
			},
			{
				"signal_name": "hit",
				"declared_in": [{"file": "res://a.gd", "line": 3, "params": "target"}],
				"broken_connections": true
			},
			{
				"signal_name": "summed",
				"declared_in": [{"file": "res://a.gd", "line": 4, "params": ""}],
				"broken_connections": true
			}
		],
		"summary": {}
	}


func _build_model() -> SignalVizModel:
	return SignalVizModel.from_scan(_sample_scan(), _sample_report())


func test_files_normalized() -> Dictionary:
	var model: SignalVizModel = _build_model()
	var files: Array[Dictionary] = model.files()
	if files.size() != 2:
		return {"ok": false, "message": "expected 2 files, got %d" % files.size()}
	var first: Dictionary = files[0]
	if String(first.get("path", "")) != "res://a.gd":
		return {"ok": false, "message": "files not sorted by path"}
	if int(first.get("signal_count", 0)) != 4:
		return {"ok": false, "message": "signal_count = %d" % int(first.get("signal_count", 0))}
	if int(first.get("connection_count", 0)) != 3:
		return {"ok": false, "message": "connection_count = %d" % int(first.get("connection_count", 0))}
	if int(first.get("emit_count", 0)) != 1:
		return {"ok": false, "message": "emit_count = %d" % int(first.get("emit_count", 0))}
	var declared: Dictionary = (first.get("declared", []) as Array)[0]
	if String(declared.get("signal_name", "")) != "tick":
		return {"ok": false, "message": "declared entry lost signal_name key"}
	return {"ok": true, "message": "file shapes normalized"}


func test_signals_normalized_states() -> Dictionary:
	var model: SignalVizModel = _build_model()
	if String(model.find_signal("tick").get("state", "")) != "healthy":
		return {"ok": false, "message": "tick should be healthy"}
	if String(model.find_signal("unused_signal").get("state", "")) != "orphaned":
		return {"ok": false, "message": "unused_signal should be orphaned"}
	if String(model.find_signal("hit").get("state", "")) != "broken":
		return {"ok": false, "message": "hit should be broken"}
	if String(model.find_signal("summed").get("state", "")) != "broken":
		return {"ok": false, "message": "summed should be broken from its marker"}
	return {"ok": true, "message": "signal states normalized"}


func test_broken_shapes_normalized() -> Dictionary:
	var model: SignalVizModel = _build_model()
	var hit: Dictionary = model.find_signal("hit")
	var hit_broken: Array = hit.get("broken", [])
	if hit_broken.size() != 1:
		return {"ok": false, "message": "hit broken entries = %d" % hit_broken.size()}
	var summed: Dictionary = model.find_signal("summed")
	var summed_broken: Array = summed.get("broken", [])
	if summed_broken.size() != 1:
		return {"ok": false, "message": "marker did not synthesize a broken entry"}
	var entry: Dictionary = summed_broken[0]
	if String(entry.get("file", "")) != "res://a.gd":
		return {"ok": false, "message": "synthetic broken file = %s" % String(entry.get("file", ""))}
	if int(entry.get("line", 0)) != 4:
		return {"ok": false, "message": "synthetic broken line = %d" % int(entry.get("line", 0))}
	return {"ok": true, "message": "broken shapes normalized"}


func test_builtin_and_confidence() -> Dictionary:
	var model: SignalVizModel = _build_model()
	var pressed: Dictionary = model.find_signal("pressed")
	if not bool(pressed.get("builtin", false)):
		return {"ok": false, "message": "pressed should be builtin"}
	if String(pressed.get("confidence", "")) != "low":
		return {"ok": false, "message": "builtin confidence should be low"}
	var tick: Dictionary = model.find_signal("tick")
	if bool(tick.get("builtin", true)):
		return {"ok": false, "message": "project-declared tick must not be builtin"}
	if String(tick.get("confidence", "")) != "high":
		return {"ok": false, "message": "declared confidence should be high"}
	return {"ok": true, "message": "builtin and confidence correct"}


func test_edges_deduplicated() -> Dictionary:
	var model: SignalVizModel = _build_model()
	var seen: Dictionary = {}
	var connected_hit: int = 0
	for edge: Dictionary in model.edges():
		var key: String = "%s|%s|%s|%d|%s" % [
			String(edge.get("kind", "")),
			String(edge.get("signal_name", "")),
			String(edge.get("file", "")),
			int(edge.get("line", 0)),
			String(edge.get("target_method", ""))
		]
		if seen.has(key):
			return {"ok": false, "message": "duplicate edge: %s" % key}
		seen[key] = true
		if String(edge.get("kind", "")) == "connected" and String(edge.get("signal_name", "")) == "hit":
			connected_hit += 1
	if connected_hit != 1:
		return {"ok": false, "message": "connected hit edges = %d" % connected_hit}
	if model.edges().size() != 11:
		return {"ok": false, "message": "expected 11 edges, got %d" % model.edges().size()}
	return {"ok": true, "message": "edges deduplicated"}


func test_input_not_mutated() -> Dictionary:
	var scan: Dictionary = _sample_scan()
	var report: Dictionary = _sample_report()
	var scan_before: Dictionary = scan.duplicate(true)
	var report_before: Dictionary = report.duplicate(true)
	var model: SignalVizModel = SignalVizModel.from_scan(scan, report)
	if model.signals().is_empty():
		return {"ok": false, "message": "model unexpectedly empty"}
	if scan != scan_before:
		return {"ok": false, "message": "scan input was mutated"}
	if report != report_before:
		return {"ok": false, "message": "report input was mutated"}
	return {"ok": true, "message": "inputs untouched"}


func test_generation_increments() -> Dictionary:
	var first: SignalVizModel = _build_model()
	var second: SignalVizModel = _build_model()
	if second.generation() != first.generation() + 1:
		return {"ok": false, "message": "generation %d -> %d" % [first.generation(), second.generation()]}
	return {"ok": true, "message": "generation is monotonic"}


func test_lookups() -> Dictionary:
	var model: SignalVizModel = _build_model()
	if String(model.find_file("res://a.gd").get("path", "")) != "res://a.gd":
		return {"ok": false, "message": "find_file missed a.gd"}
	if not model.find_file("res://missing.gd").is_empty():
		return {"ok": false, "message": "find_file should return empty for a miss"}
	if String(model.find_signal("hit").get("name", "")) != "hit":
		return {"ok": false, "message": "find_signal missed hit"}
	if not model.find_signal("missing_signal").is_empty():
		return {"ok": false, "message": "find_signal should return empty for a miss"}
	return {"ok": true, "message": "lookups resolve"}


func test_signal_and_file_name_arrays() -> Dictionary:
	var model: SignalVizModel = _build_model()
	var names: PackedStringArray = model.signal_names()
	if names.size() != 5:
		return {"ok": false, "message": "signal_names size = %d" % names.size()}
	if names[0] != "hit":
		return {"ok": false, "message": "signal names not sorted: %s" % names}
	var paths: PackedStringArray = model.file_paths()
	if paths.size() != 2 or paths[0] != "res://a.gd":
		return {"ok": false, "message": "file paths wrong: %s" % paths}
	return {"ok": true, "message": "name arrays correct"}


func test_summary_counts() -> Dictionary:
	var summary: Dictionary = _build_model().summary()
	if int(summary.get("files", 0)) != 2:
		return {"ok": false, "message": "summary files = %d" % int(summary.get("files", 0))}
	if int(summary.get("signals", 0)) != 5:
		return {"ok": false, "message": "summary signals = %d" % int(summary.get("signals", 0))}
	if int(summary.get("healthy", 0)) != 2:
		return {"ok": false, "message": "summary healthy = %d" % int(summary.get("healthy", 0))}
	if int(summary.get("orphaned", 0)) != 1:
		return {"ok": false, "message": "summary orphaned = %d" % int(summary.get("orphaned", 0))}
	if int(summary.get("broken", 0)) != 2:
		return {"ok": false, "message": "summary broken = %d" % int(summary.get("broken", 0))}
	if int(summary.get("builtins", 0)) != 1:
		return {"ok": false, "message": "summary builtins = %d" % int(summary.get("builtins", 0))}
	if int(summary.get("edges", 0)) != 11:
		return {"ok": false, "message": "summary edges = %d" % int(summary.get("edges", 0))}
	return {"ok": true, "message": "summary counts correct"}