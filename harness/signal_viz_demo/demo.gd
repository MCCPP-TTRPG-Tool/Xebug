extends Control

const FIXTURES: String = "res://harness/signal_viz_demo/fixtures/"
const SIGNAL_NAME: StringName = &"changed"

var _cache: SignalScanCache = SignalScanCache.new()


func _ready() -> void:
	_cache.set_scope(FIXTURES)
	var model: SignalVizModel = _cache.get_snapshot()["model"]
	if "--check" in OS.get_cmdline_user_args():
		get_tree().quit(_check(model))
		return

	var panel: SignalVizPanel = SignalVizPanel.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.set_model(model)
	panel.rescan_requested.connect(func() -> void:
		panel.set_model(_cache.get_snapshot(true)["model"])
	)


func _check(model: SignalVizModel) -> int:
	var connected: Node = $Connected
	var orphaned: Node = $Orphaned
	if not connected.has_signal(SIGNAL_NAME) or not orphaned.has_signal(SIGNAL_NAME) \
			or connected.get_signal_connection_list(SIGNAL_NAME).size() != 1 \
			or not orphaned.get_signal_connection_list(SIGNAL_NAME).is_empty():
		printerr("Invalid fixture: expected one connected and one orphaned 'changed' signal.")
		return 2

	var states_by_file: Dictionary = {}
	var entries: int = 0
	for entry: Dictionary in model.signals():
		if entry["name"] != String(SIGNAL_NAME):
			continue
		entries += 1
		for declaration: Dictionary in entry["declarations"]:
			states_by_file[declaration["file"]] = entry["state"]

	var connected_state: String = states_by_file.get(FIXTURES + "connected.gd", "missing")
	var orphaned_state: String = states_by_file.get(FIXTURES + "orphaned.gd", "missing")
	print("changed: %d entries; connected.gd=%s; orphaned.gd=%s" % [
		entries, connected_state, orphaned_state
	])
	if entries != 2 or connected_state != SignalVizModel.STATE_HEALTHY \
			or orphaned_state != SignalVizModel.STATE_ORPHANED:
		printerr("Expected two entries: connected.gd healthy and orphaned.gd orphaned.")
		return 1
	return 0
