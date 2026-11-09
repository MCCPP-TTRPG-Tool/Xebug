## Shared watch definition. A watch can be an expression, a property watchpoint,
## or a logpoint; the debugger module evaluates all three the same way.
class_name XebugWatch
extends RefCounted

## Stable id, assigned by [XebugWatchStore].
var id: int = 0
## One of: "expression", "property", "logpoint".
var kind: String = "expression"
## Expression text for expression/logpoint watches.
var expression: String = ""
## Optional human label.
var label: String = ""
## Node path used as the expression base, or the property owner.
var base_path: String = ""
## Property name for property watches.
var property: String = ""
## Optional predicate. The watch reports only when this evaluates truthy.
var condition: String = ""
## Optional message prefix for logpoint/property hits.
var log_message: String = ""
## Whether the watch is evaluated.
var enabled: bool = true
## Number of reported hits this session.
var hits: int = 0
## Last successful preview, used for change detection.
var last_preview: String = ""
## Last error text, if any.
var last_error: String = ""
## Unix time (seconds) of the last hit.
var last_ts: int = 0


## Returns a JSON-safe dictionary.
func to_dictionary() -> Dictionary:
	return {
		"id": id,
		"kind": kind,
		"expression": expression,
		"label": label,
		"base_path": base_path,
		"property": property,
		"condition": condition,
		"log_message": log_message,
		"enabled": enabled,
	}


## Restores a watch from persisted data.
static func from_dictionary(p_data: Dictionary) -> XebugWatch:
	var watch: XebugWatch = XebugWatch.new()
	watch.id = int(p_data.get("id", 0))
	watch.kind = String(p_data.get("kind", "expression"))
	watch.expression = String(p_data.get("expression", ""))
	watch.label = String(p_data.get("label", ""))
	watch.base_path = String(p_data.get("base_path", ""))
	watch.property = String(p_data.get("property", ""))
	watch.condition = String(p_data.get("condition", ""))
	watch.log_message = String(p_data.get("log_message", ""))
	watch.enabled = bool(p_data.get("enabled", true))
	return watch
