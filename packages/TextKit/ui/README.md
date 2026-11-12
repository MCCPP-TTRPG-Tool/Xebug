# TextKit UI

The UI layer contains `TextKitField`, `TextKitLineField`, the CodeEdit backend,
the field registry adapter, the diagnostics overlay, geometry helpers, and the
suggestion/action popup. It is present from M1 onward.

Nothing in this directory may import Xebug, DreamEngine, or editor APIs.
