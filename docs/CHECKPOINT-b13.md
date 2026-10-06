# Build 13: crowd culling and controller update

## Changes

- Crowds now render and simulate only within 100 m. The same cutoff applies on desktop, Steam Deck, and mobile.
- Entering a house suspends the ambient crowd and wildlife systems, then restores them on exit. Outdoor ambience, point sources, and one-shot outdoor sounds are stopped indoors.
- Fast travel waits for a 64 m landing ring; the outer scenery continues streaming after control returns.
- Sprint is bound to either trigger. R1 opens the postcard camera; R2 saves a postcard, and A hides the player while framing. L3 click now uses the hammock.
- The controls page presents gamepad or touch instructions when those inputs are present, without keyboard shortcut labels. The map close button and vehicle picker use device-appropriate prompts.
- Both books now show full passages with page numbers and next-page navigation.
- The existing Deck Steam shortcut retains its app ID and name. Its install target is now `/home/deck/Games/SwampRabbitSurfers`; a compatibility symlink keeps the prior b11 target working until Steam reloads its shortcut data. Existing library art remains installed.

## Packages

- Android: `build/b13-release/android/swamp_rabbit_surfers_b13.apk` (matching `.idsig` beside it)
- macOS: `build/b13-release/macos/swamp_rabbit_surfers_b13-macos.zip`
- Linux x86-64: `build/b13-release/linux/swamp_rabbit_surfers_b13-linux-x86_64.tar.gz`
- Steam Deck x86-64: `build/b13-release/steamdeck/swamp_rabbit_surfers_b13-steamdeck-x86_64.tar.gz`

The Linux and Deck archives use the same native executable, PCK, and Terrain3D library. The macOS ZIP integrity check passed; required-resource checks passed for Linux and Android. The Deck PCK SHA-256 is `8c923b139f72231eb57f7bdffd89ccfcaf7b7a7b67880816a99004a09e169f0a`.

For future Deck builds, replace the files in `/home/deck/Games/SwampRabbitSurfers`; do not create a new Steam shortcut. The saved game remains in Godot's user data folder and is separate from the install directory.
