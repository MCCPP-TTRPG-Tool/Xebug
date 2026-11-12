## Grammar validator: segment count, kinds, prefixes, and slug rules.
##
## The validator works on the tokenizer's segment tokens. It reports missing
## segments, excess tokens, disallowed kinds, an optional required prefix, and
## slug character failures with an optional sanitizing [TextKitQuickfix].
class_name TextKitGrammarValidator
extends TextKitValidator

## Default slug pattern: lowercase letter, then letters/digits/underscore/hyphen.
const DEFAULT_SLUG_PATTERN: String = "^[a-z][a-z0-9_-]*$"

## Token kind to inspect; empty inspects every token.
var kind: StringName = &""
## Minimum segment count; 0 disables the check.
var min_segments: int = 0
## Maximum segment count; 0 disables the check.
var max_segments: int = 0
## Required first-segment prefix; empty disables the check.
var prefix: String = ""
## Segment index checked against [member prefix].
var prefix_segment_index: int = 0
## Token kinds allowed anywhere in the field; empty allows every kind.
var allowed_kinds: Array[StringName] = []
## Per-position allowed kinds keyed by segment index.
var position_kinds: Dictionary = {}
## Whether every segment must match [member slug_pattern].
var slug: bool = false
## Segment indices that must match [member slug_pattern].
var slug_segments: Array[int] = []
## Regular expression used for slug validation.
var slug_pattern: String = DEFAULT_SLUG_PATTERN
## Whether invalid slugs get a sanitizing quickfix.
var quickfix_slugs: bool = true
## Severity used for grammar failures.
var severity: int = TextKitDiagnostic.Severity.ERROR
## Whether empty segments are accepted instead of reported as missing.
var allow_empty_segments: bool = false
## Stable validator id.
var id: StringName = &"grammar"
## Validator sort order.
var order: int = 10


## Creates a grammar validator from an options dictionary.
func _init(p_options: Variant = null) -> void:
	if p_options is Dictionary:
		_apply_options(p_options)
	elif p_options is int:
		min_segments = int(p_options)
	elif p_options != null:
		prefix = str(p_options)


## Returns the stable validator id.
func get_id() -> StringName:
	return id


## Returns the validator sort order.
func get_order() -> int:
	return order


## Validates segment grammar for [param tokens].
func validate(
	tokens: Array[TextKitToken],
	context: TextKitValidationContext
) -> Array[TextKitDiagnostic]:
	var diagnostics: Array[TextKitDiagnostic] = []
	if tokens == null:
		return _failure(context, "grammar validator received null tokens")
	if context == null:
		return _failure(context, "grammar validator received a null context")
	var segments: Array[TextKitToken] = _segments(tokens)

	if min_segments > 0 and segments.size() < min_segments:
		var span: TextKitSpan = TextKitSpan.new(context.raw_text.length(), context.raw_text.length())
		diagnostics.append(
			_diagnostic(
				span,
				severity,
				TextKitDiagnosticCode.MISSING_SEGMENT,
				"Expected at least %d segments, found %d." % [min_segments, segments.size()]
			)
		)
	if max_segments > 0 and segments.size() > max_segments:
		for index: int in range(max_segments, segments.size()):
			diagnostics.append(
				_diagnostic(
					segments[index].span,
					severity,
					TextKitDiagnosticCode.TOO_MANY_TOKENS,
					"Expected at most %d segments, found %d." % [max_segments, segments.size()]
				)
			)

	for token: TextKitToken in segments:
		var value: String = _token_value(token)
		if value.is_empty() and not allow_empty_segments:
			diagnostics.append(
				_diagnostic(
					token.span,
					severity,
					TextKitDiagnosticCode.MISSING_SEGMENT,
					"Segment %d is empty." % token.segment_index
				)
			)
		if not allowed_kinds.is_empty() and not allowed_kinds.has(token.kind):
			diagnostics.append(
				_diagnostic(
					token.span,
					severity,
					TextKitDiagnosticCode.INVALID_KIND,
					"Token kind '%s' is not allowed here." % String(token.kind)
				)
			)
		var position_allowed: Array[StringName] = _allowed_kinds_at(token.segment_index)
		if not position_allowed.is_empty() and not position_allowed.has(token.kind):
			diagnostics.append(
				_diagnostic(
					token.span,
					severity,
					TextKitDiagnosticCode.INVALID_KIND,
					"Token kind '%s' is not allowed at segment %d." % [String(token.kind), token.segment_index]
				)
			)

	if not prefix.is_empty() and prefix_segment_index >= 0 and prefix_segment_index < segments.size():
		var expected_prefix: String = _normalize_prefix()
		var actual: String = _token_value(segments[prefix_segment_index])
		if actual != expected_prefix:
			var prefix_diagnostic: TextKitDiagnostic = _diagnostic(
				segments[prefix_segment_index].span,
				severity,
				TextKitDiagnosticCode.INVALID_PREFIX,
				"Segment %d must be '%s'." % [prefix_segment_index, expected_prefix]
			)
			if quickfix_slugs:
				prefix_diagnostic.quickfixes.append(
					_quickfix(
						segments[prefix_segment_index].span,
						expected_prefix,
						TextKitDiagnosticCode.INVALID_PREFIX,
						"Replace with '%s'" % expected_prefix
					)
				)
			diagnostics.append(prefix_diagnostic)

	for token: TextKitToken in segments:
		if not _slug_applies(token):
			continue
		var slug_value: String = _token_value(token)
		if slug_value.is_empty() or _matches_slug(slug_value):
			continue
		var slug_diagnostic: TextKitDiagnostic = _diagnostic(
			token.span,
			severity,
			TextKitDiagnosticCode.INVALID_SLUG,
			"'%s' is not a valid slug." % slug_value
		)
		var sanitized: String = _slugify(slug_value)
		if quickfix_slugs and not sanitized.is_empty() and sanitized != slug_value:
			slug_diagnostic.quickfixes.append(
				_quickfix(
					token.span,
					sanitized,
					TextKitDiagnosticCode.INVALID_SLUG,
					"Make slug '%s'" % sanitized
				)
			)
		diagnostics.append(slug_diagnostic)
	return diagnostics


