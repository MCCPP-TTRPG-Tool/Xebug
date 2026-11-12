## Library, fuzzy ranking, binding, and async contract tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _entry(value: String, label: String = "") -> TextKitEntry:
	var entry: TextKitEntry = TextKitEntry.new()
	entry.value = value
	entry.label = label
	return entry


func _library(values: Array[String]) -> TextKitArrayLibrary:
	var library: TextKitArrayLibrary = TextKitArrayLibrary.new()
	for value: String in values:
		library.entries.append(_entry(value))
	return library


func _token(kind: StringName, segment_index: int) -> TextKitToken:
	var token: TextKitToken = TextKitToken.new()
	token.kind = kind
	token.segment_index = segment_index
	token.span = TextKitSpan.new(0, 1)
	token.text = "x"
	return token


func _provider(_prefix: String, _limit: int) -> Array:
	return ["mode", "model"]


func test_array_library_ranks_prefix_matches() -> Dictionary:
	var library: TextKitArrayLibrary = _library(["model", "mode", "territory"])
	var entries: Array[TextKitEntry] = library.suggest("mod", 10)
	if entries.size() != 2:
		return Support.fail("expected 2 prefix matches, got %d" % entries.size())
	if entries[0].value != "mode":
		return Support.fail("shorter exact-prefix match should rank first")
	if entries[1].value != "model":
		return Support.fail("second match wrong")
	return Support.ok()


func test_array_library_exact_match_first() -> Dictionary:
	var entries: Array[TextKitEntry] = _library(["model", "mode"]).suggest("mode", 10)
	if entries[0].value != "mode":
		return Support.fail("exact match should rank first")
	return Support.ok()


func test_array_library_has_and_lookup() -> Dictionary:
	var library: TextKitArrayLibrary = _library(["mode", "model"])
	if not library.has("mode"):
		return Support.fail("has should find an exact value")
	if library.has("missing"):
		return Support.fail("has should reject a missing value")
	if library.lookup("model") == null:
		return Support.fail("lookup should find an exact value")
	return Support.ok()


func test_fuzzy_substring_and_limit() -> Dictionary:
	var entries: Array[TextKitEntry] = _library(["alphabet", "alpha", "beta"]).suggest("pha", 1)
	if entries.size() != 1:
		return Support.fail("limit should return one entry")
	if entries[0].value != "alpha":
		return Support.fail("shorter substring match should rank first")
	return Support.ok()


func test_fuzzy_mru_boost() -> Dictionary:
	var library: TextKitArrayLibrary = _library(["ab", "ac"])
	var entries: Array[TextKitEntry] = TextKitFuzzy.rank(library.entries, "a", 10, ["ac"])
	if entries.is_empty() or entries[0].value != "ac":
		return Support.fail("MRU entry should be boosted")
	return Support.ok()


func test_callable_library() -> Dictionary:
	var library: TextKitCallableLibrary = TextKitCallableLibrary.new()
	library.provider = Callable(self, "_provider")
	var entries: Array[TextKitEntry] = library.suggest("mo", 10)
	if entries.size() != 2:
		return Support.fail("callable provider should return entries")
	if not library.has("mode"):
		return Support.fail("callable has should work")
	if library.lookup("model") == null:
		return Support.fail("callable lookup should work")
	if not library.validate_config().is_empty():
		return Support.fail("valid provider should pass validation")
	return Support.ok()


func test_callable_library_requires_provider() -> Dictionary:
	var library: TextKitCallableLibrary = TextKitCallableLibrary.new()
	if library.validate_config().is_empty():
		return Support.fail("missing provider should be invalid")
	return Support.ok()


func test_async_contract() -> Dictionary:
	var library: TextKitLibrary = TextKitLibrary.new()
	if library.is_async():
		return Support.fail("base library should be synchronous")
	if library.request_suggest("mo", 10) != -1:
		return Support.fail("base request_suggest should return -1")
	var received: Array = []
	library.suggestions_ready.connect(
		func(request_id: int, entries: Array[TextKitEntry]) -> void:
			received.append([request_id, entries.size()])
	)
	library.notify_suggestions(7, [_entry("mode")])
	if received.size() != 1:
		return Support.fail("suggestions_ready should fire once")
	if int(received[0][0]) != 7 or int(received[0][1]) != 1:
		return Support.fail("async payload wrong")
	return Support.ok()


func test_library_binding_matches() -> Dictionary:
	var binding: TextKitLibraryBinding = TextKitLibraryBinding.new()
	binding.kind = TextKitTokenKind.PATH_SEGMENT
	binding.segment_index = 1
	binding.library = _library(["x"])
	if not binding.matches(_token(TextKitTokenKind.PATH_SEGMENT, 1)):
		return Support.fail("binding should match the exact segment")
	if binding.matches(_token(TextKitTokenKind.PATH_SEGMENT, 0)):
		return Support.fail("binding should reject another segment")
	if not binding.validate_config().is_empty():
		return Support.fail("valid binding should pass validation")
	var invalid: TextKitLibraryBinding = TextKitLibraryBinding.new()
	if invalid.validate_config().is_empty():
		return Support.fail("binding without a library should be invalid")
	return Support.ok()


func test_descriptor_library_for_priority() -> Dictionary:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.tokenizer = TextKitPathTokenizer.new()
	var default_library: TextKitArrayLibrary = _library(["default"])
	var authored_library: TextKitArrayLibrary = _library(["authored"])
	descriptor.libraries[TextKitTokenKind.PATH_SEGMENT] = default_library
	var binding: TextKitLibraryBinding = TextKitLibraryBinding.new()
	binding.kind = TextKitTokenKind.PATH_SEGMENT
	binding.segment_index = 1
	binding.library = authored_library
	binding.priority = 10
	descriptor.library_bindings.append(binding)
	if descriptor.library_for(_token(TextKitTokenKind.PATH_SEGMENT, 0)) != default_library:
		return Support.fail("segment 0 should use the default library")
	if descriptor.library_for(_token(TextKitTokenKind.PATH_SEGMENT, 1)) != authored_library:
		return Support.fail("segment 1 should use the bound library")
	if descriptor.library_for(_token(TextKitTokenKind.PATH_SEGMENT, 2)) != default_library:
		return Support.fail("segment 2 should fall back to the default library")
	if descriptor.library_for(_token(TextKitTokenKind.WORD, 0)) != null:
		return Support.fail("unknown kind should have no library")
	return Support.ok()
