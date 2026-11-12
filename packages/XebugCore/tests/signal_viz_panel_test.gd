## Tests for [SignalVizPanel] toolbar wiring, summary, and detail output.
extends Node


const PANEL_PATH: String = "res://addons/xebug_command_console/scripts/signal_viz_panel.gd"


func _sample_scan() -> Dictionary:
	return {
		"files": [{
			"path": "res://a.gd",
			"type": "gdscript",
			"declared": [{"name": "tick", "line": 3, "params": ""}],
			"connections": [{
				"signal_name": "tick",
				"target_method": "_on_tick",
				"line": 7,
				"file": "res://a.gd"
			}],
			"emits": [{"signal_name": "tick", "line": 10}],
			"functions": []
		}]
	}


func _sample_report() -> Dictionary:
	return {
		"healthy": [{
			"signal_name": "tick",
			"declared_in": [{"file": "res://a.gd", "line": 3, "params": ""}]
		}],
		"orphaned": [],
		"broken": []
	}


func _sample_model() -> SignalVizModel:
	return SignalVizModel.from_scan(_sample_scan(), _sample_report())


func _new_panel() -> SignalVizPanel:
	var script: GDScript = load(PANEL_PATH) as GDScript
	if script == null:
		return null
	return script.new() as SignalVizPanel


func _find(parent: Node, node_name: String) -> Node:
	return parent.find_child(node_name, true, false)


func test_panel_exposes_canvas() -> Dictionary:
	var panel: SignalVizPanel = _new_panel()
	if panel == null:
		return {"ok": false, "message": "could not load panel script"}
	var canvas: SignalVizCanvas = panel.canvas()
	var check: bool = canvas != null and canvas is SignalVizCanvas
	panel.free()
	if not check:
		return {"ok": false, "message": "panel did not expose a SignalVizCanvas"}
	return {"ok": true, "message": "panel exposes a canvas"}


func test_set_filter_syncs_controls() -> Dictionary:
	var panel: SignalVizPanel = _new_panel()
	if panel == null:
		return {"ok": false, "message": "could not load panel script"}
	add_child(panel)
	var filter: SignalVizFilter = SignalVizFilter.new()
	filter.signal_query = "tick"
	filter.file_query = "tick"
	filter.show_declared = false
	filter.show_broken = false
	panel.set_filter(filter)
	var search: LineEdit = _find(panel, "SearchField") as LineEdit
	var declared_toggle: CheckButton = _find(panel, "DeclaredToggle") as CheckButton
	var broken_toggle: CheckButton = _find(panel, "BrokenToggle") as CheckButton
	var search_text: String = ""
	if search != null:
		search_text = search.text
	var declared_state: bool = true
	if declared_toggle != null:
		declared_state = declared_toggle.button_pressed
	var broken_state: bool = true
	if broken_toggle != null:
		broken_state = broken_toggle.button_pressed
	var same_filter: bool = panel.filter() == filter
	panel.free()
	if search_text != "tick":
		return {"ok": false, "message": "search field not synced: %s" % search_text}
	if declared_state or broken_state:
		return {"ok": false, "message": "toggle states not synced"}
	if not same_filter:
		return {"ok": false, "message": "filter object not stored"}
	return {"ok": true, "message": "set_filter syncs search and toggles"}


func test_set_model_updates_summary() -> Dictionary:
	var panel: SignalVizPanel = _new_panel()
	if panel == null:
		return {"ok": false, "message": "could not load panel script"}
	add_child(panel)
	var model: SignalVizModel = _sample_model()
	panel.set_model(model)
	var summary: Label = _find(panel, "SummaryLabel") as Label
	var summary_text: String = ""
	if summary != null:
		summary_text = summary.text
	var totals: Dictionary = model.summary()
	var expected_files: String = "%d files" % int(totals.get("files", 0))
	var expected_signals: String = "%d signals" % int(totals.get("signals", 0))
	var has_files: bool = summary_text.contains(expected_files)
	var has_signals: bool = summary_text.contains(expected_signals)
	panel.free()
	if not has_files:
		return {"ok": false, "message": "summary missing file count: %s" % summary_text}
	if not has_signals:
		return {"ok": false, "message": "summary missing signal count: %s" % summary_text}
	return {"ok": true, "message": "summary shows file and signal counts"}


func test_search_updates_queries() -> Dictionary:
	var panel: SignalVizPanel = _new_panel()
	if panel == null:
		return {"ok": false, "message": "could not load panel script"}
	add_child(panel)
	panel.set_filter(SignalVizFilter.new())
	var search: LineEdit = _find(panel, "SearchField") as LineEdit
	if search == null:
		panel.free()
		return {"ok": false, "message": "search field missing"}
	search.text = "tick"
	search.text_changed.emit("tick")
	var filter: SignalVizFilter = panel.filter()
	var signal_query: String = filter.signal_query
	var file_query: String = filter.file_query
	var has_query: bool = filter.has_query()
	var matches: bool = filter.matches_query("tick")
	var canvas_filter: SignalVizFilter = panel.canvas().filter()
	var canvas_synced: bool = canvas_filter == filter
	panel.free()
	if signal_query != "tick" or file_query != "tick":
		return {"ok": false, "message": "queries not set: %s / %s" % [signal_query, file_query]}
	if not has_query or not matches:
		return {"ok": false, "message": "query is not a spotlight"}
	if not canvas_synced:
		return {"ok": false, "message": "canvas filter not updated"}
	return {"ok": true, "message": "search sets both queries and spotlight"}


