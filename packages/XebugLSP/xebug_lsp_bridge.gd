## Xebug runtime bridge to the editor's LSP and Debug servers.
##
## Registers console commands that query the LSP server (port 6005) and
## debug server (port 6006) from inside the running game.  Automatically
## registers with [XebugConsole] if the Xebug addon is present.
##
## [b]All commands are asynchronous.[/b]  They fire a request and return
## immediately.  Responses are cached and can be viewed with:
## [code]lsp.results[/code] or [code]debug.results[/code].
##
## [b]Requires the Godot editor to be running[/b] with the LSP server
## active.  The debug server requires [code]--debug-server[/code].
class_name XebugLspBridge
extends Node

## The internal LSP client.
var _lsp: XebugLspClient = null

## The internal debug client.
var _debug: XebugDebugClient = null

## Cached results from LSP queries: [code]{type: data}[/code].
var _lsp_cache: Dictionary = {}

## Cached results from debug queries.
var _debug_cache: Dictionary = {}

## Outstanding requests: [code]{request_id: {type, ...}}[/code].
var _pending: Dictionary = {}

## Code metrics engine consuming LSP data.
var _metrics: XebugCodeMetrics = null

## Whether the LSP client has completed initialization.
var _lsp_ready: bool = false


# ------------------------------------------------------------------ Lifecycle

func _ready() -> void:
	_metrics = XebugCodeMetrics.new()
	_register_with_xebug()
	_connect_lsp()
	_connect_debug()


func _exit_tree() -> void:
	if _lsp != null and is_instance_valid(_lsp):
		_lsp.shutdown()
		_lsp.queue_free()
		_lsp = null
	if _debug != null and is_instance_valid(_debug):
		_debug.shutdown()
		_debug.queue_free()
		_debug = null
	_unregister_from_xebug()
	_lsp_cache.clear()
	_debug_cache.clear()
	_pending.clear()
	_lsp_ready = false
	_metrics = null


# ------------------------------------------------------------------ XebugConsole integration

func _register_with_xebug() -> void:
	# XebugConsole may or may not be present.
	var console_ref: Object = _find_xebug_console()
	if console_ref == null:
		return
	var console: Object = console_ref
	if not console.has_method("register_command"):
		return

	console.register_command("lsp.symbols", Callable(self, "_cmd_lsp_symbols"), "Lists symbols for a file via LSP.", "lsp.symbols [file]", "LSP Bridge")
	console.register_command("lsp.references", Callable(self, "_cmd_lsp_references"), "Finds references at file:line via LSP.", "lsp.references <file> <line>", "LSP Bridge")
	console.register_command("lsp.diagnostics", Callable(self, "_cmd_lsp_diagnostics"), "Shows diagnostics for a file via LSP.", "lsp.diagnostics [file]", "LSP Bridge")
	console.register_command("lsp.hover", Callable(self, "_cmd_lsp_hover"), "Gets hover info at file:line:col via LSP.", "lsp.hover <file> <line> <col>", "LSP Bridge")
	console.register_command("lsp.format", Callable(self, "_cmd_lsp_format"), "Formats a file via LSP.", "lsp.format <file>", "LSP Bridge")
	console.register_command("lsp.results", Callable(self, "_cmd_lsp_results"), "Shows cached LSP query results.", "lsp.results [type]", "LSP Bridge")
	console.register_command("debug.stack", Callable(self, "_cmd_debug_stack"), "Shows current call stack.", "debug.stack", "LSP Bridge")
	console.register_command("debug.variable", Callable(self, "_cmd_debug_variable"), "Inspects a variable by path.", "debug.variable <path>", "LSP Bridge")
	console.register_command("debug.breakpoints", Callable(self, "_cmd_debug_breakpoints"), "Lists all breakpoints.", "debug.breakpoints", "LSP Bridge")
	console.register_command("debug.break", Callable(self, "_cmd_debug_break"), "Sets a breakpoint at file:line.", "debug.break <file> <line>", "LSP Bridge")
	console.register_command("debug.results", Callable(self, "_cmd_debug_results"), "Shows cached debug query results.", "debug.results", "LSP Bridge")
	console.register_command("metrics.file", Callable(self, "_cmd_metrics_file"), "Shows code metrics for a file.", "metrics.file [file]", "LSP Bridge")
	console.register_command("metrics.project", Callable(self, "_cmd_metrics_project"), "Shows aggregated project metrics.", "metrics.project", "LSP Bridge")
	console.register_command("metrics.unused", Callable(self, "_cmd_metrics_unused"), "Lists potentially unused symbols.", "metrics.unused", "LSP Bridge")


