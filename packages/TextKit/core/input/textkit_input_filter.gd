## Configurable input filter for token-aware text fields.
##
## The canonical, package-level implementation. One copy lives in the TextKit
## core so every host (the standalone bundle, the Dream bundle, and any plugin
## that vendors `text_kit/`) shares the same algorithm; a plugin may subclass it
## (under its own vendor-prefixed name) without re-implementing the policy.
##
## The filter is a pure policy object: [method filter] returns a new text, a
## corrected caret, and the list of rejected code points. It never mutates its
## input and never rewrites text that is already allowed. The host opts in by
## configuring allowed characters, Unicode ranges, a blocked set, and/or a
## grapheme cap.
##
## The static application helpers apply one minimal edit inside a complex
## operation (a single undo action), restore the caret, and refuse to run while an
## IME composition is active so they never fight the platform input method.
##
## Native preference: when the running Godot build exposes [code]set_input_filter[/code]
## on a [TextEdit]/[CodeEdit]/[LineEdit], [method attach_native] installs this same
## [method filter] as a preventive hook. The hook runs inside the control's
## insert/paste/IME commit path before text is committed; the GDScript reactive
## [method apply_result] path is the fallback for stock builds. The policy stays
## canonical here; the native hook is a mirror, never a second algorithm.
##
## Undo grouping limit: the control schedules its user `text_changed` late, so the
## corrective edit runs after the user's edit action has been formed and cannot be
## merged into it in GDScript (proven: [method TextEdit.start_action] over-groups
## across the undo stack, and any programmatic `insert_text`/`remove_text` flushes
## the pending action). The correction is therefore a separate undo action on a
## [TextEdit]/[CodeEdit]. Grapheme counting uses a documented subset of Unicode
## grapheme clusters; full UAX #29 segmentation is a future native/provider
## concern.
class_name TextKitInputFilter
extends RefCounted

## Range pairs (inclusive start, inclusive end) treated as combining marks.
## A documented subset of Unicode general categories Mn/Mc/Me.
const COMBINING_RANGES: Array[int] = [
	0x0300, 0x036F, # Combining Diacritical Marks
	0x0483, 0x0489, # Cyrillic combining
	0x0591, 0x05BD, # Hebrew accents
	0x0610, 0x061A, # Arabic signs
	0x064B, 0x065F, # Arabic marks
	0x0670, 0x0670,
	0x06D6, 0x06DC,
	0x0900, 0x0903, # Devanagari
	0x093C, 0x093C,
	0x094D, 0x094D,
	0x1AB0, 0x1AFF, # Combining Diacritical Marks Extended
	0x1DC0, 0x1DFF, # Combining Diacritical Marks Supplement
	0x20D0, 0x20FF, # Combining Diacritical Marks for Symbols
	0xFE20, 0xFE2F, # Combining Half Marks
]

## Reason a code point was rejected: not permitted by the configured policy.
const REASON_DISALLOWED: StringName = &"disallowed_character"
## Reason a code point was rejected: it exceeded the grapheme cap.
const REASON_MAX_GRAPHEMES: StringName = &"max_graphemes"

## Explicit allowlist of characters. When non-empty the field is in allowlist
## mode: only these characters and [member allowed_ranges] are accepted.
var allowed_chars: String = ""
## Explicit blocklist of characters. A blocked character is always rejected,
## even in allowlist mode.
var blocked_chars: String = ""
## Inclusive Unicode code-point ranges accepted in allowlist mode.
var allowed_ranges: Array[Vector2i] = []
## Maximum grapheme clusters; 0 disables the cap.
var max_graphemes: int = 0
## Whether tab characters are accepted.
var allow_tabs: bool = true
## Whether newline characters are accepted.
var allow_newlines: bool = true
## Whether C0/C1 control characters are rejected.
var block_control: bool = false


## Applies recognized option keys.
##
## Keys: [code]allowed_chars[/code], [code]blocked_chars[/code],
## [code]allowed_ranges[/code] (an [Array] of [Vector2i], of two-element arrays,
## or a flat [PackedInt32Array] of pairs), [code]max_graphemes[/code],
## [code]allow_tabs[/code], [code]allow_newlines[/code], [code]block_control[/code].
func configure(options: Dictionary) -> void:
	if options.has("allowed_chars"):
		allowed_chars = String(options["allowed_chars"])
	if options.has("blocked_chars"):
		blocked_chars = String(options["blocked_chars"])
	if options.has("allowed_ranges"):
		_set_ranges(options["allowed_ranges"])
	if options.has("max_graphemes"):
		max_graphemes = maxi(0, int(options["max_graphemes"]))
	if options.has("allow_tabs"):
		allow_tabs = bool(options["allow_tabs"])
	if options.has("allow_newlines"):
		allow_newlines = bool(options["allow_newlines"])
	if options.has("block_control"):
		block_control = bool(options["block_control"])


