## Comment-aware GDScript source scanning for signals, connections, emits, and functions.
##
## Provides the GDScript equivalent of the proposed MCP tools:
## - [method strip_comments] — produces comment-free source for accurate regex matching
## - [method find_signal_declarations] — all [code]signal foo[/code] declarations
## - [method find_connections] — all [code].connect()[/code] calls
## - [method find_emits] — all [code].emit()[/code] and [code]emit_signal()[/code] calls
## - [method find_function_declarations] — all [code]func name()[/code] definitions
## - [method find_tscn_connections] — all [code][connection][/code] blocks in .tscn files
##
## All scanning operates on comment-stripped source to eliminate false positives
## from docstrings and string literals. Multiline [code]"""..."""[/code] blocks
## are detected and blanked.
class_name SignalSourceTools
extends RefCounted


const SOURCE_GDSCRIPT: String = "gdscript"
const SOURCE_TSCN: String = "tscn"


func _init() -> void:
	_decl_re = RegEx.create_from_string("signal\\s+(?<name>\\w+)(?:\\s*\\((?<params>[^)]*)\\))?")
	_dot_emit_re = RegEx.create_from_string("(?<signal_name>\\w+)\\.emit\\s*\\(")
	_emit_signal_re = RegEx.create_from_string(
		"emit_signal\\s*\\(\\s*(?:\"(?<signal_name>[^\"]+)\"|'(?<signal_str>[^']+)')"
	)
	_connect_re = RegEx.create_from_string(
		"(?<signal_name>\\w+)\\.connect\\s*\\(\\s*(?<target>\\w+)|" +
		"connect\\s*\\(\\s*\"(?<signal_str>[^\"]+)\"\\s*,\\s*(?<target_str>\\w+)|" +
		"connect\\s*\\(\\s*'(?<signal_str2>[^']+)'\\s*,\\s*(?<target_str2>\\w+)"
	)
	_func_decl_re = RegEx.create_from_string("func\\s+(?<name>\\w+)\\s*\\(")
	_tscn_conn_re = RegEx.create_from_string(
		"\\[connection\\s[^\\]]*signal=\"(?<signal>\\w+)\"[^\\]]*" +
		"(?:from=\"(?<from>[^\"]+)\"[^\\]]*)?(?:to=\"(?<to>[^\"]+)\"[^\\]]*)?" +
		"method=\"(?<method>\\w+)\""
	)


var _decl_re: RegEx
var _dot_emit_re: RegEx
var _emit_signal_re: RegEx
var _connect_re: RegEx
var _func_decl_re: RegEx
var _tscn_conn_re: RegEx


# ── Public API (mirrors proposed MCP tools) ────────────────────────


## Strips comments and multiline strings from GDScript source.
## Handles: [code]#[/code] single-line, [code]##[/code] docstrings, [code]"""..."""[/code] blocks.
## Lines are replaced with empty strings, preserving line numbering.
## [return] {source: String, blanked_lines: int}
func strip_comments(source: String) -> Dictionary:
	var lines: PackedStringArray = source.split("\n")
	var result_lines: PackedStringArray = PackedStringArray()
	var blanked_count: int = 0
	var in_multiline: bool = false

	for line: String in lines:
		var trimmed: String = line.strip_edges(true, false)

		if in_multiline:
			if _line_ends_multiline(line):
				in_multiline = false
			result_lines.append("")
			blanked_count += 1
			continue

		if _line_starts_multiline(trimmed):
			in_multiline = true
			result_lines.append("")
			blanked_count += 1
			continue

		if trimmed.begins_with("#"):
			result_lines.append("")
			blanked_count += 1
		else:
			result_lines.append(line)

	return {
		"source": "\n".join(result_lines),
		"blanked_lines": blanked_count,
		"total_lines": lines.size()
	}


