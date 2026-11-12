## CSV tokenizer round-trip, quoting, and whitespace tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func test_simple_list() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("crusher, current", 1)
	if result.tokens.size() != 2:
		return Support.fail("expected 2 tokens, got %d" % result.tokens.size())
	if not Support.resolved_ok(result.tokens[0], "crusher"):
		return Support.fail("token 0 resolved wrong")
	if not Support.resolved_ok(result.tokens[1], "current"):
		return Support.fail("token 1 resolved wrong")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_whitespace_is_preserved() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new()
	var text: String = "a,  b,c"
	var result: TextKitTokenization = tokenizer.tokenize(text, 1)
	if result.tokens.size() != 3:
		return Support.fail("expected 3 tokens, got %d" % result.tokens.size())
	if not Support.span_ok(result.tokens[1], 4, 5):
		return Support.fail("middle token should exclude surrounding spaces")
	if result.gaps_text() != ",  ,":
		return Support.fail("gap text wrong: '%s'" % result.gaps_text())
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_quoted_item() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new()
	var text: String = "\"a,b\", c"
	var result: TextKitTokenization = tokenizer.tokenize(text, 1)
	if result.tokens.size() != 2:
		return Support.fail("expected 2 tokens, got %d" % result.tokens.size())
	if not Support.raw_ok(result.tokens[0], text):
		return Support.fail("quoted token raw text mismatch")
	if not Support.resolved_ok(result.tokens[0], "a,b"):
		return Support.fail("quoted token resolved wrong")
	if not Support.resolved_ok(result.tokens[1], "c"):
		return Support.fail("second token resolved wrong")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_escaped_quote() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new()
	var text: String = "\"a\"\"b\", c"
	var result: TextKitTokenization = tokenizer.tokenize(text, 1)
	if not Support.resolved_ok(result.tokens[0], "a\"b"):
		return Support.fail("escaped quote resolved wrong")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_empty_items_are_preserved() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("a,,b", 1)
	if result.tokens.size() != 3:
		return Support.fail("expected 3 tokens, got %d" % result.tokens.size())
	if not result.tokens[1].span.is_empty():
		return Support.fail("middle empty token should be zero-length")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_leading_and_trailing_empty_items() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize(",a,", 1)
	if result.tokens.size() != 3:
		return Support.fail("expected 3 tokens, got %d" % result.tokens.size())
	if not result.tokens[0].span.is_empty():
		return Support.fail("leading item should be empty")
	if not result.tokens[2].span.is_empty():
		return Support.fail("trailing item should be empty")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_unterminated_quote_reports_error() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("\"a, b", 1)
	if result.error != &"unterminated_quote":
		return Support.fail("expected unterminated_quote error")
	if result.is_valid():
		return Support.fail("tokenization should be invalid")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_custom_separator() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new(";")
	var result: TextKitTokenization = tokenizer.tokenize("a; b", 1)
	if result.tokens.size() != 2:
		return Support.fail("expected 2 tokens, got %d" % result.tokens.size())
	if not Support.resolved_ok(result.tokens[1], "b"):
		return Support.fail("second token resolved wrong")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_empty_text_has_one_empty_item() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("", 1)
	if result.tokens.size() != 1:
		return Support.fail("expected 1 empty token, got %d" % result.tokens.size())
	if not result.tokens[0].span.is_empty():
		return Support.fail("empty CSV item should be zero-length")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_quoted_inner_spaces_are_preserved() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("\" a \", b", 1)
	if not Support.resolved_ok(result.tokens[0], " a "):
		return Support.fail("quoted inner spaces should be preserved")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_quote_mid_token_is_literal() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("a\"b, c", 1)
	if not Support.resolved_ok(result.tokens[0], "a\"b"):
		return Support.fail("mid-token quote should be literal")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_invalid_config_reports_errors() -> Dictionary:
	var bad_separator: TextKitCsvTokenizer = TextKitCsvTokenizer.new("")
	var separator_result: TextKitTokenization = bad_separator.tokenize("a,b", 1)
	if separator_result.error != &"invalid_separator":
		return Support.fail("empty separator should report invalid_separator")
	var bad_quote: TextKitCsvTokenizer = TextKitCsvTokenizer.new(",", "")
	var quote_result: TextKitTokenization = bad_quote.tokenize("a,b", 1)
	if quote_result.error != &"invalid_quote":
		return Support.fail("empty quote should report invalid_quote")
	if bad_separator.validate_config().size() != 1:
		return Support.fail("separator config should report one error")
	if bad_quote.validate_config().size() != 1:
		return Support.fail("quote config should report one error")
	return Support.ok()
