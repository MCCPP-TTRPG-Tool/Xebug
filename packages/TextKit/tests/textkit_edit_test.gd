## Edit and edit-plan tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func test_plan_replace() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("a.b", 3)
	var plan: TextKitEditPlan = tokenizer.plan_replace(result.tokens[0], "x", 3)
	if not plan.is_valid_for(3):
		return Support.fail("plan should be valid for its generation")
	if plan.apply_to_text("a.b") != "x.b":
		return Support.fail("replace applied wrong")
	return Support.ok()


func test_plan_insert_after() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("a.b", 3)
	var plan: TextKitEditPlan = tokenizer.plan_insert_after(result.tokens[0], "c", 3)
	if plan.apply_to_text("a.b") != "ac.b":
		return Support.fail("insert applied wrong")
	return Support.ok()


func test_plan_remove() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("a.b", 3)
	var plan: TextKitEditPlan = tokenizer.plan_remove(result.tokens[0], 3)
	if plan.apply_to_text("a.b") != ".b":
		return Support.fail("remove applied wrong")
	return Support.ok()


func test_multiple_edits_apply_descending() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("a.b", 3)
	var plan: TextKitEditPlan = TextKitEditPlan.new(3)
	plan.add_edit(result.tokens[0].span, "x", 3, "first")
	plan.add_edit(result.tokens[1].span, "y", 3, "second")
	if plan.apply_to_text("a.b") != "x.y":
		return Support.fail("multiple edits applied wrong")
	return Support.ok()


func test_generation_guard() -> Dictionary:
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var result: TextKitTokenization = tokenizer.tokenize("a.b", 3)
	var plan: TextKitEditPlan = tokenizer.plan_replace(result.tokens[0], "x", 3)
	if not plan.is_valid_for(3):
		return Support.fail("plan should be valid for generation 3")
	if plan.is_valid_for(4):
		return Support.fail("plan should be stale for generation 4")
	return Support.ok()


func test_invalid_span_is_rejected() -> Dictionary:
	var plan: TextKitEditPlan = TextKitEditPlan.new(1)
	plan.add_edit(TextKitSpan.new(4, 2), "x", 1, "bad")
	if plan.is_valid_for(1):
		return Support.fail("invalid span should invalidate the plan")
	return Support.ok()


func test_empty_plan() -> Dictionary:
	var plan: TextKitEditPlan = TextKitEditPlan.new(1)
	if not plan.is_empty():
		return Support.fail("new plan should be empty")
	if plan.apply_to_text("a.b") != "a.b":
		return Support.fail("empty plan should not change text")
	return Support.ok()
