## Pure debug surface for TextKit fields.
##
## This class has no Xebug dependency. Host consoles (including the optional
## Xebug bridge) call these methods and forward the standard result dictionaries.
class_name TextKitDebugAPI
extends RefCounted

var _registry: TextKitFieldRegistry = null
var _history: TextKitHistoryStore = null


func _init(
	registry: TextKitFieldRegistry,
	history: TextKitHistoryStore = null
) -> void:
	_registry = registry
	_history = history


## Lists registered fields and their token/diagnostic counts.
func fields() -> Dictionary:
	var result: Array[Dictionary] = []
	for field_id: StringName in _registry.list_ids():
		var field: Object = _field(field_id)
		if field == null:
			continue
		var payload: Variant = _payload(field)
		var token_count: int = 0
		var diagnostic_count: int = 0
		if payload is Dictionary:
			var data: Dictionary = payload
			var tokens: Variant = data.get("tokens", [])
			var diagnostics: Variant = data.get("diagnostics", [])
			if tokens is Array:
				token_count = (tokens as Array).size()
			if diagnostics is Array:
				diagnostic_count = (diagnostics as Array).size()
		result.append({
			"id": String(field_id),
			"tokens": token_count,
			"diagnostics": diagnostic_count,
		})
	return _ok("textkit.fields", result)


## Returns the full debug payload for [param field_id].
func tokens(field_id: StringName) -> Dictionary:
	var field: Object = _field(field_id)
	if field == null:
		return _error("textkit.tokens", "unknown field: %s" % String(field_id))
	var payload: Variant = _payload(field)
	if not (payload is Dictionary):
		return _error("textkit.tokens", "field has no debug payload")
	return _ok("textkit.tokens", payload)


## Returns diagnostics for [param field_id].
func diagnostics(field_id: StringName) -> Dictionary:
	var field: Object = _field(field_id)
	if field == null:
		return _error("textkit.diagnostics", "unknown field: %s" % String(field_id))
	var payload: Variant = _payload(field)
	if not (payload is Dictionary):
		return _error("textkit.diagnostics", "field has no debug payload")
	var data: Dictionary = payload
	return _ok("textkit.diagnostics", data.get("diagnostics", []))


## Runs a library prefix query.
func suggest(library_id: StringName, prefix: String, limit: int = 20) -> Dictionary:
	for field_id: StringName in _registry.list_ids():
		var field: Object = _field(field_id)
		if field == null or not field.has_method("get_descriptor"):
			continue
		var descriptor: TextKitDescriptor = field.call("get_descriptor")
		if descriptor == null:
			continue
		var library_value: Variant = descriptor.libraries.get(library_id)
		if not (library_value is TextKitLibrary):
			continue
		var library: TextKitLibrary = library_value
		var entries: Array[TextKitEntry] = library.suggest(prefix, limit)
		return _ok("textkit.suggest", _entries_to_array(entries))
	return _error("textkit.suggest", "unknown library: %s" % String(library_id))


## Returns links for [param field_id].
func links(field_id: StringName) -> Dictionary:
	var field: Object = _field(field_id)
	if field == null:
		return _error("textkit.links", "unknown field: %s" % String(field_id))
	if not field.has_method("get_links"):
		return _error("textkit.links", "field has no links")
	var links_value: Variant = field.call("get_links")
	var result: Array[Dictionary] = []
	if links_value is Array:
		var links: Array = links_value
		for link: Variant in links:
			if link is TextKitLink:
				result.append((link as TextKitLink).to_dictionary())
	return _ok("textkit.links", result)


## Returns statistics for [param field_id].
func stats(field_id: StringName) -> Dictionary:
	var field: Object = _field(field_id)
	if field == null:
		return _error("textkit.stats", "unknown field: %s" % String(field_id))
	if not field.has_method("get_stats"):
		return _error("textkit.stats", "field has no stats")
	var stats_value: Variant = field.call("get_stats")
	if not (stats_value is TextKitStats):
		return _error("textkit.stats", "field returned invalid stats")
	return _ok("textkit.stats", (stats_value as TextKitStats).to_dictionary())


