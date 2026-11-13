# b98 / 2.62.4 — controller sensitivity and Mary's input labels

Content update, ABI 5, Godot 4.8 beta 3; Android version code 89.

The pause menu assigned settings to tabs by heading text. The steering and camera
headings no longer matched that table, so the existing controller sensitivity
sliders landed in Display while the touch slider still appeared in Controls.

Controller sensitivity now has an explicit Controls destination, independent of
its visible headings. Both title settings and Pause → Controls expose steering
(left stick, 20–150%) and camera look (right stick/right-drag mouse, 20–200%).
Each shows a percentage, explains its effect and has an independent reset.
Changes use the existing live, saved preferences shared by all local controllers.
Touch sensitivity is shown only in supported touch mode (mobile or `--touch`).

Mary's Bike Valet prompts now follow intentional keyboard/mouse, controller and
touch input, including switches during a shift. Keyboard shows Space plus the
current Use binding, Tab for Guide me, and Esc to leave. Tab now performs that
guide action. Controller controls remain A / Y / B; touch buttons use action
names without keyboard/controller prefixes. Movement labels use the current
keyboard bindings. Emulated mouse events cannot replace touch prompts, and the
reserved guide/leave keys are not falsely advertised as Interact aliases.

Validation:

- `check_b98_controls`: 23 checks pass through the actual pause Controls tab,
  controller D-pad changes, immediate live values, persistence/reopening,
  independent resets, desktop touch omission and Mary's real input path,
  including Use rebinding, Guide keys, touch and Escape.
- Existing `check_controller_sliders` passes; `check_valet_fun` passes its complete
  rules and mission simulations for all difficulty levels and input styles.
- Release smoke adds actual Controls-tab visibility and device-accurate Mary
  prompt assertions. Tests use isolated userdata and injected input; physical
  controller/phone validation is not claimed.
- Final gate: `SMOKE SUITE PASS: 21 modules in 322 s`; logs under
  `build/smoke/20261113-125604/`.
- All four platform packages and checksums passed the release builder, including
  Linux launch, required resources, pack loading and engine verification.
  Small installers passed their export/signature checks; logs are
  `build/b98/build.log` and `build/b98/launchers.log`.

Published and deployed 2.62.4 on 2026-11-13. Both public ABI-5 channels
(`swamprabbitsurfers.com` and `bmeares.com/greenville`) passed signature and
version verification. All 16 public download-length/checksum checks passed; the
Linux patch from 2.62.3 was downloaded and hash-verified at 749,113 bytes. The
public landing page advertises 2.62.4. Evidence is recorded in
`build/b98/publish.log`, `deploy.log`, `live-verification.log` and
`live-verification.json`.
