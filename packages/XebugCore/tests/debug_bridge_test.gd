## Tests for the optional DreamEngine pause-pump bridge.
##
## The standalone artifact runs on stock Godot, where the class is absent, so
## these tests skip cleanly. On a DreamEngine build they exercise the action map.
extends Node


func test_debug_bridge_actions() -> Dictionary:
	if not ClassDB.class_exists("DreamDebugBridge"):
		return {"ok": true, "message": "DreamDebugBridge not built (skipped)"}
	var bridge: Object = ClassDB.instantiate("DreamDebugBridge")
	if bridge == null:
		return {"ok": false, "message": "DreamDebugBridge did not instantiate"}
	bridge.call("request_action", "step_over")
	if int(bridge.call("take_action")) != 3:
		return {"ok": false, "message": "step_over did not map to action 3"}
	bridge.call("request_action", "continue")
	if int(bridge.call("take_action")) != 1:
		return {"ok": false, "message": "continue did not map to action 1"}
	if int(bridge.call("take_action")) != 0:
		return {"ok": false, "message": "take_action did not clear"}
	return {"ok": true, "message": "bridge action map works"}


func test_debug_bridge_state() -> Dictionary:
	if not ClassDB.class_exists("DreamDebugBridge"):
		return {"ok": true, "message": "DreamDebugBridge not built (skipped)"}
	var bridge: Object = ClassDB.instantiate("DreamDebugBridge")
	if bridge == null:
		return {"ok": false, "message": "DreamDebugBridge did not instantiate"}
	if bool(bridge.call("has_pump")):
		return {"ok": false, "message": "pump should not be set in this test"}
	if bool(bridge.call("is_paused")):
		return {"ok": false, "message": "bridge should not report paused"}
	return {"ok": true, "message": "bridge state is clean"}
