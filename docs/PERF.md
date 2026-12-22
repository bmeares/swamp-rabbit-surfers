# Performance telemetry and benchmark

Two autoloads (`game/project.godot`): `PerfTelemetry` (`game/debug/perf_telemetry.gd`) and `Bench` (`game/debug/bench.gd`).

## What is always on

A HITCH line for every frame that takes 50 ms or more. It goes to `user://logs/perf.log` and to godot.log. The log is flushed after every line. The previous run is kept as `perf.prev.log`.

GPU timestamp capture is enabled by `--gpu-profile`, `SRS_GPU_PROFILE=1`, or
`--bench`. Desktop High/Low with Auto resolution also requests capture so it can
distinguish GPU pressure from CPU stalls. Explicit resolutions release that
request. `--perf` alone enables reporting; it does not force GPU capture. A zero
GPU time without capture means unavailable, not free rendering.

User dir on Linux: `~/.local/share/godot/app_userdata/Swamp Rabbit Surfers/`

## Startup waits

The loading bar reserves its last 30% for local ground, scenery and graphics;
world construction alone no longer fills it. `STARTUP stage=... at_ms=...`
and `STARTUP ring ... elapsed_ms=...` identify the remaining work in godot.log.
The opening displays the current stage too.

Android skips the first Story ride's five-location graphics tour. Starting
tiles within 160 m, including the canopy, finish under the loading cover with
a 60-second deadline. Fast travel prepares this same nearby ring under its
cover. Individual optional landmark visuals wait up to 1.5 seconds on mobile
(12 seconds on desktop), then stream during play. Local graphics preparation has a 3-second mobile
budget (45 seconds on desktop), including a deadline on its shader-settling
loop. The desktop route tour has a separate 12-second deadline. These budgets
are checked between frames/batches; they cannot interrupt a blocked driver call.
Some shader compilation may consequently occur during the first ride.

Required nearby collision, including the Falls Park terrain replacement, is
still mandatory. If its wait exceeds 60 seconds, startup closes the opening
and returns to the menu with retry instructions. It does not mark the opening
seen or save a failed spawn; autosaving is suspended while startup is pending.
`tools/run_check.sh check_startup_loading` injects unavailable ground/scenery
and verifies deadlines, recovery, slot preservation and route-state restoration.
These checks do not establish Pixel 8 Pro or MacBook GPU timings.

## Wildlife work near the camera

During startup, wildlife waits until required world preparation finishes before
activating its model pools. Mobile activates one pool member per physics frame.
Dog-owner discovery runs four times per second and activates at most one new
dog per census. Existing dogs sleep outside 180 m and wake inside 140 m of any
local rider or the active camera, preserving split-screen and cutscene views.
Sleeping dogs skip animation, ground queries and leash transforms; waking dogs
return beside their owner rather than walking across the map to catch up.

`tools/run_check.sh check_wildlife_budget` covers activation limits, hysteresis,
waking, observer coverage and deferred pool initialization. A headless fixture
with 100 distant dogs and 60 updates reduced ground queries from 6,000 to zero
and script time from 32,017 to 8,939 microseconds. It uses a cheap ground stub;
these are isolated CPU-work measurements, not target-device FPS claims.
Evidence: `build/checks/benchmark_dogs-20261018-144704.log`.

Version 2.42.0 (Android code 62, native ABI 4) also stops speculative script
preloading when a game begins and stops polling once title preloads complete.
The geometry cache inputs are unchanged; all four cache headers and landmark
sidecars are rekeyed byte-for-byte from 2.41.0, retaining the shipped chunks.
Evidence: `build/b71-review/cache-rekey.log`.

The final 2.42.0 source passes all 21 release smoke modules in 247 seconds
(`build/b71-review/smoke-final.log`, `build/smoke/20261018-144725/`). The focused
startup check passes 30 assertions, and the wildlife budget check passes 11.
All four rekeyed cache headers and their chunks pass read-only verification.
The isolated ABI-4 updater suite passes signing, download, patch, repair,
cancellation and recovery checks (`build/b71-review/updater-check.log`).

