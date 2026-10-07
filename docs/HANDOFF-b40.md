# Handoff → b40: from "works" to "unforgettable"

Written 2026-10-07 by fable (orchestrator) after 2.18.0 (b39). Read this first, then `docs/B39-BRIEF-COMMON.md` (agent rules), `docs/TESTING.md` + `docs/TEST-SUITE.md` (gate), and the b39 checkpoints you need.

## Where we are

- **Shipped:** 2.18.0 (Android code 31), 2026-10-06, commit 54bef58. Follow-ups up to 27f2188 (suite debloat, parallel Android export, district parked cars, water query) are committed but **not yet published**; they ship with the next release.
- **The game:** "A Short Hike for Greenville". It's relaxing, explorable and built from real data, with a six-chapter story (Mike → Steve → Shannon → Mary → Tina → Knox), 12 World Missions and 26 gigs, all given by eight real people.
- **b39 added:**
  - Easy/Medium/Hard difficulty, Wardrobe on New Game, slot pictures, a four-step tutorial.
  - A parade trick show, the no-overlap UI arbiter, adaptive resolution.
  - The Unity Park lawn fix, SRT rails, streaming hitch fixes.
- **Release gate:** `tools/smoke/run_smoke.sh`, ~3 min. Build: `tools/build_release.py --build bNN` (~200 s, Android in parallel), then `build_small_launchers.py`, then `check_updater`, then `publish_updates.py`. Windows is a plain zip download (not in the updater) and has never been run on Windows hardware.

## Bennett's standing rules (don't relearn these)

- **Look and feel:**
  - Calm, beautiful, relaxing; fix what players *notice*; no sparse art; real Greenville facts only.
  - Stylised beats photoreal (PS1/PS2-era charm, *Short Hike*/*Sable*/*Firewatch* palette).
- **Missions:**
  - Only real people give missions: Main St Mike, Steve Eager, Shannon Lavrine, Mary McGowan, Tina Belge, Knox White, Shanna Raines (she/her, SC Room at Hughes Main Library), Cameron Campbell (she/her, downtown project manager, brown hair in a bun).
  - Other named townsfolk stay as ambient residents with no missions.
  - Steve has no glasses.
- **Ears:** never state the 15-hop ear limit.
- **Process:**
  - Releases are fast: smoke suite, then build, then publish. No long gate checklists.
  - Flag invented mechanics in checkpoints. No car towing.
- **Platforms and controls:** keyboard, controller/Steam Deck (1280×800) and touch for everything. Deck and Android perf matter.
- **Disk:** use `/mnt/data_pool` for scratch. Root (`/`) is small and `/tmp` is RAM.
- **Mac Mini** (`ssh mac`) is the only GPU box. Take the lock with `mkdir /tmp/srs-mac.lock`. Spotlight is disabled there. **Reboot it before any timing work**: b39's numbers drifted 3× because of swap.

## The aspiration

When someone who lives in Greenville plays for ten minutes, they should grin at how *right* it feels: the light on the Reedy at golden hour, the sound of the falls, Main St humming on a Saturday, people they actually know waving at them. A visitor should want to come to Greenville.

Today the game is correct and functional. It is not yet *delightful* up close. The b39 stills show where:
- mannequin-like people
- flat olive banks
- leaf-card trees that are both the biggest GPU cost and the least charming asset
- a parade that happens on a separate set instead of the real Main St

b40 should be the **polish round**.

## Priorities (ranked)

### 1. Characters people recognise and love (biggest visible gap)

- **The problem:** NPCs and the player are a primitive capsule kit (see `build/b39/cast/after_contact_*.png`). Real Greenville people deserve a stylised character pass.
- **What to build:**
  - A cohesive low-poly kit (head shapes, 8–10 hairstyles including a true bun, brows that read at distance, simple hands, shoes) with readable silhouettes at 9 m and 45 m.
  - Signature likeness details for the eight real people. Use Bennett's Immich photos (`tools/refs/immich_search.py`) only for hair, colouring and signature clothing. Bennett confirms each before ship.
  - Idle personality: Steve tunes a guitar, Mary checks her bike, Knox waves, Shanna carries a book, Cameron has a clipboard.
- **Who:** Codex/Astra (Blender) for the kit, plus one Opus agent to integrate `npc_body`/LODs.
- **Acceptance:** Bennett picks each real person out of a lineup without labels.

### 2. Trees and foliage that are beautiful *and* cheap

- **The problem:** discard leaf cards cost about half the 1080p frame on the M1 (`CHECKPOINT-b39-perf.md`, "foliage fill").
- **The fix:** replace them with a stylised opaque canopy: soft clustered blob crowns with vertex-colour AO and wind sway, à la *A Short Hike*. Also seasonal colour from the existing season system, and species silhouettes from TreePlotter (oak, maple, crepe myrtle, magnolia, pine).
- **Why it pays twice:** it lifts every screenshot and removes the biggest GPU cost.
- **Guardrail:** this is an art change, so bring Bennett before/after stills of Falls Park, Main St and Unity first.

