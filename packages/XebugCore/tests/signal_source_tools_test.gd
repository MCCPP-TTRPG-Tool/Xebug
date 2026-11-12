## Tests for SignalSourceTools comment/string scanning and connection parsing.
##
## Covers SV-07/SV-08/SV-14/SV-18: inline comments, strings, triple quotes,
## generic [connection] parsing, connection target forms, and line numbers.
extends Node

const SignalSourceToolsScript: GDScript = preload("../scripts/signal_source_tools.gd")


func _tools() -> RefCounted:
	return SignalSourceToolsScript.new()


func _decl_names(items: Array[Dictionary]) -> Array[String]:
	var names: Array[String] = []
	for item: Dictionary in items:
		names.append(String(item.get("name", "")))
	return names


func _find_connection(connections: Array[Dictionary], signal_name: String) -> Dictionary:
	for conn: Dictionary in connections:
		if String(conn.get("signal_name", "")) == signal_name:
			return conn
	return {}


func test_inline_comment_ignored() -> Dictionary:
	var tools: RefCounted = _tools()
	var source: String = "signal real_sig\nvar x = 1 # signal fake_sig\n"
	var clean: String = String(tools.strip_comments(source).get("source", ""))
	var names: Array[String] = _decl_names(tools.find_signal_declarations(source))
	if clean.contains("fake_sig"):
		return {"ok": false, "message": "inline comment survived stripping"}
	if not clean.contains("var x = 1"):
		return {"ok": false, "message": "code before inline comment was lost"}
	if names != ["real_sig"]:
		return {"ok": false, "message": "unexpected declarations: %s" % [names]}
	return {"ok": true, "message": "inline comment ignored"}


func test_string_literal_ignored() -> Dictionary:
	var tools: RefCounted = _tools()
	var source: String = 'var s = "signal fake_sig"\nsignal real_sig\n'
	var clean: String = String(tools.strip_comments(source).get("source", ""))
	var names: Array[String] = _decl_names(tools.find_signal_declarations(source))
	if clean.contains("fake_sig"):
		return {"ok": false, "message": "string literal survived stripping"}
	if not clean.contains("var s ="):
		return {"ok": false, "message": "code before string was lost"}
	if names != ["real_sig"]:
		return {"ok": false, "message": "unexpected declarations: %s" % [names]}
	return {"ok": true, "message": "string literal ignored"}


func test_single_line_triple_quotes_ignored() -> Dictionary:
	var tools: RefCounted = _tools()
	var source: String = "var a = \"\"\"signal doc_double\"\"\"\nvar b = '''signal doc_single'''\nsignal real_sig\n"
	var names: Array[String] = _decl_names(tools.find_signal_declarations(source))
	if names != ["real_sig"]:
		return {"ok": false, "message": "triple-quoted docstrings leaked: %s" % [names]}
	return {"ok": true, "message": "single-line triple quotes ignored"}


func test_multiline_triple_quotes_preserve_lines() -> Dictionary:
	var tools: RefCounted = _tools()
	var source: String = (
		"line1\nvar a = \"\"\"\nsignal ghost\nstill ghost\n\"\"\"\n"
		+ "signal real_double\nvar b = '''\nsignal ghost2\n'''\nsignal real_single\n"
	)
	var stripped: Dictionary = tools.strip_comments(source)
	var clean: String = String(stripped.get("source", ""))
	if clean.split("\n").size() != source.split("\n").size():
		return {"ok": false, "message": "line count changed: %d vs %d" % [
			clean.split("\n").size(), source.split("\n").size()
		]}
	if clean.contains("ghost"):
		return {"ok": false, "message": "multiline string content survived stripping"}
	var decls: Array[Dictionary] = tools.find_signal_declarations(source)
	var names: Array[String] = _decl_names(decls)
	if names != ["real_double", "real_single"]:
		return {"ok": false, "message": "unexpected declarations: %s" % [names]}
	var expected_lines: Array[int] = [6, 10]
	for i: int in range(decls.size()):
		if int(decls[i].get("line", 0)) != expected_lines[i]:
			return {"ok": false, "message": "line drifted for %s: %d" % [
				decls[i].get("name"), int(decls[i].get("line", 0))
			]}
	return {"ok": true, "message": "multiline triple quotes blanked, lines preserved"}


