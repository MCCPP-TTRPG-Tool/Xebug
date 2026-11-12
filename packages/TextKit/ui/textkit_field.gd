## A token-aware text field facade over a CodeEdit backend.
##
## The field owns its overlay and suggestion popup. Libraries come from the
## descriptor or an explicit [method set_library] override.
class_name TextKitField
extends Control

## Default number of suggestions requested from a library.
const SUGGESTION_LIMIT: int = 20
## Hard cap for host-configured suggestion requests.
const SUGGESTION_MAX_LIMIT: int = 50
## Target number of diagnostics kept for one field.
const DIAGNOSTIC_TARGET_LIMIT: int = 32
## Hard upper bound for a host-configured diagnostic cap.
const DIAGNOSTIC_MAX_LIMIT: int = 128

## Emitted when the user edits the text.
signal text_changed(new_text: String)
## Emitted when the user submits (Enter) or calls [method commit].
signal text_submitted(new_text: String)
## Emitted when diagnostics are replaced or cleared.
signal diagnostics_changed(diagnostics: Array[TextKitDiagnostic])
## Emitted when validation produces blocking errors.
signal validation_failed(errors: Array[TextKitDiagnostic])
## Emitted when a suggestion request completes; -1 marks a synchronous result.
signal suggestions_ready(request_id: int, entries: Array[TextKitEntry])
## Emitted when the suggestion popup opens.
signal popup_opened()
## Emitted when the suggestion popup closes.
signal popup_closed()
## Emitted when an accepted suggestion has been applied to the text.
signal suggestion_accepted(entry: TextKitEntry)

var _backend: TextKitCodeEditBackend = null
var _overlay: TextKitOverlay = null
var _popup: TextKitPopup = null
var _descriptor: TextKitDescriptor = null
var _tokenization: TextKitTokenization = TextKitTokenization.new()
var _diagnostics: Array[TextKitDiagnostic] = []
var _host_diagnostics: Array[TextKitDiagnostic] = []
var _generation: int = 0
var _disposed: bool = false
var _history_store: TextKitHistoryStore = null
var _history_enabled: bool = true

var _library_override: TextKitLibrary = null
var _connected_library: TextKitLibrary = null
var _pending_library: TextKitLibrary = null
var _pending_request_id: int = -1
var _pending_generation: int = -1
var _pending_prefix: String = ""
var _active_token: TextKitToken = null
var _popup_open: bool = false
var _applying_suggestion: bool = false

## Raw field text. Setting it does not emit [signal text_changed].
var text: String:
	get:
		return get_value()
	set(value):
		set_value(value, false)

## Placeholder text forwarded to the backend.
var placeholder_text: String:
	get:
		if _backend == null:
			return ""
		return _backend.get_placeholder_text()
	set(value):
		if _backend != null:
			_backend.set_placeholder_text(value)

## Whether the field is editable.
var editable: bool:
	get:
		if _backend == null:
			return false
		return _backend.is_editable()
	set(value):
		if _backend != null:
			_backend.set_editable(value)


## Creates a field. The descriptor may be null for free text.
func _init(descriptor: TextKitDescriptor = null) -> void:
	custom_minimum_size = Vector2(0, 30)
	_backend = TextKitCodeEditBackend.new()
	add_child(_backend.get_control())
	_backend.get_control().set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backend.text_changed.connect(_on_backend_text_changed)
	_backend.text_submitted.connect(_on_backend_text_submitted)
	_backend.caret_changed.connect(_on_backend_caret_changed)

	_overlay = TextKitOverlay.new()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.set_field(self)

	_popup = TextKitPopup.new()
	add_child(_popup)
	_popup.entry_selected.connect(_on_popup_entry_selected)
	_popup.cancelled.connect(_on_popup_cancelled)
	_popup.closed.connect(_on_popup_closed)

	var editor: CodeEdit = _backend.get_editor()
	if editor != null:
		editor.code_completion_enabled = false
		editor.symbol_lookup_on_click = false
		editor.get_v_scroll_bar().value_changed.connect(_on_editor_scrolled)
		editor.get_h_scroll_bar().value_changed.connect(_on_editor_scrolled)
		editor.theme_changed.connect(_on_editor_theme_changed)
		editor.resized.connect(_on_editor_resized)
		editor.gui_input.connect(_on_editor_gui_input)

	set_descriptor(descriptor)


