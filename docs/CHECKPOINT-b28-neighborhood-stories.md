# A City Worth Showing Up For · b28 neighborhood stories

Three optional chapters open after Mike. Existing quest IDs, numeric step counts and Knox's twelve legacy prerequisites remain intact. Completed Knox saves automatically discover the new optional chapters; a truly complete story has completed every authored story quest.

Make Greenville Cleanville follows June's volunteer route through Unity's picnic, playground and welcome paths. Players walk beside twelve visible pieces (three, four and five per stop) and Use to bag them. Paper/can meshes disappear, a pickup spark and tone confirm collection, and a carried sack shows the volunteer role. Counts save per step, cleaned stops save per slot, and streamed support refreshes once per second within 80 metres. Returning to June awards 450 Rabbit Bucks, a keepsake, and the existing permanent Swamp Rabbit Trail Flask (20% faster energy recovery); duplicate ownership cannot charge again.

Reedy Relay follows six Unity checkpoint handoffs around Unity’s east bank from Devon’s welcome cart, with readable next markers and an elapsed timer. Bronze allows 240 seconds; Silver 90 and Gold 55 are optional. Each checkpoint needs one second stopped; the existing actual-distance, mode and fast-travel recovery guards apply. Menus pause active time. Failure or explicit Help retry costs nothing. Completion awards 500 Rabbit Bucks and existing BWG Smooth-Roll Bearings. Completed missions expose practice from the World Missions board, backed by separate temporary route state; practice updates the per-slot personal best without resetting or paying the completed quest. The route stays on the east bank: playground path, dry splash-pad path, east corner, north return, welcome approach and the cart. Existing road arrows direct players around buildings. Initialized-water sampling found no unsupported water along any of the six legs. The 304.2-metre direct circuit measures 83.1 seconds at a steady four metres per second including six holds; the four-minute Bronze threshold leaves room for road detours and learning.

Step Up to the Plate introduces fictional Coach Lena at the exterior Fluor Field approach. The sibling batting module uses the modeled diamond, ten pitches and four contacts; free retries and practice cannot duplicate rewards. Completion awards 500 Rabbit Bucks, a signed ball keepsake and the existing Blue Ridge helmet. The coach/clinic are explicitly fictional and unaffiliated with the Greenville Drive.

Mike's delivery introduction connects the neighborhoods to the opening. June's personal branches emphasize welcome and learning; Devon contributes invitations; Lena contributes a beginner clinic. Existing music/parade descriptions now state their actual thresholds (40% concert cues; 27 of 48 parade cues). Knox's closing dialogue brings these contributions into the final community opening without requiring new chapters on old saves.

Validation: `tools/check_content.py` and `tools/check_world_missions.py` retain mirror, graph, prerequisite, source, place, layout and activity checks with explicit cleanup/trial/batting schemas. `tools/check_b27_story_guidance.gd` passes 22 assertions including complete legacy finale discovery. `tools/check_b28_neighborhood.gd` exercises physical pickup, cleaned-state serialization, authored route feasibility, medal/PB behavior, isolated completed practice and free retry on the actual host.

Final evidence lives in `build/b28-qa/`: legacy mission runtime passed 113 assertions after disabling unrelated calendar photo rewards in its exact-currency fixture; neighborhood footing passed 52 assertions including all eleven streamed support/capsule checks, exact 450/500 rewards, duplicate-talk rejection, owned-perk repair without cash, and completed practice completion without replaying rewards. The final river audit explicitly binds Interact and requires populated river segments; earlier uninitialized-water and blank-intro captures are superseded by final validation. Existing renderer teardown leak messages are recorded after test completion.

The final initialized-water/footing process exited 0. Fresh guidance also exited 0 with 22/0. The accepted actual OpenGL cleanup image is `build/b28-qa/cleanville-render.png`; the corrected capture has paper/cans resting on the path, a carried bag, and the live mission card. `cleanville-capture-probe.log` is exploratory evidence only: its cash baseline included an unrelated +200 discovery token during the capture frames. Final reward checks take their wallet snapshot immediately before each conversation and assert the exact +450/+500 delta, then no duplicate payment.

## Batting scene and underlying stadium repair

`mission_batting.gd` uses a temporary copy of the actual Fluor Field model while
suspending the outdoor scene, preserving the player's entrance position. It
restores player visibility, movement state, camera, clock and outdoor nodes on
completion or cancellation. Ten pitches vary in approach time and target height;
a gold timing band, visible ball and early/late feedback teach the single swing
action. Four contacts pass. Saved rounds consume an attempted current pitch on
close, preventing repeated-contact farming. Personal bests persist per slot;
completed practice never pays story rewards again.

The original field had a broad underlay beneath turf only 1 mm above it, and its
small turf tiles caused distant atlas mip levels to bleed other material cells.
`assets-src/build_fluor_field.py` now clips non-overlapping turf tiles to the field
boundary and samples stable center swatches for broad mowing stripes. Decorative
dirt/diamond/chalk layers have clear separation. This repairs the normal world
asset as well as the practice scene. No global texture filtering or native
settings changed. Final Fluor GLB: 13,184,152 bytes, 144,857 visual triangles,
4,136 collision triangles; SHA-256
`73b9d43ac244bf5307b78546bb4a3ae1f3806322dc696207772632e7914e239e`.

`build/b28-batting-qa/render.log` passes 115 assertions with actual native keyboard,
gamepad and screen-touch events, disk resume, retry, result acceptance, personal
bests, no-payout practice and scene restoration. Six serialized surface checks
pass in `tools/check_b28_fluor_surface.py`; asset validation also passes. Accepted
landscape/portrait gameplay captures are `action-1280x720.png` and
`action-720x1280.png`. `surface-normal.png` is the isolated final field; flat and
no-LOD variants established that the last artifact was atlas sampling, not stale
imports or mesh LOD. Earlier exploratory failures are superseded by these final
checks. Source and asset edits were frozen before release export.
