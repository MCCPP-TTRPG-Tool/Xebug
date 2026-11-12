extends Node

## Minimal headless harness for the materialized native Xebug addon.
##
## Run tools/materialize_addons.sh first, then:
##   godot --headless --path <xebug repo> --quit-after 2
##
## The DreamEngine adapter is exercised by the Foundry linked-mode proof instead,
## because this harness intentionally has no dream_engine/autoloadmanager closure.


func _ready() -> void:
	await get_tree().process_frame
	var console: Node = XebugConsole.instance()
	if console == null:
		push_error("Xebug harness: XebugConsole unavailable")
		get_tree().quit(1)
		return
	var commands: Array = console.get_registered_commands()
	print("XEBUG_HARNESS commands=%d" % commands.size())
	get_tree().quit(0)