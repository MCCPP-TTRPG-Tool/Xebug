## JSON-RPC 2.0 message router for LSP/Debug communication.
##
## Sits between [XebugLspTransport] and the application-layer LSP/Debug
## clients (Stages 4–5).  Generates unique request IDs, tracks pending
## requests, routes incoming responses to their callers, and dispatches
## server-push notifications to registered handlers.
##
## [b]Request flow:[/b]
## [code]send_request("method", {params})[/code] → returns [code]int id[/code].
## Listen on [signal request_completed] for the matching response (or timeout).
##
## [b]Notification flow:[/b]
## [code]register_method_handler("method", handler)[/code].
## The handler is called when the server pushes a notification.
##
## [b]Timeout:[/b] [method _process] checks pending requests against
## [constant DEFAULT_TIMEOUT] and emits [signal request_completed] with
## [code]ok=false[/code] for expired requests.
class_name XebugJsonRpc
extends Node

## Emitted when a pending request is resolved.
## [param id] The request ID returned by [method send_request].
## [param result] A Dictionary: [code]{ok: bool, result?: Dictionary, error?: String}[/code].
signal request_completed(id: int, result: Dictionary)

## Emitted for server-push notifications that have no registered handler.
## [param method] The notification method name.
## [param params] The notification parameters (empty [Dictionary] if absent).
signal notification_received(method: String, params: Dictionary)

## Default seconds before a pending request is considered failed.
const DEFAULT_TIMEOUT: float = 10.0

## The underlying transport.  Must be set before any messages are sent.
var _transport: XebugLspTransport = null

## Monotonically increasing request ID counter.  Wraps at 2^31.
var _next_id: int = 0

## Pending request ledger: [code]{id: {method, params, sent_at}}[/code].
var _pending: Dictionary = {}

## Registered server-notification handlers: [code]{method: Callable}[/code].
var _method_handlers: Dictionary = {}


# ------------------------------------------------------------------ Transport binding

## Binds this router to a [XebugLspTransport].
##
## Connects to the transport's [signal XebugLspTransport.message_received]
## signal so all incoming messages flow through [method _on_message_received].
func set_transport(transport: XebugLspTransport) -> void:
	if _transport != null and _transport.message_received.is_connected(_on_message_received):
		_transport.message_received.disconnect(_on_message_received)
	_transport = transport
	if _transport != null:
		_transport.message_received.connect(_on_message_received)


## Returns the currently bound transport, or [code]null[/code].
func get_transport() -> XebugLspTransport:
	return _transport


# ------------------------------------------------------------------ Sending

## Sends a JSON-RPC request and returns its unique ID.
##
## The response (or timeout) will arrive via [signal request_completed]
## carrying the same ID.  Callers should store the ID to match responses.
##
## [param method] The remote method name (e.g. [code]"textDocument/hover"[/code]).
## [param params] Optional parameters dictionary.
func send_request(method: String, params: Dictionary = {}) -> int:
	var id: int = _generate_id()
	var message: Dictionary = {
		"jsonrpc": "2.0",
		"id": id,
		"method": method,
		"params": params,
	}
	_pending[id] = {
		"method": method,
		"params": params,
		"sent_at": Time.get_ticks_msec() / 1000.0,
	}
	if _transport != null:
		_transport.send_message(message)
	return id


## Sends a JSON-RPC notification (no response expected).
##
## [param method] The remote method name.
## [param params] Optional parameters dictionary.
func send_notification(method: String, params: Dictionary = {}) -> void:
	var message: Dictionary = {
		"jsonrpc": "2.0",
		"method": method,
		"params": params,
	}
	if _transport != null:
		_transport.send_message(message)


# ------------------------------------------------------------------ Notification handlers

## Registers a handler for server-push notifications.
##
## When a notification with matching [param method] arrives, [param handler]
## is called as [code]handler.call(method, params)[/code].
func register_method_handler(method: String, handler: Callable) -> void:
	_method_handlers[method] = handler


## Removes a previously registered notification handler.
func unregister_method_handler(method: String) -> void:
	_method_handlers.erase(method)


