## Native debug probe adapter (DreamDebugServer); capability-probed.
class_name XebugDreamProbeAdapter
extends RefCounted

var _server: Object = null


func _init() -> void:
	if ClassDB.class_exists("DreamDebugServer"):
		_server = ClassDB.instantiate("DreamDebugServer")


func available() -> bool:
	return _server != null


func object_counts() -> Dictionary:
	if _server == null:
		return {"available": false}
	var data: Dictionary = _server.call("get_object_counts")
	data["available"] = true
	return data


func memory() -> Dictionary:
	if _server == null:
		return {"available": false}
	var data: Dictionary = _server.call("get_memory")
	data["available"] = true
	return data


func objects(p_class_filter: String = "", p_offset: int = 0, p_limit: int = 100) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _server == null:
		return out
	var listed: Variant = _server.call("list_objects", p_class_filter, p_offset, p_limit)
	if listed is Array:
		for entry: Variant in listed:
			if entry is Dictionary:
				out.append(entry as Dictionary)
	return out


func object_info(p_id: int) -> Dictionary:
	if _server == null:
		return {}
	return _server.call("get_object_info", p_id)
