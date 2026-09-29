# Performance telemetry and benchmark

Two autoloads (`game/project.godot`): `PerfTelemetry` (`game/debug/perf_telemetry.gd`) and `Bench` (`game/debug/bench.gd`).

## What is always on

A HITCH line for every frame that takes 50 ms or more. It goes to `user://logs/perf.log` and to godot.log. The log is flushed after every line. The previous run is kept as `perf.prev.log`.

User dir on Linux: `~/.local/share/godot/app_userdata/Swamp Rabbit Surfers/`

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
- `gpu_ms` close to `frame_ms`: GPU bound. `cpu_render_ms` high: the render thread's CPU side (draw calls, culling). Small values for both and small spans: the stall is outside the game code (pipeline compile, driver, disk, GC, the OS); `pipe_new` above 0 points at a shader compile.
- `process_ms` / `physics_ms` are the engine's TIME_PROCESS / TIME_PHYSICS_PROCESS of the last completed frame (all scripts and the physics step).
- `cause=` is a heuristic label (gpu / render_cpu / script(top span) / pipeline_compile / other).
- GPU and CPU render times come from `viewport_set_measure_render_time`; the GPU number can lag one to two frames.
- In the first minute of a launch (world build under the loading screen) hitches of seconds are normal.

Span names: `stream_plan` (stream() every 0.25 s; `plan_replan`, `plan_dt_stream`, `plan_detail_mm` are its parts), `stream_glbs`, `pump` (tile build steps; `slow_steps` names the item), `wb_late`, `lobbies`, `free_tile`, `glb`, `colliders`, `trimesh` (create_trimesh_shape, inside `colliders`), `crowd_census`, `crowd_agents`, `crowd_inst`, `traffic`, `trolley_cabs`, `wildlife`, `terrain`, and one span per heavy `_process` / `_physics_process` (`content`, `content_phys`, `env`, `weather`, `audio`, `music`, `hud`, `minimap`, `airport`, `events`, `player_phys`, `main`, `main_phys`, `interact`, `interact_phys`, `north_vista`, `zoo`). Nested spans are counted in both (`trimesh` in `colliders`, `glb` in `stream_glbs`), so do not add them up blindly.

Add a span to code: `PerfTelemetry.span_begin(&"x")` ... `PerfTelemetry.span_end(&"x")`, or `PerfTelemetry.add(&"x", usec)`.

## Benchmark

```
# from the project
godot --path game -- --bench
# from an export (the `--` matters: everything after it is a user arg)
./swamp_rabbit_surfers.x86_64 -- --bench --quality=Low
```

It waits for the title, presses Continue with a throwaway in-memory save (noon, fall, free play), warms up for 8 s, then moves the rider along a fixed route by game time at 24.3 m/s (ebike sprint): Liberty Bridge / Falls Park, Main St, the Swamp Rabbit Trail to Unity Park, and north up the trail. The real `save.json`, `settings.json` and `renderer_override.cfg` are backed up first and restored at the end (also at the next launch if the bench was killed).

Options: `--bench=city` (default, 120 s, about 2.9 km, ends just past Unity Park), `--bench=north` (the whole 4 km route and back to Unity Park), `--bench-secs=N`, `--bench-speed=M`, `--bench-warmup=S`, `--hour=H`, `--quality=Low|Medium|High|Ultra`.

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

Mobile-only tuning lives behind `OS.has_feature("mobile")`: `env.gd` (`MOBILE_*` consts: quality forced to Low, one 40 m shadow cascade in a 1024 atlas with the hard filter, moon shadow off, `max_fps` 60, sky radiance 32, mesh LOD threshold 12 px, fog x3.5, 3D height 600 px), `world_builder.gd` (`TIERS.Mobile`, `FOREST_TIERS.Mobile`, `FOREST_TILE_CAP.Mobile`, building / house / prop ranges x0.5), `crowd.gd` (`MOBILE_SCALE` 0.6 of Low's crowd, traffic). Device A/B flags: `--mob-noshadow`, `--mob-h=540`.
