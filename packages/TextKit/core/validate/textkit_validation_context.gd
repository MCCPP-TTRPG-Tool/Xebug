## Read-only context passed to TextKit validators.
##
## The field is duck-typed as [Object] so core validation does not depend on a
## [Control]. Cross-field validators resolve peer fields and libraries through
## [member metadata] or a host-supplied [TextKitFieldRegistry]; they read last
## diagnostics but never call another field's [code]validate()[/code].
class_name TextKitValidationContext
extends RefCounted

## Field being validated; null for headless checks.
var field: Object = null
## Descriptor for the field being validated.
var descriptor: TextKitDescriptor = null
## Raw text being validated.
var raw_text: String = ""
## Tokenization generation being validated.
var generation: int = -1
## Read-only host metadata: fields, libraries, registries, and opaque values.
var metadata: Dictionary[StringName, Variant] = {}


## Creates a context. All arguments are optional.
func _init(
	p_field: Object = null,
	p_descriptor: TextKitDescriptor = null,
	p_raw_text: String = "",
	p_generation: int = -1,
	p_metadata: Dictionary[StringName, Variant] = {}
) -> void:
	field = p_field
	descriptor = p_descriptor
	raw_text = p_raw_text
	generation = p_generation
	for key: StringName in p_metadata:
		metadata[key] = p_metadata[key]


## Returns a peer field for [param field_id], or null.
func get_field(field_id: StringName) -> Object:
	if field != null and descriptor != null and descriptor.field_id == field_id:
		return field
	var fields: Variant = _metadata_value(&"fields")
	if fields is Dictionary:
		var field_map: Dictionary = fields
		var candidate: Variant = field_map.get(field_id, null)
		if candidate == null:
			candidate = field_map.get(String(field_id), null)
		if candidate is Object:
			return candidate
	var registry: Variant = _metadata_value(&"field_registry")
	if registry != null and registry.has_method("get_field"):
		var resolved: Variant = registry.call("get_field", field_id)
		if resolved is Object:
			return resolved
	return null


## Returns a library for [param library_id], or null.
func get_library(library_id: StringName) -> TextKitLibrary:
	var libraries: Variant = _metadata_value(&"libraries")
	if libraries is Dictionary:
		var library_map: Dictionary = libraries
		var candidate: Variant = library_map.get(library_id, null)
		if candidate == null:
			candidate = library_map.get(String(library_id), null)
		if candidate is TextKitLibrary:
			return candidate
	if descriptor != null:
		var direct: Variant = descriptor.libraries.get(library_id, null)
		if direct is TextKitLibrary:
			return direct
		for key: StringName in descriptor.libraries:
			var candidate_library: Variant = descriptor.libraries[key]
			if candidate_library is TextKitLibrary:
				var typed_library: TextKitLibrary = candidate_library
				if typed_library.id == library_id:
					return typed_library
	return null


## Returns the last diagnostics reported by [param field_id], or an empty array.
##
## This reads the peer field's stored diagnostics. It never invokes validation.
func get_last_diagnostics(field_id: StringName) -> Array[TextKitDiagnostic]:
	var diagnostics: Array[TextKitDiagnostic] = []
	var target: Object = get_field(field_id)
	if target == null or not target.has_method("get_diagnostics"):
		return diagnostics
	var result: Variant = target.call("get_diagnostics")
	if not result is Array:
		return diagnostics
	var items: Array = result
	for item: Variant in items:
		if item is TextKitDiagnostic:
			diagnostics.append(item)
	return diagnostics


## Looks up a metadata key by [StringName] and then by [String].
func _metadata_value(key: StringName) -> Variant:
	if metadata.has(key):
		return metadata[key]
	return metadata.get(String(key), null)
