# CHECKPOINT b33: Mac / Deck load deadlock (WorkerThreadPool starvation on the shader lock)

Symptom: on the Mac Mini (M1, Metal, 8 pool threads), Continue or `-- --bench-shots` often hung for good during
`main.begin`, right after the "CONTENT bus stops" log line. Forward+ and Mobile were both affected. Linux headless never
hangs because it loads synchronously (`_resource_threads()` is false when headless).

**Players are affected now.** The published 2.11.0 (the `build/b32-release` macOS template with the 2.11.0 content pack
swapped in for the launcher pack) hung in 2 of 3 cold boots on the Mac, with the same stacks. The third loaded in
39.6 s. Any machine with an 8-thread pool runs the same code path: Steam Deck (4c/8t), 8-core Linux desktops, and
Android phones (not headless, so threaded loads are on).

## Root cause

The world builder issues about 1,200 `ResourceLoader.load_threaded_request` calls while it boots: tile-cache meshes,
MultiMesh source glbs (trees and props), downtown tile glbs, landmark glbs and their LOD1s, and audio. Before this fix
nothing limited them. 30 to 70 were in flight at once (`max_fly` in the run table). Each load task runs on a
WorkerThreadPool thread. While it parses a material, it sets properties on a `BaseMaterial3D`. That triggers the
material's shader update and goes into the RD material storage, which takes a renderer `recursive_mutex`. A thread that
compiles a new shader variant while holding that mutex then waits for WorkerThreadPool work (the compile group). If
the other 7 pool threads are all load tasks blocked on that same mutex, no thread is left to run the work the holder is
waiting for. The holder never releases the lock. The main thread's next renderer call (from GDScript) blocks on the same
lock, and the game freezes.

Raising the pool to 32 threads hid this: there were always free threads. That setting was reverted because
project.godot is hashed into the updater ABI boundary.

### Sample evidence (`sample <pid> 5`, Godot 4.7.2 official macOS, load address 0x102ad8000)

The official binary is stripped, so the frames are offsets. The labels below are inferred from shared offsets: the same
frames appear under the pool thread entry point and under the property-set path of the binary resource loader. Every
hang sample had the same shape (3 of 3 baseline runs, the previous agent's 3 samples, the 2.11.0 release hangs, and the
ungated negative control):

```
WorkerThread x7:  thread_start > 0x66101ac (pool thread) > 0x4ddf9a0 (pool _process_task) > 0x49dce20 (load task)
                  > 0x49db0d0 > 0x49cf8ac > 0x49db0d0 (nested dependency load) > 0x49c1c04 > 0x49be4f0 (set property)
                  > 0x4d8f5b4 (MethodBind call) > 0x4d7c248 > 0x3229c30 > 0x322a204 (material setter)
                  > 0x3b015b4 (shader update) > 0x417f03c (RenderingServer) > 0x431e8d0 (material storage)
                  > 0x4276510 > std::recursive_mutex::lock          <- blocked
WorkerThread x1:  ... same path ... > 0x431e8d0 > 0x4276564 > 0x42754f0 > 0x4de2498 (pool wait)
                  > std::condition_variable::wait                    <- holds the mutex and waits for pool work
Main thread:      GDScript 0x65f712c > 0xbdb42c > 0xd0a8b8 (RenderingServer method) > 0x4178764 > 0x417a698
                  > 0x3faefb0 > 0x3fa3d80 > 0x43cc194 > 0x43766fc > 0x4327ce8 > std::recursive_mutex::lock   <- blocked
```

`0x4276510` and `0x4276564` are in the same function: it locks, then calls into the wait. `0x4de2498` is in the
WorkerThreadPool code, next to `_process_task`. In the previous agent's sample the main thread was inside Terrain3D
(libterrain) when it reached the same lock, so the main-thread caller varies. Raw samples are on the Mac in
`~/projects/srs-dl/runs/{base_fp_*,f_ungated8_1,rel_fp_*}/hang*.sample.txt` and
`/tmp/Godot_2026-10-03_2033*.sample.txt`.

Ruled out:
- `_pre_inst` and `--b32-off` (previous agent).
- The terrain worker (previous agent).
- Our own pool tasks (tile mesh, MultiMesh fill, forest, far tiles, terrain regions, aerial). These are pure compute
  and none appear in the stacks.
- `Thread.new` users (road_guidance, updater). These are compute or IO with no renderer calls.

## Fix: `game/world/load_gate.gd` (new)

One static gate for every threaded resource load and every scene-instantiate task. It has the same shape as the
ResourceLoader calls:

- `request(path, hint, sub_threads, cache_mode)`: passes the request to ResourceLoader only while fewer than `cap()`
  loads or tasks are in flight. Otherwise it queues the path.
- `status(path)`: returns `THREAD_LOAD_IN_PROGRESS` while the path is queued. Otherwise it passes through.
- `fetch(path)`: returns the result of `load_threaded_get`. A path that is still queued loads synchronously on the
  main thread instead, so the caller still gets its resource. That is safe: the main thread is not a pool thread, and
  the pool keeps free threads.
- `room()` / `track(task_id)`: a WorkerThreadPool task that instantiates a PackedScene builds materials too, so it
  takes a slot.
- `pump()` runs on every `SceneTree.process_frame` (hooked on first use) and on every status call for a queued path. It
  retires finished loads and tasks, and dispatches queued requests in FIFO order.
