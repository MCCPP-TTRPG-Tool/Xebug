## Tests for [SignalVizFileTree] rows, columns, selection, and highlighting.
extends Node


const PLAYER_PATH: String = "res://scripts/player.gd"
const ENEMY_PATH: String = "res://scripts/enemy.gd"
const HUD_PATH: String = "res://scenes/hud.gd"
const SCENE_PATH: String = "res://scenes/main.tscn"


func _sample_scan() -> Dictionary:
	return {
		"scan_count": 4,
		"file_count": 4,
		"files": [
			{
				"path": HUD_PATH,
				"type": "gdscript",
				"declared": [{"name": "health_changed", "params": "value", "line": 3}],
				"connections": [],
				"emits": [{"signal_name": "health_changed", "line": 9, "is_emit_signal": true}],
				"functions": []
			},
			{
				"path": SCENE_PATH,
				"type": "tscn",
				"declared": [],
				"connections": [{
					"signal_name": "health_changed",
					"target_method": "_on_health_changed",
					"line": 5,
					"file": SCENE_PATH
				}],
				"emits": [],
				"functions": []
			},
			{
				"path": PLAYER_PATH,
				"type": "gdscript",
				"declared": [{"name": "pressed", "params": "", "line": 4}],
				"connections": [{
					"signal_name": "pressed",
					"target_method": "_on_pressed",
					"line": 8,
					"file": PLAYER_PATH
				}],
				"emits": [],
				"functions": []
			},
			{
				"path": ENEMY_PATH,
				"type": "gdscript",
				"declared": [{"name": "damage_taken", "params": "amount", "line": 6}],
				"connections": [{
					"signal_name": "damage_taken",
					"target_method": "_on_damage_taken",
					"line": 12,
					"file": ENEMY_PATH
				}],
				"emits": [],
				"functions": []
			}
		]
	}


func _model() -> SignalVizModel:
	return SignalVizModel.from_scan(_sample_scan(), {})


func _new_tree() -> SignalVizFileTree:
	var tree: SignalVizFileTree = SignalVizFileTree.new()
	add_child(tree)
	return tree


func _find_item(tree: Tree, path: String) -> TreeItem:
	var root: TreeItem = tree.get_root()
	if root == null:
		return null
	return _find_item_recursive(root, path)


func _find_item_recursive(item: TreeItem, path: String) -> TreeItem:
	if String(item.get_metadata(0)) == path:
		return item
	var child: TreeItem = item.get_first_child()
	while child != null:
		var found: TreeItem = _find_item_recursive(child, path)
		if found != null:
			return found
		child = child.get_next()
	return null


func test_build_creates_root_and_nested_items() -> Dictionary:
	var tree: SignalVizFileTree = _new_tree()
	tree.set_model(_model())
	var count: int = tree.item_count()
	var root: TreeItem = tree.get_root()
	var root_path: String = "" if root == null else String(root.get_metadata(0))
	var scripts_item: TreeItem = _find_item(tree, "res://scripts")
	var scenes_item: TreeItem = _find_item(tree, "res://scenes")
	var folders_found: bool = scripts_item != null and scenes_item != null
	var player_item: TreeItem = _find_item(tree, PLAYER_PATH)
	var player_found: bool = player_item != null
	var player_tooltip: String = "" if player_item == null else player_item.get_tooltip_text(0)
	var player_parent: String = ""
	if player_item != null and player_item.get_parent() != null:
		player_parent = String(player_item.get_parent().get_metadata(0))
	tree.free()
	if count != 7:
		return {"ok": false, "message": "item_count = %d, expected 7" % count}
	if root_path != "res://":
		return {"ok": false, "message": "root metadata = %s" % root_path}
	if not folders_found:
		return {"ok": false, "message": "nested folder items missing"}
	if not player_found:
		return {"ok": false, "message": "player.gd item missing"}
	if player_parent != "res://scripts":
		return {"ok": false, "message": "player.gd parent = %s" % player_parent}
	if player_tooltip != PLAYER_PATH:
		return {"ok": false, "message": "tooltip = %s" % player_tooltip}
	return {"ok": true, "message": "root, folders, and files built with correct count"}


func test_columns_and_titles_configured() -> Dictionary:
	var tree: SignalVizFileTree = _new_tree()
	tree.set_model(_model())
	var column_count: int = tree.columns
	var titles_visible: bool = tree.column_titles_visible
	var titles: PackedStringArray = PackedStringArray([
		tree.get_column_title(0),
		tree.get_column_title(1),
		tree.get_column_title(2)
	])
	tree.free()
	if column_count != 3:
		return {"ok": false, "message": "columns = %d" % column_count}
	if not titles_visible:
		return {"ok": false, "message": "column titles are hidden"}
	var expected: PackedStringArray = PackedStringArray(["Name", "Sig", "Conn"])
	if titles != expected:
		return {"ok": false, "message": "titles = %s" % titles}
	return {"ok": true, "message": "three titled columns configured"}


func test_selecting_file_emits_file_selected() -> Dictionary:
	var tree: SignalVizFileTree = _new_tree()
	tree.set_model(_model())
	var flags: Dictionary = {"path": ""}
	tree.file_selected.connect(func(path: String) -> void: flags["path"] = path)
	var item: TreeItem = _find_item(tree, PLAYER_PATH)
	if item == null:
		tree.free()
		return {"ok": false, "message": "player.gd item missing"}
	item.select(0)
	var emitted: String = String(flags.get("path", ""))
	var remembered: String = tree.selected_path()
	tree.free()
	if emitted != PLAYER_PATH:
		return {"ok": false, "message": "file_selected path = %s" % emitted}
	if remembered != PLAYER_PATH:
		return {"ok": false, "message": "selected_path = %s" % remembered}
	return {"ok": true, "message": "file selection emits the res:// path"}