Release 2.42.0 was published on the signed ABI-4 stable channel on 2026-10-18
at <https://bmeares.com/greenville/>. Source commit: `eb96ae0`. Linux, macOS,
Windows and signed Android full exports pass their packaging checks. The
exported Linux application reaches gameplay in an isolated Basic/headless
launch at 16,496 ms with the shipped cache loaded; this is a functional
cold-userdata check, not an Android/Mac GPU benchmark.
Evidence: `build/b71-review/build-release.log` and `native-startup-check.log`.

The small Android installer is 31,589,460 bytes, version 2.42.0 / code 62.
Existing 2.41.0 installs receive a 7,010,718-byte Android patch or an
827,502-byte desktop patch. All three content platforms have verified patches
from all eight compatible releases. Public HTTPS checks pass signatures,
sizes and hashes for every content pack, patch, installer and artwork archive,
plus the landing page and preserved legacy channels. Local reconstruction of
every published patch also passes. Evidence: `build/b71-review/launchers.log`,
`publish.log`, `public-verification.log` and `published-patches.log`.
Pixel 8 Pro and MacBook GPU timing and presentation still require device testing.

## Android presentation fixes (2.43.0, b72)

The 2.42.0 ground ring could finish with trees in neighboring tiles still
queued. The 1.5-second optional scenery allowance then handed them to the
2 ms play-time pump, leaving Falls Park bare until the queue caught up.
Startup and travel now prepare the surrounding 160 m of tiles under their
covers. Tile scheduling uploads ground first, then vegetation before building
decoration and furniture. Normal streaming frame budgets and Basic foliage
density are unchanged. The changed world inputs require fresh prepared-city
metadata and all four launch caches, rather than rekeying the old headers.

Android's Jump button uses Input.action_press(), which does not dispatch the
keyboard action event the tutorial was waiting for. Accepted player takeoffs
and midair hops now notify the tutorial directly. The focused touch check
exercises the real button, player physics, completion tick and next card;
the complete Story tutorial also passes using the visible touch button.
Cameron's conversation and greeting animations preserve her clipboard arm
tracks while retaining head gestures, for both character detail levels.
District 356's gateway has two outward single-sided labels so neither
approach shows mirrored lettering.

Validation: all 21 release smoke modules pass in 311 seconds
(`build/b72-review/smoke-final.log`). Focused checks pass for touch tutorial
progression (9 assertions), nearby scenery/signs (7), clipboard poses (43),
startup deadlines (30), travel cancellation and streaming frame budgets.
The full Story tutorial passes with `--touch --build-cache` using its visible
Jump button (`build/b72-review/tutorial-touch-live.log`). Character kit checks
pass 661 assertions with zero mesh readbacks and stale parts. Cache compaction
reconstructs and verifies all four rebuilt tiers (`cache-bake.log`).

On the Mac M1 GPU with Godot 4.8-beta1 / Mobile renderer, Basic Continue at
Falls Park has its complete nearby tile ring and canopy at the first playable
frame; returning by travel does too (2,451 ms for that return). That isolated
cold Continue takes 32,863 ms, including scene construction and graphics
preparation. Rendered stills confirm trees, both readable gateway approaches
and Cameron's conversation pose. Evidence: `build/b72-review/falls-ready.log`,
`falls-first-frame.png`, `gateway-{1,-1}.png` and `after/`. These are Mac checks;
Pixel 8 Pro timing remains unmeasured. The full Linux export's isolated Basic
headless launch reaches gameplay at 19,217 ms with the shipped cache loaded
(`native-startup-check.log`).

