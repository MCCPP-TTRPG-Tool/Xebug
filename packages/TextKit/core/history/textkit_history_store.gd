## Opt-in, project-scoped history for TextKit field values.
class_name TextKitHistoryStore
extends RefCounted

const SCHEMA_VERSION: int = 1
const DEFAULT_PATH: String = "user://textkit/history.json"
const DEFAULT_PER_KEY_CAP: int = 64
const DEFAULT_GLOBAL_CAP: int = 2048

## Persistence path.
var path: String = DEFAULT_PATH
## Maximum entries per history key.
var per_key_cap: int = DEFAULT_PER_KEY_CAP
## Maximum entries across all keys.
var global_cap: int = DEFAULT_GLOBAL_CAP

var _entries: Dictionary[String, Array] = {}
var _loaded: bool = false
var _dirty: bool = false
var _clock: Callable = Callable()


func _init(p_path: String = DEFAULT_PATH) -> void:
	path = p_path


## Sets the persistence path and drops the in-memory cache.
func set_path(p_path: String) -> void:
	path = p_path
	_entries.clear()
	_loaded = false
	_dirty = false


## Returns the persistence path.
func get_path() -> String:
	return path


## Sets an optional clock callable returning unix seconds.
func set_clock(clock: Callable) -> void:
	_clock = clock


## Returns the on-disk schema version.
func get_schema_version() -> int:
	return SCHEMA_VERSION


## Records [param value] as the most recent value for [param history_key].
func record(history_key: StringName, value: String) -> bool:
	if String(history_key).is_empty() or value.is_empty():
		return false
	_ensure_loaded()
	var key: String = String(history_key)
	var entries: Array = _entries.get(key, [])
	var filtered: Array = []
	for item: Variant in entries:
		if item is Dictionary:
			var row: Dictionary = item
			if String(row.get("value", "")) != value:
				filtered.append(row)
	filtered.push_front({"value": value, "time": _now()})
	while filtered.size() > maxi(per_key_cap, 1):
		filtered.pop_back()
	_entries[key] = filtered
	_trim_global()
	_dirty = true
	return true


## Returns recent values for [param history_key], newest first.
func recent(history_key: StringName, limit: int = 0) -> Array[String]:
	_ensure_loaded()
	var result: Array[String] = []
	var key: String = String(history_key)
	var entries: Array = _entries.get(key, [])
	var cap: int = limit if limit > 0 else per_key_cap
	for item: Variant in entries:
		if item is Dictionary:
			var row: Dictionary = item
			var value: String = String(row.get("value", ""))
			if not value.is_empty():
				result.append(value)
		if result.size() >= cap:
			break
	return result


## Moves an existing value to the front of its key without adding it.
func boost(history_key: StringName, value: String) -> void:
	_ensure_loaded()
	var key: String = String(history_key)
	if not _entries.has(key):
		return
	var entries: Array = _entries[key]
	for index: int in range(entries.size()):
		var item: Variant = entries[index]
		if item is Dictionary and String((item as Dictionary).get("value", "")) == value:
			var row: Dictionary = item
			entries.remove_at(index)
			entries.push_front(row)
			_entries[key] = entries
			_dirty = true
			return


## Removes one history key.
func clear(history_key: StringName) -> void:
	_ensure_loaded()
	_entries.erase(String(history_key))
	_dirty = true


## Removes all history keys.
func clear_all() -> void:
	_ensure_loaded()
	_entries.clear()
	_dirty = true


## Writes the store atomically. Returns true on success.
func flush() -> bool:
	_ensure_loaded()
	if not _dirty and FileAccess.file_exists(path):
		return true
	var directory: String = path.get_base_dir()
	if not directory.is_empty():
		DirAccess.make_dir_recursive_absolute(directory)
	var data: Dictionary = {
		"schema": SCHEMA_VERSION,
		"entries": _entries,
	}
	var text: String = JSON.stringify(data)
	var temp_path: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()
	var error: Error = DirAccess.rename_absolute(temp_path, path)
	if error != OK:
		DirAccess.remove_absolute(temp_path)
		return false
	_dirty = false
	return true


func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_entries.clear()
	if not FileAccess.file_exists(path):
		return
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed
	var schema: int = int(data.get("schema", 0))
	if schema != SCHEMA_VERSION:
		return
	var raw_entries: Variant = data.get("entries", {})
	if not (raw_entries is Dictionary):
		return
	var source: Dictionary = raw_entries
	for key: Variant in source:
		var value: Variant = source[key]
		if not (value is Array):
			continue
		var entries: Array = []
		for item: Variant in value:
			if item is Dictionary:
				var row: Dictionary = item
				var entry_value: String = String(row.get("value", ""))
				if not entry_value.is_empty():
					entries.append({"value": entry_value, "time": int(row.get("time", 0))})
		if not entries.is_empty():
			_entries[String(key)] = entries


func _trim_global() -> void:
	while _entry_count() > maxi(global_cap, 1):
		var keys: Array = _entries.keys()
		if keys.is_empty():
			return
		var key: String = String(keys[keys.size() - 1])
		var entries: Array = _entries[key]
		if entries.is_empty():
			_entries.erase(key)
			continue
		entries.pop_back()
		if entries.is_empty():
			_entries.erase(key)
		else:
			_entries[key] = entries


func _entry_count() -> int:
	var total: int = 0
	for key: String in _entries:
		total += (_entries[key] as Array).size()
	return total


func _now() -> int:
	if _clock.is_valid():
		return int(_clock.call())
	return int(Time.get_unix_time_from_system())
