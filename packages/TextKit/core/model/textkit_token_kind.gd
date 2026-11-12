## Stable identifiers for token kinds.
##
## Token kinds are plain [StringName] values so host descriptors and custom
## tokenizers can introduce their own kinds without changing this class.
class_name TextKitTokenKind
extends RefCounted

const PATH_SEGMENT: StringName = &"path_segment"
const LIST_ITEM: StringName = &"list_item"
const WORD: StringName = &"word"
const EXPRESSION: StringName = &"expression"
const JSON_KEY: StringName = &"json_key"
const JSON_VALUE: StringName = &"json_value"