## Returns configuration errors.
func validate_config() -> Array[String]:
	var errors: Array[String] = []
	if String(id).strip_edges().is_empty():
		errors.append("grammar validator id is required")
	if min_segments < 0:
		errors.append("min_segments must be >= 0")
	if max_segments < 0:
		errors.append("max_segments must be >= 0")
	if max_segments > 0 and max_segments < min_segments:
		errors.append("max_segments must be >= min_segments")
	if prefix_segment_index < 0:
		errors.append("prefix_segment_index must be >= 0")
	for index: int in slug_segments:
		if index < 0:
			errors.append("slug segment indices must be >= 0")
			break
	if slug_pattern.is_empty():
		errors.append("slug_pattern must not be empty")
	else:
		var regex: RegEx = RegEx.new()
		if regex.compile(slug_pattern) != OK:
			errors.append("slug_pattern is not a valid regular expression")
	return errors


## Returns the segment tokens this validator should inspect.
func _segments(tokens: Array[TextKitToken]) -> Array[TextKitToken]:
	var segments: Array[TextKitToken] = []
	for token: TextKitToken in tokens:
		if token == null:
			continue
		if not kind.is_empty() and token.kind != kind:
			continue
		segments.append(token)
	return segments


## Returns the allowed kinds at [param segment_index].
func _allowed_kinds_at(segment_index: int) -> Array[StringName]:
	var result: Array[StringName] = []
	var value: Variant = position_kinds.get(segment_index, null)
	if value == null:
		value = position_kinds.get(str(segment_index), null)
	if value == null:
		value = position_kinds.get(StringName(str(segment_index)), null)
	if value == null:
		return result
	if value is Array:
		var items: Array = value
		for item: Variant in items:
			result.append(StringName(str(item)))
	elif value is PackedStringArray:
		var packed: PackedStringArray = value
		for item: String in packed:
			result.append(StringName(item))
	else:
		result.append(StringName(str(value)))
	return result


## Returns true when [param token] is subject to slug validation.
func _slug_applies(token: TextKitToken) -> bool:
	if slug:
		return true
	return slug_segments.has(token.segment_index)


## Returns true when [param value] fully matches the slug pattern.
func _matches_slug(value: String) -> bool:
	var regex: RegEx = RegEx.new()
	if regex.compile(slug_pattern) != OK:
		return true
	var found: RegExMatch = regex.search(value)
	if found == null:
		return false
	return found.get_start() == 0 and found.get_end() == value.length()


## Returns a best-effort repair value for [param value].
func _slugify(value: String) -> String:
	var lowered: String = value.strip_edges().to_lower()
	var result: String = ""
	for index: int in range(lowered.length()):
		var character: String = lowered.substr(index, 1)
		if character == " " or character == "\t":
			result += "_"
			continue
		if character >= "a" and character <= "z":
			result += character
			continue
		if character >= "0" and character <= "9":
			result += character
			continue
		if character == "_" or character == "-":
			result += character
	if result.is_empty():
		return ""
	var first: String = result.substr(0, 1)
	if not (first >= "a" and first <= "z"):
		result = "x" + result
	return result