func _unregister_from_xebug() -> void:
	var console_ref: Object = _find_xebug_console()
	if console_ref == null:
		return
	var console: Object = console_ref
	if not console.has_method("unregister_command"):
		return

	var cmds: PackedStringArray = PackedStringArray([
		"lsp.symbols", "lsp.references", "lsp.diagnostics", "lsp.hover",
		"lsp.format", "lsp.results", "debug.stack", "debug.variable",
		"debug.breakpoints", "debug.break", "debug.results",
		"metrics.file", "metrics.project", "metrics.unused",
	])
	for cmd: String in cmds:
		console.unregister_command(cmd)


func _find_xebug_console() -> Object:
	if not ClassDB.class_exists(&"XebugConsole"):
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	for child: Node in tree.root.get_children():
		if child.get_script() != null:
			var script: Script = child.get_script()
			if script.get_global_name() == "XebugConsole":
				return child
	return null


# ------------------------------------------------------------------ Client creation

func _connect_lsp() -> void:
	_lsp = XebugLspClient.new()
	_lsp.name = "BridgeLspClient"
	add_child(_lsp)

	_lsp.initialized.connect(func() -> void:
		_lsp_ready = true
		push_warning("%s: LSP server ready." % "LSP Bridge")
	)
	_lsp.lsp_error.connect(func(msg: String) -> void:
		push_warning("%s: LSP error — %s" % ["LSP Bridge", msg])
	)
	_lsp.request_completed.connect(_on_lsp_completed)

	_lsp.connect_to_lsp()


func _connect_debug() -> void:
	_debug = XebugDebugClient.new()
	_debug.name = "BridgeDebugClient"
	add_child(_debug)

	_debug.debug_session_started.connect(func() -> void:
		push_warning("%s: Debug session started." % "LSP Bridge")
	)
	_debug.debug_session_ended.connect(func() -> void:
		push_warning("%s: Debug session ended." % "LSP Bridge")
	)
	_debug.output_received.connect(func(text: String) -> void:
		_debug_cache["_output"] = (_debug_cache.get("_output", "") as String) + text
	)
	_debug.request_completed.connect(_on_debug_completed)

	_debug.connect_to_debug()


# ------------------------------------------------------------------ LSP command handlers

func _cmd_lsp_symbols(args: PackedStringArray) -> Dictionary:
	if not _check_lsp_ready():
		return _err("LSP server not connected.  Is the editor running?")
	var file: String = _resolve_file(args)
	var uri: String = XebugLspClient.path_to_uri(file)
	var id: int = _lsp.document_symbol(uri)
	_pending[id] = {"type": "symbols", "file": file}
	return _ok("Symbol request sent (id %d) for %s.  Use lsp.results to view." % [id, file])


func _cmd_lsp_references(args: PackedStringArray) -> Dictionary:
	if not _check_lsp_ready():
		return _err("LSP server not connected.")
	if args.size() < 2:
		return _err("Usage: lsp.references <file> <line>")
	var file: String = _resolve_file_path(args[0])
	var line: int = args[1].to_int() - 1
	var uri: String = XebugLspClient.path_to_uri(file)
	var id: int = _lsp.references(uri, line, 0)
	_pending[id] = {"type": "references", "file": file, "line": line}
	return _ok("Reference request sent (id %d) for %s:%d." % [id, file, line + 1])


func _cmd_lsp_diagnostics(args: PackedStringArray) -> Dictionary:
	if not _check_lsp_ready():
		return _err("LSP server not connected.")
	var file: String = _resolve_file(args)
	var uri: String = XebugLspClient.path_to_uri(file)
	var id: int = _lsp.diagnostic(uri)
	_pending[id] = {"type": "diagnostics", "file": file}
	return _ok("Diagnostic request sent (id %d) for %s." % [id, file])


func _cmd_lsp_hover(args: PackedStringArray) -> Dictionary:
	if not _check_lsp_ready():
		return _err("LSP server not connected.")
	if args.size() < 3:
		return _err("Usage: lsp.hover <file> <line> <col>")
	var file: String = _resolve_file_path(args[0])
	var line: int = args[1].to_int() - 1
	var col: int = args[2].to_int()
	var uri: String = XebugLspClient.path_to_uri(file)
	var id: int = _lsp.hover(uri, line, col)
	_pending[id] = {"type": "hover", "file": file, "line": line, "col": col}
	return _ok("Hover request sent (id %d) for %s:%d:%d." % [id, file, line + 1, col])


