## Real-time performance overlay companion for Xebug.
##
## [XebugProfiler] is a lazy singleton that provides a semi-transparent HUD overlay
## showing live FPS, frame time, memory, node count, and more. It refreshes every
## frame using [method _process] and registers three commands with [XebugConsole]:
## [code]profiler.toggle[/code], [code]profiler.snapshot[/code], and [code]profiler.mode[/code].
class_name XebugProfiler
extends XebugModule

## Emitted when the profiler overlay opens.
signal profiler_opened()
## Emitted when the profiler overlay closes.
signal profiler_closed()
## Emitted when a snapshot is captured.
signal snapshot_captured(data: Dictionary)


func _init() -> void:
	module_name = "XebugProfiler"
	module_version = "1.0.0"
	module_author = "Xebug"
	module_description = "Real-time performance overlay showing FPS, frame time, memory, and node counts."

const PROFILER_LAYER_DEFAULT: int = 302
const FPS_THRESHOLD_DEFAULT: int = 30
const FPS_THRESHOLD_FRAMES: int = 3

var _profiler_layer_value: int = PROFILER_LAYER_DEFAULT

static var _instance_ref: XebugProfiler = null
static var _instantiation_in_progress: bool = false

var _profiler_layer: CanvasLayer = null
var _profiler_panel: PanelContainer = null
var _display_label: RichTextLabel = null

var _profiler_open: bool = false
var _display_mode: String = "normal"  # minimal, normal, full
var _fps_threshold: int = FPS_THRESHOLD_DEFAULT
var _low_fps_count: int = 0
var _alert_active: bool = false

var _frame_time_history: PackedFloat32Array = PackedFloat32Array()
var _fps_history: PackedFloat32Array = PackedFloat32Array()
const HISTORY_SIZE: int = 60  # 1 second at 60 fps

var _last_frame_time: float = 0.0
var _last_physics_time: float = 0.0


static func instance():
	var live_instance = peek_instance()
	if live_instance != null:
		return live_instance

	if _instantiation_in_progress:
		return null

	var scene_tree: SceneTree = Engine.get_main_loop() as SceneTree
	if scene_tree == null or scene_tree.root == null:
		return null

	_instantiation_in_progress = true
	var self_script: GDScript = load("res://addons/xebug_command_console/xebug_profiler.gd")
	var new_instance = self_script.new()
	new_instance.name = "XebugProfiler"
	_instance_ref = new_instance
	scene_tree.root.add_child(new_instance)
	if _instantiation_in_progress:
		_instantiation_in_progress = false
	return peek_instance()


static func peek_instance():
	if _instance_ref != null and is_instance_valid(_instance_ref):
		return _instance_ref
	_instance_ref = null
	return null


func _ready() -> void:
	_instance_ref = self
	super._ready()
	_instantiation_in_progress = false


func _exit_tree() -> void:
	if _instance_ref == self:
		_instance_ref = null
	_instantiation_in_progress = false
	super._exit_tree()


func _register_commands() -> void:
	register_command("profiler.toggle", Callable(self, "_cmd_toggle"),
		"Shows or hides the performance overlay.",
		"profiler.toggle")
	register_command("profiler.snapshot", Callable(self, "_cmd_snapshot"),
		"Captures current performance metrics to the console.",
		"profiler.snapshot")
	register_command("profiler.mode", Callable(self, "_cmd_mode"),
		"Sets overlay verbosity: minimal, normal, or full.",
		"profiler.mode <minimal|normal|full>")
	register_command("profiler.threshold", Callable(self, "_cmd_threshold"),
		"Sets FPS alert threshold (0 to disable).",
		"profiler.threshold <fps>")


func _cmd_toggle(_args: PackedStringArray) -> Dictionary:
	_set_profiler_open(not _profiler_open)
	var status: String = "opened" if _profiler_open else "closed"
	return {"ok": true, "command": "profiler.toggle", "message": "Profiler %s." % status}


