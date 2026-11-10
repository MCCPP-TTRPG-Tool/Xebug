## XebugDream provider.
##
## Discovered through `xebug_provider.tres`. Probes for a live DreamEngine
## singleton and registers read-only `dream.*` commands. All DreamEngine access
## is duck-typed so this file parses on stock Godot and degrades cleanly when
## the engine is absent.
class_name XebugDreamProvider
extends RefCounted

## Stable provider id.
var provider_id: StringName = &"dream"
## Capabilities advertised to `xebug.capabilities`.
var capabilities: PackedStringArray = PackedStringArray([
	"dream.flags", "dream.events", "dream.save", "dream.ecs", "dream.telemetry",
])

var _console: Node = null
var _engine: Object = null
var _flags: XebugDreamFlagsAdapter = null
var _events: XebugDreamEventsAdapter = null
var _save: XebugDreamSaveAdapter = null
var _ecs: XebugDreamEcsAdapter = null
var _telemetry: XebugDreamTelemetryAdapter = null
var _systems: XebugDreamSystemAdapter = null
var _probe: XebugDreamProbeAdapter = null
var _debug_bridge: Object = null


## Returns true when a DreamEngine singleton can be resolved.
func is_available() -> bool:
	_engine = _find_engine()
	return _engine != null


## Registers commands and adapters with the console.
func register(p_console: Node) -> void:
	_console = p_console
	if _engine == null:
		_engine = _find_engine()
	if _engine == null:
		return

	_flags = XebugDreamFlagsAdapter.new(_engine.get("world_flags"))
	_events = XebugDreamEventsAdapter.new(_engine)
	_save = XebugDreamSaveAdapter.new(_engine)
	_ecs = XebugDreamEcsAdapter.new(_engine)
	_telemetry = XebugDreamTelemetryAdapter.new(_engine)
	_systems = XebugDreamSystemAdapter.new(_engine, _flags, _events, _save, _ecs, _telemetry)
	_probe = XebugDreamProbeAdapter.new()
	_setup_debug_bridge()
	_register_commands()


## Registers a DreamEntityWorld so ECS commands can inspect it.
func register_world(p_name: String, p_world: Object) -> void:
	if _ecs != null:
		_ecs.register_world(p_name, p_world)


## Returns true when the engine pause-pump bridge is available.
func has_debug_bridge() -> bool:
	return _debug_bridge != null


## Queues an execution action for the engine pause pump.
func request_debug_action(p_action: String) -> bool:
	if _debug_bridge == null:
		return false
	_debug_bridge.call("request_action", p_action)
	return true


## Returns true while the engine debugger is paused in the pump.
func is_debug_paused() -> bool:
	if _debug_bridge == null:
		return false
	return bool(_debug_bridge.call("is_paused"))


## Clears the pause pump and releases the bridge.
func shutdown() -> void:
	if _events != null:
		_events.set_tap(false)
	if _ecs != null:
		_ecs.clear_watches()
	if _debug_bridge != null:
		_debug_bridge.call("clear_pump")
		_debug_bridge = null


func _setup_debug_bridge() -> void:
	if not ClassDB.class_exists("DreamDebugBridge"):
		return
	var bridge: Variant = ClassDB.instantiate("DreamDebugBridge")
	if bridge is Object:
		_debug_bridge = bridge as Object
		_debug_bridge.call("set_pump", Callable(self, "_on_debug_pump"))


func _on_debug_pump() -> int:
	DisplayServer.process_events()
	RenderingServer.force_draw(true)
	var console: XebugConsole = XebugConsole.peek_instance()
	if console != null:
		var module: Node = console.get_module("XebugDebugger")
		if module != null:
			module.call("process_debug_actions")
	if _debug_bridge == null:
		return 0
	return int(_debug_bridge.call("take_action"))


## Returns the engine object when available.
func get_engine() -> Object:
	return _engine


func _find_engine() -> Object:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var autoload: Node = tree.root.get_node_or_null("AutoloadManager")
	if autoload != null and autoload.has_method("get_singleton"):
		var existing: Object = autoload.call("get_singleton", "DreamEngine")
		if existing != null:
			return existing
	var script_path: String = "res://addons/dream_engine/core/dream_engine.gd"
	if ResourceLoader.exists(script_path):
		var script: GDScript = load(script_path) as GDScript
		if script != null:
			var created: Variant = script.call("instance")
			if created is Object:
				return created as Object
	return null


