## Diagnostics overlay for a TextKit field.
##
## The overlay is a child [Control] above the editor. It ignores mouse/focus
## input so typing and drag-select continue to reach the editor.
class_name TextKitOverlay
extends Control

## Hint underline color.
const COLOR_HINT: Color = Color(0.65, 0.65, 0.65, 0.9)
## Info underline color.
const COLOR_INFO: Color = Color(0.35, 0.65, 1.0, 0.95)
## Warning underline color.
const COLOR_WARNING: Color = Color(1.0, 0.72, 0.2, 0.95)
## Error underline/gutter color.
const COLOR_ERROR: Color = Color(1.0, 0.3, 0.3, 0.95)

var _field: Object = null
var _rect_provider: Callable = Callable()


## Creates the overlay and configures input/redraw behavior.
func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	clip_contents = true
	resized.connect(queue_redraw)


## Binds the overlay to a field-like object with [code]get_editor()[/code] and
## [code]get_diagnostics()[/code].
func set_field(field: Object) -> void:
	_field = field
	queue_redraw()


## Overrides span geometry with a custom [code](line, column) -> Rect2i[/code]
## provider. Useful for non-TextEdit backends and tests.
func set_rect_provider(provider: Callable) -> void:
	_rect_provider = provider
	queue_redraw()


## Returns the bound field.
func get_field() -> Object:
	return _field


## Returns the underline color for [param severity].
static func severity_color(severity: int) -> Color:
	if severity == TextKitDiagnostic.Severity.ERROR:
		return COLOR_ERROR
	if severity == TextKitDiagnostic.Severity.WARNING:
		return COLOR_WARNING
	if severity == TextKitDiagnostic.Severity.INFO:
		return COLOR_INFO
	return COLOR_HINT


## Returns the visible rects for all diagnostics (used by tests).
func get_diagnostic_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if _field == null:
		return rects
	var editor: TextEdit = _field.get_editor()
	if editor == null:
		return rects
	var diagnostics: Array = _field.get_diagnostics()
	for diagnostic: TextKitDiagnostic in diagnostics:
		rects.append_array(_rects_for_span(editor, diagnostic.span))
	return rects


## Draws diagnostic underlines and a gutter bar for errors.
func _draw() -> void:
	if _field == null:
		return
	var editor: TextEdit = _field.get_editor()
	if editor == null:
		return
	var diagnostics: Array = _field.get_diagnostics()
	for diagnostic: TextKitDiagnostic in diagnostics:
		var rects: Array[Rect2] = _rects_for_span(editor, diagnostic.span)
		var color: Color = severity_color(diagnostic.severity)
		for rect: Rect2 in rects:
			var underline_y: float = rect.position.y + rect.size.y - 1.0
			draw_line(
				Vector2(rect.position.x, underline_y),
				Vector2(rect.position.x + rect.size.x, underline_y),
				color,
				2.0
			)
			if diagnostic.severity == TextKitDiagnostic.Severity.ERROR:
				draw_line(
					Vector2(0.0, rect.position.y),
					Vector2(2.0, rect.position.y),
					color,
					maxf(rect.size.y, 1.0)
				)


## Returns rects for [param span] using the custom provider or the editor.
func _rects_for_span(editor: TextEdit, span: TextKitSpan) -> Array[Rect2]:
	if _rect_provider.is_valid():
		return TextKitSpanGeometry.rects_for_span_with_provider(
			editor.text, span, _rect_provider
		)
	return TextKitSpanGeometry.rects_for_span(editor, editor.text, span)
