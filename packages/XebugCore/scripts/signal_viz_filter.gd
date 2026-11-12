## Query and category filter for the signal visualizer.
##
## Category toggles are hard filters. Queries are a spotlight: callers use
## [method matches_query] to dim, not hide, non-matching elements. The
## [code]allows_*[/code] methods never hide anything because of a query.
class_name SignalVizFilter
extends RefCounted


## Case-insensitive signal-name spotlight query. Empty disables signal matching.
var signal_query: String = ""
## Case-insensitive file-path spotlight query. Empty disables file matching.
var file_query: String = ""

var show_declared: bool = true
var show_connected: bool = true
var show_emitted: bool = true
var show_broken: bool = true
var show_orphaned: bool = true
var show_builtins: bool = true
var show_healthy: bool = true


func _init() -> void:
	signal_query = ""
	file_query = ""
	show_declared = true
	show_connected = true
	show_emitted = true
	show_broken = true
	show_orphaned = true
	show_builtins = true
	show_healthy = true


## Returns true when [param entry] passes the hard category filters.
## The spotlight query is intentionally ignored here.
func allows_signal(name: String, entry: Dictionary) -> bool:
	if not show_builtins and bool(entry.get("builtin", false)):
		return false

	var state: String = String(entry.get("state", "healthy"))
	if state == "broken":
		return show_broken
	if state == "orphaned":
		return show_orphaned
	if not show_healthy:
		return false

	var connections: Array = entry.get("connections", [])
	var emits: Array = entry.get("emits", [])
	var declarations: Array = entry.get("declarations", [])

	if not connections.is_empty() and show_connected:
		return true
	if not emits.is_empty() and show_emitted:
		return true
	if not declarations.is_empty() and connections.is_empty() and emits.is_empty():
		return show_declared
	if declarations.is_empty() and connections.is_empty() and emits.is_empty():
		return false
	return false


## Returns true when [param row] passes the hard category filters.
## Directory rows and signal-free files always survive. The spotlight query is
## intentionally ignored here.
func allows_file(path: String, row: Dictionary) -> bool:
	if bool(row.get("is_dir", false)):
		return true
	var signal_count: int = int(row.get("signal_count", 0))
	var connection_count: int = int(row.get("connection_count", 0))
	if signal_count == 0 and connection_count == 0:
		return true
	return show_declared or show_connected or show_emitted or show_broken or show_orphaned


## Returns true when [param edge] passes the hard category filters.
## The spotlight query is intentionally ignored here.
func allows_edge(edge: Dictionary) -> bool:
	var kind: String = String(edge.get("kind", ""))
	var allowed: bool = true
	match kind:
		"declared":
			allowed = show_declared
		"connected":
			allowed = show_connected
		"emitted":
			allowed = show_emitted
		"broken":
			allowed = show_broken
		_:
			allowed = true
	if not allowed:
		return false

	if not show_builtins and bool(edge.get("builtin", false)):
		return false

	var state: String = String(edge.get("state", ""))
	if state == "orphaned" and not show_orphaned:
		return false
	if state == "healthy" and not show_healthy:
		return false
	return true


## Returns true when either spotlight query has non-whitespace text.
func has_query() -> bool:
	return not signal_query.strip_edges().is_empty() or not file_query.strip_edges().is_empty()


## Returns true when [param text] matches at least one active spotlight query.
## With no active query this always returns true.
func matches_query(text: String) -> bool:
	var signal_needle: String = signal_query.strip_edges().to_lower()
	var file_needle: String = file_query.strip_edges().to_lower()
	if signal_needle.is_empty() and file_needle.is_empty():
		return true
	var haystack: String = text.to_lower()
	if not signal_needle.is_empty() and haystack.contains(signal_needle):
		return true
	if not file_needle.is_empty() and haystack.contains(file_needle):
		return true
	return false


## Serializes every filter property into a plain dictionary.
func to_dict() -> Dictionary:
	return {
		"signal_query": signal_query,
		"file_query": file_query,
		"show_declared": show_declared,
		"show_connected": show_connected,
		"show_emitted": show_emitted,
		"show_broken": show_broken,
		"show_orphaned": show_orphaned,
		"show_builtins": show_builtins,
		"show_healthy": show_healthy
	}


## Rebuilds a filter from [param data], tolerating missing keys.
static func from_dict(data: Dictionary) -> SignalVizFilter:
	var filter: SignalVizFilter = SignalVizFilter.new()
	filter.signal_query = String(data.get("signal_query", ""))
	filter.file_query = String(data.get("file_query", ""))
	filter.show_declared = bool(data.get("show_declared", true))
	filter.show_connected = bool(data.get("show_connected", true))
	filter.show_emitted = bool(data.get("show_emitted", true))
	filter.show_broken = bool(data.get("show_broken", true))
	filter.show_orphaned = bool(data.get("show_orphaned", true))
	filter.show_builtins = bool(data.get("show_builtins", true))
	filter.show_healthy = bool(data.get("show_healthy", true))
	return filter