## Creates a TextKit field when available, otherwise a LineEdit fallback.
class_name XebugTextFieldFactory
extends RefCounted


## Creates a field facade from [param config].
##
## The config is plain data (tokenizer id, text, placeholder, field id) so the
## host never holds a static TextKit reference.
static func create(config: Dictionary) -> XebugTextField:
	if is_textkit_available():
		if String(config.get("tokenizer", "")) == "expression":
			var expression_control: Variant = _create_expression(config)
			if expression_control is Control:
				return XebugTextField.new(expression_control, true)
		var factory_path: String = _textkit_factory_path()
		if not factory_path.is_empty():
			var script: GDScript = load(factory_path) as GDScript
			if script != null:
				var factory: Object = script.new()
				if factory != null:
					var control: Variant = factory.call("create_field", config)
					if control is Control:
						return XebugTextField.new(control, true)
	var line: LineEdit = LineEdit.new()
	line.placeholder_text = String(config.get("placeholder_text", ""))
	if config.has("text"):
		line.text = String(config.get("text"))
	return XebugTextField.new(line, false)


## Creates an expression field through the optional Xebug TextKit bridge.
static func _create_expression(config: Dictionary) -> Variant:
	var console: Node = XebugConsole.peek_instance()
	if console != null and console.has_method("get_textkit_bridge"):
		var bridge: Variant = console.call("get_textkit_bridge")
		if bridge != null and bridge.has_method("create_field_from_config"):
			return bridge.call("create_field_from_config", config)
	var factory_path: String = _textkit_bridge_factory_path()
	if factory_path.is_empty():
		return null
	var script: GDScript = load(factory_path) as GDScript
	if script == null:
		return null
	var factory: Object = script.new()
	if factory == null:
		return null
	return factory.call("create_from_config", config)


## Returns true when TextKit classes are registered in this project.
static func is_textkit_available() -> bool:
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		if String(entry.get("class", "")) == "TextKitField":
			return true
	return false


## Finds the TextKit config factory next to the assembled addon or source package.
static func _textkit_factory_path() -> String:
	var instance: XebugTextFieldFactory = XebugTextFieldFactory.new()
	var script: Script = instance.get_script()
	if script == null or script.resource_path.is_empty():
		return ""
	var base: String = script.resource_path.get_base_dir()
	var candidates: Array[String] = [
		base.path_join("text_kit/ui/textkit_field_factory.gd"),
		base.get_base_dir().path_join("text_kit/ui/textkit_field_factory.gd"),
		base.get_base_dir().get_base_dir().path_join("TextKit/ui/textkit_field_factory.gd"),
	]
	for candidate: String in candidates:
		if ResourceLoader.exists(candidate):
			return candidate
	return ""


## Finds the Xebug bridge field factory next to the assembled addon.
static func _textkit_bridge_factory_path() -> String:
	var console: Node = XebugConsole.peek_instance()
	if console == null:
		return ""
	var script: Script = console.get_script()
	if script == null:
		return ""
	var base: String = script.resource_path.get_base_dir()
	var candidates: Array[String] = [
		base.path_join("bridges/xebug_textkit_field_factory.gd"),
		base.get_base_dir().path_join("bridges/xebug_textkit_field_factory.gd"),
	]
	for candidate: String in candidates:
		if ResourceLoader.exists(candidate):
			return candidate
	return ""
