## Input-filter policy, caret preservation, grapheme cap, undo, and IME safety.
##
## Covers the canonical package-level [TextKitInputFilter]. Host subclasses
## (for example an engine adapter's vendor-prefixed subclass) keep their own
## handle/factory tests; this suite pins the shared algorithm and the
## [CodeEdit]/[LineEdit] application helpers.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


class ImeStub extends Control:
	func has_ime_text() -> bool:
		return true


func _filter(options: Dictionary) -> TextKitInputFilter:
	var filter: TextKitInputFilter = TextKitInputFilter.new()
	filter.configure(options)
	return filter


func test_allowlist_keeps_allowed_and_rejects_rest() -> Dictionary:
	var filter: TextKitInputFilter = _filter({"allowed_chars": "abc"})
	var result: Dictionary = filter.filter("aXbYc", 5)
	var rejected: Array = result.get("rejected", [])
	var ok: bool = String(result.get("text", "")) == "abc"
	ok = ok and rejected.size() == 2
	ok = ok and int((rejected[0] as Dictionary).get("code_point", 0)) == 88
	return Support.ok() if ok else Support.fail("allowlist did not keep only allowed characters")


func test_allowlist_does_not_rewrite_allowed_text() -> Dictionary:
	var filter: TextKitInputFilter = _filter({"allowed_chars": "abc"})
	var result: Dictionary = filter.filter("abc", 3)
	var ok: bool = String(result.get("text", "")) == "abc"
	ok = ok and (result.get("rejected", []) as Array).is_empty()
	ok = ok and filter.accepts("abc")
	return Support.ok() if ok else Support.fail("allowed text was reported as rejected")


func test_allowed_ranges_accept() -> Dictionary:
	var filter: TextKitInputFilter = _filter({})
	filter.add_range(0x30, 0x39)
	var result: Dictionary = filter.filter("a1b2", 4)
	var ok: bool = String(result.get("text", "")) == "12"
	ok = ok and not filter.is_empty()
	return Support.ok() if ok else Support.fail("code-point ranges were not honored")


func test_blocked_chars_are_rejected() -> Dictionary:
	var filter: TextKitInputFilter = _filter({"blocked_chars": "X"})
	var result: Dictionary = filter.filter("aXbXc", 5)
	var ok: bool = String(result.get("text", "")) == "abc"
	ok = ok and (result.get("rejected", []) as Array).size() == 2
	return Support.ok() if ok else Support.fail("blocked characters survived")


func test_caret_preserved_after_removal() -> Dictionary:
	var filter: TextKitInputFilter = _filter({"blocked_chars": "X"})
	var result: Dictionary = filter.filter("aXbXc", 5)
	var before: Dictionary = filter.filter("aXbXc", 2)
	var ok: bool = int(result.get("caret", -1)) == 3
	ok = ok and int(before.get("caret", -1)) == 1
	return Support.ok() if ok else Support.fail("caret was not adjusted for removed characters")


func test_max_graphemes_truncates_at_boundary() -> Dictionary:
	var filter: TextKitInputFilter = _filter({"max_graphemes": 2})
	var text: String = "a" + String.chr(0x0301) + "b" + String.chr(0x0301) + "c" + String.chr(0x0301)
	var result: Dictionary = filter.filter(text, text.length())
	var kept: String = String(result.get("text", ""))
	var ok: bool = kept == "a" + String.chr(0x0301) + "b" + String.chr(0x0301)
	ok = ok and int(result.get("caret", -1)) == kept.length()
	var rejected: Array = result.get("rejected", [])
	ok = ok and rejected.size() == 2
	ok = ok and StringName((rejected[0] as Dictionary).get("reason", &"")) \
		== TextKitInputFilter.REASON_MAX_GRAPHEMES
	return Support.ok() if ok else Support.fail("grapheme cap did not truncate at a cluster boundary")


