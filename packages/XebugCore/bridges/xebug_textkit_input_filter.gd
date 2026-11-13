## Expression-appropriate input filter for Xebug TextKit fields.
##
## Bridges the canonical [TextKitInputFilter] — **one** copy, in the vendored
## TextKit core — into the always-loaded Xebug field factory. There is no second
## `text_kit/` and no second filter algorithm: if the shared core filter changes,
## this bridge follows for free.
##
## Policy: narrow and expression-appropriate. The single-line breakpoint
## condition and watch expression block C0/C1 control characters, tabs, and
## newlines; operators, identifiers, strings, numbers, and parentheses are left
## alone. Commit/validation is unchanged — the expression validator still runs,
## and this filter never replaces it.
##
## Undo grouping limit (row 3 of the repro): the control schedules its user
## `text_changed` late, so the corrective edit is a *separate* undo action — one
## undo restores the blocked run. This is an engine limitation proven not
## GDScript-fixable; see `docs/designs/smart-text-field-input-filter-repro.md`.
class_name XebugTextKitInputFilter
extends RefCounted

## Metadata key under which a field keeps its attached filter alive.
const META_KEY: StringName = &"xebug_textkit_input_filter"


## Returns the expression policy: block control characters and newlines/tabs.
##
## Deliberately block-only (no allowlist) so expression operators and arbitrary
## identifiers still pass.
static func expression_filter() -> TextKitInputFilter:
	var filter: TextKitInputFilter = TextKitInputFilter.new()
	filter.configure({
		"allow_tabs": false,
		"allow_newlines": false,
		"block_control": true,
	})
	return filter


## Attaches the expression filter to [param field] and stores it as metadata.
##
## Returns the guard instance so a caller may keep its own reference; the field
## metadata reference keeps it alive for the field's lifetime.
static func attach_expression(field: TextKitField) -> XebugTextKitInputFilter:
	var guard: XebugTextKitInputFilter = XebugTextKitInputFilter.new()
	guard.attach(field)
	if field != null:
		field.set_meta(META_KEY, guard)
	return guard


var _filter: TextKitInputFilter = null
var _field: TextKitField = null
var _applying: bool = false
var _native_filter_attached: bool = false


## Creates a guard over [param filter], or the expression policy when null.
func _init(filter: TextKitInputFilter = null) -> void:
	_filter = filter if filter != null else expression_filter()


## Attaches the guard to [param field], replacing any previous attachment.
func attach(field: TextKitField) -> void:
	detach()
	if field == null:
		return
	_field = field
	if not field.text_changed.is_connected(_on_text_changed):
		field.text_changed.connect(_on_text_changed)
	# Prefer the native preventive hook when the running build exposes it.
	_native_filter_attached = _filter.attach_native(field)


## Detaches the guard from its field.
func detach() -> void:
	if _native_filter_attached and _field != null and is_instance_valid(_field):
		_filter.detach_native(_field)
	_native_filter_attached = false
	if _field != null and is_instance_valid(_field):
		if _field.text_changed.is_connected(_on_text_changed):
			_field.text_changed.disconnect(_on_text_changed)
	_field = null


## Returns the underlying policy object.
func get_filter() -> TextKitInputFilter:
	return _filter


## Applies the policy to one user edit and refreshes tokens on a correction.
func _on_text_changed(new_text: String) -> void:
	if _applying or _field == null or not is_instance_valid(_field):
		return
	if _native_filter_attached:
		return
	if TextKitInputFilter.is_composition_active(_field):
		return
	var caret: int = _field.get_caret_offset()
	var result: Dictionary = _filter.filter(new_text, caret)
	if String(result.get("text", new_text)) == new_text:
		return
	_applying = true
	var applied: bool = TextKitInputFilter.apply_result(_field, new_text, result)
	if applied:
		_refresh_field_after_correction()
	_applying = false


## Re-tokenizes the field after a programmatic correction.
##
## The filter edits the field's inner editor directly, so the field's tokenizer,
## diagnostics, and overlay would otherwise describe the pre-correction text.
func _refresh_field_after_correction() -> void:
	if _field == null or not is_instance_valid(_field):
		return
	if _field.has_method("_clear_diagnostics"):
		_field.call("_clear_diagnostics")
	if _field.has_method("_refresh_tokens"):
		_field.call("_refresh_tokens")
