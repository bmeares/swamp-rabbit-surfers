# Build 12: Deck usability fixes and release packages

## Changes

- The title menu now appears before the city is built. World setup and shader pipeline warm-up run after Continue / New Game behind the loading screen.
- The map opens its search panel with focus when a controller is active. The map displays its right-stick pan, LB/RB zoom, A select, and B close controls. The search/results and park lists support controller focus.
- A missing quality preference now defaults to High on desktop; the startup probe no longer writes Low. Saved Low, High, and Ultra choices are preserved, and the Ultra memory cap was removed. World density and renderer selection apply on the next launch.
- The Eugenia Duke footbridge is one wider continuous deck extended 1.5 m at both banks. Railings remain visible but no longer have capsule blocking colliders across the path.
- Steam shortcut renamed `Swamp Rabbit Surfers`; its safe launcher entry is hidden. Installed portrait and hero art in the Deck Steam grid.

## Deck verification

Build 12 ran on the Deck with Vulkan Forward+ / Ultra. The controller harness passed 26 checks, including title focus, map search focus, map pan/zoom/back, gameplay entry, pause, taxi, shop, lifestyle, and photo mode. Evidence: `build/b12-qa/deck-controller.json` and `build/b12-qa/deck-controller-map.png`.

The game PCK SHA-256 is `e23a34b34cf9931c64a74771f9ae2bca057818a07ddcdda7ac78093c3b310e18` on both the Deck and Linux release. The b11 Deck folder was deleted after this check; the user's normal save was preserved.

## Packages

- Android: `build/b12-release/android/swamp_rabbit_surfers_b12.apk`
- macOS: `build/b12-release/macos/swamp_rabbit_surfers_b12-macos.zip`
- Linux x86-64: `build/b12-release/linux/swamp_rabbit_surfers_b12-linux-x86_64.tar.gz`
- Steam Deck x86-64: `build/b12-release/steamdeck/swamp_rabbit_surfers_b12-steamdeck-x86_64.tar.gz`
- Steam cover source art: `assets-src/steam/swamp_rabbit_surfers_cover.png`

Linux and Deck use the same native executable, PCK, and Terrain3D library. Required-resource checks passed for Linux and Android; Android APK has its matching `.idsig` sidecar. The macOS archive passed ZIP integrity validation.
