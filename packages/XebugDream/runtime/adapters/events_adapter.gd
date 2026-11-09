## Read-only DreamEventBus adapter. Duck-typed; no DreamEngine types.
class_name XebugDreamEventsAdapter
extends RefCounted

var _bus: Object = null


func _init(p_engine: Object) -> void:
	if p_engine != null:
		_bus = p_engine.get("event_bus")


func available() -> bool:
	return _bus != null


func names() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _bus == null:
		return out
	var subs: Variant = _bus.get("_subs")
	var names: Variant = _bus.call("names")
	for name: Variant in names:
		var count: int = 0
		if subs is Dictionary:
			var list: Variant = (subs as Dictionary).get(name, [])
			if list is Array:
				count = (list as Array).size()
		out.append({"name": String(name), "subscribers": count})
	return out


func subscribers(p_name: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _bus == null:
		return out
	var subs: Variant = _bus.get("_subs")
	if not (subs is Dictionary):
		return out
	var list: Variant = (subs as Dictionary).get(p_name, [])
	if not (list is Array):
		return out
	for entry: Variant in list:
		if not (entry is Dictionary):
			continue
		var handler: Callable = (entry as Dictionary).get("handler", Callable())
		out.append({
			"priority": int((entry as Dictionary).get("priority", 0)),
			"order": int((entry as Dictionary).get("order", 0)),
			"method": handler.get_method() if handler.is_valid() else "?",
			"object_id": handler.get_object_id() if handler.is_valid() else 0,
		})
	return out
