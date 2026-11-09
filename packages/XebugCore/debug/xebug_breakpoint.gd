## Shared breakpoint record. Conditions, hit counts, and log messages are stored
## here even when the active backend (stock Godot) can only apply line breaks.
class_name XebugBreakpoint
extends RefCounted

## Stable id, assigned by [XebugBreakpointStore].
var id: int = 0
## Script source (res:// path or built-in source string).
var source: String = ""
## 1-based line number.
var line: int = 1
## Whether the breakpoint is active.
var enabled: bool = true
## Optional GDScript condition, evaluated by an advanced backend.
var condition: String = ""
## Break after this many hits (0 = every hit).
var hit_target: int = 0
## Session hit counter.
var hit_count: int = 0
## Optional logpoint message; non-empty means "log and continue".
var log_message: String = ""
## Optional group name.
var group: String = ""
## Whether the breakpoint is temporary (run-to-line).
var temporary: bool = false


## Returns a JSON-safe dictionary.
func to_dictionary() -> Dictionary:
	return {
		"id": id,
		"source": source,
		"line": line,
		"enabled": enabled,
		"condition": condition,
		"hit_target": hit_target,
		"log_message": log_message,
		"group": group,
		"temporary": temporary,
	}


## Restores a breakpoint from persisted data.
static func from_dictionary(p_data: Dictionary) -> XebugBreakpoint:
	var bp: XebugBreakpoint = XebugBreakpoint.new()
	bp.id = int(p_data.get("id", 0))
	bp.source = String(p_data.get("source", ""))
	bp.line = int(p_data.get("line", 1))
	bp.enabled = bool(p_data.get("enabled", true))
	bp.condition = String(p_data.get("condition", ""))
	bp.hit_target = int(p_data.get("hit_target", 0))
	bp.log_message = String(p_data.get("log_message", ""))
	bp.group = String(p_data.get("group", ""))
	bp.temporary = bool(p_data.get("temporary", false))
	return bp


## Returns true when the active backend can honor the enrichment fields.
func uses_engine_enrichment() -> bool:
	return not condition.is_empty() or hit_target > 0 or not log_message.is_empty()
