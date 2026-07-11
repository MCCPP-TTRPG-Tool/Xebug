## LSP/Debug wire protocol parser and serializer.
##
## Handles the Content-Length + JSON wire format shared by Godot's
## LSP server (port 6005) and GDScript debug server (port 6006).
##
## [b]Send path:[/b] call [method format_message] to serialize a Dictionary
## into wire-format bytes ready for [StreamPeerTCP].
##
## [b]Receive path:[/b] create an instance, call [method feed_bytes] as data
## arrives, poll [method has_complete_message], and call [method take_message]
## to extract parsed messages one at a time.
class_name XebugLspProtocol
extends RefCounted

## Header prefix used to locate the Content-Length field.
const HEADER_PREFIX: String = "Content-Length: "
## The byte sequence that terminates the header block.
const HEADER_DELIMITER: String = "\r\n\r\n"
## Header delimiter as a pre-encoded byte array for searching (CRLF CRLF).
const HEADER_DELIMITER_BYTES: PackedByteArray = PackedByteArray([0x0D, 0x0A, 0x0D, 0x0A])
## Maximum header size in bytes before giving up.
const MAX_HEADER_SIZE: int = 4096
## Maximum message body size in bytes before giving up.
const MAX_BODY_SIZE: int = 104857600

## Accumulated raw bytes from the stream.
var _buffer: PackedByteArray = PackedByteArray()
## Byte offset within [member _buffer] where the current header starts.
var _header_start: int = 0


# ------------------------------------------------------------------ Serialize

## Serializes a Dictionary into LSP/Debug wire format bytes.
##
## Wraps [param data] in a [code]Content-Length: N\\r\\n\\r\\n[/code] header
## followed by the JSON-encoded body.  Ready for [method StreamPeerTCP.put_data].
##
## [b]Note:[/b] Godot's servers accept messages without the optional
## [code]Content-Type[/code] header, so we omit it to match their own output.
static func format_message(data: Dictionary) -> PackedByteArray:
	var body: String = JSON.stringify(data)
	var body_bytes: PackedByteArray = body.to_utf8_buffer()
	var header: String = "Content-Length: %d\r\n\r\n" % body_bytes.size()
	var header_bytes: PackedByteArray = header.to_utf8_buffer()
	var result: PackedByteArray = PackedByteArray()
	result.append_array(header_bytes)
	result.append_array(body_bytes)
	return result


# ------------------------------------------------------------------ Deserialize: buffer management

## Feeds a chunk of raw bytes into the protocol parser.
##
## Call this every time new data arrives from the transport.
## Multiple complete messages may be accumulated; call [method take_message]
## repeatedly until [method has_complete_message] returns [code]false[/code].
func feed_bytes(bytes: PackedByteArray) -> void:
	_buffer.append_array(bytes)


## Returns [code]true[/code] when at least one complete message can be extracted.
func has_complete_message() -> bool:
	if _buffer.size() == 0:
		return false
	var delim_pos: int = _find_header_end()
	if delim_pos == -1:
		return false
	var content_length: int = _parse_content_length_at(_header_start, delim_pos)
	if content_length < 0:
		return false
	var body_start: int = delim_pos + HEADER_DELIMITER_BYTES.size()
	return _buffer.size() >= body_start + content_length


## Extracts the next complete message from the buffer and returns it.
##
## Returns a Dictionary with [code]ok[/code] and either [code]message[/code]
## (the parsed JSON-RPC body) or [code]error[/code] (a human-readable string).
##
## Invalid headers are automatically discarded so the next call can proceed.
## [b]Poll [method has_complete_message] first to check availability.[/b]
func take_message() -> Dictionary:
	var delim_pos: int = _find_header_end()
	if delim_pos == -1:
		return {"ok": false, "error": "No complete message in buffer"}

	var content_length: int = _parse_content_length_at(_header_start, delim_pos)
	if content_length < 0:
		_discard_header_bytes(delim_pos)
		return {"ok": false, "error": "Invalid Content-Length in header"}

	var body_start: int = delim_pos + HEADER_DELIMITER_BYTES.size()
	if _buffer.size() < body_start + content_length:
		return {"ok": false, "error": "Incomplete message body"}

	var body_bytes: PackedByteArray = _buffer.slice(body_start, body_start + content_length)
	var body_str: String = body_bytes.get_string_from_utf8()

	var consumed: int = body_start + content_length
	_buffer = _buffer.slice(consumed)
	_header_start = 0

	var json_result: Variant = JSON.parse_string(body_str)
	if json_result == null:
		if body_str.strip_edges().is_empty():
			return {"ok": false, "error": "Empty message body"}
		return {"ok": false, "error": "Malformed JSON in message body"}
	if typeof(json_result) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Message body is not a JSON object"}

	return {"ok": true, "message": json_result as Dictionary}


## Discards all buffered data.
func clear() -> void:
	_buffer = PackedByteArray()
	_header_start = 0


# ------------------------------------------------------------------ Header parsing (static helpers)

## Parses the Content-Length integer from a header line string.
##
## [param header_line] A single header line, e.g. [code]"Content-Length: 42"[/code].
## [b]Returns:[/b] The byte count, or -1 if the header is malformed.
static func parse_content_length(header_line: String) -> int:
	var trimmed: String = header_line.strip_edges()
	if not trimmed.begins_with(HEADER_PREFIX):
		return -1
	var value_str: String = trimmed.substr(HEADER_PREFIX.length()).strip_edges()
	if not value_str.is_valid_int():
		return -1
	var value: int = value_str.to_int()
	if value < 0 or value > MAX_BODY_SIZE:
		return -1
	return value


# ------------------------------------------------------------------ Internal: buffer scanning

## Searches the buffer for the [code]\\r\\n\\r\\n[/code] header delimiter.
## Returns the starting byte index of the delimiter, or -1 if not found.
## Stores the header start position for later parsing.
func _find_header_end() -> int:
	if _buffer.size() < HEADER_DELIMITER_BYTES.size():
		return -1
	var delim: PackedByteArray = HEADER_DELIMITER_BYTES
	for i: int in range(_header_start, _buffer.size() - delim.size() + 1):
		var found: bool = true
		for j: int in range(delim.size()):
			if _buffer[i + j] != delim[j]:
				found = false
				break
		if found:
			return i
	return -1


## Parses Content-Length from the header block spanning [param start] to [param delim_pos].
## Returns the byte count, or -1 on failure.
func _parse_content_length_at(start: int, delim_pos: int) -> int:
	var header_bytes: PackedByteArray = _buffer.slice(start, delim_pos)
	var header_str: String = header_bytes.get_string_from_utf8()
	var lines: PackedStringArray = header_str.split("\r\n", false)
	for line: String in lines:
		var cl: int = parse_content_length(line)
		if cl >= 0:
			return cl
	return -1


## Discards bytes up to and including [param delim_pos] from the buffer.
func _discard_header_bytes(delim_pos: int) -> void:
	var discard_end: int = delim_pos + HEADER_DELIMITER_BYTES.size()
	_buffer = _buffer.slice(discard_end)
	_header_start = 0
