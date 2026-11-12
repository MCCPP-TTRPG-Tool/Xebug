## Opt-in history store and field-history tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _path(label: String) -> String:
	return "user://textkit_history_%s.json" % label


func _store(label: String) -> TextKitHistoryStore:
	var path: String = _path(label)
	DirAccess.remove_absolute(path)
	return TextKitHistoryStore.new(path)


func _cleanup(label: String) -> void:
	DirAccess.remove_absolute(_path(label))


func _descriptor(history_key: StringName, sensitive: bool = false) -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"test.history"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	descriptor.history_key = history_key
	descriptor.sensitive = sensitive
	return descriptor


func test_record_mru() -> Dictionary:
	var store: TextKitHistoryStore = _store("mru")
	store.record(&"key", "a")
	store.record(&"key", "b")
	store.record(&"key", "a")
	if store.recent(&"key") != ["a", "b"]:
		_cleanup("mru")
		return Support.fail("MRU order wrong")
	_cleanup("mru")
	return Support.ok()


func test_per_key_cap() -> Dictionary:
	var store: TextKitHistoryStore = _store("cap")
	store.per_key_cap = 2
	store.record(&"key", "a")
	store.record(&"key", "b")
	store.record(&"key", "c")
	if store.recent(&"key") != ["c", "b"]:
		_cleanup("cap")
		return Support.fail("per-key cap wrong")
	_cleanup("cap")
	return Support.ok()


func test_boost_and_clear() -> Dictionary:
	var store: TextKitHistoryStore = _store("boost")
	store.record(&"key", "a")
	store.record(&"key", "b")
	store.boost(&"key", "a")
	if store.recent(&"key") != ["a", "b"]:
		_cleanup("boost")
		return Support.fail("boost order wrong")
	store.clear(&"key")
	if not store.recent(&"key").is_empty():
		_cleanup("boost")
		return Support.fail("clear failed")
	_cleanup("boost")
	return Support.ok()


func test_persistence() -> Dictionary:
	var store: TextKitHistoryStore = _store("persist")
	store.record(&"key", "a")
	if not store.flush():
		_cleanup("persist")
		return Support.fail("flush failed")
	var loaded: TextKitHistoryStore = TextKitHistoryStore.new(_path("persist"))
	if loaded.recent(&"key") != ["a"]:
		_cleanup("persist")
		return Support.fail("persisted value missing")
	_cleanup("persist")
	return Support.ok()


func test_corrupt_file_is_discarded() -> Dictionary:
	var path: String = _path("corrupt")
	DirAccess.remove_absolute(path)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("not json")
	file.close()
	var store: TextKitHistoryStore = TextKitHistoryStore.new(path)
	if not store.recent(&"key").is_empty():
		_cleanup("corrupt")
		return Support.fail("corrupt history should be discarded")
	_cleanup("corrupt")
	return Support.ok()


func test_field_history_records_committed_value() -> Dictionary:
	var store: TextKitHistoryStore = _store("field")
	var field: TextKitField = TextKitField.create(_descriptor(&"field.history"))
	field.set_history_store(store)
	field.text = "a.b"
	if not field.commit():
		field.free()
		_cleanup("field")
		return Support.fail("commit failed")
	if store.recent(&"field.history") != ["a.b"]:
		field.free()
		_cleanup("field")
		return Support.fail("field history was not recorded")
	field.set_history_enabled(false)
	field.text = "c"
	field.commit()
	if store.recent(&"field.history") != ["a.b"]:
		field.free()
		_cleanup("field")
		return Support.fail("disabled history still recorded")
	field.free()
	_cleanup("field")
	return Support.ok()


func test_sensitive_field_is_not_recorded() -> Dictionary:
	var store: TextKitHistoryStore = _store("sensitive")
	var field: TextKitField = TextKitField.create(_descriptor(&"secret", true))
	field.set_history_store(store)
	field.text = "secret"
	field.commit()
	if not store.recent(&"secret").is_empty():
		field.free()
		_cleanup("sensitive")
		return Support.fail("sensitive field should not record history")
	field.free()
	_cleanup("sensitive")
	return Support.ok()
