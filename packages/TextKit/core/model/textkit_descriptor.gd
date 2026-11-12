## The field contract: tokenizer plus field-level policy.
##
## Libraries and validators are additive; actions and history remain later
## milestones. This class is intentionally additive.
class_name TextKitDescriptor
extends RefCounted

## Descriptor schema version.
var schema_version: int = 1
## Optional stable field id for debug/inspector addressing.
var field_id: StringName = &""
## Tokenizer used by the field.
var tokenizer: TextKitTokenizer = null
## Token kinds the host expects; empty means the tokenizer's kinds.
var token_kinds: Array[StringName] = []
## Default libraries keyed by token kind.
var libraries: Dictionary[StringName, TextKitLibrary] = {}
## Higher-priority per-segment library bindings.
var library_bindings: Array[TextKitLibraryBinding] = []
## Validators run by [method TextKitField.validate], sorted by validator order.
var validators: Array[TextKitValidator] = []
## Opt-in history key; empty disables history.
var history_key: StringName = &""
## Whether the host form should block save/export on ERROR diagnostics.
var block_on_error: bool = false
## Whether free text is allowed outside known tokens.
var allow_free_text: bool = true
## Maximum tokens; 0 means unlimited.
var max_tokens: int = 0
## Whether history/debug output must redact this field.
var sensitive: bool = false
## Optional host link resolver: resolver(token, descriptor) -> TextKitLink/Dictionary.
var link_resolver: Callable = Callable()
## Host metadata.
var metadata: Dictionary[StringName, Variant] = {}

## Internal freeze flag.
var _frozen: bool = false


## Marks the descriptor as frozen. Callers must not mutate it afterward.
func freeze() -> void:
	_frozen = true


## Returns true when [method freeze] has been called.
func is_frozen() -> bool:
	return _frozen


## Returns an unfrozen copy suitable for per-field customization.
func clone_for_field() -> TextKitDescriptor:
	var clone: TextKitDescriptor = TextKitDescriptor.new()
	clone.schema_version = schema_version
	clone.field_id = field_id
	clone.tokenizer = tokenizer
	for kind: StringName in token_kinds:
		clone.token_kinds.append(kind)
	for key: StringName in libraries:
		clone.libraries[key] = libraries[key]
	for binding: TextKitLibraryBinding in library_bindings:
		clone.library_bindings.append(binding)
	for validator: TextKitValidator in validators:
		clone.validators.append(validator)
	clone.history_key = history_key
	clone.block_on_error = block_on_error
	clone.allow_free_text = allow_free_text
	clone.max_tokens = max_tokens
	clone.sensitive = sensitive
	clone.link_resolver = link_resolver
	for key: StringName in metadata:
		clone.metadata[key] = metadata[key]
	return clone


## Returns configuration errors, or an empty array when valid.
func validate_config() -> Array[String]:
	var errors: Array[String] = []
	if tokenizer == null:
		errors.append("tokenizer is required")
	else:
		errors.append_array(tokenizer.validate_config())
	if max_tokens < 0:
		errors.append("max_tokens must be >= 0")
	var field_id_text: String = String(field_id)
	if not field_id_text.is_empty() and field_id_text.strip_edges().is_empty():
		errors.append("field_id must not be whitespace")
	for key: StringName in libraries:
		if libraries[key] == null:
			errors.append("library '%s' is null" % String(key))
	for binding: TextKitLibraryBinding in library_bindings:
		if binding == null:
			errors.append("library binding is null")
			continue
		errors.append_array(binding.validate_config())
	var seen_validator_ids: Dictionary[StringName, bool] = {}
	for validator: TextKitValidator in validators:
		if validator == null:
			errors.append("validator is null")
			continue
		var validator_id: StringName = validator.get_id()
		if String(validator_id).strip_edges().is_empty():
			errors.append("validator id is required")
		elif seen_validator_ids.has(validator_id):
			errors.append("duplicate validator id '%s'" % String(validator_id))
		else:
			seen_validator_ids[validator_id] = true
		errors.append_array(validator.validate_config())
	return errors


## Returns the library for [param token], or null.
##
## Exact segment bindings win over generic [code]-1[/code] bindings, then the
## kind-keyed [member libraries] map. [member TextKitLibraryBinding.priority]
## breaks ties within the same specificity.
func library_for(token: TextKitToken) -> TextKitLibrary:
	if token == null:
		return null
	var exact: TextKitLibraryBinding = null
	var generic: TextKitLibraryBinding = null
	for binding: TextKitLibraryBinding in library_bindings:
		if binding == null or not binding.matches(token):
			continue
		if binding.segment_index >= 0:
			if exact == null or binding.priority > exact.priority:
				exact = binding
		elif generic == null or binding.priority > generic.priority:
			generic = binding
	if exact != null:
		return exact.library
	if generic != null:
		return generic.library
	var direct: Variant = libraries.get(token.kind)
	if direct is TextKitLibrary:
		return direct
	return null
