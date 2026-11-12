## TextKit-backed suggestion popup for the existing console [TextEdit].
##
## Loaded dynamically by [XebugConsole] only when the TextKit bundle is present.
## The controller never owns a command registry: it reads the console's existing
## commands, aliases, and metadata, ranks them with [XebugCommandFuzzy], and
## shows them through [TextKitPopup]. When TextKit is absent the console keeps
## its own Tab autocomplete and hint label.
class_name XebugTextKitSuggestionController
extends RefCounted

## Maximum number of suggestions shown at once.
const SUGGESTION_LIMIT: int = 20
## Popup size used before the anchor clamps it to the viewport.
const POPUP_SIZE: Vector2i = Vector2i(340, 220)

var _input: TextEdit = null
var _console: Object = null
var _popup: TextKitPopup = null
var _commands: Array[String] = []
var _entries: Dictionary[String, TextKitEntry] = {}
var _suggestions: Array[TextKitEntry] = []
var _span: Dictionary = {}
var _prefix: String = ""
var _open: bool = false
var _applying: bool = false


## Attaches to [param input] and reads commands from [param console].
##
## Returns false when either owner is missing. Calling it again detaches the
## previous input first, so the controller is safe to reuse.
func attach(input: TextEdit, console: Object) -> bool:
	if input == null or console == null:
		return false
	detach()
	_input = input
	_console = console
	_popup = TextKitPopup.new()
	_popup.title = "Commands"
	_popup.size = POPUP_SIZE
	_popup.entry_selected.connect(_on_entry_selected)
	_popup.cancelled.connect(_on_popup_closed)
	_popup.closed.connect(_on_popup_closed)
	_popup.focus_exited.connect(_on_focus_changed)
	_input.add_child(_popup)
	_input.text_changed.connect(_on_text_changed)
	_input.caret_changed.connect(_on_caret_changed)
	_input.focus_exited.connect(_on_focus_changed)
	_input.resized.connect(_on_resized)
	var v_scroll: VScrollBar = _input.get_v_scroll_bar()
	if v_scroll != null:
		v_scroll.value_changed.connect(_on_scrolled)
	var h_scroll: HScrollBar = _input.get_h_scroll_bar()
	if h_scroll != null:
		h_scroll.value_changed.connect(_on_scrolled)
	if _console.has_signal("command_registered"):
		_console.connect("command_registered", _on_registry_changed)
	if _console.has_signal("command_unregistered"):
		_console.connect("command_unregistered", _on_registry_changed)
	_refresh_commands()
	return true


## Detaches from the input, disconnects signals, and frees the popup.
func detach() -> void:
	if _input != null and is_instance_valid(_input):
		if _input.text_changed.is_connected(_on_text_changed):
			_input.text_changed.disconnect(_on_text_changed)
		if _input.caret_changed.is_connected(_on_caret_changed):
			_input.caret_changed.disconnect(_on_caret_changed)
		if _input.focus_exited.is_connected(_on_focus_changed):
			_input.focus_exited.disconnect(_on_focus_changed)
		if _input.resized.is_connected(_on_resized):
			_input.resized.disconnect(_on_resized)
		var v_scroll: VScrollBar = _input.get_v_scroll_bar()
		if v_scroll != null and v_scroll.value_changed.is_connected(_on_scrolled):
			v_scroll.value_changed.disconnect(_on_scrolled)
		var h_scroll: HScrollBar = _input.get_h_scroll_bar()
		if h_scroll != null and h_scroll.value_changed.is_connected(_on_scrolled):
			h_scroll.value_changed.disconnect(_on_scrolled)
	if _console != null and is_instance_valid(_console):
		if _console.is_connected("command_registered", Callable(self, "_on_registry_changed")):
			_console.disconnect("command_registered", Callable(self, "_on_registry_changed"))
		if _console.is_connected("command_unregistered", Callable(self, "_on_registry_changed")):
			_console.disconnect("command_unregistered", Callable(self, "_on_registry_changed"))
	if _popup != null and is_instance_valid(_popup):
		_popup.queue_free()
	_popup = null
	_input = null
	_console = null
	_commands.clear()
	_entries.clear()
	_suggestions.clear()
	_span = {}
	_prefix = ""
	_open = false


## Returns true while the popup is open.
func is_open() -> bool:
	return _open


## Returns the command names this controller ranks (registry + aliases).
func get_commands() -> Array[String]:
	return _commands.duplicate()


## Returns the current suggestion entries, best first.
func get_entries() -> Array[TextKitEntry]:
	return _suggestions.duplicate()


