# b47 release — 2.23.0

Published 2026-10-09 on the signed ABI-3 channel (Android version code 39). Commits 1ce1c21 + f32c157.
Download page moved to https://bmeares.com/greenville/ (tools/landing_page.py, written by publish_updates.py);
/greenville/update and /greenville/update/ 301 there; channels and release files stay under /greenville/update/.

## Validation
- Launch cache rebaked after all world edits (build/b47-bake.log; data guard PASS).
- `SMOKE SUITE PASS: 21 modules in 258 s` (new modules: geometry, us_locale) — build/b47-release-smoke.log.
- build_release.py --build b47, build_small_launchers.py --build b47, check_updater.py: PASS.
- Patches from 2.20.0–2.22.0 on every platform (~47 MB desktop / ~53 MB Android from 2.22.0); check_updater.py --published PASS;
  all four installer URLs on the landing page return 200.

## Contents
New-game opening load (cutscene_player direct draws, background compile, loading ticks), HUD clock, smaller sprint rings,
~28.5 min day (BAND_S day 1080 / dusk 360 / dawn 120 / night 150), minimap route, on-foot sidewalk chevrons
(tools/check_b47_sidewalk_arrows.gd), blank mission card removed, far-DOF hold during conversations (name tags),
cutscene speaker re-resolve after hourly NPC respawn, pizza prop, Boston delegates (content/delegates.gd), pennant colors +
course spread 1.2, Court Square brick + RiverPlace/Falls concrete + west-bank brick fork, path/road ground-layer order and
joined Main St ribbons, building overlap/winding + hero facade fixes, wedged-rider recovery, geometry audit
(tools/audit_geometry.gd), Peace Center river-side lettering removed, US English + miles/feet/mph (tools/check_us_locale.py).

## Known leftovers
N Main / N Academy junction ribbon overlap (four-way join); one 0.87 m gap at (385, -977) on N Main (unstuck covers it);
sidewalk chevrons read faint at 0.55 scale; game "Passerelle Bistro" marker sits on the Larkin's building.
Not tested on physical Deck/Windows/Android hardware this round.