Release 2.43.0 (Android code 63, native ABI 4) was published on 2026-10-18
at <https://bmeares.com/greenville/> from source commit `ecf8393`. Full Android,
Linux, macOS and Windows exports pass their packaging checks. The small signed
Android installer is 31,589,461 bytes; existing 2.42.0 installs receive a
44,494,137-byte Android patch or a 38,218,685-byte desktop patch. All three
content platforms have verified patches from all nine compatible versions.
Public HTTPS checks pass every signature, file size and hash, installer,
artwork archive, landing link and preserved legacy channel. Every published
patch reconstructs the expected content. Evidence: `build/b72-review/`
`build-release.log`, `launchers.log`, `publish.log`, `public-verification.log`
and `published-patches.log`. The shipped cache-part index includes the new
release's chunks for future bakes (`shipped-cache-parts.log`).

## Drawing on a thread of its own, and waiting for it

On a Steam Deck at Ultra the game draws on a separate thread (`game/world/draw_thread.gd`; `--draw-thread=on|off`
forces it for a test). The same 45 s ride through downtown went from 33 to about 55 frames per second. The first start
of a new version restarts once to switch it on. A start that crashed switches it off (`user://draw_thread.json`).

The rule that comes with it: **never ask the renderer for an answer while the player rides.** Every engine call that
returns something from the RenderingServer stops the game until the drawing thread has caught up: a whole frame on a
Deck, and much longer while shaders compile. Such calls hide in ordinary code:

| Looks like | Do this instead |
| --- | --- |
| `Mesh.surface_get_arrays()`, `get_faces()`, `create_trimesh_shape()` | keep the arrays from when the mesh was made (`world_builder.gd`: `SRS_ARRAYS`, `SOLID_FACES`), or bake them |
| `MultiMesh.buffer` (reading), `get_instance_transform()`, `MultiMeshInstance3D.get_aabb()` | keep the buffer in a meta (`&"instances"`), set `custom_aabb` |
| `duplicate()` of a visible node (`GeometryInstance3D`, `Label3D`) or a `ShaderMaterial` | build two, or reuse one |
| `Texture2D.get_image()`, `get_shader_parameter_list()`, `global_shader_parameter_get()` | keep the image or the value |
| Terrain3D's height signal, which reads every mesh box back | `terrain.gd` `_tall_boxes()` |

To find them all, add one such call per frame to `main.gd` `_process` in a test copy
(`RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid())`) and ride with
`--render-thread separate` in the editor build of the engine. After some frames it prints
`Call to X causing RenderingServer synchronizations on every frame` with the script lines for every other place too.

## Quiet pictures: spreading the work evenly

The world moves 30 times a second, the Deck draws 60 to 90 pictures. So every second picture or so also carries a step of
the world (traffic, crowd, physics) and takes 6 to 9 ms longer. Average numbers hide that; the eye does not.
`game/world/quiet.gd` tells which pictures carry no step, and work that can wait goes there:

- `QUIET.share()`: how much of its usual time background work may take in this picture. The tile builder uses it: more
  in quiet pictures, less in busy ones, the same in total.
- `QUIET.due(seconds_left)`: true in the first quiet picture after a timer ran out, at the latest 80 ms late. For
  work that comes every few tenths of a second (name labels, festival walkers, the streaming plan).
- `--quiet-off` switches it off for a comparison. Checks that measure a budget set `QUIET.off = true`.

What happens rarely but all at once is spread the same way: finding a park (card, chime, saving, reward) runs as four
small pieces through `_soon` in `content.gd`, going into the river takes three steps (`interact/swim.gd`).

Things far away do not need every step. Now: planes beyond 3 km ten times a second, buses beyond 250 m five times, bike
taxis beyond 150 m every fourth step with one longer step, weather twelve times, what the Use button would do ten times
(and at once after a press, a vehicle change or a jump). Near her everything runs as before.

**How to judge it.** `BENCH done` counts script time of the picture before together with the step of this one, so an even
ride looks worse there than it is. `BENCH paced {..}` measures from one finished picture to the next: `p50`, `p90`, `p95`,
`p99` in ms, `over_16_7` in percent (pictures too late for a steady 60), `low_1pct` in pictures per second.

Steam Deck, Ultra, 1280x800, 45 s through downtown at 24 m/s on a winter day (three times her usual pace):

