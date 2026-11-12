## Cross-reference engine for signal audit reports.
##
## Composes [SignalSourceTools] scan data to produce categorized reports:
## - [method audit] — full report: healthy, orphaned, broken, warnings
## - [method find_orphans] — signals declared but never used
## - [method trace_signal] — follow one signal across all files
##
## Designed as the GDScript equivalent of the proposed MCP tool
## [code]audit_gdscript_signal_health[/code].
class_name SignalHealthAudit
extends RefCounted


const CATEGORY_HEALTHY: String = "healthy"
const CATEGORY_ORPHANED: String = "orphaned"
const CATEGORY_BROKEN: String = "broken"

const BUILTIN_METHODS: Dictionary = {
	"_init": true,
	"_ready": true,
	"_process": true,
	"_physics_process": true,
	"_input": true,
	"_unhandled_input": true,
	"_unhandled_key_input": true,
	"_notification": true,
	"_enter_tree": true,
	"_exit_tree": true,
	"queue_free": true,
	"free": true,
	"set_deferred": true,
	"call_deferred": true,
	"emit_signal": true,
	"call": true,
	"callv": true,
	"bind": true,
	"unbind": true,
	"is_connected": true,
	"connect": true,
	"disconnect": true,
	"get": true,
	"set": true,
	"has_method": true,
	"duplicate": true,
	"print": true,
	"push_warning": true,
	"push_error": true
}


## Runs a full audit on scan data from [method SignalSourceTools.scan_project].
## The caller's scan dictionaries are never mutated.
## [return] {healthy, orphaned, broken, warnings, summary: {total_signals, ...}}
func audit(scan_data: Dictionary) -> Dictionary:
	var report: Dictionary = _init_report(scan_data)

	var all_signals: Dictionary = {}
	var functions_by_file: Dictionary = {}
	var all_function_names: Dictionary = {}
	var all_connections: Array[Dictionary] = []
	var all_emits: Array[Dictionary] = []

	for file_scan: Dictionary in scan_data.get("files", []):
		var path: String = String(file_scan.get("path", ""))

		var file_functions: Dictionary = {}
		for func_def: Dictionary in file_scan.get("functions", []):
			var fname: String = String(func_def.get("name", ""))
			if fname.is_empty():
				continue
			file_functions[fname] = true
			all_function_names[fname] = true
		functions_by_file[path] = file_functions

		for decl: Dictionary in file_scan.get("declared", []):
			var name: String = String(decl.get("name", ""))
			if name.is_empty():
				continue
			if not all_signals.has(name):
				all_signals[name] = {"declarations": [], "connections": [], "emits": []}
			all_signals[name]["declarations"].append({
				"file": path,
				"line": int(decl.get("line", 0)),
				"params": String(decl.get("params", ""))
			})

		for conn: Dictionary in file_scan.get("connections", []):
			var decorated_conn: Dictionary = conn.duplicate(true)
			decorated_conn["_file"] = path
			all_connections.append(decorated_conn)

		for emit: Dictionary in file_scan.get("emits", []):
			var decorated_emit: Dictionary = emit.duplicate(true)
			decorated_emit["_file"] = path
			all_emits.append(decorated_emit)

	report["summary"]["total_signals"] = all_signals.size()
	report["summary"]["total_connections"] = all_connections.size()
	report["summary"]["total_emits"] = all_emits.size()

	var signal_names: Array = all_signals.keys()
	signal_names.sort()

	for sig_name: String in signal_names:
		var sig_data: Dictionary = all_signals[sig_name]
		var in_connects: Array = _filter_by_signal(all_connections, sig_name)
		var in_emits: Array = _filter_by_signal(all_emits, sig_name)

		var broken_items: Array[Dictionary] = _find_broken_connections(
			in_connects, functions_by_file, all_function_names
		)
		var has_any_broken: bool = not broken_items.is_empty()

		for broken_item: Dictionary in broken_items:
			report["broken"].append(broken_item)

		if has_any_broken:
			report["broken"].append({
				"signal_name": sig_name,
				"declared_in": sig_data["declarations"],
				"broken_connections": true
			})

		var is_orphaned: bool = in_connects.is_empty() and in_emits.is_empty()
		if is_orphaned:
			report["orphaned"].append({
				"signal_name": sig_name,
				"declared_in": sig_data["declarations"],
				"reason": "Declared but never connected or emitted."
			})
		elif not has_any_broken:
			report["healthy"].append({
				"signal_name": sig_name,
				"declared_in": sig_data["declarations"],
				"connection_count": in_connects.size(),
				"emit_count": in_emits.size()
			})

	report["broken"] = _deduplicate_broken(report["broken"])
	report["summary"]["total_healthy"] = report["healthy"].size()
	report["summary"]["total_orphaned"] = report["orphaned"].size()
	report["summary"]["total_broken"] = report["broken"].size()

	return report


