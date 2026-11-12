## A typed token-to-source reference.
class_name TextKitLink
extends RefCounted

const KIND_RESOURCE: StringName = &"resource"
const KIND_REGISTRY: StringName = &"registry"
const KIND_FILE: StringName = &"file"
const KIND_URL: StringName = &"url"

## One of the KIND_* constants.
var kind: StringName = KIND_RESOURCE
## Link target (resource path, registry id, file path, or URL).
var target: String = ""
## Optional source line.
var line: int = -1
## Optional source column.
var column: int = -1
## Optional display label.
var label: String = ""
## Host metadata.
var metadata: Dictionary[StringName, Variant] = {}


## Builds a link from a dictionary.
static func from_dictionary(source: Dictionary) -> TextKitLink:
	var link: TextKitLink = TextKitLink.new()
	link.kind = StringName(String(source.get("kind", "resource")))
	link.target = String(source.get("target", ""))
	link.line = int(source.get("line", -1))
	link.column = int(source.get("column", -1))
	link.label = String(source.get("label", ""))
	var metadata: Variant = source.get("metadata", {})
	if metadata is Dictionary:
		var source_metadata: Dictionary = metadata
		for key: Variant in source_metadata:
			link.metadata[StringName(String(key))] = source_metadata[key]
	return link


## Returns a JSON-safe dictionary representation.
func to_dictionary() -> Dictionary:
	return {
		"kind": String(kind),
		"target": target,
		"line": line,
		"column": column,
		"label": label,
		"metadata": metadata,
	}


## Returns true when the target is present and the kind is supported.
func is_valid() -> bool:
	return not target.is_empty() and is_supported_kind(kind)


## Returns true when [param value] is one of the supported link kinds.
static func is_supported_kind(value: StringName) -> bool:
	return value == KIND_RESOURCE \
		or value == KIND_REGISTRY \
		or value == KIND_FILE \
		or value == KIND_URL