## Creates a field after validating [param descriptor].
##
## Returns null and pushes an error for an invalid descriptor. The
## [code]single_line[/code] option returns a [TextKitLineField].
static func create(descriptor: TextKitDescriptor = null, options: Dictionary = {}) -> TextKitField:
	if descriptor != null:
		var errors: Array[String] = descriptor.validate_config()
		if not errors.is_empty():
			push_error("TextKitField.create: invalid descriptor: %s" % ", ".join(errors))
			return null
	if bool(options.get("single_line", false)):
		return TextKitLineField.new(descriptor)
	return TextKitField.new(descriptor)


## Replaces the descriptor and rebuilds tokens.
func set_descriptor(descriptor: TextKitDescriptor) -> void:
	close_popup()
	_clear_diagnostics()
	if descriptor != null:
		var errors: Array[String] = descriptor.validate_config()
		if not errors.is_empty():
			push_error("TextKitField.set_descriptor: invalid descriptor: %s" % ", ".join(errors))
			_descriptor = null
		else:
			_descriptor = descriptor if descriptor.is_frozen() else descriptor.clone_for_field()
			_descriptor.freeze()
	else:
		_descriptor = null
	_refresh_tokens()


## Returns the frozen descriptor, or null for free text.
func get_descriptor() -> TextKitDescriptor:
	return _descriptor


## Sets an explicit suggestion library, overriding the descriptor.
func set_library(library: TextKitLibrary) -> void:
	if _library_override == library:
		return
	_library_override = library
	close_popup()
	_connect_library(library)


## Returns the explicit library override, or null.
func get_library() -> TextKitLibrary:
	return _library_override


## Returns the library for [param token], checking the override first.
func get_library_for_token(token: TextKitToken) -> TextKitLibrary:
	if _library_override != null:
		return _library_override
	if _descriptor == null:
		return null
	return _descriptor.library_for(token)


## Returns the suggestion popup owned by this field.
func get_popup() -> TextKitPopup:
	return _popup


## Sets the raw text without emitting [signal text_changed] by default.
func set_value(value: String, emit_text_changed: bool = false) -> void:
	if _backend == null:
		return
	close_popup()
	_clear_diagnostics()
	_backend.set_text(value)
	_refresh_tokens()
	if emit_text_changed:
		text_changed.emit(get_value())


## Returns the raw text.
func get_value() -> String:
	if _backend == null:
		return ""
	return _backend.get_text()


## Returns the current tokens.
func get_tokens() -> Array[TextKitToken]:
	return _tokenization.tokens


## Returns the full tokenization result.
func get_tokenization() -> TextKitTokenization:
	return _tokenization


## Returns the current tokenization generation.
func get_generation() -> int:
	return _generation


## Returns current diagnostics.
func get_diagnostics() -> Array[TextKitDiagnostic]:
	return _diagnostics


## Replaces host-provided diagnostics.
##
## Validators merge with these when [method validate] runs; identical
## [code](code, span, severity)[/code] entries are not duplicated.
func set_diagnostics(diagnostics: Array[TextKitDiagnostic]) -> void:
	_host_diagnostics.clear()
	for diagnostic: TextKitDiagnostic in diagnostics:
		if diagnostic != null:
			_host_diagnostics.append(diagnostic)
	_diagnostics = _dedupe_and_cap(_host_diagnostics)
	diagnostics_changed.emit(_diagnostics)
	_notify_overlay()


## Runs descriptor validators in order and returns the merged diagnostics.
##
## Token and whole-value validators both run. Validator order is preserved, then
## diagnostics are ordered by span start and code, deduplicated, and capped.
func validate() -> Array[TextKitDiagnostic]:
	var merged: Array[TextKitDiagnostic] = []
	merged.append_array(_host_diagnostics)
	if _descriptor != null and not _descriptor.validators.is_empty():
		var context: TextKitValidationContext = _build_validation_context()
		for record: Dictionary in _sorted_validators(_descriptor.validators):
			var validator: TextKitValidator = record["validator"]
			merged.append_array(_run_validator(validator, context))
	_diagnostics = _dedupe_and_cap(merged)
	diagnostics_changed.emit(_diagnostics)
	_notify_overlay()
	var errors: Array[TextKitDiagnostic] = _blocking_errors()
	if not errors.is_empty():
		validation_failed.emit(errors)
	return _diagnostics


