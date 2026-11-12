## Tests for [SignalWatchController].
##
## Covers the SV-01 regression directly: [code]unwatch[/code] must disconnect the
## exact [Callable] that was connected, so a later emission does not increment a
## stale entry. Also covers re-watch single counting, bulk removal, 8-argument
## capture, emission-log capping, and freed-node handling.
extends Node


const CONTROLLER_PATH: String = "res://addons/xebug_command_console/scripts/signal_watch_controller.gd"
const LOG_CAP: int = 200


class Dummy extends Node:
	signal ping
	signal pair(a, b)
	signal many(a, b, c, d, e, f, g, h)


func _new_controller() -> RefCounted:
	var script: GDScript = load(CONTROLLER_PATH) as GDScript
	if script == null:
		return null
	return script.new() as RefCounted


func _watch(controller: RefCounted, node: Node, signal_name: String) -> Dictionary:
	var result: Dictionary = controller.call("watch", node, signal_name)
	return result


func _watch_entry(controller: RefCounted, key: String) -> Dictionary:
	var all_watches: Dictionary = controller.call("watches")
	var entry: Dictionary = all_watches.get(key, {})
	return entry


func test_watch_emit_increments_count() -> Dictionary:
	var controller: RefCounted = _new_controller()
	if controller == null:
		return {"ok": false, "message": "could not load SignalWatchController"}
	var dummy: Node = Dummy.new()
	add_child(dummy)
	var result: Dictionary = _watch(controller, dummy, "ping")
	if not bool(result.get("ok", false)):
		dummy.free()
		return {"ok": false, "message": "watch failed: %s" % String(result.get("message", ""))}
	dummy.emit_signal("ping")
	dummy.emit_signal("ping")
	var key: String = "%s::ping" % String(dummy.get_path())
	var entry: Dictionary = _watch_entry(controller, key)
	var count: int = int(entry.get("count", -1))
	dummy.free()
	if count != 2:
		return {"ok": false, "message": "expected count 2, got %d" % count}
	return {"ok": true, "message": "ping counted twice"}


func test_unwatch_disconnects_emission() -> Dictionary:
	var controller: RefCounted = _new_controller()
	if controller == null:
		return {"ok": false, "message": "could not load SignalWatchController"}
	var dummy: Node = Dummy.new()
	add_child(dummy)
	var result: Dictionary = _watch(controller, dummy, "ping")
	if not bool(result.get("ok", false)):
		dummy.free()
		return {"ok": false, "message": "watch failed: %s" % String(result.get("message", ""))}
	dummy.emit_signal("ping")
	var before: Array = controller.call("emission_log")
	var removed: bool = bool(controller.call("unwatch", String(dummy.get_path()), "ping"))
	dummy.emit_signal("ping")
	var after: Array = controller.call("emission_log")
	dummy.free()
	if not removed:
		return {"ok": false, "message": "unwatch returned false"}
	if before.size() != 1:
		return {"ok": false, "message": "expected 1 log entry before unwatch, got %d" % before.size()}
	if after.size() != 1:
		return {"ok": false, "message": "emission after unwatch was counted (SV-01): %d entries" % after.size()}
	return {"ok": true, "message": "unwatch stops counting"}


func test_rewatch_starts_at_one() -> Dictionary:
	var controller: RefCounted = _new_controller()
	if controller == null:
		return {"ok": false, "message": "could not load SignalWatchController"}
	var dummy: Node = Dummy.new()
	add_child(dummy)
	var node_path: String = String(dummy.get_path())
	if not bool(_watch(controller, dummy, "ping").get("ok", false)):
		dummy.free()
		return {"ok": false, "message": "first watch failed"}
	dummy.emit_signal("ping")
	controller.call("unwatch", node_path, "ping")
	var rewatch: Dictionary = _watch(controller, dummy, "ping")
	if not bool(rewatch.get("ok", false)):
		dummy.free()
		return {"ok": false, "message": "re-watch failed: %s" % String(rewatch.get("message", ""))}
	var connection_count: int = dummy.get_signal_connection_list("ping").size()
	dummy.emit_signal("ping")
	var key: String = "%s::ping" % node_path
	var count: int = int(_watch_entry(controller, key).get("count", -1))
	dummy.free()
	if connection_count != 1:
		return {"ok": false, "message": "expected 1 connection after re-watch, got %d" % connection_count}
	if count != 1:
		return {"ok": false, "message": "expected count 1 after re-watch, got %d" % count}
	return {"ok": true, "message": "re-watch starts at 1 with one connection"}


func test_unwatch_all_removes_everything() -> Dictionary:
	var controller: RefCounted = _new_controller()
	if controller == null:
		return {"ok": false, "message": "could not load SignalWatchController"}
	var dummy: Node = Dummy.new()
	add_child(dummy)
	if not bool(_watch(controller, dummy, "ping").get("ok", false)):
		dummy.free()
		return {"ok": false, "message": "ping watch failed"}
	if not bool(_watch(controller, dummy, "pair").get("ok", false)):
		dummy.free()
		return {"ok": false, "message": "pair watch failed"}
	var removed: int = int(controller.call("unwatch_all"))
	var remaining: Dictionary = controller.call("watches")
	var log_size: int = (controller.call("emission_log") as Array).size()
	dummy.emit_signal("ping")
	var log_after: int = (controller.call("emission_log") as Array).size()
	dummy.free()
	if removed != 2:
		return {"ok": false, "message": "expected 2 removed, got %d" % removed}
	if not remaining.is_empty():
		return {"ok": false, "message": "watches not empty after unwatch_all"}
	if log_after != log_size:
		return {"ok": false, "message": "emission logged after unwatch_all"}
	return {"ok": true, "message": "unwatch_all removed both watches"}


