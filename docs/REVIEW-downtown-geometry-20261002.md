# Downtown geometry review — 2026-10-02

This review follows the user's report of a broken Eugenia Duke Bridge and glitching trail surfaces. It uses archived DJI frames, local source GIS/OSM, online photographs, native scene captures and physical traversal. Existence-only tests from earlier checkpoints did not establish visual correctness.

## Reference sheet

Photographs remain reference-only and are not game textures. Local reference roots are `.claude/mailbox/game-v3-build/evidence/refs-video/` and `.claude/mailbox/game-v3-build/evidence/refs/`. The video index identifies the original DJI folder under `/mnt/data_pool/nextcloud/html/data/bmeares/files/Videos/dji/`; this review inspected the existing extracted frames/contact sheets, not a new decode of the protected originals.

| Reference inspected | View / geometry decision |
|---|---|
| DJI `parks/Falls Park/2025-11-09 Falls Park/DJI_0001.MP4`, sheet `6aff907a9c.jpg` | Falls basin, bridge curve, skyline and rock shelves; confirms broad, continuous bank paths rather than strips conforming to every terrain bump. |
| DJI `DJI_0002.MP4`, frame `falls_20251109_DJI0002_t23.jpg` | Liberty Bridge deck, railings, riverbank and path below it must remain separate levels. |
| DJI `DJI_0008.MP4` / `DJI_0009.MP4`, sheets `d2a85abe11.jpg` / `77703bb50a.jpg` | Falls Tower silhouette, street/park transition, amphitheatre and circular lawn. |
| [Eugenia Duke Bridge, P. Hughes, Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Eugenia_Duke_Bridge.jpg), CC BY-SA 4.0 | Narrow timber crossing, bowed steel sides, open banks, river clearance. Local review copy: `build/geometry-review/refs/eugenia.jpg`. |
| Local `refs-falls/D07_reedy_at_riverplace_winter_wyche.jpg` | Open brick Wyche Pavilion, river promenade, Eugenia crossing and Falls Tower beyond. |
| [Grand Bohemian official gallery](https://www.grandbohemiangreenville.com/gallery) | Large gabled lodge, projecting bays, tall stone chimneys, continuous foundation and riverside balconies. Local review copy: `refs/bohemian.jpg` under the review build directory. |
| [Poinsett Hotel, SC Picture Project](https://www.scpictureproject.org/greenville-county/poinsett-hotel.html) | Brown brick wings, pale cornice and window trim, arched lower storeys; separate courthouse in front. |
| [Old Greenville County Courthouse, SC Picture Project](https://www.scpictureproject.org/greenville-county/old-greenville-county-courthouse.html) | Columned pale front, stepped rear tower, broad entrance stairs and Court Square clearance. |

## Confirmed defects and changes

1. **Eugenia was built on the wrong GIS path.** `gis_272_0` is the curved west-bank approach, approximately 20.5 m long. The crossing is `gis_18_0`, joining world XZ `(-79.5,-104.1)` to `(-34.9,-88.6)`, 47.22 m long. OSM way **37058401**, retained in `data/geo/osm_paths.geojson`, independently confirms the crossing alignment. The old timber model sat on the approach, while the crossing was treated as an ordinary riverbed-draped concrete path.

   The bridge now has a continuous closed timber slab, bowed steel sides, open entrances, edge guards and a matching registered ground surface. The generic concrete crossing is omitted. Deck height interpolates between the actual bank approaches; it does not sample the riverbed. An initial traversal test exposed a 48 cm east-bank lip caused by choosing the nearest path instead of the highest overlapping approach. Bank height now uses the actual overlapping path profiles.

2. **The survey bridge was rendered as a building.** Downtown survey entry `dt_m0053_m0095` contains the bridge and approach strips but is tagged `building`; the generic building shader put windows onto it. Native captures show this brick/windowed mass intersecting the new bridge. It is now excluded at near and far distances. Generic automatically detected trusses at this crossing are also suppressed without renumbering saved bridge identifiers.

3. **Replaced geometry could return in distant merged tiles.** Removing a building from the per-building list did not remove it from the premerged far model. Tiles containing authored replacements now use filtered individual LOD1s. This covers Eugenia, Wyche, Falls Cottage, the obsolete Liberty Bridge mass, the Grand Bohemian survey model and the obsolete River Street wall. Reserved footprints also prevent fallback OSM boxes and scatter from occupying those replacements.

4. **Wyche Pavilion used a corner as its centre.** OSM way **45268872** in the retained OSM cache gives centroid `(-60.7899,-139.6431)`, long-axis direction `(0.540597,0.841282)`, length 30.4352 m and width 12.2587 m. The old placement `(-64,-156.4)` was its northwest corner, with an undersized 24×9 m footprint. Both the generated plan and its Python source now use the surveyed centre, axis and dimensions. The solid survey building is suppressed so the open arcade remains visible.

5. **Generic trail ribbons overlapped authored park slabs and stairs.** Generic trail/shoulder triangles now subtract the actual authored paving footprints before terrain triangulation. This removes competing asphalt/concrete layers and triangles draped across stair profiles. Convex subtraction preserves enclosed holes; it does not triangulate a returned hole as a filled polygon. Ground visual lift is zero on physical authored paving. This is a targeted district fix, not a claim that all trail geometry across the map is clean.

6. **Road/trail shaders used reversed `smoothstep` edges.** Those calls have undefined results across graphics implementations. They now use ascending edges with an explicit inversion. This removes that portability defect; it is not proof that every reported texture glitch had the same cause.

7. **River geometry climbed onto the bridge.** River/bank ribbons were using the same walking-surface height query as characters. Once the corrected deck registered its height, the water climbed up to it. River ribbon vertices now use riverbed terrain height, independently of overhead walking surfaces. A regression checks water stays below the deck. Full-width bank landing slabs also bridge the oblique approach joints; a centre-point height match alone was insufficient for a moving capsule.

## Building/art findings still requiring work

- **Grand Bohemian:** the broad footprint reads, but the current plain hipped roofs and regular square windows do not reproduce the reference's front-facing gables, dormers, projecting glazing, balconies and chimney proportions. The podium has abrupt terrain junctions. A focused architectural remodel is still needed; this review does not mark the lodge visually accepted.
- **Falls basin and Liberty Bridge surroundings:** the wide native capture still shows harsh lawn/rock boundaries and competing-looking surfaces. Compare a close orbit with the DJI overhead view before changing more grades. Keeping the riverbank path below the bridge is essential.
- **Falls Tower / broader skyline:** use the DJI north-facing skyline for silhouette, crown and facade bay proportions. Generic city blocks remain conspicuous beside hero models. Do not blanket-replace every building or invent heights from photographs.
- **Court Square:** the initial cameras were blocked by nearby massing; the revised street view is still obstructed by oversized foreground canopy. Hotel/courthouse facade fidelity is **not visually cleared**. Use a clear facade view and check canopy placement before accepting those landmarks.
- **Falls Cottage:** the duplicate survey mass is excluded, but the visible cafe remains a plain box with an unarticulated side wall and heavy canopy obstruction. The photographic silhouette, shutters, doors and garden frontage need a separate art pass.
- **Whole trail network:** district clipping does not clear the historical whole-map geometry residuals. Keep the existing ranked contact audit and validate each residual against its visible surface, especially underpasses and stacked decks.

## Evidence and reproducibility

Evidence lives in `build/geometry-review/`. `before/` contains the original native captures; `after/` is an intermediate iteration that still exposes the survey bridge duplication. Do not label the intermediate images as accepted results. `final/` is the latest capture run. Images use Godot's Compatibility renderer with software Mesa at 1280×800 and neutral review lighting. They establish native mesh placement/overlap, not Steam Deck/Mobile-renderer performance or final lighting quality. The initial Vulkan software-rendering attempt crashed in the local driver; its log is retained.

`tools/review_downtown_geometry.gd` captures repeatable views. `tools/check_downtown_geometry.gd` checks the span location/grade, 282 support points, registered ground agreement, exclusion of duplicate survey/merged geometry, Wyche's centroid, convex subtraction area and a real capsule crossing both ways. `tools/check_jank.gd -- --falls-only` supplies the existing district surface/capsule regression.

## Validation

- `check-final.log`: **PASS**, 282 bridge support samples; both capsule traversals; river below deck; ground-height agreement; span dimensions/grade; duplicate near/far exclusions; Wyche centroid; convex-subtraction area in both windings.
- `falls-final.json`: **complete**, **2,577 samples**, **4 physical drops**, **0 offenders**; dependency fingerprints match. This used `--falls-only --fast-falls`: it skips the expensive per-grid capsule support search and retains the four physical drops. Maximum physical support discrepancy was approximately **0.33 mm**. It does not clear the whole map or the visual art findings above.
- Four launch caches rebuilt and compacted: **93,304,506 → 57,582,362 bytes**, four verified tiers.
- `render-final2.log`: six updated native views, including the corrected dry bridge deck, water beneath it and open Wyche arcade. `final/falls_overview.png` and `final/bohemian.png` come from `render-final.log`; the later run did not change those viewpoints. Earlier iteration logs/images are retained so failed approach checks and remaining visual problems are not concealed.
- The headless Terrain3D audit still emits nonfinite-normal fallback warnings; export/import processes also report existing teardown resource warnings. The checks above completed despite these warnings. Local software-renderer timings are not hardware performance results.

## Package boundary

The geometry fixes are packaged as **2.2.1**, Android version code **10**, under `build/b17-release/`:

- Linux: `swamp_rabbit_surfers-2.2.1-linux.tar.gz` and the unpacked `linux/` directory.
- Android: `android/swamp_rabbit_surfers-2.2.1.apk`.
- macOS: `macos/swamp_rabbit_surfers-2.2.1-macos.zip`.

`tools/build_release.py --build b17` completed successfully. Bootstrap source fingerprints matched before export; Linux/Android required-resource checks passed; Android loaded 4,346 dependency resources and verified its v2/v3 signature; the exported Linux executable passed its headless launch smoke test. APK/macOS archive integrity and every entry in `SHA256SUMS` passed. Logs are retained in `build/b17-qa/`. The web distribution was regenerated successfully; web story and lifestyle regressions also passed (`web-build-verified.log`, `web-story.log`, `web-lifestyle.log`).

Steam Deck, Android hardware and macOS runtime validation remain unavailable locally; macOS uses ad-hoc signing. Android metadata inspection also reports an existing missing themed-icon resource warning. These packaging checks do not establish hardware frame rates or visual acceptance of the outstanding art findings.

After verification, the superseded `build/b16-release/` packages and `/tmp/srs-b17-android-stage/` were removed, reclaiming **6,057,345,024 allocated bytes (5.64 GiB)**. Prior QA, geometry evidence and the current web distribution were preserved. Exact cleanup accounting is in `build/geometry-review/cleanup.json`.
