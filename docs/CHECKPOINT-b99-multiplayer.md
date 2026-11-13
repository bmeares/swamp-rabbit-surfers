# b99 / 2.62.5 — camera controls and multiplayer staging

Content update, ABI 5, Godot 4.8 beta 3; Android version code 90.

Pause → Controls → Controller sensitivity now includes **Separate camera from
movement**, enabled when no preference is saved, including upgraded installs.
Steering no longer rotates the third-person view or recentres it after idle;
right stick, mouse and touch control the view independently. Mounted first-person
look also stays separate from steering. Turning the option off restores the
following camera. The existing flight axes and on-foot first-person controls
retain their respective roles. Preferences apply live and persist in settings.

One shared capacity and palette supports twelve local riders, Party participants
and network room occupants. Joining, owned action maps, reconnects, profiles,
remembered sessions, CPUs, Quick Party and team assignments use that capacity.
Split layouts grow to four by three in landscape or three by four in portrait;
real display-pixel viewport sizing remains intact. Dense racing HUDs keep their
position, gauge and item controls apart. Twelve first-person owner layers fit
within visual layers 8–19, leaving foliage and Photo Mode's layer 20 separate.

Party and the co-op mini lobby give each controller a coloured hand with a player
number. Left stick moves it, D-pad snaps between permitted controls, A selects,
right stick scrolls, and Y opens that controller's own rider. Hands never inject
a shared mouse event or change another controller's focus. Guests can edit only
their own rider; shared settings, CPUs and starting remain host controls. Private
simultaneous Party editors keep their existing A-ready / B-undo behaviour.
Layout-aware initial positioning prevents hands stacking during menu creation.

The title's Play with Friends → Play on this screen now stages a visible roster
before loading. Players can join as Guest or use a saved rider and select/reopen
their wardrobes. P1's pre-game wardrobe stays staged until a game is selected;
opening it does not write an unselected slot. Already-connected controllers can
be assigned with Start or the explicit pairing button. The in-game Friends page
now accepts join input; it had been omitted from the permitted setup screens.
The pairing page scrolls and wraps its twelve seat indicators on small screens.

The P2 visibility investigation reproduced an underground rider stranded after
falling velocity reached zero. Recovery now handles that case and resets the
camera and movement; parked/interior riders retain their intended positions.
A rebuilt local wardrobe or vehicle also keeps its mesh detail immediately,
instead of waiting for the periodic co-op pass. Friends offers **Regroup local
players** to bring the crew beside P1 outside a competitive round. The user's
exact disappearance sequence was unknown, so this evidence establishes the
reproduced case rather than every possible visibility failure.

Online Story joining used each machine's independently chosen Unity Park or
saved position. The host now sends a collision-checked position beside P1 and
P1's heading in the MultiplayerSpawner payload, and that payload overrides the
guest's old saved position. Hosting from an ongoing game also retains P1's
current transform. Existing integer spawn calls remain supported, and Party
launch positioning retains its existing override.

Downtown Chase now awards close-call points in both rotating pursuit and online
hide-and-seek. A vulnerable runner within line of sight earns +1 per two seconds
within 40 ft, or +2 within 20 ft. Active tag/dive contact takes precedence;
distance, cover, invulnerability and role changes reset unfinished progress.
The final rotating-pursuit heat doubles this to +2/+4. The host owns awards,
replicates feedback counters, and displays a countdown plus a Close Call pop.
Classic captures retain earned bonuses alongside survival credit; surviving
hiders use bonus points to break ties. A long stall cannot generate a backlog
of rewards. Lobby help and the Close Call award explain the rule.

Both hiders and searchers now have a north-up radar with downtown street
geometry, a white self/heading marker, red searchers, teal hiders, 20/40 ft rings,
and current yellow ping markers. Individual views cover 100 ft; shared screens
use one radar that expands to fit the local group. Nearby blips are visible to
both roles, including through cover, while close-call scoring still requires
an actual clear line of sight. Each split view receives its own player focus.
The HUD reserves room beside the match card and below split-player labels.
Radar rendering is read-only, refreshes at 10 Hz, and uses a spatial index for
nearby street segments. Results, menus and other events hide it.

Validation:

