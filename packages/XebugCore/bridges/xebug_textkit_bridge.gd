## Optional Xebug bridge for TextKit.
##
## Loaded dynamically by XebugConsole only when TextKit is present. The bridge
## owns a field registry and history store and adds a XebugTextKitModule.
class_name XebugTextKitBridge
extends RefCounted

var _module: XebugTextKitModule = null
var _registry: TextKitFieldRegistry = null
var _history: TextKitHistoryStore = null


## Registers the TextKit module with [param host].
func register(host: Node) -> bool:
	if host == null or _module != null:
		return false
	_registry = TextKitFieldRegistry.new()
	_history = TextKitHistoryStore.new()
	_module = XebugTextKitModule.new()
	_module.registry = _registry
	_module.history = _history
	host.add_child(_module)
	return true


## Unregisters the module from the host.
func unregister() -> void:
	if _module != null and is_instance_valid(_module):
		_module.queue_free()
	_module = null


## Returns the bridge-owned field registry.
func get_registry() -> TextKitFieldRegistry:
	return _registry


## Creates and registers a smart field for [param field_id].
##
## Returns a [TextKitLineField] when TextKit is available. Callers in always-
## loaded Xebug UI should still create a [LineEdit] fallback when this returns
## null, which keeps the no-TextKit build working.
func create_field(
	field_id: StringName,
	placeholder: String,
	expression: bool,
	context: Object = null
) -> Object:
	var field: TextKitLineField = XebugTextKitFieldFactory.create_field(
		field_id, placeholder, expression, context
	)
	if field == null:
		return null
	if _registry == null:
		_registry = TextKitFieldRegistry.new()
	_registry.register(field, field_id)
	return field


## Creates and registers a field from a plain-data host config.
func create_field_from_config(config: Dictionary) -> Object:
	var field: Object = XebugTextKitFieldFactory.create_from_config(config)
	if field == null:
		return null
	if _registry == null:
		_registry = TextKitFieldRegistry.new()
	var field_id: StringName = StringName(str(config.get("field_id", "")))
	if not String(field_id).is_empty():
		_registry.register(field, field_id)
	return field


## Creates and registers an expression field.
func create_expression_field(
	field_id: StringName,
	placeholder: String,
	context: Object = null
) -> Object:
	return create_field(field_id, placeholder, true, context)


## Creates and registers a free-text log field.
func create_log_field(field_id: StringName, placeholder: String) -> Object:
	return create_field(field_id, placeholder, false, null)


## Refreshes symbols and validates [param field].
##
## Returns diagnostic dictionaries so always-loaded UI can report results
## without importing TextKit types. TextKit fields also receive the diagnostics
## through their own overlay.
func validate_field(field: Object, context: Object = null) -> Array[Dictionary]:
	if field == null or not field.has_method("validate"):
		return []
	XebugTextKitFieldFactory.refresh_symbols(field, context)
	var diagnostics_variant: Variant = field.call("validate")
	if not diagnostics_variant is Array:
		return []
	var diagnostics: Array = diagnostics_variant
	return XebugTextKitFieldFactory.diagnostics_to_dictionaries(diagnostics)


## Tokenizes [param text] with the host expression tokenizer.
func tokenize_expression(text: String) -> Array[Dictionary]:
	return XebugTextKitFieldFactory.tokenize_expression(text)


## Validates [param text] with optional [param symbols].
func validate_expression(text: String, symbols: Array[String]) -> Array[Dictionary]:
	return XebugTextKitFieldFactory.validate_expression(text, symbols)


## Collects known root identifiers from the Xebug debug context.
func collect_symbols(context: Object) -> Array[String]:
	return XebugTextKitFieldFactory.collect_symbols(context)


## Returns the bridge-owned history store.
func get_history() -> TextKitHistoryStore:
	return _history


## Returns the module, or null when not registered.
func get_module() -> XebugTextKitModule:
	return _module


## Returns true when the module is registered.
func is_registered() -> bool:
	return _module != null and is_instance_valid(_module)