func test_escaped_quotes_and_hash_in_string() -> Dictionary:
	var tools: RefCounted = _tools()
	var source: String = (
		"var s = \"a \\\" signal fake\"\n"
		+ "var h = \"text # not a comment\"\n"
		+ "signal real_sig\n"
	)
	var clean: String = String(tools.strip_comments(source).get("source", ""))
	var names: Array[String] = _decl_names(tools.find_signal_declarations(source))
	if clean.contains("fake"):
		return {"ok": false, "message": "escaped-quote string content survived"}
	if names != ["real_sig"]:
		return {"ok": false, "message": "unexpected declarations: %s" % [names]}
	return {"ok": true, "message": "escapes and hash inside strings handled"}


func test_tscn_standard_connection() -> Dictionary:
	var tools: RefCounted = _tools()
	var source: String = '[connection signal="pressed" from="Button" to="." method="_on_pressed"]\n'
	var connections: Array[Dictionary] = tools.find_tscn_connections(source)
	if connections.size() != 1:
		return {"ok": false, "message": "expected 1 connection, got %d" % connections.size()}
	var conn: Dictionary = connections[0]
	if String(conn.get("signal_name", "")) != "pressed":
		return {"ok": false, "message": "signal_name wrong: %s" % conn.get("signal_name")}
	if String(conn.get("target_method", "")) != "_on_pressed":
		return {"ok": false, "message": "target_method wrong: %s" % conn.get("target_method")}
	if String(conn.get("from_node", "")) != "Button":
		return {"ok": false, "message": "from_node lost: %s" % conn.get("from_node")}
	if String(conn.get("to_node", "")) != ".":
		return {"ok": false, "message": "to_node lost: %s" % conn.get("to_node")}
	if int(conn.get("line", 0)) != 1:
		return {"ok": false, "message": "line wrong: %d" % int(conn.get("line", 0))}
	if String(conn.get("source", "")) != "tscn":
		return {"ok": false, "message": "source key missing"}
	return {"ok": true, "message": "standard tscn connection parsed"}


func test_tscn_reordered_with_flags_and_binds() -> Dictionary:
	var tools: RefCounted = _tools()
	var source: String = '[connection method="_on_ready" to="." flags=3 binds=[] from="Timer" signal="timeout"]\n'
	var connections: Array[Dictionary] = tools.find_tscn_connections(source)
	if connections.size() != 1:
		return {"ok": false, "message": "expected 1 connection, got %d" % connections.size()}
	var conn: Dictionary = connections[0]
	if String(conn.get("signal_name", "")) != "timeout":
		return {"ok": false, "message": "signal_name wrong: %s" % conn.get("signal_name")}
	if String(conn.get("target_method", "")) != "_on_ready":
		return {"ok": false, "message": "target_method wrong: %s" % conn.get("target_method")}
	if String(conn.get("from_node", "")) != "Timer":
		return {"ok": false, "message": "from_node wrong: %s" % conn.get("from_node")}
	if int(conn.get("flags", -1)) != 3:
		return {"ok": false, "message": "flags wrong: %s" % conn.get("flags")}
	if String(conn.get("binds", "")) != "[]":
		return {"ok": false, "message": "binds wrong: %s" % conn.get("binds")}
	return {"ok": true, "message": "reordered attributes with flags/binds parsed"}


func test_tscn_multiple_connections() -> Dictionary:
	var tools: RefCounted = _tools()
	var source: String = (
		'[connection signal="a" from="A" to="." method="_on_a"]\n'
		+ '[connection signal="b" from="B" to="." method="_on_b"]\n'
	)
	var connections: Array[Dictionary] = tools.find_tscn_connections(source)
	if connections.size() != 2:
		return {"ok": false, "message": "expected 2 connections, got %d" % connections.size()}
	if int(connections[0].get("line", 0)) != 1 or int(connections[1].get("line", 0)) != 2:
		return {"ok": false, "message": "connection lines wrong"}
	return {"ok": true, "message": "multiple tscn connections parsed"}


