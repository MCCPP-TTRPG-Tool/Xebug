## Presence and version probe for hosts that load TextKit dynamically.
##
## This class is intentionally tiny. Hosts that must avoid a hard reference
## should detect it through [code]ProjectSettings.get_global_class_list()[/code]
## or [code]ResourceLoader.exists()[/code] before calling it.
class_name TextKitPackage
extends RefCounted

## Capability id used by host registries.
const CAPABILITY: StringName = &"textkit"

## Returns true when the package script is loaded.
static func available() -> bool:
	return true

## Returns the package version.
static func version() -> String:
	return TextKitVersion.VERSION

## Returns true when the package provides [param feature].
static func has_feature(feature: StringName) -> bool:
	return TextKit.has_feature(feature)
