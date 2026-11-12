## TextKit facade.
##
## M4 exposes the model/tokenizers, field facade, diagnostics overlay, static
## libraries, fuzzy ranking, suggestion popup, validators, and quickfixes.
## History remains a later milestone.
class_name TextKit
extends RefCounted

## Returns the TextKit package version.
static func version() -> String:
	return TextKitCore.version()

## Creates a field for [param descriptor]. Options include [code]single_line[/code].
static func create_field(descriptor: TextKitDescriptor = null, options: Dictionary = {}) -> TextKitField:
	return TextKitField.create(descriptor, options)

## Returns true when this package provides [param feature].
static func has_feature(feature: StringName) -> bool:
	if feature == &"ui":
		return true
	if feature == &"field":
		return true
	if feature == &"line_field":
		return true
	if feature == &"overlay":
		return true
	if feature == &"span_geometry":
		return true
	if feature == &"grapheme_map":
		return true
	if feature == &"library":
		return true
	if feature == &"fuzzy":
		return true
	if feature == &"popup":
		return true
	if feature == &"validator":
		return true
	if feature == &"validation":
		return true
	if feature == &"quickfix":
		return true
	return TextKitCore.has_feature(feature)
