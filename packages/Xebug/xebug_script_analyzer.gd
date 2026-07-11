## Runtime GDScript file structure analyzer for Xebug.
##
## [XebugScriptAnalyzer] is a lazy singleton that provides a lightweight GDScript
## tokenizer written in pure GDScript. It resolves [code]res://[/code] paths,
## caches parsed results, and registers five commands with [XebugConsole]:
## [code]script.info[/code], [code]script.list_funcs[/code], [code]script.list_signals[/code],
## [code]script.list_vars[/code], and [code]script.hierarchy[/code].
class_name XebugScriptAnalyzer
extends XebugModule


func _init() -> void:
	module_name = "XebugScriptAnalyzer"
	module_version = "1.0.0"
	module_author = "Xebug"
	module_description = "Lightweight GDScript tokenizer and file structure analyzer."

const MAX_CACHE_SIZE: int = 32

static var _instance_ref: Node = null
static var _instantiation_in_progress: bool = false

## Parsed script cache: path -> Dictionary with keys: class_name, extends, tool,
## functions, signals, variables, constants, enums, inner_classes.
var _cache: Dictionary[String, Dictionary] = {}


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
	var self_script: GDScript = load("res://addons/xebug_command_console/xebug_script_analyzer.gd")
	var new_instance = self_script.new()
	new_instance.name = "XebugScriptAnalyzer"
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
	register_command("script.info", Callable(self, "_cmd_info"),
		"Shows full overview of a GDScript file: class_name, extends, functions, signals, variables.",
		"script.info <res://path>")
	register_command("script.list_funcs", Callable(self, "_cmd_list_funcs"),
		"Lists all functions in a GDScript file with signatures.",
		"script.list_funcs <res://path>")
	register_command("script.list_signals", Callable(self, "_cmd_list_signals"),
		"Lists all signals defined in a GDScript file.",
		"script.list_signals <res://path>")
	register_command("script.list_vars", Callable(self, "_cmd_list_vars"),
		"Lists all member variables in a GDScript file.",
		"script.list_vars <res://path>")
	register_command("script.hierarchy", Callable(self, "_cmd_hierarchy"),
		"Shows the class inheritance chain for a GDScript file.",
		"script.hierarchy <res://path>")
	register_command("script.clear_cache", Callable(self, "_cmd_clear_cache"),
		"Clears the parsed script cache.",
		"script.clear_cache")


func _cmd_info(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "command": "script.info", "message": "Usage: script.info <res://path>"}
	var info: Dictionary = _get_script_info(args[0])
	if info.is_empty():
		return {"ok": false, "command": "script.info", "message": "Script not found or unreadable: %s" % args[0]}
	return {"ok": true, "command": "script.info", "message": _format_info(info), "data": info}


func _cmd_list_funcs(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "command": "script.list_funcs", "message": "Usage: script.list_funcs <res://path>"}
	var info: Dictionary = _get_script_info(args[0])
	if info.is_empty():
		return {"ok": false, "command": "script.list_funcs", "message": "Script not found or unreadable: %s" % args[0]}
	var funcs: Array = info.get("functions", [])
	if funcs.is_empty():
		return {"ok": true, "command": "script.list_funcs", "message": "No functions found in %s." % args[0]}
	var lines: PackedStringArray = PackedStringArray()
	for f: Dictionary in funcs:
		var entry: String = f.get("name", "?")
		if not f.get("args", "").is_empty():
			entry += "(" + f.get("args", "") + ")"
		else:
			entry += "()"
		if not f.get("return_type", "").is_empty():
			entry += " -> " + f.get("return_type", "")
		if f.get("static", false):
			entry = "static " + entry
		lines.append(entry)
	return {"ok": true, "command": "script.list_funcs", "message": "\n".join(lines)}


func _cmd_list_signals(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "command": "script.list_signals", "message": "Usage: script.list_signals <res://path>"}
	var info: Dictionary = _get_script_info(args[0])
	if info.is_empty():
		return {"ok": false, "command": "script.list_signals", "message": "Script not found or unreadable: %s" % args[0]}
	var signals: Array = info.get("signals", [])
	if signals.is_empty():
		return {"ok": true, "command": "script.list_signals", "message": "No signals found in %s." % args[0]}
	var lines: PackedStringArray = PackedStringArray()
	for s: Dictionary in signals:
		var entry: String = s.get("name", "?")
		if not s.get("args", "").is_empty():
			entry += "(" + s.get("args", "") + ")"
		else:
			entry += "()"
		lines.append(entry)
	return {"ok": true, "command": "script.list_signals", "message": "\n".join(lines)}


func _cmd_list_vars(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "command": "script.list_vars", "message": "Usage: script.list_vars <res://path>"}
	var info: Dictionary = _get_script_info(args[0])
	if info.is_empty():
		return {"ok": false, "command": "script.list_vars", "message": "Script not found or unreadable: %s" % args[0]}
	var vars: Array = info.get("variables", [])
	if vars.is_empty():
		return {"ok": true, "command": "script.list_vars", "message": "No variables found in %s." % args[0]}
	var lines: PackedStringArray = PackedStringArray()
	for v: Dictionary in vars:
		var entry: String = v.get("name", "?")
		if not v.get("type", "").is_empty():
			entry += ": " + v.get("type", "")
		if v.get("exported", false):
			entry = "@export " + entry
		if v.get("onready", false):
			entry = "@onready " + entry
		lines.append(entry)
	return {"ok": true, "command": "script.list_vars", "message": "\n".join(lines)}


