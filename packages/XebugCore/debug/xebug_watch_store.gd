## Ordered collection of [XebugWatch] definitions with JSON persistence.
class_name XebugWatchStore
extends RefCounted

const SCHEMA_VERSION: int = 1

var _watches: Array[XebugWatch] = []
var _next_id: int = 1


## Adds a watch and assigns it a stable id.
func add(p_watch: XebugWatch) -> int:
	p_watch.id = _next_id
	_next_id += 1
	_watches.append(p_watch)
	return p_watch.id


## Removes a watch by id.
func remove(p_id: int) -> bool:
	for i: int in range(_watches.size()):
		if _watches[i].id == p_id:
			_watches.remove_at(i)
			return true
	return false


## Removes a watch by label or id text; returns the number removed.
func remove_by_token(p_token: String) -> int:
	var target_id: int = int(p_token)
	for i: int in range(_watches.size() - 1, -1, -1):
		if _watches[i].id == target_id or _watches[i].label == p_token:
			_watches.remove_at(i)
			return 1
	return 0


## Returns a watch by id, or null.
func get_by_id(p_id: int) -> XebugWatch:
	for watch: XebugWatch in _watches:
		if watch.id == p_id:
			return watch
	return null


## Returns all watches.
func all() -> Array[XebugWatch]:
	return _watches


## Returns the number of watches.
func size() -> int:
	return _watches.size()


## Removes all watches.
func clear() -> void:
	_watches.clear()
	_next_id = 1


## Serializes the store to a JSON-safe dictionary.
func to_dictionary() -> Dictionary:
	var items: Array[Dictionary] = []
	for watch: XebugWatch in _watches:
		items.append(watch.to_dictionary())
	return {
		"schema_version": SCHEMA_VERSION,
		"next_id": _next_id,
		"watches": items,
	}


## Loads watches from persisted data.
func load_from_dictionary(p_data: Dictionary) -> void:
	_watches.clear()
	_next_id = maxi(int(p_data.get("next_id", 1)), 1)
	for item: Variant in p_data.get("watches", []):
		if item is Dictionary:
			_watches.append(XebugWatch.from_dictionary(item))
	if _next_id <= _watches.size():
		_next_id = _watches.size() + 1


## Saves the store to a JSON file.
func save_to_file(p_path: String) -> void:
	var file: FileAccess = FileAccess.open(p_path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(to_dictionary()))
	file.close()


## Loads the store from a JSON file if it exists.
func load_from_file(p_path: String) -> void:
	if not FileAccess.file_exists(p_path):
		return
	var file: FileAccess = FileAccess.open(p_path, FileAccess.READ)
	if file == null:
		return
	var text: String = file.get_as_text()
	file.close()
	var json: JSON = JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return
	load_from_dictionary(json.data as Dictionary)
