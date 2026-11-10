# b92 · Connected Greenville · 2.60.0

Published November 9, 2026 (America/New_York) as **2.60.0** at https://swamprabbitsurfers.com/, including native downloads, signed updates and browser play. Android version code 83; native updater ABI 4 is unchanged. Final artifact and publication evidence are recorded below.

## Story and customization

Story uses one simple **Your rider** screen with male/female body options, skin tone, hair, hair color, face and everyday outfits. The costume closet, novelty hats and playful trail accessories remain in Party. Loading an older Story appearance removes Party cosmetics while preserving the rider's personal choices. Local Story companions receive the same separation. Party's main rider editor and each independent controller editor now expose body, skin, hair and hair color alongside costumes and hats. The title menu no longer offers Quick Party.

Ty Houck and Calin Owens stand together beside a shared network board, clear of the through trail. Their former scouting, photo and banner errands become two authored Story chapters after Mike's pizza shift: **One Trail, Many Lines**, then **Connections for Everyone**, followed by Steve's concert. The conversations connect the festival welcome to the Green, Blue, Orange and Gold Lines, explain the subway-network idea and bring city/county collaboration, transportation, connectivity, accessibility and health into an everyday visitor's journey. The joint camera keeps both collaborators visible. The colored board remains in the world, and both residents' repeat conversations cover the same themes.

Completed missions and rewards remain complete. Active old Ty/Calin layouts migrate to the first new exchange. Existing legacy community-ride keepsakes remain supported. Meeting locations now name the place separately from the resident, avoiding “Meet Ty Houck at Ty Houck.”

Story ground jumps and ear hops use the existing press/hold control: a short press cuts the rise, while holding preserves the full jump. The actual Story input fixture measures a roughly 0.63 m tap versus 2.00 m held jump at 30 physics ticks per second. Jetpack thrust and automatic trampoline launches keep their own controls.

## World changes

Mayberry Field has a youth baseball fan, grass diamond, mound, bases, foul lines, outfield fence, backstop, dugouts, bleachers, scoreboard and light poles. PKL Park has eight marked courts, physical nets, approach ramps, a large animated sports screen, picnic seating and food signs on its existing restaurant building. Southernside has a trailside gathering area with twelve picnic tables, a large animated screen, planters and strings of warm bulbs. The screens use an original lightweight animation without a video download. All three destinations appear on the map and in place search.

Placements are fitted around the cached OSM building, street and trail footprints. Playing/gathering footprints reserve their planting clearance, preventing tree trunks and generic scatter inside the new facilities. The first actual-world review exposed building/court and tree/infield conflicts; the corrected layouts and their evidence are retained separately from that failed candidate.

Augusta Street's overlapping at-grade carriageways and join fans now have deterministic polygon ownership, so one road surface owns every overlapping patch. Raised decks retain their own crossings. The existing Peace Center cycleway ownership regression still passes. Real geometry, prepared city, launch caches, cooked static detail and quality-specific Party tile seeds are rebuilt for the changed source.

Moving vehicles use their full individual rendered bumper/mirror/height bounds. Parked cars use those same model-specific sizes and apply instance scale once with an orthonormal physics transform. Fast rider motion is swept against vehicle footprints, preventing a rear approach from skipping through a car between frames. Existing roof support and gentle rear/side contacts remain.

## Validation and limits

Evidence is under `build/b92/`. Focused checks exercise real Story movement, both wardrobes, Party controller ownership, complete rendered vehicle bounds, rear contacts at several headings, swept contacts, road ownership, court ramps and the actual asynchronous Story world. The integrated world fixture visits all destinations, checks all eight court floors, checks tree clearance and plays both chapters through real conversation hooks, including save migration and completion preservation.

Rendered reviews use native Godot's Compatibility renderer on an isolated software X11 display. They establish placement, camera framing and UI appearance; they do not establish a hardware frame-rate target or human controller feel. Existing platform/performance limitations still apply. No real player save/settings data or Steam configuration is used by the fixtures.

