## Shared, provider-agnostic representation of a debug value.
##
## Used by the console, watch window, inspector, and any engine adapter so
## all consumers render the same typed shape regardless of the value's origin.
class_name XebugDebugValue
extends RefCounted

## Runtime type name (e.g. "int", "Object", "Dictionary").
var type_name: String = "Nil"
## Raw value. May be null for opaque/expired references.
var value: Variant = null
## Short single-line preview suitable for a table row.
var preview: String = "<null>"
## Child values for expandable types (arrays, dictionaries, objects).
var children: Array[XebugDebugValue] = []
## Whether the value can be written back to its source.
var editable: bool = false
## Error text when evaluation failed; empty when successful.
var error: String = ""
## Provider id that produced the value (e.g. "runtime", "dream").
var source: String = "runtime"


## Builds a value from any Variant.
static func from_variant(p_value: Variant, p_source: String = "runtime") -> XebugDebugValue:
	var result: XebugDebugValue = XebugDebugValue.new()
	result.value = p_value
	result.type_name = type_string(typeof(p_value))
	result.preview = _preview(p_value)
	result.source = p_source
	if p_value is Array:
		for item: Variant in p_value:
			result.children.append(from_variant(item, p_source))
	elif p_value is Dictionary:
		for key: Variant in p_value:
			var child: XebugDebugValue = from_variant(p_value[key], p_source)
			child.preview = "%s: %s" % [str(key), child.preview]
			result.children.append(child)
	return result


## Builds an error value carrying a message.
static func error_value(p_message: String, p_source: String = "runtime") -> XebugDebugValue:
	var result: XebugDebugValue = XebugDebugValue.new()
	result.type_name = "Error"
	result.error = p_message
	result.preview = "<error: %s>" % p_message
	result.source = p_source
	return result


## Returns a JSON-safe dictionary representation.
func to_dictionary() -> Dictionary:
	var child_dicts: Array[Dictionary] = []
	for child: XebugDebugValue in children:
		child_dicts.append(child.to_dictionary())
	return {
		"type": type_name,
		"preview": preview,
		"error": error,
		"editable": editable,
		"source": source,
		"children": child_dicts,
	}


static func _preview(p_value: Variant) -> String:
	if p_value == null:
		return "<null>"
	var text: String = str(p_value)
	if text.length() > 160:
		text = text.substr(0, 160) + "..."
	return text
