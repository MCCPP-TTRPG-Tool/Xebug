## Read-only system/plugin adapter. Duck-typed DreamEngine access.
class_name XebugDreamSystemAdapter
extends RefCounted

var _engine: Object = null
var _flags: XebugDreamFlagsAdapter = null
var _events: XebugDreamEventsAdapter = null
var _save: XebugDreamSaveAdapter = null
var _ecs: XebugDreamEcsAdapter = null
var _telemetry: XebugDreamTelemetryAdapter = null


func _init(p_engine: Object, p_flags: XebugDreamFlagsAdapter, p_events: XebugDreamEventsAdapter, p_save: XebugDreamSaveAdapter, p_ecs: XebugDreamEcsAdapter, p_telemetry: XebugDreamTelemetryAdapter) -> void:
	_engine = p_engine
	_flags = p_flags
	_events = p_events
	_save = p_save
	_ecs = p_ecs
	_telemetry = p_telemetry


func status() -> Dictionary:
	var version: String = "?"
	if _engine != null and _engine.has_method("version"):
		version = String(_engine.call("version"))
	var flags_size: int = int(_flags.snapshot().get("size", 0))
	var event_count: int = _events.names().size()
	var slot_count: int = _save.slots().size()
	var world_count: int = int(_ecs.status().get("world_count", 0))
	var plugin_count: int = plugins().size()
	return {
		"version": version,
		"flags": flags_size,
		"events": event_count,
		"slots": slot_count,
		"worlds": world_count,
		"plugins": plugin_count,
	}


func plugins() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _engine == null or not _engine.has_method("get_plugins"):
		return out
	var manifests: Variant = _engine.call("get_plugins")
	if not (manifests is Array):
		return out
	for manifest: Variant in manifests:
		if manifest == null:
			continue
		var id: String = ""
		if manifest.has_method("id_str"):
			id = String(manifest.call("id_str"))
		else:
			var raw_id: Variant = manifest.get("plugin_id")
			if raw_id != null:
				id = String(raw_id)
		var state: String = "registered"
		if _engine.has_method("plugin_state"):
			state = String(_engine.call("plugin_state", StringName(id)))
		out.append({
			"id": id,
			"version": String(manifest.get("version")),
			"provides": manifest.get("provides"),
			"requires": manifest.get("requires_capabilities"),
			"state": state,
		})
	return out


func doctor() -> Array[Dictionary]:
	var checks: Array[Dictionary] = []
	checks.append(_check("engine", _engine != null, "DreamEngine singleton resolved"))
	checks.append(_check("flags", _flags.available(), "World flag store"))
	checks.append(_check("event_bus", _events.available(), "Event bus"))
	checks.append(_check("save", _save.available(), "Save manager"))
	checks.append(_check("ecs", _ecs.available(), "ECS adapter"))
	checks.append(_check("telemetry", _telemetry.available(), "DreamTelemetry singleton"))
	return checks


func report() -> Dictionary:
	var data: Dictionary = status()
	data["plugins"] = plugins()
	data["worlds"] = _ecs.worlds()
	data["telemetry"] = _telemetry.status()
	return data


func _check(p_id: String, p_ok: bool, p_message: String) -> Dictionary:
	return {"id": p_id, "ok": p_ok, "message": p_message if p_ok else "unavailable"}
