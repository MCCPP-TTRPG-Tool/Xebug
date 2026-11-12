## Godot-style filesystem tree for the Signal Visualizer.
##
## The tree is presentation only: rows, counts, and ordering come from
## [SignalVizTree], which is built from one [SignalVizModel] snapshot. Every row
## stores its `res://` path as metadata and shows the full path as a tooltip.
##
## Selecting a row emits [signal file_selected] or [signal folder_selected];
## activating a file row emits [signal file_activated]. Related paths can be
## highlighted without changing the normal text colors.
##
## @tutorial: planning/Xebug_SignalViz/REDESIGN_V1.1_DIVIDED_VIEW.md
class_name SignalVizFileTree
extends Tree


## Emitted when a file row is selected. [param path] is a `res://` path.
signal file_selected(path: String)
## Emitted when a file row is activated (double-clicked). [param path] is a `res://` path.
signal file_activated(path: String)
## Emitted when a folder row is selected. [param path] is a `res://` path.
signal folder_selected(path: String)

const COLUMN_NAME: int = 0
const COLUMN_SIGNAL: int = 1
const COLUMN_CONNECTION: int = 2
const COLUMN_COUNT: int = 3

const MIN_COUNT_WIDTH: int = 48

const COLOR_FOLDER: Color = Color("#E6C15A")
const COLOR_GDSCRIPT: Color = Color("#9CC7F0")
const COLOR_SCENE: Color = Color("#9AD8A8")
const COLOR_MUTED: Color = Color("#9AA0AA")
const COLOR_RELATED_BG: Color = Color(0.36, 0.47, 0.65, 0.30)

var _items_by_path: Dictionary = {}
var _directory_paths: Dictionary = {}
var _related_paths: PackedStringArray = PackedStringArray()
var _selected_path: String = ""
var _item_count: int = 0
var _suppress_selection: bool = false
var _filter: SignalVizFilter = null


func _init() -> void:
	columns = COLUMN_COUNT
	column_titles_visible = true
	set_column_title(COLUMN_NAME, "Name")
	set_column_title(COLUMN_SIGNAL, "Sig")
	set_column_title(COLUMN_CONNECTION, "Conn")
	set_column_title_alignment(COLUMN_SIGNAL, HORIZONTAL_ALIGNMENT_RIGHT)
	set_column_title_alignment(COLUMN_CONNECTION, HORIZONTAL_ALIGNMENT_RIGHT)
	set_column_expand(COLUMN_NAME, true)
	set_column_expand(COLUMN_SIGNAL, false)
	set_column_expand(COLUMN_CONNECTION, false)
	set_column_custom_minimum_width(COLUMN_SIGNAL, MIN_COUNT_WIDTH)
	set_column_custom_minimum_width(COLUMN_CONNECTION, MIN_COUNT_WIDTH)
	hide_root = false
	select_mode = Tree.SELECT_ROW
	item_selected.connect(_on_item_selected)
	item_activated.connect(_on_item_activated)


## Rebuilds the tree for [param model]. A null model shows only [code]res://[/code].
## When the previously selected path still exists it is selected again.
func set_model(model: SignalVizModel) -> void:
	var keep_path: String = _selected_path
	_build(model)
	_selected_path = ""
	if keep_path.is_empty():
		return
	var item: TreeItem = _items_by_path.get(keep_path, null) as TreeItem
	if item == null:
		return
	_suppress_selection = true
	item.select(COLUMN_NAME)
	_suppress_selection = false
	_selected_path = keep_path


## Selects and scrolls to the row for [param path] when it exists.
## Ancestor folders are expanded so the row is visible.
func focus_path(path: String) -> void:
	var item: TreeItem = _items_by_path.get(path, null) as TreeItem
	if item == null:
		return
	var parent: TreeItem = item.get_parent()
	while parent != null:
		parent.collapsed = false
		parent = parent.get_parent()
	_suppress_selection = true
	item.select(COLUMN_NAME)
	_suppress_selection = false
	_selected_path = path
	scroll_to_item(item, true)


## Highlights the rows whose paths are listed in [param paths].
## Normal text colors are kept; only a subtle background is applied.
func set_related_paths(paths: PackedStringArray) -> void:
	_related_paths = paths
	_apply_related()


## Removes every related-path highlight.
func clear_related() -> void:
	_related_paths = PackedStringArray()
	_apply_related()


## Applies a search filter. Files that do not match are hidden; folders remain
## visible when any descendant matches. Category toggles do not affect the tree.
func set_filter(filter: SignalVizFilter) -> void:
	_filter = filter
	_apply_filter()


## Returns the `res://` path of the selected row, or an empty string.
func selected_path() -> String:
	return _selected_path


## Returns the number of [TreeItem]s created, including the root.
func item_count() -> int:
	return _item_count


## Returns whether [param path] is currently visible under the search filter.
func is_path_visible(path: String) -> bool:
	var item: TreeItem = _items_by_path.get(path, null) as TreeItem
	return item != null and item.visible


