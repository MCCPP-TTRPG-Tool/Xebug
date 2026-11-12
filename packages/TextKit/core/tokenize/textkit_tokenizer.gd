## Base contract for a deterministic, headless tokenizer.
##
## Subclasses implement [method tokenize]. The mutation helpers return an
## explicit [TextKitEditPlan] so callers can apply the change through an editor
## backend and preserve undo/redo.
class_name TextKitTokenizer
extends RefCounted

## Returns a stable tokenizer id.
func get_id() -> StringName:
	return &""

## Returns the token kinds this tokenizer can produce.
func get_kinds() -> Array[StringName]:
	return []

## Tokenizes [param text] at [param generation].
func tokenize(_text: String, _generation: int = 0) -> TextKitTokenization:
	var result: TextKitTokenization = TextKitTokenization.new()
	result.error = &"not_implemented"
	return result

## Builds a plan that replaces [param token] with [param replacement].
func plan_replace(
	token: TextKitToken,
	replacement: String,
	generation: int = -1
) -> TextKitEditPlan:
	var plan: TextKitEditPlan = TextKitEditPlan.new(generation)
	if token == null or not token.span.is_valid():
		return plan
	plan.add_edit(token.span, replacement, generation, "replace")
	return plan

## Builds a plan that inserts [param fragment] immediately after [param token].
func plan_insert_after(
	token: TextKitToken,
	fragment: String,
	generation: int = -1
) -> TextKitEditPlan:
	var plan: TextKitEditPlan = TextKitEditPlan.new(generation)
	if token == null or not token.span.is_valid():
		return plan
	var insert_span: TextKitSpan = TextKitSpan.new(token.span.end, token.span.end)
	plan.add_edit(insert_span, fragment, generation, "insert")
	return plan

## Builds a plan that removes [param token]'s raw span.
func plan_remove(token: TextKitToken, generation: int = -1) -> TextKitEditPlan:
	var plan: TextKitEditPlan = TextKitEditPlan.new(generation)
	if token == null or not token.span.is_valid():
		return plan
	plan.add_edit(token.span, "", generation, "remove")
	return plan

## Returns configuration errors, or an empty array when valid.
func validate_config() -> Array[String]:
	return []