func _cmd_hierarchy(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		return {"ok": false, "command": "script.hierarchy", "message": "Usage: script.hierarchy <res://path>"}
	var info: Dictionary = _get_script_info(args[0])
	if info.is_empty():
		return {"ok": false, "command": "script.hierarchy", "message": "Script not found or unreadable: %s" % args[0]}
	var chain: PackedStringArray = _resolve_hierarchy(args[0], info)
	return {"ok": true, "command": "script.hierarchy", "message": " → ".join(chain)}


func _cmd_clear_cache(_args: PackedStringArray) -> Dictionary:
	var count: int = _cache.size()
	_cache.clear()
	return {"ok": true, "command": "script.clear_cache", "message": "Cleared %d cached script(s)." % count}


## Returns parsed info for a GDScript file, using cache if available.
func _get_script_info(path: String) -> Dictionary:
	var normalized: String = path.strip_edges()
	if normalized.is_empty():
		return {}
	if _cache.has(normalized):
		return _cache[normalized]
	var info: Dictionary = _parse_script_file(normalized)
	if info.is_empty():
		return {}
	_cache[normalized] = info
	if _cache.size() > MAX_CACHE_SIZE:
		var first_key: String = _cache.keys()[0]
		_cache.erase(first_key)
	return info


## Clears the parse cache. Useful if scripts change at runtime.
func clear_cache() -> void:
	_cache.clear()


## Reads and tokenizes a .gd file, returning structured info.
func _parse_script_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path) and not ResourceLoader.exists(path):
		return {}

	var text: String = _read_file(path)
	if text.is_empty():
		return {}

	var cleaned: String = _strip_comments_and_strings(text)
	var lines: PackedStringArray = cleaned.split("\n", false)

	var result: Dictionary = {
		"file_path": path,
		"tool_mode": false,
		"class_name": "",
		"extends": "",
		"functions": [],
		"signals": [],
		"variables": [],
		"constants": [],
		"enums": [],
		"inner_classes": []
	}

	for i in range(lines.size()):
		var line: String = lines[i].strip_edges()
		if line.is_empty():
			continue

		if line.begins_with("@tool"):
			result["tool_mode"] = true
			continue

		var class_match = _match_pattern(line, "^class_name\\s+([A-Za-z_]\\w*)")
		if class_match != null:
			result["class_name"] = class_match.get_string(1)
			continue

		var extends_match = _match_pattern(line, "^extends\\s+(\\S+)")
		if extends_match != null:
			result["extends"] = extends_match.get_string(1)
			continue

		var signal_match = _match_pattern(line, "^signal\\s+([A-Za-z_]\\w*)\\s*\\(([^)]*)\\)")
		if signal_match != null:
			var entry: Dictionary = {
				"name": signal_match.get_string(1),
				"args": signal_match.get_string(2).strip_edges()
			}
			result["signals"].append(entry)
			continue

		var func_match = _match_pattern(line, "^(static\\s+)?func\\s+([A-Za-z_]\\w*)\\s*\\(([^)]*)\\)\\s*(->\\s*(\\S+))?\\s*:")
		if func_match != null:
			var entry: Dictionary = {
				"name": func_match.get_string(2),
				"args": func_match.get_string(3).strip_edges(),
				"return_type": func_match.get_string(5).strip_edges() if func_match.get_string(5) != "" else "",
				"static": func_match.get_string(1).strip_edges() == "static"
			}
			result["functions"].append(entry)
			continue

		var var_match = _match_pattern(line, "^((?:@export\\s+)?(?:@onready\\s+)?(?:@export\\s+)?)var\\s+([A-Za-z_]\\w*)\\s*(?::\\s*(\\S+))?")
		if var_match != null:
			var annotations: String = var_match.get_string(1)
			var entry: Dictionary = {
				"name": var_match.get_string(2),
				"type": var_match.get_string(3).strip_edges() if var_match.get_string(3) != "" else "",
				"exported": annotations.contains("@export"),
				"onready": annotations.contains("@onready")
			}
			result["variables"].append(entry)
			continue

		var const_match = _match_pattern(line, "^const\\s+([A-Za-z_]\\w*)")
		if const_match != null:
			var entry: Dictionary = {
				"name": const_match.get_string(1)
			}
			result["constants"].append(entry)
			continue

		var enum_match = _match_pattern(line, "^enum\\s+([A-Za-z_]\\w*)\\s*\\{")
		if enum_match != null:
			var entry: Dictionary = {
				"name": enum_match.get_string(1)
			}
			result["enums"].append(entry)
			continue

		var class_def_match = _match_pattern(line, "^class\\s+([A-Za-z_]\\w*)")
		if class_def_match != null:
			var entry: Dictionary = {
				"name": class_def_match.get_string(1)
			}
			result["inner_classes"].append(entry)
			continue

	return result


