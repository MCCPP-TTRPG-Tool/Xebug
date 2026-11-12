## A host-owned weak-reference registry of TextKit fields.
class_name TextKitFieldRegistry
extends RefCounted

var _fields: Dictionary[StringName, WeakRef] = {}


## Registers [param field] under [param field_id].
##
## Returns false for a null field, an empty id, or a live duplicate.
func register(field: Object, field_id: StringName) -> bool:
	if field == null or String(field_id).is_empty():
		return false
	if _fields.has(field_id):
		var existing: WeakRef = _fields[field_id]
		if existing != null and existing.get_ref() != null:
			return false
	_fields[field_id] = weakref(field)
	return true


## Removes [param field_id].
func unregister(field_id: StringName) -> void:
	_fields.erase(field_id)


## Returns the live field for [param field_id], or null.
func get_field(field_id: StringName) -> Object:
	if not _fields.has(field_id):
		return null
	var reference: WeakRef = _fields[field_id]
	if reference == null:
		_fields.erase(field_id)
		return null
	var field: Object = reference.get_ref()
	if field == null:
		_fields.erase(field_id)
		return null
	return field


## Returns live ids sorted lexicographically.
func list_ids() -> Array[StringName]:
	prune()
	var ids: Array[StringName] = []
	for key: StringName in _fields:
		ids.append(key)
	ids.sort_custom(_sort_ids)
	return ids


## Removes dead weak references.
func prune() -> void:
	var dead: Array[StringName] = []
	for key: StringName in _fields:
		var reference: WeakRef = _fields[key]
		if reference == null or reference.get_ref() == null:
			dead.append(key)
	for key: StringName in dead:
		_fields.erase(key)


## Returns the number of live fields.
func size() -> int:
	prune()
	return _fields.size()


## Sorts ids lexicographically.
func _sort_ids(a: StringName, b: StringName) -> bool:
	return String(a) < String(b)