| Version | Average | 1 % low | Pictures over 33 / 50 ms | Longest | Too late for 60 |
| --- | --- | --- | --- | --- | --- |
| 2.66.1 | 33 | 13 | many | 222 to 259 ms | nearly all |
| with the drawing thread, before this pass | 74 | 34 | 3 / 2 | 54 ms | about 32 % |
| after it, winter day | 90 | 41 | 0 / 0 | 31 ms | 11 % |
| after it, winter night | 79 | 34 | 4 / 2 | 72 ms (shaders seen for the first time) | 13 % |
| after it, northern trail | 86 | 38 | 2 / 0 | 35 ms | 14 % |

Two riders on one Deck along Main Street, split picture or shared picture, reach the 60 pictures per second of its screen (59.9 and 59.8,
one rider alone 60.0; no picture over 50 ms).

## What the Deck spends on drawing

At Ultra the Deck draws without reflections on wet ground (SSR) and without contact shadows (SSAO): `DECK_FX` in
`game/world/env.gd`. Together they cost 3.5 ms a picture and changed very little on its small screen. What is left costs
about 12 ms on Main Street and 14 ms at the falls with the graphics chip at full speed. Processor and graphics chip share
15 W: every millisecond of script saved also makes the drawing faster.

Two small habits that add up when something is asked thirty times a second: write names as `&"group"` and paths as
`^"/root/Name"` (a plain string is turned into one on every call), and keep the answer of `main.me()` or
`get_first_node_in_group()` for the picture instead of asking again.

## Script profile

`tools/script_profile.gd` listens to the engine's own profiler during a benchmark ride and writes how long every script
function takes, `tools/script_profile_top.py FOLDER [self|total] [N] [filter]` lists them. The head of the first file shows
the two commands. Only the editor build of the engine can do it, and it slows the game by about a third: use it to find
out what costs time, not how much.

## Per-second lines

Off by default. Turn them on with any of:

- user arg `--perf` (`./swamp_rabbit_surfers.x86_64 -- --perf`)
- env `SRS_PERF=1`
- a file `perf_on` in the user dir. It is polled every 2 s, so it toggles a running game: `touch "$HOME/.local/share/godot/app_userdata/Swamp Rabbit Surfers/perf_on"` (remove it to stop).

## Watching it over SSH

```
D="$HOME/.local/share/godot/app_userdata/Swamp Rabbit Surfers"
tail -F "$D/logs/perf.log"                      # everything
tail -F "$D/logs/perf.log" | grep --line-buffered HITCH
tail -F "$D/logs/perf.log" | grep --line-buffered -E 'HITCH|GLB|PIPELINE|PRIMJUMP'
touch "$D/perf_on"                              # per-second PERF lines on, live
```

## Line formats

```
HEADER engine=.. renderer=.. driver=.. gpu=".." vendor=".." api=.. thread_model=.. quality=.. res_scale=.. window=WxH vsync=.. physics_hz=.. max_fps=.. os=.. cores=.. cmdline=".."
CONFIG t=..   (same fields again, once the world exists: quality and physics tick are known then)
HITCH t=<s> frame_ms= process_ms= physics_ms= gpu_ms= cpu_render_ms= spans={name:ms,..} span_sum_ms= slow_steps=[what:ms,..] pipe_new= draws= prims= cause=<guess> pos=<camera x,z>
PERF t=<s> fps= frame_ms_avg= frame_ms_p99= frame_ms_max= process_ms= physics_ms= gpu_ms= cpu_render_ms= draws= prims= objs= vram_mb= nodes= orphans= mem_mb= phys_active= pipe_total= tiles_built= tiles_queued= glbs_loaded= collider_tiles_on= spans_ms={name:ms per second,..} pos=
GLB t= instantiate|threaded_get ms= name= path=      (main-thread glb work over 8 ms)
PIPELINE t= compiled= total= pos=                    (the engine's pipeline compilation counters went up: a shader/pipeline compile happened; per-second mode)
PRIMJUMP t= prims= avg= draws= pos=                  (primitive count jumped 1.6x and 300k; per-second mode)
```