## Returns whether an ERROR blocks save/export.
func has_blocking_errors() -> bool:
	return not _blocking_errors().is_empty()


## Emits [signal text_submitted] with the current text after validation.
func commit() -> bool:
	validate()
	var ok: bool = not has_blocking_errors()
	if ok:
		_record_history()
	text_submitted.emit(get_value())
	return ok


## Sets the host-owned history store.
func set_history_store(store: TextKitHistoryStore) -> void:
	_history_store = store


## Returns the host-owned history store.
func get_history_store() -> TextKitHistoryStore:
	return _history_store


## Enables or disables history recording for this field.
func set_history_enabled(enabled: bool) -> void:
	_history_enabled = enabled


## Returns whether history recording is enabled.
func is_history_enabled() -> bool:
	return _history_enabled


## Sets read-only state.
func set_read_only(read_only: bool) -> void:
	editable = not read_only


## Applies [param plan] as one undoable edit and refreshes tokens.
func apply_edit_plan(plan: TextKitEditPlan) -> bool:
	if _backend == null or plan == null or plan.is_empty():
		return false
	if not plan.is_valid_for(_generation):
		return false
	return _backend.apply_edit_plan(plan)


## Returns the underlying CodeEdit for advanced host configuration.
func get_editor() -> CodeEdit:
	if _backend == null:
		return null
	return _backend.get_editor()


## Returns the diagnostics overlay.
func get_overlay() -> TextKitOverlay:
	return _overlay


## Resolves [param token] to a host link, or returns null.
func get_link(token: TextKitToken) -> TextKitLink:
	return TextKitLinkModel.resolve(token, _descriptor)


## Returns links for all current tokens.
func get_links() -> Array[TextKitLink]:
	return TextKitLinkModel.resolve_all(_tokenization, _descriptor)


## Returns token/diagnostic statistics for the current field state.
func get_stats() -> TextKitStats:
	return TextKitStats.compute(_tokenization, _diagnostics, _descriptor)


## Returns a JSON-safe debug payload for the current field state.
func get_debug_payload() -> Dictionary:
	var field_id: String = ""
	var history_key: String = ""
	if _descriptor != null:
		field_id = String(_descriptor.field_id)
		history_key = String(_descriptor.history_key)
	var tokens: Array[Dictionary] = []
	for token: TextKitToken in _tokenization.tokens:
		var resolved: Variant = token.resolved
		if resolved != null and typeof(resolved) not in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING]:
			resolved = String(resolved)
		tokens.append({
			"text": token.text,
			"resolved": resolved,
			"kind": String(token.kind),
			"start": token.span.start,
			"end": token.span.end,
			"segment_index": token.segment_index,
		})
	var diagnostics: Array[Dictionary] = []
	for diagnostic: TextKitDiagnostic in _diagnostics:
		var quickfixes: Array[Dictionary] = []
		for quickfix: TextKitQuickfix in diagnostic.quickfixes:
			quickfixes.append({
				"label": quickfix.label,
				"replacement": quickfix.replacement,
				"start": quickfix.span.start,
				"end": quickfix.span.end,
				"code": String(quickfix.diagnostic_code),
			})
		diagnostics.append({
			"code": String(diagnostic.code),
			"severity": diagnostic.severity,
			"message": diagnostic.message,
			"message_key": String(diagnostic.message_key),
			"start": diagnostic.span.start,
			"end": diagnostic.span.end,
			"quickfixes": quickfixes,
		})
	return {
		"field_id": field_id,
		"history_key": history_key,
		"text": get_value(),
		"generation": _generation,
		"tokens": tokens,
		"diagnostics": diagnostics,
		"stats": get_stats().to_dictionary(),
	}


## Returns the caret offset in the raw text.
func get_caret_offset() -> int:
	var editor: CodeEdit = get_editor()
	if editor == null:
		return 0
	return TextKitTextMap.offset_at_line_column(
		get_value(),
		editor.get_caret_line(),
		editor.get_caret_column()
	)


## Returns the token at the caret, or null.
func get_token_at_caret() -> TextKitToken:
	var offset: int = get_caret_offset()
	var token: TextKitToken = _tokenization.token_at_offset(offset)
	if token != null:
		return token
	for candidate: TextKitToken in _tokenization.tokens:
		if candidate.span.start <= offset and offset <= candidate.span.end:
			return candidate
	return null


