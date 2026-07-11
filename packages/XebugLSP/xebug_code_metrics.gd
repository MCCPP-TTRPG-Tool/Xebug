## Code metrics engine consuming LSP data for project health analysis.
##
## Ingests [code]documentSymbol[/code], [code]publishDiagnostics[/code],
## and [code]references[/code] results from the LSP client and exposes
## per-file and project-wide metric summaries.
##
## [b]Metrics tracked:[/b]
## - Symbol counts (classes, methods, functions, variables, signals)
## - Diagnostic density (errors, warnings per file)
## - Reference counts per symbol
## - Unused symbol detection
## - Lines-of-code estimates from [member _loc_data]
##
## Used by the [XebugLspBridge] commands [code]metrics.file[/code] and
## [code]metrics.project[/code], and by the metrics dashboard panel.
class_name XebugCodeMetrics
extends RefCounted

## Symbol kind constants (LSP subset).
const KIND_FILE: int = 1
const KIND_CLASS: int = 5
const KIND_METHOD: int = 6
const KIND_PROPERTY: int = 7
const KIND_FUNCTION: int = 12
const KIND_VARIABLE: int = 13
const KIND_CONSTANT: int = 14
const KIND_ENUM: int = 10
const KIND_SIGNAL: int = 24

## Symbol kind display labels.
const KIND_LABELS: Dictionary = {
	KIND_CLASS: "classes",
	KIND_METHOD: "methods",
	KIND_PROPERTY: "properties",
	KIND_FUNCTION: "functions",
	KIND_VARIABLE: "variables",
	KIND_CONSTANT: "constants",
	KIND_ENUM: "enums",
	KIND_SIGNAL: "signals",
}

## Per-file data: [code]{file_path: {metrics}}[/code].
var _files: Dictionary = {}

## Known document URIs to file paths for reverse lookup.
var _uri_index: Dictionary = {}


# ------------------------------------------------------------------ Ingestion

## Processes a [code]documentSymbol[/code] response for a file.
##
## Computes symbol counts and stores total lines-of-code from the
## symbol ranges.  Call this when LSP returns a documentSymbol result.
func ingest_symbols(file_path: String, symbols: Array, loc_estimate: int = 0) -> void:
	var file_data: Dictionary = _ensure_file(file_path)
	file_data["symbols"] = symbols
	file_data["symbol_count"] = _count_all_symbols(symbols)
	file_data["kind_counts"] = _count_kinds(symbols)
	if loc_estimate > 0:
		file_data["loc"] = loc_estimate
	file_data["has_symbols"] = true


## Records diagnostics for a file URI.
##
## Stores error and warning counts.  Use [method resolve_uri] to
## link the URI to a file path before calling this.
func ingest_diagnostics(file_path: String, diagnostics: Array) -> void:
	var file_data: Dictionary = _ensure_file(file_path)
	file_data["diagnostics"] = diagnostics
	var diag_counts: Dictionary = _count_diagnostics(diagnostics)
	file_data["errors"] = diag_counts.get("errors", 0)
	file_data["warnings"] = diag_counts.get("warnings", 0)
	file_data["info"] = diag_counts.get("info", 0)
	file_data["total_diagnostics"] = diag_counts.get("total", 0)


## Records reference results for a symbol at file:line.
##
## Stores the reference count and marks the symbol as "has references"
## if any were found.
func ingest_references(file_path: String, line: int, references: Array) -> void:
	var file_data: Dictionary = _ensure_file(file_path)
	var ref_key: String = "refs:%d" % line
	file_data[ref_key] = references
	file_data[ref_key + "_count"] = references.size()


## Registers a URI-to-file mapping so diagnostics and other URI-based
## data can be associated with a file path.
func resolve_uri(uri: String, file_path: String) -> void:
	_uri_index[uri] = file_path


## Stores a lines-of-code estimate for a file (from a [code]didOpen[/code] or scan).
func ingest_loc(file_path: String, line_count: int) -> void:
	var file_data: Dictionary = _ensure_file(file_path)
	file_data["loc"] = line_count


# ------------------------------------------------------------------ Queries

## Returns the complete metric dictionary for a single file.
func get_file_metrics(file_path: String) -> Dictionary:
	var data: Dictionary = _files.get(file_path, {})
	return _build_metric_summary(data, file_path)


