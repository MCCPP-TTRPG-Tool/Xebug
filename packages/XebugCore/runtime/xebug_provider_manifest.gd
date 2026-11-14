## Resource describing an optional Xebug provider discovered from an addon.
##
## Place a `xebug_provider.tres` at an addon root. [XebugConsole] scans
## `res://addons/*/xebug_provider.tres`, instantiates [member provider_script],
## and calls `is_available()` / `register(console)` on it.
class_name XebugProviderManifest
extends Resource

## Stable provider id (e.g. &"mygame").
@export var provider_id: StringName = &""
## Script implementing `is_available() -> bool` and `register(console) -> void`.
@export var provider_script: GDScript = null
## Lower values register first.
@export var priority: int = 100
## Capability ids advertised by this provider.
@export var capabilities: PackedStringArray = PackedStringArray()
