## Small adapter that builds a TextKit library from Xebug-side values.
class_name XebugTextKitLibrarySource
extends RefCounted


## Builds a static array library from [param values].
static func from_values(
	values: Array[String],
	id: StringName = &"xebug"
) -> TextKitArrayLibrary:
	var library: TextKitArrayLibrary = TextKitArrayLibrary.new()
	library.id = id
	for value: String in values:
		var entry: TextKitEntry = TextKitEntry.new()
		entry.value = value
		library.entries.append(entry)
	return library
