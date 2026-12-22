# Terrain3D bindings for Godot 4.8

Source: TokisanGames/Terrain3D v1.0.2-stable, commit `0077405b52e353c5e5dc3a094e7ede49833ba6fe`.
Its pinned godot-cpp submodule is `6388e26dd8a42071f65f764a3ef3d9523dda3d6e`.

Apply `terrain3d-godot48.patch` to that checkout. Godot 4.8 rejects the asset
`set_name`/`get_name` and region `duplicate` bindings because inherited members
already exist. The patch gives those native bindings distinct names while
preserving the asset `name` property and the C++ implementation. The game's
asset-dock scripts use `get_asset_name`. This uses the extension's existing
backward-compatible GDExtension API; it does not access private engine structs.

Build with SCons (for example `uv run --with scons scons`) from the patched source:

```
scons platform=linux target=template_debug arch=x86_64 -j16
scons platform=linux target=template_release arch=x86_64 -j16
scons platform=windows target=template_release arch=x86_64 -j16
scons platform=android target=template_release arch=arm64 -j16
scons platform=macos target=template_debug arch=universal macos_deployment_target=11.0 -j8
scons platform=macos target=template_release arch=universal macos_deployment_target=11.0 -j8
```

Windows needs MinGW-w64 with static C++ runtimes. Android was compiled with NDK
28.2.13676358, exposed through an isolated SDK's `ndk/23.2.8568313` symlink because
the pinned godot-cpp build script selects that path. The macOS commands above use
Apple’s compiler and include Intel and Apple silicon. Set the deployment target
explicitly so an SDK upgrade cannot silently raise the operating system requirement.
Linux uses Ubuntu 22.04's GCC 11.4 and glibc 2.35 inside a Docker container,
not the development host's newer runtime. Use a clean source/object directory
for each toolchain. Verify the resulting ELF symbol versions before packaging.
Copy the matching files from `project/addons/terrain_3d/bin/` into the game's
addon bin directory. Only the four published platforms are rebuilt here; iOS and
Web are outside this release. Binary hashes are recorded in the release's native
boundary manifest. Terrain3D retains its existing MIT license.

Before importing a fresh Godot 4.8 game checkout, run
`python3 tools/configure_texture_streaming.py --write`. It selects world textures for the
new `streamed_texture_2d` importer without converting UI images.

## Full Mac app for 2.66.1

The ABI 7 launcher was built with a terrain library targeting macOS 26. Its
Info.plist describes the engine alone. The separate full app has a native
library built from the same patched sources for Intel macOS 11 and Apple
silicon macOS 13. These are deployment targets, not hardware test results.
The existing channel, its small launcher and the ABI 7 native hashes stay intact.

The Linux build uses Bash, Git, Python 3, uv, SCons 4.9.1 and Zig 0.14.1.
Use a fresh staging directory on the build volume. The helper checks both
archives against pinned SHA-256 values and changes only the staged game.

```bash
work=$(mktemp -d "$PWD/build/mac-release.XXXXXXXX")
cp -a --reflink=auto game "$work/game"
curl -fLsS https://codeload.github.com/TokisanGames/Terrain3D/tar.gz/0077405b52e353c5e5dc3a094e7ede49833ba6fe -o "$work/terrain.tar.gz"
curl -fLsS https://codeload.github.com/godotengine/godot-cpp/tar.gz/6388e26dd8a42071f65f764a3ef3d9523dda3d6e -o "$work/godot-cpp.tar.gz"
tools/native/build_terrain_macos.sh "$work/native" "$work/terrain.tar.gz" "$work/godot-cpp.tar.gz" "$work/game"
godot --headless --path "$work/game" --export-release macOS "$work/portable.zip"
PYTHONPATH=tools python3 -c 'from pathlib import Path
from steam_assets import add_to_zip
import sys
add_to_zip(Path(sys.argv[1]))' "$work/portable.zip"
python3 tools/check_macos_export.py "$work/portable.zip" --macos 15.7.4
```

Use Godot 4.8 stable with the official release templates. Leave room in both
Mach-O headers for the signature load command. Godot signs the app and its
framework during export. The archive check validates the engine UUIDs, code
pages and deployment targets of both the engine and library. On a Mac,
also run `codesign --verify --deep --strict --verbose=2` with the extracted
app path and start a ride. This ad hoc signature has no Apple notarization.

For an equivalent full download, compare the game pack with the signed release
by path and file digest. An isolated export may store the same files in a
different order. Do not substitute its pack for a signed content download.