## Returns the prefix with surrounding whitespace and a trailing dot removed.
func _normalize_prefix() -> String:
	var normalized: String = prefix.strip_edges()
	if normalized.ends_with("."):
		normalized = normalized.substr(0, normalized.length() - 1)
	return normalized


## Copies recognized option keys from [param options].
func _apply_options(options: Dictionary) -> void:
	var configured_kind: Variant = _option(options, "kind", null)
	if configured_kind == null:
		configured_kind = _option(options, "segment_kind", null)
	if configured_kind == null:
		configured_kind = _option(options, "token_kind", null)
	if configured_kind != null:
		kind = StringName(str(configured_kind))
	var configured_min: Variant = _option(options, "min_segments", null)
	if configured_min != null:
		min_segments = int(configured_min)
	var configured_max: Variant = _option(options, "max_segments", null)
	if configured_max != null:
		max_segments = int(configured_max)
	var configured_prefix: Variant = _option(options, "prefix", null)
	if configured_prefix == null:
		configured_prefix = _option(options, "required_prefix", null)
	if configured_prefix != null:
		prefix = str(configured_prefix)
	var configured_prefix_index: Variant = _option(options, "prefix_segment_index", null)
	if configured_prefix_index != null:
		prefix_segment_index = int(configured_prefix_index)
	var configured_allowed: Variant = _option(options, "allowed_kinds", null)
	if configured_allowed is Array or configured_allowed is PackedStringArray:
		_read_names(configured_allowed, allowed_kinds)
	var configured_positions: Variant = _option(options, "position_kinds", null)
	if configured_positions == null:
		configured_positions = _option(options, "kinds_by_position", null)
	if configured_positions == null:
		configured_positions = _option(options, "allowed_kinds_by_position", null)
	if configured_positions is Dictionary:
		position_kinds = configured_positions
	var configured_slug: Variant = _option(options, "slug", null)
	if configured_slug != null:
		slug = bool(configured_slug)
	var configured_slug_all: Variant = _option(options, "slug_all", null)
	if configured_slug_all != null:
		slug = bool(configured_slug_all)
	var configured_slug_segments: Variant = _option(options, "slug_segments", null)
	if configured_slug_segments == null:
		configured_slug_segments = _option(options, "slug_indices", null)
	if configured_slug_segments == null:
		configured_slug_segments = _option(options, "slug_segment", null)
	if configured_slug_segments == null:
		configured_slug_segments = _option(options, "slug_index", null)
	if configured_slug_segments is int:
		slug_segments.clear()
		slug_segments.append(int(configured_slug_segments))
	elif configured_slug_segments is Array or configured_slug_segments is PackedInt32Array:
		_read_indices(configured_slug_segments, slug_segments)
	var configured_pattern: Variant = _option(options, "slug_pattern", null)
	if configured_pattern != null:
		slug_pattern = str(configured_pattern)
	var configured_quickfix: Variant = _option(options, "quickfix_slugs", null)
	if configured_quickfix != null:
		quickfix_slugs = bool(configured_quickfix)
	var configured_severity: Variant = _option(options, "severity", null)
	if configured_severity != null:
		severity = int(configured_severity)
	var configured_empty: Variant = _option(options, "allow_empty_segments", null)
	if configured_empty != null:
		allow_empty_segments = bool(configured_empty)
	var configured_id: Variant = _option(options, "id", null)
	if configured_id != null:
		id = StringName(str(configured_id))
	var configured_order: Variant = _option(options, "order", null)
	if configured_order != null:
		order = int(configured_order)


## Copies string-like items from [param source] into [param target].
func _read_names(source: Variant, target: Array[StringName]) -> void:
	target.clear()
	if source is Array:
		var items: Array = source
		for item: Variant in items:
			target.append(StringName(str(item)))
	elif source is PackedStringArray:
		var packed: PackedStringArray = source
		for item: String in packed:
			target.append(StringName(item))


## Copies integer items from [param source] into [param target].
func _read_indices(source: Variant, target: Array[int]) -> void:
	target.clear()
	if source is Array:
		var items: Array = source
		for item: Variant in items:
			target.append(int(item))
	elif source is PackedInt32Array:
		var packed: PackedInt32Array = source
		for item: int in packed:
			target.append(item)


## Reads an option by [String] or [StringName] key.
func _option(options: Dictionary, key: String, fallback: Variant) -> Variant:
	if options.has(key):
		return options[key]
	var name_key: StringName = StringName(key)
	if options.has(name_key):
		return options[name_key]
	return fallback
