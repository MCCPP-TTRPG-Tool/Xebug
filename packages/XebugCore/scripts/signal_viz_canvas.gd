## Zoomable, pannable canvas for rendering the Godot project filesystem tree.
##
## Provides the spatial foundation for the SignalViz desktop metaphor.
## Handles wheel-zoom, middle-mouse pan, and click-based tree navigation.
## All rendering is done via [method _draw] for performance.
##
## @tutorial: docs/VISUAL_ARCHITECTURE.md
class_name SignalVizCanvas
extends Control


func _init() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL


func _ready() -> void:
	resized.connect(_on_resized)


func _on_resized() -> void:
	queue_redraw()


## Sets the tree data model. Pass structured node tree from a project scan.
func set_tree_data(data: Dictionary) -> void:
	_tree_data = data
	_build_flat_list()
	queue_redraw()


## Sets the signal audit data for hub categorization and scan data for arrow routing.
func set_signal_data(audit: Dictionary, scan_data: Dictionary) -> void:
	_signal_data = audit
	_scan_data = scan_data
	_build_hubs()
	_build_arrow_routes()
	queue_redraw()


const ZOOM_MIN: float = 0.1
const ZOOM_MAX: float = 2.0
const ZOOM_STEP: float = 1.1
const HUB_COL_START: float = 500.0
const HUB_SPACING: float = 80.0
const HUB_WIDTH: float = 160.0
const HUB_HEIGHT: float = 32.0
const ARROW_COLOR_DECLARED: Color = Color(0.0, 0.75, 1.0)
const ARROW_COLOR_CONNECT: Color = Color(0.27, 0.8, 0.27)
const ARROW_COLOR_EMIT: Color = Color(1.0, 0.53, 0.0)
const ARROW_COLOR_BROKEN: Color = Color(1.0, 0.27, 0.27)
const ARROW_COLOR_ORPHANED: Color = Color(1.0, 0.87, 0.17)

const PAN_BUTTON: MouseButton = MOUSE_BUTTON_MIDDLE
const ROW_HEIGHT: float = 22.0
const INDENT_WIDTH: float = 18.0
const TREE_MARGIN: Vector2 = Vector2(20, 20)


var _zoom: float = 1.0
var _view_offset: Vector2 = Vector2.ZERO
var _is_panning: bool = false
var _pan_start_mouse: Vector2 = Vector2.ZERO
var _pan_start_offset: Vector2 = Vector2.ZERO

var _tree_data: Dictionary = {}
var _flat_rows: Array[Dictionary] = []
var _expanded_folders: Dictionary = {}
var _hovered_row: int = -1
var _selected_path: String = ""

var _signal_data: Dictionary = {}
var _scan_data: Dictionary = {}
var _hubs: Array[Dictionary] = []
var _arrows: Array[Dictionary] = []
var _file_anchors: Dictionary = {}
var _hovered_hub: int = -1
var _selected_hub: int = -1
var _font: Font = ThemeDB.fallback_font


