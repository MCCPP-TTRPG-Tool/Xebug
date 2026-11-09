## Ordered collection of [XebugBreakpoint] records with JSON persistence and
## best-effort application to the stock EngineDebugger backend.
class_name XebugBreakpointStore
extends RefCounted

const SCHEMA_VERSION: int = 1

var _breakpoints: Array[XebugBreakpoint] = []
var _next_id: int = 1


## Adds a breakpoint, assigning an id when needed.
func add(p_breakpoint: XebugBreakpoint) -> int:
	if p_breakpoint.id <= 0:
		p_breakpoint.id = _next_id
		_next_id += 1
	else:
		_next_id = maxi(_next_id, p_breakpoint.id + 1)
	_breakpoints.append(p_breakpoint)
	return p_breakpoint.id


## Removes a breakpoint by id.
func remove(p_id: int) -> bool:
	for i: int in range(_breakpoints.size()):
		if _breakpoints[i].id == p_id:
			_breakpoints.remove_at(i)
			return true
	return false


## Removes a breakpoint by "source:line" or id text.
func remove_by_token(p_token: String) -> XebugBreakpoint:
	for i: int in range(_breakpoints.size()):
		var bp: XebugBreakpoint = _breakpoints[i]
		if str(bp.id) == p_token or "%s:%d" % [bp.source, bp.line] == p_token:
			_breakpoints.remove_at(i)
			return bp
	return null


## Returns a breakpoint by id, or null.
func get_by_id(p_id: int) -> XebugBreakpoint:
	for bp: XebugBreakpoint in _breakpoints:
		if bp.id == p_id:
			return bp
	return null


## Returns all breakpoints.
func all() -> Array[XebugBreakpoint]:
	return _breakpoints


## Returns the number of breakpoints.
func size() -> int:
	return _breakpoints.size()


## Removes all breakpoints.
func clear() -> void:
	_breakpoints.clear()
	_next_id = 1


## Serializes the store to a JSON-safe dictionary.
func to_dictionary() -> Dictionary:
	var items: Array[Dictionary] = []
	for bp: XebugBreakpoint in _breakpoints:
		items.append(bp.to_dictionary())
	return {
		"schema_version": SCHEMA_VERSION,
		"next_id": _next_id,
		"breakpoints": items,
	}


## Loads breakpoints from persisted data.
func load_from_dictionary(p_data: Dictionary) -> void:
	_breakpoints.clear()
	_next_id = maxi(int(p_data.get("next_id", 1)), 1)
	for item: Variant in p_data.get("breakpoints", []):
		if item is Dictionary:
			_breakpoints.append(XebugBreakpoint.from_dictionary(item))
	if _next_id <= _breakpoints.size():
		_next_id = _breakpoints.size() + 1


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