### 3. Hero-area postcard passes (Falls Park first)

- **Falls Park:**
  - The bank below Liberty Bridge still reads flat olive (that mesh was never found in b39).
  - The 1.5 m SRT dip at (-51..-64, 136..159).
  - River water draping up the banks at Hudson.
  - Then make it sing: foam lines, spray mist that catches light, wet-rock darkening, the Liberty Bridge cable glow at night, ducks.
- **Main St:**
  - Storefront variety with real business names and lit signage, café patios with diners, string lights every evening, Court Square brick life.
  - The unexplained translucent blue quad at the top-left of b39 street stills.
- **Unity Park:** Honor Tower plaza (currently a plain disc), Auro bridge, the wetland meadow, playground life.
- **Method:** Mac before/after stills against Bennett's DJI and "Oh The Urbanity!" footage (paths in memory/`greenville-data-sources`).

### 4. Game feel and juice

- **Movement:**
  - Bike lean and steering roll, landing squash, speed lines and a slight FOV kick on sprint.
  - Tyre and footstep audio per surface (brick, boardwalk, gravel, asphalt).
  - Coyote time and jump buffering.
  - Satisfying ear-hop puffs.
- **Camera:** smarter follow cam around canopies and bridges (b38's canopy avoidance was never play-tested).
- **Sound and music:**
  - An ambient bed per place: the falls roar growing with proximity, Main St chatter, Unity birdsong, crickets at night.
  - Music direction is still open (memory `sound-design`). Propose two or three directions to Bennett with 30 s samples.

### 5. A Greenville year

- An events calendar that makes the world change: Fall for Greenville, the Christmas parade **on the real Main St** (it currently runs on a bounded set; the street closures already exist in `festival-closures`), Artisphere, Euphoria, Saturday Market.
- Each event dresses real streets, brings crowds and offers one small activity.
- Seasons already exist; tie the events to them.

### 6. UX simplification (from the b39 UI agent's unimplemented list)

- **Persistent objective:** a one-line objective after the mission card fades. Bennett must choose between minimal HUD and always knowing what's next.
- **One "Scrapbook" screen:** merge Journal, Postcards, Info Cards and Collection, shrinking the pause Game tab from 12 buttons to about 9.
- **Map card:** J / D-pad up re-peeks the mission card.
- **Buttonless notices:** info cards become passive "Read in Journal" notices.
- **Photo mode as a core loop:** album, filters, postcard frames, and photo requests surfaced in the Scrapbook.
- **Accessibility:** subtitles and caption size, text scale, colour-blind-safe prompts (lanes already shape-coded), full rebinding, hold-vs-toggle sprint.

### 7. Robustness and platforms

- **Save time drift:** the hour comes back 0.4–1.3 game hours late after a reload. Re-apply the saved day and hour at the end of `main.begin` (`CHECKPOINT-b39-release.md`).
- **Hitches still left:** first-play tile-cache saves on the main thread (18–195 ms), Falls Park and other landmark instantiation on re-entry (100+ ms), map first open (~40 ms).
- **Real hardware:** a Steam Deck and an Android phone timing pass, and a Windows hardware smoke test. The Windows in-app updater needs an updater ABI bump plan: one new installer for everyone, then patches.
- **Failing deep checks:** `check_traffic` (3 overlapping car pairs at a junction), `check_crowd` (re-time it on a quiet box), and the zoo gate and food_truck hash mismatches (`CHECKPOINT-suite.md`).

### 8. Stretch: co-op

Ride the SRT with a friend: shared world, waves, photo together, the parade side by side. The net layer exists from v1 (`game/net/`). Scope a two-player LAN or Steam relay prototype only after 1–5 feel great.

## Suggested team for b40 (3–4 Opus agents per 5-hour window; weekly budget is the ceiling)

| Agent | Owns | First deliverable |
|---|---|---|
| CHAR | character kit integration (`content.gd` npc_body, `npc_tint.gdshader`, `game/player` visuals) + Codex asset requests | lineup stills of the 8 at 1.1/9/45 m |
| CANOPY | foliage shaders and scatter look, seasonal colour | before/after stills, plus a frame-time A/B on the rebooted Mac |
| HERO | Falls Park, Main St and Unity polish in `game/world` (sole rebake owner) | Falls postcard stills vs DJI frames |
| FEEL | movement juice, camera, per-surface audio, ambient beds | a short capture or stills sequence plus a parameter table |
| (later) EVENTS | the calendar, the parade moved to the real Main St | event schedule doc for Bennett, then one event live |

Each agent writes `docs/CHECKPOINT-b40-<agent>.md`. Main routes cross-file requests. Run the Mac queue through main, one session at a time.

## Open questions for Bennett (ask early)

1. Confirm the looks of Cameron and Shanna (and all eight) once the CHAR lineup exists.
2. Approve the art direction for the opaque stylised canopy (before/after stills).
3. Persistent objective line: yes or no?
4. Music direction.
5. Which festivals first, and should the parade move to the real Main St?
6. Is there any way to test on Windows hardware, or should it stay "unsupported download"?
