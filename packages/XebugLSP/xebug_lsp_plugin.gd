## EditorPlugin shell that wires together the LSP and Debug protocol clients.
##
## Manages client lifecycle, provides a Project > Tools submenu, persists
## breakpoints across editor sessions, and registers dock slots for the
## tool panels built in Stages 7–8.
##
## [b]Auto-starts:[/b] LSP client on plugin enable (port 6005).
## [b]Manual start:[/b] Debug client (requires [code]--debug-server[/code] flag).
@tool
extends EditorPlugin

# ------------------------------------------------------------------ constants

const PLUGIN_MENU_NAME: String = "Xebug LSP/Debug"
const BREAKPOINTS_FILE: String = "res://.xebug_breakpoints.json"

# Menu item IDs.
const MENU_CONNECT_LSP: int = 100
const MENU_CONNECT_DEBUG: int = 101
const MENU_SYMBOL_BROWSER: int = 200
const MENU_DIAGNOSTICS: int = 201
const MENU_BREAKPOINTS: int = 300
const MENU_DEBUGGER: int = 301
const MENU_INSTRUCTIONS: int = 400

# ------------------------------------------------------------------ member variables

## LSP client wrapping port 6005.  Created and connected in [_enter_tree].
var _lsp_client: XebugLspClient = null

## Debug client wrapping port 6006.  Created on-demand when the user
## chooses to connect from the menu.
var _debug_client: XebugDebugClient = null

## Submenu registered under Project > Tools.
var _submenu: PopupMenu = null

## [code]true[/code] while the LSP client is initialized and ready.
var _lsp_ready: bool = false

## [code]true[/code] while a debug session is active.
var _debug_session_active: bool = false

## Symbol browser dock panel (Stage 7).
var _symbol_browser: XebugSymbolBrowser = null

## Diagnostics dock panel (Stage 7).
var _diagnostics_panel: XebugDiagnosticsPanel = null

## Breakpoints dock panel (Stage 8).
var _breakpoints_panel: XebugBreakpointsPanel = null

## Debugger dock panel (Stage 8).
var _debugger_panel: XebugDebuggerPanel = null

## ID of the most recent execution-control or stack-dump request.
var _last_step_request_id: int = -1

## ID of the most recent variable-inspection request.
var _last_variable_request_id: int = -1


# ------------------------------------------------------------------ lifecycle

func _enter_tree() -> void:
	_build_submenu()
	_create_lsp_client()
	_create_panels()
	_create_debug_panels()


func _exit_tree() -> void:
	_save_breakpoints()
	_remove_debug_panels()
	_remove_panels()
	_disconnect_lsp()
	_disconnect_debug()
	_remove_submenu()


# ------------------------------------------------------------------ panel management

func _create_panels() -> void:
	_symbol_browser = XebugSymbolBrowser.new()
	_symbol_browser.name = "XebugSymbolBrowser"
	_symbol_browser.open_file_requested.connect(_on_open_file_requested)
	_symbol_browser.refresh_requested.connect(_refresh_symbols_for_current_file)
	add_control_to_bottom_panel(_symbol_browser, "Symbols")

	_diagnostics_panel = XebugDiagnosticsPanel.new()
	_diagnostics_panel.name = "XebugDiagnosticsPanel"
	_diagnostics_panel.open_file_requested.connect(_on_open_file_requested)
	add_control_to_bottom_panel(_diagnostics_panel, "Diagnostics")


func _remove_panels() -> void:
	if _symbol_browser != null and is_instance_valid(_symbol_browser):
		remove_control_from_bottom_panel(_symbol_browser)
		_symbol_browser.queue_free()
		_symbol_browser = null
	if _diagnostics_panel != null and is_instance_valid(_diagnostics_panel):
		remove_control_from_bottom_panel(_diagnostics_panel)
		_diagnostics_panel.queue_free()
		_diagnostics_panel = null