## Reads a file and returns comment-stripped source.
func strip_comments_from_file(path: String) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"source": "", "blanked_lines": 0, "total_lines": 0, "error": "Cannot open: %s" % path}
	var source: String = f.get_as_text()
	f.close()
	return strip_comments(source)


## Finds all signal declarations in GDScript source.
## [param stripped_source] Output from [method strip_comments] to avoid false positives.
## [return] Array of {name, params, line}
func find_signal_declarations(stripped_source: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var matches: Array[RegExMatch] = _decl_re.search_all(stripped_source)
	for match: RegExMatch in matches:
		var name: String = match.get_string("name")
		if name.is_empty():
			continue
		var params: String = match.get_string("params") if "params" in match.names else ""
		result.append({
			"name": name,
			"params": params,
			"line": _line_at(stripped_source, match.get_start())
		})
	return result


## Finds all .emit() and emit_signal() calls in stripped GDScript source.
## [return] Array of {signal_name, line, is_emit_signal: bool}
func find_emits(stripped_source: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []

	var matches: Array[RegExMatch] = _dot_emit_re.search_all(stripped_source)
	for match: RegExMatch in matches:
		var signal_name: String = match.get_string("signal_name")
		if signal_name.is_empty():
			continue
		result.append({
			"signal_name": signal_name,
			"line": _line_at(stripped_source, match.get_start()),
			"is_emit_signal": false
		})

	matches = _emit_signal_re.search_all(stripped_source)
	for match: RegExMatch in matches:
		var signal_name: String = match.get_string("signal_name")
		if signal_name.is_empty():
			signal_name = match.get_string("signal_str")
		if signal_name.is_empty():
			continue
		result.append({
			"signal_name": signal_name,
			"line": _line_at(stripped_source, match.get_start()),
			"is_emit_signal": true
		})

	return result


## Finds all .connect() calls in stripped GDScript source.
## [return] Array of {signal_name, target_method, line}
func find_connections(stripped_source: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var matches: Array[RegExMatch] = _connect_re.search_all(stripped_source)
	for match: RegExMatch in matches:
		var signal_name: String = match.get_string("signal_name")
		var target: String = match.get_string("target")
		if signal_name.is_empty():
			signal_name = match.get_string("signal_str")
		if signal_name.is_empty():
			signal_name = match.get_string("signal_str2")
		if target.is_empty():
			target = match.get_string("target_str")
		if target.is_empty():
			target = match.get_string("target_str2")
		if signal_name.is_empty():
			continue
		result.append({
			"signal_name": signal_name,
			"target_method": target if not target.is_empty() else "?",
			"line": _line_at(stripped_source, match.get_start())
		})
	return result


## Finds all function declarations in stripped GDScript source.
## [return] Array of {name, line}
func find_function_declarations(stripped_source: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var matches: Array[RegExMatch] = _func_decl_re.search_all(stripped_source)
	for match: RegExMatch in matches:
		var name: String = match.get_string("name")
		if name.is_empty():
			continue
		result.append({
			"name": name,
			"line": _line_at(stripped_source, match.get_start())
		})
	return result


## Finds all [connection] blocks in .tscn source.
## [return] Array of {signal_name, target_method, from_node, to_node, line}
func find_tscn_connections(source: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var matches: Array[RegExMatch] = _tscn_conn_re.search_all(source)
	for match: RegExMatch in matches:
		var signal_name: String = match.get_string("signal")
		var method_name: String = match.get_string("method")
		var from_node: String = match.get_string("from") if "from" in match.names else "?"
		var to_node: String = match.get_string("to") if "to" in match.names else "?"
		result.append({
			"signal_name": signal_name,
			"target_method": method_name,
			"from_node": from_node,
			"to_node": to_node,
			"line": _line_at(source, match.get_start())
		})
	return result


# ── File-level operations ──────────────────────────────────────────


## Scans a single file for all signal-related code.
## Auto-detects file type (.gd or .tscn) and applies appropriate scanning.
func scan_file(path: String) -> Dictionary:
	var result: Dictionary = {
		"path": path,
		"type": "",
		"declared": [],
		"connections": [],
		"emits": [],
		"functions": [],
		"errors": [],
		"line_count": 0,
		"comment_lines_blanked": 0
	}

	var file_type: String = _detect_file_type(path)
	if file_type.is_empty():
		result["errors"].append({"line": 0, "message": "Unsupported file type: %s" % path})
		return result
	result["type"] = file_type

	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		result["errors"].append({"line": 0, "message": "Cannot open file: %s" % path})
		return result

	var source: String = f.get_as_text()
	f.close()

	if source.is_empty():
		return result

	var lines: PackedStringArray = source.split("\n")
	result["line_count"] = lines.size()

	if file_type == SOURCE_GDSCRIPT:
		var stripped: Dictionary = strip_comments(source)
		result["comment_lines_blanked"] = int(stripped.get("blanked_lines", 0))
		var clean: String = String(stripped.get("source", ""))
		result["declared"] = _decorate(find_signal_declarations(clean), path)
		result["emits"] = _decorate(find_emits(clean), path)
		result["connections"] = _decorate(find_connections(clean), path)
		result["functions"] = _decorate(find_function_declarations(clean), path)
	elif file_type == SOURCE_TSCN:
		var tscn_conns: Array[Dictionary] = find_tscn_connections(source)
		for conn: Dictionary in tscn_conns:
			conn["file"] = path
			conn["source"] = SOURCE_TSCN
		result["connections"] = tscn_conns

	return result


## Scans the entire project recursively.
func scan_project() -> Dictionary:
	return _scan_directory("res://", true)


## Scans a specific directory.
func scan_directory(dir_path: String, recursive: bool = true) -> Dictionary:
	return _scan_directory(dir_path, recursive)


# ── Internal ───────────────────────────────────────────────────────


func _scan_directory(dir_path: String, recursive: bool, result: Dictionary = {}) -> Dictionary:
	if result.is_empty():
		result = {
			"dir_path": dir_path,
			"file_count": 0,
			"scan_count": 0,
			"files": [],
			"errors": []
		}

	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		result["errors"].append("Cannot open directory: %s" % dir_path)
		return result

	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if entry.begins_with("."):
			entry = dir.get_next()
			continue

		var full_path: String = "%s%s%s" % [dir_path, "/" if not dir_path.ends_with("/") else "", entry]

		if dir.current_is_dir():
			if recursive:
				_scan_directory(full_path, true, result)
		else:
			result["file_count"] += 1
			var file_type: String = _detect_file_type(entry)
			if not file_type.is_empty():
				var scan: Dictionary = scan_file(full_path)
				result["files"].append(scan)
				result["scan_count"] += 1

		entry = dir.get_next()
	dir.list_dir_end()

	return result


func _detect_file_type(path: String) -> String:
	var lower: String = path.to_lower()
	if lower.ends_with(".gd"):
		return SOURCE_GDSCRIPT
	if lower.ends_with(".tscn"):
		return SOURCE_TSCN
	return ""


func _line_at(source: String, byte_position: int) -> int:
	var line: int = 1
	for i: int in range(byte_position):
		if source[i] == "\n":
			line += 1
	return line


func _decorate(items: Array[Dictionary], file_path: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Dictionary in items:
		item["file"] = file_path
		result.append(item)
	return result


func _line_starts_multiline(trimmed: String) -> bool:
	return _count_triple_quotes(trimmed) % 2 == 1


func _line_ends_multiline(line: String) -> bool:
	return _count_triple_quotes(line) % 2 == 1


func _count_triple_quotes(line: String) -> int:
	var count: int = 0
	var pos: int = 0
	while true:
		pos = line.find("\"\"\"", pos)
		if pos == -1:
			break
		count += 1
		pos += 3
	return count
