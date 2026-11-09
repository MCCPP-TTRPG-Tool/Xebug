## Runtime overlay host for the debug workspace.
##
## Lives on its own CanvasLayer (310) so it can sit above the console and
## companion tools. Uses PROCESS_MODE_ALWAYS so it remains interactive if a
## future engine backend pauses the scene tree.
class_name XebugDebugOverlay
extends CanvasLayer

const DEBUG_LAYER: int = 310

var _context: XebugDebugContext = null
var _workspace: XebugWorkspaceView = null


func _init(p_console: XebugConsole) -> void:
	layer = DEBUG_LAYER
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_context = XebugDebugContext.new(p_console)

	var root: Control = Control.new()
	root.name = "XebugDebugOverlayRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var blocker: ColorRect = ColorRect.new()
	blocker.color = Color(0.0, 0.0, 0.0, 0.25)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(blocker)

	_workspace = XebugWorkspaceView.new(_context, XebugWorkspaceView.HOST_OVERLAY)
	_workspace.anchor_left = 0.08
	_workspace.anchor_top = 0.06
	_workspace.anchor_right = 0.92
	_workspace.anchor_bottom = 0.94
	_workspace.close_requested.connect(close)
	root.add_child(_workspace)


## Opens the workspace.
func open() -> void:
	visible = true
	_workspace.refresh()


## Closes the workspace.
func close() -> void:
	visible = false


## Toggles the workspace.
func toggle() -> void:
	if visible:
		close()
	else:
		open()


## Returns true when the workspace is visible.
func is_open() -> bool:
	return visible


## Returns the workspace view.
func get_workspace() -> XebugWorkspaceView:
	return _workspace


## Returns the shared context.
func get_context() -> XebugDebugContext:
	return _context