## Returns true when no policy is configured, so [method filter] is a passthrough.
func is_empty() -> bool:
	return allowed_chars.is_empty() \
		and blocked_chars.is_empty() \
		and allowed_ranges.is_empty() \
		and max_graphemes <= 0 \
		and not block_control \
		and allow_tabs \
		and allow_newlines


## Returns true when [param text] already satisfies the policy.
func accepts(text: String) -> bool:
	return bool(filter(text, text.length()).get("rejected", []).is_empty())


## Filters [param text], preserving [param caret] across removed characters.
##
## The result is [code]{"text": String, "caret": int, "rejected": Array}[/code].
## Each rejected entry is [code]{"code_point": int, "offset": int, "reason":
## StringName}[/code]. Allowed text is returned unchanged.
func filter(text: String, caret: int) -> Dictionary:
	var rejected: Array[Dictionary] = []
	var safe_caret: int = clampi(caret, 0, text.length())
	if is_empty():
		return {"text": text, "caret": safe_caret, "rejected": rejected}
	var kept: String = ""
	var removed_before_caret: int = 0
	var index: int = 0
	while index < text.length():
		var character: String = text.substr(index, 1)
		var code: int = text.unicode_at(index)
		if is_code_point_allowed(code, character):
			kept += character
		else:
			rejected.append({
				"code_point": code,
				"offset": index,
				"reason": REASON_DISALLOWED,
			})
			if index < safe_caret:
				removed_before_caret += 1
		index += 1
	var new_caret: int = clampi(safe_caret - removed_before_caret, 0, kept.length())
	if max_graphemes > 0:
		var boundaries: PackedInt32Array = grapheme_boundaries(kept)
		if boundaries.size() - 1 > max_graphemes:
			var cut: int = boundaries[max_graphemes]
			var tail: String = kept.substr(cut)
			var tail_index: int = cut
			while tail_index < kept.length():
				rejected.append({
					"code_point": kept.unicode_at(tail_index),
					"offset": tail_index,
					"reason": REASON_MAX_GRAPHEMES,
				})
				tail_index += 1
			kept = kept.substr(0, cut)
			new_caret = mini(new_caret, cut)
	return {"text": kept, "caret": new_caret, "rejected": rejected}


## Returns true when [param code] / [param character] is accepted by the policy.
func is_code_point_allowed(code: int, character: String) -> bool:
	if not blocked_chars.is_empty() and blocked_chars.contains(character):
		return false
	if character == "\n" or character == "\r":
		if not allow_newlines:
			return false
		return not is_allowlist() or _in_allowed(code, character)
	if character == "\t":
		if not allow_tabs:
			return false
		return not is_allowlist() or _in_allowed(code, character)
	if block_control and is_control_code(code):
		return false
	if is_allowlist():
		return _in_allowed(code, character)
	return true


## Returns true when an allowlist (characters or ranges) is configured.
func is_allowlist() -> bool:
	return not allowed_chars.is_empty() or not allowed_ranges.is_empty()


## Adds an inclusive code-point range to the allowlist.
func add_range(start: int, end: int) -> void:
	allowed_ranges.append(Vector2i(mini(start, end), maxi(start, end)))


## Returns true when [param code] is a C0 or C1 control character.
static func is_control_code(code: int) -> bool:
	if code < 0:
		return false
	return code < 0x20 or (code >= 0x7F and code <= 0x9F)


## Returns true when [param code] is a combining mark in the documented subset.
static func is_combining(code: int) -> bool:
	var index: int = 0
	while index + 1 < COMBINING_RANGES.size():
		if code >= COMBINING_RANGES[index] and code <= COMBINING_RANGES[index + 1]:
			return true
		index += 2
	return false


## Returns true when [param code] is a variation selector.
static func is_variation_selector(code: int) -> bool:
	return (code >= 0xFE00 and code <= 0xFE0F) or (code >= 0xE0100 and code <= 0xE01EF)


