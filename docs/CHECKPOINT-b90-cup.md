# b90 Greenville Cup — curved courses and riding feedback

The three Greenville circuits now have three linked bend sequences each. Their
road mesh, continuous safety rails, surface queries and host progress all consume
the same curved profile. No waypoint relocation, mandatory centre-line following,
scoring relaxation, or normal-play teleport was added.

The nine sectors keep the existing Greenville corridors and named landmark
turns. Unity uses broad riverbank esses; downtown uses gentler street chicanes;
West End uses a ballpark weave, District 356 esses and an Augusta chicane. Smooth
lateral transitions meet the street with zero offset, derivative and curvature.
Full-width racing lines may straighten portions of the gentler downtown bends;
this is an intentional line choice. Existing inside cuts and optional rollers
remain available. Flat alternating apex paint and three entry boards per course
make the new turns visible without adding physical kerb hazards or more HUD.

Cup steering now responds more readily to small analog input and limits yaw as
speed rises. Braking gives a tighter turning circle, while vehicle turn ratings
still distinguish skates/BMX from faster, heavier rides. The ordinary player
capsule owns all movement. CPU braking examines each upcoming bend separately,
so opposite turns cannot cancel out in its look-ahead calculation.

The existing two wardrobe rigs gain a restrained corner weight shift, speed
tuck and air counter-lean. Contact IK preserves soles, grips and limb lengths;
Reduced Motion removes the added modifiers. Short brake, tyre scrub, lift and
landing cues use nonpositional SFX voices, capped at two across a couch. A distant
Shared camera therefore does not mute owned control feedback. Cues and modifiers
are removed with the existing race-pose lease.

## Ownership and frozen source

Cup files: `game/party/racing_routes.gd`, `racing_venue.gd`,
`greenville_racing.gd`, `racing_hop_pose.gd`, plus new `racing_handling.gd` and
`racing_ride_sound.gd`. Root inserted the two Cup-only player hooks and owns
camera, jump, audio/music and release changes. Exact hashes are in
`build/b90/cup/source-freeze.json`; no Cup production edits followed that freeze.
The separate Shared dashboard correction below owns `racing_dashboard.gd` and
is frozen in `build/b90/cup/shared-hud-source-freeze.json`.

## Focused evidence

All checks use `tools/run_check.sh`, private XDG data and headless Godot. Final
native review is recorded below separately; these checks do not prove human fun.

| Check | Result | Evidence |
| --- | --- | --- |
| `check_b90_cup_geometry` | 36/36 | `build/b90/cup/geometry.json` |
| `check_b90_cup_controls --fps` | 4/4 | `build/b90/cup/controls.json` |
| `check_b90_cup_feedback` | 19/19 | `build/checks/check_b90_cup_feedback-20261109-004642.log` |
| `check_b87_racing_cpu --mixed-room` | 27/27 | `build/checks/check_b87_racing_cpu-20261109-003756.log` |
| `check_b85_racing_city_cpu` | 6/6 | `build/checks/check_b85_racing_city_cpu-20261109-003931.log` |
| `check_b89_racing_depth` | 29/29 | `build/checks/check_b89_racing_depth-20261109-004445.log` |
| `check_b87_racing_hops` | 16/16 | `build/checks/check_b87_racing_hops-20261109-004445.log` |
| `render_b90_cup --validate` | 62/62 | `build/b90/cup/native-headless-final/report.json` |

The geometry survey covers 3,639 centre/inside/outside samples and both safety
rails. Twenty-six zero-width rays at shared triangle vertices miss a numerical
seam; an actual 0.08 m support sweep at each identical location confirms solid
support at the expected height. There are no unsupported samples, rail
mismatches, or folded inside ribbon faces. The longest nearly straight segment
(curvature below 0.004/m) falls from 328 to 132 m at Unity, 176 to 88 m downtown,
and 130 to 32 m at West End. Minimum centre-line radii remain 11.23, 9.62 and
10.13 m respectively. New sequences contain 94–139 degrees of cumulative left
and right turning. `build/b90/cup/course-layouts.png` plots the measured profile.

Fifteen mixed CPU riders completed two laps with zero recoveries. A separate
ordinary bike CPU also completed both laps on the genuine streamed Greenville
world: Unity 121.70 s, downtown 105.55 s, West End 72.16 s, all with zero
recoveries. These are control/collision checks, not difficulty or fun ratings.