func _cmd_lsp_format(args: PackedStringArray) -> Dictionary:
	if not _check_lsp_ready():
		return _err("LSP server not connected.")
	var file: String = _resolve_file(args)
	var uri: String = XebugLspClient.path_to_uri(file)
	var id: int = _lsp.formatting(uri)
	_pending[id] = {"type": "formatting", "file": file}
	return _ok("Format request sent (id %d) for %s." % [id, file])


func _cmd_lsp_results(args: PackedStringArray) -> Dictionary:
	if _lsp_cache.is_empty():
		return _ok("No cached LSP results.")
	var filter: String = ""
	if args.size() > 0:
		filter = args[0].to_lower()
	var lines: PackedStringArray = PackedStringArray()
	for key: String in _lsp_cache:
		if filter.is_empty() or key.to_lower().contains(filter):
			lines.append("  [%s] — %s" % [key, _describe_cache_entry(key)])
	if lines.is_empty():
		return _ok("No cached results matching '%s'." % filter)
	lines.insert(0, "Cached LSP results:")
	return _ok("\n".join(lines))


# ------------------------------------------------------------------ Debug command handlers

func _cmd_debug_stack(args: PackedStringArray) -> Dictionary:
	if _debug == null or not _debug.is_endpoint_connected():
		return _err("Debug server not connected.  Run editor with --debug-server.")
	var id: int = _debug.get_stack_dump()
	_pending[id] = {"type": "stack"}
	return _ok("Stack request sent (id %d)." % id)


func _cmd_debug_variable(args: PackedStringArray) -> Dictionary:
	if _debug == null or not _debug.is_endpoint_connected():
		return _err("Debug server not connected.")
	if args.size() < 1:
		return _err("Usage: debug.variable <path>  (e.g. debug.variable self.position)")
	var path: String = args[0]
	var id: int = _debug.get_variable(path)
	_pending[id] = {"type": "variable", "path": path}
	return _ok("Variable request sent (id %d) for '%s'." % [id, path])


func _cmd_debug_breakpoints(_args: PackedStringArray) -> Dictionary:
	if _debug == null:
		return _err("Debug client not active.")
	var bps: Array = _debug.get_tracked_breakpoints()
	if bps.is_empty():
		return _ok("No breakpoints set.")
	var lines: PackedStringArray = PackedStringArray()
	lines.append("%d breakpoints:" % bps.size())
	for bp: Variant in bps:
		if bp is Dictionary:
			var d: Dictionary = bp as Dictionary
			lines.append("  %s:%d" % [d.get("file", "?"), d.get("line", 0) + 1])
	return _ok("\n".join(lines))


func _cmd_debug_break(args: PackedStringArray) -> Dictionary:
	if _debug == null:
		return _err("Debug client not active.")
	if args.size() < 2:
		return _err("Usage: debug.break <file> <line>")
	var file: String = _resolve_file_path(args[0])
	var line: int = args[1].to_int() - 1
	_debug.set_breakpoint(file, line)
	return _ok("Breakpoint set at %s:%d." % [file, line + 1])


func _cmd_debug_results(_args: PackedStringArray) -> Dictionary:
	if _debug_cache.is_empty():
		return _ok("No cached debug results.")
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Cached debug results:")
	if _debug_cache.has("stack"):
		var stack: Array = _debug_cache["stack"] as Array
		lines.append("  Stack (%d frames):" % stack.size())
		for frame: Variant in stack:
			if frame is Dictionary:
				var f: Dictionary = frame
				lines.append("    %s  (%s:%d)" % [f.get("function", "?"), f.get("file", "?"), f.get("line", 0) + 1])
	if _debug_cache.has("variable"):
		lines.append("  Variable: " + str(_debug_cache["variable"]))
	if _debug_cache.has("_output"):
		var output: String = _debug_cache["_output"] as String
		if output.length() > 0:
			lines.append("  Output buffer: %d chars" % output.length())
	return _ok("\n".join(lines))


# ------------------------------------------------------------------ Metrics command handlers

func _cmd_metrics_file(args: PackedStringArray) -> Dictionary:
	if _metrics == null:
		return _err("Metrics engine not available.")
	var file: String = _resolve_file(args)
	var metrics: Dictionary = _metrics.get_file_metrics(file)
	if metrics.is_empty() or metrics.get("symbol_count", 0) == 0:
		return _ok("No data for %s.  Run lsp.symbols %s first." % [file, file])
	return _ok(XebugCodeMetrics.format_metrics(metrics))


