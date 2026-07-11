## TCP transport layer for LSP/Debug protocol messages.
##
## Wraps a single [StreamPeerTCP] connection and delegates byte-level
## parsing to [XebugLspProtocol].  Designed for the editor plugin to live
## in the scene tree so [method _process] handles async I/O polling.
##
## [b]Usage:[/b]
## [codeblock]
##   var transport: XebugLspTransport = XebugLspTransport.new()
##   transport.message_received.connect(_on_message)
##   transport.connected.connect(_on_connected)
##   transport.connect_to_host("127.0.0.1", 6005)
## [/codeblock]
##
## Create two instances — one for LSP (port 6005), one for Debug (port 6006).
class_name XebugLspTransport
extends Node

## Emitted when a complete, well-formed JSON-RPC message is parsed from the stream.
## [param message] The parsed JSON-RPC Dictionary (request, response, or notification).
signal message_received(message: Dictionary)

## Emitted when the TCP connection is established.
signal connected()

## Emitted when the connection is closed or lost.
signal disconnected()

## Emitted on connection failure, read/write error, or unexpected disconnect.
## [param message] Human-readable description.
signal error(message: String)

## Maximum bytes to read from the socket in a single [method _process] tick.
const READ_CHUNK_SIZE: int = 65536

## Seconds before a connect attempt is abandoned.
const CONNECT_TIMEOUT: float = 5.0

## The underlying TCP socket.  [code]null[/code] when disconnected.
var _tcp: StreamPeerTCP = null

## Protocol parser instance that accumulates and frames incoming bytes.
var _protocol: XebugLspProtocol = null

## [code]true[/code] while waiting for [constant StreamPeerTCP.STATUS_CONNECTED].
var _is_connecting: bool = false

## [code]true[/code] when the socket is live and ready for send/receive.
var _is_connected: bool = false

## Accumulated seconds since [method connect_to_host] was called.
var _connect_timer: float = 0.0


# ------------------------------------------------------------------ Public API

## Opens a TCP connection to [param host]:[param port].
##
## If already connected (or connecting) the previous connection is
## torn down first.  The [signal connected] signal fires once the
## three-way handshake completes.
func connect_to_host(host: String, port: int) -> void:
	if _tcp != null:
		close_connection()

	_tcp = StreamPeerTCP.new()
	_protocol = XebugLspProtocol.new()

	var err: int = _tcp.connect_to_host(host, port)
	if err != OK:
		_cleanup()
		error.emit("Failed to initiate connection to %s:%d (error %d)" % [host, port, err])
		return

	_is_connecting = true
	_connect_timer = 0.0


## Closes the active connection and resets internal state.
##
## Safe to call when already disconnected (no-op).  Emits [signal disconnected]
## only when transitioning away from an established connection.
func close_connection() -> void:
	var was_connected: bool = _is_connected
	_cleanup()
	if was_connected:
		disconnected.emit()


## Serializes [param data] to the LSP wire format and sends it over the socket.
##
## Returns [code]true[/code] on success.  On failure the [signal error] signal
## is emitted and the connection is torn down.
func send_message(data: Dictionary) -> bool:
	if not _is_connected or _tcp == null:
		return false
	var bytes: PackedByteArray = XebugLspProtocol.format_message(data)
	var err: int = _tcp.put_data(bytes)
	if err != OK:
		_raise_error("Send failed (error %d)" % err)
		return false
	return true


## Returns [code]true[/code] when the transport is connected and ready.
func is_connection_active() -> bool:
	return _is_connected and _tcp != null and _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED


# ------------------------------------------------------------------ Polling

func _process(delta: float) -> void:
	if _tcp == null:
		return

	var status: StreamPeerTCP.Status = _tcp.get_status()

	if _is_connecting:
		_poll_connection_state(delta, status)
		return

	if _is_connected:
		if status != StreamPeerTCP.STATUS_CONNECTED:
			var msg: String = "Connection lost unexpectedly (status %d)" % status
			_cleanup()
			error.emit(msg)
			disconnected.emit()
			return
		_poll_incoming()


# ------------------------------------------------------------------ Internal: connection lifecycle

## Monitors a connection in progress; emits [signal connected] or tears down on failure.
func _poll_connection_state(delta: float, status: StreamPeerTCP.Status) -> void:
	match status:
		StreamPeerTCP.STATUS_CONNECTED:
			_is_connecting = false
			_is_connected = true
			connected.emit()

		StreamPeerTCP.STATUS_ERROR:
			_is_connecting = false
			var msg: String = "Connection refused or failed"
			_cleanup()
			error.emit(msg)

		_:
			_connect_timer += delta
			if _connect_timer > CONNECT_TIMEOUT:
				_is_connecting = false
				_cleanup()
				error.emit("Connection timed out after %.1f seconds" % CONNECT_TIMEOUT)


# ------------------------------------------------------------------ Internal: message polling

## Reads available bytes from the socket, feeds them into the protocol parser,
## and emits [signal message_received] for each complete message extracted.
func _poll_incoming() -> void:
	var available: int = _tcp.get_available_bytes()
	if available <= 0:
		return

	var read_size: int = mini(available, READ_CHUNK_SIZE)
	var result: Array = _tcp.get_partial_data(read_size)
	var err: int = result[0] as int
	if err != OK:
		if err != ERR_BUSY:
			_raise_error("Read error (error %d)" % err)
		return

	var bytes: PackedByteArray = result[1] as PackedByteArray
	_protocol.feed_bytes(bytes)

	while _protocol.has_complete_message():
		var msg: Dictionary = _protocol.take_message()
		if msg.get("ok", false):
			message_received.emit(msg["message"] as Dictionary)


# ------------------------------------------------------------------ Internal: helpers

## Tears down the socket and parser, resetting all state.
## Does not emit signals — callers are responsible for that.
func _cleanup() -> void:
	_is_connecting = false
	_is_connected = false
	_connect_timer = 0.0
	if _tcp != null:
		_tcp.disconnect_from_host()
		_tcp = null
	if _protocol != null:
		_protocol.clear()
		_protocol = null


## Emits [signal error] and tears down the connection.
func _raise_error(msg: String) -> void:
	var was_connected: bool = _is_connected
	_cleanup()
	error.emit(msg)
	if was_connected:
		disconnected.emit()
