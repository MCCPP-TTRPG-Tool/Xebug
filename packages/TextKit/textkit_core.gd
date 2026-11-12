## Headless TextKit facade for version and feature probing.
##
## Safe to use from tools and servers: this class does not import a [Control]
## or a host package.
class_name TextKitCore
extends RefCounted

## Returns the TextKit package version.
static func version() -> String:
	return TextKitVersion.VERSION

## Returns true when this TextKit package provides [param feature].
static func has_feature(feature: StringName) -> bool:
	if feature == &"model":
		return true
	if feature == &"tokenize.path":
		return true
	if feature == &"tokenize.csv":
		return true
	if feature == &"tokenize.word":
		return true
	if feature == &"edit_plan":
		return true
	if feature == &"descriptor":
		return true
	if feature == &"field_registry":
		return true
	if feature == &"text_map":
		return true
	if feature == &"input_filter":
		return true
	if feature == &"library":
		return true
	if feature == &"library.array":
		return true
	if feature == &"library.callable":
		return true
	if feature == &"fuzzy":
		return true
	if feature == &"validator":
		return true
	if feature == &"validation":
		return true
	if feature == &"quickfix":
		return true
	if feature == &"tokenize.json":
		return true
	if feature == &"link":
		return true
	if feature == &"compare":
		return true
	if feature == &"stats":
		return true
	return false
