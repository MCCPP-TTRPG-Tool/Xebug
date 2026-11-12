## One-scan snapshot cache for the signal visualizer.
##
## A cold or forced [method get_snapshot] runs the scanner exactly once for the
## active scope, derives the audit report and model from that same scan, and
## returns the three together. No UI or editor symbols are referenced.
class_name SignalScanCache
extends RefCounted


const DEFAULT_SCOPE: String = "res://"

var _tools: SignalSourceTools = null
var _auditor: SignalHealthAudit = null
var _scan: Dictionary = {}
var _report: Dictionary = {}
var _model: SignalVizModel = null
var _valid: bool = false
var _scope: String = DEFAULT_SCOPE
var _generation: int = 0
var _stamp: String = ""


func _init() -> void:
	_tools = SignalSourceTools.new()
	_auditor = SignalHealthAudit.new()


## Sets the scan scope. Empty input resets to [code]res://[/code]. Changing the
## scope invalidates any existing snapshot.
func set_scope(dir_path: String) -> void:
	var new_scope: String = dir_path.strip_edges()
	if new_scope.is_empty():
		new_scope = DEFAULT_SCOPE
	if new_scope == _scope:
		return
	_scope = new_scope
	invalidate()


## Returns the active scan scope.
func scope() -> String:
	return _scope


## Returns the current snapshot, scanning at most once per build.
## [param force] invalidates first so the next build is always fresh.
## The returned dictionary is [code]{scan, report, model, generation, stamp}[/code].
func get_snapshot(force: bool = false) -> Dictionary:
	if force:
		invalidate()
	if not _valid or _model == null:
		_scan = _perform_scan(_scope)
		_report = _auditor.audit(_scan)
		_model = SignalVizModel.from_scan(_scan, _report)
		_generation += 1
		_stamp = _build_stamp(_scan)
		_valid = true
	return {
		"scan": _scan,
		"report": _report,
		"model": _model,
		"generation": _generation,
		"stamp": _stamp
	}


## Drops the cached scan, report, model, and stamp. Generation stays monotonic.
func invalidate() -> void:
	_scan = {}
	_report = {}
	_model = null
	_valid = false
	_stamp = ""


## Returns true when a snapshot is cached and ready.
func is_valid() -> bool:
	return _valid and _model != null


## Returns the number of snapshots built by this cache.
func generation() -> int:
	return _generation


## Returns the display stamp for the cached scan, or an empty string before the
## first snapshot.
func stamp() -> String:
	return _stamp


# ── Internal ───────────────────────────────────────────────────────


## Performs the directory scan. Overridable by test doubles; must never be
## called more than once per cache build.
func _perform_scan(scope_path: String) -> Dictionary:
	return _tools.scan_directory(scope_path, true)


func _build_stamp(scan: Dictionary) -> String:
	var files: Array = scan.get("files", [])
	var file_count: int = int(scan.get("scan_count", files.size()))
	var max_mtime: int = 0
	for item: Variant in files:
		if not item is Dictionary:
			continue
		var path: String = String((item as Dictionary).get("path", ""))
		if path.is_empty():
			continue
		var mtime: int = FileAccess.get_modified_time(path)
		if mtime > max_mtime:
			max_mtime = mtime
	return "%d files @ %d" % [file_count, max_mtime]