func _read_file(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		var res: Resource = ResourceLoader.load(path, "GDScript", ResourceLoader.CACHE_MODE_IGNORE)
		if res != null:
			return str(res.source_code)
		return ""
	var text: String = file.get_as_text()
	file.close()
	return text


## Strips comments and replaces string contents with spaces to avoid false matches.
func _strip_comments_and_strings(text: String) -> String:
	var result: String = ""
	var i: int = 0
	var n: int = text.length()
	var in_string: String = ""  # empty = not in string, "' for single quotes, " for double
	var in_multiline_string: bool = false
	var prev_char: String = ""

	while i < n:
		var ch: String = text[i]
		var next_ch: String = text[i + 1] if i + 1 < n else ""

		if in_string == "" and not in_multiline_string:
			if ch == "#":
				while i < n and text[i] != "\n":
					i += 1
				continue
			elif ch == '"' and next_ch == '"' and i + 2 < n and text[i + 2] == '"':
				in_multiline_string = true
				i += 3
				result += "   "
				continue
			elif ch == "'" and next_ch == "'" and i + 2 < n and text[i + 2] == "'":
				in_multiline_string = true
				i += 3
				result += "   "
				continue
			elif ch == '"':
				in_string = '"'
				result += " "
				i += 1
				continue
			elif ch == "'":
				in_string = "'"
				result += " "
				i += 1
				continue

		elif in_multiline_string:
			if ch == '"' and next_ch == '"' and i + 2 < n and text[i + 2] == '"':
				in_multiline_string = false
				i += 3
				result += "   "
				continue
			elif ch == "'" and next_ch == "'" and i + 2 < n and text[i + 2] == "'":
				in_multiline_string = false
				i += 3
				result += "   "
				continue
			result += " "
			i += 1
			continue

		elif in_string != "":
			if ch == "\\" and in_string == next_ch:
				result += "  "
				i += 2
				continue
			elif ch == in_string:
				in_string = ""
				result += " "
				i += 1
				continue
			result += " "
			i += 1
			continue

		result += ch
		prev_char = ch
		i += 1

	return result


## Compiles and matches a regex pattern against a line.
## Uses a static cache of compiled RegEx objects.
var _regex_cache: Dictionary = {}

func _match_pattern(line: String, pattern: String):
	if not _regex_cache.has(pattern):
		var regex = RegEx.new()
		var compile_result: int = regex.compile(pattern)
		if compile_result != OK:
			return null
		_regex_cache[pattern] = regex
	var regex = _regex_cache[pattern]
	var match_result = regex.search(line)
	return match_result


func _format_info(info: Dictionary) -> String:
	var lines: PackedStringArray = PackedStringArray()
	var cls_name: String = info.get("class_name", "")
	var extends_val: String = info.get("extends", "")
	var header: String = info.get("file_path", "")
	if not cls_name.is_empty():
		header += "  (" + cls_name + ")"
	if info.get("tool_mode", false):
		header += "  @tool"
	lines.append(header)
	if not extends_val.is_empty():
		lines.append("Extends: " + extends_val)

	var funcs: Array = info.get("functions", [])
	if not funcs.is_empty():
		lines.append("Functions: " + str(funcs.size()))

	var signals: Array = info.get("signals", [])
	if not signals.is_empty():
		lines.append("Signals: " + str(signals.size()))

	var vars: Array = info.get("variables", [])
	if not vars.is_empty():
		lines.append("Variables: " + str(vars.size()))

	return "\n".join(lines)


## Resolves the class inheritance chain for a script.
## Walks the extends chain using ClassDB for built-in types.
func _resolve_hierarchy(path: String, info: Dictionary) -> PackedStringArray:
	var chain: PackedStringArray = PackedStringArray()
	var cls_name: String = info.get("class_name", "")
	if not cls_name.is_empty():
		chain.append(cls_name)
	else:
		chain.append(path.get_file())

	var extends_val: String = info.get("extends", "")
	while not extends_val.is_empty():
		chain.append(extends_val)

		# If extends is a res:// path, parse that script too
		if extends_val.begins_with("res://"):
			if _cache.has(extends_val):
				var parent_info: Dictionary = _cache[extends_val]
				extends_val = parent_info.get("extends", "")
			else:
				var parent_parsed: Dictionary = _parse_script_file(extends_val)
				if not parent_parsed.is_empty():
					_cache[extends_val] = parent_parsed
					var parent_class_name: String = parent_parsed.get("class_name", "")
					if not parent_class_name.is_empty():
						chain.append(parent_class_name)
					extends_val = parent_parsed.get("extends", "")
				else:
					extends_val = ""
			continue

		# Try to resolve as a built-in class via ClassDB
		var parent: String = ClassDB.get_parent_class(extends_val)
		if parent.is_empty():
			extends_val = ""
		else:
			extends_val = parent

	return chain
