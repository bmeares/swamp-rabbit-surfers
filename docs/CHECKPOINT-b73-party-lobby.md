# b73: online Party lobby (2.44.0)

Party setup is now a lobby: Invite online friends prepares a cold session and opens the existing room relay without starting a round. The same panel stays alive through preparation, preserving the selected game, Cup settings and participant loadouts. It displays the room code, Copy code and joining instructions, updates the roster with online names, and disables duplicate invitations/start/back while preparing. Extra local players must be removed before online hosting, preserving the one-player-per-device rule.

The lobby groups game preview, game/format choice and collapsed settings in one column and the six-seat roster with CPU tools in another. Smaller layouts stack the columns; Start and Back stay pinned below the scrolling content. Online guests see the roster and wait for the host. Receiving a round closes their lobby and restores gameplay. Returning from an idle standalone lobby ends the room and restores the title.

A Party marker in the existing version-authentication handshake establishes temporary guest save context before guest hello/spawn, so Party does not write guests' game slots. Host departure closes the waiting lobby and restores their prior context. The normal co-op handshake remains unchanged.

Validation:

- Real host and guest through a temporary WebSocket relay: 22 assertions pass (`build/checks/lobby-online/`). Covers cold preparation, unreachable relay/retry, preserved game/CPU choices, named guest roster, host-only start, guest waiting/round transition, host departure, exact guest save-context restoration and unchanged game-save files.
- Headless lobby previews pass for 1/2/6 humans at Deck, portrait and landscape sizes, with settings and custom playlists. Staging checks pass at Standard/Large/Larger UI scales. Join-cancellation regressions pass.
- Native Apple M1 / Godot 4.8 beta1 staging checks pass with fresh isolated userdata, all three UI sizes, six cards, real wardrobe portraits, controller customization and pinned Start. Screenshots/log: `build/b73-review/staging-final/`, `build/b73-review/native-staging-final.log`.
- Release smoke, exported platform checks and public update verification are recorded after publication below.


## PC input and first-person follow-up

Participant tags sample the rider's interpolated render transform, with interpolation disabled on the label itself, removing the mismatch between camera motion and physics-tick label motion. First-person owners also exclude their own overhead tag.

Left mouse click triggers the existing Party/Free Play primary action through unhandled gameplay input. Menu clicks, emulated touch events, other local players and expired clicks cannot trigger it. Keyboard/controller actions remain available. Shootout and Free Play shots use first-person camera aim; the host still validates direction, identity, cooldowns, origin and hits.

First-person look rotates the rider even at rest, with camera-relative walking/strafe movement and a stable on-foot eye height. Mouse response is lower and the camera-sensitivity default is 0.75 (range 0.2–2.0). The owner's camera excludes the complete local rig, while other cameras retain the full model. Online players choosing first person retain their own camera when other humans are present.

Focused validation: mouse/pause/input isolation and toy aim; imported-rig full-body masking and restoration; actual strafing motion; participant feedback; solo/shared/online camera selection; and three real ENet peers (60 assertions). Native Apple M1 first-person captures and mask tests pass (`build/b73-review/fps/`, `native-fps.log`).