# ── Internal build ─────────────────────────────────────────────────


func _build(model: SignalVizModel) -> void:
	clear()
	_items_by_path.clear()
	_directory_paths.clear()
	_item_count = 0

	var root: Dictionary = SignalVizTree.build(model)
	var expansion: Dictionary = SignalVizTree.default_expansion(root)
	var rows: Array[Dictionary] = SignalVizTree.flatten(root, expansion)
	if rows.is_empty():
		return

	var parents: Array[TreeItem] = []
	for index: int in range(rows.size()):
		var row: Dictionary = rows[index]
		var depth: int = int(row.get("depth", 0))
		var item: TreeItem = null
		if index == 0:
			item = create_item()
			parents = [item]
		else:
			if depth <= 0:
				continue
			while parents.size() > depth:
				parents.pop_back()
			if parents.is_empty():
				continue
			var parent: TreeItem = parents[depth - 1]
			item = create_item(parent)
			if parents.size() == depth:
				parents.append(item)
			else:
				parents[depth] = item
		_configure_item(item, row)

	_apply_related()
	_apply_filter()


func _configure_item(item: TreeItem, row: Dictionary) -> void:
	var path: String = String(row.get("path", ""))
	var is_dir: bool = bool(row.get("is_dir", false))
	var file_type: String = String(row.get("file_type", ""))
	var display_name: String = String(row.get("name", ""))

	item.set_text(COLUMN_NAME, display_name)
	item.set_metadata(COLUMN_NAME, path)
	item.set_tooltip_text(COLUMN_NAME, path)
	item.set_tooltip_text(COLUMN_SIGNAL, path)
	item.set_tooltip_text(COLUMN_CONNECTION, path)
	item.set_text_alignment(COLUMN_SIGNAL, HORIZONTAL_ALIGNMENT_RIGHT)
	item.set_text_alignment(COLUMN_CONNECTION, HORIZONTAL_ALIGNMENT_RIGHT)

	if is_dir:
		item.collapsed = false
		item.set_custom_color(COLUMN_NAME, COLOR_FOLDER)
		item.set_text(COLUMN_SIGNAL, "")
		item.set_text(COLUMN_CONNECTION, "")
		_directory_paths[path] = true
	else:
		var signal_count: int = int(row.get("signal_count", 0))
		var connection_count: int = int(row.get("connection_count", 0))
		item.set_custom_color(COLUMN_NAME, _file_color(file_type))
		item.set_custom_color(COLUMN_SIGNAL, COLOR_MUTED)
		item.set_custom_color(COLUMN_CONNECTION, COLOR_MUTED)
		item.set_text(COLUMN_SIGNAL, str(signal_count) if signal_count > 0 else "")
		item.set_text(COLUMN_CONNECTION, str(connection_count) if connection_count > 0 else "")

	_items_by_path[path] = item
	_item_count += 1


func _file_color(file_type: String) -> Color:
	if file_type == "gdscript":
		return COLOR_GDSCRIPT
	if file_type == "tscn":
		return COLOR_SCENE
	return COLOR_MUTED


func _apply_related() -> void:
	var lookup: Dictionary = {}
	for path: String in _related_paths:
		lookup[path] = true
	for path: String in _items_by_path:
		var item: TreeItem = _items_by_path[path] as TreeItem
		if item == null:
			continue
		if lookup.has(path):
			item.set_custom_bg_color(COLUMN_NAME, COLOR_RELATED_BG)
		else:
			item.clear_custom_bg_color(COLUMN_NAME)


func _apply_filter() -> void:
	var root_item: TreeItem = _items_by_path.get("res://", null) as TreeItem
	if root_item == null:
		return
	var query_active: bool = _filter != null and _filter.has_query()
	_apply_visibility(root_item, query_active)


func _apply_visibility(item: TreeItem, query_active: bool) -> bool:
	var path: String = String(item.get_metadata(COLUMN_NAME))
	var is_dir: bool = _directory_paths.has(path)
	var visible: bool = not query_active
	if query_active and not is_dir:
		visible = _filter.matches_query(path)
	var child: TreeItem = item.get_first_child()
	while child != null:
		if _apply_visibility(child, query_active):
			visible = true
		child = child.get_next()
	if query_active and is_dir:
		visible = visible or _filter.matches_query(path)
	if path == "res://":
		visible = true
	item.visible = visible
	return visible


# ── Signal handlers ────────────────────────────────────────────────


func _on_item_selected() -> void:
	if _suppress_selection:
		return
	var item: TreeItem = get_selected()
	if item == null:
		return
	var path: String = String(item.get_metadata(COLUMN_NAME))
	if path.is_empty():
		return
	_selected_path = path
	if _directory_paths.has(path):
		folder_selected.emit(path)
	else:
		file_selected.emit(path)


func _on_item_activated() -> void:
	var item: TreeItem = get_selected()
	if item == null:
		return
	var path: String = String(item.get_metadata(COLUMN_NAME))
	if path.is_empty() or _directory_paths.has(path):
		return
	file_activated.emit(path)
