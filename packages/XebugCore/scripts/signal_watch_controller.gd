## Connects and disconnects runtime signal watches with exact [Callable] identity.
##
## The SV-01 bug came from rebuilding the handler lambda in [code]unwatch[/code],
## which never equals the [Callable] that was connected. This controller stores
## the exact [Callable] created at connect time in the watch entry and reuses it
## for [method Object.disconnect].
##
## Node references are held through [WeakRef]; freed nodes are pruned without
## raising an error. Emission history is capped at [constant MAX_LOG_ENTRIES].
##
## Pure [RefCounted] helper: it has no console, UI, or editor dependency.
class_name SignalWatchController
extends RefCounted


## Maximum number of signal arguments a watched signal may declare.
const MAX_SIGNAL_ARGS: int = 8
## Maximum number of emission log entries retained.
const MAX_LOG_ENTRIES: int = 200
## Maximum length of the captured argument text.
const MAX_ARGS_TEXT_LENGTH: int = 160
## Suffix appended when captured argument text is shortened.
const ARGS_TEXT_ELLIPSIS: String = "..."


## Emitted when a watch is registered. The key is [code]<node_path>::<signal>[/code].
signal watch_added(key: String)
## Emitted when a watch is removed, whether explicitly or after node invalidation.
signal watch_removed(key: String)
## Emitted for every observed signal emission.
signal emission(key: String, count: int, args_text: String)


var _watches: Dictionary = {}
var _emission_log: Array[Dictionary] = []


## Registers a runtime watch on [param signal_name] of [param node].
## [return] [code]{ok: bool, message: String}[/code]. Refuses a null/invalid node,
## a missing signal, a duplicate key, a signal with more than
## [constant MAX_SIGNAL_ARGS] arguments, or a failed connection.
func watch(node: Node, signal_name: String) -> Dictionary:
	_prune_invalid()
	if node == null or not is_instance_valid(node):
		return {"ok": false, "message": "Node is null or invalid"}

	var node_path: String = String(node.get_path())
	var key: String = _watch_key(node_path, signal_name)
	if _watches.has(key):
		return {"ok": false, "message": "Already watching %s" % key}
	if not node.has_signal(signal_name):
		return {"ok": false, "message": "Signal '%s' not found on %s" % [signal_name, node_path]}

	var arg_count: int = _signal_arg_count(node, signal_name)
	if arg_count > MAX_SIGNAL_ARGS:
		return {
			"ok": false,
			"message": "Signal '%s' has %d arguments; max supported is %d" % [
				signal_name, arg_count, MAX_SIGNAL_ARGS
			]
		}

	var callable: Callable = _make_watch_callable(key)
	var err: int = node.connect(signal_name, callable)
	if err != OK:
		push_warning("SignalWatchController: failed to connect %s (err=%d)" % [key, err])
		return {"ok": false, "message": "Failed to connect %s (err=%d)" % [key, err]}

	_watches[key] = {
		"node_path": node_path,
		"signal_name": signal_name,
		"node_ref": weakref(node),
		"callable": callable,
		"exit_callable": Callable(),
		"arg_count": arg_count,
		"count": 0,
		"last_args": ""
	}
	var exit_callable: Callable = Callable(self, "_on_node_exiting").bind(key)
	node.tree_exiting.connect(exit_callable)
	_watches[key]["exit_callable"] = exit_callable
	watch_added.emit(key)
	return {"ok": true, "message": "Watching %s" % key}


## Removes the watch identified by [param node_path] and [param signal_name].
## Disconnects the exact [Callable] stored at connect time. Freed or already
## disconnected nodes are removed without error.
## [return] [code]true[/code] if a watch entry existed and was removed.
func unwatch(node_path: String, signal_name: String) -> bool:
	var key: String = _watch_key(node_path, signal_name)
	if not _watches.has(key):
		return false

	var watch: Dictionary = _watches[key]
	var node: Node = _node_from_watch(watch)
	var callable: Callable = watch.get("callable", Callable())
	var exit_callable: Callable = watch.get("exit_callable", Callable())
	if node != null and exit_callable.is_valid() and node.is_connected("tree_exiting", exit_callable):
		node.disconnect("tree_exiting", exit_callable)
	if node != null and callable.is_valid() and node.is_connected(signal_name, callable):
		# Godot 4.7 Object.disconnect() returns void, so verify the outcome.
		node.disconnect(signal_name, callable)
		if node.is_connected(signal_name, callable):
			push_warning("SignalWatchController: failed to disconnect %s" % key)

	_watches.erase(key)
	watch_removed.emit(key)
	return true


