## Minimal headless runner for the TextKit suites.
##
## Scans [code]tests/[/code] for scripts ending in [code]_test.gd[/code], runs
## every [code]test_*[/code] method, and quits with a non-zero code on failure.
extends Node

const TEST_DIR: String = "res://addons/text_kit/tests/"

var _passed: int = 0
var _failed: int = 0
var _errors: int = 0


func _ready() -> void:
	get_tree().process_frame.connect(func() -> void: _run_all_tests(), CONNECT_ONE_SHOT)


func _run_all_tests() -> void:
	print("=== TextKit Test Suite ===")
	var dir: DirAccess = DirAccess.open(TEST_DIR)
	if dir == null:
		printerr("FAIL: Cannot open test directory at ", TEST_DIR)
		get_tree().quit(1)
		return

	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if file_name.ends_with("_test.gd"):
			_run_test_file(TEST_DIR.path_join(file_name))
		file_name = dir.get_next()
	dir.list_dir_end()

	print("=== Results: %d passed, %d failed, %d errors ===" % [_passed, _failed, _errors])
	get_tree().quit(1 if _failed + _errors > 0 else 0)


func _run_test_file(path: String) -> void:
	var script: GDScript = load(path) as GDScript
	if script == null or not script.can_instantiate():
		printerr("FAIL: Cannot load test script: ", path)
		_errors += 1
		return

	var instance: Node = script.new() as Node
	if instance == null:
		printerr("FAIL: Test script must extend Node: ", path)
		_errors += 1
		return
	add_child(instance)

	var methods: Array[Dictionary] = instance.get_script().get_script_method_list()
	for method: Dictionary in methods:
		var method_name: String = method["name"]
		if not method_name.begins_with("test_"):
			continue
		var callable: Callable = Callable(instance, method_name)
		if not callable.is_valid():
			printerr("ERROR: Invalid callable for %s.%s" % [path.get_file(), method_name])
			_errors += 1
			continue
		var result: Dictionary = _safe_call(callable, path.get_file(), method_name)
		if result.get("ok", false):
			_passed += 1
			print("  PASS: %s.%s" % [path.get_file(), method_name])
		else:
			_failed += 1
			printerr("  FAIL: %s.%s - %s" % [path.get_file(), method_name, result.get("message", "no message")])

	remove_child(instance)
	instance.free()


func _safe_call(callable: Callable, file_name: String, method_name: String) -> Dictionary:
	var result: Variant = callable.call()
	if result == null:
		return {"ok": false, "message": "returned null (likely a runtime error)"}
	if result is Dictionary:
		if result.has("ok"):
			return result
		return {"ok": true, "message": "returned non-standard dict"}
	if result is bool:
		return {"ok": result, "message": "" if result else "returned false"}
	return {"ok": true, "message": "completed"}


## Result helper: builds a passing result.
static func result_pass(message: String = "OK") -> Dictionary:
	return {"ok": true, "message": message}


## Result helper: builds a failing result.
static func result_fail(message: String) -> Dictionary:
	return {"ok": false, "message": message}
