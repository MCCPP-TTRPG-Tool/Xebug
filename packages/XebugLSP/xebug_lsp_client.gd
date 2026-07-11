## LSP client for Godot's built-in GDScript language server (port 6005).
##
## Wraps [XebugLspTransport] + [XebugJsonRpc] into a stateful client that
## handles the LSP initialization handshake, document synchronization, and
## all standard LSP feature methods.  Designed to be parented under an
## [EditorPlugin] node so lifecycle and [method _process] work automatically.
##
## [b]Initialization flow:[/b]
## [codeblock]
##   var client: XebugLspClient = XebugLspClient.new()
##   add_child(client)
##   client.initialized.connect(_on_lsp_ready)
##   client.lsp_error.connect(_on_lsp_error)
##   client.connect_to_lsp()
## [/codeblock]
##
## [b]After [signal initialized] fires:[/b]
## [codeblock]
##   var req_id: int = client.hover("file:///main.gd", 10, 5)
##   client.request_completed.connect(func(id, r): if id == req_id: print(r))
## [/codeblock]
class_name XebugLspClient
extends Node

## Emitted once the LSP handshake completes and the server is ready.
signal initialized()

## Emitted for each [code]textDocument/publishDiagnostics[/code] push from the server.
## [param uri] The document URI (e.g. [code]"file:///res://main.gd"[/code]).
## [param diagnostics] An [Array] of diagnostic [Dictionary] objects.
signal diagnostics_received(uri: String, diagnostics: Array)

## Emitted when a non-initialization request receives a response from the server.
## [param id] The request ID returned by one of the feature methods.
## [param result] [code]{ok: bool, result?: Dictionary, error?: String}[/code].
signal request_completed(id: int, result: Dictionary)

## Emitted on transport failure, initialization failure, or unexpected disconnect.
## [param message] Human-readable description.
signal lsp_error(message: String)

## LSP server host (always loopback — both processes are local).
const LSP_HOST: String = "127.0.0.1"
## Godot's default LSP port.
const LSP_PORT: int = 6005

## Lifecycle state.
enum State {
	DISCONNECTED,
	CONNECTING,
	INITIALIZING,
	READY,
	ERROR,
}

## The bound transport carrying bytes to/from the LSP server.
var _transport: XebugLspTransport = null

## The JSON-RPC 2.0 router for method dispatch.
var _rpc: XebugJsonRpc = null

## Current lifecycle state.
var _state: State = State.DISCONNECTED

## ID of the pending [code]initialize[/code] request.  -1 when not in flight.
var _init_request_id: int = -1

## Server capabilities returned by [code]initialize[/code], or empty [Dictionary].
var _server_capabilities: Dictionary = {}

## Project root URI (e.g. [code]"file:///C:/my_project/"[/code]).
var _project_root_uri: String = ""

## Per-document version counter: [code]{uri: int}[/code].
var _document_versions: Dictionary = {}


# ------------------------------------------------------------------ Lifecycle

## Opens a connection and starts the LSP handshake.
##
## [param project_path] Optional filesystem path to the project root.
## Defaults to [code]ProjectSettings.globalize_path("res://")[/code].
## Call this once after connecting the [signal initialized] and
## [signal lsp_error] signals.
func connect_to_lsp(project_path: String = "") -> void:
	if _state != State.DISCONNECTED:
		shutdown()

	_project_root_uri = _resolve_root_uri(project_path)

	_transport = XebugLspTransport.new()
	_transport.name = "LspTransport"
	add_child(_transport)

	_rpc = XebugJsonRpc.new()
	_rpc.name = "LspRpc"
	add_child(_rpc)

	_rpc.set_transport(_transport)
	_rpc.register_method_handler("textDocument/publishDiagnostics", _on_publish_diagnostics)

	_transport.connected.connect(_on_transport_connected)
	_transport.error.connect(_on_transport_error)
	_transport.disconnected.connect(_on_transport_disconnected)
	_rpc.request_completed.connect(_on_rpc_completed)

	_state = State.CONNECTING
	_transport.connect_to_host(LSP_HOST, LSP_PORT)


## Gracefully shuts down the LSP connection and frees child nodes.
func shutdown() -> void:
	if _rpc != null and is_instance_valid(_rpc):
		_rpc.set_transport(null)
		_rpc.queue_free()
		_rpc = null
	if _transport != null and is_instance_valid(_transport):
		_transport.close_connection()
		_transport.queue_free()
		_transport = null
	_state = State.DISCONNECTED
	_init_request_id = -1
	_server_capabilities.clear()
	_document_versions.clear()


## Returns [code]true[/code] when the client is initialized and ready for LSP calls.
func is_ready() -> bool:
	return _state == State.READY


## Returns the server capabilities dictionary from the [code]initialize[/code] response.
func get_capabilities() -> Dictionary:
	return _server_capabilities.duplicate()


## Returns the project root URI used during initialization.
func get_root_uri() -> String:
	return _project_root_uri


# ------------------------------------------------------------------ Document synchronization (notifications)

## Notifies the server that a document has been opened.
##
## [param uri] The document URI (e.g. [code]"file:///main.gd"[/code]).
## [param text] The full contents of the document.
## [param language_id] Defaults to [code]"gdscript"[/code].
func did_open(uri: String, text: String, language_id: String = "gdscript") -> void:
	var version: int = _next_document_version(uri)
	_rpc.send_notification("textDocument/didOpen", {
		"textDocument": {
			"uri": uri,
			"languageId": language_id,
			"version": version,
			"text": text,
		},
	})


