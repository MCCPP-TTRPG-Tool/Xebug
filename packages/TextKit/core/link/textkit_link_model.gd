## Resolves tokens to links through a host-supplied callable.
##
## Core never opens a link. The host resolver returns a [TextKitLink] or a
## dictionary with the same fields; unknown kinds are rejected.
class_name TextKitLinkModel
extends RefCounted


## Resolves one token, or returns null when no valid link is available.
static func resolve(token: TextKitToken, descriptor: TextKitDescriptor) -> TextKitLink:
	if token == null or descriptor == null:
		return null
	if not descriptor.link_resolver.is_valid():
		return null
	var result: Variant = descriptor.link_resolver.call(token, descriptor)
	var link: TextKitLink = _to_link(result)
	if link == null or not link.is_valid():
		return null
	return link


## Resolves every token in [param tokenization].
static func resolve_all(
	tokenization: TextKitTokenization,
	descriptor: TextKitDescriptor
) -> Array[TextKitLink]:
	var links: Array[TextKitLink] = []
	if tokenization == null:
		return links
	for token: TextKitToken in tokenization.tokens:
		var link: TextKitLink = resolve(token, descriptor)
		if link != null:
			links.append(link)
	return links


## Converts a resolver result to a link, or returns null.
static func _to_link(result: Variant) -> TextKitLink:
	if result is TextKitLink:
		return result
	if result is Dictionary:
		var source: Dictionary = result
		return TextKitLink.from_dictionary(source)
	return null