func _create_debug_panels() -> void:
	_breakpoints_panel = XebugBreakpointsPanel.new()
	_breakpoints_panel.name = "XebugBreakpointsPanel"
	_breakpoints_panel.open_file_requested.connect(_on_open_file_requested)
	_breakpoints_panel.breakpoint_added.connect(_on_breakpoint_added)
	_breakpoints_panel.breakpoint_removed.connect(_on_breakpoint_removed)
	_breakpoints_panel.breakpoint_toggled.connect(_on_breakpoint_toggled)
	_breakpoints_panel.clear_all_requested.connect(_on_breakpoints_clear_all)
	add_control_to_bottom_panel(_breakpoints_panel, "Breakpoints")

	_debugger_panel = XebugDebuggerPanel.new()
	_debugger_panel.name = "XebugDebuggerPanel"
	_debugger_panel.continue_pressed.connect(_on_debugger_continue)
	_debugger_panel.step_over_pressed.connect(_on_debugger_step_over)
	_debugger_panel.step_into_pressed.connect(_on_debugger_step_into)
	_debugger_panel.step_out_pressed.connect(_on_debugger_step_out)
	_debugger_panel.pause_pressed.connect(_on_debugger_pause)
	_debugger_panel.stack_frame_selected.connect(_on_stack_frame_selected)
	add_control_to_bottom_panel(_debugger_panel, "Debugger")


func _remove_debug_panels() -> void:
	if _breakpoints_panel != null and is_instance_valid(_breakpoints_panel):
		remove_control_from_bottom_panel(_breakpoints_panel)
		_breakpoints_panel.queue_free()
		_breakpoints_panel = null
	if _debugger_panel != null and is_instance_valid(_debugger_panel):
		remove_control_from_bottom_panel(_debugger_panel)
		_debugger_panel.queue_free()
		_debugger_panel = null


# ------------------------------------------------------------------ submenu

func _build_submenu() -> void:
	_submenu = PopupMenu.new()
	_submenu.name = "XebugLspSubmenu"
	_submenu.id_pressed.connect(_on_submenu_id_pressed)

	_refresh_submenu_items()

	add_tool_submenu_item(PLUGIN_MENU_NAME, _submenu)


func _remove_submenu() -> void:
	remove_tool_menu_item(PLUGIN_MENU_NAME)
	if _submenu != null:
		if _submenu.id_pressed.is_connected(_on_submenu_id_pressed):
			_submenu.id_pressed.disconnect(_on_submenu_id_pressed)
		_submenu.queue_free()
		_submenu = null


## Rebuilds all menu items to reflect current connection state.
func _refresh_submenu_items() -> void:
	if _submenu == null:
		return
	_submenu.clear()

	# LSP item.
	var lsp_label: String = "LSP Client"
	if _lsp_client != null and _lsp_client.is_ready():
		lsp_label += "  (connected)"
	elif _lsp_client != null:
		lsp_label += "  (connecting...)"
	_submenu.add_item(lsp_label, MENU_CONNECT_LSP)
	_submenu.set_item_disabled(_submenu.get_item_count() - 1, true)

	# Debug item.
	var debug_label: String = "Debug Client"
	if _debug_session_active:
		debug_label += "  (session active)"
	elif _debug_client != null and _debug_client.is_endpoint_connected():
		debug_label += "  (connected)"
	elif _debug_client != null:
		debug_label += "  (connecting...)"
	else:
		debug_label += "  (click to connect)"
	_submenu.add_item(debug_label, MENU_CONNECT_DEBUG)

	_submenu.add_separator()

	# Symbol Browser.
	_submenu.add_item("Symbol Browser", MENU_SYMBOL_BROWSER)
	_submenu.set_item_disabled(_submenu.get_item_count() - 1, not _lsp_ready)

	# Diagnostics Panel.
	_submenu.add_item("Diagnostics Panel", MENU_DIAGNOSTICS)
	_submenu.set_item_disabled(_submenu.get_item_count() - 1, not _lsp_ready)

	_submenu.add_separator()

	# Breakpoints Panel.
	var bp_disabled: bool = _debug_client == null or not _debug_client.is_endpoint_connected()
	_submenu.add_item("Breakpoints Panel", MENU_BREAKPOINTS)
	_submenu.set_item_disabled(_submenu.get_item_count() - 1, bp_disabled)

	# Debugger Panel.
	_submenu.add_item("Debugger Panel", MENU_DEBUGGER)
	_submenu.set_item_disabled(_submenu.get_item_count() - 1, bp_disabled)

	_submenu.add_separator()

	_submenu.add_item("Setup Instructions...", MENU_INSTRUCTIONS)


