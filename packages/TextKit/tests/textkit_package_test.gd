## TextKit package presence and version tests.
extends Node

const Support = preload("res://addons/text_kit/tests/textkit_test_support.gd")


func test_package_available() -> Dictionary:
	if not TextKitPackage.available():
		return Support.fail("TextKitPackage.available() should be true")
	return Support.ok()


func test_package_version() -> Dictionary:
	if TextKitPackage.version() != TextKitVersion.VERSION:
		return Support.fail("TextKitPackage.version() does not match TextKitVersion")
	return Support.ok()


func test_package_features() -> Dictionary:
	if not TextKitPackage.has_feature(&"model"):
		return Support.fail("model feature should be advertised")
	if not TextKitPackage.has_feature(&"tokenize.csv"):
		return Support.fail("tokenize.csv feature should be advertised")
	if not TextKitPackage.has_feature(&"ui"):
		return Support.fail("ui should be advertised in M1")
	if not TextKit.has_feature(&"field"):
		return Support.fail("field feature should be advertised")
	if not TextKit.has_feature(&"overlay"):
		return Support.fail("overlay feature should be advertised")
	if not TextKit.has_feature(&"popup"):
		return Support.fail("popup feature should be advertised")
	if not TextKitCore.has_feature(&"field_registry"):
		return Support.fail("field_registry should be a core feature")
	if not TextKitCore.has_feature(&"library"):
		return Support.fail("library should be a core feature")
	if not TextKitCore.has_feature(&"text_map"):
		return Support.fail("text_map should be a core feature")
	if not TextKitCore.has_feature(&"tokenize.json"):
		return Support.fail("tokenize.json should be a core feature")
	if not TextKitCore.has_feature(&"link"):
		return Support.fail("link should be a core feature")
	if not TextKitCore.has_feature(&"stats"):
		return Support.fail("stats should be a core feature")
	if not TextKit.has_feature(&"validator"):
		return Support.fail("validator feature should be advertised")
	if not TextKitCore.has_feature(&"validation"):
		return Support.fail("validation should be a core feature")
	if not TextKit.has_feature(&"quickfix"):
		return Support.fail("quickfix feature should be advertised")
	if TextKitCore.has_feature(&"ui"):
		return Support.fail("headless core should not advertise ui")
	return Support.ok()