## Returns true when [param code] is an emoji skin-tone modifier.
static func is_emoji_modifier(code: int) -> bool:
	return code >= 0x1F3FB and code <= 0x1F3FF


## Returns true when [param code] is a regional indicator (flag) code point.
static func is_regional_indicator(code: int) -> bool:
	return code >= 0x1F1E6 and code <= 0x1F1FF


## Returns code-point offsets at grapheme cluster boundaries, starting with 0 and
## ending with the text length.
static func grapheme_boundaries(text: String) -> PackedInt32Array:
	var boundaries: PackedInt32Array = PackedInt32Array()
	boundaries.append(0)
	var index: int = 0
	while index < text.length():
		index = _advance_grapheme(text, index)
		boundaries.append(index)
	return boundaries


## Returns the number of grapheme clusters in [param text] (documented subset).
static func grapheme_count(text: String) -> int:
	if text.is_empty():
		return 0
	return grapheme_boundaries(text).size() - 1


## Returns true when [param control] is composing IME text and must not be edited.
##
## Accepts a [LineEdit], a [TextEdit]/[CodeEdit], or a TextKit field that exposes
## [method get_editor]; anything else reports no composition.
static func is_composition_active(control: Object) -> bool:
	if control == null:
		return false
	if control.has_method("has_ime_text"):
		return bool(control.call("has_ime_text"))
	var editor: Object = _resolve_editor(control)
	if editor != null and editor.has_method("has_ime_text"):
		return bool(editor.call("has_ime_text"))
	return false


## Applies the [param result] of [method filter] to [param control].
##
## Returns true when the control text changed. The edit preserves the host's undo
## action and the corrected caret. A [LineEdit] fallback is updated in place; a
## [TextEdit]/[CodeEdit] backend receives one minimal edit inside a complex
## operation. Composition-active controls are left untouched.
static func apply_result(control: Object, original_text: String, result: Dictionary) -> bool:
	if control == null or is_composition_active(control):
		return false
	var filtered: String = String(result.get("text", original_text))
	if filtered == original_text:
		return false
	var caret: int = clampi(int(result.get("caret", filtered.length())), 0, filtered.length())
	if control is LineEdit:
		_apply_line_edit_text(control as LineEdit, original_text, filtered, caret)
		return true
	var editor: TextEdit = _resolve_editor(control)
	if editor == null:
		return false
	return _apply_editor_text(editor, original_text, filtered, caret)


## Returns true when [param control] exposes the native preventive input hook.
##
## The probe is a duck-typed [method Object.has_method] check, so the same
## GDScript fallback runs on a stock Godot build. A [TextKitField] is probed
## through its inner editor.
static func has_native_hook(control: Object) -> bool:
	return _native_target(control) != null


## Attaches this policy to [param control]'s native preventive input hook.
##
## The native hook calls [method filter] inside the control's insert/paste/IME
## commit path, so a rejected code point never becomes text and never creates a
## corrective undo action. Returns true when the hook was installed. The policy
## remains GDScript-canonical; the native hook only mirrors it. A host that gets
## true should not also run the reactive [method apply_result] path on the same
## control.
func attach_native(control: Object) -> bool:
	var target: Object = _native_target(control)
	if target == null:
		return false
	target.call("set_input_filter", Callable(self, "filter"))
	return true


## Removes this policy from [param control]'s native preventive input hook.
func detach_native(control: Object) -> void:
	var target: Object = _native_target(control)
	if target != null and target.has_method("clear_input_filter"):
		target.call("clear_input_filter")


## Returns the control or inner editor that owns the native input hook, or null.
static func _native_target(control: Object) -> Object:
	if control == null:
		return null
	if control.has_method("set_input_filter"):
		return control
	var editor: TextEdit = _resolve_editor(control)
	if editor != null and editor.has_method("set_input_filter"):
		return editor
	return null


## Returns the [TextEdit]/[CodeEdit] behind [param control], or null.
static func _resolve_editor(control: Object) -> TextEdit:
	if control is TextEdit:
		return control as TextEdit
	if control != null and control.has_method("get_editor"):
		var editor: Variant = control.call("get_editor")
		if editor is TextEdit:
			return editor as TextEdit
	return null