func _on_submenu_id_pressed(id: int) -> void:
	match id:
		MENU_CONNECT_LSP:
			_toggle_lsp()
		MENU_CONNECT_DEBUG:
			_toggle_debug()
		MENU_SYMBOL_BROWSER:
			_on_open_symbol_browser()
		MENU_DIAGNOSTICS:
			_on_open_diagnostics()
		MENU_BREAKPOINTS:
			_on_open_breakpoints()
		MENU_DEBUGGER:
			_on_open_debugger()
		MENU_INSTRUCTIONS:
			_show_setup_instructions()


# ------------------------------------------------------------------ LSP client management

func _create_lsp_client() -> void:
	if _lsp_client != null:
		return

	_lsp_client = XebugLspClient.new()
	_lsp_client.name = "XebugLspClient"
	add_child(_lsp_client)

	_lsp_client.initialized.connect(_on_lsp_initialized)
	_lsp_client.lsp_error.connect(_on_lsp_error)
	_lsp_client.diagnostics_received.connect(_on_diagnostics_received)
	_lsp_client.request_completed.connect(_on_lsp_request_completed)

	_lsp_client.connect_to_lsp()
	push_warning("XebugLSP: Connecting to LSP server on port %d ..." % XebugLspClient.LSP_PORT)


func _disconnect_lsp() -> void:
	if _lsp_client != null and is_instance_valid(_lsp_client):
		_lsp_client.shutdown()
		_lsp_client.queue_free()
		_lsp_client = null
	_lsp_ready = false


func _toggle_lsp() -> void:
	if _lsp_ready:
		_disconnect_lsp()
	else:
		_create_lsp_client()
	_refresh_submenu_items()


# ------------------------------------------------------------------ Debug client management

func _create_debug_client() -> void:
	if _debug_client != null:
		return

	_debug_client = XebugDebugClient.new()
	_debug_client.name = "XebugDebugClient"
	add_child(_debug_client)

	_debug_client.debug_session_started.connect(_on_debug_session_started)
	_debug_client.debug_session_ended.connect(_on_debug_session_ended)
	_debug_client.output_received.connect(_on_debug_output)
	_debug_client.debug_error.connect(_on_debug_error)
	_debug_client.request_completed.connect(_on_debug_request_completed)

	_debug_client.connect_to_debug()
	_load_breakpoints()
	_refresh_breakpoints_panel()
	push_warning("XebugLSP: Connecting to Debug server on port %d ..." % XebugDebugClient.DEBUG_PORT)


func _disconnect_debug() -> void:
	if _debug_client != null and is_instance_valid(_debug_client):
		_debug_client.shutdown()
		_debug_client.queue_free()
		_debug_client = null
	_debug_session_active = false


func _toggle_debug() -> void:
	if _debug_client != null:
		_disconnect_debug()
	else:
		_create_debug_client()
	_refresh_submenu_items()


# ------------------------------------------------------------------ LSP callbacks

func _on_lsp_initialized() -> void:
	_lsp_ready = true
	_refresh_submenu_items()
	push_warning("XebugLSP: LSP server ready.  %d capabilities loaded." % _lsp_client.get_capabilities().size())
	_refresh_symbols_for_current_file()


func _on_lsp_error(message: String) -> void:
	_lsp_ready = false
	_refresh_submenu_items()
	push_error("XebugLSP: LSP error - " + message)


func _on_diagnostics_received(uri: String, diagnostics: Array) -> void:
	if _diagnostics_panel != null and is_instance_valid(_diagnostics_panel):
		_diagnostics_panel.add_diagnostics(uri, diagnostics)


func _on_lsp_request_completed(id: int, result: Dictionary) -> void:
	if _symbol_browser != null and is_instance_valid(_symbol_browser):
		if id == _symbol_browser.get_pending_request_id():
			_symbol_browser.handle_symbol_response(result)


