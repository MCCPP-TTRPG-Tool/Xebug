## Path tokenizer round-trip and span tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func test_simple_path_round_trip() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var text: String = "mode.authored.race_variant"
	var result: TextKitTokenization = tokenizer.tokenize(text, 7)
	if result.tokens.size() != 3:
		return Support.fail("expected 3 tokens, got %d" % result.tokens.size())
	if result.generation != 7:
		return Support.fail("generation was not preserved")
	if not Support.span_ok(result.tokens[0], 0, 4):
		return Support.fail("token 0 span wrong")
	if not Support.span_ok(result.tokens[1], 5, 13):
		return Support.fail("token 1 span wrong")
	if not Support.span_ok(result.tokens[2], 14, 26):
		return Support.fail("token 2 span wrong")
	if not Support.resolved_ok(result.tokens[0], "mode"):
		return Support.fail("token 0 resolved wrong")
	if result.tokens[0].kind != TextKitTokenKind.PATH_SEGMENT:
		return Support.fail("token kind wrong")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_empty_segments_are_preserved() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("a..b", 1)
	if result.tokens.size() != 3:
		return Support.fail("expected 3 tokens, got %d" % result.tokens.size())
	if not Support.span_ok(result.tokens[1], 2, 2):
		return Support.fail("empty segment span wrong")
	if not result.tokens[1].text.is_empty():
		return Support.fail("empty segment should have empty text")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_leading_and_trailing_separators() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize(".a.", 1)
	if result.tokens.size() != 3:
		return Support.fail("expected 3 tokens, got %d" % result.tokens.size())
	if not Support.span_ok(result.tokens[0], 0, 0):
		return Support.fail("leading empty span wrong")
	if not Support.span_ok(result.tokens[1], 1, 2):
		return Support.fail("middle span wrong")
	if not Support.span_ok(result.tokens[2], 3, 3):
		return Support.fail("trailing empty span wrong")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_whitespace_is_preserved_in_gaps() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var text: String = "a .  b"
	var result: TextKitTokenization = tokenizer.tokenize(text, 1)
	if result.tokens.size() != 2:
		return Support.fail("expected 2 tokens, got %d" % result.tokens.size())
	if not Support.span_ok(result.tokens[0], 0, 1):
		return Support.fail("token 0 should exclude whitespace")
	if not Support.span_ok(result.tokens[1], 5, 6):
		return Support.fail("token 1 should exclude whitespace")
	if result.gaps_text() != " .  ":
		return Support.fail("gap text wrong: '%s'" % result.gaps_text())
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_custom_separator() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new("::")
	var result: TextKitTokenization = tokenizer.tokenize("a::b", 1)
	if result.tokens.size() != 2:
		return Support.fail("expected 2 tokens, got %d" % result.tokens.size())
	if not Support.span_ok(result.tokens[0], 0, 1):
		return Support.fail("token 0 span wrong")
	if not Support.span_ok(result.tokens[1], 3, 4):
		return Support.fail("token 1 span wrong")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_empty_text_has_one_empty_segment() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("", 1)
	if result.tokens.size() != 1:
		return Support.fail("expected 1 empty token, got %d" % result.tokens.size())
	if not result.tokens[0].span.is_empty():
		return Support.fail("empty path token should be zero-length")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_invalid_separator_reports_error() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new("")
	var result: TextKitTokenization = tokenizer.tokenize("a.b", 1)
	if result.error != &"invalid_separator":
		return Support.fail("expected invalid_separator error")
	if result.is_valid():
		return Support.fail("tokenization should be invalid")
	if tokenizer.validate_config().size() != 1:
		return Support.fail("validate_config should report one error")
	return Support.ok()