## Draws a small vector icon so the view never depends on a glyph font.
func _draw_icon(kind: String, origin: Vector2, color: Color) -> void:
	var w: float = 14.0
	var h: float = 14.0
	if kind == "folder" or kind == "folder_open":
		var folder: PackedVector2Array = PackedVector2Array([
			origin + Vector2(0, 3), origin + Vector2(5, 3),
			origin + Vector2(6, 5), origin + Vector2(w, 5),
			origin + Vector2(w, h), origin + Vector2(0, h)
		])
		draw_colored_polygon(folder, Color(color.r, color.g, color.b, 0.3))
		var outline: PackedVector2Array = PackedVector2Array([
			origin + Vector2(0, 3), origin + Vector2(5, 3),
			origin + Vector2(6, 5), origin + Vector2(w, 5),
			origin + Vector2(w, h), origin + Vector2(0, h), origin + Vector2(0, 3)
		])
		draw_polyline(outline, color, 1.0)
		if kind == "folder_open":
			draw_line(origin + Vector2(2, 7), origin + Vector2(w - 2, 7), color, 1.0)
		return

	var fold: float = 4.0
	var page: PackedVector2Array = PackedVector2Array([
		origin + Vector2(2, 0), origin + Vector2(w - fold, 0),
		origin + Vector2(w, fold), origin + Vector2(w, h),
		origin + Vector2(2, h), origin + Vector2(2, 0)
	])
	draw_polyline(page, color, 1.0)
	draw_line(origin + Vector2(w - fold, 0), origin + Vector2(w - fold, fold), color, 1.0)
	draw_line(origin + Vector2(w - fold, fold), origin + Vector2(w, fold), color, 1.0)

	if kind == "script":
		for i: int in range(3):
			var ly: float = origin.y + 6.0 + i * 3.0
			draw_line(Vector2(origin.x + 4, ly), Vector2(origin.x + w - 3, ly), color, 1.0)
	elif kind == "scene":
		draw_rect(Rect2(origin + Vector2(4, 5), Vector2(w - 7, h - 9)), color, false, 1.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_on_mouse_button(event)
	elif event is InputEventMouseMotion:
		_on_mouse_motion(event)
	elif event is InputEventKey:
		_on_key(event)


func _on_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		_zoom_at(Vector2(event.position), _zoom * ZOOM_STEP)
		accept_event()
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_zoom_at(Vector2(event.position), _zoom / ZOOM_STEP)
		accept_event()
	elif event.button_index == PAN_BUTTON:
		if event.pressed:
			_is_panning = true
			_pan_start_mouse = Vector2(event.position)
			_pan_start_offset = _view_offset
			accept_event()
		else:
			_is_panning = false
	elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_on_left_click(Vector2(event.position))


func _on_mouse_motion(event: InputEventMouseMotion) -> void:
	if _is_panning:
		var delta: Vector2 = Vector2(event.position) - _pan_start_mouse
		_view_offset = _pan_start_offset + delta
		queue_redraw()
		accept_event()
		return

	var world_pos: Vector2 = _screen_to_world(Vector2(event.position))
	var new_hovered_hub: int = -1
	for i: int in range(_hubs.size()):
		var rect: Rect2 = _hubs[i].get("rect", Rect2()) as Rect2
		if rect.has_point(world_pos):
			new_hovered_hub = i
			break

	var new_hovered_row: int = -1
	for i: int in range(_flat_rows.size()):
		var row: Dictionary = _flat_rows[i]
		var wr: Rect2 = _row_world_rect(i)
		if wr.has_point(_screen_to_world(Vector2(event.position))):
			new_hovered_row = i
			break

	if new_hovered_hub != _hovered_hub or new_hovered_row != _hovered_row:
		_hovered_hub = new_hovered_hub
		_hovered_row = new_hovered_row
		queue_redraw()


func _on_key(event: InputEventKey) -> void:
	if event.keycode == KEY_0 and event.pressed:
		_zoom = 1.0
		_view_offset = Vector2.ZERO
		queue_redraw()
		accept_event()


func _draw() -> void:
	_draw_background()
	draw_set_transform(_view_offset, 0.0, Vector2(_zoom, _zoom))
	_draw_arrows()
	_draw_hubs()
	for i: int in range(_flat_rows.size()):
		_draw_row(i)
	_draw_selection_outline()


func _draw_background() -> void:
	var bg: Color = Color(0.08, 0.08, 0.10, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), bg)


func _draw_row(index: int) -> void:
	var row: Dictionary = _flat_rows[index]
	var wr: Rect2 = _row_world_rect(index)
	var is_file: bool = bool(row.get("is_file", true))
	var is_folder: bool = bool(row.get("is_dir", false))
	var is_folder_open: bool = bool(row.get("expanded", false))
	var is_hovered: bool = index == _hovered_row
	var path: String = String(row.get("path", ""))
	var file_type: String = String(row.get("file_type", ""))

	if is_hovered:
		draw_rect(wr, Color(0.18, 0.18, 0.25, 1.0))

	var x: float = wr.position.x
	var y: float = wr.position.y + ROW_HEIGHT * 0.5

	if is_folder:
		_draw_icon("folder_open" if is_folder_open else "folder", Vector2(x + 2, y - 7), Color(1.0, 0.85, 0.4))
		x += 18
	else:
		var icon_kind: String = "file"
		var icon_color: Color = Color(0.5, 0.5, 0.5)
		if file_type == "gdscript":
			icon_kind = "script"
			icon_color = Color(0.4, 0.7, 1.0)
		elif file_type == "tscn":
			icon_kind = "scene"
			icon_color = Color(0.5, 0.8, 0.5)
		_draw_icon(icon_kind, Vector2(x + 2, y - 7), icon_color)
		x += 18

	var name_color: Color
	if is_folder:
		name_color = Color(1.0, 0.85, 0.4)
	elif file_type == "gdscript":
		name_color = Color(0.5, 0.8, 1.0)
	elif file_type == "tscn":
		name_color = Color(0.5, 0.9, 0.5)
	else:
		name_color = Color(0.6, 0.6, 0.6)

	var name: String = String(row.get("name", "?"))
	draw_string(_font, Vector2(x + 4, y), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, name_color)

	if is_file:
		var sig_count: int = int(row.get("signal_count", 0))
		var conn_count: int = int(row.get("connection_count", 0))
		if sig_count > 0 or conn_count > 0:
			var info: String = ""
			if sig_count > 0:
				info += " %d sig" % sig_count
			if conn_count > 0:
				info += " %d conn" % conn_count
			var info_x: float = x + 4 + _estimate_text_width(name, 14) + 6
			draw_string(_font, Vector2(info_x, y), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.4, 0.4, 0.5))

	_draw_tree_lines(index)


