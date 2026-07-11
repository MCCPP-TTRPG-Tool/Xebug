# Xebug Command Authoring Guide

This guide defines how to write and add commands to the Xebug runtime singleton, `XebugConsole`.

Primary implementation file:
- `xebug_console.gd`

Naming note:
- Script class_name: `XebugConsole`

## 1) Command function contract

A command handler should accept one argument:

```gdscript
func _cmd_name(args: PackedStringArray) -> Dictionary:
    return {
        "ok": true,
        "command": "my.command",
        "message": "Done"
    }
```

### Expected behavior

- Input: `PackedStringArray` tokens after the command name
- Output: `Dictionary` with at least:
  - `ok: bool`
  - `command: String`
  - `message: String`
- Optional: `state`, `metadata`, `result`, or other structured payloads
- If `command` key is missing, the console auto-fills it with the command name
- If `message` key is missing, the console defaults to `"OK"`
- If a handler returns non-Dictionary data, the console wraps it into a successful result with the original value stored under `result`

## 2) Registering commands

Register commands through the console API:

```gdscript
var console: XebugConsole = XebugConsole.instance()
if console:
    console.register_command(
        "my.echo",
        Callable(self, "_cmd_echo"),
        "Echoes args back as a string.",
        "my.echo <text>",
        "MyProvider"
    )
```

### API

- `register_command(command_name, handler, help_text, usage_text, provider_name)`
- `unregister_command(command_name)`
- `has_command(command_name)`
- `execute_command(command_line)`
- `get_registered_commands()`
- `get_command_metadata(command_name)`

## 2.1 Registration lifecycle

Recommended timing:
- Register commands in provider `_ready()` (or explicit init function called from `_ready()`).
- Unregister commands in provider `_exit_tree()` when appropriate.

Example:

```gdscript
func _ready() -> void:
    _register_provider_commands()

func _exit_tree() -> void:
    var console: XebugConsole = XebugConsole.instance()
    if console != null:
        console.unregister_command("sample.ping")
```

For long-lived singleton providers, explicit unregister is optional but still recommended for hot-reload/editor safety.

## 3) Naming rules and best practices

- Use lowercase command names.
- Prefer namespaced commands:
    - `sample.ping`
    - `perf.snapshot`
    - `mytool.scan`
- Keep command names stable; avoid breaking renames.
- If renaming is required, keep temporary aliases.

## 4) Parsing conventions

`execute_command("sample.ping now")` is parsed as:
- command: `sample.ping`
- args: `["now"]`

Keep argument parsing inside each command function. Return usage errors in the standard result shape.

## 5) Error handling conventions

Return structured errors:

```gdscript
return {
    "ok": false,
    "command": "my.echo",
    "message": "Usage: my.echo <text>"
}
```

Avoid throwing hard runtime errors for command misuse.

## 6) Provider integration pattern

When a subsystem owns command logic, register commands from that provider instead of hardcoding them into the console core.

This keeps command ownership where the feature lives while exposing a shared console surface.

## 6.1 Direct commands vs bridge commands

Use direct registration when:
- The provider itself should parse and execute command args directly.

Use bridge commands when:
- The provider already has its own command dispatcher.
- You want a namespaced external console surface while reusing existing logic.

Bridge pattern keeps one source of truth for command behavior.

## 7) Minimal provider template

```gdscript
extends Node

func register_provider_commands() -> void:
    var console: XebugConsole = XebugConsole.instance()
    if console != null:
        console.register_command(
            "sample.ping",
            Callable(self, "_cmd_ping"),
            "Returns pong.",
            "sample.ping",
            "SampleProvider"
        )

func _cmd_ping(args: PackedStringArray) -> Dictionary:
    return {
        "ok": true,
        "command": "sample.ping",
        "message": "pong"
    }
```

## 8) Validation checklist for new commands

- Command appears in `commands`
- `help <command>` returns usage and provider
- Invalid args return `ok=false` with usage message
- Handler does not crash if dependent systems are unavailable
- Result payload is deterministic and structured
- `inspect <command>` shows correct provider/help/usage metadata

## 9) Recommended authoring conventions

- Keep handlers side-effect-light and deterministic.
- Normalize command names to lowercase.
- Use concise error messages with explicit usage.
- Include provider namespace for domain commands (`sample.*`, `perf.*`, `tool.*`).
- Prefer stable command names; add aliases before removing old names.
