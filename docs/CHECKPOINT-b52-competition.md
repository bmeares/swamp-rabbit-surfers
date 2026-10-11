# b52 Party Mode

Implemented 2026-10-11. Session-only party games sit alongside existing local and online co-op.
No new autoload, global `class_name`, project settings, or imported assets are required.
The updater ABI boundary remains the existing main/Players and Net paths.

## Player flow

Title Play with friends or Pause > Friends > Party Mode opens the picker.
Add controllers or invite friends through the existing Friends menu first. Up to six riders compete;
additional online friends receive an explicit spectator message and fill a vacancy at the next stage.
Each local rider can apply a vehicle and tuning preset separately; online guests submit their own
selection to the host. The host starts, pauses, advances, replays, or ends the circuit.

The circuit rotates ring race → rooftop bumper bikes → toy shootout automatically. A first race
finisher, last standing bumper rider, or ten-tag shootout winner ends the stage promptly. A
60-second fallback timer ends unfinished stages. Results display the winner and session totals
for four seconds, then the next stage starts with a three-second countdown. Returning to a race
cycles Falls Park → Main Street → Unity Park. Results do not automatically pause the game;
Next stage, Pause circuit, and Return controls remain available to the host. Opening the menu
explicitly pauses the circuit until Back; only the host advances stages online. Original exploration
positions, individual loadouts, and accumulated match points survive every stage transition.

Controls follow the existing input actions and remapping:

| Action | Keyboard default | Controller default | Purpose |
| --- | --- | --- | --- |
| Gear | G | B | Fire the toy / use a race surprise |
| Bell | B | Touch bell button | Alternate fire / surprise |
| Use | F | X | Borrow station equipment; rescue to the last race ring |
| Jump, steering, sprint | Existing bindings | Existing bindings | Normal player movement |

Controller player actions keep the existing per-device `p2_`, `p3_`, `p4_` routing. Competitive
local play temporarily uses split views, restoring the previous shared-camera preference afterward.
Menus pause and restore the prior pause state; returning to exploration resumes play.

## Games and fairness

- **Ordered ring races:** Falls Park dash, Main Street sprint, and Unity Park trail. Ring coordinates
  come from contiguous shipped `game/data/world.json` trail and South Main Street polylines,
  rather than arbitrary landmark-to-landmark shortcuts. Checkpoints are ordered, swept across
  movement segments to avoid tunneling, and reject large position jumps until the rider returns
  to their last accepted position or uses rescue. Picnic markers identify surprise checkpoints.
- **Falls Tower bumper bikes:** a lightweight rooftop arena at the existing roof anchor
  `(51, 76.9, -87)`; the exploration secret/zipline references place the roof at 76.68 m.
  Bilateral collisions apply strong recoil and a comic fall/get-up animation. Leaving the rooftop
  eliminates a rider; the last rider remaining wins. The vehicle is always a bike.
- **Picnic playground shootout:** foam launchers, paint spritzers, and pickleball paddles, with
  scattered weapon and borrowed bike/skate/scooter stations. Server-simulated projectiles tag
  opponents, cause a comic ragdoll-style knockdown, and award points. World collision blocks
  shots; target colliders are handled separately from world occlusion.

Vehicles share balanced presets, independent of purchased gear, food buffs, sprint multipliers,
Rabbit Ears, or progression. Balanced: 14 m/s, acceleration 18, turning 120 degrees/s, two hops.
Nimble: 12 / 21 / 155, three hops. Cruiser: 16 / 14 / 95, one hop. Walking shootouts use 5.8 m/s,
acceleration 20, turning 200, one hop. Race rescue is cooldown-limited.

Original catch-up surprises are Tailwind (five seconds at 1.35 speed), Bubble (eight-second
protection), and Confetti (nearby opponents slow briefly). Riders at least two checkpoints behind
receive Tailwind. Only one item can be held, and boosts do not stack. Gentle play softens bumper
recoil and shortens Confetti slows. Three-second spawn protection, hit protection, and firing
cooldowns prevent repeated tags on a recovering rider.

Round ranks award session match points. Scores persist across rematches and game types; they do
not change Rabbit Bucks or saved progression. Stopping restores each rider's original location,
vehicle, available vehicles, hop allowance and modifiers. Saved location queries use the original
exploration position during competition. Ongoing scenes, parked/interior/carry sessions, active
world activities, trishaw rides, and time trials must end before a party game starts.

## Authority and lifecycle

`game/party/competition.gd` is a normal child named `Party` on every Main instance, giving RPCs
the same path on hosts and guests. It owns round clock, roster, pickups, ordered checkpoints,
projectiles, hits, elimination and scores on the host. Guests can submit their own loadout and
an action; the host derives their rider id from the RPC sender, validates cooldown and proximity,
and sends effects to the target rider's movement owner. Round state replicates five times a
second; delayed state requests handle new connections and late spectators, including results.

Existing co-op remains intact. Movement retains its existing peer-owned replication, so this is
friendly party authority validation, not a hardened competitive anti-cheat system. Local and
online co-op retain their existing separation: up to six local controllers or eight online co-op riders (six active Party Mode riders),
with one rider per online device. Solo rounds can be started for practice.

