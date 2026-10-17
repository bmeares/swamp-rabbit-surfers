# b63 — Mary's full-screen Bike Valet

Version 2.35.0, Android 55, native ABI 4, Godot 4.8 beta 1.

Mary's bridge approach has two permanent warm work lights. They illuminate her
and the walkway in daylight and at night, including Basic/Low, independently of
the night-only streetlamp pool. Fixtures belong to her respawn node so hourly
NPC refreshes cannot duplicate them.

Accepting Mary's mission opens one full-screen Bike Valet scene. The festival
choice and inset dialog are removed. The viewport renders at its displayed size
with 4x MSAA and full 3D resolution; the UI has a compact progress line, one task
prompt, larger ticket labels, and a glowing legal route. Clicking a station or
using Y / Walk to task walks the actual aisle route and interacts. WASD, arrows,
stick, D-pad and held touch arrows remain available. Space joins F / A for taking,
parking, retrieving and returning bikes. The first bike is untimed and introduces
the complete handoff before arrivals and the shift clock start.

Any open rack accepts any bike without penalty. Tickets record the chosen rack,
including a requested bike moved to a different rack. A return counts only after
the parked bike has been retrieved and handed to its matching owner. Rack numbers
describe locations, not sorting requirements. Capacity counts all active bikes,
and an occupied rack cannot overwrite another ticket. Existing difficulty goals,
rewards and the legacy quest ID remain compatible with saves.

The original `parade_roll.ogg` arrangement loops on the user's Music bus. The
ambient and other mission music yield to the shared backing player. Valet has a
separate playback branch so the concert clock cannot pause its track. Pause pauses
the loop; leaving or completing the shift stops it and restores the rider/world.

Slash opens the developer console; the old Ctrl+Shift+F10 shortcut also works.
Slashes typed into an existing text field remain text. A mission jump without a
step prepares the chapter and its prerequisites, leaves the mission unaccepted,
and places the player 2.5 meters in front of the NPC, facing them. An explicit step
still stages an active step for recording, without opening its minigame.

Geometry cache inputs are unchanged. Eight compact cache headers are rekeyed from
2.34.0 to 2.35.0 with identical content bytes and all 42 source hashes verified.

Focused checks pass: 37 valet assertions cover untimed onboarding, Space, arbitrary
rack assignment and relocation, and complete legal walking shifts at all three
levels. The recording-console fixture passes 23 assertions, including Slash,
waiting for acceptance, before-NPC placement, bridge lights, save backup and timer
reset. The download-metadata fixture also passes.

Actual M1 Metal captures at 1280×800 and 1920×1080 confirm matching board and
render-target dimensions. A Low world playthrough captures Mary's approach by day
and at midnight, enters the mission through `start_quest`, walks the complete first
bike handoff with music, and verifies cancellation restores physics and stops the
track. The valet averages 61.1 FPS over its 120-frame sample at 1280×800. This is a
valet measurement, not a city performance claim. Player userdata is restored and
the render-box lock released. Evidence: `build/b63-review/`.

Final release gate: **SMOKE SUITE PASS: 21 modules in 239 s**
(`build/smoke/20261017-173545/`). The 33 rhythm assertions include the live
valet music processing branch, handoffs, reward progression and world restoration.
All four full exports pass package/dependency checks, Android signing, and the
macOS release-engine/sealed-layout check. Small installers pass assembly and Mac
verification. The actual Linux thin release launcher mounts a locally signed
2.35.0 content selection and reaches gameplay in 46,603 ms from isolated userdata;
this is a startup validation, not a performance comparison.

Published 2.35.0 on `stable-abi4.json` at https://bmeares.com/greenville/.
Linux/macOS updates from 2.34.0 are 947,148 bytes each; Android's patch is
7,129,980 bytes. Applying every published patch reconstructs the exact signed
new pack. Earlier ABI channels retain their 2.19.1/2.33.0 content versions and
receive current installer links. Source commits `6a55393` and `16a8b31` are pushed.
The latter includes the existing Steam icon/landing-page corrections and Deck
helper; the current game icon is used by Steam shortcuts and the page favicon.

Public HTTPS signature, byte/hash, download and landing-page verification results
are recorded in `build/b63-review/public-verify.log`; patch reconstruction and
channel checks are in `build/b63-review/patches-verify.log`.
