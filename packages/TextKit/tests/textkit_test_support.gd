## Shared assertions for the TextKit M0 suites.
extends RefCounted


static func ok(message: String = "OK") -> Dictionary:
	return {"ok": true, "message": message}


static func fail(message: String) -> Dictionary:
	return {"ok": false, "message": message}


## Returns true when tokens and gaps cover every character exactly once.
static func round_trip_ok(tokenization: TextKitTokenization) -> bool:
	var text: String = tokenization.text
	var parts: PackedStringArray = PackedStringArray()
	parts.resize(text.length())
	for index: int in range(text.length()):
		parts[index] = ""
	for token: TextKitToken in tokenization.tokens:
		if not _mark(parts, token.span, text):
			return false
	for gap: TextKitSpan in tokenization.gaps:
		if not _mark(parts, gap, text):
			return false
	return "".join(parts) == text


static func span_ok(token: TextKitToken, start: int, end: int) -> bool:
	return token.span.start == start and token.span.end == end


static func raw_ok(token: TextKitToken, text: String) -> bool:
	return token.span.slice(text) == token.text


static func resolved_ok(token: TextKitToken, expected: String) -> bool:
	return str(token.resolved) == expected


static func _mark(parts: PackedStringArray, span: TextKitSpan, text: String) -> bool:
	if span.start < 0 or span.end < span.start or span.end > text.length():
		return false
	for index: int in range(span.start, span.end):
		if not parts[index].is_empty():
			return false
		parts[index] = text.substr(index, 1)
	return true
