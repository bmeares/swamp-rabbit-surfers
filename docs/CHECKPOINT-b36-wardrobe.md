# b36 WARDROBE: checkpoint (resume wave, 2026-10-05)

Status: **done, paused at 17:45 on the coordinator's request**. Nothing is committed. None of my Godot processes are
running, locally or on the Mac. I hold neither the Mac lock nor the check-all lock. The Mac's app_userdata was moved
aside and restored for every run by `tools/mac_isolated_run.sh`.

- **In progress:** none.
- **Next step on resume:** look at `build/b36-wardrobe/sheet_hats.png`. It is the final pass taken after the last
  hat tweaks (visor band r 0.137, no lid, brim from the band; straw and ranger added), and I have not reviewed it yet.
  The previous pass already showed the hats seated with no clipping. If it looks fine, the work is finished.
- **Not started:** none.

## Bennett's requests

### 1. The ponytail stays visible under every helmet and hat
- **Ponytail under helmets** (`assets-src/npc/build_npc_stylised.py` `Builder.hair_under`):
  - The under-helmet band now starts at the helmet's inner seat row (`HELMET_RIM - 0.075`) with zero thickness and
    swells below it. Before, it started inside the lip, which made its top edge poke out through the lip.
  - The tail is tied low at the nape (elevation -0.2, was -0.04), is shorter, and springs back off the collar.
  - The red tie is a touch larger so it reads on the tail.
- **Hats** (`game/player/gear_visuals.gd` `_hat`):
  - Beanie: pulled down to the brow, with the cuff at 1.64-1.69 m. It used to perch on the crown and leave a ring
    of tucked hair showing.
  - Bucket, straw and ranger hats and the ballpark visor: lowered 5-7 cm so the brim sits just above the brow,
    instead of floating on top of the head with a gap under the brim (visible in the Mac stills).
  - Visor band: open (no lid) and double-sided, and the brim starts at the band.
- Audit (rest pose, hair beyond a visible outer face of the shell):

| | before | after |
|---|---|---|
| ponytail, riding / cycling / skater helmet | tucked away (invisible); interim build 48-50 verts, max 3.9 cm | **0** |
| beanie | 4-44 verts per style, max 4.4 cm | **0** |
| ballpark visor | 98-121 verts per style, max 2.5 cm | **0** |
| bucket, straw, ranger | 0 | **0** |
| bob / long, riding helmet | tucked (invisible) | 5 verts, 1.8 cm (cycling / skater: 2): the chin-strap ribbon running under the long hair at the temple, not hair through the shell |

- In riding poses the ponytail's tip now rests in the winter coat's high collar (about 20 verts per frame). The
  hoodie, rain shell and Furman hood hits from the interim build are gone. `under_long` / `under_bob` sit 1.5-1.9 cm
  inside the cycling and skater jersey collars, which reads as hair tucked into the collar.

### 2. No skin through clothing
Re-run with the final metric on the original dumps (`before`) and the final build (`after`). It covers LOD0, every
clip the game plays (17 baked plus `motion/*` and `water/*`), 8 frames each, 201 frames per build. A hit is skin
covered at rest that ends up more than 4 mm outside its bound cloth point and is exposed.

**Player wardrobe:**

| | female before | female after | male before | male after |
|---|---|---|---|---|
| all outfits | 6351 | **623** | 7434 | **637** |
| sundress | 6289, max 18.2 cm | **561, max 5.1 cm** | 7257, max 23.1 cm | **460, max 4.4 cm** |

- In the after sundress figures, about half the hits are the seat on the underside in `lie` (against the ground).
  The rest are thighs at the hem in `sit` and `glide`, at most 2.4 cm and not visible in the stills.
- Every other outfit is unchanged and small:
  - skater: 62 / 110 hits, ≤ 2.4 cm (elbow pads)
  - male rain shell: 10 hits, 2.4 cm in `lie`
  - male winter coat: 57 hits (neck skin through the collar opening in dive / swim)
  - all others: 0

**NPC crowd libraries** (LOD0, their own 5 clips × 8 frames; sundress, since every other outfit was already clean):

| library | before | after |
|---|---|---|
| athletic_female | 1200, max 17.0 cm | 24, 0.5 cm |
| athletic_male | 1215, 18.1 cm | 35, 1.3 cm |
| average_female | 904, 14.4 cm | 32, 0.8 cm |
| average_male | 827, 16.1 cm | 40, 2.4 cm |
| child | 451, 8.5 cm | 90, 1.7 cm |
| elder | 850, 15.0 cm | 41, 1.6 cm |
| slim_female | 1438, 16.7 cm | 40, 1.3 cm |
| slim_male | 1343, 18.5 cm | 40, 1.3 cm |
| sturdy_female | 40, 4.6 cm | 0 |
| sturdy_male | 0 | not rebuilt |
| **total** | **8268, max 18.5 cm** | **342, max 2.4 cm** |

