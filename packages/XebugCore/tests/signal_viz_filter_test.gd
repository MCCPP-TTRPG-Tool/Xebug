## Tests for [SignalVizFilter] queries, category toggles, and serialization.
extends Node


func _healthy_entry() -> Dictionary:
	return {
		"name": "tick",
		"state": "healthy",
		"builtin": false,
		"declarations": [{"file": "res://a.gd", "line": 1, "params": ""}],
		"connections": [{"file": "res://a.gd", "line": 2, "target_method": "_on_tick"}],
		"emits": [],
		"broken": []
	}


func _emit_entry() -> Dictionary:
	return {
		"name": "fired",
		"state": "healthy",
		"builtin": false,
		"declarations": [{"file": "res://a.gd", "line": 3, "params": ""}],
		"connections": [],
		"emits": [{"file": "res://a.gd", "line": 4, "is_emit_signal": false}],
		"broken": []
	}


func test_defaults() -> Dictionary:
	var filter: SignalVizFilter = SignalVizFilter.new()
	if filter.signal_query != "" or filter.file_query != "":
		return {"ok": false, "message": "queries should default empty"}
	if not (filter.show_declared and filter.show_connected and filter.show_emitted):
		return {"ok": false, "message": "edge categories should default on"}
	if not (filter.show_broken and filter.show_orphaned and filter.show_builtins and filter.show_healthy):
		return {"ok": false, "message": "state categories should default on"}
	if filter.has_query():
		return {"ok": false, "message": "has_query should be false"}
	return {"ok": true, "message": "defaults correct"}


func test_query_spotlight() -> Dictionary:
	var filter: SignalVizFilter = SignalVizFilter.new()
	filter.signal_query = "Tick"
	if not filter.matches_query("my_tick_signal"):
		return {"ok": false, "message": "case-insensitive signal match failed"}
	if filter.matches_query("other_signal"):
		return {"ok": false, "message": "non-matching text should not match"}
	if not filter.allows_signal("other_signal", _healthy_entry()):
		return {"ok": false, "message": "query must not hide signals"}
	if not filter.has_query():
		return {"ok": false, "message": "has_query should be true"}
	return {"ok": true, "message": "signal query is a spotlight"}


func test_file_query() -> Dictionary:
	var filter: SignalVizFilter = SignalVizFilter.new()
	filter.file_query = "SCRIPTS"
	if not filter.matches_query("res://scripts/player.gd"):
		return {"ok": false, "message": "file query should be case-insensitive"}
	if filter.matches_query("res://scenes/main.tscn"):
		return {"ok": false, "message": "file query matched the wrong path"}
	filter.file_query = "   "
	if filter.has_query():
		return {"ok": false, "message": "whitespace query should be empty"}
	return {"ok": true, "message": "file query is a spotlight"}


func test_category_toggles_signal() -> Dictionary:
	var filter: SignalVizFilter = SignalVizFilter.new()
	filter.show_connected = false
	if filter.allows_signal("tick", _healthy_entry()):
		return {"ok": false, "message": "connection-only healthy signal should hide"}
	if not filter.allows_signal("fired", _emit_entry()):
		return {"ok": false, "message": "emit-backed signal should still show"}
	filter.show_emitted = false
	if filter.allows_signal("fired", _emit_entry()):
		return {"ok": false, "message": "emit-only signal should hide when emitted is off"}
	return {"ok": true, "message": "category toggles hard-filter signals"}


func test_broken_and_orphaned_toggles() -> Dictionary:
	var filter: SignalVizFilter = SignalVizFilter.new()
	var broken: Dictionary = _healthy_entry()
	broken["state"] = "broken"
	var orphaned: Dictionary = _healthy_entry()
	orphaned["state"] = "orphaned"
	filter.show_broken = false
	if filter.allows_signal("tick", broken):
		return {"ok": false, "message": "broken signal should hide"}
	filter.show_orphaned = false
	if filter.allows_signal("tick", orphaned):
		return {"ok": false, "message": "orphaned signal should hide"}
	return {"ok": true, "message": "broken and orphaned toggles work"}


