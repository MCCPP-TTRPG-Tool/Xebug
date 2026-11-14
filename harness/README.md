# Xebug Dev Harness

The repo-level harness is a native/stock-Godot project for the materialized
`addons/xebug/` path.

```bash
tools/materialize_addons.sh
godot --headless --path . --quit-after 2
# or
tools/run_harness.sh
```

`addons/` and `dist/` are generated and gitignored.