## Compares two registered fields.
func compare(field_id_a: StringName, field_id_b: StringName) -> Dictionary:
	var field_a: Object = _field(field_id_a)
	var field_b: Object = _field(field_id_b)
	if field_a == null or field_b == null:
		return _error("textkit.compare", "unknown field")
	if not field_a.has_method("get_descriptor") or not field_a.has_method("get_value"):
		return _error("textkit.compare", "field has no descriptor/value")
	var descriptor: TextKitDescriptor = field_a.call("get_descriptor")
	if descriptor == null or descriptor.tokenizer == null:
		return _error("textkit.compare", "field has no tokenizer")
	var left: String = String(field_a.call("get_value"))
	var right: String = String(field_b.call("get_value"))
	return _ok("textkit.compare", TextKitCompare.compare(left, right, descriptor.tokenizer))


## Returns history values, redacted unless [param reveal] is true.
func history(history_key: StringName, reveal: bool = false) -> Dictionary:
	if _history == null:
		return _error("textkit.history", "no history store")
	var values: Array[String] = _history.recent(history_key, 64)
	if reveal:
		return _ok("textkit.history", {"values": values, "redacted": false})
	var masked: Array[String] = []
	for _value: String in values:
		masked.append("***")
	return _ok("textkit.history", {
		"values": masked,
		"redacted": true,
		"count": values.size(),
	})


## Runs validation for [param field_id] and returns diagnostics.
func validate(field_id: StringName) -> Dictionary:
	var field: Object = _field(field_id)
	if field == null:
		return _error("textkit.validate", "unknown field: %s" % String(field_id))
	if not field.has_method("validate"):
		return _error("textkit.validate", "field has no validator")
	var diagnostics_value: Variant = field.call("validate")
	var result: Array[Dictionary] = []
	if diagnostics_value is Array:
		var diagnostics: Array = diagnostics_value
		for diagnostic: Variant in diagnostics:
			if diagnostic is TextKitDiagnostic:
				result.append(_diagnostic_to_dict(diagnostic as TextKitDiagnostic))
	return _ok("textkit.validate", result)


func _field(field_id: StringName) -> Object:
	if _registry == null:
		return null
	return _registry.get_field(field_id)


func _payload(field: Object) -> Variant:
	if field == null or not field.has_method("get_debug_payload"):
		return null
	return field.call("get_debug_payload")


func _entries_to_array(entries: Array[TextKitEntry]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: TextKitEntry in entries:
		result.append({
			"value": entry.value,
			"label": entry.label,
			"description": entry.description,
			"category": String(entry.category),
			"icon_key": String(entry.icon_key),
			"metadata": entry.metadata,
		})
	return result


func _diagnostic_to_dict(diagnostic: TextKitDiagnostic) -> Dictionary:
	var quickfixes: Array[Dictionary] = []
	for quickfix: TextKitQuickfix in diagnostic.quickfixes:
		quickfixes.append({
			"label": quickfix.label,
			"replacement": quickfix.replacement,
			"start": quickfix.span.start,
			"end": quickfix.span.end,
			"code": String(quickfix.diagnostic_code),
		})
	return {
		"code": String(diagnostic.code),
		"severity": diagnostic.severity,
		"message": diagnostic.message,
		"start": diagnostic.span.start,
		"end": diagnostic.span.end,
		"quickfixes": quickfixes,
	}


func _ok(command: String, result: Variant, message: String = "") -> Dictionary:
	return {
		"ok": true,
		"command": command,
		"message": message,
		"result": result,
	}


func _error(command: String, message: String) -> Dictionary:
	return {
		"ok": false,
		"command": command,
		"message": message,
	}