func _register_commands() -> void:
	_register("dream.status", "_cmd_status", "Shows DreamEngine debug status.", "dream.status")
	_register("dream.capabilities", "_cmd_capabilities", "Lists DreamEngine provider capabilities.", "dream.capabilities")
	_register("dream.doctor", "_cmd_doctor", "Runs environment checks.", "dream.doctor")
	_register("dream.plugins", "_cmd_plugins", "Lists registered DreamEngine plugins.", "dream.plugins")
	_register("dream.report", "_cmd_report", "Builds a consolidated debug report.", "dream.report")

	_register("dream.flags.list", "_cmd_flags_list", "Lists world flags.", "dream.flags.list [prefix]")
	_register("dream.flags.get", "_cmd_flags_get", "Reads one world flag.", "dream.flags.get <key>")
	_register("dream.flags.snapshot", "_cmd_flags_snapshot", "Serializes all world flags.", "dream.flags.snapshot")
	_register("dream.flags.watch", "_cmd_flags_watch", "Reports flag changes in the console.", "dream.flags.watch <key>")
	_register("dream.flags.unwatch", "_cmd_flags_unwatch", "Stops watching a flag.", "dream.flags.unwatch <key|*>")
	_register("dream.flags.watching", "_cmd_flags_watching", "Lists watched flags.", "dream.flags.watching")

	_register("dream.events.names", "_cmd_events_names", "Lists event-bus names with subscribers.", "dream.events.names")
	_register("dream.events.subscribers", "_cmd_events_subscribers", "Lists subscribers for an event.", "dream.events.subscribers <name>")
	_register("dream.events.tap", "_cmd_events_tap", "Starts/stops capturing published events.", "dream.events.tap <start|stop>")
	_register("dream.events.recent", "_cmd_events_recent", "Lists recent captured events.", "dream.events.recent [limit]")

	_register("dream.save.status", "_cmd_save_status", "Shows save-system status.", "dream.save.status")
	_register("dream.save.slots", "_cmd_save_slots", "Lists save slots.", "dream.save.slots")
	_register("dream.save.inspect", "_cmd_save_inspect", "Summarizes a save slot.", "dream.save.inspect <slot>")
	_register("dream.save.timeline", "_cmd_save_timeline", "Shows the flag timeline.", "dream.save.timeline")
	_register("dream.save.values-at", "_cmd_save_values_at", "Reads flags at a timeline step.", "dream.save.values-at <step>")
	_register("dream.save.verify", "_cmd_save_verify", "Verifies a save slot.", "dream.save.verify [slot]")
	_register("dream.save.replay", "_cmd_save_replay", "Checks replay determinism for a slot.", "dream.save.replay [slot]")

	_register("dream.ecs.status", "_cmd_ecs_status", "Shows registered ECS worlds.", "dream.ecs.status")
	_register("dream.ecs.worlds", "_cmd_ecs_worlds", "Lists registered ECS worlds.", "dream.ecs.worlds")
	_register("dream.ecs.query", "_cmd_ecs_query", "Queries a world by components/tags.", "dream.ecs.query <world> [--all a,b] [--any c] [--none d]")
	_register("dream.ecs.entities", "_cmd_ecs_entities", "Lists entities in a world.", "dream.ecs.entities <world> [--limit n]")
	_register("dream.ecs.entity", "_cmd_ecs_entity", "Shows one entity.", "dream.ecs.entity <world> <id|key>")
	_register("dream.ecs.component.get", "_cmd_ecs_component_get", "Reads an entity component.", "dream.ecs.component.get <world> <entity> <component>")
	_register("dream.ecs.systems", "_cmd_ecs_systems", "Lists world systems.", "dream.ecs.systems <world>")
	_register("dream.ecs.snapshot", "_cmd_ecs_snapshot", "Serializes a world.", "dream.ecs.snapshot <world>")
	_register("dream.ecs.watch", "_cmd_ecs_watch", "Watches a world component/field for changes.", "dream.ecs.watch <world> <component> [field]")
	_register("dream.ecs.unwatch", "_cmd_ecs_unwatch", "Removes an ECS watch by id or *.", "dream.ecs.unwatch <id|*>")
	_register("dream.ecs.watching", "_cmd_ecs_watching", "Lists active ECS watches.", "dream.ecs.watching")
	_register("dream.ecs.changes", "_cmd_ecs_changes", "Lists recent ECS watch hits.", "dream.ecs.changes [limit]")

	_register("dream.telemetry.status", "_cmd_telemetry_status", "Shows telemetry status.", "dream.telemetry.status")
	_register("dream.telemetry.snapshot", "_cmd_telemetry_snapshot", "Returns buffered telemetry samples.", "dream.telemetry.snapshot")
	_register("dream.telemetry.samples", "_cmd_telemetry_samples", "Returns recent telemetry samples without draining.", "dream.telemetry.samples [limit]")
	_register("dream.telemetry.report", "_cmd_telemetry_report", "Formats a telemetry summary.", "dream.telemetry.report")

	_register("dream.probe.status", "_cmd_probe_status", "Shows native probe availability.", "dream.probe.status")
	_register("dream.probe.memory", "_cmd_probe_memory", "Shows native memory/object counters.", "dream.probe.memory")
	_register("dream.probe.objects", "_cmd_probe_objects", "Lists live objects by class.", "dream.probe.objects [--class Node] [--offset n] [--limit n]")
	_register("dream.probe.object", "_cmd_probe_object", "Shows one live object by id.", "dream.probe.object <id>")


