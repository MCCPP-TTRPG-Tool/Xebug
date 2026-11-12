## Default Xebug-side link resolver for TextKit tokens.
class_name XebugTextKitLinkResolver
extends RefCounted


## Resolves a token to a registry link named by the token's value.
static func resolve(token: TextKitToken, _descriptor: TextKitDescriptor) -> TextKitLink:
	if token == null:
		return null
	var target: String = token.text
	if token.resolved != null:
		target = String(token.resolved)
	if target.is_empty():
		return null
	var link: TextKitLink = TextKitLink.new()
	link.kind = TextKitLink.KIND_REGISTRY
	link.target = target
	link.label = target
	return link
