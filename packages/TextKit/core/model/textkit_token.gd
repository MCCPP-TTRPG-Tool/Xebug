## One derived token within a tokenization.
##
## [member text] is the raw substring covered by [member span] so the tokenizer
## round-trip invariant holds for quoted CSV items. [member resolved] is the
## logical value (unquoted, trimmed) used by validation and suggestions.
class_name TextKitToken
extends RefCounted

## Raw range in the field text.
var span: TextKitSpan = TextKitSpan.new()
## Raw substring covered by [member span].
var text: String = ""
## One of the [TextKitTokenKind] constants or a host-defined kind.
var kind: StringName = TextKitTokenKind.WORD
## Position in a path/CSV grammar; -1 for kinds without segments.
var segment_index: int = -1
## Logical value used by validators and libraries.
var resolved: Variant = null
## Diagnostics attached to this token.
var diagnostics: Array[TextKitDiagnostic] = []
## Actions attached to this token.
var actions: Array[TextKitAction] = []


## Returns the raw substring for this token from [param source].
func raw_text(source: String) -> String:
	return span.slice(source)


## Returns true when this token covers no characters.
func is_empty() -> bool:
	return span.is_empty()