func test_connection_target_forms() -> Dictionary:
	var tools: RefCounted = _tools()
	var source: String = (
		"func _ready() -> void:\n"
		+ "\tsig_a.connect(_on_a)\n"
		+ "\tsig_b.connect(self._on_b)\n"
		+ "\tsig_c.connect(self._on_c.bind(5))\n"
		+ "\tsig_d.connect(Callable(self, \"_on_d\"))\n"
		+ "\tconnect(\"sig_e\", _on_e)\n"
		+ "\tconnect(\"sig_f\", \"_on_f\")\n"
	)
	var connections: Array[Dictionary] = tools.find_connections(source)
	if connections.size() != 6:
		return {"ok": false, "message": "expected 6 connections, got %d" % connections.size()}

	var conn_a: Dictionary = _find_connection(connections, "sig_a")
	if String(conn_a.get("target_method", "")) != "_on_a" or conn_a.has("receiver"):
		return {"ok": false, "message": "plain target wrong: %s" % [conn_a]}

	var conn_b: Dictionary = _find_connection(connections, "sig_b")
	if String(conn_b.get("target_method", "")) != "_on_b" or String(conn_b.get("receiver", "")) != "self":
		return {"ok": false, "message": "self target wrong: %s" % [conn_b]}

	var conn_c: Dictionary = _find_connection(connections, "sig_c")
	if String(conn_c.get("target_method", "")) != "_on_c":
		return {"ok": false, "message": "bind target wrong: %s" % [conn_c]}

	var conn_d: Dictionary = _find_connection(connections, "sig_d")
	if String(conn_d.get("target_method", "")) != "_on_d" or not bool(conn_d.get("is_callable", false)):
		return {"ok": false, "message": "Callable target wrong: %s" % [conn_d]}

	var conn_e: Dictionary = _find_connection(connections, "sig_e")
	if String(conn_e.get("target_method", "")) != "_on_e":
		return {"ok": false, "message": "string signal target wrong: %s" % [conn_e]}

	var conn_f: Dictionary = _find_connection(connections, "sig_f")
	if String(conn_f.get("target_method", "")) != "_on_f":
		return {"ok": false, "message": "string method target wrong: %s" % [conn_f]}

	return {"ok": true, "message": "all connection target forms parsed"}


func test_connection_inside_string_ignored() -> Dictionary:
	var tools: RefCounted = _tools()
	var source: String = 'var s = "sig.connect(_on_fake)"\nsig.connect(_on_real)\n'
	var connections: Array[Dictionary] = tools.find_connections(source)
	if connections.size() != 1:
		return {"ok": false, "message": "expected 1 connection, got %d" % connections.size()}
	if String(connections[0].get("target_method", "")) != "_on_real":
		return {"ok": false, "message": "wrong target: %s" % connections[0].get("target_method")}
	return {"ok": true, "message": "connection text inside string ignored"}


func test_emit_signal_string_form_still_works() -> Dictionary:
	var tools: RefCounted = _tools()
	var source: String = 'emit_signal("fired", 1)\nsig.emit()\n'
	var emits: Array[Dictionary] = tools.find_emits(source)
	if emits.size() != 2:
		return {"ok": false, "message": "expected 2 emits, got %d" % emits.size()}
	var found_signal: bool = false
	var found_dot: bool = false
	for emit: Dictionary in emits:
		var signal_name: String = String(emit.get("signal_name", ""))
		if signal_name == "fired" and bool(emit.get("is_emit_signal", false)):
			found_signal = true
		if signal_name == "sig" and not bool(emit.get("is_emit_signal", false)):
			found_dot = true
	if not found_signal or not found_dot:
		return {"ok": false, "message": "emit forms wrong: %s" % [emits]}
	return {"ok": true, "message": "emit forms preserved"}


func test_connection_line_numbers() -> Dictionary:
	var tools: RefCounted = _tools()
	var source: String = (
		"func _ready() -> void:\n"
		+ "\tsig_a.connect(_on_a)\n"
		+ "\tconnect(\"sig_b\", _on_b)\n"
	)
	var connections: Array[Dictionary] = tools.find_connections(source)
	if connections.size() != 2:
		return {"ok": false, "message": "expected 2 connections, got %d" % connections.size()}
	if int(connections[0].get("line", 0)) != 2 or int(connections[1].get("line", 0)) != 3:
		return {"ok": false, "message": "lines wrong: %d, %d" % [
			int(connections[0].get("line", 0)), int(connections[1].get("line", 0))
		]}
	return {"ok": true, "message": "connection line numbers correct"}
