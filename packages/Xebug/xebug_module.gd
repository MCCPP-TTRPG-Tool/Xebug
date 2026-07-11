## Base class for Xebug companion modules.
##
## Extend this class to create a module that auto-registers with XebugConsole.
## Place the module script in [code]res://addons/xebug_command_console/modules/[/code]
## and it will be auto-discovered at console initialization.  No manual wiring required.
##
## [b]Subclass contract:[/b]
## - Override [method _register_commands] and call [method register_command] for each command.
## - Override [method _build_ui] to create overlay panels or widgets.
## - Override [method _on_module_enabled] / [method _on_module_disabled] for lifecycle hooks.
## - If overriding [method _ready], you [b]must[/b] call [code]super._ready()[/code].
## - Set [member module_name] and metadata in [method _init] before [method _ready] runs.
class_name XebugModule
extends Node

## Human-readable module name displayed in listings.
@export var module_name: String = ""
## Module version string (e.g. "1.0.0").
@export var module_version: String = "0.1.0"
## Module author identifier.
@export var module_author: String = ""
## Brief description of what the module provides.
@export_multiline var module_description: String = ""

## Provider label used when registering commands with XebugConsole.
## Defaults to [member module_name] if left empty.
var module_provider: String = ""
## Whether the module is currently active and commands are registered.
var _module_enabled: bool = false
## Command names registered by this module through [method register_command].
var _registered_commands: PackedStringArray = PackedStringArray()


## Override to register commands via [method register_command].
func _register_commands() -> void:
	pass


## Override to build overlay UI (CanvasLayer, PanelContainer, etc.).
## Called once during initialization.
func _build_ui() -> void:
	pass


## Called after commands are registered and UI is built.
## Override to start timers, connect signals, etc.
func _on_module_enabled() -> void:
	pass


## Called before commands are unregistered during teardown.
## Override to stop timers, disconnect signals, clean up resources.
func _on_module_disabled() -> void:
	pass


func _ready() -> void:
	if module_provider.is_empty():
		module_provider = module_name
	_register_commands()
	_build_ui()
	_on_module_enabled()
	_module_enabled = true
	_notify_console_registered()


func _exit_tree() -> void:
	_module_enabled = false
	_on_module_disabled()
	_unregister_all_commands()
	_notify_console_unregistered()


## Convenience wrapper around [method XebugConsole.register_command].
## Uses this module's [member module_provider] automatically for lifecycle tracking.
## [return] True if the command was registered successfully.
func register_command(command_name: String, handler: Callable, help_text: String = "", usage_text: String = "") -> bool:
	var console: XebugConsole = XebugConsole.peek_instance()
	if console == null:
		console = XebugConsole.instance()
	if console == null:
		return false
	var ok: bool = console.register_command(command_name, handler, help_text, usage_text, module_provider)
	if ok:
		_registered_commands.append(command_name)
	return ok


## Unregisters all commands this module registered with XebugConsole.
func _unregister_all_commands() -> void:
	var console: XebugConsole = XebugConsole.peek_instance()
	if console == null:
		return
	for cmd: String in _registered_commands:
		console.unregister_command(cmd)
	_registered_commands.clear()


## Returns the command names registered by this module.
func get_module_commands() -> PackedStringArray:
	return _registered_commands


## Returns [code]true[/code] if the module is currently enabled.
func is_enabled() -> bool:
	return _module_enabled


## Returns structured module metadata for introspection and listing.
func get_module_info() -> Dictionary:
	return {
		"name": module_name,
		"version": module_version,
		"author": module_author,
		"description": module_description,
		"provider": module_provider,
		"enabled": _module_enabled,
		"command_count": _registered_commands.size(),
		"commands": _registered_commands,
	}


func _notify_console_registered() -> void:
	var console: XebugConsole = XebugConsole.peek_instance()
	if console != null:
		console.register_module(self)


func _notify_console_unregistered() -> void:
	var console: XebugConsole = XebugConsole.peek_instance()
	if console != null:
		console.unregister_module(module_name)