## Removes every active watch.
## [return] Number of watch entries that were removed.
func unwatch_all() -> int:
	var keys: Array = _watches.keys()
	var removed: int = 0
	for key_value: Variant in keys:
		var key: String = String(key_value)
		var watch: Dictionary = _watches.get(key, {})
		if watch.is_empty():
			continue
		if unwatch(String(watch.get("node_path", "")), String(watch.get("signal_name", ""))):
			removed += 1
	return removed


## Removes all watches whose node path equals [param node_path].
## [return] Number of watch entries that were removed.
func unwatch_for_node(node_path: String) -> int:
	var prefix: String = "%s::" % node_path
	var keys: Array = _watches.keys()
	var removed: int = 0
	for key_value: Variant in keys:
		var key: String = String(key_value)
		if not key.begins_with(prefix):
			continue
		var watch: Dictionary = _watches.get(key, {})
		if watch.is_empty():
			continue
		if unwatch(node_path, String(watch.get("signal_name", ""))):
			removed += 1
	return removed


## Returns a copy of the active watch table keyed by
## [code]<node_path>::<signal>[/code]. Entries include [code]count[/code] and
## [code]last_args[/code].
func watches() -> Dictionary:
	return _watches.duplicate(true)


## Returns a copy of the emission log, oldest entry first.
## Each entry is [code]{node_path, signal_name, count, timestamp, frame}[/code].
func emission_log() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	result.assign(_emission_log)
	return result


## Removes all watches, then clears the emission log.
func stop() -> void:
	unwatch_all()
	_emission_log.clear()


func _watch_key(node_path: String, signal_name: String) -> String:
	return "%s::%s" % [node_path, signal_name]


func _on_node_exiting(key: String) -> void:
	var watch: Dictionary = _watches.get(key, {})
	if watch.is_empty():
		return
	unwatch(String(watch.get("node_path", "")), String(watch.get("signal_name", "")))


func _make_watch_callable(key: String) -> Callable:
	return func(
		argument_1: Variant = null,
		argument_2: Variant = null,
		argument_3: Variant = null,
		argument_4: Variant = null,
		argument_5: Variant = null,
		argument_6: Variant = null,
		argument_7: Variant = null,
		argument_8: Variant = null
	) -> void:
		_record_emission(key, [argument_1, argument_2, argument_3, argument_4, argument_5, argument_6, argument_7, argument_8])


func _record_emission(key: String, arguments: Array) -> void:
	var watch: Dictionary = _watches.get(key, {})
	if watch.is_empty():
		return

	if _node_from_watch(watch) == null:
		_watches.erase(key)
		watch_removed.emit(key)
		return

	var arg_count: int = int(watch.get("arg_count", 0))
	var used_arguments: Array = arguments.slice(0, arg_count)
	var args_text: String = _format_arguments(used_arguments)
	var count: int = int(watch.get("count", 0)) + 1
	watch["count"] = count
	watch["last_args"] = args_text
	_watches[key] = watch

	_log_emission(String(watch.get("node_path", "")), String(watch.get("signal_name", "")), count)
	emission.emit(key, count, args_text)


func _log_emission(node_path: String, signal_name: String, count: int) -> void:
	var entry: Dictionary = {
		"node_path": node_path,
		"signal_name": signal_name,
		"count": count,
		"timestamp": Time.get_time_string_from_system(),
		"frame": Engine.get_process_frames()
	}
	_emission_log.append(entry)
	while _emission_log.size() > MAX_LOG_ENTRIES:
		_emission_log.remove_at(0)


func _format_arguments(arguments: Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for argument: Variant in arguments:
		parts.append(str(argument))
	var text: String = ", ".join(parts)
	if text.length() > MAX_ARGS_TEXT_LENGTH:
		text = text.substr(0, MAX_ARGS_TEXT_LENGTH - ARGS_TEXT_ELLIPSIS.length()) + ARGS_TEXT_ELLIPSIS
	return text


func _signal_arg_count(node: Node, signal_name: String) -> int:
	for signal_info: Dictionary in node.get_signal_list():
		if String(signal_info.get("name", "")) == signal_name:
			var args: Array = signal_info.get("args", [])
			return args.size()
	return 0


func _node_from_watch(watch: Dictionary) -> Node:
	var node_ref: WeakRef = watch.get("node_ref") as WeakRef
	if node_ref == null:
		return null
	var node: Node = node_ref.get_ref() as Node
	if node != null and not is_instance_valid(node):
		return null
	return node


func _prune_invalid() -> void:
	var keys: Array = _watches.keys()
	for key_value: Variant in keys:
		var key: String = String(key_value)
		var watch: Dictionary = _watches.get(key, {})
		if watch.is_empty():
			continue
		if _node_from_watch(watch) == null:
			_watches.erase(key)
			watch_removed.emit(key)
