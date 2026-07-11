## Diagnostics panel consuming LSP [code]textDocument/publishDiagnostics[/code] pushes.
##
## Accumulates warnings and errors across all open documents and displays
## them in a filterable, sortable list.  Double-clicking an entry opens
## the file at the diagnostic location.
##
## Does [b]not[/b] own an LSP client — the plugin feeds diagnostics via
## [method add_diagnostics] when the LSP client emits them.
class_name XebugDiagnosticsPanel
extends VBoxContainer

## Emitted when the user double-clicks a diagnostic entry.
## [param file_path] The script resource path.
## [param line] The 0-based line number to navigate to.
signal open_file_requested(file_path: String, line: int)

const SEVERITY_ERROR: int = 1
const SEVERITY_WARNING: int = 2
const SEVERITY_INFO: int = 3
const SEVERITY_HINT: int = 4

const SEVERITY_LABELS: Dictionary = {
	SEVERITY_ERROR: "Error",
	SEVERITY_WARNING: "Warning",
	SEVERITY_INFO: "Info",
	SEVERITY_HINT: "Hint",
}

const SEVERITY_COLORS: Dictionary = {
	SEVERITY_ERROR: Color(0.95, 0.25, 0.25),
	SEVERITY_WARNING: Color(0.95, 0.75, 0.15),
	SEVERITY_INFO: Color(0.3, 0.6, 0.95),
	SEVERITY_HINT: Color(0.55, 0.55, 0.55),
}

var _tree: Tree = null
var _count_label: Label = null
var _severity_filter: OptionButton = null

## All diagnostics indexed by URI: [code]{uri: Array[Dictionary]}[/code].
var _all_diagnostics: Dictionary = {}

## Current severity filter.  -1 means "show all".
var _filter_severity: int = -1


# ------------------------------------------------------------------ Lifecycle

func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	add_theme_constant_override("separation", 4)

	# ---- toolbar ----
	var toolbar: HBoxContainer = HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 8)

	_count_label = Label.new()
	_count_label.text = "No diagnostics"
	toolbar.add_child(_count_label)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(spacer)

	_severity_filter = OptionButton.new()
	_severity_filter.add_item("All")
	_severity_filter.add_item("Errors")
	_severity_filter.add_item("Warnings")
	_severity_filter.add_item("Info")
	_severity_filter.item_selected.connect(_on_filter_changed)
	toolbar.add_child(_severity_filter)

	var clear_btn: Button = Button.new()
	clear_btn.text = "Clear"
	clear_btn.pressed.connect(clear)
	toolbar.add_child(clear_btn)

	add_child(toolbar)

	# ---- tree ----
	_tree = Tree.new()
	_tree.columns = 4
	_tree.set_column_title(0, "File")
	_tree.set_column_title(1, "Line")
	_tree.set_column_title(2, "Message")
	_tree.set_column_title(3, "Severity")
	_tree.set_column_expand(0, false)
	_tree.set_column_expand(1, false)
	_tree.set_column_expand(2, true)
	_tree.set_column_expand(3, false)
	_tree.set_column_custom_minimum_width(0, 140)
	_tree.set_column_custom_minimum_width(1, 44)
	_tree.set_column_custom_minimum_width(3, 64)
	_tree.hide_root = true
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.item_activated.connect(_on_item_activated)
	add_child(_tree)


# ------------------------------------------------------------------ Public API

## Ingests a batch of diagnostics for a given document URI.
##
## Replaces any previously stored diagnostics for [param uri].
## Call this from the plugin's [signal XebugLspClient.diagnostics_received] handler.
func add_diagnostics(uri: String, diagnostics: Array) -> void:
	_all_diagnostics[uri] = diagnostics
	_refresh_list()


## Clears all stored diagnostics and resets the display.
func clear() -> void:
	_all_diagnostics.clear()
	_refresh_list()