- `cap()`: `clamp((pool threads - 2) / 2, 1, 3)`. That gives 3 on an 8-thread pool (5 always free), 2 on 6, 1 on 4.
  `SRS_LOAD_CAP` overrides it, for diagnostics only.
- Safety net: if loads are in flight and none finishes for 12 s (main-thread hitches excluded), the gate logs
  `LOADGATE stall ...` and runs one load at a time from then on. A real deadlock also blocks the main thread, so the cap
  is the actual fix. The safety net only covers a slow starvation. It never fired in any run.
- `Bench` prints `BENCH load_gate cap=N {requests, queued, max_fly, sync_fallback, stalls}` after `BENCH loaded`.

Call sites:
- `world/world_builder.gd`: a `const LoadGate = preload(...)` line. Every `ResourceLoader.load_threaded_request` /
  `load_threaded_get_status` / `load_threaded_get` now goes through `LoadGate.request/status/fetch`. That covers 23
  sites, including the tile cache, `_mm_prefetch` / `_mm_ready`, `_pre_inst_ready`, the downtown prefetch,
  `_dt_ready`, `_dt_scene`, `_dt_far_ready` and `_stream_glbs`.
- `_pre_inst_ready` starts its `_inst_job` only when `LoadGate.room()` allows, and registers it with `LoadGate.track`.
  A LOADED scene with no free slot stays with the loader until a slot frees up.
- `audio/audio.gd`: the stream warmer uses the gate. It only starts a warm load when the gate has room, so world loads
  go first. (The warmer is skipped on Linux.)
- `debug/bench.gd`: the stats line.
- `game/project.godot`: unchanged.

The b32 behaviour is unchanged. The same paths are still prefetched, held and instantiated off-tree. The only change is
that the loads queue in front of the pool instead of filling it.

## Runs (Mac Mini M1, Metal, default 8-thread pool unless noted, cold isolated user dir, `tools/mac_load_loop.zsh`)

| set | renderer | build | result | load time |
|---|---|---|---|---|
| base_fp_1..3 | Forward+ | current tree, no gate | **3/3 hung** (sampled) | n/a |
| gate_fp_1..4 | Forward+ | gate, cap 3 | 4/4 loaded | 38.2 to 38.9 s |
| gate3_seed_1..2 / b32t_seed_1..2 | Forward+ | gate vs. no gate + 32 threads, shader cache seeded | 2/2 and 2/2 | 36.1 s vs. 35.6 to 36.0 s |
| v_fp_1..8 | Forward+ | gate | **8/8 loaded** | 38.1 to 38.5 s |
| v_mob_1..4 | Mobile | gate | **4/4 loaded** | 38.1 to 39.0 s |
| full_fp, full_mob (2 boots each: cold, then warm tile cache, all 12 shots) | both | gate | 4/4 loaded, shots done | cold 38.4 / 38.3 s, warm 9.2 / 9.2 s |
| b32t_warm (cold, warm) | Forward+ | no gate + 32 threads | 2/2 | cold 37.9 s, warm 8.9 s |
| f_fp_1..4, f_mob_1..2 (final code, tree resynced) | both | gate | **6/6 loaded** | 13.2 to 13.8 s |
| f_b32t_1..2 | Forward+ | no gate + 32 threads (same tree) | 2/2 | 13.2 to 13.5 s |
| f_ungated8_1 | Forward+ | no gate (`SRS_LOAD_CAP=999`), 8 threads | **hung** (same stacks) | n/a |
| rel_fp_1..3 | Forward+ | **published 2.11.0** | **2/3 hung**, 1 loaded | 39.6 s |

Totals with the gate on the default pool: 20 of 20 Forward+ boots and 8 of 8 Mobile boots loaded, with 0 stalls. The
gate's cost matches the 32-thread configuration within noise (cold 13.4 vs. 13.35 s, warm 9.2 vs. 8.9 s). The cold time
fell from about 38 s to about 13 s between sets because the tree was resynced with other agents' work (a
build/launch cache change). Compare times only within one set. The earlier "~13 s with 32 threads" figure was taken on
a warm or seeded configuration.

Linux (headless, `XDG_DATA_HOME=$(mktemp -d)`, timeout): a 600-frame boot (`--quit-after 600`) exited 0 with no script
errors. `check_b33_geometry` PASS, `check_b33_guide` OK (0 fails), `check_b33_missions` 90/0 PASS,
`check_b33_deck_ui` 150/0 PASS. A headless gate unit test (12 requests, cap 3, then a fetch) drained in 5 frames.

## Follow-ups

- **Ship it**: 2.11.0 players on Mac (and very likely Deck and Android) can hang on Continue, and could also hang
  mid-ride, since streaming uses the same loads. The fix is GDScript only, so it fits a content update and needs no
  new installer.
- If a hang is ever reported again, look for `LOADGATE stall` and the `BENCH load_gate` line in the log. Lower the cap
  with `SRS_LOAD_CAP=1` to test.
- Mac working copy: `~/projects/srs-dl` (an APFS clone of srs-b33 synced from this tree, plus `dl_run.zsh` and
  `runs/`). The 2.11.0 app is copied at `~/projects/srs-dl/rel211.app`, and the 2.11.0 content pack at
  `~/projects/srs-dl/rel211-content.pck`.