## Returns an aggregate metric dictionary across all known files.
func get_project_metrics() -> Dictionary:
	var totals: Dictionary = {
		"files_analyzed": _files.size(),
		"total_classes": 0,
		"total_methods": 0,
		"total_functions": 0,
		"total_variables": 0,
		"total_signals": 0,
		"total_constants": 0,
		"total_errors": 0,
		"total_warnings": 0,
		"total_info": 0,
		"total_loc": 0,
		"total_symbols": 0,
		"unused_symbol_count": 0,
	}

	for file_path: String in _files:
		var file_data: Dictionary = _files[file_path] as Dictionary
		var kinds: Dictionary = file_data.get("kind_counts", {}) as Dictionary
		totals["total_classes"] += kinds.get("classes", 0)
		totals["total_methods"] += kinds.get("methods", 0)
		totals["total_functions"] += kinds.get("functions", 0)
		totals["total_variables"] += kinds.get("variables", 0)
		totals["total_signals"] += kinds.get("signals", 0)
		totals["total_constants"] += kinds.get("constants", 0)
		totals["total_errors"] += file_data.get("errors", 0)
		totals["total_warnings"] += file_data.get("warnings", 0)
		totals["total_info"] += file_data.get("info", 0)
		totals["total_loc"] += file_data.get("loc", 0)
		totals["total_symbols"] += file_data.get("symbol_count", 0)

	# Detect unused symbols.
	totals["unused_symbol_count"] = _count_unused_symbols()

	return totals


## Detects symbols across all files that have zero references.
##
## Returns an array of [code]{file, name, kind, line}[/code] dictionaries.
func find_unused_symbols() -> Array:
	var unused: Array = []
	for file_path: String in _files:
		var file_data: Dictionary = _files[file_path] as Dictionary
		var symbols: Array = file_data.get("symbols", []) as Array
		_collect_unused(file_path, symbols, unused, file_data)
	return unused


## Finds the file path that a URI maps to, or empty string.
func file_for_uri(uri: String) -> String:
	return _uri_index.get(uri, "") as String


## Resets all stored data.
func clear() -> void:
	_files.clear()
	_uri_index.clear()


# ------------------------------------------------------------------ Internal: file management

func _ensure_file(file_path: String) -> Dictionary:
	if not _files.has(file_path):
		_files[file_path] = {}
	return _files[file_path] as Dictionary


# ------------------------------------------------------------------ Internal: counting

func _count_all_symbols(symbols: Array) -> int:
	var count: int = symbols.size()
	for sym: Variant in symbols:
		if sym is Dictionary:
			var children: Variant = (sym as Dictionary).get("children", [])
			if children is Array:
				count += _count_all_symbols(children as Array)
	return count


func _count_kinds(symbols: Array) -> Dictionary:
	var counts: Dictionary = {}
	_accumulate_kinds(symbols, counts)
	return counts


func _accumulate_kinds(symbols: Array, counts: Dictionary) -> void:
	for sym: Variant in symbols:
		if not sym is Dictionary:
			continue
		var kind: int = (sym as Dictionary).get("kind", 0) as int
		var label: String = KIND_LABELS.get(kind, "other")
		counts[label] = counts.get(label, 0) + 1
		var children: Variant = (sym as Dictionary).get("children", [])
		if children is Array:
			_accumulate_kinds(children as Array, counts)


func _count_diagnostics(diagnostics: Array) -> Dictionary:
	var counts: Dictionary = {"errors": 0, "warnings": 0, "info": 0, "total": diagnostics.size()}
	for d: Variant in diagnostics:
		if not d is Dictionary:
			continue
		var severity: int = (d as Dictionary).get("severity", -1) as int
		match severity:
			1: counts["errors"] += 1  # SEVERITY_ERROR
			2: counts["warnings"] += 1  # SEVERITY_WARNING
			_: counts["info"] += 1
	return counts


func _count_unused_symbols() -> int:
	var unused_count: int = 0
	for file_path: String in _files:
		var file_data: Dictionary = _files[file_path] as Dictionary
		var symbols: Array = file_data.get("symbols", []) as Array
		unused_count += _count_unused_recursive(file_path, symbols, file_data)
	return unused_count