## Opens the suggestion popup for the current token.
##
## Returns false when no library applies. Async requests are cancelled by text
## changes, closing the popup, descriptor changes, and disposal.
func open_suggestions() -> bool:
	if _disposed:
		return false
	var token: TextKitToken = get_token_at_caret()
	var library: TextKitLibrary = get_library_for_token(token)
	if library == null:
		close_popup()
		return false

	_cancel_pending_request()
	_active_token = token
	_pending_prefix = _prefix_for_token(token)
	_pending_generation = _generation
	_connect_library(library)

	if library.is_async():
		var request_id: int = library.request_suggest(_pending_prefix, SUGGESTION_LIMIT)
		if request_id > 0:
			_pending_library = library
			_pending_request_id = request_id
			_popup.set_loading()
			_show_popup()
			return true
		_pending_library = null
		_pending_request_id = -1

	var entries: Array[TextKitEntry] = library.suggest(_pending_prefix, SUGGESTION_LIMIT)
	_show_suggestions(entries, -1, _pending_prefix)
	return true


## Closes the suggestion popup and cancels any pending request.
func close_popup() -> void:
	_active_token = null
	_pending_prefix = ""
	_cancel_pending_request()
	if _popup != null:
		_popup.close_popup()


## Overrides Control.grab_focus to focus the backend editor.
func grab_focus(hide_focus: bool = false) -> void:
	if _backend != null:
		_backend.grab_focus(hide_focus)


## Disposes the backend and frees the field.
func dispose() -> void:
	_dispose()
	queue_free()


## Disposes the backend when the field leaves the tree.
func _exit_tree() -> void:
	_dispose()


## Disconnects backend signals once.
func _dispose() -> void:
	if _disposed:
		return
	_disposed = true
	close_popup()
	_disconnect_library()
	if _popup != null:
		_popup.queue_free()
		_popup = null
	if _overlay != null:
		_overlay.set_field(null)
	if _backend != null:
		_backend.dispose()
		_backend = null


## Re-tokenizes the current text and advances the generation.
func _refresh_tokens() -> void:
	_generation += 1
	var value: String = get_value()
	if _descriptor == null or _descriptor.tokenizer == null:
		var empty: TextKitTokenization = TextKitTokenization.new()
		empty.text = value
		empty.generation = _generation
		empty.build_gaps()
		_tokenization = empty
		_notify_overlay()
		return
	var result: TextKitTokenization = _descriptor.tokenizer.tokenize(value, _generation)
	if result == null:
		var fallback: TextKitTokenization = TextKitTokenization.new()
		fallback.text = value
		fallback.generation = _generation
		fallback.error = &"tokenizer_returned_null"
		fallback.build_gaps()
		_tokenization = fallback
		_notify_overlay()
		return
	_tokenization = result
	_notify_overlay()


## Handles user edits from the backend.
func _on_backend_text_changed() -> void:
	var was_open: bool = _popup_open and not _applying_suggestion
	_cancel_pending_request()
	_clear_diagnostics()
	_refresh_tokens()
	text_changed.emit(get_value())
	if was_open:
		open_suggestions()


## Forwards backend submit events.
func _on_backend_text_submitted() -> void:
	text_submitted.emit(get_value())


## Redraws the overlay when the caret moves.
func _on_backend_caret_changed() -> void:
	_notify_overlay()


## Routes keys to the open popup before the editor handles them.
func _on_editor_gui_input(event: InputEvent) -> void:
	if not _popup_open or _popup == null:
		return
	var editor: CodeEdit = get_editor()
	if _popup.handle_key(event) and editor != null:
		editor.accept_event()


## Closes the popup and redraws when the editor scrolls.
func _on_editor_scrolled(_value: float) -> void:
	if _popup_open:
		close_popup()
	_notify_overlay()


## Redraws the overlay when the editor theme changes.
func _on_editor_theme_changed() -> void:
	_notify_overlay()


## Closes the popup and redraws when the editor resizes.
func _on_editor_resized() -> void:
	if _popup_open:
		close_popup()
	_notify_overlay()


## Clears diagnostics and notifies listeners.
func _clear_diagnostics() -> void:
	if _diagnostics.is_empty() and _host_diagnostics.is_empty():
		return
	_diagnostics.clear()
	_host_diagnostics.clear()
	diagnostics_changed.emit(_diagnostics)
	_notify_overlay()


