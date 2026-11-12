## Tokenization model tests: gaps, token lookup, and raw text.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func test_build_gaps_complement() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var text: String = "a.b"
	var result: TextKitTokenization = tokenizer.tokenize(text, 1)
	if result.gaps.size() != 1:
		return Support.fail("expected 1 gap, got %d" % result.gaps.size())
	if not result.gaps[0].start == 1 or not result.gaps[0].end == 2:
		return Support.fail("gap span wrong")
	if result.gaps_text() != ".":
		return Support.fail("gap text wrong")
	return Support.ok()


func test_token_at_offset() -> Dictionary:
	var tokenizer: TextKitWordTokenizer = TextKitWordTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("alpha beta", 1)
	var token: TextKitToken = result.token_at_offset(7)
	if token == null:
		return Support.fail("offset 7 should resolve to a token")
	if token.text != "beta":
		return Support.fail("token at offset 7 should be beta")
	if result.token_at_offset(5) != null:
		return Support.fail("whitespace offset should not resolve to a token")
	return Support.ok()


func test_token_raw_text() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new()
	var text: String = "\"a,b\", c"
	var result: TextKitTokenization = tokenizer.tokenize(text, 1)
	if not Support.raw_ok(result.tokens[0], text):
		return Support.fail("token raw text should equal its span slice")
	if result.tokens[0].raw_text(text) != "\"a,b\"":
		return Support.fail("raw_text helper wrong")
	return Support.ok()


func test_empty_tokenization_is_valid() -> Dictionary:
	var tokenization: TextKitTokenization = TextKitTokenization.new()
	if not tokenization.is_valid():
		return Support.fail("new tokenization should be valid until an error is set")
	if not tokenization.token_at_offset(0) == null:
		return Support.fail("empty tokenization should have no token")
	return Support.ok()