How to read a HITCH line:

- `frame_ms` is the time from the previous frame's start to this one's. The spans are everything measured inside it.
- `gpu_ms` close to `frame_ms`: investigate GPU pressure. `cpu_render_ms` high: investigate rendering preparation and culling. Small values for both and small spans suggest work outside the instrumented callbacks (driver, disk, engine or OS); pipeline counters help distinguish compilation activity. GPU timing can be delayed, so confirm with repeated samples or controlled ablations.
- Since b65, `process_ms` / `physics_ms` measure script callback phases using ordered boundary nodes. HITCH uses the completed frame; PERF uses per-frame means over the reporting interval. Native engine/driver work outside these callbacks is not included. Godot's TIME_PROCESS / TIME_PHYSICS_PROCESS monitors are rolling one-second maxima and must not be treated as individual frame timings.
- `cause=` is a heuristic label (gpu / render_cpu / script(top span) / pipeline_compile / other).
- GPU and CPU render times come from `viewport_set_measure_render_time`; the GPU number can lag one to two frames.
- Since b65, `pipe_sync_new` excludes background specialization and counts activity since the preceding frame. `pipe_specialization_new` is reported separately. A `pipeline_activity` heuristic is evidence to investigate, not proof that compilation blocked that frame.
- In the first minute of a launch (world build under the loading screen) hitches of seconds are normal.

Span names: `stream_plan` (stream() every 0.25 s; `plan_replan`, `plan_dt_stream`, `plan_detail_mm` are its parts), `stream_glbs`, `pump` (tile build steps; `slow_steps` names the item), `wb_late`, `lobbies`, `free_tile`, `glb`, `colliders`, `trimesh` (create_trimesh_shape, inside `colliders`), `crowd_census`, `crowd_agents`, `crowd_inst`, `traffic`, `trolley_cabs`, `wildlife`, `terrain`, and one span per heavy `_process` / `_physics_process` (`content`, `content_phys`, `env`, `weather`, `audio`, `music`, `hud`, `minimap`, `airport`, `events`, `player_phys`, `main`, `main_phys`, `interact`, `interact_phys`, `north_vista`, `zoo`). Nested spans are counted in both (`trimesh` in `colliders`, `glb` in `stream_glbs`), so do not add them up blindly.

Add a span to code: `PerfTelemetry.span_begin(&"x")` ... `PerfTelemetry.span_end(&"x")`, or `PerfTelemetry.add(&"x", usec)`.

## Benchmark

For release-engine comparisons with an explicitly following camera, use
`tools/build_perf_pack.py LABEL [--baseline]`, then stage the pack and engine on
the test host and run `SRS_PERF_PACK=LABEL tools/pop_bench.sh RUN QUALITY`.
`--baseline` uses the committed main/world/environment/display code and the
current diagnostic fixture. Capture idle, normal riding, fast travel and fixed
Main Street ablations. Reports include wall frame times, callback phases, GPU
and render CPU times, draw counts and separate pipeline counters. The camera is
validated against the rider every frame. `--no-ablations` skips the diagnostic
toggles; `--seconds=35` controls each moving phase.

For repeatable comparisons, freeze the game pack first, then use
`--repack /absolute/frozen/profile.pck` to replace only the fixture and telemetry.
Do not use `--baseline` after a version/cache change and assume its rebuilt assets
represent the old release. `--current-main` additionally replaces main.gd, for
isolated startup/interpolation experiments. Record which pack was used.
`--cars-only` waits for stationary streaming to settle and compares visible,
hidden, then restored moving/parked car visuals while traffic simulation continues.
`--bridge-only` captures the Main St bridge and Mary's approach.

The route manually moves the rider and disables its physics callback; an explicit
Camera3D follows every frame with interpolation off. This isolates world rendering,
streaming, and background simulation. It is not a complete player-physics benchmark.
Native gameplay and physical ride checks cover the actual player separately.

