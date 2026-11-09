## Read-only DreamSaveManager/DreamSaveLog adapter. Duck-typed.
class_name XebugDreamSaveAdapter
extends RefCounted

const SAVE_REPLAY_SCRIPT: String = "res://addons/dream_engine/save/dream_save_replay.gd"

var _manager: Object = null
var _registry: Object = null


func _init(p_engine: Object) -> void:
	if p_engine != null:
		_manager = p_engine.get("save_manager")
		_registry = p_engine.get("save_registry")


func available() -> bool:
	return _manager != null


func status() -> Dictionary:
	if _manager == null:
		return {"available": false, "namespaces": 0, "slots": 0, "has_log": false, "has_delta_log": false}
	var namespaces: int = 0
	if _registry != null:
		var names: Variant = _registry.call("namespaces")
		if names is Array:
			namespaces = (names as Array).size()
	var slots: int = 0
	var listed: Variant = _manager.call("list_slots")
	if listed is Array:
		slots = (listed as Array).size()
	var log: Object = _manager.get("log")
	var delta_log: Object = _manager.get("delta_log")
	var save_dir: String = "user://saves"
	var configured: Variant = _manager.get("save_dir")
	if configured != null:
		save_dir = String(configured)
	return {
		"available": true,
		"namespaces": namespaces,
		"slots": slots,
		"has_log": log != null,
		"has_delta_log": delta_log != null,
		"save_dir": save_dir,
	}


func slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _manager == null:
		return out
	var listed: Variant = _manager.call("list_slots")
	if listed is Array:
		for entry: Variant in listed:
			if entry is Dictionary:
				out.append(entry as Dictionary)
	return out


func inspect(p_slot: String) -> Dictionary:
	var envelope: Variant = _load_envelope(p_slot)
	if not (envelope is Dictionary):
		return {"ok": false, "message": "Could not read slot '%s'." % p_slot}
	var data: Dictionary = envelope as Dictionary
	var blocks: Variant = data.get("blocks", {})
	var block_count: int = 0 if not (blocks is Dictionary) else (blocks as Dictionary).size()
	var log: Variant = data.get("log", {})
	var log_steps: int = 0
	if log is Dictionary:
		var deltas: Variant = (log as Dictionary).get("deltas", [])
		if deltas is Array:
			log_steps = (deltas as Array).size()
	return {
		"ok": true,
		"message": "Read slot '%s'." % p_slot,
		"blocks": block_count,
		"header": data.get("header", {}),
		"engine_version": data.get("engine_version", ""),
		"game_id": data.get("game_id", ""),
		"log_steps": log_steps,
		"schema_version": data.get("schema_version", 0),
	}


func timeline() -> Dictionary:
	var log: Object = _manager.get("log") if _manager != null else null
	if log == null:
		return {"available": false, "steps": 0}
	var steps: int = int(log.call("steps"))
	var head: int = int(log.call("head_seq"))
	var snapshots: Variant = log.call("snapshots")
	var deltas: Variant = log.call("deltas")
	var snapshot_count: int = 0 if not (snapshots is Array) else (snapshots as Array).size()
	var delta_count: int = 0 if not (deltas is Array) else (deltas as Array).size()
	return {
		"available": true,
		"steps": steps,
		"head_seq": head,
		"snapshots": snapshot_count,
		"deltas": delta_count,
	}


func values_at(p_step: int) -> Dictionary:
	var log: Object = _manager.get("log") if _manager != null else null
	if log == null:
		return {"available": false, "count": 0}
	var values: Variant = log.call("values_at", p_step)
	var count: int = 0
	if values is Dictionary:
		var inner: Variant = (values as Dictionary).get("values", {})
		if inner is Dictionary:
			count = (inner as Dictionary).size()
	return {"available": true, "count": count, "values": values}


func verify(p_slot: String) -> Dictionary:
	var envelope: Variant = _load_envelope(p_slot)
	if not (envelope is Dictionary):
		return {"ok": false, "message": "Could not read slot '%s'." % p_slot}
	if not ResourceLoader.exists(SAVE_REPLAY_SCRIPT):
		return {"ok": false, "message": "Save replay script not found."}
	var script: GDScript = load(SAVE_REPLAY_SCRIPT) as GDScript
	if script == null:
		return {"ok": false, "message": "Could not load save replay script."}
	var result: Variant = script.call("verify", envelope)
	if result is Dictionary:
		return result as Dictionary
	return {"ok": false, "message": "Verify returned an unexpected result."}


func replay(p_slot: String) -> Dictionary:
	var envelope: Variant = _load_envelope(p_slot)
	if not (envelope is Dictionary):
		return {"ok": false, "message": "Could not read slot '%s'." % p_slot}
	if not ResourceLoader.exists(SAVE_REPLAY_SCRIPT):
		return {"ok": false, "message": "Save replay script not found."}
	var script: GDScript = load(SAVE_REPLAY_SCRIPT) as GDScript
	if script == null:
		return {"ok": false, "message": "Could not load save replay script."}
	var deterministic: Variant = script.call("deterministic", envelope)
	var plan: Variant = script.call("generation_plan", envelope)
	return {
		"ok": true,
		"message": "deterministic=%s" % str(deterministic),
		"deterministic": bool(deterministic),
		"generation_plan": plan,
	}


func _load_envelope(p_slot: String) -> Variant:
	if _manager == null or p_slot.is_empty():
		return null
	var path: String = String(_manager.call("slot_path", p_slot))
	if not FileAccess.file_exists(path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var text: String = String(_manager.call("_decode_slot", bytes))
	return JSON.parse_string(text)