Owned-input capsule tests measured 22-tick yaw of 0.370 / 0.218 / 0.156 radians
from initial speeds 6 / 16 / 26 m/s; braking from 16 m/s increases turn angle to
0.319 radians while physically slowing the rider. Partial input makes a gentle
real curve. Feedback tests inspect genuine skeleton contacts, clip PCM bounds,
nonpositional audibility configuration, pause and complete teardown.

Initial parse failures, a corrected 8 mm extreme-pose contact excursion, and
the original headless render-driver failures remain in `build/checks/`. The
first driver run advanced all three new sectors under owned Input actions with
Shared view active and no recovery, but used a wrong duplicate-node-name count
and a closeup trigger above downtown's measured lean. The driver now counts the
actual Label3D text and captures the observed moderate corner lean. No gameplay
source or contact validation was changed for these driver corrections.
The final driver passes all 62 checks headlessly: owned riders advance 94.9–116.2 m
through each first sector with zero recovery and Shared view active at both
ends. Actual tap/held jump peaks are 0.300 / 1.886 m. This is transition and
physics validation; it does not count as rendered evidence.

## Native review

The first full b90 pack, SHA256
`8ea3681730347e27d6da804d54e591379ce8e0cf264153b8daa33131d278ac2a`,
passed 82 scripted native checks with 20 captures in
`build/b90/cup/native-final/`. All nine linked sectors, real corner lean, and
owned tap/held jumps were inspected. Native jump peaks were 0.366 / 1.904 m.
The road/rails/paint remain aligned and the linked bends are visible in the
actual Greenville world. Separate Bounce review passed 13 checks and three
captures in `build/b90/bounce-native/`; the enlarged transparent Bubble leaves
riders and connected pads visible during continuous physics.

The same-version editor runtime loaded that immutable full pack because the
release template rejects `--main-pack` and ignores the external QA `--script`
override. The failed release-template attempts are preserved separately in
`native-template-rejected/` and `native-template-adjacent/`; these captures are
not claimed as packaged-release-engine execution. Runtime, loaded library and
pack hashes are recorded beside the captures. Guards confirmed unchanged real
player data and pack files. Audio was muted; no listening or human-play claim
is made.

Manual review found a real Shared-view release blocker: the six approach/exit
images drew each rider's complete dashboard on the same viewport. The camera
itself framed both riders correctly. Those images are retained as failed UI
evidence even though the scripted movement checks passed.

The correction draws one course map and clock, plus distinct player cards
showing each local seat's name/color, place, lap, held item, remaining hops and
urgent warning. Map arrows retain local participant numbers. Common pickup
markers remain visible if any local rider can collect them. Split/single-rider
drawing and the existing Cup recap keep their original path. Root separately
removed the legacy Shared co-op pill during Cup play.

`check_b90_shared_racing_hud` passes 45 checks: disjoint geometry and readable
urgent text for 2–6 seats at six viewport sizes, actual independent six-rider
state, a real Popper warning and Bubble response, per-rider supply cooldowns,
unchanged ledger, and Shared/Split/single/recap dispatch. Existing recap/audio/
hop-budget presentation passes 37 checks. The older jank presentation check
passes 22 checks after correcting its stale flat-road comparison to compare
actual visible raised shortcut triangles against actual collision, allowing
less than 1 mm float conversion error. Initial fixture preload/parse errors and
the stale assertion failures remain in `build/checks/`.

The corrected full b90 pack, SHA256
`ebef72ee9373ad934281945e74d93755cf2db4b95fffecf7f9537de105ae1da6`,
passes 53 native checks and all eight manually inspected captures in
`build/b90/cup/shared-native-final/`. Two and six local seats at 1280×800 and
1280×720 show distinct readable cards, one map/clock, held inventory, exact hop
budgets, and no legacy co-op pills. Actual owned gear inputs consume exactly two
held items and produce the targeted Bubble/Popper warning; all event, rider and
skeleton physics remain live. The separate card states remain legible even
when several riders stand in the same projectile lane and receive warnings.

The final guard exited cleanly after 22.6 seconds with unchanged real player
data and full PCK. Same-version editor runtime remains the stated runtime
limitation. `source-provenance.json` ties the exact full-pack hash to its packed
compiled scripts and the reviewed frozen source manifest; exported `.gd`
resources are remapped, so empty runtime source hashes are explicitly not used
as source verification. No external game-source replacement was used. Pop GPU
ownership was released to Web review after the process and guard exited.