func _draw_tree_lines(index: int) -> void:
	var row: Dictionary = _flat_rows[index]
	var wr: Rect2 = _row_world_rect(index)
	var depth: int = int(row.get("depth", 0))
	var is_folder: bool = bool(row.get("is_dir", false))

	if depth == 0:
		return

	var line_color: Color = Color(0.25, 0.25, 0.30)

	for d: int in range(depth):
		var indent_x: float = TREE_MARGIN.x + d * INDENT_WIDTH

		if d < depth - 1:
			var has_sibling_above: bool = _has_visible_sibling_at(index, d)
			if has_sibling_above:
				draw_line(
					Vector2(indent_x, wr.position.y),
					Vector2(indent_x, wr.position.y + ROW_HEIGHT),
					line_color, 1.0
				)

	var elbow_x: float = TREE_MARGIN.x + (depth - 1) * INDENT_WIDTH
	var elbow_y: float = wr.position.y + ROW_HEIGHT * 0.5

	draw_line(
		Vector2(elbow_x, elbow_y),
		Vector2(elbow_x + INDENT_WIDTH * 0.5, elbow_y),
		line_color, 1.0
	)


func _draw_selection_outline() -> void:
	if _selected_hub >= 0 and _selected_hub < _hubs.size():
		var rect: Rect2 = _hubs[_selected_hub].get("rect", Rect2()) as Rect2
		var outline: Rect2 = Rect2(rect.position.x - 2, rect.position.y - 2, rect.size.x + 4, rect.size.y + 4)
		draw_rect(outline, Color(0.3, 0.5, 0.9, 0.8), false, 2.0)
		return

	if _selected_path.is_empty():
		return
	for i: int in range(_flat_rows.size()):
		var row: Dictionary = _flat_rows[i]
		if String(row.get("path", "")) == _selected_path:
			var wr: Rect2 = _row_world_rect(i)
			var outline: Rect2 = Rect2(wr.position.x - 1, wr.position.y - 1, wr.size.x + 2, wr.size.y + 2)
			draw_rect(outline, Color(0.3, 0.5, 0.9, 0.6), false, 1.0)
			return


func _on_left_click(screen_pos: Vector2) -> void:
	var world_pos: Vector2 = _screen_to_world(screen_pos)

	for i: int in range(_hubs.size()):
		var rect: Rect2 = _hubs[i].get("rect", Rect2()) as Rect2
		if rect.has_point(world_pos):
			_selected_hub = i
			_selected_path = ""
			queue_redraw()
			return

	for i: int in range(_flat_rows.size()):
		var row: Dictionary = _flat_rows[i]
		var wr: Rect2 = _row_world_rect(i)
		if wr.has_point(world_pos):
			if bool(row.get("is_dir", false)):
				_toggle_expand(String(row.get("path", "")))
			else:
				_selected_path = String(row.get("path", ""))
				_selected_hub = -1
			queue_redraw()
			return

	_selected_path = ""
	_selected_hub = -1
	queue_redraw()


func _toggle_expand(folder_path: String) -> void:
	if _expanded_folders.has(folder_path):
		_expanded_folders.erase(folder_path)
	else:
		_expanded_folders[folder_path] = true
	_build_flat_list()
	_build_hubs()
	_build_arrow_routes()
	queue_redraw()


func _zoom_at(screen_point: Vector2, target_zoom: float) -> void:
	var world_before: Vector2 = _screen_to_world(screen_point)
	_zoom = clampf(target_zoom, ZOOM_MIN, ZOOM_MAX)
	_view_offset = screen_point - world_before * _zoom
	queue_redraw()


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return (screen_pos - _view_offset) / _zoom


func _world_to_screen(world_pos: Vector2) -> Vector2:
	return world_pos * _zoom + _view_offset


