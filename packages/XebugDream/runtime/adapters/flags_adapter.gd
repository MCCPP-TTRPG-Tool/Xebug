## Read-only DreamWorldFlag adapter. All access is duck-typed.
class_name XebugDreamFlagsAdapter
extends RefCounted

var _flags: Object = null
var _watched: PackedStringArray = PackedStringArray()


func _init(p_flags: Object) -> void:
	_flags = p_flags


func available() -> bool:
	return _flags != null


func list(p_prefix: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _flags == null:
		return out
	var keys: Variant = _flags.call("keys", p_prefix)
	for key: Variant in keys:
		out.append(get_value(String(key)))
	return out


func get_value(p_key: String) -> Dictionary:
	if _flags == null:
		return {"key": p_key, "exists": false, "preview": "<no store>", "type": "Nil"}
	var exists: bool = bool(_flags.call("has_key", p_key))
	var value: Variant = _flags.call("get_value", p_key) if exists else null
	return {
		"key": p_key,
		"exists": exists,
		"type": type_string(typeof(value)),
		"preview": _preview(value),
		"value": _json_safe(value),
	}


func snapshot() -> Dictionary:
	if _flags == null:
		return {"size": 0, "values": {}}
	var data: Variant = _flags.call("serialize")
	if data is Dictionary:
		var values: Variant = (data as Dictionary).get("values", {})
		var size: int = 0 if not (values is Dictionary) else (values as Dictionary).size()
		return {"size": size, "data": data}
	return {"size": 0, "values": {}}


func watch(p_key: String, p_callable: Callable) -> bool:
	if _flags == null:
		return false
	if not _watched.has(p_key):
		_watched.append(p_key)
	if not _flags.is_connected("changed", p_callable):
		_flags.connect("changed", p_callable)
	return true


func unwatch(p_token: String, p_callable: Callable) -> int:
	var removed: int = 0
	if p_token == "*":
		removed = _watched.size()
		_watched.clear()
	else:
		for i: int in range(_watched.size() - 1, -1, -1):
			if _watched[i] == p_token:
				_watched.remove_at(i)
				removed += 1
	if _watched.is_empty() and _flags != null and _flags.is_connected("changed", p_callable):
		_flags.disconnect("changed", p_callable)
	return removed


func watching() -> PackedStringArray:
	return _watched


func is_watching(p_key: String) -> bool:
	return _watched.has(p_key)


func _preview(p_value: Variant) -> String:
	if p_value == null:
		return "<null>"
	var text: String = str(p_value)
	if text.length() > 160:
		text = text.substr(0, 160) + "..."
	return text


func _json_safe(p_value: Variant) -> Variant:
	match typeof(p_value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return p_value
		TYPE_STRING_NAME:
			return String(p_value)
		_:
			return str(p_value)
