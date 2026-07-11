## Hierarchical symbol browser consuming LSP [code]textDocument/documentSymbol[/code].
##
## Displays a tree of classes, methods, signals, and variables for the
## currently focused script.  Includes a search filter, kind labels,
## and click-to-navigate support.
##
## Does [b]not[/b] own an LSP client — call [method refresh] with one.
class_name XebugSymbolBrowser
extends VBoxContainer

## Emitted when the user double-clicks a symbol.
## [param file_path] The script resource path.
## [param line] The 0-based line number.
signal open_file_requested(file_path: String, line: int)

## Emitted when the Refresh button is pressed.
signal refresh_requested()

const KIND_LABELS: Dictionary = {
	5: "class",
	6: "method",
	7: "property",
	8: "field",
	9: "constructor",
	12: "func",
	13: "var",
	14: "const",
	24: "signal",
	25: "operator",
}

const KIND_ICONS: Dictionary = {
	5: "▨",   # class
	6: "◆",   # method
	12: "◆",  # func
	13: "◇",  # var
	14: "◆",  # const
	24: "⚡",  # signal
}

var _tree: Tree = null
var _search_input: LineEdit = null
var _status_label: Label = null

## The file currently displayed.  Used to match [signal open_file_requested].
var _current_file: String = ""

## Raw symbols array from the last server response.
var _symbols: Array = []

## LSP request ID for the in-flight [code]documentSymbol[/code] call.
var _pending_request_id: int = -1

## LSP client reference for fetching hover data on selection change.
var _lsp_client_ref: XebugLspClient = null

## Stored hover request ID to avoid overlapping calls.
var _hover_request_id: int = -1


# ------------------------------------------------------------------ Lifecycle

func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	add_theme_constant_override("separation", 4)

	# ---- toolbar ----
	var toolbar: HBoxContainer = HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 6)

	_search_input = LineEdit.new()
	_search_input.placeholder_text = "Filter symbols..."
	_search_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_input.text_changed.connect(_on_search_changed)
	toolbar.add_child(_search_input)

	var refresh_btn: Button = Button.new()
	refresh_btn.text = "Refresh"
	refresh_btn.pressed.connect(_on_refresh_pressed)
	toolbar.add_child(refresh_btn)

	add_child(toolbar)

	# ---- tree ----
	_tree = Tree.new()
	_tree.columns = 2
	_tree.set_column_title(0, "Symbol")
	_tree.set_column_title(1, "Line")
	_tree.set_column_expand(0, true)
	_tree.set_column_expand(1, false)
	_tree.set_column_custom_minimum_width(1, 48)
	_tree.hide_root = true
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.item_activated.connect(_on_item_activated)
	_tree.item_selected.connect(_on_item_selected)
	add_child(_tree)

	# ---- status ----
	_status_label = Label.new()
	_status_label.text = "Click Refresh to load symbols."
	_status_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	add_child(_status_label)


# ------------------------------------------------------------------ Public API

## Requests the symbol tree for the currently focused script.
##
## [param client] A connected and initialized [XebugLspClient].
## [param file_path] The script resource path (e.g. [code]"res://main.gd"[/code]).
## [param file_text] The current full text of the document.
func refresh(client: XebugLspClient, file_path: String, file_text: String) -> void:
	_lsp_client_ref = client
	_current_file = file_path
	_status_label.text = "Loading symbols for %s ..." % file_path.get_file()

	var uri: String = XebugLspClient.path_to_uri(file_path)
	client.did_open(uri, file_text)
	_pending_request_id = client.document_symbol(uri)


## Clears the symbol tree and cached data.
func clear() -> void:
	_tree.clear()
	_symbols.clear()
	_current_file = ""
	_pending_request_id = -1
	_status_label.text = "Click Refresh to load symbols."


## Should be called by the plugin when an LSP [signal XebugLspClient.request_completed]
## matches the pending symbol request ID.
##
## [param result] The completed result dictionary.
func handle_symbol_response(result: Dictionary) -> void:
	_pending_request_id = -1

	if not result.get("ok", false):
		_status_label.text = "Symbol request failed: " + result.get("error", "unknown error")
		return

	var symbols_variant: Variant = result.get("result", [])
	if symbols_variant is Array:
		_symbols = symbols_variant
	else:
		_symbols = []

	_build_tree(_symbols, "")
	_status_label.text = "%d top-level symbols loaded." % _symbols.size()


## Returns the last pending request ID so the plugin can match it.
func get_pending_request_id() -> int:
	return _pending_request_id


# ------------------------------------------------------------------ Internal: tree building

func _build_tree(symbols: Array, filter_text: String) -> void:
	_tree.clear()
	if symbols.is_empty():
		return

	var root: TreeItem = _tree.create_item()
	for symbol: Variant in symbols:
		if symbol is Dictionary:
			_add_symbol_to_tree(root, symbol as Dictionary, filter_text)


func _add_symbol_to_tree(parent: TreeItem, symbol: Dictionary, filter_text: String) -> void:
	var name: String = symbol.get("name", "") as String
	var kind: int = symbol.get("kind", 0) as int
	var selection_range: Dictionary = symbol.get("selectionRange", {}) as Dictionary
	var start: Dictionary = selection_range.get("start", {}) as Dictionary
	var line: int = start.get("line", -1) as int
	var children_variant: Variant = symbol.get("children", [])
	var children: Array = []
	if children_variant is Array:
		children = children_variant

	# Filter.
	var filter_lower: String = filter_text.to_lower()
	if not filter_lower.is_empty() and not name.to_lower().contains(filter_lower):
		# Still show this item if any child matches.
		if not _any_child_matches(children, filter_lower):
			return

	var item: TreeItem = _tree.create_item(parent)
	var icon: String = KIND_ICONS.get(kind, "·")
	var kind_label: String = KIND_LABELS.get(kind, "kind:%d" % kind)
	item.set_text(0, "  %s %s" % [icon, name])
	item.set_text(1, str(line) if line >= 0 else "")
	item.set_metadata(0, {
		"file": _current_file,
		"line": line,
		"name": name,
		"kind": kind_label,
	})
	item.set_tooltip_text(0, "%s    %s : %d" % [name, kind_label, line])

	for child: Variant in children:
		if child is Dictionary:
			_add_symbol_to_tree(item, child as Dictionary, filter_text)


func _any_child_matches(children: Array, filter_lower: String) -> bool:
	for child: Variant in children:
		if child is Dictionary:
			var child_name: String = (child as Dictionary).get("name", "") as String
			if child_name.to_lower().contains(filter_lower):
				return true
			var grandkids: Variant = (child as Dictionary).get("children", [])
			if grandkids is Array:
				if _any_child_matches(grandkids as Array, filter_lower):
					return true
	return false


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


func _on_item_selected() -> void:
	# Fetch hover info for the selected symbol.
	pass


func _on_search_changed(new_text: String) -> void:
	_build_tree(_symbols, new_text)


func _on_refresh_pressed() -> void:
	refresh_requested.emit()