func _cmd_metrics_project(_args: PackedStringArray) -> Dictionary:
	if _metrics == null:
		return _err("Metrics engine not available.")
	var totals: Dictionary = _metrics.get_project_metrics()
	if totals.get("files_analyzed", 0) == 0:
		return _ok("No data available.  Query files with lsp.symbols first.")
	return _ok(XebugCodeMetrics.format_metrics(totals))


func _cmd_metrics_unused(_args: PackedStringArray) -> Dictionary:
	if _metrics == null:
		return _err("Metrics engine not available.")
	var unused: Array = _metrics.find_unused_symbols()
	if unused.is_empty():
		return _ok("No unused symbols detected (or not enough reference data).")
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Potentially unused symbols (%d):" % unused.size())
	for entry: Variant in unused:
		if entry is Dictionary:
			var e: Dictionary = entry
			lines.append("  [%s] %s  (%s:%d)" % [
				e.get("kind", "?"),
				e.get("name", "?"),
				e.get("file", "?"),
				e.get("line", -1) + 1,
			])
	return _ok("\n".join(lines))


# ------------------------------------------------------------------ LSP response handler

func _on_lsp_completed(id: int, result: Dictionary) -> void:
	if not _pending.has(id):
		return
	var info: Dictionary = _pending[id] as Dictionary
	_pending.erase(id)

	if not result.get("ok", false):
		push_warning("%s: LSP request %d failed: %s" % ["LSP Bridge", id, result.get("error", "?")])
		return

	var data: Variant = result.get("result", null)
	if data == null:
		return

	var type_str: String = info.get("type", "") as String
	match type_str:
		"symbols":
			_lsp_cache["symbols:" + info.get("file", "")] = data
			if _metrics != null and data is Array:
				_metrics.ingest_symbols(info.get("file", "") as String, data as Array)
		"references":
			_lsp_cache["refs:" + info.get("file", "") + ":" + str(info.get("line", 0))] = data
			if _metrics != null and data is Array:
				_metrics.ingest_references(info.get("file", "") as String, info.get("line", 0) as int, data as Array)
		"diagnostics":
			_lsp_cache["diag:" + info.get("file", "")] = data
			if _metrics != null and data is Array:
				_metrics.ingest_diagnostics(info.get("file", "") as String, data as Array)
		"hover":
			_lsp_cache["hover:" + info.get("file", "") + ":" + str(info.get("line", 0))] = data
		"formatting":
			_lsp_cache["fmt:" + info.get("file", "")] = data

	push_warning("%s: %s result cached.  Use lsp.results." % ["LSP Bridge", type_str])


# ------------------------------------------------------------------ Debug response handler

func _on_debug_completed(id: int, result: Dictionary) -> void:
	if not _pending.has(id):
		return
	var info: Dictionary = _pending[id] as Dictionary
	_pending.erase(id)

	if not result.get("ok", false):
		push_warning("%s: Debug request %d failed: %s" % ["LSP Bridge", id, result.get("error", "?")])
		return

	var data: Variant = result.get("result", null)
	if data == null:
		return

	var type_str: String = info.get("type", "") as String
	match type_str:
		"stack":
			_debug_cache["stack"] = data
		"variable":
			_debug_cache["variable:" + info.get("path", "")] = data
			_debug_cache["variable"] = data

	push_warning("%s: %s result cached.  Use debug.results." % ["LSP Bridge", type_str])


# ------------------------------------------------------------------ Helpers

func _check_lsp_ready() -> bool:
	return _lsp_ready and _lsp != null and _lsp.is_ready()


func _resolve_file(args: PackedStringArray) -> String:
	if args.size() > 0:
		return _resolve_file_path(args[0])
	return _get_current_script_path()


func _resolve_file_path(partial: String) -> String:
	if partial.begins_with("res://") or partial.begins_with("file://"):
		return partial
	if partial.begins_with("/"):
		return "res://" + partial.trim_prefix("/")
	return "res://" + partial


func _get_current_script_path() -> String:
	# In the runtime game, we don't have EditorInterface.
	# Default to a common entry point.
	return "res://main.gd"


func _describe_cache_entry(key: String) -> String:
	if key.begins_with("symbols:"):
		return "symbols for " + key.trim_prefix("symbols:")
	if key.begins_with("refs:"):
		return "references"
	if key.begins_with("diag:"):
		return "diagnostics"
	if key.begins_with("hover:"):
		return "hover info"
	if key.begins_with("fmt:"):
		return "formatting"
	return "data"


func _ok(message: String) -> Dictionary:
	return {"ok": true, "command": "", "message": message}


func _err(message: String) -> Dictionary:
	return {"ok": false, "command": "", "message": message}