**Audit metric changes** (`assets-src/rider/clip_audit.py`). These are why the numbers differ from the interim
checkpoint:
- Skin binds only to cloth on the same limb (`BIND_OK`), so an arm leaving a tank top's armhole is no longer counted
  as poking through. This removed false hits: male jogger 2109, volunteer 191, female winter coat 175 (forearms
  "bound" to the coat's side panel), and the sundress arms.
- In the shell test, internal faces (a hat cuff's top cap inside its crown), undersides (the helmet lip, a cuff's
  bottom) and chin straps are skipped.
- `clip_audit_dump.gd` can also dump a crowd library: `npc_<library>`.
- `clip_audit_render.py` gained `--hat=<id>` and `--zoom=auto,<scale>`.
- `restore_glb_uris.py` also maps the NPC ORM back to `../rider/rider_casual_orm.png`.

### 3. Steve without glasses; Mary clearly different from Tina
- The data from the interim checkpoint survived DISTRICT's ownership, and both copies of npcs.json still match:
  - Steve Eager: `face: oval`
  - Mary McGowan: ponytail, round face, `#A87B4F`
  - Tina Belge: bob, oval face, `#65402B`
- Confirmed on the Mac:
  - `09_steve_closeup`: Steve has long white hair and no glasses.
  - `10_mary_tina_faces`: Mary has a light-brown ponytail, a round face and the BWG kit; Tina has a dark bob and a
    suit. They read as clearly different people.

## Checks (Linux, headless, each with its own XDG_DATA_HOME)
- `check_rider` **PASS**. The `wardrobe:` line has bad `[]` with my expectation change (below).
- `check_ui` **PASS**, including the wardrobe, look and wardrobe2 lines.
- `check_player` **PASS**.
- `check_b36_fixes` **PASS**: the 10 LOD1 libraries still wave with the LOD0 attached-arm clip (10/10). The rebuilt
  LOD0s bake the same `wave_clip.bake_wave`.

### tools/check_rider.gd (FIXES-owned; my expectation change)
On the full-detail model a helmet outfit with the ponytail now expects `hair_tucked` plus `hair_under_ponytail`
(`want0`). LOD1 keeps the old set, since it has no under piece.

## Mac stills (Metal, 1600x900): `build/b36-wardrobe/stills/`
- Contact sheets in `build/b36-wardrobe/`: `sheet_helmet.png`, `sheet_hats.png`, `sheet_dress.png` and
  `sheet_people.png`.
- Tool: `assets-src/rider/wardrobe_stills.gd`. It uses the real player.gd rider and `CONTENT.npc_body`. The Mac copy
  is `~/projects/srs-b36-wardrobe`, with the wrapper `~/srs-b36-wardrobe.sh <out>`.
  - Run `godot --import` there first after copying new glbs. Running with `--path` does not reimport, and my first
    Mac pass showed stale models because of it.
- The stills:
  - **01 / 03:** ponytail and long hair under the riding helmet on the bike (pedal / coast), seen from the side, the
    left side, the back, the back three-quarter and high behind.
  - **02:** the jetpack (fly).
  - **04:** beanie, bucket, visor, straw and ranger with the ponytail and long hair, from front and back three-quarter.
  - **05 / 06 / 07:** sundress walking, riding and sitting, both builds.
  - **08:** six outfits per build at mid-stride.
  - **09:** Steve close-up and three-quarter.
  - **10:** Mary and Tina side by side, and their faces.

## Exact model files changed (for the FIXES cache rebake)
- **Wardrobe**, rebuilt 2026-10-05 16:09:23. Only the hair_under pieces changed; the sundress fix is from the
  interim 11:35 build.
  - `game/assets/v2/rider/rider_wardrobe_female.glb` (5,155,312 B)
  - `game/assets/v2/rider/rider_wardrobe_male.glb` (5,157,968 B)
  - sources: `assets-src/rider/rider_wardrobe_{female,male}.blend` and
    `assets-src/npc/build_report/rider_wardrobe_{female,male}.json`
- **NPC LOD0 libraries**, built 16:28, ORM uri restored 16:30:06, imported 16:30:28.
  - `game/assets/v2/npc/athletic_female.glb`, `athletic_male.glb`, `average_female.glb`, `average_male.glb`,
    `child.glb`, `elder.glb`, `slim_female.glb`, `slim_male.glb`, `sturdy_female.glb`
  - The glTF JSON is byte-identical to the originals. Only the `outfit_sundress` POSITION / NORMAL / JOINTS / WEIGHTS
    buffer views differ, about 12-13 KB per file, and the file sizes are unchanged.
  - sources: `assets-src/npc/<same>.blend` and `build_report/<same>.json`
- **Not changed:**
  - every `*_lod1.glb` (rider and NPC)
  - `sturdy_male.glb` and the legacy `athletic` / `average` / `slim` / `sturdy.glb`
  - `rider_helmet_*`, the `rider_<outfit>` glbs, every `.import` file and the npc atlas png
- **Code, no rebake needed:** `game/player/gear_visuals.gd`, for the hats and `hair_under`.
- The import cache was updated by `godot --headless --import` at 16:09 and 16:30.
- Originals are in the scratch dirs `orig_rider/` and `orig_npc/`.

## Hooks
- **FIXES / jetpack:** the jetpack box rides at head height right behind the neck (`JETPACK_ROOT` (0, 1.12, 0.2)), so
  the ponytail tail sits inside it. It is not visible through the pack, but it is hidden on the jetpack. Lowering the
  pack about 8 cm or moving it back about 6 cm would let the tail show; `check_rider` pins the root.
- **All agents (disk):** the shared scratchpad hit the /tmp quota. I trimmed two closed runaway logs to their first and
  last 2 MB: `check1.txt` (12 GB, from 01:08) and `knox_keen.log` (16 GB, FIXES' knox playtest). `knox2_keen.log`
  was still growing at 1+ GB when I last looked, from FIXES' running playtest.
- Nothing else is pending for DISTRICT; npcs.json needs no change from me.

## Open, minor
- With long hair under a helmet in the forward riding lean, the curtain flips out over the shoulders a little
  (`03_long_helmet_bike_back`).
- The sundress skirt reads as a stiff bell when sitting or lying (a hoop at the knees from the front). Nothing pokes
  through.