func test_builtins_toggle() -> Dictionary:
	var filter: SignalVizFilter = SignalVizFilter.new()
	var builtin: Dictionary = _healthy_entry()
	builtin["builtin"] = true
	filter.show_builtins = false
	if filter.allows_signal("pressed", builtin):
		return {"ok": false, "message": "builtin signal should hide"}
	if not filter.allows_signal("tick", _healthy_entry()):
		return {"ok": false, "message": "project signal should remain"}
	filter.show_builtins = true
	if not filter.allows_signal("pressed", builtin):
		return {"ok": false, "message": "builtin should show when enabled"}
	return {"ok": true, "message": "builtins toggle works"}


func test_show_healthy_toggle() -> Dictionary:
	var filter: SignalVizFilter = SignalVizFilter.new()
	filter.show_healthy = false
	if filter.allows_signal("tick", _healthy_entry()):
		return {"ok": false, "message": "healthy signal should hide"}
	return {"ok": true, "message": "show_healthy works"}


func test_serialization_round_trip() -> Dictionary:
	var filter: SignalVizFilter = SignalVizFilter.new()
	filter.signal_query = "tick"
	filter.file_query = "scripts"
	filter.show_declared = false
	filter.show_connected = true
	filter.show_emitted = false
	filter.show_broken = false
	filter.show_orphaned = true
	filter.show_builtins = false
	filter.show_healthy = false
	var restored: SignalVizFilter = SignalVizFilter.from_dict(filter.to_dict())
	if restored.signal_query != "tick" or restored.file_query != "scripts":
		return {"ok": false, "message": "queries did not round-trip"}
	if restored.show_declared or not restored.show_connected or restored.show_emitted:
		return {"ok": false, "message": "edge toggles did not round-trip"}
	if restored.show_broken or not restored.show_orphaned:
		return {"ok": false, "message": "state toggles did not round-trip"}
	if restored.show_builtins or restored.show_healthy:
		return {"ok": false, "message": "remaining toggles did not round-trip"}
	return {"ok": true, "message": "to_dict/from_dict round-trip"}


func test_from_dict_tolerates_missing_keys() -> Dictionary:
	var restored: SignalVizFilter = SignalVizFilter.from_dict({"show_broken": false})
	if restored.show_broken:
		return {"ok": false, "message": "provided key not applied"}
	if restored.signal_query != "" or restored.file_query != "":
		return {"ok": false, "message": "missing queries should default empty"}
	if not (restored.show_declared and restored.show_connected and restored.show_emitted):
		return {"ok": false, "message": "missing edge toggles should default true"}
	if not (restored.show_orphaned and restored.show_builtins and restored.show_healthy):
		return {"ok": false, "message": "missing state toggles should default true"}
	return {"ok": true, "message": "missing keys tolerated"}


func test_allows_file() -> Dictionary:
	var filter: SignalVizFilter = SignalVizFilter.new()
	if not filter.allows_file("res://scripts", {"is_dir": true}):
		return {"ok": false, "message": "directories should always show"}
	if not filter.allows_file("res://empty.gd", {"is_dir": false, "signal_count": 0, "connection_count": 0}):
		return {"ok": false, "message": "signal-free files should show"}
	filter.signal_query = "nothing"
	if not filter.allows_file("res://a.gd", {"is_dir": false, "signal_count": 2, "connection_count": 1}):
		return {"ok": false, "message": "query must not hide files"}
	filter.show_declared = false
	filter.show_connected = false
	filter.show_emitted = false
	filter.show_broken = false
	filter.show_orphaned = false
	if filter.allows_file("res://a.gd", {"is_dir": false, "signal_count": 2, "connection_count": 1}):
		return {"ok": false, "message": "file should hide when every category is off"}
	return {"ok": true, "message": "file filtering correct"}


func test_allows_edge() -> Dictionary:
	var filter: SignalVizFilter = SignalVizFilter.new()
	var declared: Dictionary = {"kind": "declared", "signal_name": "tick"}
	var connected: Dictionary = {"kind": "connected", "signal_name": "tick"}
	filter.show_declared = false
	if filter.allows_edge(declared):
		return {"ok": false, "message": "declared edge should hide"}
	if not filter.allows_edge(connected):
		return {"ok": false, "message": "connected edge should show"}
	filter.show_builtins = false
	if filter.allows_edge({"kind": "connected", "builtin": true}):
		return {"ok": false, "message": "builtin edge should hide"}
	filter.show_healthy = false
	if filter.allows_edge({"kind": "connected", "state": "healthy"}):
		return {"ok": false, "message": "healthy edge should hide"}
	return {"ok": true, "message": "edge filtering correct"}