func _register(p_name: String, p_method: String, p_help: String, p_usage: String) -> void:
	if _console == null:
		return
	_console.call("register_command", p_name, Callable(self, p_method), p_help, p_usage, "XebugDream")


func _ok(p_command: String, p_message: String, p_data: Variant = null) -> Dictionary:
	var result: Dictionary = {"ok": true, "command": p_command, "message": p_message}
	if p_data != null:
		result["data"] = p_data
	return result


func _err(p_command: String, p_message: String) -> Dictionary:
	return {"ok": false, "command": p_command, "message": p_message}


# ── System commands ──────────────────────────────────────────────────


func _cmd_status(_args: PackedStringArray) -> Dictionary:
	var data: Dictionary = _systems.status()
	return _ok("dream.status", "DreamEngine %s | flags=%d events=%d slots=%d worlds=%d" % [
		String(data.get("version", "?")),
		int(data.get("flags", 0)),
		int(data.get("events", 0)),
		int(data.get("slots", 0)),
		int(data.get("worlds", 0)),
	], data)


func _cmd_capabilities(_args: PackedStringArray) -> Dictionary:
	var caps: PackedStringArray = capabilities.duplicate()
	return _ok("dream.capabilities", "DreamEngine capabilities: %s" % ", ".join(caps), {"capabilities": caps})


func _cmd_doctor(_args: PackedStringArray) -> Dictionary:
	var checks: Array[Dictionary] = _systems.doctor()
	var lines: PackedStringArray = PackedStringArray()
	var failures: int = 0
	for check: Dictionary in checks:
		var ok: bool = bool(check.get("ok", false))
		if not ok:
			failures += 1
		lines.append("%s %s: %s" % ["OK" if ok else "FAIL", check.get("id", "?"), check.get("message", "")])
	return _ok("dream.doctor", "Doctor: %d check(s), %d failure(s)\n%s" % [checks.size(), failures, "\n".join(lines)], {"checks": checks})


func _cmd_plugins(_args: PackedStringArray) -> Dictionary:
	var plugins: Array[Dictionary] = _systems.plugins()
	var lines: PackedStringArray = PackedStringArray()
	for plugin: Dictionary in plugins:
		lines.append("  %s v%s [%s]" % [plugin.get("id", "?"), plugin.get("version", "?"), plugin.get("state", "?")])
	return _ok("dream.plugins", "Plugins (%d):\n%s" % [plugins.size(), "\n".join(lines)], {"plugins": plugins})


func _cmd_report(_args: PackedStringArray) -> Dictionary:
	var report: Dictionary = _systems.report()
	return _ok("dream.report", "Report: flags=%d events=%d slots=%d worlds=%d" % [
		int(report.get("flags", 0)), int(report.get("events", 0)),
		int(report.get("slots", 0)), int(report.get("worlds", 0)),
	], report)


# ── Flags ────────────────────────────────────────────────────────────


func _cmd_flags_list(args: PackedStringArray) -> Dictionary:
	var prefix: String = args[0] if not args.is_empty() else ""
	var entries: Array[Dictionary] = _flags.list(prefix)
	var lines: PackedStringArray = PackedStringArray()
	for entry: Dictionary in entries:
		lines.append("  %s = %s" % [entry.get("key", "?"), entry.get("preview", "?")])
	return _ok("dream.flags.list", "Flags (%d):\n%s" % [entries.size(), "\n".join(lines)], {"flags": entries})