## Applies one minimal edit from [param original] to [param filtered] in a [LineEdit].
##
## Uses the control's own delete/insert API rather than [code]set_text[/code] so
## the existing undo stack is not cleared. Godot's [LineEdit] does not group the
## corrective edit into an undo action; only the TextKit/CodeEdit backend is
## undo-preserving.
static func _apply_line_edit_text(
	line_edit: LineEdit,
	original: String,
	filtered: String,
	caret: int
) -> void:
	var start: int = _common_prefix(original, filtered)
	var old_suffix: int = _common_suffix(original, filtered, start)
	var new_suffix: int = _common_suffix(filtered, original, start)
	var old_end: int = original.length() - old_suffix
	var new_end: int = filtered.length() - new_suffix
	if old_end > start:
		line_edit.delete_text(start, old_end)
	if new_end > start:
		line_edit.set_caret_column(start)
		line_edit.insert_text_at_caret(filtered.substr(start, new_end - start))
	line_edit.set_caret_column(caret)


## Applies one minimal edit from [param original] to [param filtered] in [param editor].
static func _apply_editor_text(
	editor: TextEdit,
	original: String,
	filtered: String,
	caret: int
) -> bool:
	var start: int = _common_prefix(original, filtered)
	var old_suffix: int = _common_suffix(original, filtered, start)
	var new_suffix: int = _common_suffix(filtered, original, start)
	var old_end: int = original.length() - old_suffix
	var new_end: int = filtered.length() - new_suffix
	var from: Vector2i = TextKitTextMap.line_column_at_offset(original, start)
	var to: Vector2i = TextKitTextMap.line_column_at_offset(original, old_end)
	editor.begin_complex_operation()
	if old_end > start:
		editor.remove_text(from.x, from.y, to.x, to.y)
	if new_end > start:
		editor.insert_text(filtered.substr(start, new_end - start), from.x, from.y)
	editor.end_complex_operation()
	var caret_position: Vector2i = TextKitTextMap.line_column_at_offset(filtered, caret)
	editor.set_caret_line(caret_position.x)
	editor.set_caret_column(caret_position.y)
	return true


## Returns the length of the common prefix of [param a] and [param b].
static func _common_prefix(a: String, b: String) -> int:
	var limit: int = mini(a.length(), b.length())
	var index: int = 0
	while index < limit and a.unicode_at(index) == b.unicode_at(index):
		index += 1
	return index


## Returns the length of the common suffix of [param a] and [param b] below [param floor].
static func _common_suffix(a: String, b: String, floor_index: int) -> int:
	var count: int = 0
	var a_length: int = a.length()
	var b_length: int = b.length()
	while count < a_length - floor_index \
			and count < b_length - floor_index \
			and a.unicode_at(a_length - 1 - count) == b.unicode_at(b_length - 1 - count):
		count += 1
	return count


## Returns true when [param code] / [param character] is in the allowlist.
func _in_allowed(code: int, character: String) -> bool:
	if not allowed_chars.is_empty() and allowed_chars.contains(character):
		return true
	for range: Vector2i in allowed_ranges:
		if code >= range.x and code <= range.y:
			return true
	return false


## Copies [param source] into [member allowed_ranges] defensively.
func _set_ranges(source: Variant) -> void:
	allowed_ranges.clear()
	if source is PackedInt32Array:
		var flat: PackedInt32Array = source
		var index: int = 0
		while index + 1 < flat.size():
			add_range(flat[index], flat[index + 1])
			index += 2
	elif source is Array:
		for item: Variant in source:
			if item is Vector2i:
				var range: Vector2i = item
				add_range(range.x, range.y)
			elif item is Array and (item as Array).size() >= 2:
				var pair: Array = item
				add_range(int(pair[0]), int(pair[1]))
			elif item is PackedInt32Array and (item as PackedInt32Array).size() >= 2:
				var packed: PackedInt32Array = item
				add_range(packed[0], packed[1])


## Advances past one grapheme cluster starting at [param start].
static func _advance_grapheme(text: String, start: int) -> int:
	var index: int = start + 1
	if is_regional_indicator(text.unicode_at(start)) \
			and index < text.length() \
			and is_regional_indicator(text.unicode_at(index)):
		index += 1
	return _consume_cluster_tail(text, index)


## Consumes combining marks, variation selectors, modifiers, and ZWJ joins.
static func _consume_cluster_tail(text: String, start: int) -> int:
	var index: int = start
	while index < text.length():
		var code: int = text.unicode_at(index)
		if is_combining(code) or is_variation_selector(code) or is_emoji_modifier(code):
			index += 1
			continue
		if code == 0x200D:
			var joined: int = index + 1
			if joined < text.length():
				joined = _advance_grapheme(text, joined)
			index = joined
			continue
		break
	return index
