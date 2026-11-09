## XebugDream editor shell.
##
## WS1 only establishes the package shell. The DreamEngine capability probe,
## provider manifest, and dream.* commands arrive in WS4.
@tool
extends EditorPlugin

const MENU_ITEM_STATUS: int = 1

var _submenu: PopupMenu = null


func _enter_tree() -> void:
	_submenu = PopupMenu.new()
	_submenu.name = "XebugDreamMenu"
	_submenu.add_item("Status", MENU_ITEM_STATUS)
	_submenu.id_pressed.connect(_on_menu_id_pressed)
	add_tool_submenu_item("XebugDream", _submenu)


func _exit_tree() -> void:
	if _submenu != null:
		remove_tool_menu_item("XebugDream")
		if is_instance_valid(_submenu):
			_submenu.queue_free()
		_submenu = null


func _on_menu_id_pressed(id: int) -> void:
	if id == MENU_ITEM_STATUS:
		push_warning("XebugDream adapter shell active. dream.* commands arrive in WS4.")
