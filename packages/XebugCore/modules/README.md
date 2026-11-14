# Xebug Modules

Drop a `.gd` file in this directory that extends `XebugModule` and it will be auto-discovered when XebugConsole initializes - no manual wiring required.

## Creating a Module

```gdscript
class_name MyTool
extends XebugModule

func _init() -> void:
	module_name = "MyTool"
	module_version = "1.0.0"
	module_author = "YourName"
	module_description = "What my tool does."

func _register_commands() -> void:
	register_command("mytool.ping", Callable(self, "_cmd_ping"),
		"Responds with pong.", "mytool.ping")

func _cmd_ping(_args: PackedStringArray) -> Dictionary:
	return {"ok": true, "command": "mytool.ping", "message": "pong"}
```

## Required Overrides

| Method | Purpose |
|--------|---------|
| `_init()` | Set `module_name`, `module_version`, `module_author`, `module_description` |
| `_register_commands()` | Call `register_command()` for each console command |
| `_cmd_*()` | Command handler methods (passed as `Callable` in `register_command`) |

## Optional Overrides

| Method | When to use |
|--------|-------------|
| `_build_ui()` | Create CanvasLayer-based overlays or widgets |
| `_on_module_enabled()` | Start timers, connect signals after registration |
| `_on_module_disabled()` | Stop timers, disconnect signals, clean up |
