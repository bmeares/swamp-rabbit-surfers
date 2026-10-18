# b64 — Bike valet, world connections and mission flow

Version 2.36.0, Android 56, native ABI 4, Godot 4.8 beta 1.

The full-screen mission is named **Bike Walk Greenville Bike Valet**. It renders
from physical display density at twice the displayed size on each axis, bounded
at 4096×2304, independently of the world's adaptive resolution. Ticket glyphs
also have twice the source resolution. Shifts now last up to 3/4/5 minutes with
12/18/24 customers. The untimed first bike, music, free rack choice, correct-owner
pickups, Space/action controls and compact task UI remain intact. Mary's permanent
fill lights illuminate her without visible floating fixtures.

Daylight ambient fill is warmer and stronger, directional shadows transmit more
light, and ambient occlusion is gentler. This improves visibility beneath trees
and bridges without raising exposure. Main Street's authored road deck and OSM
road bridges select asphalt footsteps at deck height; the Eugenia Duke footbridge
retains its wood sound. The Peace Center footbridge-gate shortcut at River Walk BCycle is removed from
geometry, prompts, map markers and collections. Generic RiverPlace trusses and
their height overrides are also suppressed, leaving the authored Eugenia Duke crossing.

Liberty Bridge's east concrete landing now forks left into the Grand Bohemian
walkway. The new 24.1 m path shares the existing start height and joins the GIS
walk's bench height at a 4.2% grade, with matching slab collision and terrain
registration. Tina meets the player in One City Plaza. Shannon meets the player
at City Hall. Mike and the pizzeria mission marker move to the Washington Street
front of **Belladina's Pizzeria, 9 W Washington St**. Mike's final standing point
(139, -600) passes a 0.7 m radius / 2 m tall clearance query; earlier candidates
intersected the building or a tree and were discarded. Gathering checkpoints use
the new meeting locations while daycare delivery destinations retain their keys.

Knox's opening casts only Knox and the player. The invitation leg hides crew Talk
prompts and rejects conversation entry; reaching each marker completes the visit.
It finishes at Tina's One City Plaza meeting. The next phase sends the rider back
to Knox; talking to him or using the mission marker begins the group groundbreaking.
The later scene includes all six mission givers. Quest IDs and step indices stay
compatible with existing saves.

The typed developer console and its shortcuts are removed. **Pause → Game → Game
tools** offers actual character portraits, mission buttons, optional step staging,
Rabbit Bucks controls and travel choices. Normal mission jumps prepare prerequisites
and place the player before the NPC without accepting the mission. Save backups
and single-player guards remain. Linux pause menus use a cream-and-teal cursor
that stays visible for mouse, keyboard and controller input, then restores the
prior hidden/captured gameplay mode.

Display preferences show actual pixel dimensions at the current aspect ratio,
including Native and the physical monitor size/refresh rate. Legacy height presets
resolve to the current buffer dimensions. The frame cap is 120 FPS, with a persisted
VSync toggle; the refresh rate and hardware still determine achievable FPS.

World streaming shares a 2 ms play-frame allowance across producers instead of
stacking independent tile, collision, downtown and GLB budgets. Maintenance rotates
so no producer is starved; downtown transitions prioritize the nearest tile.
Loading screens retain faster activation while the still covers the work. Fast riding no longer raises the urgent tile budget to
8 ms. Prefetch covers six upcoming tiles and 420 m before GLB activation; downtown
detail waits for ready resources. Collision BVHs use batches of 600 triangles, and
GLB teardown is spread over frames with effect references cleaned after disposal.
All four launch-cache tiers were rebuilt and compacted from the final geometry.

Validation:

- Valet: 37 focused assertions pass, including all complete longer shifts.
- Game tools/world: 34 focused assertions pass, including save backup, NPC approach,
  inactive mission jumps, invitation Talk guards, native/ultrawide resolution,
  120 FPS, asphalt bridge sound and the new fork profile.
- Linux X11 under Xvfb/llvmpipe: seven assertions pass for cursor installation,
  keyboard/idle visibility, hidden/captured restoration, mouse wake and 120 FPS.
  Xvfb and dependencies were extracted under /tmp without system installation.
  The actual Settings panel shows Native · 1280 × 800 and a saved 1080p preset
  resolves to 1728 × 1080 at the current 16:10 aspect ratio.
- M1 Metal: full-screen 2560×1224 valet target at a 1280×800 window; a complete
  first bike with music and cancellation; 61.5 FPS with the 60 Hz display's VSync.
  Window resize updates the render target: 3840×1372 and 4096×1098 in the
  larger window tests (macOS clamps window height to the desktop work area).
  Graphical tools render all six character portraits. Actual scene cast checks
  show one NPC for Knox's intro and six for the groundbreaking. NPC meeting points
  and the bridge fork were visually reviewed. Userdata was restored after each run.
- One native Low stress comparison, identical 4.73 km / 30 s route at 1280×800,
  720p 3D, VSync off, 120 FPS cap: 67.6 → 101.3 FPS; p95 21.8 → 14.2 ms;
  p99 30.8 → 23.6 ms; frames over 33.3 ms 14 → 14; maximum 178.7 → 195.1 ms.
  This is one M1 comparison, not an RTX 5060 result or a hitch-free guarantee.
  Typical frame times improve; the largest stalls remain and vary between runs.
  Individual native scene/mesh uploads and pipeline work can still overrun a budget.

  **Correction during b65 profiling:** that fixture disabled player physics,
  which also stopped the chase camera. The raw numbers above do not establish
  moving-view performance and must not be used as a traversal improvement claim.
  b65 replaces it with a release-engine fixture that explicitly follows the rider
  and checks the camera position every frame.

Evidence and native captures: `build/b64-review/`. Final release gate: **SMOKE SUITE PASS: 21 modules in 240 s**
(`build/smoke/20261017-183718/`). The streaming ride completed without dropping
the rider below ground and the destination settled within its 20-second bound.
All four full exports passed pack/dependency checks, Android signing and asset
checks, the macOS universal release-engine/sealed-layout check, and Linux startup.
Small installers passed assembly and Mac verification. All 717 recorded source
hashes remained identical through export. The actual **2.35.0 Linux thin launcher**
mounted the locally signed **2.36.0 content** and reached gameplay in 48,906 ms
from isolated userdata, with no script errors. This is a startup/compatibility
check, not a performance comparison.

Published **2.36.0** on `stable-abi4.json` at https://bmeares.com/greenville/.
The update from 2.35.0 is 37,768,119 bytes for Linux/macOS and 44,036,781 bytes
for Android. Every published patch from 2.34.0 and 2.35.0 reconstructs the exact
signed new pack. Public HTTPS checks verify signatures, byte counts/hashes, all
four installers, the landing page/icon, and the older ABI installer banners.
Source commit **aa6e437** is pushed to `origin/main`.

Evidence: `build/b64-review/{build,launchers,installed-check,public-verify,patches-verify}.log`,
`build/b64-review/native/`, native GPU logs and Linux cursor/display logs.