func _row_world_rect(index: int) -> Rect2:
	if index < 0 or index >= _flat_rows.size():
		return Rect2()
	var row: Dictionary = _flat_rows[index]
	var depth: int = int(row.get("depth", 0))
	var y: float = TREE_MARGIN.y + index * ROW_HEIGHT
	var x: float = TREE_MARGIN.x + depth * INDENT_WIDTH
	return Rect2(Vector2(x, y), Vector2(size.x - x - TREE_MARGIN.x, ROW_HEIGHT))


func _has_visible_sibling_at(index: int, target_depth: int) -> bool:
	for j: int in range(index + 1, _flat_rows.size()):
		var row: Dictionary = _flat_rows[j]
		var d: int = int(row.get("depth", 0))
		if d < target_depth:
			return false
		if d == target_depth:
			return true
	return false


func _build_flat_list() -> void:
	_flat_rows.clear()
	var roots: Array = _tree_data.get("children", [])
	if roots.is_empty() and not _tree_data.is_empty():
		roots = [_tree_data]
	for root: Dictionary in roots:
		_recurse_tree(root, 0)


func _recurse_tree(node: Dictionary, depth: int) -> void:
	var name: String = String(node.get("name", "?"))
	var path: String = String(node.get("path", ""))
	var is_dir: bool = bool(node.get("is_dir", false))
	var is_file: bool = bool(node.get("is_file", true))
	var file_type: String = String(node.get("file_type", ""))
	var children: Array = node.get("children", [])
	var sig_count: int = int(node.get("signal_count", 0))
	var conn_count: int = int(node.get("connection_count", 0))

	var expanded: bool = is_dir and _expanded_folders.has(path)

	_flat_rows.append({
		"name": name,
		"path": path,
		"depth": depth,
		"is_dir": is_dir,
		"is_file": is_file,
		"file_type": file_type,
		"expanded": expanded,
		"signal_count": sig_count,
		"connection_count": conn_count,
		"is_last": false
	})

	if expanded or not is_dir:
		for i: int in range(children.size()):
			_recurse_tree(children[i], depth + 1)

	_update_is_last_flags()


func _update_is_last_flags() -> void:
	for i: int in range(_flat_rows.size()):
		var depth: int = int(_flat_rows[i].get("depth", 0))
		var is_last: bool = true
		for j: int in range(i + 1, _flat_rows.size()):
			var next_depth: int = int(_flat_rows[j].get("depth", 0))
			if next_depth < depth:
				break
			if next_depth == depth:
				is_last = false
				break
		_flat_rows[i]["is_last"] = is_last


func _estimate_text_width(text: String, font_size: int) -> float:
	return text.length() * font_size * 0.55


# ── Hub + Arrow System ──────────────────────────────────────────────


func _build_hubs() -> void:
	_hubs.clear()
	_file_anchors.clear()

	var healthy: Array = _signal_data.get("healthy", [])
	var orphaned: Array = _signal_data.get("orphaned", [])
	var broken: Array = _signal_data.get("broken", [])
	var all_signals: Array = []
	all_signals.append_array(healthy)
	all_signals.append_array(orphaned)
	for entry: Dictionary in broken:
		if entry.has("reason") and entry.has("file"):
			continue
		all_signals.append(entry)

	var row: int = 0
	for entry: Dictionary in all_signals:
		var sig_name: String = String(entry.get("signal_name", ""))
		if sig_name.is_empty():
			continue

		var x: float = HUB_COL_START + (row % 3) * (HUB_WIDTH + HUB_SPACING)
		var y: float = TREE_MARGIN.y + int(row / 3) * (HUB_HEIGHT + 20)

		_hubs.append({
			"signal_name": sig_name,
			"rect": Rect2(Vector2(x, y), Vector2(HUB_WIDTH, HUB_HEIGHT)),
			"data": entry,
			"row": row
		})
		row += 1

	for i: int in range(_flat_rows.size()):
		var fr: Dictionary = _flat_rows[i]
		if not bool(fr.get("is_file", false)):
			continue
		var fp: String = String(fr.get("path", ""))
		if fp.is_empty():
			continue
		_file_anchors[fp] = i