func test_rescan_button_emits_signal() -> Dictionary:
	var panel: SignalVizPanel = _new_panel()
	if panel == null:
		return {"ok": false, "message": "could not load panel script"}
	add_child(panel)
	var flags: Dictionary = {"requested": false}
	panel.rescan_requested.connect(func() -> void: flags["requested"] = true)
	var button: Button = _find(panel, "RescanButton") as Button
	if button == null:
		panel.free()
		return {"ok": false, "message": "RescanButton missing"}
	button.pressed.emit()
	var requested: bool = bool(flags.get("requested", false))
	panel.free()
	if not requested:
		return {"ok": false, "message": "rescan_requested was not emitted"}
	return {"ok": true, "message": "rescan button relays the request"}


func test_focus_updates_detail() -> Dictionary:
	var panel: SignalVizPanel = _new_panel()
	if panel == null:
		return {"ok": false, "message": "could not load panel script"}
	add_child(panel)
	panel.set_model(_sample_model())
	panel.focus_on("hub", "tick")
	var detail: RichTextLabel = _find(panel, "DetailLabel") as RichTextLabel
	var detail_text: String = ""
	if detail != null:
		detail_text = detail.text
	var has_name: bool = detail_text.contains("tick")
	var has_state: bool = detail_text.contains("State:")
	panel.free()
	if not has_name:
		return {"ok": false, "message": "detail missing signal name: %s" % detail_text}
	if not has_state:
		return {"ok": false, "message": "detail missing state row: %s" % detail_text}
	return {"ok": true, "message": "focus_on updates the detail pane"}


func test_split_view_has_tree_board_and_tabs() -> Dictionary:
	var panel: SignalVizPanel = _new_panel()
	if panel == null:
		return {"ok": false, "message": "could not load panel script"}
	add_child(panel)
	var tabs: TabContainer = _find(panel, "ViewTabs") as TabContainer
	var tree: SignalVizFileTree = panel.file_tree()
	var board: SignalVizBoard = panel.board()
	var has_nodes: bool = tabs != null and tree != null and board != null
	var has_accessors: bool = tree != null and board != null and panel.canvas() != null
	var default_tab: int = -1
	if tabs != null:
		default_tab = tabs.current_tab
	panel.free()
	if not has_nodes:
		return {"ok": false, "message": "split view is missing the tree, board, or tabs"}
	if not has_accessors:
		return {"ok": false, "message": "panel accessors are missing"}
	if default_tab != 0:
		return {"ok": false, "message": "signals tab is not the default"}
	return {"ok": true, "message": "split view exposes tree, board, and tabs"}


func test_focus_row_selects_tree_and_detail() -> Dictionary:
	var panel: SignalVizPanel = _new_panel()
	if panel == null:
		return {"ok": false, "message": "could not load panel script"}
	add_child(panel)
	panel.set_model(_sample_model())
	panel.focus_on("row", "res://a.gd")
	var selected: String = panel.file_tree().selected_path()
	var detail: RichTextLabel = _find(panel, "DetailLabel") as RichTextLabel
	var detail_text: String = detail.text if detail != null else ""
	panel.free()
	if selected != "res://a.gd":
		return {"ok": false, "message": "file tree selection was not synced: %s" % selected}
	if not detail_text.contains("res://a.gd"):
		return {"ok": false, "message": "file detail missing path: %s" % detail_text}
	return {"ok": true, "message": "row focus selects the tree and details the file"}


func test_focus_hub_selects_board_and_detail() -> Dictionary:
	var panel: SignalVizPanel = _new_panel()
	if panel == null:
		return {"ok": false, "message": "could not load panel script"}
	add_child(panel)
	panel.set_model(_sample_model())
	panel.focus_on("hub", "tick")
	var selected: String = panel.board().selected_signal()
	var detail: RichTextLabel = _find(panel, "DetailLabel") as RichTextLabel
	var detail_text: String = detail.text if detail != null else ""
	panel.free()
	if selected != "tick":
		return {"ok": false, "message": "board selection was not synced: %s" % selected}
	if not detail_text.contains("tick"):
		return {"ok": false, "message": "signal detail missing name: %s" % detail_text}
	return {"ok": true, "message": "hub focus selects the board and details the signal"}


func test_view_mode_switches_tabs() -> Dictionary:
	var panel: SignalVizPanel = _new_panel()
	if panel == null:
		return {"ok": false, "message": "could not load panel script"}
	add_child(panel)
	var tabs: TabContainer = _find(panel, "ViewTabs") as TabContainer
	panel.set_view_mode("graph")
	var graph_tab: int = tabs.current_tab if tabs != null else -1
	panel.set_view_mode("signals")
	var signals_tab: int = tabs.current_tab if tabs != null else -1
	panel.free()
	if graph_tab != 1 or signals_tab != 0:
		return {"ok": false, "message": "view mode did not switch tabs: %d / %d" % [graph_tab, signals_tab]}
	return {"ok": true, "message": "view mode switches between signals and graph"}


func test_file_activation_relays() -> Dictionary:
	var panel: SignalVizPanel = _new_panel()
	if panel == null:
		return {"ok": false, "message": "could not load panel script"}
	add_child(panel)
	var flags: Dictionary = {"path": ""}
	panel.file_activated.connect(func(path: String) -> void: flags["path"] = path)
	panel.file_tree().file_activated.emit("res://a.gd")
	var path: String = String(flags.get("path", ""))
	panel.free()
	if path != "res://a.gd":
		return {"ok": false, "message": "file activation was not relayed: %s" % path}
	return {"ok": true, "message": "file activation relays through the panel"}
