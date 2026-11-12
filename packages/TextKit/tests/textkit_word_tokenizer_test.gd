## Word tokenizer round-trip and whitespace tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func test_words() -> Dictionary:
	var tokenizer: TextKitWordTokenizer = TextKitWordTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("race condition", 1)
	if result.tokens.size() != 2:
		return Support.fail("expected 2 tokens, got %d" % result.tokens.size())
	if not Support.span_ok(result.tokens[0], 0, 4):
		return Support.fail("token 0 span wrong")
	if not Support.span_ok(result.tokens[1], 5, 14):
		return Support.fail("token 1 span wrong")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_whitespace_and_newlines() -> Dictionary:
	var tokenizer: TextKitWordTokenizer = TextKitWordTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("a\n b\tc", 1)
	if result.tokens.size() != 3:
		return Support.fail("expected 3 tokens, got %d" % result.tokens.size())
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_empty_text() -> Dictionary:
	var tokenizer: TextKitWordTokenizer = TextKitWordTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("", 1)
	if not result.tokens.is_empty():
		return Support.fail("empty text should produce no tokens")
	if not result.gaps.is_empty():
		return Support.fail("empty text should produce no gaps")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_unicode_words() -> Dictionary:
	var tokenizer: TextKitWordTokenizer = TextKitWordTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("héllo 世界", 1)
	if result.tokens.size() != 2:
		return Support.fail("expected 2 tokens, got %d" % result.tokens.size())
	if not Support.span_ok(result.tokens[0], 0, 5):
		return Support.fail("unicode token 0 span wrong")
	if not Support.span_ok(result.tokens[1], 6, 8):
		return Support.fail("unicode token 1 span wrong")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_punctuation_stays_in_word() -> Dictionary:
	var tokenizer: TextKitWordTokenizer = TextKitWordTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("a.b(c)", 1)
	if result.tokens.size() != 1:
		return Support.fail("word tokenizer should not split punctuation")
	if result.tokens[0].text != "a.b(c)":
		return Support.fail("punctuation token text wrong")
	if not Support.round_trip_ok(result):
		return Support.fail("round-trip failed")
	return Support.ok()


func test_generation_is_preserved() -> Dictionary:
	var tokenizer: TextKitWordTokenizer = TextKitWordTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("a b", 42)
	if result.generation != 42:
		return Support.fail("generation was not preserved")
	return Support.ok()