func test_control_chars_blocked_when_enabled() -> Dictionary:
	var filter: TextKitInputFilter = _filter({"block_control": true})
	var result: Dictionary = filter.filter("a" + String.chr(0x01) + "b", 3)
	var ok: bool = String(result.get("text", "")) == "ab"
	var newline: Dictionary = _filter({"allow_newlines": false}).filter("a\nb", 3)
	ok = ok and String(newline.get("text", "")) == "ab"
	var tab: Dictionary = _filter({"allow_tabs": false}).filter("a\tb", 3)
	ok = ok and String(tab.get("text", "")) == "ab"
	return Support.ok() if ok else Support.fail("control/newline/tab policy not applied")


func test_passthrough_when_unconfigured() -> Dictionary:
	var filter: TextKitInputFilter = TextKitInputFilter.new()
	var result: Dictionary = filter.filter("any\text", 4)
	var ok: bool = filter.is_empty()
	ok = ok and String(result.get("text", "")) == "any\text"
	ok = ok and int(result.get("caret", -1)) == 4
	ok = ok and (result.get("rejected", []) as Array).is_empty()
	return Support.ok() if ok else Support.fail("unconfigured filter was not a passthrough")


func test_grapheme_count_subset() -> Dictionary:
	var combining: String = "e" + String.chr(0x0301)
	var family: String = String.chr(0x1F468) + String.chr(0x200D) + String.chr(0x1F469) \
		+ String.chr(0x200D) + String.chr(0x1F467)
	var flag: String = String.chr(0x1F1FA) + String.chr(0x1F1F8)
	var ok: bool = TextKitInputFilter.grapheme_count(combining) == 1
	ok = ok and TextKitInputFilter.grapheme_count(family) == 1
	ok = ok and TextKitInputFilter.grapheme_count(flag) == 1
	ok = ok and TextKitInputFilter.grapheme_count("ab") == 2
	ok = ok and TextKitInputFilter.grapheme_count("") == 0
	return Support.ok() if ok else Support.fail("grapheme subset counting is wrong")


func test_apply_result_edits_codeedit_and_preserves_caret() -> Dictionary:
	var editor: CodeEdit = CodeEdit.new()
	editor.text = "aXb"
	var filter: TextKitInputFilter = _filter({"blocked_chars": "X"})
	var result: Dictionary = filter.filter("aXb", 3)
	var applied: bool = TextKitInputFilter.apply_result(editor, "aXb", result)
	var ok: bool = applied
	ok = ok and editor.text == "ab"
	ok = ok and editor.get_caret_line() == 0
	ok = ok and editor.get_caret_column() == 2
	editor.free()
	return Support.ok() if ok else Support.fail("apply_result did not edit the CodeEdit")


func test_apply_result_groups_single_undo() -> Dictionary:
	var editor: CodeEdit = CodeEdit.new()
	editor.text = "aXb"
	var filter: TextKitInputFilter = _filter({"blocked_chars": "X"})
	TextKitInputFilter.apply_result(editor, "aXb", filter.filter("aXb", 3))
	var ok: bool = editor.text == "ab"
	editor.undo()
	ok = ok and editor.text == "aXb"
	editor.free()
	return Support.ok() if ok else Support.fail("filter edit was not a single undo action")


func test_apply_result_line_edit_fallback() -> Dictionary:
	var line: LineEdit = LineEdit.new()
	line.text = "aXb"
	line.caret_column = 3
	var filter: TextKitInputFilter = _filter({"blocked_chars": "X"})
	var applied: bool = TextKitInputFilter.apply_result(line, "aXb", filter.filter("aXb", 3))
	var ok: bool = applied and line.text == "ab" and line.caret_column == 2
	line.free()
	return Support.ok() if ok else Support.fail("LineEdit fallback did not filter")


func test_composition_active_is_ime_safe() -> Dictionary:
	var stub: ImeStub = ImeStub.new()
	var line: LineEdit = LineEdit.new()
	var result: Dictionary = _filter({"blocked_chars": "X"}).filter("aXb", 3)
	var ok: bool = TextKitInputFilter.is_composition_active(stub)
	ok = ok and not TextKitInputFilter.is_composition_active(line)
	ok = ok and not TextKitInputFilter.apply_result(stub, "aXb", result)
	stub.free()
	line.free()
	return Support.ok() if ok else Support.fail("IME composition was not respected")
