# b73: online Party lobby (2.44.0)

Party setup is now a lobby: Invite online friends prepares a cold session and opens the existing room relay without starting a round. The same panel stays alive through preparation, preserving the selected game, Cup settings and participant loadouts. It displays the room code, Copy code and joining instructions, updates the roster with online names, and disables duplicate invitations/start/back while preparing. Extra local players must be removed before online hosting, preserving the one-player-per-device rule.

The lobby groups game preview, game/format choice and collapsed settings in one column and the six-seat roster with CPU tools in another. Smaller layouts stack the columns; Start and Back stay pinned below the scrolling content. Online guests see the roster and wait for the host. Receiving a round closes their lobby and restores gameplay. Returning from an idle standalone lobby ends the room and restores the title.

A Party marker in the existing version-authentication handshake establishes temporary guest save context before guest hello/spawn, so Party does not write guests' game slots. Host departure closes the waiting lobby and restores their prior context. The normal co-op handshake remains unchanged.

Validation:

- Real host and guest through a temporary WebSocket relay: 22 assertions pass (`build/checks/lobby-online/`). Covers cold preparation, unreachable relay/retry, preserved game/CPU choices, named guest roster, host-only start, guest waiting/round transition, host departure, exact guest save-context restoration and unchanged game-save files.
- Headless lobby previews pass for 1/2/6 humans at Deck, portrait and landscape sizes, with settings and custom playlists. Staging checks pass at Standard/Large/Larger UI scales. Join-cancellation regressions pass.
- Native Apple M1 / Godot 4.8 beta1 staging checks pass with fresh isolated userdata, all three UI sizes, six cards, real wardrobe portraits, controller customization and pinned Start. Screenshots/log: `build/b73-review/staging-final/`, `build/b73-review/native-staging-final.log`.
- Release smoke, exported platform checks and public update verification are recorded after publication below.
