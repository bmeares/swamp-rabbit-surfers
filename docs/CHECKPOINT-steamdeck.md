# Steam Deck native bundle (b10)

October 1, 2026. The user reports that the b10 Linux executable launched directly on Steam Deck stalls on the loading screen. This is not a Proton launch. The cause remains unconfirmed without a device log.

Steam Deck uses an AMD Zen 2 APU and the native Linux x86-64 export is the appropriate architecture. Building on the development workstation does not require SSH or an ARM export. References: [Valve hardware specifications](https://www.steamdeck.com/en/tech/deck), [Steam Linux platforms](https://partner.steamgames.com/doc/store/application/platforms), [Valve device testing workflow](https://partner.steamgames.com/doc/steamdeck/loadgames).

## Artifact

build/b10-release/steamdeck/swamp_rabbit_surfers_b10-steamdeck-x86_64.tar.gz

Built with python3 tools/build_steamdeck_bundle.py. This is a Deck launcher bundle containing the existing verified b10 x86-64 executable, PCK and Terrain3D library, not a newly compiled CPU port. All three native files match their b10 Linux originals by SHA-256. Archive checksum verification and normal/safe launcher argument tests passed, including a folder containing spaces and missing companion-file handling.

Extract the whole archive. Run launch-safe.sh in Desktop Mode for diagnosis. This selects the Mobile Vulkan renderer and Low detail for that process at 1280x800 with a 60 FPS cap, enables performance logging and preserves existing saves. Normal launch.sh uses saved/default quality and renderer. Both capture console output and library diagnostics to ~/.local/state/swamp-rabbit-surfers/deck-*.log (or XDG_STATE_HOME/swamp-rabbit-surfers).

For Gaming Mode, add launch.sh as a Non-Steam Game and use the native Linux launch path. Proton targets Windows executables; it is unnecessary for this package. Controller behavior and a Steam Input layout have not been validated on Deck.

## Diagnosis and limits

The user's direct b10 launch rules out forced Proton and the known b9-only atlas omission. All three files need to remain together. Source inspection shows loading waits for world construction, nearby terrain/scene streaming and graphics pipeline warm-up; a stall can occur at any of these stages. No particular stage has been identified on this Deck.

The executable is x86-64 ELF. Local symbol inspection found maximum GLIBC requirements of 2.28 for the engine and 2.29 for Terrain3D, plus GLIBCXX_3.4.29 for Terrain3D. This is an inventory, not proof of compatibility with the Deck's actual SteamOS/runtime libraries; the launcher records its library resolution.

No Steam Deck GPU/runtime execution or Deck Verified review occurred. Full-world headless forced shutdown allocator failures remain documented in the b10 checkpoint. This sandbox lacks device/network socket access for ADB/SSH testing. The user was asked to run the safe launcher and provide the final 100 log lines, including whether it also stalls. Those logs are needed to distinguish a resource failure, runtime library issue, scene-loading stall or graphics compilation problem.
