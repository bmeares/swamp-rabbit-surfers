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
scons platform=macos target=template_debug arch=universal -j8
scons platform=macos target=template_release arch=universal -j8
```

Windows needs MinGW-w64 with static C++ runtimes. Android was compiled with NDK
28.2.13676358, exposed through an isolated SDK's `ndk/23.2.8568313` symlink because
the pinned godot-cpp build script selects that path. macOS builds run on the Mac
with Apple's compiler; both Intel and Apple Silicon slices are included.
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

Godot 4.8 beta1's universal macOS exporter has an inverted selection check in
[export_plugin.cpp](https://github.com/godotengine/godot/blob/4d10419ca/platform/macos/export/export_plugin.cpp#L2315).
It skips the requested release slices and merges the debug slices, while copying
release extensions. A native exported-app test caught the resulting missing debug
framework. `tools/prepare_macos_template.py` works around that exact beta by swapping
the debug/release entry names in the installed template ZIP. It preserves all
official engine payload bytes, retains the original ZIP as
`macos.official-beta1.zip`, and verifies payload hashes on subsequent runs.
Both release builders invoke it before export; Godot still assembles and signs
the app normally. Remove this version-specific workaround when upgrading beyond
beta1. Android exports also require SDK Build-Tools 36.1.0 with this engine.
