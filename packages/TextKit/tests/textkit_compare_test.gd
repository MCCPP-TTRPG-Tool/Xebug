## Token comparison tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func test_set_difference() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var result: Dictionary = TextKitCompare.compare("a.b", "a.c", tokenizer)
	if result["same"] != ["a"]:
		return Support.fail("same set wrong")
	if result["missing"] != ["b"]:
		return Support.fail("missing set wrong")
	if result["extra"] != ["c"]:
		return Support.fail("extra set wrong")
	return Support.ok()


func test_duplicates_are_reported() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new()
	var result: Dictionary = TextKitCompare.compare("a,a,b", "a,b", tokenizer)
	if result["duplicates"]["left"] != ["a"]:
		return Support.fail("left duplicates wrong")
	if result["duplicates"]["right"] != []:
		return Support.fail("right duplicates wrong")
	return Support.ok()


func test_ordered_conflicts() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var result: Dictionary = TextKitCompare.compare("a.b", "b.a", tokenizer, true)
	if result["conflicts"].size() != 2:
		return Support.fail("expected two ordered conflicts")
	return Support.ok()


func test_empty_values() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var result: Dictionary = TextKitCompare.compare("", "", tokenizer)
	if not result["same"].is_empty() or not result["missing"].is_empty() or not result["extra"].is_empty():
		return Support.fail("empty comparison should be empty")
	return Support.ok()


func test_csv_comparison() -> Dictionary:
	var tokenizer: TextKitCsvTokenizer = TextKitCsvTokenizer.new()
	var result: Dictionary = TextKitCompare.compare("x, y", "y, z", tokenizer)
	if result["same"] != ["y"]:
		return Support.fail("CSV same set wrong")
	if result["missing"] != ["x"]:
		return Support.fail("CSV missing set wrong")
	if result["extra"] != ["z"]:
		return Support.fail("CSV extra set wrong")
	return Support.ok()
