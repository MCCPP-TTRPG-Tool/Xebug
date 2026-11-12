# Xebug Dev Harness

The repo-level harness is a native/stock-Godot project for the materialized
`addons/xebug_command_console/` path.

```bash
tools/materialize_addons.sh
godot --headless --path . --quit-after 2
# or
tools/run_harness.sh
```

`addons/` and `dist/` are generated and gitignored. The harness intentionally
does not include `dream_engine` or `autoloadmanager`; the DreamEngine adapter is
tested through the Foundry linked-mode proof and the Xebug matrix's
`dream-present` row.