func test_unwatch_for_node_targets_one_node() -> Dictionary:
	var controller: RefCounted = _new_controller()
	if controller == null:
		return {"ok": false, "message": "could not load SignalWatchController"}
	var first: Node = Dummy.new()
	var second: Node = Dummy.new()
	add_child(first)
	add_child(second)
	if not bool(_watch(controller, first, "ping").get("ok", false)):
		first.free()
		second.free()
		return {"ok": false, "message": "first watch failed"}
	if not bool(_watch(controller, second, "ping").get("ok", false)):
		first.free()
		second.free()
		return {"ok": false, "message": "second watch failed"}
	var removed: int = int(controller.call("unwatch_for_node", String(first.get_path())))
	var remaining: Dictionary = controller.call("watches")
	var second_key: String = "%s::ping" % String(second.get_path())
	var kept: bool = remaining.has(second_key)
	first.free()
	second.free()
	if removed != 1:
		return {"ok": false, "message": "expected 1 removed, got %d" % removed}
	if not kept:
		return {"ok": false, "message": "unrelated node's watch was removed"}
	return {"ok": true, "message": "unwatch_for_node removed only its node"}


func test_eight_argument_capture() -> Dictionary:
	var controller: RefCounted = _new_controller()
	if controller == null:
		return {"ok": false, "message": "could not load SignalWatchController"}
	var dummy: Node = Dummy.new()
	add_child(dummy)
	var result: Dictionary = _watch(controller, dummy, "many")
	if not bool(result.get("ok", false)):
		dummy.free()
		return {"ok": false, "message": "watch failed: %s" % String(result.get("message", ""))}
	dummy.emit_signal("many", 1, 2, 3, 4, 5, 6, 7, 8)
	var key: String = "%s::many" % String(dummy.get_path())
	var entry: Dictionary = _watch_entry(controller, key)
	var last_args: String = String(entry.get("last_args", ""))
	var count: int = int(entry.get("count", -1))
	dummy.free()
	if count != 1:
		return {"ok": false, "message": "expected count 1, got %d" % count}
	if last_args != "1, 2, 3, 4, 5, 6, 7, 8":
		return {"ok": false, "message": "unexpected last_args: '%s'" % last_args}
	return {"ok": true, "message": "8 arguments captured"}


func test_emission_log_caps_at_200() -> Dictionary:
	var controller: RefCounted = _new_controller()
	if controller == null:
		return {"ok": false, "message": "could not load SignalWatchController"}
	var dummy: Node = Dummy.new()
	add_child(dummy)
	if not bool(_watch(controller, dummy, "ping").get("ok", false)):
		dummy.free()
		return {"ok": false, "message": "watch failed"}
	for index: int in range(250):
		dummy.emit_signal("ping")
	var log: Array = controller.call("emission_log")
	var size: int = log.size()
	var newest: Dictionary = log[log.size() - 1]
	var newest_count: int = int(newest.get("count", -1))
	dummy.free()
	if size != LOG_CAP:
		return {"ok": false, "message": "expected log cap %d, got %d" % [LOG_CAP, size]}
	if newest_count != 250:
		return {"ok": false, "message": "expected newest count 250, got %d" % newest_count}
	return {"ok": true, "message": "log capped at %d, newest count %d" % [LOG_CAP, newest_count]}


func test_watch_rejects_missing_and_duplicate() -> Dictionary:
	var controller: RefCounted = _new_controller()
	if controller == null:
		return {"ok": false, "message": "could not load SignalWatchController"}
	var dummy: Node = Dummy.new()
	add_child(dummy)
	var missing: Dictionary = _watch(controller, dummy, "does_not_exist")
	var first: Dictionary = _watch(controller, dummy, "ping")
	var duplicate: Dictionary = _watch(controller, dummy, "ping")
	dummy.free()
	if bool(missing.get("ok", true)):
		return {"ok": false, "message": "missing signal was accepted"}
	if not bool(first.get("ok", false)):
		return {"ok": false, "message": "valid watch was refused"}
	if bool(duplicate.get("ok", true)):
		return {"ok": false, "message": "duplicate watch was accepted"}
	return {"ok": true, "message": "missing and duplicate watches refused"}


func test_invalid_node_is_handled() -> Dictionary:
	var controller: RefCounted = _new_controller()
	if controller == null:
		return {"ok": false, "message": "could not load SignalWatchController"}
	var null_result: Dictionary = _watch(controller, null, "ping")
	if bool(null_result.get("ok", true)):
		return {"ok": false, "message": "watch accepted a null node"}
	var dummy: Node = Dummy.new()
	add_child(dummy)
	var node_path: String = String(dummy.get_path())
	var result: Dictionary = _watch(controller, dummy, "ping")
	if not bool(result.get("ok", false)):
		dummy.free()
		return {"ok": false, "message": "watch failed: %s" % String(result.get("message", ""))}
	dummy.free()
	var removed: bool = bool(controller.call("unwatch", node_path, "ping"))
	var remaining: Dictionary = controller.call("watches")
	if remaining.has("%s::ping" % node_path):
		return {"ok": false, "message": "freed node watch still present"}
	if not removed and not remaining.is_empty():
		return {"ok": false, "message": "unexpected watches after freed node"}
	return {"ok": true, "message": "freed node handled without crashing"}
