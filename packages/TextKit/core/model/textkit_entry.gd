## A suggestion entry sourced from a [TextKitLibrary].
##
## Entries are plain data: [member value] is substituted into the field, while
## the remaining fields drive presentation and host metadata.
class_name TextKitEntry
extends RefCounted

## Machine value substituted into the field.
var value: String = ""
## Human label; falls back to [member value] when empty.
var label: String = ""
## Optional description/tooltip.
var description: String = ""
## Optional grouping category.
var category: StringName = &""
## Optional icon key resolved by the host UI.
var icon_key: StringName = &""
## Host metadata.
var metadata: Dictionary[StringName, Variant] = {}


## Creates an entry. All arguments are optional.
func _init(
	p_value: String = "",
	p_label: String = "",
	p_description: String = "",
	p_category: StringName = &"",
	p_icon_key: StringName = &""
) -> void:
	value = p_value
	label = p_label
	description = p_description
	category = p_category
	icon_key = p_icon_key


## Returns the label to display, falling back to the value.
func display_label() -> String:
	if not label.is_empty():
		return label
	return value


## Returns an independent copy of this entry.
func duplicate_entry() -> TextKitEntry:
	var copy: TextKitEntry = TextKitEntry.new(value, label, description, category, icon_key)
	for key: StringName in metadata:
		copy.metadata[key] = metadata[key]
	return copy