func _build_arrow_routes() -> void:
	_arrows.clear()

	for hub: Dictionary in _hubs:
		var sig_name: String = String(hub.get("signal_name", ""))
		var data: Dictionary = hub.get("data", {})

		for decl: Dictionary in data.get("declared_in", []):
			var file_path: String = String(decl.get("file", ""))
			var file_idx: int = _file_anchors.get(file_path, -1)
			if file_idx >= 0:
				_arrows.append({
					"from_row": file_idx,
					"to_hub": _hubs.find(hub),
					"color": ARROW_COLOR_DECLARED,
					"style": "solid"
				})

	for file_scan: Dictionary in _scan_data.get("files", []):
		var file_path: String = String(file_scan.get("path", ""))

		for conn: Dictionary in file_scan.get("connections", []):
			var conn_sig: String = String(conn.get("signal_name", ""))
			var hub_idx: int = _find_hub_index(conn_sig)
			if hub_idx < 0:
				hub_idx = _ensure_hub_for_signal(conn_sig)
			var file_idx: int = _file_anchors.get(file_path, -1)
			if file_idx >= 0 and hub_idx >= 0:
				_arrows.append({
					"from_row": file_idx,
					"to_hub": hub_idx,
					"color": ARROW_COLOR_CONNECT,
					"style": "dashed"
				})

		for emit: Dictionary in file_scan.get("emits", []):
			var emit_sig: String = String(emit.get("signal_name", ""))
			var hub_idx: int = _find_hub_index(emit_sig)
			if hub_idx < 0:
				hub_idx = _ensure_hub_for_signal(emit_sig)
			var file_idx: int = _file_anchors.get(file_path, -1)
			if file_idx >= 0 and hub_idx >= 0:
				_arrows.append({
					"from_row": file_idx,
					"to_hub": hub_idx,
					"color": ARROW_COLOR_EMIT,
					"style": "dotted"
				})

	for broken_entry: Dictionary in _signal_data.get("broken", []):
		if not broken_entry.has("reason") or not broken_entry.has("file"):
			continue
		var file_path: String = String(broken_entry.get("file", ""))
		var file_idx: int = _file_anchors.get(file_path, -1)
		if file_idx < 0:
			continue
		var sig_name: String = String(broken_entry.get("signal_name", ""))
		var hub_idx: int = _find_hub_index(sig_name)
		if hub_idx < 0:
			hub_idx = _ensure_hub_for_signal(sig_name)
		if hub_idx >= 0:
			_arrows.append({
				"from_row": file_idx,
				"to_hub": hub_idx,
				"color": ARROW_COLOR_BROKEN,
				"style": "solid"
			})


func _ensure_hub_for_signal(signal_name: String) -> int:
	for i: int in range(_hubs.size()):
		if String(_hubs[i].get("signal_name", "")) == signal_name:
			return i

	var row: int = _hubs.size()
	var x: float = HUB_COL_START + (row % 3) * (HUB_WIDTH + HUB_SPACING)
	var y: float = TREE_MARGIN.y + int(row / 3) * (HUB_HEIGHT + 20)

	_hubs.append({
		"signal_name": signal_name,
		"rect": Rect2(Vector2(x, y), Vector2(HUB_WIDTH, HUB_HEIGHT)),
		"data": {"signal_name": signal_name, "declared_in": []},
		"row": row
	})
	return _hubs.size() - 1


func _find_hub_index(signal_name: String) -> int:
	for i: int in range(_hubs.size()):
		if String(_hubs[i].get("signal_name", "")) == signal_name:
			return i
	return -1


func _draw_hubs() -> void:
	for i: int in range(_hubs.size()):
		var hub: Dictionary = _hubs[i]
		var rect: Rect2 = hub.get("rect", Rect2()) as Rect2
		var sig_name: String = String(hub.get("signal_name", "?"))
		var is_hovered: bool = i == _hovered_hub

		var bg_color: Color = Color(0.10, 0.12, 0.18, 0.92)
		if is_hovered:
			bg_color = Color(0.15, 0.18, 0.28, 0.95)

		draw_rect(rect, bg_color, true)

		var border_color: Color
		var data: Dictionary = hub.get("data", {})
		if data.has("reason") and not data.has("broken_connections"):
			border_color = ARROW_COLOR_ORPHANED
		elif data.has("broken_connections"):
			border_color = ARROW_COLOR_BROKEN
		else:
			border_color = ARROW_COLOR_DECLARED
		draw_rect(rect, border_color, false, 1.0)

		var cx: float = rect.position.x + 4
		var cy: float = rect.position.y + rect.size.y * 0.5
		draw_string(_font, Vector2(cx, cy), sig_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 1.0, 1.0))