- `check_b99_multiplayer`: 63 checks, including independent look/steering,
  right-stick input, united preference reload, mounted first person, 2–12 split
  geometries at landscape/portrait sizes, twelve HUD chips, saved profiles,
  six-per-team assignments, twelve lobby hands and controller ownership.
- `check_b99_coop_lobby`: 15 checks through the actual title staging page,
  wardrobes, staged save isolation, pending guest appearance, distinct hands,
  and already-connected controller joining from the actual Friends page.
- `check_b99_coop_visibility`: 16 checks using real player meshes/cameras, five
  vehicle modes, immediate detail, regroup, stopped/falling underground recovery
  and all twelve first-person owner masks. The underground checks failed before
  the recovery change and pass afterward.
- `check_b99_rounds`: 15 checks covering twelve active humans through start and
  preparation of all seven supported events, plus twelve Cup assignments.
- `check_b99_online_spawn.py`: two actual ENet processes using the shipped
  MultiplayerSpawner/player spawn functions. Both see P2 1.8 m beside P1 near
  South Main, despite the client's old Unity Park save, with P1's heading and
  stable owner synchronization. Logs: `build/b99/online-spawn/{host,client}.log`.
- `check_b99_chase_points`: 20 checks for cadence, both distance tiers, progress
  resets, tag/dive precedence, protection, visibility, role changes, pause,
  authority, double scoring, multiple searchers and bounded stall rewards.
  `check_b99_chase_integration`: 8 checks through the real game in pursuit and
  online hiding rules, including HUD text, capture, standings and feedback
  deduplication. Existing `check_b88_pursuit` and `check_b93_downtown` pass.
- `check_b99_chase_radar`: 14 checks for real street indexing, shared/split
  layouts, both role colours, self markers, bounded range, live/expired pings,
  non-authoritative guest rendering without state writes, and visibility after
  event changes. Geometry fits 2–12 views in landscape and portrait. Inspected
  software-rendered HUD captures are under `build/b99/radar-screens/`.
- Existing controller join/ownership, twelve-view lifecycle, Cup lobby layout,
  first-person body and Party label checks pass. Release smoke also covers the
  mini lobby, separate-camera preference and twelve viewport rectangles.
- Software-rendered lobby and real P1/P2 split-view stills were inspected:
  `build/b99/screens-final2/` and `build/b99/rider-screens/`. P2 is visible in both
  views on foot, bike, skates, scooter and jetpack. This is UI/rendering evidence,
  not a physical-controller or hardware FPS measurement.
- Before the Downtown Chase request, all 21 smoke modules passed in 343 s,
  including save/reload (`build/smoke/20261113-153126/`). Its in-progress exports
  were stopped before publication so the Chase change could ship in the same
  version. The final gate and rebuilt artifacts are recorded below.

Pre-radar gate including Downtown Chase scoring: `SMOKE SUITE PASS: 21 modules in 356 s`,
including save/reload and US locale checks. Logs:
`build/smoke/20261113-154740/`.

Final radar-inclusive gate: `SMOKE SUITE PASS: 21 modules in 326 s`, including
save/reload and US locale. Logs: `build/smoke/20261113-160857/`. The exports were
rebuilt from this final source before signing/publication.

All four platform packages and checksums passed the release builder, including
required resources, pack loading, macOS engine verification and the native Linux
launch check (`build/b99/build.log`).

Small installers passed export/signature checks (`build/b99/launchers.log`).
An interrupted Windows export left a 405,520,496-byte temporary pack. It was
removed before publication; the Windows archive was rebuilt, CRC-verified with
one final PCK, and checksums regenerated. The archive dropped from 761,685,167
to 470,880,636 bytes (`build/b99/windows-cleanup.log`). The release builder now
removes these interrupted-export temporary packs before archiving resumed
Windows exports. This packaging correction did not change game content.

Published and deployed 2.62.5 on 2026-11-13. Both public ABI-5 channels
(`swamprabbitsurfers.com` and `bmeares.com/greenville`) passed signature/version
verification. All 16 download-length/checksum checks passed. The Linux patch
from 2.62.4 downloaded and hash-verified at 1,336,077 bytes, and the public
landing page advertises 2.62.5. Evidence: `build/b99/publish.log`, `deploy.log`,
`live-verification.log` and `live-verification.json`.