## Returns only orphaned signals from scan data.
func find_orphans(scan_data: Dictionary) -> Array:
	return audit(scan_data).get("orphaned", [])


## Traces one signal name across all scanned files.
## [return] {signal_name, declared_in, connected_from, emitted_from}
func trace_signal(signal_name: String, scan_data: Dictionary) -> Dictionary:
	var trace: Dictionary = {
		"signal_name": signal_name,
		"declared_in": [],
		"connected_from": [],
		"emitted_from": []
	}

	for file_scan: Dictionary in scan_data.get("files", []):
		var path: String = String(file_scan.get("path", ""))

		for decl: Dictionary in file_scan.get("declared", []):
			if String(decl.get("name", "")) == signal_name:
				trace["declared_in"].append({
					"file": path,
					"line": int(decl.get("line", 0)),
					"params": String(decl.get("params", ""))
				})

		for conn: Dictionary in file_scan.get("connections", []):
			if String(conn.get("signal_name", "")) == signal_name:
				trace["connected_from"].append({
					"file": path,
					"line": int(conn.get("line", 0)),
					"target_method": String(conn.get("target_method", "?")),
					"source": String(conn.get("source", ""))
				})

		for emit: Dictionary in file_scan.get("emits", []):
			if String(emit.get("signal_name", "")) == signal_name:
				trace["emitted_from"].append({
					"file": path,
					"line": int(emit.get("line", 0)),
					"is_emit_signal": bool(emit.get("is_emit_signal", false))
				})

	return trace


# ── Internal ───────────────────────────────────────────────────────


func _init_report(scan_data: Dictionary) -> Dictionary:
	return {
		"healthy": [],
		"orphaned": [],
		"broken": [],
		"warnings": [],
		"summary": {
			"total_signals": 0,
			"total_connections": 0,
			"total_emits": 0,
			"total_healthy": 0,
			"total_orphaned": 0,
			"total_broken": 0,
			"files_scanned": int(scan_data.get("scan_count", 0))
		}
	}


func _filter_by_signal(items: Array, signal_name: String) -> Array:
	var result: Array = []
	for item: Dictionary in items:
		if String(item.get("signal_name", "")) == signal_name:
			result.append(item)
	return result


func _find_broken_connections(
	connections: Array,
	functions_by_file: Dictionary,
	all_function_names: Dictionary
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for conn: Dictionary in connections:
		var classification: Dictionary = _classify_target(conn, functions_by_file, all_function_names)
		if not bool(classification.get("broken", false)):
			continue
		result.append({
			"signal_name": String(conn.get("signal_name", "")),
			"file": String(conn.get("_file", "")),
			"line": int(conn.get("line", 0)),
			"target_method": String(conn.get("target_method", "")),
			"reason": String(classification.get("reason", "")),
			"confidence": String(classification.get("confidence", "low"))
		})
	return result


func _classify_target(
	conn: Dictionary,
	functions_by_file: Dictionary,
	all_function_names: Dictionary
) -> Dictionary:
	var target: String = String(conn.get("target_method", "")).strip_edges()
	if _is_never_broken_target(target):
		return {"broken": false}

	var file_path: String = String(conn.get("_file", ""))
	var file_functions: Dictionary = functions_by_file.get(file_path, {})
	var receiver: String = String(conn.get("receiver", ""))
	var is_callable: bool = bool(conn.get("is_callable", false))

	if is_callable or receiver == "self":
		if file_functions.has(target):
			return {"broken": false}
		return {
			"broken": true,
			"confidence": "high",
			"reason": "Method '%s' is not defined in %s." % [target, file_path]
		}

	if not receiver.is_empty() or target.contains("."):
		return {"broken": false, "confidence": "low"}

	if file_functions.has(target):
		return {"broken": false}
	if all_function_names.has(target):
		return {"broken": false, "confidence": "low"}
	return {
		"broken": true,
		"confidence": "low",
		"reason": "Method '%s' not found in any scanned file." % target
	}


func _is_never_broken_target(target: String) -> bool:
	if target.is_empty() or target == "?" or target == "self" or target == "Callable":
		return true
	if target.contains("(") or target.contains(")") or target.contains(" ") or target.contains("\t"):
		return true
	return BUILTIN_METHODS.has(target)


func _deduplicate_broken(broken: Array) -> Array:
	var seen: Dictionary = {}
	var result: Array = []
	for entry: Dictionary in broken:
		if entry.has("reason") and entry.has("file") and entry.has("line"):
			var key: String = "%s::%s::%d" % [
				String(entry.get("signal_name", "")),
				String(entry.get("file", "")),
				int(entry.get("line", 0))
			]
			if not seen.has(key):
				seen[key] = true
				result.append(entry)
		else:
			result.append(entry)
	return result
