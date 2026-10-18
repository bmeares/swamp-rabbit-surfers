# b69 / 2.40.0 — bridge contacts and mission recovery

Fixes the Main Street bridge collision report, protects mission restarts from
staying behind a black transition, and replaces Ben Lord's demo recording.
Native/content ABI remains 4; Android version code is 60.

Vehicle knock tests now intersect the rider's vertical body span with each
vehicle's actual world base and roof height. Cars use their road/deck height,
never the rider's height as a fallback. Crowd push-out also checks world height
for people, cars, trolleys and pedicabs; bus footprints include their base height.
A rider below an overpass cannot be pushed or knocked by traffic overhead, and
a rider on the deck cannot contact a vehicle below. Falling onto a vehicle roof
still lands and carries the rider. Traffic obstacle braking and downed-rider
holds use height too, so a pedestrian below the bridge does not stop cars above.

The reported Deck session was still running. Its black frame and log were
captured, and all player JSON files were backed up before closing that session.
The saved Hard Shannon mission had already been reset. The running release did
not expose its live scene state, so the exact suspended statement could not be
read from that session. A normal isolated retry of that save completed in about
three seconds; that alone does not reproduce the reported failure.

An isolated unavailable-destination probe on the Deck exposes a concrete bug:
the retry reports `reset=true`, `fade alpha=1`, `ring=0`, but **`parked=false`**.
Closing conversation/activity panels releases the parked state after the retry
sets it. Input and gravity can then move the rider and streaming focus while
the old landing is still awaited indefinitely under black. The retry now
reclaims parking and zeros movement after all panel cleanup, before relocation.
This is a reproduced recovery failure path; the original live session's exact
trigger was not recoverable from its exported-process state.

Recovery also refuses a new pause menu while a retry is in progress, and an
input-disabled fade no longer consumes pause input as if it were a story scene.
Destination collision waits have a 30-second deadline and recheck the rider,
world and difficulty after suspension. If the destination cannot finish, the
rider returns to the prior safe origin, the fade clears, and the mission remains
restarted with directions to its giver. Cancellation clears the fade and parked
state. Required collision is never skipped at an unavailable destination.

The new track comes from `/mnt/data_pool/srs-scratch/Gymnopede_Loop.mp3`, the
230.4-second recording supplied on 2026-10-18. It replaces the 76.8-second demo
in the existing mission/Party resource path, preserving original tempo and the
entire recording. A constant -12.2 dB conversion gain matches the prior resource
at approximately -26.8 LUFS / -12.6 dB true peak, retaining the existing mission
trim, Party gain and volume controls. Source/encoded SHA-256 hashes are in
`game/assets/v3/audio/missions/manifest.json`. The source stays under assets-src;
the replacement encoded recording is included in this commit.

The Music credit now reads: **Music by Ben Lord. "Greenville" by Steve Eager.**

## Validation

The focused contact fixture passes 17 checks: walking/cycling below, on and
above a car's deck; no false downed-rider holds; preserved roof landing; and
trolley push-out on separate levels. The smoke gate checks height separation,
the exact replacement track hash/duration, pause rejection during retries,
mission restart completion, fade disposal and returned control.

The isolated headless recovery check passes in 107 seconds, including startup,
a Hard Shannon retry, pause rejection, an intentionally disabled destination
stream, parking throughout the covered wait, the 30-second fallback and safe
origin restoration. This diagnostic deliberately pauses the tree too, so the
deadline is checked even during an external interruption. Log:
`build/checks/check_b69_recovery-20261018-121624.log`.

Final smoke: **21 modules PASS in 258 seconds**, including the parking regression
and removal of the retry fade. Log: `build/smoke/20261018-121828/summary.txt`.

The final **headful Steam Deck check passes all 12 assertions** on Ultra / Forward+
at 1280x800, using the matching 4.8 beta 1 editor runtime and isolated userdata.
It checks the actual Main Street underpass/deck heights and the real car height
sampler: the bridge car neither knocks nor pushes the walker beneath it. It also
checks the exported track length/credits, a Hard Shannon restart, pause rejection,
parking during the covered wait, and recovery from an intentionally stalled and
paused destination. Both the normal retry and safe fallback show the world and
HUD again in reviewed captures. No GDScript errors occur; engine exit resource
diagnostics are retained. The earlier diagnostic fixture's untyped-array error
was corrected before this final run. Evidence:
`build/b69-review/deck-recovery-final/` and `deck-recovery-final-driver.log`.

The full Linux export is byte-identical to that tested content:
`5121c9494f953b66474f4f0cc0a7097ff30acb07a302bf5fa6c9291e1b4b226a`.
The shipped release engine remains
`93cdaedf75fb5b5fd244fb8c3348b0fefde893eff85e0de382e1b9970d58ddf3`.
These are focused recovery/contact checks, not new cold-route FPS benchmarks.

All Linux, macOS, Windows and signed Android full export checks pass, including
prepared-city provenance, required contents, dependency loading and the matching
release engines. Windows/macOS/Android GPU behavior was not physically tested.
All 14 real player JSON files still match the captured live-session backup after
the isolated Deck checks.

Small launchers and the macOS release-engine verification pass. The preserved
updater Linux content still matches the tested SHA-256 above.

All final SHA256SUMS checks pass. Published **2.40.0** on the signed ABI-4
stable channel at <https://bmeares.com/greenville/> on 2026-10-18. The Linux
patch from 2.39.0 is 5,518,242 bytes; compatible older ABI-4 versions also have
patches. Legacy ABI-2/ABI-3 content channels retain their compatible versions.
Log: `build/b69-review/publish-final.log`.

HTTPS verification passes for every published content pack, delta patch and all
four installers, including signatures, byte counts and SHA-256 hashes. Landing
links/icon and the compatible legacy channels also pass verification. Log:
`build/b69-review/public-verification-final.log`.

The Deck has the signed 2.40.0 installer and verified active content. Steam is
running again in Gaming Mode; shortcut ID 3952275896, controller identity and
artwork are preserved. All 14 player save/settings JSON files match their
pre-install hashes and the original live-session backup. Log:
`build/b69-review/deck-install-final.log`.

The actual installed executable passes the isolated headless native startup
check (`NATIVE_LAUNCH_SMOKE okay=true`, exit 0), with no GDScript errors.
Known Skeleton3D disconnect and exit resource-leak diagnostics remain in its
log. Player JSON fingerprints are unchanged after this final check too.
Log: `build/b69-review/deck-installed-smoke-final.log`.