## Builds the read-only context for one validation pass.
func _build_validation_context() -> TextKitValidationContext:
	var context: TextKitValidationContext = TextKitValidationContext.new()
	context.field = self
	context.descriptor = _descriptor
	context.raw_text = get_value()
	context.generation = _generation
	if _descriptor != null:
		for key: StringName in _descriptor.metadata:
			context.metadata[key] = _descriptor.metadata[key]
	return context


## Returns validator records sorted by order and then declaration index.
func _sorted_validators(validators: Array[TextKitValidator]) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for index: int in range(validators.size()):
		var validator: TextKitValidator = validators[index]
		var order: int = 0
		if validator != null:
			order = validator.get_order()
		records.append({"validator": validator, "order": order, "index": index})
	records.sort_custom(_compare_validator_records)
	return records


## Returns true when [param a] sorts before [param b].
func _compare_validator_records(a: Dictionary, b: Dictionary) -> bool:
	var a_order: int = int(a.get("order", 0))
	var b_order: int = int(b.get("order", 0))
	if a_order != b_order:
		return a_order < b_order
	return int(a.get("index", 0)) < int(b.get("index", 0))


## Runs one validator's token and commit passes.
func _run_validator(
	validator: TextKitValidator,
	context: TextKitValidationContext
) -> Array[TextKitDiagnostic]:
	if validator == null:
		return _validator_failure(context, "Validator is null.")
	var token_result: Variant = validator.validate(_tokenization.tokens, context)
	var token_record: Dictionary = _normalize_validator_result(token_result, context)
	if not bool(token_record.get("ok", false)):
		var token_failure: Array[TextKitDiagnostic] = token_record.get("diagnostics", [])
		return token_failure
	var commit_result: Variant = validator.validate_commit(context.raw_text, context)
	var commit_record: Dictionary = _normalize_validator_result(commit_result, context)
	if not bool(commit_record.get("ok", false)):
		var commit_failure: Array[TextKitDiagnostic] = commit_record.get("diagnostics", [])
		return commit_failure
	var combined: Array[TextKitDiagnostic] = []
	var token_diagnostics: Array[TextKitDiagnostic] = token_record.get("diagnostics", [])
	var commit_diagnostics: Array[TextKitDiagnostic] = commit_record.get("diagnostics", [])
	combined.append_array(token_diagnostics)
	combined.append_array(commit_diagnostics)
	return _sort_validator_diagnostics(combined)


## Normalizes a validator result into a success/failure record.
func _normalize_validator_result(
	result: Variant,
	context: TextKitValidationContext
) -> Dictionary:
	var diagnostics: Array[TextKitDiagnostic] = []
	if result == null:
		return {"ok": false, "diagnostics": _validator_failure(context, "Validator returned null.")}
	if not result is Array:
		return {
			"ok": false,
			"diagnostics": _validator_failure(context, "Validator returned a non-array result."),
		}
	var items: Array = result
	for item: Variant in items:
		if not item is TextKitDiagnostic:
			return {
				"ok": false,
				"diagnostics": _validator_failure(context, "Validator returned an invalid diagnostic."),
			}
		diagnostics.append(item)
	return {"ok": true, "diagnostics": diagnostics}


## Builds the single validator_failed result.
func _validator_failure(
	context: TextKitValidationContext,
	message: String
) -> Array[TextKitDiagnostic]:
	var raw_text: String = ""
	if context != null:
		raw_text = context.raw_text
	var diagnostic: TextKitDiagnostic = TextKitDiagnostic.new()
	diagnostic.span = TextKitSpan.new(raw_text.length(), raw_text.length())
	diagnostic.severity = TextKitDiagnostic.Severity.ERROR
	diagnostic.code = TextKitDiagnosticCode.VALIDATOR_FAILED
	diagnostic.message = message
	var diagnostics: Array[TextKitDiagnostic] = []
	diagnostics.append(diagnostic)
	return diagnostics


## Sorts one validator's diagnostics by span start, code, and insertion order.
func _sort_validator_diagnostics(
	diagnostics: Array[TextKitDiagnostic]
) -> Array[TextKitDiagnostic]:
	var records: Array[Dictionary] = []
	for index: int in range(diagnostics.size()):
		records.append({"diagnostic": diagnostics[index], "index": index})
	records.sort_custom(_compare_diagnostic_records)
	var sorted: Array[TextKitDiagnostic] = []
	for record: Dictionary in records:
		sorted.append(record["diagnostic"])
	return sorted


