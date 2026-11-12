## Weak-reference field registry tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func test_register_get_unregister() -> Dictionary:
	var registry: TextKitFieldRegistry = TextKitFieldRegistry.new()
	var field: Node = Node.new()
	if not registry.register(field, &"field.one"):
		field.free()
		return Support.fail("register should succeed")
	if registry.get_field(&"field.one") != field:
		field.free()
		return Support.fail("get_field should return the registered object")
	var ids: Array[StringName] = registry.list_ids()
	if ids.size() != 1 or ids[0] != &"field.one":
		field.free()
		return Support.fail("list_ids wrong")
	registry.unregister(&"field.one")
	if registry.get_field(&"field.one") != null:
		field.free()
		return Support.fail("unregister should remove the field")
	field.free()
	return Support.ok()


func test_duplicate_id_is_rejected() -> Dictionary:
	var registry: TextKitFieldRegistry = TextKitFieldRegistry.new()
	var first: Node = Node.new()
	var second: Node = Node.new()
	registry.register(first, &"dup")
	if registry.register(second, &"dup"):
		first.free()
		second.free()
		return Support.fail("live duplicate id should be rejected")
	first.free()
	second.free()
	return Support.ok()


func test_prune_removes_dead_references() -> Dictionary:
	var registry: TextKitFieldRegistry = TextKitFieldRegistry.new()
	var field: Node = Node.new()
	registry.register(field, &"dead")
	field.free()
	registry.prune()
	if registry.get_field(&"dead") != null:
		return Support.fail("prune should remove dead references")
	if registry.size() != 0:
		return Support.fail("registry should be empty after prune")
	return Support.ok()


func test_empty_id_is_rejected() -> Dictionary:
	var registry: TextKitFieldRegistry = TextKitFieldRegistry.new()
	var field: Node = Node.new()
	if registry.register(field, &""):
		field.free()
		return Support.fail("empty id should be rejected")
	field.free()
	return Support.ok()
