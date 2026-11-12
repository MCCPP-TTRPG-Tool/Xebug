## Link model and field-link tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func _descriptor() -> TextKitDescriptor:
	var descriptor: TextKitDescriptor = TextKitDescriptor.new()
	descriptor.field_id = &"test.links"
	descriptor.tokenizer = TextKitPathTokenizer.new()
	descriptor.link_resolver = Callable(self, "_resolver")
	return descriptor


func _resolver(token: TextKitToken, _descriptor: TextKitDescriptor) -> Dictionary:
	return {
		"kind": "registry",
		"target": token.text,
		"line": 1,
		"column": 2,
		"label": token.text,
	}


func _token() -> TextKitToken:
	var token: TextKitToken = TextKitToken.new()
	token.span = TextKitSpan.new(0, 4)
	token.text = "mode"
	token.resolved = "mode"
	return token


func test_link_from_dictionary() -> Dictionary:
	var link: TextKitLink = TextKitLink.from_dictionary({
		"kind": "resource",
		"target": "res://mode.json",
		"line": 3,
		"column": 4,
		"label": "Mode",
		"metadata": {"source": "test"},
	})
	if not link.is_valid():
		return Support.fail("valid link reported invalid")
	if link.line != 3 or link.column != 4:
		return Support.fail("link position wrong")
	if link.metadata.get(&"source", "") != "test":
		return Support.fail("link metadata wrong")
	return Support.ok()


func test_unsupported_kind_is_invalid() -> Dictionary:
	var link: TextKitLink = TextKitLink.from_dictionary({"kind": "shell", "target": "rm -rf /"})
	if link.is_valid():
		return Support.fail("unsupported link kind should be invalid")
	return Support.ok()


func test_model_resolve_and_resolve_all() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor()
	var link: TextKitLink = TextKitLinkModel.resolve(_token(), descriptor)
	if link == null or link.target != "mode" or link.kind != TextKitLink.KIND_REGISTRY:
		return Support.fail("model resolve failed")
	var tokenizer: TextKitPathTokenizer = TextKitPathTokenizer.new()
	var tokenization: TextKitTokenization = tokenizer.tokenize("a.b", 1)
	var links: Array[TextKitLink] = TextKitLinkModel.resolve_all(tokenization, descriptor)
	if links.size() != 2:
		return Support.fail("resolve_all should return one link per token")
	return Support.ok()


func test_model_without_resolver_returns_null() -> Dictionary:
	var descriptor: TextKitDescriptor = _descriptor()
	descriptor.link_resolver = Callable()
	if TextKitLinkModel.resolve(_token(), descriptor) != null:
		return Support.fail("missing resolver should return null")
	return Support.ok()


func test_field_links() -> Dictionary:
	var field: TextKitField = TextKitField.create(_descriptor())
	field.text = "a.b"
	if field.get_links().size() != 2:
		field.free()
		return Support.fail("field get_links wrong")
	var link: TextKitLink = field.get_link(field.get_tokens()[0])
	if link == null or link.target != "a":
		field.free()
		return Support.fail("field get_link wrong")
	field.free()
	return Support.ok()
