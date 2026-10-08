# b40 TIMING: trustworthy A/B timings on the rebooted Mac (2026-10-07)

Measure only: no game code changed, nothing committed. Raw data (bench JSONs, godot logs, batch scripts) is in
`/mnt/data_pool/srs-scratch/b40/timing/mac/`.

## Machine and method

- Mac Mini M1, Metal, Mobile renderer, display 1920x1080 at 60 Hz. Rebooted ~17:12 PT (20:12 ET). The first run started after 5 min,
  once ANECompilerService had calmed down. All runs were between 17:17 and 20:18 PT, so uptime was 5 min to 3 h 05.
- **Swap:** 0 MB up to 18:22 PT (batches 1-4: canopy bench + poses). From 18:42 it was 280-390 MB used, left over from POLISH2's still
  session in between. `memory_pressure` still said 76-77 % free, so the swap was idle, not paging. Load average (1 min) was 1.4-3.3 for
  every measured run (4.1 for one warm-up). Each table row gives uptime / load / swap at its start.
- The tree is HEAD 639b115 (2.19.0, clean working tree) in an APFS clone, `~/srs-b40-timing/repo`, imported once.
- Every run used a **warm seeded user dir**. A full warm-up bench run was saved as the seed, with shader cache + tile caches, one seed
  per tier. Each run started from a fresh copy of its seed, and the player's own user dir was moved aside and restored
  (`~/srs-b40-timing/run.sh`, the same pattern as CANOPY's `run.sh`).
- **vsync:** the game ships with vsync on. Rebooted, the M1 holds 60 fps on the city bench, so every vsync-on run lands at p50 16.7 ms
  and hides any GPU difference (batch 1 below). All the other runs had vsync off, through a `game/override.cfg` in the Mac clone only
  (`window/vsync/vsync_mode=0`), or `--disable-vsync` for the release apps.
- Bench = `--bench` city route (Liberty Bridge, Main St, SRT to Unity, Hampton Station), 120 s at 24.3 m/s, `--fullscreen`,
  `--bench-res=1080p` (scale 1.0 at 1920x1080).
- Metal returns 0 for the measured GPU time, so all numbers are CPU-side frame times. With vsync off, that is the real frame period.

## 1. Canopy vs old leaf cards

### Bench city, High, 1080p

| run | fps | avg ms | p50 | p95 | p99 | >33 / >50 / >100 | max prims | up / load / swap |
|---|---:|---:|---:|---:|---:|---|---:|---|
| vsync on, off1 | 58.5 | 17.08 | 16.65 | 18.92 | 37.4 | 143 / 9 / 2 | 2.95 M | 10 min / 2.21 / 0 |
| vsync on, on1 | 58.4 | 17.13 | 16.66 | 19.03 | 38.4 | 151 / 12 / 1 | 3.00 M | 13 min / 1.83 / 0 |
| off2 | 88.5 | 11.30 | 11.40 | 19.21 | 34.6 | 132 / 18 / 2 | 3.09 M | 18 min / 1.40 / 0 |
| **on2** | 94.8 | 10.55 | 11.06 | 16.05 | 32.7 | 102 / 14 / 2 | 3.00 M | 20 min / 2.61 / 0 |
| off3 | 92.6 | 10.80 | 11.49 | 16.18 | 32.8 | 97 / 15 / 1 | 3.00 M | 23 min / 2.13 / 0 |
| **on3** | 94.4 | 10.60 | 11.13 | 16.14 | 31.8 | 87 / 8 / 1 | 3.12 M | 25 min / 2.31 / 0 |

### Bench city, Low, 1080p (vsync off)

| run | fps | avg ms | p50 | p95 | p99 | >33 / >50 / >100 | max prims | up / load / swap |
|---|---:|---:|---:|---:|---:|---|---:|---|
| off1 | 77.7 | 12.86 | 12.25 | 19.71 | 30.5 | 64 / 3 / 0 | 2.21 M | 36 min / 1.67 / 0 |
| **on1** | 79.9 | 12.52 | 11.87 | 19.38 | 29.3 | 53 / 4 / 0 | 2.24 M | 38 min / 1.69 / 0 |
| off2 | 76.7 | 13.04 | 12.40 | 20.03 | 31.3 | 68 / 5 / 0 | 2.22 M | 41 min / 1.55 / 0 |
| **on2** | 78.6 | 12.72 | 12.20 | 19.41 | 29.7 | 50 / 1 / 0 | 2.24 M | 43 min / 1.76 / 0 |

### Still poses (`gpu_b40_canopy.gd` copy with `--quality`, `--scale` and vsync off; median of 240 frames at 1920x1080)

Columns: frame ms with the canopy off and on, the difference, the cost of every tree / grass MultiMesh (frame minus frame with the
`nature_*` MultiMeshes hidden) with the canopy off and on, and draws.

High (up 57 min-1 h 10, load 1.5-2.3, swap 0):

| pose | off ms | on ms | on - off | foliage share off | foliage share on | draws |
|---|---:|---:|---:|---:|---:|---:|
| falls_lawn | 11.57 | 11.43 | -0.14 | 1.06 | 0.80 | 1670 |
| falls_drone | 12.51 | 12.78 | +0.27 | 0.03 | 0.46 | 2277 |
| main_smain | 12.43 | 12.05 | -0.38 | 1.11 | 0.82 | 1748 |
| main_dt1 | 10.81 | 10.64 | -0.17 | 0.01 | 0.23 | 1235 |
| river_st | 8.45 | 8.15 | -0.30 | 0.54 | 0.24 | 1082 |
| unity_lawn | 8.76 | 8.53 | -0.23 | 1.18 | 0.85 | 958 |
| unity_srt | 8.65 | 8.50 | -0.15 | 0.85 | 0.57 | 881 |
| unity_aerial | 9.63 | 9.43 | -0.20 | -0.35 | -0.70 | 910 |

Low: the canopy is -0.2 ms on the 8-pose sum (96.1 -> 94.3 ms). The Low still frames are noisy (p90 20-22 ms at 4 poses; see the Low
note under item 4), so the per-pose Low numbers are not reliable. Data: `pose_lo_{off,on}.json`.

Fill check, High, canopy on, 3D scale 0.5 (a quarter of the pixels): Falls / Main poses 11.0-11.9 ms against 11.4-12.8 at scale 1.0.
Unity poses 5.5-6.2 against 8.5-9.4.

**Verdict:** the canopy is not slower, and it is slightly faster:
- High bench: p50 11.1 vs 11.45 ms, fps 94.6 vs 90.6. Its p95 and hitch counts are a little better.
- Low bench: p50 12.0 vs 12.3 ms.
- Still poses: -0.15 to -0.4 ms.

**The claim that it removes "about half the b39 1080p frame" is false.** That b39 number came from the swapping Mac. On a healthy M1 all
foliage costs at most ~1.2 ms of an 8-13 ms frame, ps2 or canopy. The downtown frame is not fill-bound: quartering the pixels saves
<1 ms at Falls / Main St. It is draw / CPU-bound (1,200-2,300 draws). Only the open Unity views are partly fill-bound. Deck / Android
(tile GPUs, where discard is costlier) may gain more; not measured.

## 2. Festivals (`tools/render_b40_events.gd`: 150-frame mean at the timing camera, event on vs the same camera on a plain March day; 1280x800, vsync off)

Two full runs per tier, both shown as run1 / run2. Delta = mean(on) - mean(off). High: up 1 h 30-1 h 40, load 1.4-2.2, swap 364-388 MB idle.

| High | on ms | off ms | **delta** | p95 on / off | draws on / off | prims on / off |
|---|---|---|---:|---|---|---|
| Saturday Market | 12.10 / 11.74 | 11.46 / 11.32 | **+0.5** | 16.0 / 15.6 | 1770 / 1792 | 1.89 / 1.83 M |
| Artisphere | 13.55 / 13.74 | 10.57 / 9.97 | **+3.4** | 17.3 / 14.1 | 1305 / 1248 | 2.22 / 2.05 M |
| Fall for Greenville | 14.68 / 14.69 | 12.08 / 11.97 | **+2.7** | 18.7 / 15.2 | 1392 / 1245 | 3.74 / 2.55 M |
| FFG night | 14.49 / 14.27 | 11.56 / 11.53 | **+2.8** | 18.6 / 15.3 | 1308 / 1249 | 3.93 / 2.89 M |
| Christmas Parade | 12.93 / 12.30 | 9.90 / 9.88 | **+2.7** | 16.8 / 14.0 | 1074 / 1024 | 2.64 / 1.89 M |
| Mary's trick parade (bike / skates) | 9.17 / 8.94, 7.74 / 7.73 | - | - | 11.6, 8.5 | 1027, 1039 | 3.0 M |

| Low | on ms | off ms | **delta** | p95 on / off | draws on / off | prims on / off |
|---|---|---|---:|---|---|---|
| Saturday Market | 12.61 / 12.49 | 11.69 / 11.49 | **+1.0** | 16.6 / 15.3 | 1188 / 1132 | 1.36 / 1.28 M |
| Artisphere | 11.58 / 11.47 | 9.69 / 9.56 | **+1.9** | 16.6 / 14.4 | 852 / 799 | 1.90 / 1.73 M |
| Fall for Greenville | 14.03 / 14.25 | 11.09 / 10.65 | **+3.3** | 19.9 / 16.0 | 949 / 863 | 2.87 / 1.79 M |
| FFG night | 12.89 / 12.99 | 12.01 / 11.95 | **+1.0** | 17.9 / 16.4 | 786 / 733 | 2.21 / 1.62 M |
| Christmas Parade | 11.40 / 11.38 | 11.62 / 11.45 | **-0.1** | 16.9 / 16.1 | 539 / 630 | 1.61 / 1.53 M |
| Mary's trick parade (bike / skates) | 10.44 / 9.81, 6.12 / 6.04 | - | - | 14.8, 6.5 | 728, 768 | 1.9 M |

**Verdict:**
- Every festival costs 0.5-3.4 ms per frame on the M1, and the two runs agree within 0.6 ms. The worst are Artisphere (+3.4 High) and
  Fall for Greenville (+2.7 High, +3.3 Low). That is a ~25-30 % heavier frame, but still 68-75 fps at 1280x800.
- The old +13-22 ms Mac delta is gone: FESTPERF's CPU fixes plus a healthy Mac.
- FFG's extra primitives (+1.1-1.2 M) are the likely remaining cost. The Christmas Parade on Low costs nothing (the band HLOD works).
- The Deck is still unmeasured: on a 2-3x slower CPU and a tile GPU, FFG / Artisphere are the ones to check.
- The plain-day "off" is a March date, so the trees have spring colour instead of fall: a small confound, the same for every event.

## 3. SRT ride at speed (`tools/check_b40_srt_stream.gd --realtime --speed=30 --secs=150`, Unity Park north, 4.5 km, fullscreen 1080p, vsync off)

"off" = `--b40-stream-off --no-srt-layer`. No screenshots this time.

| run | frames | trail-missing frames | trees-missing frames | p50 ms | p95 | p99 | >33 / >50 / >100 | up / load / swap |
|---|---:|---:|---:|---:|---:|---:|---|---|
| High on1 | 16,077 | 0 | 0 | 9.75 | 13.45 | 18.43 | 50 / 2 / 0 | 1 h 50 / 1.89 / 332 MB |
| High off1 | 16,032 | 0 | 0 | 9.84 | 13.46 | 18.56 | 41 / 1 / 0 | 1 h 53 / 1.87 / 332 MB |
| High on2 | 16,114 | 0 | 0 | 9.71 | 13.47 | 18.14 | 36 / 1 / 0 | 1 h 56 / 2.33 / 332 MB |
| High off2 | 16,239 | 0 | 0 | 9.70 | 13.35 | 18.12 | 41 / 1 / 0 | 1 h 59 / 2.12 / 332 MB |
| Low on1 | 14,443 | 0 | 0 | 10.14 | 15.74 | 18.67 | 38 / 2 / 0 | 2 h 16 / 2.05 / 335 MB |
| Low off1 | 13,602 | 0 | 0 | 10.75 | 15.28 | 17.93 | 33 / 1 / 0 | 2 h 19 / 2.25 / 335 MB |

Bench city with the ROBUST stream ordering off (`--b40-stream-off` only):
- High: p50 10.99, fps 95.1, 91 / 7 / 2 hitches. On (on2 / on3): p50 11.1, 87-102 hitches.
- Low: p50 12.28, 67 / 5 / 0 hitches. On, same session: 12.25, 57 / 5 / 0.

**Verdict:** the streaming fix costs nothing: p50, p99 and hitch counts match within noise on both tiers. On a healthy M1, though, the
old code did not miss either. At 30 m/s it kept up (0 missing frames in both modes), and ~100 fps and 0 frames over 100 ms is a smooth
ride at speed. So the misses ROBUST measured on the Mac earlier (1,262 trail-missing frames) came from the swapping Mac's ~10 fps. The
fix is cheap insurance for slow machines (its headless slow-CPU model at 30 fps still shows the benefit). It does not change anything
on a healthy desktop.

## 4. 2.19 vs 2.18 baseline

Both shipped content packs (`build/b39-release/content/macos-content.pck` = 2.18.0, `build/b40-release/content/` = 2.19.0) ran inside
copies of the 2.19 macOS release app (the same 4.7.2 release template; the template refuses `--main-pack`, so each copy got the
content pck as its bundled pck). Each version had its own warm seed. High and Low, 1080p, `--disable-vsync`. These are release-build
numbers, so they are a bit faster than the editor-binary runs above.

| run | fps | avg ms | p50 | p95 | p99 | >33 / >50 / >100 | crowd_inst ms/frame | up / load / swap |
|---|---:|---:|---:|---:|---:|---|---:|---|
| 2.18 High #1 | 96.0 | 10.41 | 10.77 | 15.62 | 20.6 | 24 / 11 / 7 | 0.040 | 2 h 34 / 3.30 / 287 MB |
| 2.19 High #1 | 100.0 | 10.00 | 10.24 | 14.93 | **30.7** | **80** / 17 / 6 | 0.159 | 2 h 36 / 2.52 / 287 MB |
| 2.18 High #2 | 97.3 | 10.28 | 10.87 | 15.62 | 19.0 | 5 / 3 / 0 | 0.039 | 2 h 39 / 2.43 / 287 MB |
| 2.19 High #2 | 102.7 | 9.74 | 10.08 | 14.68 | **29.4** | **66** / 6 / 0 | 0.148 | 2 h 41 / 2.41 / 287 MB |
| 2.18 Low | 78.7 | 12.70 | 12.16 | 18.93 | 23.1 | 17 / 1 / 0 | 0.036 | 3 h 01 / 2.22 / 279 MB |
| 2.19 Low | 77.5 | 12.91 | 12.28 | 19.68 | **29.0** | **64** / 1 / 0 | 0.119 | 3 h 03 / 2.51 / 279 MB |

**Verdict:** 2.19's steady frame is ~4-6 % faster on High (p50 10.2 vs 10.8 ms) and the same on Low. But it has a **hitch regression**:
3-4x more frames over 33 ms (66-80 vs 5-24 High, 64 vs 17 Low), and p99 29-31 ms vs 19-23.

### Regression: crowd riders built with the CHAR kit (b40), 20-36 ms frames in bursts

- In 2.19, 54 of the High hitches per run are `span:crowd_inst`, with crowd_inst at **20-36 ms in a single frame**. They come in bursts:
  t = 24-31 s, 49-53 s, 58-63 s on the bench. 2.18 has none; its crowd_inst averages
  0.04 ms/frame against 0.15 in 2.19.
- Confirmed by the kit's own flag (editor binary, High, same seed):

  | run | fps | avg ms | p50 | p99 | >33 / >50 / >100 | crowd_inst hitches | up / load / swap |
  |---|---:|---:|---:|---:|---|---:|---|
  | `--no-char-kit` #1 | 90.2 | 11.08 | 11.73 | 26.3 | 46 / 5 / 3 | 0 | 2 h 48 / 1.42 / 287 MB |
  | kit on (shipped) | 94.8 | 10.54 | 11.16 | 32.5 | 100 / 9 / 1 | 67 | 2 h 51 / 2.17 / 287 MB |
  | `--no-char-kit` #2 | 90.1 | 11.10 | 11.72 | 24.4 | 48 / 6 / 1 | 0 | 2 h 53 / 2.62 / 287 MB |

- **Suspected cause:** `game/crowd/crowd.gd` `_rider()` (new in b40) calls `KIT.crowd_rider()` (`game/content/char_kit.gd:296`) for
  every crowd rider. For both LODs, that instantiates the whole `rider_wardrobe_<male|female>` scene (every garment, hair and face)
  and runs `build()`, which strips it down and tints the materials, on the main thread inside the crowd's budgeted build. One rider
  costs ~20-27 ms, so the crowd's existing "one build per step, stop after 3 ms" guard (b39) can't split it.
  - The kit bodies are cheaper to draw: the steady frame is ~0.55 ms faster with the kit on.
  - Possible fixes (CHAR / main to choose):
    - Cache the built rider per (body, outfit, face, hair) and duplicate it with per-instance tint uniforms.
    - Or pre-build a small pool under the loading screen.
    - Or build on a worker / across frames.
  - On the Deck's slower CPU, each of these hitches will be roughly 40-70 ms.

### Not a regression, but worth knowing: Low is slower than High on the M1

- Low runs at p50 12.2 ms against High's 10.8 (release) or 11.1 (editor), in both 2.18 and 2.19.
- The streaming pump costs 5.1-5.6 ms/frame on Low against 1.3-1.7 on High.
- It isn't ROBUST's ordering: with `--b40-stream-off`, Low is the same.
- It isn't new: 2.18 Low pump is 5.45 ms.
- Low's still poses are also noisy (p90 20-22 ms), so the Low queue seems to keep the pump busy even with the camera still. Worth a look
  for the Deck / Android, where the pump's ms are 2-3x longer. Not investigated further (measure-only brief).

## Other observations

- Even warm runs had 3-4 `pipeline_compile` hitches of 90-160 ms each (editor binary, seeded shader cache).
- One `interact_phys` / `ix_field` spike of 45 ms in one run.
- The 2.19 release has 13 `script(traffic)` hitches in one of its two High runs (1.2 s total); the other run has none. Probably noise;
  watch it.

## Mac state left behind

- `~/srs-b40-timing/` holds the repo clone with `game/override.cfg` (vsync off; clone only), the seeds, the batch scripts and `out/`.
  The release app copies and packs are deleted.
- Delete `~/srs-b40-timing/` when b40 closes. The player's user dir was restored after every run.
- Lock released.