External exploration input isolation uses `party/input_guard.gd` and the existing main tick guards.
Host disconnect now stops the party before Net replaces the peer and removes riders. End, title,
and rematch clean up the transient course, toys, overlay, physics state and split preference.
Projectile tweens bind to the transient course node so cleanup cancels pending callbacks.

## Evidence

Fast isolated check (read-only shipped data, fresh user directory):

```sh
XDG_DATA_HOME=$(mktemp -d /tmp/srs-party.XXXXXX) \
  godot --headless --path game -s ../tools/check_party.gd
```

Final result: **36 PASS**, `PARTY CHECK PASS`, exit 0, no script errors. Covers individual presets,
normalized speed/hops, ordered checkpoints, catch-up, restoration, bumper recoil/elimination,
results/scoring, projectile tags, cooldowns, actual wall occlusion, spawn protection, rematch,
invalid requests, menu pause restoration, overlay replacement/removal, automatic three-stage circuit, prompt first-winner endings, timer fallback, six-player capacity, spectator promotion, and same-id rider replacement restoration.

`tools/check_party_net.gd` runs one ENet host, a playing guest, and a genuinely later connecting
spectator. Give each process a separate temporary `XDG_DATA_HOME`; share only `--dir=/tmp/...`.
Start `--role=host` and `--role=client`, then start `--role=late` after `results_ready` appears.
The harness uses port 17851 and a lightweight scene fixture, avoiding repeated full world boots.
All three processes exited 0: **28 PASS** total, no script errors or RPC path warnings. Covers
countdown/roster replication, guest firing routed to the host, authoritative recoil applied by
the target owner, results, late results spectator state, round-stop restoration, six active online riders, seventh-player spectator status, host-only automatic advancement, and promotion at the next free stage.

The smoke gate's `mod_scripts.gd` includes a fast normalized competitive loadout assertion.
`toy_visuals.gd` uses cached native ArrayMesh primitives: foam weapon/stand 156/192 triangles,
paint 204/240, pickleball 172/208, each in three material batches. The external input-guard check
passed with no script errors or leaks (`build/b49-building-nature/input-check3.log`).

Actual-world course surfaces, roof collision, native renderer screenshots, macOS GPU verification,
and the final full smoke/release gate are recorded by the integrating release agent. The lightweight
checks above do not substitute for those real-world checks.


## Touch and narrow-screen follow-up

`tools/render_party_ui.gd` is a lightweight native screenshot/layout fixture (no world boot).
It covers 1280×800, 640×360, 390×844 and 844×390, and captures menus, six-player HUD, automatic results HUD, and paused results menus (18 native artifacts).
Run with a temporary user directory and `-- --out=/tmp/party-ui --touch`; omit `--touch` for
keyboard/controller prompts. On macOS add `--rendering-driver metal`. The final isolated
headless run passed **56 assertions** with no script errors: eight responsive menu layouts,
visible walking fire/pickup, hidden unrelated exploration chips, actual touch press/release
through the bell action, and touch-specific prompts. Screenshot capture requires a native
renderer; the headless run validates layout and input only.

The touch bell stays visible while walking in a party round, is captioned Fire in shootouts and Item in races (hidden in bumper bikes), and its action
reaches the player rather than being diverted to the exploration bell. The touch Use control
still picks up equipment or rescues a race. Menu copy and live HUD prompts name the current
input device. Short game/tuning labels prevent the former 388-pixel minimum-width overflow
on a 390-pixel phone, and preset speed/acceleration/handling/hops are explained below the selector.

Preset UI presents rounded mph and comparative acceleration/handling language (no raw physics units). Native UI capture saves the rendered logical viewport region; this crops an unchanged backend swapchain to the requested portrait/landscape dimensions, rather than claiming the host window resized physically.

## Circuit regression follow-up

Final focused runs on 2026-10-11: `check_party.gd` 36 PASS, three-process
`check_party_net.gd` 28 PASS (logs `build/party-loop/net-{host,client,late}.log`),
`render_party_ui.gd --touch` 56 PASS, and `python3 tools/check_us_locale.py` PASS (204 files).
The network fixture uses four lightweight host-side stand-in riders plus two real playing peers;
the later third real peer exercises the seventh-player spectator path. It verifies actual RPC
replication, not six simultaneous human-operated clients. Six physical controllers and six human
online players are not claimed as tested. Party Mode currently retains separate local viewports
for all stages; shared-camera compact arenas are deferred until their bounds/framing are verified.

The native review found six-scoreboard-row overlap with results buttons on landscape phones.
Results now place controls beside the scoreboard in landscape and beneath it in portrait, while
gameplay touch buttons/joystick/look are suppressed (Pause remains). The focused UI fixture
checks actual rectangle intersections and control bounds at 390×844 and 844×390 for both input
prompt profiles. Capture dimensions use the explicit requested size, including all menu shots.
The automatic countdown continues without opening or pausing the results overlay.

Six-local-player gameplay now uses a compact three-line P1 HUD contained in P1's pane: stage/clock,
own status, and brief controls. Other panes use their own Party status pills instead of guest bucks;
exploration notes and the per-pane pills are hidden during full-screen results. The UI fixture
checks all three game HUDs against actual pane rectangles at 1920×1080, 1280×800, 390×844,
and 844×390 for both prompt profiles (24 additional checks, 56 total). Native final six-player
screenshots are handled by `tools/render_party_six.gd` and the release integrator.
