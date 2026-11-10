## Integration probe for XebugDream against a live DreamEngine addon.
##
## Run as the main scene of a scratch DreamEngine project. Prints CHECK lines and
## exits nonzero on failure. Used by tools/test_matrix.sh (dream-present).
extends Node


func _ready() -> void:
	var engine: Object = DreamEngine.instance()
	_check("engine", engine != null)
	if engine == null:
		get_tree().quit(1)
		return

	var flags: Object = engine.get("world_flags")
	flags.call("set_value", "xebug.probe", 7)
	flags.call("set_value", "xebug.name", "probe")

	var console: Node = load("res://addons/xebug_command_console/xebug_console.gd").new()
	get_tree().root.add_child.call_deferred(console)
	await get_tree().process_frame
	await get_tree().process_frame

	_check("provider", console.call("get_providers").size() >= 1)
	_check("command", bool(console.call("has_command", "dream.status")))
	_check("status", bool(console.call("execute_command", "dream.status").get("ok", false)))
	_check("capabilities", bool(console.call("execute_command", "dream.capabilities").get("ok", false)))
	_check("flags.list", String(console.call("execute_command", "dream.flags.list").get("message", "")).contains("xebug.probe"))
	_check("flags.get", String(console.call("execute_command", "dream.flags.get xebug.probe").get("message", "")).contains("7"))
	_check("events", bool(console.call("execute_command", "dream.events.names").get("ok", false)))
	_check("save", bool(console.call("execute_command", "dream.save.status").get("ok", false)))
	_check("ecs", bool(console.call("execute_command", "dream.ecs.status").get("ok", false)))
	_check("telemetry", bool(console.call("execute_command", "dream.telemetry.status").get("ok", false)))
	_check("doctor", bool(console.call("execute_command", "dream.doctor").get("ok", false)))
	_check("capability-list", _has_provider_capability(console))
	_check("debug-bridge-class", ClassDB.class_exists("DreamDebugBridge"))
	_check("debug-pump", String(console.call("execute_command", "debug.status").get("message", "")).contains("pump=yes"))

	var provider: Object = console.call("get_provider", "dream")
	var world_script: GDScript = load("res://addons/dream_engine/ecs/dream_entity_world.gd")
	var world: Object = world_script.new()
	provider.call("register_world", "main", world)
	var entity: Object = world.call("spawn", &"hero")
	world.call("set_component", entity, &"stats", {"hp": 10})
	console.call("execute_command", "dream.ecs.watch main stats hp")
	world.call("set_component", entity, &"stats", {"hp": 9})
	_check("ecs-watch", String(console.call("execute_command", "dream.ecs.watching").get("message", "")).contains("hits=1"))
	_check("ecs-changes", String(console.call("execute_command", "dream.ecs.changes").get("message", "")).contains("component_set"))

	console.call("execute_command", "dream.events.tap start")
	var bus: Object = engine.get("event_bus")
	bus.call("publish", &"xebug.probe.event", {"n": 1})
	_check("events-tap", String(console.call("execute_command", "dream.events.recent").get("message", "")).contains("xebug.probe.event"))
	console.call("execute_command", "dream.events.tap stop")

	var telemetry: Object = DreamTelemetry.instance()
	if telemetry != null:
		telemetry.call("record_gauge", "xebug.probe", 1.0)
	_check("telemetry-samples", String(console.call("execute_command", "dream.telemetry.samples").get("message", "")).contains("Telemetry samples:"))
	_check("probe-status", String(console.call("execute_command", "dream.probe.status").get("message", "")).contains("available"))
	_check("probe-objects", String(console.call("execute_command", "dream.probe.objects --class Node --limit 5").get("message", "")).contains("Objects ("))

	get_tree().quit(0)


func _has_provider_capability(p_console: Node) -> bool:
	var result: Dictionary = p_console.call("execute_command", "xebug.capabilities")
	var caps: Variant = result.get("capabilities", [])
	if not (caps is Array):
		return false
	for cap: Variant in caps:
		if String(cap) == "provider:dream":
			return true
	return false


func _check(p_name: String, p_ok: bool) -> void:
	print("CHECK %s: %s" % [p_name, "ok" if p_ok else "FAIL"])