## Returns true when [param a] sorts before [param b].
func _compare_diagnostic_records(a: Dictionary, b: Dictionary) -> bool:
	var a_diagnostic: TextKitDiagnostic = a["diagnostic"]
	var b_diagnostic: TextKitDiagnostic = b["diagnostic"]
	var a_start: int = a_diagnostic.span.start if a_diagnostic.span != null else 0
	var b_start: int = b_diagnostic.span.start if b_diagnostic.span != null else 0
	if a_start != b_start:
		return a_start < b_start
	var a_code: String = String(a_diagnostic.code)
	var b_code: String = String(b_diagnostic.code)
	if a_code != b_code:
		return a_code < b_code
	return int(a.get("index", 0)) < int(b.get("index", 0))


## Deduplicates and caps [param diagnostics], adding one capped info row.
func _dedupe_and_cap(
	diagnostics: Array[TextKitDiagnostic]
) -> Array[TextKitDiagnostic]:
	var result: Array[TextKitDiagnostic] = []
	var seen: Dictionary[String, bool] = {}
	for diagnostic: TextKitDiagnostic in diagnostics:
		if diagnostic == null:
			continue
		var key: String = _diagnostic_key(diagnostic)
		if seen.has(key):
			continue
		seen[key] = true
		result.append(diagnostic)
	var cap: int = _diagnostic_cap()
	if result.size() <= cap:
		return result
	result.resize(cap)
	var raw_text: String = get_value()
	var capped: TextKitDiagnostic = TextKitDiagnostic.new()
	capped.span = TextKitSpan.new(raw_text.length(), raw_text.length())
	capped.severity = TextKitDiagnostic.Severity.INFO
	capped.code = TextKitDiagnosticCode.DIAGNOSTICS_CAPPED
	capped.message = "Diagnostics were capped at %d." % cap
	result.append(capped)
	return result


## Returns the dedupe key for [param diagnostic].
func _diagnostic_key(diagnostic: TextKitDiagnostic) -> String:
	var start: int = 0
	var end: int = 0
	if diagnostic.span != null:
		start = diagnostic.span.start
		end = diagnostic.span.end
	return "%s|%d|%d|%d" % [String(diagnostic.code), start, end, diagnostic.severity]


## Returns the configured diagnostic cap clamped to the hard maximum.
func _diagnostic_cap() -> int:
	var cap: int = DIAGNOSTIC_TARGET_LIMIT
	if _descriptor != null:
		var configured: Variant = _descriptor.metadata.get(&"diagnostic_limit", null)
		if configured == null:
			configured = _descriptor.metadata.get(&"diagnostics_cap", null)
		if configured != null:
			cap = int(configured)
	return clampi(cap, 1, DIAGNOSTIC_MAX_LIMIT)


## Returns blocking errors, or an empty array when blocking is disabled.
func _blocking_errors() -> Array[TextKitDiagnostic]:
	var errors: Array[TextKitDiagnostic] = []
	if _descriptor == null or not _descriptor.block_on_error:
		return errors
	for diagnostic: TextKitDiagnostic in _diagnostics:
		if diagnostic != null and diagnostic.severity == TextKitDiagnostic.Severity.ERROR:
			errors.append(diagnostic)
	return errors


## Requests an overlay redraw.
func _notify_overlay() -> void:
	if _overlay != null:
		_overlay.queue_redraw()


## Returns the suggestion prefix for [param token].
func _prefix_for_token(token: TextKitToken) -> String:
	if token == null:
		return ""
	var offset: int = get_caret_offset()
	if offset <= token.span.start:
		return ""
	if offset >= token.span.end:
		return token.text
	return token.text.substr(0, offset - token.span.start)


## Shows the popup with the current entries.
func _show_suggestions(
	entries: Array[TextKitEntry],
	request_id: int,
	prefix: String
) -> void:
	if _pending_generation != _generation:
		return
	if prefix.is_empty() and entries.size() == 1:
		_popup.set_one_default_entry(entries[0])
	else:
		_popup.set_entries(entries)
	_show_popup()
	suggestions_ready.emit(request_id, entries)


