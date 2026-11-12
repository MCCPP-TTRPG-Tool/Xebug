## Read-only token/diagnostic statistics for one field.
class_name TextKitStats
extends RefCounted

## Number of non-empty tokens.
var token_count: int = 0
## Number of distinct token values.
var unique_count: int = 0
## Number of repeated token values.
var duplicate_count: int = 0
## Tokens found in their resolved library.
var known_count: int = 0
## Tokens absent from their resolved library.
var unknown_count: int = 0
## Tokens that had a resolved library.
var total_with_library: int = 0
## ERROR diagnostic count.
var error_count: int = 0
## WARNING diagnostic count.
var warning_count: int = 0
## INFO diagnostic count.
var info_count: int = 0
## HINT diagnostic count.
var hint_count: int = 0
## Token counts by kind.
var by_kind: Dictionary[StringName, int] = {}
## Token counts by library id.
var by_library: Dictionary[StringName, int] = {}


## Returns known/total coverage, or 0 when no token had a library.
func coverage() -> float:
	if total_with_library == 0:
		return 0.0
	return float(known_count) / float(total_with_library)


## Computes statistics for one tokenization and diagnostic set.
static func compute(
	tokenization: TextKitTokenization,
	diagnostics: Array[TextKitDiagnostic],
	descriptor: TextKitDescriptor
) -> TextKitStats:
	var stats: TextKitStats = TextKitStats.new()
	var seen: Dictionary[String, bool] = {}
	if tokenization != null:
		for token: TextKitToken in tokenization.tokens:
			var value: String = token.text
			if token.resolved != null:
				value = String(token.resolved)
			if value.is_empty():
				continue
			stats.token_count += 1
			if seen.has(value):
				stats.duplicate_count += 1
			else:
				seen[value] = true
				stats.unique_count += 1
			stats.by_kind[token.kind] = int(stats.by_kind.get(token.kind, 0)) + 1
			if descriptor != null:
				var library: TextKitLibrary = descriptor.library_for(token)
				if library != null:
					stats.total_with_library += 1
					var library_id: StringName = library.id
					if String(library_id).is_empty():
						library_id = &"unnamed"
					stats.by_library[library_id] = int(stats.by_library.get(library_id, 0)) + 1
					if library.has(value):
						stats.known_count += 1
					else:
						stats.unknown_count += 1
	for diagnostic: TextKitDiagnostic in diagnostics:
		if diagnostic == null:
			continue
		match diagnostic.severity:
			TextKitDiagnostic.Severity.ERROR:
				stats.error_count += 1
			TextKitDiagnostic.Severity.WARNING:
				stats.warning_count += 1
			TextKitDiagnostic.Severity.INFO:
				stats.info_count += 1
			TextKitDiagnostic.Severity.HINT:
				stats.hint_count += 1
	return stats


## Returns a JSON-safe dictionary representation.
func to_dictionary() -> Dictionary:
	var kinds: Dictionary = {}
	for key: StringName in by_kind:
		kinds[String(key)] = by_kind[key]
	var libraries: Dictionary = {}
	for key: StringName in by_library:
		libraries[String(key)] = by_library[key]
	return {
		"tokens": token_count,
		"unique": unique_count,
		"duplicates": duplicate_count,
		"known": known_count,
		"unknown": unknown_count,
		"total_with_library": total_with_library,
		"coverage": coverage(),
		"errors": error_count,
		"warnings": warning_count,
		"info": info_count,
		"hints": hint_count,
		"by_kind": kinds,
		"by_library": libraries,
	}
