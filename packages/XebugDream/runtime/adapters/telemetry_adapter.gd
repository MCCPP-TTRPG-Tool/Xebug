## Read-only DreamTelemetry adapter. Peeks the buffer without draining it.
class_name XebugDreamTelemetryAdapter
extends RefCounted

const MAX_SAMPLES: int = 200

var _telemetry: Object = null


func _init(_p_engine: Object) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var autoload: Node = tree.root.get_node_or_null("AutoloadManager")
	if autoload != null and autoload.has_method("get_singleton"):
		_telemetry = autoload.call("get_singleton", "DreamTelemetry")


func available() -> bool:
	return _telemetry != null


func status() -> Dictionary:
	var samples: int = 0
	var overflow: int = 0
	if _telemetry != null:
		samples = int(_telemetry.call("get_sample_count"))
		overflow = int(_telemetry.call("get_overflow_count"))
	return {
		"available": _telemetry != null,
		"samples": samples,
		"overflow": overflow,
		"collector_present": ClassDB.class_exists("TelemetryCollector"),
	}


func snapshot() -> Dictionary:
	if _telemetry == null:
		return {"available": false, "count": 0, "samples": []}
	var buffer: Variant = _telemetry.get("_samples")
	var out: Array[Dictionary] = []
	if buffer is Array:
		var samples: Array = buffer as Array
		var start: int = maxi(0, samples.size() - MAX_SAMPLES)
		for i: int in range(start, samples.size()):
			var entry: Variant = samples[i]
			if entry is Dictionary:
				out.append(entry as Dictionary)
	return {
		"available": true,
		"count": out.size(),
		"truncated": buffer is Array and (buffer as Array).size() > MAX_SAMPLES,
		"samples": out,
	}


func report() -> Dictionary:
	var status_data: Dictionary = status()
	var sample_data: Dictionary = snapshot()
	return {
		"message": "samples=%d overflow=%d" % [
			int(status_data.get("samples", 0)), int(status_data.get("overflow", 0))],
		"status": status_data,
		"samples": sample_data.get("samples", []),
	}