Reference material: [City trail network](https://www.greenvillesc.gov/swamp-rabbit-trail), [County trail map](https://wpstaq-us-west-2-media.s3.amazonaws.com/greenvillerec/wp-content/uploads/media/2025/11/swamp-rabbit-trail-map-november-2025-print.pdf), [Mayberry Park](https://www.greenvillesc.gov/mayberry-park), [Mayberry restoration](https://www.gmcnetwork.com/projects/mayberry-park/), [PKL Park](https://pklparkgvl.com/), [Southernside Brewing](https://southernsidebrewing.com/). The dialogue and low-poly scenery are authored game interpretations, not surveyed architectural replicas or a promise that every planned trail segment is open.

## Final release evidence

- Full smoke: **21 modules pass in 345 seconds**, `build/smoke/20261109-214337`. Final focused UI/content/feel checks pass again: four modules in 13 seconds.
- **87 focused feature checks**, **49 actual-world Story/layout checks**, **47 controller lobby checks**, and all fourteen Party costume variants/body combinations pass. Five explicit guest transition checks preserve the Party source and host save while removing Party wear on return to Story. Story motion passes 15 actual-input checks.
- The direct built-mesh Augusta audit finds **zero overlapping secondary carriageway findings** at the split. All **2,003 parked-car records** have orthonormal physics transforms; full pickup sizes are present. Existing Peace Center ownership checks pass.
- Four exact launch-cache qualities and four cooked static-detail qualities are regenerated and verified. New High/Ultra Party seeds derive from the actual frozen native pack across eight venues. Portable seed validation passes **458 High / 137 Ultra assertions**, and all five generator/provenance checks pass.
- Linux, Windows, macOS and Android exports pass their required/dependency/platform checks. Small ABI 4 installers pass; Android is 31,417,418 bytes and the Linux bootstrap PCK is 4,425,656 bytes. Full native content is 569,317,176 bytes, SHA-256 `eb27d7c49cab75c2e0b58ae04012a722279caa1a2e86c16ed583cf473086d7f7`.
- Web required-file validation finds **4,588 generated files** and 350 texture aliases; isolated load checks cover **4,080 scene roots / 4,408 dependencies / 225 instances**. Its 335,436,248-byte PCK is SHA-256 `173931d1a67ff5d5dab17720af258abffaa3453b866b9cae86126fc3d1bb3476`.
- Chromium SwiftShader runs the exact exported browser build at 1280×800, with cross-origin isolation, no script/page/resource errors, the version label and the corrected title menu. Evidence: `build/b92/final/browser/`. The connected Firefox session reports unavailable WebGL2; it is not treated as a game regression. No hardware performance or browser gameplay completion claim is made.
- All **796 frozen runtime text resources** remain byte-identical after the exports. Evidence: `build/b92/final/source-proof.json`. Generated assets come from the recorded Blender/import/cache bakes.

The first smoke still expected the removed Quick Party button, Story costume cards and the old six-chapter order. Its failure is retained, and the updated checks exercise the requested new behavior. The first actual-world review exposed placement conflicts, subsequently corrected. Historical clipboard/wardrobe fixtures also contained old six-costume and two-field assumptions; current fixtures cover all fourteen costumes and the expanded independent editor. Final evidence above uses the corrected source.

The first deployment stopped before channel activation when the server ran out of space. Guarded maintenance compared every byte of 45 unreferenced 2.57.0/2.58.0 server files against the retained release archive, rechecked all six live channel payloads, and removed only those redundant server copies. Available space rose from about 40 MB to 4.15 GB. Native 2.59.0, all browser rollback releases, the original release archive and unrelated services were preserved. Proof: `build/b92/final/storage/retire-plan.json` and `retire-result.json`; the failed deployment log is retained separately.

Deployment completed with browser release `20261110T032427Z`; `play` switches atomically to that directory. The final public check also exposed an expired certificate on the legacy `bmeares.com` update address. Its existing certificate was renewed and NGINX reloaded successfully, restoring verified HTTPS for installed clients. The build host's existing Certbot environment could not import its module, so this single-certificate recovery used an isolated temporary environment. Certificate validity now ends February 8, 2027. Evidence: `build/b92/final/legacy-cert-renewal-isolated.log`.

Final public verification passes: **six signed channels** across the canonical and legacy domains, **82 native server artifact hashes**, **seven HTTP range downloads**, all **15 deployed browser artifact hashes**, the landing-page version, browser cross-origin isolation headers and the relay health endpoint. Evidence: `build/b92/final/public-verification.json` and `verify-public.log`.