func _cmd_snapshot(_args: PackedStringArray) -> Dictionary:
	if not _profiler_open:
		return {"ok": true, "command": "profiler.snapshot", "message": _gather_metrics_text()}
	var data: Dictionary = _gather_metrics_dict()
	var lines: PackedStringArray = PackedStringArray()
	lines.append("FPS: %d" % data.get("fps", 0))
	lines.append("Frame time: %.2f ms" % data.get("frame_time_ms", 0.0))
	lines.append("Physics time: %.2f ms" % data.get("physics_time_ms", 0.0))
	lines.append("Memory: %s MB" % data.get("memory_mb", "N/A"))
	lines.append("Nodes: %d" % data.get("node_count", 0))
	lines.append("Resources: %d" % data.get("resource_count", 0))
	if data.has("draw_calls"):
		lines.append("Draw calls: %d" % data.get("draw_calls", 0))
	if data.has("video_mem_mb"):
		lines.append("Video memory: %s MB" % data.get("video_mem_mb", "N/A"))
	snapshot_captured.emit(data)
	return {"ok": true, "command": "profiler.snapshot", "message": "\n".join(lines)}


func _cmd_mode(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "command": "profiler.mode", "message": "Usage: profiler.mode <minimal|normal|full>. Current: %s" % _display_mode}
	var mode: String = args[0].to_lower()
	if mode not in ["minimal", "normal", "full"]:
		return {"ok": false, "command": "profiler.mode", "message": "Invalid mode '%s'. Use minimal, normal, or full." % mode}
	_display_mode = mode
	return {"ok": true, "command": "profiler.mode", "message": "Profiler mode set to '%s'." % mode}


func _cmd_threshold(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		if _fps_threshold <= 0:
			return {"ok": true, "command": "profiler.threshold", "message": "FPS alert disabled."}
		return {"ok": true, "command": "profiler.threshold", "message": "Current threshold: %d FPS." % _fps_threshold}
	var value: int = args[0].to_int()
	if value < 0:
		return {"ok": false, "command": "profiler.threshold", "message": "Threshold must be >= 0."}
	_fps_threshold = value
	if value == 0:
		return {"ok": true, "command": "profiler.threshold", "message": "FPS alert disabled."}
	return {"ok": true, "command": "profiler.threshold", "message": "FPS threshold set to %d." % value}


func _build_ui() -> void:
	if _profiler_layer != null:
		return

	var root: Window = _get_scene_root()
	if root == null:
		return

	_profiler_layer = CanvasLayer.new()
	_profiler_layer.name = "XebugProfilerLayer"
	_profiler_layer.layer = _profiler_layer_value
	add_child(_profiler_layer)

	_profiler_panel = PanelContainer.new()
	_profiler_panel.name = "XebugProfilerPanel"
	_profiler_panel.visible = false
	_profiler_panel.anchor_left = 1.0
	_profiler_panel.anchor_right = 1.0
	_profiler_panel.offset_left = -260
	_profiler_panel.offset_right = -10
	_profiler_panel.anchor_top = 0.0
	_profiler_panel.anchor_bottom = 0.0
	_profiler_panel.offset_top = 10
	_profiler_panel.offset_bottom = 200
	_profiler_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_profiler_layer.add_child(_profiler_panel)

	_display_label = RichTextLabel.new()
	_display_label.name = "ProfilerDisplay"
	_display_label.bbcode_enabled = true
	_display_label.fit_content = true
	_display_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_display_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_display_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_profiler_panel.add_child(_display_label)


func _set_profiler_open(value: bool) -> void:
	if _profiler_open == value:
		return
	_profiler_open = value
	if _profiler_panel != null:
		_profiler_panel.visible = value
		set_process(value)
	if _profiler_open:
		profiler_opened.emit()
	else:
		_profiler_panel.custom_minimum_size = Vector2.ZERO
		profiler_closed.emit()


func _toggle_profiler() -> void:
	_set_profiler_open(not _profiler_open)


func _get_scene_root() -> Window:
	var scene_tree: SceneTree = Engine.get_main_loop() as SceneTree
	if scene_tree == null:
		return null
	return scene_tree.root


func _process(delta: float) -> void:
	if not _profiler_open:
		return

	var metrics: Dictionary = _gather_metrics_dict()
	var fps: int = metrics.get("fps", 0)
	var is_alert: bool = _check_alert(fps)

	var lines: PackedStringArray = PackedStringArray()

	if _display_mode == "minimal":
		lines.append("[b]FPS:[/b] %s" % _color_fps(fps, is_alert))
	else:
		lines.append("[b]FPS:[/b] %s  [b]Frame:[/b] %.2f ms" % [
			_color_fps(fps, is_alert),
			metrics.get("frame_time_ms", 0.0)
		])
		if _display_mode == "normal":
			lines.append("[b]Memory:[/b] %s MB  [b]Nodes:[/b] %d" % [
				metrics.get("memory_mb", "?"),
				metrics.get("node_count", 0)
			])
		else:
			lines.append("[b]Physics:[/b] %.2f ms  [b]Memory:[/b] %s MB" % [
				metrics.get("physics_time_ms", 0.0),
				metrics.get("memory_mb", "?")
			])
			lines.append("[b]Nodes:[/b] %d  [b]Resources:[/b] %d" % [
				metrics.get("node_count", 0),
				metrics.get("resource_count", 0)
			])
			lines.append("[b]Draw calls:[/b] %d  [b]Video mem:[/b] %s MB" % [
				metrics.get("draw_calls", 0),
				metrics.get("video_mem_mb", "?")
			])

	if _display_label != null:
		if is_alert:
			_display_label.text = "[color=red]" + "\n".join(lines) + "[/color]"
		else:
			_display_label.text = "\n".join(lines)

	_fps_history.append(fps)
	if _fps_history.size() > HISTORY_SIZE:
		_fps_history.remove_at(0)


func _gather_metrics_dict() -> Dictionary:
	var data: Dictionary = {}
	data["fps"] = Performance.get_monitor(Performance.TIME_FPS) as int

	var process_time: float = Performance.get_monitor(Performance.TIME_PROCESS)
	var physics_time: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	data["frame_time_ms"] = snapped(process_time * 1000.0, 0.01)
	data["physics_time_ms"] = snapped(physics_time * 1000.0, 0.01)

	var mem_static: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	data["memory_mb"] = snapped(mem_static / (1024.0 * 1024.0), 0.1)
	data["memory_bytes"] = mem_static

	data["node_count"] = Performance.get_monitor(Performance.OBJECT_NODE_COUNT) as int
	data["resource_count"] = Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT) as int
	data["orphan_count"] = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) as int
	data["object_count"] = Performance.get_monitor(Performance.OBJECT_COUNT) as int
	data["draw_calls"] = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME) as int

	var video_mem: float = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	data["video_mem_mb"] = snapped(video_mem / (1024.0 * 1024.0), 0.1)

	return data