func _count_unused_recursive(file_path: String, symbols: Array, file_data: Dictionary) -> int:
	var count: int = 0
	for sym: Variant in symbols:
		if not sym is Dictionary:
			continue
		var s: Dictionary = sym as Dictionary
		var name: String = s.get("name", "") as String
		var kind: int = s.get("kind", 0) as int
		var sel: Dictionary = s.get("selectionRange", {}) as Dictionary
		var start: Dictionary = sel.get("start", {}) as Dictionary
		var line: int = start.get("line", 0) as int

		# Skip low-interest kinds.
		if kind != KIND_CLASS and kind != KIND_METHOD and kind != KIND_FUNCTION and kind != KIND_SIGNAL:
			pass  # Still count children but don't flag as unused.

		var ref_key: String = "refs:%d_count" % line
		var ref_count: int = file_data.get(ref_key, 0) as int
		if ref_count == 0:
			count += 1

		var children: Variant = s.get("children", [])
		if children is Array:
			count += _count_unused_recursive(file_path, children as Array, file_data)
	return count


func _collect_unused(file_path: String, symbols: Array, unused: Array, file_data: Dictionary) -> void:
	for sym: Variant in symbols:
		if not sym is Dictionary:
			continue
		var s: Dictionary = sym as Dictionary
		var name: String = s.get("name", "") as String
		var kind: int = s.get("kind", 0) as int
		var sel: Dictionary = s.get("selectionRange", {}) as Dictionary
		var start: Dictionary = sel.get("start", {}) as Dictionary
		var line: int = start.get("line", -1) as int

		var ref_key: String = "refs:%d_count" % line
		var ref_count: int = file_data.get(ref_key, -1) as int
		if ref_count == 0 and (kind == KIND_CLASS or kind == KIND_METHOD or kind == KIND_FUNCTION or kind == KIND_SIGNAL):
			unused.append({
				"file": file_path,
				"name": name,
				"kind": KIND_LABELS.get(kind, "other"),
				"line": line,
			})

		var children: Variant = s.get("children", [])
		if children is Array:
			_collect_unused(file_path, children as Array, unused, file_data)


# ------------------------------------------------------------------ Internal: summary building

func _build_metric_summary(file_data: Dictionary, file_path: String) -> Dictionary:
	var kinds: Dictionary = file_data.get("kind_counts", {}) as Dictionary
	return {
		"file": file_path,
		"loc": file_data.get("loc", 0),
		"symbol_count": file_data.get("symbol_count", 0),
		"classes": kinds.get("classes", 0),
		"methods": kinds.get("methods", 0),
		"functions": kinds.get("functions", 0),
		"variables": kinds.get("variables", 0),
		"signals": kinds.get("signals", 0),
		"constants": kinds.get("constants", 0),
		"errors": file_data.get("errors", 0),
		"warnings": file_data.get("warnings", 0),
		"info": file_data.get("info", 0),
		"total_diagnostics": file_data.get("total_diagnostics", 0),
	}


## Formats a metric dictionary into a human-readable multi-line string.
static func format_metrics(metrics: Dictionary) -> String:
	var lines: PackedStringArray = PackedStringArray()
	if metrics.has("files_analyzed"):
		lines.append("Project Metrics")
		lines.append("  Files analyzed: " + str(metrics.get("files_analyzed", 0)))
	else:
		lines.append("File: " + str(metrics.get("file", "?")))

	if metrics.has("loc") and metrics.get("loc", 0) > 0:
		lines.append("  Lines of code: " + str(metrics.get("loc", 0)))
	lines.append("  Total symbols: " + str(metrics.get("symbol_count", 0)))
	lines.append("  Classes:  " + str(metrics.get("classes", 0)))
	lines.append("  Methods:  " + str(metrics.get("methods", 0)))
	lines.append("  Functions:" + str(metrics.get("functions", 0)))
	if metrics.has("variables"):
		lines.append("  Variables:" + str(metrics.get("variables", 0)))
	if metrics.has("signals"):
		lines.append("  Signals:  " + str(metrics.get("signals", 0)))
	if metrics.has("constants"):
		lines.append("  Constants:" + str(metrics.get("constants", 0)))
	if metrics.has("total_errors") or metrics.has("errors"):
		var errs: int = metrics.get("total_errors", metrics.get("errors", 0))
		var warns: int = metrics.get("total_warnings", metrics.get("warnings", 0))
		lines.append("  Errors:   " + str(errs))
		lines.append("  Warnings: " + str(warns))
	if metrics.has("unused_symbol_count"):
		lines.append("  Unused symbols: " + str(metrics.get("unused_symbol_count", 0)))

	return "\n".join(lines)
