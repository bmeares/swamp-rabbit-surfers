# Build 14: Steam Deck Basic/Low performance pass

## Changes

- Steam Deck Basic/Low now uses the mobile foliage, forest density, and fade ranges.
- Deck and mobile crowd plus traffic budgets are reduced to 50% of the desktop budget. Far NPC visibility/physics culling from the preceding pass remains at 100 m.
- The benchmark accepts `--quality=Basic` and records Basic as a valid setting.
- The Deck launcher supports `--deck-basic` / `--deck-safe` and forwards benchmark arguments after `--`.
- Build 14 is exported for Linux/Deck, Android, and macOS. Deck and Linux share the same native x86-64 executable, PCK, and terrain extension.

## Deck status

The B14 files replaced the binaries in `~/Games/SwampRabbitSurfers`, the existing Steam shortcut's stable path. The shortcut name, app ID, and library art were left in place. Remote SHA-256 checks passed for every installed Deck file. The old B12 directory was already removed; the B11 compatibility symlink still resolves to the stable install.

The Deck's prior gameplay profile showed expensive CPU work in crowd agents and traffic, plus GPU frame times above 16.7 ms in an Ultra profile. This pass targets both by reducing handheld populations and using shorter Basic/Low foliage ranges. I attempted a Basic city benchmark through SSH, but the detached desktop launch stayed on the title/loading path at about 1 FPS and never reached measured gameplay. Those frames are not a valid 60 FPS result. The temporary benchmark backup was restored; the Deck's saved quality is Ultra again.

**60 FPS on Deck Basic/Low is not yet verified.** Run the benchmark from the Deck's foreground Steam session to get a valid gameplay measurement:

```sh
cd ~/Games/SwampRabbitSurfers
./launch.sh --deck-basic -- --bench --bench-secs=120 --bench-warmup=8 --bench-res=Auto
./launch.sh --deck-safe -- --bench --bench-secs=120 --bench-warmup=8 --bench-res=Auto
```

The benchmark restores `settings.json`, `save.json`, and `renderer_override.cfg` after a normal finish. Avoid starting overlapping benchmark processes because they share that backup directory.

## Artifacts

- `build/b14-release/steamdeck/swamp_rabbit_surfers_b14-steamdeck-x86_64.tar.gz`
- `build/b14-release/linux/swamp_rabbit_surfers_b14-linux-x86_64.tar.gz`
- `build/b14-release/android/swamp_rabbit_surfers_b14.apk`
- `build/b14-release/macos/swamp_rabbit_surfers_b14-macos.zip`
- `build/b14-release/SHA256SUMS`