## Returns the command prefix used for the current suggestions.
func get_prefix() -> String:
	return _prefix


## Returns the current command-token span, or an empty dictionary.
func get_token_span() -> Dictionary:
	return _span.duplicate()


## Rebuilds the command index from the console's existing registry.
func refresh_commands() -> void:
	_refresh_commands()


## Recomputes suggestions from the current text and caret.
##
## Text changes are emitted deferred by [TextEdit]; hosts and tests can call this
## to apply the current state synchronously.
func refresh() -> void:
	_update_popup(false)


## Opens the popup for the current command token.
func open_popup() -> bool:
	if _input == null or _console == null:
		return false
	_refresh_commands()
	_update_popup(true)
	return _open


## Closes the popup without accepting.
func close_popup() -> void:
	_open = false
	if _popup != null and is_instance_valid(_popup):
		_popup.close_popup()


## Handles a key while the popup is open.
##
## Returns true when the key was consumed. When the popup is closed only
## Ctrl+Space is consumed; every other key falls through to the console's
## existing Tab/Enter/history behavior.
func handle_key(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return false
	if key.ctrl_pressed and key.keycode == KEY_SPACE:
		if _open:
			close_popup()
		else:
			open_popup()
		return true
	if not _open:
		return false
	match key.keycode:
		KEY_ESCAPE:
			close_popup()
			return true
		KEY_UP:
			_popup.move_selection(-1)
			return true
		KEY_DOWN:
			_popup.move_selection(1)
			return true
		KEY_PAGEUP:
			_popup.move_selection(-5)
			return true
		KEY_PAGEDOWN:
			_popup.move_selection(5)
			return true
		KEY_TAB, KEY_ENTER, KEY_KP_ENTER:
			return _accept_selected()
	return false


## Accepts the entry at [param index], if present.
func accept_index(index: int) -> bool:
	if _popup == null or index < 0 or index >= _popup.get_entries().size():
		return false
	var entry: TextKitEntry = _popup.get_entries()[index]
	_replace_token(entry)
	return true


func _refresh_commands() -> void:
	_commands.clear()
	_entries.clear()
	if _console == null:
		return
	var aliases: Dictionary = {}
	if _console.has_method("get_aliases"):
		var alias_value: Variant = _console.call("get_aliases")
		if alias_value is Dictionary:
			aliases = alias_value
	if _console.has_method("get_registered_commands"):
		var registered: Variant = _console.call("get_registered_commands")
		if registered is Array:
			for command: Variant in registered:
				_add_command(String(command), aliases)
	for alias: Variant in aliases.keys():
		_add_command(String(alias), aliases)
	_commands.sort()


func _add_command(command: String, aliases: Dictionary) -> void:
	if command.is_empty() or _entries.has(command):
		return
	_commands.append(command)
	var description: String = _describe_command(command, aliases)
	var entry: TextKitEntry = TextKitEntry.new(command, command, description, &"commands")
	entry.metadata[&"command"] = command
	if aliases.has(command):
		entry.metadata[&"alias"] = true
		entry.metadata[&"target"] = String(aliases[command])
	_entries[command] = entry


func _describe_command(command: String, aliases: Dictionary) -> String:
	if aliases.has(command):
		return "Alias for %s" % String(aliases[command])
	if _console == null or not _console.has_method("get_command_metadata"):
		return ""
	var metadata_value: Variant = _console.call("get_command_metadata", command)
	if not (metadata_value is Dictionary):
		return ""
	var metadata: Dictionary = metadata_value
	var usage: String = String(metadata.get("usage", ""))
	var help: String = String(metadata.get("help", ""))
	if not usage.is_empty() and not help.is_empty():
		return "%s - %s" % [usage, help]
	if not help.is_empty():
		return help
	return usage


func _update_popup(force: bool) -> void:
	var span: Dictionary = _command_span()
	if span.is_empty():
		close_popup()
		return
	var prefix: String = String(span.get("prefix", ""))
	if prefix.is_empty():
		close_popup()
		return
	if not force and _is_exact_command(prefix):
		close_popup()
		return
	var matches: Array[String] = XebugCommandFuzzy.rank(_commands, prefix, SUGGESTION_LIMIT)
	if matches.is_empty():
		close_popup()
		return
	_span = span
	_prefix = prefix
	_suggestions.clear()
	for command: String in matches:
		if _entries.has(command):
			_suggestions.append(_entries[command])
	if _suggestions.is_empty():
		close_popup()
		return
	var was_open: bool = _open
	_popup.set_entries(_suggestions)
	_open = true
	if not was_open:
		_popup.show_for_anchor(_suggestion_anchor(), _viewport_rect())
		if _input != null and is_instance_valid(_input):
			_input.grab_focus()


func _is_exact_command(prefix: String) -> bool:
	var lowered: String = prefix.to_lower()
	for command: String in _commands:
		if command.to_lower() == lowered:
			return true
	return false


func _accept_selected() -> bool:
	if _popup == null:
		return false
	var entry: TextKitEntry = _popup.get_selected_entry()
	if entry == null:
		close_popup()
		return false
	_replace_token(entry)
	return true


func _replace_token(entry: TextKitEntry) -> void:
	var span: Dictionary = _command_span()
	if span.is_empty():
		close_popup()
		return
	if _input == null or not is_instance_valid(_input):
		close_popup()
		return
	var line_index: int = int(span.get("line", 0))
	var line_start: int = int(span.get("start", 0))
	var line_end: int = int(span.get("end", 0))
	var start_offset: int = _line_start_offset(line_index) + line_start
	var end_offset: int = _line_start_offset(line_index) + line_end
	var text: String = _input.text
	var replacement: String = entry.value
	var rebuilt: String = text.substr(0, start_offset) + replacement + text.substr(end_offset)
	var new_column: int = line_start + replacement.length()
	_applying = true
	_input.text = rebuilt
	_input.set_caret_line(line_index)
	_input.set_caret_column(new_column)
	_applying = false
	close_popup()
	if _input != null and is_instance_valid(_input):
		_input.grab_focus()


## Returns the first command token on the caret line and the prefix up to the
## caret. Empty when the caret is outside that token.
func _command_span() -> Dictionary:
	if _input == null or not is_instance_valid(_input):
		return {}
	var line_index: int = _input.get_caret_line()
	if line_index < 0 or line_index >= _input.get_line_count():
		return {}
	var line_text: String = _input.get_line(line_index)
	var column: int = _input.get_caret_column()
	var first: int = 0
	while first < line_text.length() and _is_space(line_text.substr(first, 1)):
		first += 1
	if first >= line_text.length():
		return {}
	var last: int = first
	while last < line_text.length() and not _is_space(line_text.substr(last, 1)):
		last += 1
	if column < first or column > last:
		return {}
	return {
		"line": line_index,
		"start": first,
		"end": last,
		"column": column,
		"prefix": line_text.substr(first, column - first),
	}


func _line_start_offset(line_index: int) -> int:
	var offset: int = 0
	for index: int in range(line_index):
		offset += _input.get_line(index).length() + 1
	return offset


static func _is_space(character: String) -> bool:
	return character == " " or character == "\t"


## Returns the caret rect in global coordinates for the popup anchor.
func _suggestion_anchor() -> Rect2:
	if _input == null or not is_instance_valid(_input):
		return Rect2()
	var rect: Rect2i = _input.get_rect_at_line_column(
		_input.get_caret_line(),
		_input.get_caret_column()
	)
	if rect.position.x < 0 or rect.position.y < 0:
		return _input.get_global_rect()
	var origin: Vector2 = _input.get_global_transform() * Vector2(rect.position)
	return Rect2(origin, Vector2(rect.size))


## Returns the viewport rect used to clamp the popup, or an empty rect.
func _viewport_rect() -> Rect2:
	if _input == null or not is_instance_valid(_input) or not _input.is_inside_tree():
		return Rect2()
	var viewport: Viewport = _input.get_viewport()
	if viewport == null:
		return Rect2()
	return viewport.get_visible_rect()


func _on_text_changed() -> void:
	if _applying:
		return
	refresh()


func _on_caret_changed() -> void:
	if _applying:
		return
	if _open:
		_update_popup(false)


func _on_registry_changed(_command_name: String) -> void:
	_refresh_commands()


func _on_entry_selected(entry: TextKitEntry) -> void:
	_replace_token(entry)


func _on_popup_closed() -> void:
	_open = false


func _on_focus_changed() -> void:
	call_deferred("_close_if_unfocused")


func _on_resized() -> void:
	close_popup()


func _on_scrolled(_value: float) -> void:
	close_popup()


func _close_if_unfocused() -> void:
	if not _open:
		return
	if _input != null and is_instance_valid(_input) and _input.has_focus():
		return
	if _popup != null and is_instance_valid(_popup) and _popup.visible and _popup.has_focus():
		return
	close_popup()
