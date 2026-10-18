# b65 — Three-arch Main Street bridge and frame pacing

Version 2.37.0, Android 57, native ABI 4, Godot 4.8 beta 1.

Main Street now crosses the Reedy on three masonry barrel vaults, with two solid
piers between the river and bank trails. Each opening has its own stone ring and
keystones; sidewalks, asphalt deck, balustrades, and collision remain continuous.
The authored path samples retain at least 4.35 m of headroom, Mary's standing
point has 5.27 m, both bank rides pass beneath the bridge, and the deck ride and
traffic ground remain at street level. The smoke geometry module asserts the
three openings, two piers, and path clearance.

City activation shares the frame budget with planning and spreads detailed
building activation over maintenance calls, retaining the coarse building until
the detail set is ready. Twenty-two prepared hero-massing scenes move the existing
mesh cleanup and replacement uploads out of gameplay. Oversized parking triangles
yield between bounded pieces while retaining their island cuts, world UVs, and
18 mm terrain-fit error limit. Four launch-cache tiers are rebuilt for this source.

The environment is configured before city meshes load, so pipeline preparation
sees the final rendering features. Warm-up always draws at least one batch after
collection/setup, with a separate three-second drawing budget. Ultra uses two
240 m shadow cascades, four 0.8 m GI cascades, and incremental sky reflection
updates. Steam Deck's existing overrides remain. Selected world textures already
use Godot 4.8 mip streaming with a 512 MiB desktop / 256 MiB mobile budget;
this release does not claim to introduce texture streaming.

The display menu offers persistent 60/90/120 FPS limits. Auto resolution targets
the lesser of the selected cap and VSync monitor refresh, and requires sustained
GPU pressure before reducing scale. GPU capture is requested only by profiling
or adaptive resolution. All tiers interpolate simulation for smoother presentation;
the static world opts out. Native Pop!_OS display checks exercise the menu signals,
persistence, monitor refresh, simulation rates, and adaptive capture lifecycle.

Telemetry measures callback phases instead of mislabeling Godot's rolling maximum
monitors as individual frames. Pipeline counters are sampled once per frame, with
background specialization separated from other activity. These remain diagnostic
heuristics, not proof of a particular stall's cause.

Release-engine fixtures use isolated user/cache directories and validate their
following camera. Their route disables player physics and measures rendering,
streaming, and other simulation. The earlier b64 M1 moving-view claim used a
stationary camera and is retracted in that checkpoint. Linux tests use the RTX
5060 / Ryzen 9900X on Pop!_OS at native 2560×1080, VSync off, cap 120. M1 tests use
native Metal Low at 1280×800. Experimental separate rendering was measured but
is not enabled by default.

The stationary RTX car ablation leaves traffic simulation active (58 cars,
156 parked batches). Visible / hidden / restored phases measured 64.1 / 63.2 /
60.5 FPS, with 7.31 / 7.30 / 7.40 ms mean GPU time. There is no useful gain from
hiding cars at this location. Background world activation and moving traffic
still vary between phases, so this is evidence against a large car-rendering
bottleneck here, not a universal upper bound on car cost. No car detail is removed.

Before tuning, native RTX High averaged 100.3 FPS on the moving route versus
55.2 FPS for Ultra. Removing Ultra shadows at the fixed Main St view improved
61.0 to 76.0 FPS; half resolution reached 74.8. These controlled toggles support
prioritizing rendering effects over blind mesh simplification. The separate
render-thread experiment improved the moving baseline to 60.4 FPS, but Godot
explicitly marks that mode experimental. These are single-run diagnostics,
not guaranteed minimum frame rates.

Final release-engine route results (average FPS / p99 wall-frame ms):

| Hardware / tier | Normal ride before → after | Fast route before → after |
| --- | --- | --- |
| RTX 5060 Ultra, 2560×1080 | 55.2 / 26.65 → 59.9 / 23.00 | 55.3 / 27.51 → 63.7 / 22.84 |
| RTX 5060 High, 2560×1080 | 100.3 / 15.47 → 97.8 / 14.57 | 107.4 / 14.47 → 104.7 / 14.35 |
| Apple M1 Low, 1280×800 | 108.8 / 14.92 → 109.7 / 14.20 | 111.1 / 16.88 → 111.8 / 15.85 |

All final moving phases had zero frames over 100 ms; normal rides had zero over
33.3 ms. Ultra fast travel had two frames over 33.3 ms (maximum 33.79 ms), and
M1 fast travel had one (74.10 ms). High throughput is effectively unchanged
within run variation, with a slightly better tail; this is not a blanket FPS
increase on every tier. Ultra's normal-route mean GPU time fell 8.11 → 7.01 ms.
Loading, screenshot readbacks, and destination preparation are outside measured
phases. The tested route cannot establish hitch-free traversal everywhere.

Validation: **SMOKE SUITE PASS: 21 modules in 278 s**
(`build/smoke/20261017-200643`). The District API fixture uses normal gated travel
before checking its nine building instances; direct position assignment bypassed
destination preparation and caused the discarded first run to fail. The three-arch
physical check, 22-scene geometry parity, staged detail/collider parity, sliced
parking coverage/UV/terrain bounds, and 12 native display checks pass. The final
smoke stream module's largest parking item was 3.81 ms on the headless host.
Evidence is under `build/b65-review/`; saves and settings were isolated on both
hardware hosts and the Mac's original user directory was restored.

The M1's remaining 74 ms fast-route spike traces to one 65 ms
`dt_detail_add` operation. The shared budget spreads buildings across frames but
cannot interrupt a single scene activation. Smaller prepared visual scenes or
pooling are the next target; this pass does not claim that every activation fits
within two milliseconds. Native bridge inspection confirms all three openings
and a clearly lit Mary (`bridge.png`, `bridge_clear.png`, `mary.png`). The clear
inspection image temporarily hides vegetation; the shipped world retains it.

All platform exports passed required-resource checks; Android also passed asset,
signature, and pack-load checks, Windows passed pack-load checks, and macOS passed
the universal release-engine/sealed-layout check. Linux startup and thin installer
assembly passed. All 858 recorded game source hashes stayed identical through
export. The actual 2.36.0 Linux thin launcher mounted locally signed 2.37.0 content
and reached gameplay in 48,611 ms from isolated userdata, without script errors.
Windows and Android have package validation, not a new hardware gameplay run.
Implementation commit **9a2ba24** is pushed to `origin/main`.

Published **2.37.0** on `stable-abi4.json` at https://bmeares.com/greenville/.
From 2.36.0 the update is 38,034,520 bytes on Linux/macOS and 44,306,428 bytes
on Android. All nine patches from 2.34.0, 2.35.0, and 2.36.0 reconstruct the exact
signed packs. Public HTTPS verification passed signatures, file sizes/hashes,
all four installers, the landing page/icon, and older ABI installer banners.
Hardware locks are released and no diagnostic game remains running.

Release evidence: `build/b65-review/{build,launchers,installed-check,publish,public-verify,patches-verify}.log`,
`shipping_{ultra,high}/`, `mac-{baseline-camera,shipping}.json`,
`bridge-inspection-final.log`, `frame-pacing-final.log`, and the native PNGs.