# ------------------------------------------------------------------ Debug callbacks

func _on_debug_session_started() -> void:
	_debug_session_active = true
	_refresh_submenu_items()
	if _debugger_panel != null:
		_debugger_panel.set_session_active(true)
	push_warning("XebugLSP: Debug session started.")


func _on_debug_session_ended() -> void:
	_debug_session_active = false
	_refresh_submenu_items()
	if _debugger_panel != null:
		_debugger_panel.set_session_active(false)
	push_warning("XebugLSP: Debug session ended.")


func _on_debug_output(text: String) -> void:
	if _debugger_panel != null and is_instance_valid(_debugger_panel):
		_debugger_panel.append_output(text)


func _on_debug_request_completed(id: int, result: Dictionary) -> void:
	if _debug_client == null:
		return

	if _last_step_request_id != -1 and id == _last_step_request_id:
		_last_step_request_id = _debug_client.get_stack_dump()
		return

	if _last_variable_request_id != -1 and id == _last_variable_request_id:
		if result.get("ok", false) and _debugger_panel != null:
			var var_result: Variant = result.get("result", [])
			if var_result is Array:
				_debugger_panel.update_variables(null, var_result as Array)
			elif var_result is Dictionary:
				var arr: Array = []
				arr.append(var_result)
				_debugger_panel.update_variables(null, arr)
		_last_variable_request_id = -1
		return

	# Stack dump response.
	if result.get("ok", false) and _debugger_panel != null:
		var stack: Variant = result.get("result", [])
		if stack is Array:
			_debugger_panel.update_stack(stack as Array)


func _on_debug_error(message: String) -> void:
	_disconnect_debug()
	_refresh_submenu_items()
	push_error("XebugLSP: Debug error - " + message)
	_show_debug_setup_hint()


# ------------------------------------------------------------------ Breakpoint persistence

func _save_breakpoints() -> void:
	if _debug_client == null or not is_instance_valid(_debug_client):
		return
	var bps: Array = _debug_client.get_tracked_breakpoints()
	var file: FileAccess = FileAccess.open(BREAKPOINTS_FILE, FileAccess.WRITE)
	if file == null:
		push_warning("XebugLSP: Could not write breakpoints to " + BREAKPOINTS_FILE)
		return
	file.store_string(JSON.stringify(bps, "\t"))
	file.close()


func _load_breakpoints() -> void:
	if _debug_client == null:
		return
	if not FileAccess.file_exists(BREAKPOINTS_FILE):
		return
	var file: FileAccess = FileAccess.open(BREAKPOINTS_FILE, FileAccess.READ)
	if file == null:
		return
	var data: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not data is Array:
		return
	for entry: Variant in (data as Array):
		if not entry is Dictionary:
			continue
		var bp: Dictionary = entry as Dictionary
		_debug_client.set_breakpoint(
			bp.get("file", "") as String,
			bp.get("line", 0) as int,
		)


# ------------------------------------------------------------------ Panel handlers (Stages 7–8)

func _on_open_symbol_browser() -> void:
	if _symbol_browser != null:
		make_bottom_panel_item_visible(_symbol_browser)
		_refresh_symbols_for_current_file()


func _on_open_diagnostics() -> void:
	if _diagnostics_panel != null:
		make_bottom_panel_item_visible(_diagnostics_panel)


func _on_open_breakpoints() -> void:
	if _breakpoints_panel != null:
		make_bottom_panel_item_visible(_breakpoints_panel)


func _on_open_debugger() -> void:
	if _debugger_panel != null:
		make_bottom_panel_item_visible(_debugger_panel)


## Navigates the script editor to [param file_path] at [param line].
func _on_open_file_requested(file_path: String, line: int) -> void:
	var resource: Resource = ResourceLoader.load(file_path)
	if resource != null and resource is Script:
		EditorInterface.edit_script(resource as Script, line, 0)


