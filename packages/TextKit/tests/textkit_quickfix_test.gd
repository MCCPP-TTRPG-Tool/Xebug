## Quickfix generation, spans, and non-automatic repair tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _library(values: Array[String]) -> TextKitArrayLibrary:
	var library: TextKitArrayLibrary = TextKitArrayLibrary.new()
	for value: String in values:
		var entry: TextKitEntry = TextKitEntry.new()
		entry.value = value
		library.entries.append(entry)
	return library


func _descriptor(library: TextKitLibrary) -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"test.quickfix"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	descriptor.libraries[TextKitTokenKind.PATH_SEGMENT] = library
	return descriptor


func _validate(text: String, values: Array[String]) -> Array[TextKitDiagnostic]:
	var descriptor: TextKitDescriptor = _descriptor(_library(values))
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var tokens: Array[TextKitToken] = tokenizer.tokenize(text, 1).tokens
	var context: TextKitValidationContext = TextKitValidationContext.new(null, descriptor, text, 1)
	var validator: TextKitVocabularyValidator = TextKitVocabularyValidator.new(TextKitTokenKind.PATH_SEGMENT)
	return validator.validate(tokens, context)


func test_quickfix_carries_span_replacement_and_code() -> Dictionary:
	var text: String = "modd.authored"
	var diagnostics: Array[TextKitDiagnostic] = _validate(text, ["mode", "model"])
	if diagnostics.is_empty():
		return Support.fail("expected a diagnostic")
	var quickfix: TextKitQuickfix = diagnostics[0].quickfixes[0]
	if quickfix.span.start != 0 or quickfix.span.end != 4:
		return Support.fail("quickfix span should be the token span")
	if not quickfix.span.is_valid():
		return Support.fail("quickfix span should be valid")
	if quickfix.span.end > text.length():
		return Support.fail("quickfix span should stay inside the text")
	if quickfix.replacement != "mode" and quickfix.replacement != "model":
		return Support.fail("quickfix replacement wrong")
	if quickfix.diagnostic_code != TextKitDiagnosticCode.UNKNOWN_VALUE:
		return Support.fail("quickfix diagnostic code wrong")
	if quickfix.label.is_empty():
		return Support.fail("quickfix should have an English label")
	return Support.ok()


func test_quickfix_repairs_only_when_applied() -> Dictionary:
	var text: String = "modd.authored"
	var diagnostics: Array[TextKitDiagnostic] = _validate(text, ["mode"])
	if diagnostics.is_empty() or diagnostics[0].quickfixes.is_empty():
		return Support.fail("expected a quickfix")
	var quickfix: TextKitQuickfix = diagnostics[0].quickfixes[0]
	if text != "modd.authored":
		return Support.fail("validation must not rewrite the raw text")
	var plan: TextKitEditPlan = TextKitEditPlan.new(1)
	plan.add_edit(quickfix.span, quickfix.replacement, 1, "quickfix")
	if plan.apply_to_text(text) != "mode.authored":
		return Support.fail("applying the quickfix span should repair the text")
	if text != "modd.authored":
		return Support.fail("applying a plan must not mutate the original string")
	return Support.ok()


func test_quickfixes_are_bounded() -> Dictionary:
	var diagnostics: Array[TextKitDiagnostic] = _validate(
		"modd",
		["mode", "model", "modem", "modest"]
	)
	if diagnostics.is_empty():
		return Support.fail("expected a diagnostic")
	if diagnostics[0].quickfixes.size() > 3:
		return Support.fail("vocabulary quickfix count exceeded its default cap")
	for quickfix: TextKitQuickfix in diagnostics[0].quickfixes:
		if quickfix.replacement == "modd":
			return Support.fail("quickfix should not replace a value with itself")
	return Support.ok()


func test_no_quickfix_without_suggestions() -> Dictionary:
	var diagnostics: Array[TextKitDiagnostic] = _validate("zzzz", ["mode"])
	if diagnostics.is_empty():
		return Support.fail("expected an unknown-value diagnostic")
	if not diagnostics[0].quickfixes.is_empty():
		return Support.fail("no fuzzy match should mean no quickfix")
	return Support.ok()
