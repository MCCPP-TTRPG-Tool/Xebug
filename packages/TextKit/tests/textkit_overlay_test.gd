## Diagnostics overlay and field-diagnostic tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _descriptor(block: bool = false) -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"test.overlay"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	descriptor.block_on_error = block
	return descriptor


func _error(span_start: int, span_end: int) -> TextKitDiagnostic:
	var diagnostic: TextKitDiagnostic = TextKitDiagnostic.new()
	diagnostic.span = TextKitSpan.new(span_start, span_end)
	diagnostic.severity = TextKitDiagnostic.Severity.ERROR
	diagnostic.code = &"test_error"
	diagnostic.message = "test error"
	return diagnostic


func _provider(line: int, column: int) -> Rect2i:
	return Rect2i(column * 10, line * 20, 10, 20)


func test_overlay_configuration() -> Dictionary:
	var field: TextKitField = TextKitField.create(_descriptor())
	var overlay: TextKitOverlay = field.get_overlay()
	if overlay == null:
		field.free()
		return Support.fail("field should create an overlay")
	if overlay.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		field.free()
		return Support.fail("overlay must ignore mouse input")
	if overlay.focus_mode != Control.FOCUS_NONE:
		field.free()
		return Support.fail("overlay must not take focus")
	if not overlay.clip_contents:
		field.free()
		return Support.fail("overlay should clip to the field")
	if overlay.get_field() != field:
		field.free()
		return Support.fail("overlay should be bound to the field")
	field.free()
	return Support.ok()


func test_severity_colors() -> Dictionary:
	if TextKitOverlay.severity_color(TextKitDiagnostic.Severity.ERROR) == TextKitOverlay.severity_color(TextKitDiagnostic.Severity.WARNING):
		return Support.fail("error and warning colors should differ")
	if TextKitOverlay.severity_color(TextKitDiagnostic.Severity.WARNING) == TextKitOverlay.severity_color(TextKitDiagnostic.Severity.INFO):
		return Support.fail("warning and info colors should differ")
	return Support.ok()


func test_set_diagnostics_and_blocking() -> Dictionary:
	var field: TextKitField = TextKitField.create(_descriptor(true))
	field.text = "abc"
	field.set_diagnostics([_error(0, 2)])
	if field.get_diagnostics().size() != 1:
		field.free()
		return Support.fail("diagnostic was not stored")
	if not field.has_blocking_errors():
		field.free()
		return Support.fail("ERROR should block when block_on_error is true")
	field.set_diagnostics([])
	if field.has_blocking_errors():
		field.free()
		return Support.fail("cleared diagnostics should not block")
	field.free()
	return Support.ok()


func test_diagnostics_changed_signal() -> Dictionary:
	var field: TextKitField = TextKitField.create(_descriptor())
	var counts: Array[int] = [0]
	field.diagnostics_changed.connect(func(_diagnostics: Array[TextKitDiagnostic]) -> void: counts[0] += 1)
	field.set_diagnostics([_error(0, 1)])
	field.set_diagnostics([])
	if counts[0] != 2:
		field.free()
		return Support.fail("diagnostics_changed count wrong: %d" % counts[0])
	field.free()
	return Support.ok()


func test_text_change_clears_diagnostics() -> Dictionary:
	var field: TextKitField = TextKitField.create(_descriptor())
	field.set_diagnostics([_error(0, 1)])
	field.set_value("x", false)
	if not field.get_diagnostics().is_empty():
		field.free()
		return Support.fail("text change should clear stale diagnostics")
	field.free()
	return Support.ok()


func test_overlay_diagnostic_rects_with_editor() -> Dictionary:
	var field: TextKitField = TextKitField.create(_descriptor())
	field.get_overlay().set_rect_provider(Callable(self, "_provider"))
	field.text = "abc"
	field.set_diagnostics([_error(0, 2)])
	var rects: Array[Rect2] = field.get_overlay().get_diagnostic_rects()
	field.free()
	if rects.is_empty():
		return Support.fail("expected visible diagnostic rects")
	return Support.ok()
