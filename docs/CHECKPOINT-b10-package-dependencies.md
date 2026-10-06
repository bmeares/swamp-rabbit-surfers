# b10: repair packaged Spinks bridge textures

September 30, 2026. Godot 2.0.4; Android version code 5. Linux, Android and macOS native builds supersede b9. Three.js remains paused. Web b9 contains the atlas and is not affected by this omission; the published web release remains b8.

## Failure and fix

The user's Fedora 44/Iris Xe launch reached native cache replay, then failed to load unity_park_bridge_west.glb. The b9 bridge regeneration restored references to unity_atlas_albedo.png, unity_atlas_orm.png and unity_atlas_normal.png, while all three native export presets still excluded those atlas files. The export contained the scene but omitted its dependencies. Earlier file inventory/alias checks accepted those explicit exclusions and did not verify the actual scene reference graph. This was a packaging defect, not an Ultra/Vulkan compatibility diagnosis.

b10 removes the obsolete atlas exclusions from the native presets. Bridge geometry, path openings, saves and quality choices are retained. The app version participates in startup cache keys; tools/rekey_launch_cache.py verified every cached geometry input against the manifest and migrated the four cache/landmark metadata pairs to 2.0.4 keys without changing their contents. This avoids invalidating the verified caches for a packaging-only change. The application/Android version increases so an install over b9 is supported.

## Regression check

New tools/check_pack_load.py creates a separate minimal Godot project, mounts the shipping resources, and recursively checks every imported GLB's dependency paths. The source checkout is not mounted and cannot supply missing textures. The original b9 Linux PCK reproduces exactly the three missing atlas references. b10 Linux passes with 4,033 scene roots, 4,358 checked dependency resources and 169 instantiated landmark, foliage, hero and Craftsman scenes.

Linux and extracted macOS PCK checks load and instantiate scenes in the headless renderer. Android checks use the APK's actual assets (with only the assets/ container prefix removed in a temporary ZIP), verify dependency closure, and do not claim Android GPU-format execution. APK signature, archive integrity, inventories and checksums are checked separately. The exporter runs these checks before accepting the native release.

Evidence: build/b10-qa/cache-rekey.log, package-before.log, linux-pack-load.log, android-pack-load.log, macos-pack-load.log and release-build.log.

## Packages and limits

- Linux: build/b10-release/linux/swamp_rabbit_surfers_b10-linux-x86_64.tar.gz
- Android: build/b10-release/android/swamp_rabbit_surfers_b10.apk
- macOS: build/b10-release/macos/swamp_rabbit_surfers.zip
- Checksums: build/b10-release/SHA256SUMS
- Rebuild: python3 tools/build_b10_release.py

Keep all three Linux archive files together. Both cold and packaged-cache headless executable tests reached world loading without the former missing-resource errors, then aborted in allocator cleanup at forced shutdown. The cached Ultra launch replayed in 235 ms on the main thread (593 ms unpack off-thread). The teardown abort remains unresolved and must not be counted as a clean executable-test pass. Desktop menu/window quit already uses an OS-level process exit; these forced headless tests use SceneTree teardown. Neither test establishes graphical Fedora behavior. No Fedora GPU or macOS hardware execution occurred in this session. USB/ADB and browser launch remain blocked by the current sandbox, and /var/www is outside its writable roots. These resource checks do not establish device frame rates or visual shader correctness. For host-side phone testing, tools/test_b9_phone.sh accepts SRS_PHONE_APK to select the b10 APK without clearing saved data.

After signature, archive, resource and checksum checks, run python3 tools/prune_old_builds.py --failed-release 9. Keep b8 and b10 native releases plus b8 and b9 web exports. The forced headless teardown failure remains documented rather than being counted as passing. b9 native packages are broken and must not be used as rollback. QA logs remain available.

## Steam Deck

[Steam Deck launcher bundle and diagnosis](CHECKPOINT-steamdeck.md): build/b10-release/steamdeck/swamp_rabbit_surfers_b10-steamdeck-x86_64.tar.gz. It reuses these native x86-64 assets and includes normal/safe launchers plus log capture. The reported direct-executable loading stall awaits Deck logs; no on-device verification is claimed.
