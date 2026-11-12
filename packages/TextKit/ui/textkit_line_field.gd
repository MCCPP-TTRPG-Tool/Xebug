## Single-line convenience field over the CodeEdit backend.
class_name TextKitLineField
extends TextKitField


## Creates a single-line field.
func _init(descriptor: TextKitDescriptor = null) -> void:
	super._init(descriptor)
	_configure_single_line()


## Sanitizes newlines before delegating to the base field.
func set_value(value: String, emit_text_changed: bool = false) -> void:
	var sanitized: String = value.replace("\r", "").replace("\n", " ")
	super.set_value(sanitized, emit_text_changed)


## Applies single-line CodeEdit defaults.
func _configure_single_line() -> void:
	var edit: CodeEdit = get_editor()
	if edit == null:
		return
	edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	edit.caret_multiple = false
	edit.context_menu_enabled = false
	edit.tab_input_mode = false
	edit.code_completion_enabled = false
	edit.symbol_lookup_on_click = false
	edit.auto_brace_completion_enabled = false
	edit.indent_automatic = false
	edit.line_folding = false
	edit.gutters_draw_line_numbers = false
	edit.gutters_draw_bookmarks = false
	edit.gutters_draw_breakpoints_gutter = false
	edit.gutters_draw_executing_lines = false
	edit.gutters_draw_fold_gutter = false
	edit.highlight_current_line = false
	edit.highlight_all_occurrences = false
	edit.scroll_fit_content_height = true