func _draw_arrows() -> void:
	for arrow: Dictionary in _arrows:
		var from_file_idx: int = int(arrow.get("from_row", -1))
		var to_file_idx: int = int(arrow.get("to_row", -1))
		var from_hub_idx: int = int(arrow.get("from_hub", -1))
		var to_hub_idx: int = int(arrow.get("to_hub", -1))
		var color: Color = arrow.get("color", Color.WHITE) as Color
		var style: String = String(arrow.get("style", "solid"))

		var from_pos: Vector2
		var to_pos: Vector2

		if from_file_idx >= 0:
			from_pos = _file_right_anchor(from_file_idx)
		elif from_hub_idx >= 0:
			from_pos = _hub_right_anchor(from_hub_idx)
		else:
			continue

		if to_hub_idx >= 0:
			to_pos = _hub_left_anchor(to_hub_idx)
		elif to_file_idx >= 0:
			to_pos = _file_right_anchor(to_file_idx)
		else:
			continue

		_draw_bezier_arrow(from_pos, to_pos, color, style)


func _file_right_anchor(file_idx: int) -> Vector2:
	var wr: Rect2 = _row_world_rect(file_idx)
	return Vector2(wr.position.x + wr.size.x - 20, wr.position.y + ROW_HEIGHT * 0.5)


func _hub_left_anchor(hub_idx: int) -> Vector2:
	if hub_idx < 0 or hub_idx >= _hubs.size():
		return Vector2.ZERO
	var rect: Rect2 = _hubs[hub_idx].get("rect", Rect2()) as Rect2
	return Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5)


func _hub_right_anchor(hub_idx: int) -> Vector2:
	if hub_idx < 0 or hub_idx >= _hubs.size():
		return Vector2.ZERO
	var rect: Rect2 = _hubs[hub_idx].get("rect", Rect2()) as Rect2
	return Vector2(rect.position.x + rect.size.x, rect.position.y + rect.size.y * 0.5)


func _draw_bezier_arrow(from: Vector2, to: Vector2, color: Color, style: String) -> void:
	var dx: float = abs(to.x - from.x) * 0.4
	var cp1: Vector2 = Vector2(from.x + dx, from.y)
	var cp2: Vector2 = Vector2(to.x - dx, to.y)

	if style == "dotted":
		_draw_dotted_bezier(from, cp1, cp2, to, color, 1.0)
	elif style == "dashed":
		_draw_dashed_bezier(from, cp1, cp2, to, color, 1.5)
	else:
		_draw_solid_bezier(from, cp1, cp2, to, color, 2.0)

	_draw_arrowhead(to, (to - cp2).normalized(), color)


func _draw_solid_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, color: Color, width: float) -> void:
	var segments: int = 32
	var points: PackedVector2Array = PackedVector2Array()
	for i: int in range(segments + 1):
		var t: float = float(i) / segments
		var p: Vector2 = _bezier_point(p0, p1, p2, p3, t)
		points.append(p)
	draw_polyline(points, color, width)


func _draw_dashed_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, color: Color, width: float) -> void:
	var segments: int = 48
	var dash_len: int = 6
	var gap_len: int = 4
	var i: int = 0
	while i < segments:
		var points: PackedVector2Array = PackedVector2Array()
		for j: int in range(dash_len):
			if i + j > segments:
				break
			var t: float = float(i + j) / segments
			points.append(_bezier_point(p0, p1, p2, p3, t))
		if points.size() >= 2:
			draw_polyline(points, color, width)
		i += dash_len + gap_len


func _draw_dotted_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, color: Color, width: float) -> void:
	var segments: int = 40
	var dot_spacing: int = 5
	for i: int in range(0, segments, dot_spacing):
		var t: float = float(i) / segments
		var p: Vector2 = _bezier_point(p0, p1, p2, p3, t)
		draw_circle(p, width * 1.5, color)


func _bezier_point(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var u: float = 1.0 - t
	var tt: float = t * t
	var uu: float = u * u
	var uuu: float = uu * u
	var ttt: float = tt * t
	return uuu * p0 + 3.0 * uu * t * p1 + 3.0 * u * tt * p2 + ttt * p3


func _draw_arrowhead(tip: Vector2, direction: Vector2, color: Color) -> void:
	var size: float = 6.0
	var perp: Vector2 = Vector2(-direction.y, direction.x)
	var base: Vector2 = tip - direction * size
	var a: Vector2 = base + perp * size * 0.5
	var b: Vector2 = base - perp * size * 0.5
	draw_colored_polygon(PackedVector2Array([tip, a, b]), color)