func _cmd_flags_get(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _err("dream.flags.get", "Usage: dream.flags.get <key>")
	var entry: Dictionary = _flags.get_value(args[0])
	if not bool(entry.get("exists", false)):
		return _err("dream.flags.get", "Flag not found: %s" % args[0])
	return _ok("dream.flags.get", "%s = %s" % [args[0], entry.get("preview", "?")], entry)


func _cmd_flags_snapshot(_args: PackedStringArray) -> Dictionary:
	var data: Dictionary = _flags.snapshot()
	return _ok("dream.flags.snapshot", "Flags snapshot: %d keys" % int(data.get("size", 0)), data)


func _cmd_flags_watch(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _err("dream.flags.watch", "Usage: dream.flags.watch <key>")
	var key: String = args[0]
	var ok: bool = _flags.watch(key, Callable(self, "_on_flag_changed"))
	if not ok:
		return _err("dream.flags.watch", "Could not watch flag: %s" % key)
	return _ok("dream.flags.watch", "Watching flag: %s" % key)


func _cmd_flags_unwatch(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _err("dream.flags.unwatch", "Usage: dream.flags.unwatch <key|*>")
	var removed: int = _flags.unwatch(args[0], Callable(self, "_on_flag_changed"))
	return _ok("dream.flags.unwatch", "Stopped watching %d flag(s)." % removed)


func _cmd_flags_watching(_args: PackedStringArray) -> Dictionary:
	var keys: PackedStringArray = _flags.watching()
	return _ok("dream.flags.watching", "Watching %d flag(s): %s" % [keys.size(), ", ".join(keys)], {"flags": keys})


func _on_flag_changed(key: String, old: Variant, new: Variant, source: StringName) -> void:
	if _console != null:
		_console.call("append_output_line", "[DREAM] flag %s: %s -> %s (%s)" % [
			key, str(old), str(new), String(source)])


# ── Events ───────────────────────────────────────────────────────────


func _cmd_events_names(_args: PackedStringArray) -> Dictionary:
	var names: Array[Dictionary] = _events.names()
	var lines: PackedStringArray = PackedStringArray()
	for entry: Dictionary in names:
		lines.append("  %s (%d subscribers)" % [entry.get("name", "?"), int(entry.get("subscribers", 0))])
	return _ok("dream.events.names", "Event names (%d):\n%s" % [names.size(), "\n".join(lines)], {"events": names})


func _cmd_events_subscribers(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _err("dream.events.subscribers", "Usage: dream.events.subscribers <name>")
	var entries: Array[Dictionary] = _events.subscribers(args[0])
	return _ok("dream.events.subscribers", "%s: %d subscriber(s)" % [args[0], entries.size()], {"subscribers": entries})


func _cmd_events_tap(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _err("dream.events.tap", "Usage: dream.events.tap <start|stop>")
	var active: bool = args[0].to_lower() in ["start", "on", "true"]
	if not _events.set_tap(active):
		return _err("dream.events.tap", "Event bus unavailable.")
	return _ok("dream.events.tap", "Event tap %s." % ("started" if active else "stopped"))


func _cmd_events_recent(args: PackedStringArray) -> Dictionary:
	var limit: int = int(args[0]) if not args.is_empty() else 50
	var entries: Array[Dictionary] = _events.recent(limit)
	var lines: PackedStringArray = PackedStringArray()
	for entry: Dictionary in entries:
		lines.append("  %s delivered=%d frame=%d" % [
			String(entry.get("name", "?")),
			int(entry.get("delivered", 0)),
			int(entry.get("frame", 0)),
		])
	return _ok("dream.events.recent", "Recent events (%d):\n%s" % [entries.size(), "\n".join(lines)], {"events": entries})


# ── Save ─────────────────────────────────────────────────────────────


func _cmd_save_status(_args: PackedStringArray) -> Dictionary:
	var data: Dictionary = _save.status()
	return _ok("dream.save.status", "Save: namespaces=%d slots=%d log=%s" % [
		int(data.get("namespaces", 0)), int(data.get("slots", 0)),
		"yes" if bool(data.get("has_log", false)) else "no",
	], data)


func _cmd_save_slots(_args: PackedStringArray) -> Dictionary:
	var slots: Array[Dictionary] = _save.slots()
	var lines: PackedStringArray = PackedStringArray()
	for slot: Dictionary in slots:
		lines.append("  %s" % String(slot.get("slot", slot.get("path", "?"))))
	return _ok("dream.save.slots", "Save slots (%d):\n%s" % [slots.size(), "\n".join(lines)], {"slots": slots})


func _cmd_save_inspect(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _err("dream.save.inspect", "Usage: dream.save.inspect <slot>")
	var data: Dictionary = _save.inspect(args[0])
	if not bool(data.get("ok", false)):
		return _err("dream.save.inspect", String(data.get("message", "Could not inspect slot.")))
	return _ok("dream.save.inspect", "Slot %s: %d block(s)" % [args[0], int(data.get("blocks", 0))], data)


func _cmd_save_timeline(_args: PackedStringArray) -> Dictionary:
	var data: Dictionary = _save.timeline()
	if not bool(data.get("available", false)):
		return _err("dream.save.timeline", "No DreamSaveLog is bound to the save manager.")
	return _ok("dream.save.timeline", "Timeline: %d step(s)" % int(data.get("steps", 0)), data)


func _cmd_save_values_at(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _err("dream.save.values-at", "Usage: dream.save.values-at <step>")
	var data: Dictionary = _save.values_at(int(args[0]))
	if not bool(data.get("available", false)):
		return _err("dream.save.values-at", "No DreamSaveLog is bound to the save manager.")
	return _ok("dream.save.values-at", "Values at step %d: %d key(s)" % [int(args[0]), int(data.get("count", 0))], data)


func _cmd_save_verify(args: PackedStringArray) -> Dictionary:
	var slot: String = args[0] if not args.is_empty() else ""
	var data: Dictionary = _save.verify(slot)
	return _ok("dream.save.verify", "Verify: %s" % String(data.get("message", "?")), data)


func _cmd_save_replay(args: PackedStringArray) -> Dictionary:
	var slot: String = args[0] if not args.is_empty() else ""
	var data: Dictionary = _save.replay(slot)
	return _ok("dream.save.replay", "Replay: %s" % String(data.get("message", "?")), data)


# ── ECS ──────────────────────────────────────────────────────────────


func _cmd_ecs_status(_args: PackedStringArray) -> Dictionary:
	var data: Dictionary = _ecs.status()
	return _ok("dream.ecs.status", "ECS: %d world(s) registered" % int(data.get("world_count", 0)), data)


func _cmd_ecs_worlds(_args: PackedStringArray) -> Dictionary:
	var worlds: Array[Dictionary] = _ecs.worlds()
	var lines: PackedStringArray = PackedStringArray()
	for world: Dictionary in worlds:
		lines.append("  %s: entities=%d store=%s systems=%d" % [
			world.get("name", "?"), int(world.get("entities", 0)),
			world.get("store", "?"), int(world.get("systems", 0)),
		])
	return _ok("dream.ecs.worlds", "Worlds (%d):\n%s" % [worlds.size(), "\n".join(lines)], {"worlds": worlds})


func _cmd_ecs_query(args: PackedStringArray) -> Dictionary:
	var parsed: Dictionary = _parse_flags(args)
	var positional: PackedStringArray = parsed.get("pos", PackedStringArray())
	var flags: Dictionary = parsed.get("flags", {})
	if positional.is_empty():
		return _err("dream.ecs.query", "Usage: dream.ecs.query <world> [--all a,b] [--any c] [--none d]")
	var data: Dictionary = _ecs.query(
		positional[0],
		_split_csv(String(flags.get("--all", ""))),
		_split_csv(String(flags.get("--any", ""))),
		_split_csv(String(flags.get("--none", ""))))
	if not bool(data.get("ok", false)):
		return _err("dream.ecs.query", String(data.get("message", "Query failed.")))
	return _ok("dream.ecs.query", "Query: %d entities" % int(data.get("count", 0)), data)


func _cmd_ecs_entities(args: PackedStringArray) -> Dictionary:
	var parsed: Dictionary = _parse_flags(args)
	var positional: PackedStringArray = parsed.get("pos", PackedStringArray())
	var flags: Dictionary = parsed.get("flags", {})
	if positional.is_empty():
		return _err("dream.ecs.entities", "Usage: dream.ecs.entities <world> [--limit n]")
	var data: Dictionary = _ecs.entities(positional[0], int(flags.get("--limit", "0")))
	if not bool(data.get("ok", false)):
		return _err("dream.ecs.entities", String(data.get("message", "World not found.")))
	return _ok("dream.ecs.entities", "Entities: %d" % int(data.get("count", 0)), data)


func _cmd_ecs_entity(args: PackedStringArray) -> Dictionary:
	if args.size() < 2:
		return _err("dream.ecs.entity", "Usage: dream.ecs.entity <world> <id|key>")
	var data: Dictionary = _ecs.entity(args[0], args[1])
	if not bool(data.get("ok", false)):
		return _err("dream.ecs.entity", String(data.get("message", "Entity not found.")))
	return _ok("dream.ecs.entity", "Entity %s" % args[1], data)


func _cmd_ecs_component_get(args: PackedStringArray) -> Dictionary:
	if args.size() < 3:
		return _err("dream.ecs.component.get", "Usage: dream.ecs.component.get <world> <entity> <component>")
	var data: Dictionary = _ecs.component_get(args[0], args[1], args[2])
	if not bool(data.get("ok", false)):
		return _err("dream.ecs.component.get", String(data.get("message", "Component not found.")))
	return _ok("dream.ecs.component.get", "Component %s" % args[2], data)


func _cmd_ecs_systems(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _err("dream.ecs.systems", "Usage: dream.ecs.systems <world>")
	var data: Dictionary = _ecs.systems(args[0])
	if not bool(data.get("ok", false)):
		return _err("dream.ecs.systems", String(data.get("message", "World not found.")))
	return _ok("dream.ecs.systems", "Systems: %d" % int(data.get("count", 0)), data)


func _cmd_ecs_snapshot(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _err("dream.ecs.snapshot", "Usage: dream.ecs.snapshot <world>")
	var data: Dictionary = _ecs.snapshot(args[0])
	if not bool(data.get("ok", false)):
		return _err("dream.ecs.snapshot", String(data.get("message", "World not found.")))
	return _ok("dream.ecs.snapshot", "World snapshot captured", data)


func _cmd_ecs_watch(args: PackedStringArray) -> Dictionary:
	if args.size() < 2:
		return _err("dream.ecs.watch", "Usage: dream.ecs.watch <world> <component> [field]")
	var field: String = args[2] if args.size() > 2 else ""
	var watch_id: int = _ecs.watch(args[0], args[1], field)
	if watch_id < 0:
		return _err("dream.ecs.watch", "Unknown world: %s" % args[0])
	var suffix: String = "" if field.is_empty() else "." + field
	return _ok("dream.ecs.watch", "Watching %s.%s%s (id #%d)." % [
		args[0], args[1], suffix, watch_id], {"id": watch_id})


func _cmd_ecs_unwatch(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _err("dream.ecs.unwatch", "Usage: dream.ecs.unwatch <id|*>")
	var removed: int = _ecs.unwatch(args[0])
	return _ok("dream.ecs.unwatch", "Removed %d ECS watch(es)." % removed, {"removed": removed})


func _cmd_ecs_watching(_args: PackedStringArray) -> Dictionary:
	var specs: Array[Dictionary] = _ecs.watching()
	var lines: PackedStringArray = PackedStringArray()
	for spec: Dictionary in specs:
		lines.append("  #%d %s.%s%s hits=%d" % [
			int(spec.get("id", 0)), String(spec.get("world", "?")),
			String(spec.get("component", "?")),
			"" if String(spec.get("field", "")).is_empty() else "." + String(spec.get("field", "")),
			int(spec.get("hits", 0)),
		])
	return _ok("dream.ecs.watching", "ECS watches (%d):\n%s" % [specs.size(), "\n".join(lines)], {"watches": specs})


func _cmd_ecs_changes(args: PackedStringArray) -> Dictionary:
	var limit: int = int(args[0]) if not args.is_empty() else 50
	var hits: Array[Dictionary] = _ecs.changes(limit)
	var lines: PackedStringArray = PackedStringArray()
	for hit: Dictionary in hits:
		lines.append("  %s %s=%s entity=%s frame=%d" % [
			str(hit.get("world", "?")), str(hit.get("component", "?")),
			str(hit.get("kind", "?")), str(hit.get("entity_id", -1)),
			int(hit.get("frame", 0)),
		])
	return _ok("dream.ecs.changes", "ECS changes (%d):\n%s" % [hits.size(), "\n".join(lines)], {"changes": hits})


# ── Telemetry ────────────────────────────────────────────────────────


func _cmd_telemetry_status(_args: PackedStringArray) -> Dictionary:
	var data: Dictionary = _telemetry.status()
	return _ok("dream.telemetry.status", "Telemetry: samples=%d overflow=%d available=%s" % [
		int(data.get("samples", 0)), int(data.get("overflow", 0)),
		"yes" if bool(data.get("available", false)) else "no",
	], data)


func _cmd_telemetry_snapshot(_args: PackedStringArray) -> Dictionary:
	var data: Dictionary = _telemetry.snapshot()
	return _ok("dream.telemetry.snapshot", "Telemetry samples: %d" % int(data.get("count", 0)), data)


func _cmd_telemetry_report(_args: PackedStringArray) -> Dictionary:
	var data: Dictionary = _telemetry.report()
	return _ok("dream.telemetry.report", String(data.get("message", "Telemetry report")), data)


func _cmd_telemetry_samples(args: PackedStringArray) -> Dictionary:
	var limit: int = int(args[0]) if not args.is_empty() else 200
	var samples: Array[Dictionary] = _telemetry.samples(limit)
	return _ok("dream.telemetry.samples", "Telemetry samples: %d" % samples.size(), {"samples": samples})


# ── Native probe ─────────────────────────────────────────────────────


func _cmd_probe_status(_args: PackedStringArray) -> Dictionary:
	var available: bool = _probe.available()
	return _ok("dream.probe.status", "Native probe: %s" % ("available" if available else "unavailable"), {"available": available})


func _cmd_probe_memory(_args: PackedStringArray) -> Dictionary:
	var data: Dictionary = _probe.memory()
	if not bool(data.get("available", false)):
		return _err("dream.probe.memory", "Native probe unavailable (DreamDebugServer not built).")
	return _ok("dream.probe.memory", "Objects=%d static_memory=%d peak=%d" % [
		int(data.get("objects", 0)), int(data.get("static_memory", 0)),
		int(data.get("static_memory_peak", 0))], data)


func _cmd_probe_objects(args: PackedStringArray) -> Dictionary:
	if not _probe.available():
		return _err("dream.probe.objects", "Native probe unavailable (DreamDebugServer not built).")
	var parsed: Dictionary = _parse_flags(args)
	var flags: Dictionary = parsed.get("flags", {})
	var class_filter: String = String(flags.get("--class", ""))
	var offset: int = int(flags.get("--offset", "0"))
	var limit: int = int(flags.get("--limit", "50"))
	var entries: Array[Dictionary] = _probe.objects(class_filter, offset, limit)
	var lines: PackedStringArray = PackedStringArray()
	for entry: Dictionary in entries:
		lines.append("  #%d %s %s" % [
			int(entry.get("id", 0)), String(entry.get("class", "?")),
			String(entry.get("path", ""))])
	return _ok("dream.probe.objects", "Objects (%d):\n%s" % [entries.size(), "\n".join(lines)], {"objects": entries})


func _cmd_probe_object(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return _err("dream.probe.object", "Usage: dream.probe.object <id>")
	if not _probe.available():
		return _err("dream.probe.object", "Native probe unavailable (DreamDebugServer not built).")
	var data: Dictionary = _probe.object_info(int(args[0]))
	if data.is_empty():
		return _err("dream.probe.object", "Object not found: %s" % args[0])
	return _ok("dream.probe.object", "%s (%s)" % [
		String(data.get("class", "?")), String(data.get("path", ""))], data)


# ── Helpers ──────────────────────────────────────────────────────────


func _parse_flags(args: PackedStringArray) -> Dictionary:
	var positional: PackedStringArray = PackedStringArray()
	var flags: Dictionary = {}
	var i: int = 0
	while i < args.size():
		var token: String = args[i]
		if token.begins_with("--"):
			if i + 1 < args.size() and not args[i + 1].begins_with("--"):
				flags[token] = args[i + 1]
				i += 2
			else:
				flags[token] = true
				i += 1
		else:
			positional.append(token)
			i += 1
	return {"pos": positional, "flags": flags}


func _split_csv(text: String) -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	for part: String in text.split(",", false):
		var trimmed: String = part.strip_edges()
		if not trimmed.is_empty():
			result.append(trimmed)
	return result
