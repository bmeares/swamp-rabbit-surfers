# Event integration markers

`add_event_markers.py` adds only JSON nodes/extras to the accepted trishaw and Liberty Bridge GLBs. Original BIN bytes, existing nodes, geometry, materials, skins and animations remain exact. Do not run twice on already-patched files. `save_event_marker_sources.py` mirrors markers into native sources without re-exporting GLBs. Exact before/after hashes and checks are in mailbox evidence `codex-event-markers.json`.

Trishaw `seat` is the passenger pelvis position at Godot `(0,.64,-.79)`, centered above the front bench cushion. It is a root marker following the vehicle instance transform.

Liberty Bridge `deck_line_a` and `deck_line_b` are endpoints of the convex rail at Y1.13. The bridge curves, so the straight chord between those endpoints does **not** follow the rail. Use `extras.event_markers.rail_arc_godot`: radius91.85m, centerXZ `(0,90)`, half-angle106/180 radians; `x=r*sin(t)`, `z=90-r*cos(t)`, `y=1.13`. All existing bridge lights and collision remain exact.
