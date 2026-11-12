## A diagnostic attached to a raw-text span.
class_name TextKitDiagnostic
extends RefCounted

## Severity levels, ordered from least to most serious.
enum Severity { HINT, INFO, WARNING, ERROR }

## Span this diagnostic describes.
var span: TextKitSpan = TextKitSpan.new()
## One of [enum Severity].
var severity: int = Severity.ERROR
## Stable diagnostic code (see [TextKitDiagnosticCode]).
var code: StringName = &""
## Translation key for the message.
var message_key: StringName = &""
## English fallback message.
var message: String = ""
## Arguments for the translated message.
var message_args: Array = []
## Quickfixes that can repair this diagnostic.
var quickfixes: Array[TextKitQuickfix] = []