# ------------------------------------------------------------------ Request lifecycle

## Cancels a pending request by ID.
##
## The request is removed immediately; no [signal request_completed] is emitted.
## Safe to call with an unknown or already-resolved ID (no-op).
func cancel_request(id: int) -> void:
	_pending.erase(id)


## Returns the number of currently outstanding requests.
func pending_count() -> int:
	return _pending.size()


# ------------------------------------------------------------------ Internal: message routing

## Entry point for all messages arriving from the transport.
func _on_message_received(message: Dictionary) -> void:
	if message.has("id") and not message.has("method"):
		_handle_response(message)
	elif message.has("method") and not message.has("id"):
		_handle_notification(message)
	elif message.has("method") and message.has("id"):
		_handle_server_request(message)
	else:
		push_warning("XebugJsonRpc: Unrecognized message shape: %s" % JSON.stringify(message))


# ------------------------------------------------------------------ Internal: response handling

## Resolves a pending request when a matching response arrives.
func _handle_response(message: Dictionary) -> void:
	var id: Variant = message.get("id")
	if typeof(id) != TYPE_INT:
		push_warning("XebugJsonRpc: Response id is not an integer: %s" % str(id))
		return
	if not _pending.has(id):
		push_warning("XebugJsonRpc: Received response for unknown id %d" % id)
		return

	_pending.erase(id)

	if message.has("error"):
		var error_data: Variant = message.get("error")
		var error_dict: Dictionary = {}
		if error_data is Dictionary:
			error_dict = error_data
		push_warning("XebugJsonRpc: Request %d failed: %s" % [id, error_dict.get("message", "unknown error")])
		request_completed.emit(id, {
			"ok": false,
			"error": error_dict.get("message", "Server returned an error"),
			"error_code": error_dict.get("code", -1),
		})
		return

	var result: Variant = message.get("result", {})
	var result_dict: Dictionary = {}
	if result is Dictionary:
		result_dict = result
	request_completed.emit(id, {
		"ok": true,
		"result": result_dict,
	})


# ------------------------------------------------------------------ Internal: notification handling

## Routes a server-push notification to a registered handler or the fallback signal.
func _handle_notification(message: Dictionary) -> void:
	var method: Variant = message.get("method", "")
	var params: Variant = message.get("params", {})
	var params_dict: Dictionary = {}
	if params is Dictionary:
		params_dict = params

	var method_str: String = method as String
	if _method_handlers.has(method_str):
		var handler: Callable = _method_handlers[method_str]
		if handler.is_valid():
			handler.call(method_str, params_dict)
			return

	notification_received.emit(method_str, params_dict)


# ------------------------------------------------------------------ Internal: server requests

## Handles the rare case of a server-initiated request (has both id and method).
## Most LSP/Debug flows don't use this; log and emit as a notification.
func _handle_server_request(message: Dictionary) -> void:
	var method: Variant = message.get("method", "")
	var method_str: String = method as String
	push_warning("XebugJsonRpc: Server-initiated request: %s (not supported)" % method_str)
	_handle_notification(message)


# ------------------------------------------------------------------ Internal: helpers

## Generates the next unique request ID.
func _generate_id() -> int:
	var id: int = _next_id
	_next_id += 1
	if _next_id < 0 or _next_id > 2147483647:
		_next_id = 0
	return id


# ------------------------------------------------------------------ Timeout polling

func _process(_delta: float) -> void:
	if _pending.is_empty():
		return

	var now: float = Time.get_ticks_msec() / 1000.0
	var timed_out: Array[int] = []

	for id: int in _pending:
		var entry: Dictionary = _pending[id]
		var sent_at: float = entry.get("sent_at", 0.0) as float
		if now - sent_at > DEFAULT_TIMEOUT:
			timed_out.append(id)

	for id: int in timed_out:
		var entry: Dictionary = _pending.get(id, {})
		var method: String = entry.get("method", "unknown") as String
		_pending.erase(id)
		request_completed.emit(id, {
			"ok": false,
			"error": "Request timed out after %.1f seconds (method: %s)" % [DEFAULT_TIMEOUT, method],
		})
