## Binds a library to a token kind and optional segment position.
##
## Resolution order is exact [code](kind, segment_index)[/code] >
## [code](kind, -1)[/code] > [member TextKitDescriptor.libraries][code][kind][/code].
class_name TextKitLibraryBinding
extends RefCounted

## Token kind this binding applies to; empty matches any kind.
var kind: StringName = &""
## Segment index this binding applies to; -1 matches any segment.
var segment_index: int = -1
## Library used when the binding matches.
var library: TextKitLibrary = null
## Higher priority wins when several bindings match.
var priority: int = 0


## Creates a binding. All arguments are optional.
func _init(
	p_kind: StringName = &"",
	p_segment_index: int = -1,
	p_library: TextKitLibrary = null,
	p_priority: int = 0
) -> void:
	kind = p_kind
	segment_index = p_segment_index
	library = p_library
	priority = p_priority


## Returns true when this binding applies to [param token].
func matches(token: TextKitToken) -> bool:
	if token == null:
		return false
	if not String(kind).is_empty() and token.kind != kind:
		return false
	if segment_index >= 0 and token.segment_index != segment_index:
		return false
	return true


## Returns configuration errors.
func validate_config() -> Array[String]:
	var errors: Array[String] = []
	if library == null:
		errors.append("library binding requires a library")
	if segment_index < -1:
		errors.append("segment_index must be >= -1")
	return errors
