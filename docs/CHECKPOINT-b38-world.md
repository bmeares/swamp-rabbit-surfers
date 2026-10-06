# b38 WORLD checkpoint (2026-10-06)

Stills: build/b38-world/after/ (Mac, tools/render_b38_world.gd; plaza2_* are the re-shoot with the back lettering).
**Rebake DONE (11:11, after main's go): `python3 tools/bake_launch_cache.py --write`; includes the other b38 agents' changes. Headless boot from the new cache OK (62 landmarks, monument built).**

## Changes
1. **Peace Center signs.**
   - Facade lettering ("PEACE CENTER" letter by letter on the hall) removed (game/world/landmark_signs.gd). The stage-house rear/west signs stay (different walls).
   - Cause of the "cut off" monument: the terrain along S Main stands 1.1 m (west end) to 2.1 m (east end) above the glb's plaza origin, so the glb planter/panel/lettering were buried (probe: tools/probe_b38_peace_ground.gd).
   - The monument is removed from the glb (assets-src/build_civic_v2.py; peace_center.glb re-exported) and built at runtime in landmark_signs.gd `_monument`: a stone plinth that follows the street's slope (rolled to the terrain, sunk 2.6 m+), coping, dark steel panel, silver "THE PEACE CENTER" (cap 0.8 m) on the street face and on the plaza face. Lettering is at least 1.5 m above the ground everywhere. Collision boxes included. world_builder passes itself (`signs.add(lm, node, self)`).
   - Slanted grey band: gone in the stills (the b37 `_in_peace_plaza` skip is live).
2. **Main St bridge fake road.**
   - Cause: the S Main arch deck is a terrain grade; everything inside its footprint (|across| < 22 m, along 50..140) is draped at deck height. OSM's Japanese Dogwood Lane (a Falls Park lane, drivable class "unclassified") and six sidewalk stubs run perpendicular under the arch at park level, so they were drawn as a cross road on the deck and cars on them rode the deck, then fell off its side.
   - New game/world/deck_clean.gd: removes every segment inside the deck footprint (+3 m) that is more than ~37 degrees off the street axis, from world.json roads and sidewalks (pieces outside are kept; S Main itself and OSM-flagged bridges untouched). main.gd calls it right after parsing world.json (one line; the builder, traffic, pedicabs and falls_district all read that parse), world_builder for its own parse. Result: 2 roads, 6 sidewalks, 16 segments.
   - Traffic graph: game/crowd/traffic.gd now registers an OSM-flagged bridge road only at its two end vertices, never mid-deck, so nothing can be a junction on a deck.
   - Other bridges (S Academy x2, S Church x4, River St): audited in tools/check_b38_bridges.gd: no road shares a vertex with a deck interior, and no side joints at the ends. Roads crossing under them share no node with the deck.
3. **Scripted checks.**
   - tools/check_b38_bridges.gd: PASS (12 cross segments on the arch raw, 0 after the clean; idempotent; 7 OSM decks have 0 interior joins).
   - tools/check_traffic.gd now applies the clean and counts cars inside the arch footprint: 120 s at falls_park, 5324 car samples on the deck, 0 on any road other than South Main Street. (Same run: overlap check FAILS on 3 pairs at S Church St (339,17), primary/primary: pre-existing, a junction at the (340.9,18.5) vertex shared by 4 roads, unrelated to this change; stationary 10 s ok, mean 3.3 m/s ok.)

## Stills (build/b38-world/after/)
after_peace_monument_smain(_left/_right), plaza2_peace_monument_plaza(_e) and after_peace_monument_plaza(_e) (before the back lettering), after_peace_facade(_far) (no top sign), after_peace_monument_night, after_bridge_deck_{south,mid,north,cross,cross_air,cross_side}.

## Rebake needed
game/world/world_builder.gd, game/world/falls_district.gd (unchanged this round), peace_center.glb (+ import), main.gd/deck_clean.gd (the Dogwood ribbon is baked in the tile caches). Live (no cache): landmark_signs.gd, traffic.gd.

## Also done
CINE hook: `stream_extra` + `_focus()` append in world_builder.gd (after camera and rider, so the camera keeps first call on tiles; not tested against the load gate).

## Open
- Rebake done; re-shoot the deck cross shots to confirm the cache is clean.
- The S Church St (339,17) junction overlap in check_traffic is pre-existing.
