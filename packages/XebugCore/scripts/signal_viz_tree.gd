## Builds and flattens the project filesystem tree for the signal visualizer.
##
## The tree is derived from [SignalVizModel.file_paths] and carries signal and
## connection counts per file. Directory rows aggregate their descendants.
class_name SignalVizTree
extends RefCounted


const ROOT_PATH: String = "res://"


## Builds the root node for [param model]. The root is always [code]res://[/code].
## Children are ordered directories first, then files, each alphabetically.
static func build(model: SignalVizModel) -> Dictionary:
	var root: Dictionary = {
		"name": ROOT_PATH,
		"path": ROOT_PATH,
		"is_dir": true,
		"is_file": false,
		"file_type": "",
		"children": [],
		"signal_count": 0,
		"connection_count": 0
	}

	if model == null:
		return root

	for file_path: String in model.file_paths():
		if file_path.is_empty() or file_path == ROOT_PATH:
			continue
		var file_entry: Dictionary = model.find_file(file_path)
		_insert_file(root, file_path, file_entry)

	_sort_recursive(root)
	_aggregate_counts(root)
	return root


## Flattens [param root] into display rows, emitting the root as row 0 at depth 0.
## [param expanded] maps directory paths to an expanded flag. The root is always
## expanded regardless of the dictionary contents.
static func flatten(root: Dictionary, expanded: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	_flatten_node(root, 0, true, expanded, rows)
	return rows


## Returns an expansion dictionary with every directory path set to [code]true[/code].
static func default_expansion(root: Dictionary) -> Dictionary:
	var expansion: Dictionary = {}
	_collect_dirs(root, expansion)
	return expansion


## Returns a mapping of row path to flattened row index.
static func anchors(rows: Array[Dictionary]) -> Dictionary:
	var result: Dictionary = {}
	for index: int in range(rows.size()):
		result[String(rows[index].get("path", ""))] = index
	return result


# ── Internal ───────────────────────────────────────────────────────


static func _insert_file(root: Dictionary, file_path: String, file_entry: Dictionary) -> void:
	var relative: String = file_path
	if relative.begins_with(ROOT_PATH):
		relative = relative.substr(ROOT_PATH.length())
	relative = relative.trim_prefix("/").trim_suffix("/")
	if relative.is_empty():
		return

	var segments: PackedStringArray = relative.split("/")
	var current: Dictionary = root
	for index: int in range(segments.size()):
		var segment: String = segments[index]
		if segment.is_empty():
			continue
		var is_last: bool = index == segments.size() - 1
		var child_path: String = _join_path(String(current.get("path", ROOT_PATH)), segment)
		if is_last:
			var file_type: String = String(file_entry.get("type", ""))
			current["children"].append({
				"name": segment,
				"path": file_path,
				"is_dir": false,
				"is_file": true,
				"file_type": file_type,
				"children": [],
				"signal_count": int(file_entry.get("signal_count", 0)),
				"connection_count": int(file_entry.get("connection_count", 0))
			})
		else:
			current = _ensure_dir(current, segment, child_path)


static func _ensure_dir(parent: Dictionary, name: String, path: String) -> Dictionary:
	for child: Dictionary in parent.get("children", []):
		if bool(child.get("is_dir", false)) and String(child.get("name", "")) == name:
			return child
	var created: Dictionary = {
		"name": name,
		"path": path,
		"is_dir": true,
		"is_file": false,
		"file_type": "",
		"children": [],
		"signal_count": 0,
		"connection_count": 0
	}
	parent["children"].append(created)
	return created


static func _join_path(parent_path: String, name: String) -> String:
	if parent_path.ends_with("/"):
		return parent_path + name
	return parent_path + "/" + name


static func _sort_recursive(node: Dictionary) -> void:
	var children: Array = node.get("children", [])
	children.sort_custom(_compare_children)
	for child: Dictionary in children:
		if bool(child.get("is_dir", false)):
			_sort_recursive(child)


static func _compare_children(a: Dictionary, b: Dictionary) -> bool:
	var a_dir: bool = bool(a.get("is_dir", false))
	var b_dir: bool = bool(b.get("is_dir", false))
	if a_dir != b_dir:
		return a_dir
	var a_name: String = String(a.get("name", "")).to_lower()
	var b_name: String = String(b.get("name", "")).to_lower()
	if a_name == b_name:
		return String(a.get("name", "")) < String(b.get("name", ""))
	return a_name < b_name


static func _aggregate_counts(node: Dictionary) -> void:
	var signal_total: int = 0
	var connection_total: int = 0
	for child: Dictionary in node.get("children", []):
		if bool(child.get("is_dir", false)):
			_aggregate_counts(child)
		signal_total += int(child.get("signal_count", 0))
		connection_total += int(child.get("connection_count", 0))
	if bool(node.get("is_dir", false)):
		node["signal_count"] = signal_total
		node["connection_count"] = connection_total


static func _collect_dirs(node: Dictionary, expansion: Dictionary) -> void:
	if not bool(node.get("is_dir", false)):
		return
	expansion[String(node.get("path", ""))] = true
	for child: Dictionary in node.get("children", []):
		_collect_dirs(child, expansion)


static func _flatten_node(
	node: Dictionary,
	depth: int,
	is_last: bool,
	expanded: Dictionary,
	rows: Array[Dictionary]
) -> void:
	var is_dir: bool = bool(node.get("is_dir", false))
	var path: String = String(node.get("path", ""))
	var is_expanded: bool = is_dir and (depth == 0 or bool(expanded.get(path, false)))

	rows.append({
		"name": String(node.get("name", "")),
		"path": path,
		"depth": depth,
		"is_dir": is_dir,
		"is_file": bool(node.get("is_file", false)),
		"file_type": String(node.get("file_type", "")),
		"expanded": is_expanded,
		"signal_count": int(node.get("signal_count", 0)),
		"connection_count": int(node.get("connection_count", 0)),
		"last": is_last
	})

	if not is_expanded:
		return

	var children: Array = node.get("children", [])
	for index: int in range(children.size()):
		var child: Dictionary = children[index]
		_flatten_node(child, depth + 1, index == children.size() - 1, expanded, rows)