## Tests for [SignalScanCache] single-scan snapshots, generation, and scope.
extends Node


class StubCache extends SignalScanCache:
	var scan_calls: int = 0
	var last_scope: String = ""
	var canned_scan: Dictionary = {}

	func _perform_scan(scope_path: String) -> Dictionary:
		scan_calls += 1
		last_scope = scope_path
		return canned_scan.duplicate(true)


func _canned_scan() -> Dictionary:
	return {
		"dir_path": "res://",
		"file_count": 2,
		"scan_count": 2,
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
				"path": "res://b.gd",
				"type": "gdscript",
				"declared": [{"name": "fired", "params": "", "line": 1}],
				"connections": [],
				"emits": [],
				"functions": []
			}
		],
		"errors": []
	}


func _new_cache() -> StubCache:
	var cache: StubCache = StubCache.new()
	cache.canned_scan = _canned_scan()
	return cache


func test_snapshot_keys_and_single_scan() -> Dictionary:
	var cache: StubCache = _new_cache()
	var snapshot: Dictionary = cache.get_snapshot()
	for key: String in ["scan", "report", "model", "generation", "stamp"]:
		if not snapshot.has(key):
			return {"ok": false, "message": "snapshot missing key %s" % key}
	if cache.scan_calls != 1:
		return {"ok": false, "message": "expected one scan, got %d" % cache.scan_calls}
	if not (snapshot["model"] is SignalVizModel):
		return {"ok": false, "message": "snapshot model has wrong type"}
	if not cache.is_valid():
		return {"ok": false, "message": "cache should be valid after snapshot"}
	return {"ok": true, "message": "snapshot built from one scan"}


func test_cached_snapshot_reuses_model() -> Dictionary:
	var cache: StubCache = _new_cache()
	var first: Dictionary = cache.get_snapshot()
	var second: Dictionary = cache.get_snapshot()
	if cache.scan_calls != 1:
		return {"ok": false, "message": "cached call rescanned: %d calls" % cache.scan_calls}
	if not is_same(first["model"], second["model"]):
		return {"ok": false, "message": "cached call rebuilt the model"}
	if int(first["generation"]) != int(second["generation"]):
		return {"ok": false, "message": "cached generation changed"}
	if String(first["stamp"]) != String(second["stamp"]):
		return {"ok": false, "message": "cached stamp changed"}
	return {"ok": true, "message": "cached snapshot reused"}


func test_force_refresh_increments_generation() -> Dictionary:
	var cache: StubCache = _new_cache()
	var first: Dictionary = cache.get_snapshot()
	var second: Dictionary = cache.get_snapshot(true)
	if cache.scan_calls != 2:
		return {"ok": false, "message": "force should rescan once: %d calls" % cache.scan_calls}
	if int(second["generation"]) != int(first["generation"]) + 1:
		return {"ok": false, "message": "generation %d -> %d" % [int(first["generation"]), int(second["generation"])]}
	if is_same(first["model"], second["model"]):
		return {"ok": false, "message": "force should rebuild the model"}
	if cache.generation() != int(second["generation"]):
		return {"ok": false, "message": "generation() disagrees with snapshot"}
	return {"ok": true, "message": "force refresh increments generation"}


func test_scope_switch_invalidates() -> Dictionary:
	var cache: StubCache = _new_cache()
	cache.get_snapshot()
	cache.set_scope("res://scripts")
	if cache.is_valid():
		return {"ok": false, "message": "scope switch did not invalidate"}
	if cache.scope() != "res://scripts":
		return {"ok": false, "message": "scope = %s" % cache.scope()}
	var snapshot: Dictionary = cache.get_snapshot()
	if cache.scan_calls != 2:
		return {"ok": false, "message": "scope change should rescan: %d calls" % cache.scan_calls}
	if cache.last_scope != "res://scripts":
		return {"ok": false, "message": "scanner scope = %s" % cache.last_scope}
	if not snapshot.has("model"):
		return {"ok": false, "message": "snapshot missing after scope change"}
	return {"ok": true, "message": "scope switch invalidates and rescans"}


func test_same_scope_keeps_cache() -> Dictionary:
	var cache: StubCache = _new_cache()
	cache.get_snapshot()
	cache.set_scope("res://")
	if not cache.is_valid():
		return {"ok": false, "message": "same scope should not invalidate"}
	cache.get_snapshot()
	if cache.scan_calls != 1:
		return {"ok": false, "message": "same scope rescanned: %d calls" % cache.scan_calls}
	return {"ok": true, "message": "same scope keeps cache"}


func test_invalidate_clears_without_resetting_generation() -> Dictionary:
	var cache: StubCache = _new_cache()
	var first: Dictionary = cache.get_snapshot()
	cache.invalidate()
	if cache.is_valid():
		return {"ok": false, "message": "invalidate left cache valid"}
	if cache.stamp() != "":
		return {"ok": false, "message": "invalidate left a stamp"}
	if cache.generation() != int(first["generation"]):
		return {"ok": false, "message": "invalidate reset generation"}
	var second: Dictionary = cache.get_snapshot()
	if cache.scan_calls != 2:
		return {"ok": false, "message": "post-invalidate scan count = %d" % cache.scan_calls}
	if int(second["generation"]) != int(first["generation"]) + 1:
		return {"ok": false, "message": "generation did not advance"}
	return {"ok": true, "message": "invalidate clears and rebuilds"}


func test_stamp_display_format() -> Dictionary:
	var cache: StubCache = _new_cache()
	cache.get_snapshot()
	var regex: RegEx = RegEx.create_from_string("^\\d+ files @ \\d+$")
	if regex.search(cache.stamp()) == null:
		return {"ok": false, "message": "stamp = %s" % cache.stamp()}
	if not cache.stamp().begins_with("2 files @"):
		return {"ok": false, "message": "stamp missing scan count: %s" % cache.stamp()}
	return {"ok": true, "message": "stamp format correct"}


func test_empty_scope_defaults_to_project() -> Dictionary:
	var cache: StubCache = _new_cache()
	cache.set_scope("res://scripts")
	cache.set_scope("")
	if cache.scope() != "res://":
		return {"ok": false, "message": "empty scope = %s" % cache.scope()}
	var fresh: StubCache = _new_cache()
	if fresh.scope() != "res://":
		return {"ok": false, "message": "default scope = %s" % fresh.scope()}
	return {"ok": true, "message": "empty scope resets to res://"}


func test_report_and_model_share_scan() -> Dictionary:
	var cache: StubCache = _new_cache()
	var snapshot: Dictionary = cache.get_snapshot()
	var model: SignalVizModel = snapshot["model"] as SignalVizModel
	if model.file_paths().size() != 2:
		return {"ok": false, "message": "model files = %d" % model.file_paths().size()}
	var report: Dictionary = snapshot["report"] as Dictionary
	if (report.get("healthy", []) as Array).is_empty():
		return {"ok": false, "message": "report not derived from the scan"}
	if String(model.find_signal("tick").get("state", "")) != "healthy":
		return {"ok": false, "message": "model signal state wrong"}
	if String(model.find_signal("fired").get("state", "")) != "orphaned":
		return {"ok": false, "message": "model orphan state wrong"}
	return {"ok": true, "message": "report and model derive from one scan"}