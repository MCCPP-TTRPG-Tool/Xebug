## Descriptor validation and freeze/clone tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _valid_descriptor() -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"test.path"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	return descriptor


func test_default_descriptor_is_invalid() -> Dictionary:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	if descriptor.validate_config().is_empty():
		return Support.fail("descriptor without a tokenizer should be invalid")
	return Support.ok()


func test_path_descriptor_is_valid() -> Dictionary:
	var descriptor: TextKitDescriptor = _valid_descriptor()
	if not descriptor.validate_config().is_empty():
		return Support.fail("valid descriptor reported errors: %s" % str(descriptor.validate_config()))
	return Support.ok()


func test_freeze_and_clone() -> Dictionary:
	var descriptor: TextKitDescriptor = _valid_descriptor()
	descriptor.freeze()
	if not descriptor.is_frozen():
		return Support.fail("descriptor should be frozen")
	var clone: TextKitDescriptor = descriptor.clone_for_field()
	if clone.is_frozen():
		return Support.fail("clone should not be frozen")
	if clone.tokenizer != descriptor.tokenizer:
		return Support.fail("clone should share the stateless tokenizer")
	return Support.ok()


func test_negative_max_tokens_is_invalid() -> Dictionary:
	var descriptor: TextKitDescriptor = _valid_descriptor()
	descriptor.max_tokens = -1
	if descriptor.validate_config().is_empty():
		return Support.fail("negative max_tokens should be invalid")
	return Support.ok()


func test_whitespace_field_id_is_invalid() -> Dictionary:
	var descriptor: TextKitDescriptor = _valid_descriptor()
	descriptor.field_id = &"   "
	if descriptor.validate_config().is_empty():
		return Support.fail("whitespace field_id should be invalid")
	return Support.ok()