These tools use isolated project copies and user directories. The fixture exits
through the game's immediate Quit path after marking the report complete. The
runner accepts that expected SIGKILL only with a completed report; crashes or
timeouts before completion fail. Compare equivalent render sizes, VSync/caps,
quality, renderer and camera paths; record cold and warm runs separately.

Prepared city scenes are generated with
`godot --headless --path game --script ../tools/bake_prepared_city.gd -- --write`
before `tools/bake_launch_cache.py --write`. The 22 scenes preserve the reference
hero-massing geometry/collision while removing live mesh-array readbacks and
surface uploads. The release preflight verifies both source and output hashes.
Generated binary assets remain under the repository's existing asset-ignore policy.

```
# from the project
godot --path game -- --bench
# from an export (the `--` matters: everything after it is a user arg)
./swamp_rabbit_surfers.x86_64 -- --bench --quality=Low
```

It waits for the title, presses Continue with a throwaway in-memory save (noon, fall, free play), warms up for 8 s, then moves the rider along a fixed route by game time at 24.3 m/s (ebike sprint): Liberty Bridge / Falls Park, Main St, the Swamp Rabbit Trail to Unity Park, and north up the trail. The real `save.json`, `settings.json` and `renderer_override.cfg` are backed up first and restored at the end (also at the next launch if the bench was killed).

Options: `--bench=city` (default, 120 s, about 2.9 km, ends just past Unity Park), `--bench=north` (the whole 4 km route and back to Unity Park), `--bench-secs=N`, `--bench-speed=M`, `--bench-warmup=S`, `--hour=H`, `--bench-season=winter` (a new game begins in the season of the calendar), `--quality=Basic|Low|High|Ultra`.

Output: `user://logs/bench_<timestamp>.json` (settings header, fps average, 1 % and 0.1 % low, frame time percentiles and histogram, hitch counts at 50 and 100 ms, top 20 hitches with span breakdowns, per-subsystem average ms per frame and per second, max draw calls and primitives) and a `BENCH done ...` line in godot.log and perf.log. Per-second PERF lines are on during a bench.

## A/B runs

Engine args go before `--`, game args after it:

```
./swamp_rabbit_surfers.x86_64 --render-thread separate -- --bench             # threaded rendering
./swamp_rabbit_surfers.x86_64 --render-thread safe -- --bench                 # the default
./swamp_rabbit_surfers.x86_64 --rendering-method forward_plus -- --bench --quality=Ultra
./swamp_rabbit_surfers.x86_64 --rendering-method mobile -- --bench --quality=Ultra    # Ultra on the Mobile renderer
./swamp_rabbit_surfers.x86_64 --resolution 1280x720 -- --bench --quality=High
```

`--quality=` writes the tier for the run and puts the user's files back afterwards; it does not change the renderer by itself (Ultra normally runs Forward+ from `renderer_override.cfg`, so pass `--rendering-method` explicitly for a clean A/B). Compare the `header` of each JSON to be sure what ran. Weather and crowd randomness are not seeded, so compare runs by averages and hitch counts, not single frames.

## Mobile (phones)

A release APK has no readable user dir and the launcher activity drops intent extras, so args come from a system property: `adb shell setprop debug.srs.args "\"--bench --perf --bench-res=Auto --quality=Low\""` then `adb shell am start -n com.swamprabbitanalytics.surfers/com.godot.game.GodotAppLauncher` (`debug/user_args.gd` appends the property to the user args on Android). On Android PerfTelemetry also prints the `PERF`, `HEADER` and `CONFIG` lines to logcat (`adb logcat -G 16M` first; the default 256 KiB buffer overflows). `BENCH done` gives fps avg / 1 % low / hitch counts.

Mobile-only tuning lives behind `OS.has_feature("mobile")`. Steam Deck Basic/Low now also uses the mobile foliage tiers and half the mobile/Deck crowd and traffic budget. Device A/B flags: `--mob-noshadow`, `--mob-h=540`.
