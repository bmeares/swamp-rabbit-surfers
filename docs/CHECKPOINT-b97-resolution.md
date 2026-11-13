# b97 / 2.62.3 — split-screen and cinematic resolution

ABI 5, Godot 4.8 beta 3, Android version code 88. Ordinary content update.

Split-screen allocated SubViewports in canvas/UI units and then enlarged their
textures to the window. It additionally multiplied the selected 3D scale by
0.85 for two views or 0.70 for three through six. UI enlargement and high display
resolution compounded those reductions. Highlights used a stretched canvas-size
container too. Story cinematics inherited any lowered gameplay/Auto scale, and
the Duck Derby victory inherited the gameplay scale despite its full-size buffers.

`ui/viewport_pixels.gd` fits SubViewportContainers in physical display pixels,
cancelling the canvas/UI scale inside each pane's separate image container.
The outer pane and its HUD/projection coordinates retain their original canvas
size, so labels, race guides and other overlays stay correctly sized and placed.
Split-screen retains the selected 3D scale without a second multiplier or the old
1.0 supersampling clamp. Highlights use the same physical sizing and update on
resize/UI scale changes. Auto highlights and Derby victory views render at native
3D scale; explicit resolution choices remain effective.

Story cinematic players announce their lifetime to the environment. Auto uses
native 3D while any player exists and suspends adaptive resolution measurements.
Closing the last player restores the prior gameplay scale/upscaler. Changing
resolution or resizing during the scene replaces the saved state appropriately;
explicit resolution preferences still apply. Entry/exit synchronize immediately,
including when the scene tree is paused.

Validation:

- `check_b97_resolution`: 85 checks, including two through six panes at 1280×800,
  1920×1080, 2560×1440 and 3840×2160 with UI scales 1.0/1.2/1.32. Allocated viewport
  pixels and actual drawn pane bounds match within integer rounding. Selected
  scales 0.75/1.0/1.5 propagate unchanged; nested scenes, adaptive suppression,
  restoration, paused entry/exit and settings changes during cinematics pass.
- Existing `check_b89_render_policy` and `check_b89_replay_input` pass; the latter
  also verifies a real highlight resized to 1080p with enlarged UI.
- The release smoke gate adds physical viewport sizing and cinematic native/restore
  assertions to `mod_camtune.gd`.
- Final gate: `SMOKE SUITE PASS: 21 modules in 340 s`, with no script errors;
  evidence `build/smoke/20261112-231300/`.
- Full platform package/export checks and small-launcher checks pass, including
  native Linux startup and the macOS release-engine check. The exported Linux
  content includes `ui/viewport_pixels.gdc` and its resource remap. Evidence:
  `build/b97/{build,launchers}.log`, `build/b97-qa/`.
- Published 2026-11-13 UTC. Both public channels verify as signed 2.62.3;
  16 download-length/checksum checks pass, the Linux patch from 2.62.2 verifies
  at 869,000 bytes, and the landing page advertises 2.62.3. Evidence:
  `build/b97/{publish,deploy,live-verification}.log`.

Sharper views render more pixels than the old hidden reductions. No physical
Pop!_OS/Deck frame-rate measurements are claimed; explicit resolution choices
remain available. The resolution matrix runs with Godot's headless renderer.
