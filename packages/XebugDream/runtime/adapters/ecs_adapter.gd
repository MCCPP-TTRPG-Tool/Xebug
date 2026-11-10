## Read-only DreamEntityWorld adapter. Worlds are registered explicitly because
## the engine does not own a global world registry. Duck-typed.
class_name XebugDreamEcsAdapter
extends RefCounted

var _engine: Object = null
var _worlds: Dictionary = {}
var _watch_specs: Array[Dictionary] = []
var _watch_hits: Array[Dictionary] = []
var _next_watch_id: int = 1


func _init(p_engine: Object) -> void:
	_engine = p_engine


func available() -> bool:
	return _engine != null


func register_world(p_name: String, p_world: Object) -> void:
	if p_world != null:
		_worlds[p_name] = p_world


## Installs a component/field observer on a world. Returns the watch id, or -1.
func watch(p_world: String, p_component: String, p_field: String = "") -> int:
	var world: Object = _worlds.get(p_world, null)
	if world == null:
		return -1
	world.call("set_debug_observer", Callable(self, "_on_ecs_change").bind(p_world))
	var watch_id: int = _next_watch_id
	_next_watch_id += 1
	_watch_specs.append({
		"id": watch_id,
		"world": p_world,
		"component": p_component,
		"field": p_field,
		"hits": 0,
	})
	return watch_id


## Removes one watch by id, or all watches when p_token is "*".
func unwatch(p_token: String) -> int:
	var removed: int = 0
	for i: int in range(_watch_specs.size() - 1, -1, -1):
		var spec: Dictionary = _watch_specs[i]
		if p_token == "*" or str(spec.get("id", -1)) == p_token:
			_watch_specs.remove_at(i)
			removed += 1
	return removed


## Lists active ECS watches with hit counts.
func watching() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spec: Dictionary in _watch_specs:
		out.append(spec.duplicate())
	return out


## Returns recent watch hits.
func changes(p_limit: int = 100) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var start: int = 0
	if p_limit > 0 and _watch_hits.size() > p_limit:
		start = _watch_hits.size() - p_limit
	for i: int in range(start, _watch_hits.size()):
		out.append(_watch_hits[i])
	return out


## Clears watchers and observers.
func clear_watches() -> void:
	_watch_specs.clear()
	_watch_hits.clear()
	for name: String in _worlds:
		var world: Object = _worlds[name]
		if world != null:
			world.call("clear_debug_observer")


func _on_ecs_change(p_change: Dictionary, p_world: String) -> void:
	var kind: String = String(p_change.get("kind", ""))
	if kind == "tick":
		return
	var component: String = String(p_change.get("component", ""))
	var data: Dictionary = p_change.get("data", {}) if p_change.get("data") is Dictionary else {}
	var field: String = String(data.get("field", ""))
	for spec: Dictionary in _watch_specs:
		if String(spec.get("world", "")) != p_world:
			continue
		if String(spec.get("component", "")) != component:
			continue
		var wanted_field: String = String(spec.get("field", ""))
		if not wanted_field.is_empty() and kind != "component_set" and wanted_field != field:
			continue
		spec["hits"] = int(spec.get("hits", 0)) + 1
		var hit: Dictionary = p_change.duplicate()
		hit["world"] = p_world
		_watch_hits.append(hit)
		if _watch_hits.size() > 200:
			_watch_hits.pop_front()


func status() -> Dictionary:
	var names: Array[String] = []
	for name: String in _worlds:
		names.append(name)
	return {"world_count": names.size(), "worlds": names}


func worlds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for name: String in _worlds:
		var world: Object = _worlds[name]
		out.append({
			"name": name,
			"entities": int(world.call("entity_count")),
			"store": String(world.call("store_kind")),
			"systems": int(world.call("system_count")),
			"columns": bool(world.call("supports_columns")),
		})
	return out


func query(p_world: String, p_all: PackedStringArray, p_any: PackedStringArray, p_none: PackedStringArray) -> Dictionary:
	var world: Object = _worlds.get(p_world, null)
	if world == null:
		return {"ok": false, "message": "Unknown world: %s" % p_world}
	var entities: Variant = world.call("query", Array(p_all), Array(p_any), Array(p_none))
	var out: Array[Dictionary] = []
	if entities is Array:
		for entity: Variant in entities:
			out.append(_entity_summary(entity))
	return {"ok": true, "count": out.size(), "entities": out}


func entities(p_world: String, p_limit: int = 0) -> Dictionary:
	var world: Object = _worlds.get(p_world, null)
	if world == null:
		return {"ok": false, "message": "Unknown world: %s" % p_world}
	var listed: Variant = world.call("all_entities")
	var out: Array[Dictionary] = []
	if listed is Array:
		for entity: Variant in listed:
			if p_limit > 0 and out.size() >= p_limit:
				break
			out.append(_entity_summary(entity))
	return {"ok": true, "count": out.size(), "entities": out}


func entity(p_world: String, p_token: String) -> Dictionary:
	var world: Object = _worlds.get(p_world, null)
	if world == null:
		return {"ok": false, "message": "Unknown world: %s" % p_world}
	var entity: Object = null
	if p_token.is_valid_int():
		entity = world.call("entity", int(p_token))
	else:
		entity = world.call("by_key", StringName(p_token))
	if entity == null:
		return {"ok": false, "message": "Entity not found: %s" % p_token}
	var summary: Dictionary = _entity_summary(entity)
	summary["ok"] = true
	return summary


func component_get(p_world: String, p_token: String, p_component: String) -> Dictionary:
	var world: Object = _worlds.get(p_world, null)
	if world == null:
		return {"ok": false, "message": "Unknown world: %s" % p_world}
	var entity: Object = null
	if p_token.is_valid_int():
		entity = world.call("entity", int(p_token))
	else:
		entity = world.call("by_key", StringName(p_token))
	if entity == null:
		return {"ok": false, "message": "Entity not found: %s" % p_token}
	if not bool(world.call("has_component", entity, StringName(p_component))):
		return {"ok": false, "message": "Component not found: %s" % p_component}
	return {
		"ok": true,
		"entity": p_token,
		"component": p_component,
		"data": world.call("get_component", entity, StringName(p_component)),
	}


func systems(p_world: String) -> Dictionary:
	var world: Object = _worlds.get(p_world, null)
	if world == null:
		return {"ok": false, "message": "Unknown world: %s" % p_world}
	return {"ok": true, "count": int(world.call("system_count"))}


func snapshot(p_world: String) -> Dictionary:
	var world: Object = _worlds.get(p_world, null)
	if world == null:
		return {"ok": false, "message": "Unknown world: %s" % p_world}
	return {"ok": true, "snapshot": world.call("serialize")}


func _entity_summary(p_entity: Variant) -> Dictionary:
	if p_entity == null:
		return {"id": -1, "key": "", "tags": []}
	var tags_out: Array[String] = []
	var tags: Variant = p_entity.get("tags")
	if tags is Array:
		for tag: Variant in tags:
			tags_out.append(String(tag))
	return {
		"id": int(p_entity.get("id")),
		"key": String(p_entity.get("key")),
		"tags": tags_out,
	}