func test_focus_path_selects_and_reports_path() -> Dictionary:
	var tree: SignalVizFileTree = _new_tree()
	tree.set_model(_model())
	tree.focus_path(HUD_PATH)
	var remembered: String = tree.selected_path()
	var selected: TreeItem = tree.get_selected()
	var metadata: String = "" if selected == null else String(selected.get_metadata(0))
	tree.free()
	if remembered != HUD_PATH:
		return {"ok": false, "message": "selected_path = %s" % remembered}
	if metadata != HUD_PATH:
		return {"ok": false, "message": "selected item = %s" % metadata}
	return {"ok": true, "message": "focus_path selects the requested row"}


func test_related_highlight_applies_and_clears() -> Dictionary:
	var tree: SignalVizFileTree = _new_tree()
	tree.set_model(_model())
	var related: TreeItem = _find_item(tree, PLAYER_PATH)
	var unrelated: TreeItem = _find_item(tree, HUD_PATH)
	if related == null or unrelated == null:
		tree.free()
		return {"ok": false, "message": "items missing for highlight test"}
	tree.set_related_paths(PackedStringArray([PLAYER_PATH, ENEMY_PATH]))
	var related_bg: Color = related.get_custom_bg_color(0)
	var unrelated_bg: Color = unrelated.get_custom_bg_color(0)
	var text_color: Color = related.get_custom_color(0)
	tree.clear_related()
	var cleared_bg: Color = related.get_custom_bg_color(0)
	var text_color_after: Color = related.get_custom_color(0)
	tree.free()
	if related_bg == Color():
		return {"ok": false, "message": "related row was not highlighted"}
	if unrelated_bg != Color():
		return {"ok": false, "message": "unrelated row was highlighted"}
	if cleared_bg != Color():
		return {"ok": false, "message": "clear_related left a highlight"}
	if text_color != text_color_after:
		return {"ok": false, "message": "clear_related changed the text color"}
	return {"ok": true, "message": "related highlight applies and clears"}


func test_set_model_preserves_selected_path() -> Dictionary:
	var tree: SignalVizFileTree = _new_tree()
	tree.set_model(_model())
	tree.focus_path(ENEMY_PATH)
	tree.set_model(_model())
	var remembered: String = tree.selected_path()
	var selected: TreeItem = tree.get_selected()
	var metadata: String = "" if selected == null else String(selected.get_metadata(0))
	tree.free()
	if remembered != ENEMY_PATH:
		return {"ok": false, "message": "selected_path = %s" % remembered}
	if metadata != ENEMY_PATH:
		return {"ok": false, "message": "restored item = %s" % metadata}
	return {"ok": true, "message": "rebuild preserves the selected path"}


func test_null_model_shows_only_root() -> Dictionary:
	var tree: SignalVizFileTree = _new_tree()
	tree.set_model(null)
	var count: int = tree.item_count()
	var root: TreeItem = tree.get_root()
	var root_path: String = "" if root == null else String(root.get_metadata(0))
	var root_children: int = 0 if root == null else root.get_child_count()
	tree.free()
	if count != 1:
		return {"ok": false, "message": "item_count = %d" % count}
	if root_path != "res://":
		return {"ok": false, "message": "root metadata = %s" % root_path}
	if root_children != 0:
		return {"ok": false, "message": "root children = %d" % root_children}
	return {"ok": true, "message": "null model leaves only res:// visible"}


func test_selecting_folder_emits_folder_selected() -> Dictionary:
	var tree: SignalVizFileTree = _new_tree()
	tree.set_model(_model())
	var flags: Dictionary = {"path": ""}
	tree.folder_selected.connect(func(path: String) -> void: flags["path"] = path)
	var item: TreeItem = _find_item(tree, "res://scripts")
	if item == null:
		tree.free()
		return {"ok": false, "message": "scripts folder item missing"}
	item.select(0)
	var emitted: String = String(flags.get("path", ""))
	tree.free()
	if emitted != "res://scripts":
		return {"ok": false, "message": "folder_selected path = %s" % emitted}
	return {"ok": true, "message": "folder selection emits folder_selected"}


func test_filter_hides_nonmatching_files_and_keeps_ancestors() -> Dictionary:
	var tree: SignalVizFileTree = _new_tree()
	tree.set_model(_model())
	var filter: SignalVizFilter = SignalVizFilter.new()
	filter.file_query = "player.gd"
	tree.set_filter(filter)
	var player_visible: bool = tree.is_path_visible(PLAYER_PATH)
	var enemy_visible: bool = tree.is_path_visible(ENEMY_PATH)
	var folder_visible: bool = tree.is_path_visible("res://scripts")
	tree.free()
	if not player_visible:
		return {"ok": false, "message": "matching file was hidden"}
	if enemy_visible:
		return {"ok": false, "message": "non-matching file was not hidden"}
	if not folder_visible:
		return {"ok": false, "message": "ancestor folder was hidden"}
	return {"ok": true, "message": "search hides non-matching files and keeps ancestors"}