## Returns diagnostic counts as [code]{errors: int, warnings: int, info: int, hints: int, total: int}[/code].
func get_counts() -> Dictionary:
	var counts: Dictionary = {"errors": 0, "warnings": 0, "info": 0, "hints": 0, "total": 0}
	for uri: String in _all_diagnostics:
		var diags: Array = _all_diagnostics[uri] as Array
		for d: Variant in diags:
			if not d is Dictionary:
				continue
			var severity: int = (d as Dictionary).get("severity", -1) as int
			match severity:
				SEVERITY_ERROR: counts["errors"] = counts["errors"] + 1
				SEVERITY_WARNING: counts["warnings"] = counts["warnings"] + 1
				SEVERITY_INFO: counts["info"] = counts["info"] + 1
				SEVERITY_HINT: counts["hints"] = counts["hints"] + 1
				_: counts["info"] = counts["info"] + 1
			counts["total"] = counts["total"] + 1
	return counts


# ------------------------------------------------------------------ Internal: list building

func _refresh_list() -> void:
	_tree.clear()

	var total: int = 0
	var visible: int = 0

	var root: TreeItem = _tree.create_item()

	for uri: String in _all_diagnostics:
		var diags: Array = _all_diagnostics[uri] as Array
		var file_name: String = _uri_to_display_path(uri)

		for d: Variant in diags:
			if not d is Dictionary:
				continue
			var diag: Dictionary = d as Dictionary
			var severity: int = diag.get("severity", -1) as int
			total += 1

			if _filter_severity >= 0 and severity != _filter_severity:
				continue
			visible += 1

			var msg: String = diag.get("message", "") as String
			var range_dict: Dictionary = diag.get("range", {}) as Dictionary
			var start: Dictionary = range_dict.get("start", {}) as Dictionary
			var line: int = start.get("line", 0) as int

			var item: TreeItem = _tree.create_item(root)
			item.set_text(0, file_name)
			item.set_text(1, str(line + 1))  # Display 1-based.
			item.set_text(2, msg)
			item.set_text(3, SEVERITY_LABELS.get(severity, "?"))

			var color: Color = SEVERITY_COLORS.get(severity, Color(0.7, 0.7, 0.7))
			item.set_custom_color(3, color)

			item.set_metadata(0, {
				"file": _uri_to_res_path(uri),
				"line": line,
			})
			item.set_tooltip_text(2, msg)

	_update_status(visible, total)


func _update_status(visible: int, total: int) -> void:
	var counts: Dictionary = get_counts()
	var parts: PackedStringArray = PackedStringArray()
	if counts["errors"] > 0:
		parts.append("%d errors" % counts["errors"])
	if counts["warnings"] > 0:
		parts.append("%d warnings" % counts["warnings"])
	if counts["info"] > 0:
		parts.append("%d info" % counts["info"])
	if counts["hints"] > 0:
		parts.append("%d hints" % counts["hints"])

	var label_text: String = "No diagnostics"
	if parts.size() > 0:
		label_text = ", ".join(parts)

	if _filter_severity >= 0 and visible != total:
		label_text += "  (showing %d of %d)" % [visible, total]

	_count_label.text = label_text


# ------------------------------------------------------------------ Internal: interactions

func _on_item_activated() -> void:
	var selected: TreeItem = _tree.get_selected()
	if selected == null:
		return
	var meta: Variant = selected.get_metadata(0)
	if meta is Dictionary:
		var meta_dict: Dictionary = meta as Dictionary
		var file: String = meta_dict.get("file", "") as String
		var line: int = meta_dict.get("line", -1) as int
		if not file.is_empty() and line >= 0:
			open_file_requested.emit(file, line)


func _on_filter_changed(index: int) -> void:
	match index:
		0: _filter_severity = -1       # All
		1: _filter_severity = SEVERITY_ERROR
		2: _filter_severity = SEVERITY_WARNING
		3: _filter_severity = SEVERITY_INFO
	_refresh_list()


# ------------------------------------------------------------------ Internal: path conversion

static func _uri_to_display_path(uri: String) -> String:
	var path: String = uri
	if path.begins_with("file:///"):
		path = path.substr(8)
	# Shorten to filename only for display.
	var file_name: String = path.get_file()
	if file_name.is_empty():
		file_name = path
	return file_name


static func _uri_to_res_path(uri: String) -> String:
	var path: String = uri
	if path.begins_with("file://"):
		# Try to convert back to res://.
		var project_dir: String = ProjectSettings.globalize_path("res://")
		if path.begins_with("file:///"):
			path = path.substr(8)
		elif path.begins_with("file://"):
			path = path.substr(7)
		if path.begins_with(project_dir):
			return "res://" + path.substr(project_dir.length())
	return path
