## Stable diagnostic codes used by TextKit validators and quickfixes.
##
## Message text is presentation data; these codes are the contract that hosts,
## tests, and quickfixes match against.
class_name TextKitDiagnosticCode
extends RefCounted

## A token value is not present in its resolved library.
const UNKNOWN_VALUE: StringName = &"unknown_value"
## A required path/CSV segment is missing or empty.
const MISSING_SEGMENT: StringName = &"missing_segment"
## A slug segment contains characters outside the configured slug rules.
const INVALID_SLUG: StringName = &"invalid_slug"
## A JSON value could not be parsed.
const INVALID_JSON: StringName = &"invalid_json"
## The field contains more tokens than its descriptor allows.
const TOO_MANY_TOKENS: StringName = &"too_many_tokens"
## A validator failed internally and could not produce a normal result.
const VALIDATOR_FAILED: StringName = &"validator_failed"
## A validator result was truncated at the field diagnostic cap.
const DIAGNOSTICS_CAPPED: StringName = &"diagnostics_capped"
## A required segment prefix did not match.
const INVALID_PREFIX: StringName = &"invalid_prefix"
## A token kind is not allowed at its position.
const INVALID_KIND: StringName = &"invalid_kind"