## Shows the popup next to the caret.
func _show_popup() -> void:
	if _popup == null:
		return
	if not _popup_open:
		_popup_open = true
		if _backend != null:
			_backend.submit_on_enter = false
		popup_opened.emit()
	_popup.show_for_anchor(_suggestion_anchor(), _field_viewport_rect())


## Returns the caret rect in global coordinates.
func _suggestion_anchor() -> Rect2:
	var editor: CodeEdit = get_editor()
	if editor == null:
		return get_global_rect()
	var rect: Rect2i = editor.get_rect_at_line_column(
		editor.get_caret_line(),
		editor.get_caret_column()
	)
	if rect.position.x < 0 or rect.position.y < 0:
		return editor.get_global_rect()
	var origin: Vector2 = editor.get_global_transform() * Vector2(rect.position)
	return Rect2(origin, Vector2(rect.size))


## Returns the field viewport rect, or an empty rect outside the tree.
func _field_viewport_rect() -> Rect2:
	if not is_inside_tree():
		return Rect2()
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return Rect2()
	return viewport.get_visible_rect()


## Connects [param library]'s async signal, replacing any previous library.
func _connect_library(library: TextKitLibrary) -> void:
	if _connected_library == library:
		return
	if _connected_library != null:
		if _connected_library.suggestions_ready.is_connected(_on_library_suggestions_ready):
			_connected_library.suggestions_ready.disconnect(_on_library_suggestions_ready)
	_connected_library = library
	if library != null:
		if not library.suggestions_ready.is_connected(_on_library_suggestions_ready):
			library.suggestions_ready.connect(_on_library_suggestions_ready)


## Disconnects the current library signal.
func _disconnect_library() -> void:
	_connect_library(null)


## Cancels the active async request when one exists.
func _cancel_pending_request() -> void:
	if _pending_library != null and _pending_request_id > 0:
		_pending_library.cancel_request(_pending_request_id)
	_pending_library = null
	_pending_request_id = -1


## Applies an accepted suggestion through the tokenizer's edit plan.
func _apply_suggestion(entry: TextKitEntry, token: TextKitToken, generation: int) -> void:
	if _backend == null or entry == null or generation != _generation:
		return
	var plan: TextKitEditPlan = null
	if token != null and _descriptor != null and _descriptor.tokenizer != null:
		plan = _descriptor.tokenizer.plan_replace(token, entry.value, generation)
	else:
		plan = TextKitEditPlan.new(generation)
		var offset: int = get_caret_offset()
		plan.add_edit(TextKitSpan.new(offset, offset), entry.value, generation, "suggest")
	if plan == null or plan.is_empty() or not plan.is_valid_for(generation):
		return
	_applying_suggestion = true
	var applied: bool = _backend.apply_edit_plan(plan)
	_applying_suggestion = false
	if not applied:
		return
	suggestion_accepted.emit(entry)


## Handles async library results and ignores stale requests.
func _on_library_suggestions_ready(request_id: int, entries: Array[TextKitEntry]) -> void:
	if request_id != _pending_request_id or _pending_library == null:
		return
	if _pending_generation != _generation:
		_cancel_pending_request()
		return
	var prefix: String = _pending_prefix
	_pending_library = null
	_pending_request_id = -1
	_show_suggestions(entries, request_id, prefix)


## Applies the accepted entry; the popup closes itself after this signal.
func _on_popup_entry_selected(entry: TextKitEntry) -> void:
	var token: TextKitToken = _active_token
	var generation: int = _generation
	if entry == null:
		return
	_cancel_pending_request()
	_active_token = null
	_apply_suggestion(entry, token, generation)


## Cancels pending work when the popup closes without an acceptance.
func _on_popup_cancelled() -> void:
	_cancel_pending_request()
	_active_token = null


## Emits [signal popup_closed] once.
func _on_popup_closed() -> void:
	if not _popup_open:
		return
	_popup_open = false
	_active_token = null
	_pending_prefix = ""
	if _backend != null:
		_backend.submit_on_enter = true
	popup_closed.emit()


## Records a committed, valid value when opt-in history is configured.
func _record_history() -> void:
	if not _history_enabled or _history_store == null or _descriptor == null:
		return
	if _descriptor.sensitive:
		return
	var key: StringName = _descriptor.history_key
	if String(key).is_empty():
		return
	_history_store.record(key, get_value())
	_history_store.flush()