## Queries LSP for the current script's symbols and populates the browser.
func _refresh_symbols_for_current_file() -> void:
	if _lsp_client == null or not _lsp_client.is_ready():
		return
	if _symbol_browser == null:
		return
	var script_editor: ScriptEditor = EditorInterface.get_script_editor()
	if script_editor == null:
		return
	var current_script: Script = script_editor.get_current_script()
	if current_script == null:
		return
	var path: String = current_script.resource_path
	var text: String = current_script.source_code
	_symbol_browser.refresh(_lsp_client, path, text)


# ------------------------------------------------------------------ Breakpoint panel callbacks

func _on_breakpoint_added(file: String, line: int) -> void:
	if _debug_client != null and is_instance_valid(_debug_client):
		_debug_client.set_breakpoint(file, line)
		_refresh_breakpoints_panel()


func _on_breakpoint_removed(file: String, line: int) -> void:
	if _debug_client != null and is_instance_valid(_debug_client):
		_debug_client.remove_breakpoint(file, line)
		_refresh_breakpoints_panel()


func _on_breakpoint_toggled(file: String, line: int, enabled: bool) -> void:
	if _debug_client != null and is_instance_valid(_debug_client):
		if enabled:
			_debug_client.set_breakpoint(file, line)
		else:
			_debug_client.remove_breakpoint(file, line)
		_refresh_breakpoints_panel()


func _on_breakpoints_clear_all() -> void:
	if _debug_client != null and is_instance_valid(_debug_client):
		_debug_client.clear_breakpoints()
		_refresh_breakpoints_panel()


func _refresh_breakpoints_panel() -> void:
	if _breakpoints_panel == null or not is_instance_valid(_breakpoints_panel):
		return
	if _debug_client == null or not is_instance_valid(_debug_client):
		_breakpoints_panel.set_breakpoints([])
		return
	_breakpoints_panel.set_breakpoints(_debug_client.get_tracked_breakpoints())


# ------------------------------------------------------------------ Debugger panel callbacks

func _on_debugger_continue() -> void:
	if _debug_client != null and is_instance_valid(_debug_client):
		_last_step_request_id = _debug_client.continue_execution()


func _on_debugger_step_over() -> void:
	if _debug_client != null and is_instance_valid(_debug_client):
		_last_step_request_id = _debug_client.step_over()


func _on_debugger_step_into() -> void:
	if _debug_client != null and is_instance_valid(_debug_client):
		_last_step_request_id = _debug_client.step_into()


func _on_debugger_step_out() -> void:
	if _debug_client != null and is_instance_valid(_debug_client):
		_last_step_request_id = _debug_client.step_out()


func _on_debugger_pause() -> void:
	if _debug_client != null and is_instance_valid(_debug_client):
		_last_step_request_id = _debug_client.pause()


func _on_stack_frame_selected(frame_index: int) -> void:
	if _debug_client == null or not is_instance_valid(_debug_client):
		return
	_last_variable_request_id = _debug_client.get_variable("frame:%d" % frame_index)


# ------------------------------------------------------------------ Setup instructions

func _show_setup_instructions() -> void:
	var dialog: AcceptDialog = AcceptDialog.new()
	dialog.title = "Xebug LSP/Debug - Setup"
	dialog.ok_button_text = "OK"
	dialog.dialog_text = """LSP Server (port 6005)
  Starts automatically when the Godot editor is running.
  No additional setup required.

Debug Server (port 6006)
  Requires Godot to be launched with --debug-server:
    godot --editor --debug-server tcp://127.0.0.1:6006

  Or set in Editor Settings:
    Network > Debug > Remote Port = 6006

Breakpoints are persisted to:
  """ + BREAKPOINTS_FILE

	EditorInterface.get_base_control().add_child(dialog)
	dialog.close_requested.connect(dialog.queue_free)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.popup_centered(Vector2(480, 220))


func _show_debug_setup_hint() -> void:
	push_warning("XebugLSP: Debug server on port %d not available." % XebugDebugClient.DEBUG_PORT)
	push_warning("  Launch Godot with: --editor --debug-server tcp://127.0.0.1:%d" % XebugDebugClient.DEBUG_PORT)
	push_warning("  Or set: Editor Settings > Network > Debug > Remote Port = %d" % XebugDebugClient.DEBUG_PORT)