## Notifies the server that document contents have changed.
##
## Sends the full text (not incremental diffs).  Version is auto-incremented.
func did_change(uri: String, text: String) -> void:
	var version: int = _next_document_version(uri)
	_rpc.send_notification("textDocument/didChange", {
		"textDocument": {
			"uri": uri,
			"version": version,
		},
		"contentChanges": [
			{"text": text},
		],
	})


## Notifies the server that a document has been closed.
func did_close(uri: String) -> void:
	_rpc.send_notification("textDocument/didClose", {
		"textDocument": {
			"uri": uri,
		},
	})
	_document_versions.erase(uri)


# ------------------------------------------------------------------ LSP feature methods (requests)

## Requests hover information at a document position.
## Returns the request ID; listen on [signal request_completed] for the result.
func hover(uri: String, line: int, character: int) -> int:
	return _rpc.send_request("textDocument/hover", _pos_params(uri, line, character))


## Requests the definition location of the symbol at a position.
func definition(uri: String, line: int, character: int) -> int:
	return _rpc.send_request("textDocument/definition", _pos_params(uri, line, character))


## Requests all references to the symbol at a position.
func references(uri: String, line: int, character: int, include_declaration: bool = false) -> int:
	var params: Dictionary = _pos_params(uri, line, character)
	params["context"] = {"includeDeclaration": include_declaration}
	return _rpc.send_request("textDocument/references", params)


## Requests the document symbol hierarchy for a file.
func document_symbol(uri: String) -> int:
	return _rpc.send_request("textDocument/documentSymbol", {
		"textDocument": {"uri": uri},
	})


## Requests completion items at a position.
func completion(uri: String, line: int, character: int) -> int:
	return _rpc.send_request("textDocument/completion", _pos_params(uri, line, character))


## Requests pull diagnostics for a document (LSP 3.17+).
## May not be supported by Godot 4.x; prefer [signal diagnostics_received] for push diagnostics.
func diagnostic(uri: String) -> int:
	return _rpc.send_request("textDocument/diagnostic", {
		"textDocument": {"uri": uri},
	})


## Requests auto-formatting of a document.
func formatting(uri: String) -> int:
	return _rpc.send_request("textDocument/formatting", {
		"textDocument": {"uri": uri},
		"options": {
			"tabSize": 4,
			"insertSpaces": false,
		},
	})


## Requests a rename of the symbol at a position.
func rename(uri: String, line: int, character: int, new_name: String) -> int:
	var params: Dictionary = _pos_params(uri, line, character)
	params["newName"] = new_name
	return _rpc.send_request("textDocument/rename", params)


## Requests signature help at a position.
func signature_help(uri: String, line: int, character: int) -> int:
	return _rpc.send_request("textDocument/signatureHelp", _pos_params(uri, line, character))


# ------------------------------------------------------------------ Static helpers

## Converts a [code]res://[/code] or filesystem path to a [code]file:///[/code] URI.
static func path_to_uri(path: String) -> String:
	if path.begins_with("file://"):
		return path
	var absolute: String = ProjectSettings.globalize_path(path)
	absolute = absolute.replace("\\", "/")
	if not absolute.begins_with("/"):
		absolute = "/" + absolute
	return "file://" + absolute


# ------------------------------------------------------------------ Internal: initialization handshake

func _on_transport_connected() -> void:
	_state = State.INITIALIZING
	_init_request_id = _rpc.send_request("initialize", {
		"processId": null,
		"rootUri": _project_root_uri,
		"capabilities": {},
	})


func _on_transport_error(message: String) -> void:
	_state = State.ERROR
	lsp_error.emit(message)


func _on_transport_disconnected() -> void:
	if _state != State.DISCONNECTED and _state != State.ERROR:
		_state = State.ERROR
		lsp_error.emit("LSP transport disconnected unexpectedly")


func _on_rpc_completed(id: int, result: Dictionary) -> void:
	if _init_request_id != -1 and id == _init_request_id:
		_handle_initialize_response(result)
		return
	request_completed.emit(id, result)


func _handle_initialize_response(result: Dictionary) -> void:
	_init_request_id = -1

	if not result.get("ok", false):
		_state = State.ERROR
		lsp_error.emit("LSP initialize failed: " + result.get("error", "unknown error"))
		return

	var caps_variant: Variant = result.get("result", {}).get("capabilities", {})
	if caps_variant is Dictionary:
		_server_capabilities = caps_variant

	_rpc.send_notification("initialized", {})
	_state = State.READY
	initialized.emit()


# ------------------------------------------------------------------ Internal: diagnostics handler

func _on_publish_diagnostics(_method: String, params: Dictionary) -> void:
	var uri: Variant = params.get("uri", "")
	var diagnostics_variant: Variant = params.get("diagnostics", [])
	var diagnostics: Array = []
	if diagnostics_variant is Array:
		diagnostics = diagnostics_variant
	diagnostics_received.emit(uri as String, diagnostics)


# ------------------------------------------------------------------ Internal: helpers

## Builds a [code]{textDocument, position}[/code] params dictionary for
## position-based LSP methods.
func _pos_params(uri: String, line: int, character: int) -> Dictionary:
	return {
		"textDocument": {"uri": uri},
		"position": {"line": line, "character": character},
	}


## Resolves the project root file URI from an optional path argument.
func _resolve_root_uri(project_path: String) -> String:
	if not project_path.is_empty():
		return path_to_uri(project_path)
	return path_to_uri("res://")


## Returns the next version number for [param uri], incrementing and storing it.
func _next_document_version(uri: String) -> int:
	var current: int = _document_versions.get(uri, 0) as int
	var next: int = current + 1
	_document_versions[uri] = next
	return next