func _gather_metrics_text() -> String:
	var d: Dictionary = _gather_metrics_dict()
	var lines: PackedStringArray = PackedStringArray()
	lines.append("FPS: %d" % d.get("fps", 0))
	lines.append("Frame time: %.2f ms" % d.get("frame_time_ms", 0.0))
	lines.append("Physics time: %.2f ms" % d.get("physics_time_ms", 0.0))
	lines.append("Memory: %s MB  (%d bytes)" % [d.get("memory_mb", "?"), d.get("memory_bytes", 0)])
	lines.append("Nodes: %d  |  Resources: %d  |  Orphans: %d" % [d.get("node_count", 0), d.get("resource_count", 0), d.get("orphan_count", 0)])
	lines.append("Objects: %d  |  Draw calls: %d" % [d.get("object_count", 0), d.get("draw_calls", 0)])
	lines.append("Video memory: %s MB" % d.get("video_mem_mb", "?"))
	return "\n".join(lines)


func _check_alert(fps: int) -> bool:
	if _fps_threshold <= 0:
		_low_fps_count = 0
		_alert_active = false
		return false
	if fps < _fps_threshold:
		_low_fps_count += 1
		if _low_fps_count >= FPS_THRESHOLD_FRAMES:
			if not _alert_active:
				_alert_active = true
				var console: XebugConsole = XebugConsole.peek_instance()
				if console != null:
					console.append_output_line("[color=red]Profiler alert: FPS dropped below %d for %d+ frames.[/color]" % [_fps_threshold, FPS_THRESHOLD_FRAMES])
			return true
	else:
		_low_fps_count = 0
		_alert_active = false
	return false


static func _color_fps(fps: int, alert: bool) -> String:
	if alert:
		return "[color=red]%d[/color]" % fps
	if fps >= 55:
		return "[color=green]%d[/color]" % fps
	if fps >= 30:
		return "[color=yellow]%d[/color]" % fps
	return "[color=orange]%d[/color]" % fps
