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

## Signal Visualizer demo

After materializing the addon, import the project and open the demo scene.

```bash
godot --headless --editor --path . --quit
godot --path . res://harness/signal_viz_demo/demo.tscn
```

The demo uses the same Signal Visualizer panel as the editor dock and runtime
overlay, scoped to two scripts. Both declare `changed`. Only `connected.gd`
connects it. Select the card to see both declaration paths and the single
connection.

Run the opt-in regression check from the repository root.

```bash
godot --headless --path . res://harness/signal_viz_demo/demo.tscn -- --check
```

The check first verifies the live fixture. It then expects two visualizer
entries, one healthy for `connected.gd` and one orphaned for `orphaned.gd`.
The current model
groups declarations by name and reports one healthy entry. The check exits 1
to reproduce that issue. An invalid live fixture exits 2. The regular harness
and CI matrix run independently of this check.
