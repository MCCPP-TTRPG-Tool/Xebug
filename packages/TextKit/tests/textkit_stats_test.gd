## Token/diagnostic statistics tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _descriptor(library: TextKitLibrary = null) -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.tokenizer = TextKitPathTokenizer.new()
	if library != null:
		descriptor.libraries[TextKitTokenKind.PATH_SEGMENT] = library
	return descriptor


func _library(values: Array[String]) -> TextKitArrayLibrary:
	var library: TextKitArrayLibrary = TextKitArrayLibrary.new()
	library.id = &"test"
	for value: String in values:
		var entry: TextKitEntry = TextKitEntry.new()
		entry.value = value
		library.entries.append(entry)
	return library


func _tokenize(text: String) -> TextKitTokenization:
	return TextKitPathTokenizer.new().tokenize(text, 1)


func test_token_stats() -> Dictionary:
	var stats: TextKitStats = TextKitStats.compute(_tokenize("a.b.c"), [], null)
	if stats.token_count != 3 or stats.unique_count != 3 or stats.duplicate_count != 0:
		return Support.fail("token counts wrong")
	if int(stats.by_kind.get(TextKitTokenKind.PATH_SEGMENT, 0)) != 3:
		return Support.fail("by_kind wrong")
	return Support.ok()


func test_duplicate_stats() -> Dictionary:
	var stats: TextKitStats = TextKitStats.compute(_tokenize("a.a"), [], null)
	if stats.token_count != 2 or stats.unique_count != 1 or stats.duplicate_count != 1:
		return Support.fail("duplicate stats wrong")
	return Support.ok()


func test_coverage_stats() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor(_library(["a", "b"]))
	var stats: TextKitStats = TextKitStats.compute(_tokenize("a.b.c"), [], descriptor)
	if stats.known_count != 2 or stats.unknown_count != 1 or stats.total_with_library != 3:
		return Support.fail("coverage counts wrong")
	if absf(stats.coverage() - (2.0 / 3.0)) > 0.001:
		return Support.fail("coverage ratio wrong")
	if int(stats.by_library.get(&"test", 0)) != 3:
		return Support.fail("by_library wrong")
	return Support.ok()


func test_diagnostic_counts() -> Dictionary:
	var diagnostics: Array[TextKitDiagnostic] = []
	for severity: int in [
		TextKitDiagnostic.Severity.ERROR,
		TextKitDiagnostic.Severity.WARNING,
		TextKitDiagnostic.Severity.INFO,
		TextKitDiagnostic.Severity.HINT,
	]:
		var diagnostic: TextKitDiagnostic = TextKitDiagnostic.new()
		diagnostic.severity = severity
		diagnostic.span = TextKitSpan.new(0, 1)
		diagnostics.append(diagnostic)
	var stats: TextKitStats = TextKitStats.compute(_tokenize("a"), diagnostics, null)
	if stats.error_count != 1 or stats.warning_count != 1:
		return Support.fail("error/warning counts wrong")
	if stats.info_count != 1 or stats.hint_count != 1:
		return Support.fail("info/hint counts wrong")
	return Support.ok()


func test_field_stats() -> Dictionary:
	var field: TextKitField = TextKitField.create(_descriptor())
	field.text = "a.b"
	var stats: TextKitStats = field.get_stats()
	field.free()
	if stats.token_count != 2:
		return Support.fail("field stats token count wrong")
	return Support.ok()


func test_stats_to_dictionary() -> Dictionary:
	var stats: TextKitStats = TextKitStats.compute(_tokenize("a.b"), [], null)
	var data: Dictionary = stats.to_dictionary()
	if int(data.get("tokens", 0)) != 2:
		return Support.fail("stats dictionary wrong")
	return Support.ok()
