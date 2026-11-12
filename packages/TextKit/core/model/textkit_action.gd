## A host-registered action for a token kind.
class_name TextKitAction
extends RefCounted

const KIND_SUBSTITUTE: StringName = &"substitute"
const KIND_INSERT: StringName = &"insert"
const KIND_REMOVE: StringName = &"remove"
const KIND_INSPECT: StringName = &"inspect"
const KIND_LINK: StringName = &"link"
const KIND_COMPARE: StringName = &"compare"
const KIND_STATS: StringName = &"stats"
const KIND_CUSTOM: StringName = &"custom"

## Stable action id.
var id: StringName = &""
## Translation key for the label.
var label_key: StringName = &""
## English fallback label.
var label: String = ""
## Token kind this action applies to; empty means any kind.
var token_kind: StringName = &""
## One of the KIND_* constants.
var kind: StringName = KIND_SUBSTITUTE
## Optional callback: callback(context) -> bool. True means handled.
var callback: Callable = Callable()
## Optional enable predicate: enabled_when(context) -> bool.
var enabled_when: Callable = Callable()
## Sort order within the action menu.
var order: int = 0
