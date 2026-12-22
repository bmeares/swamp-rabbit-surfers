#!/bin/bash
# Build Terrain3D for an isolated Mac export on Linux. Never patch the signed
# channel's native directory or run an export as a side effect of this script.
set -euo pipefail
if [[ $# != 4 ]]; then
    echo "Usage: $0 WORK_DIRECTORY TERRAIN_TARBALL CPP_TARBALL STAGED_GAME" >&2
    exit 2
fi
here=$(realpath "$(dirname "$0")")
terrain=$(realpath "$2")
cpp=$(realpath "$3")
game=$(realpath "$4")
if [[ "$game" == "$(realpath "$here/../../game")" || ! -f "$game/project.godot" ]]; then
    echo "Pass an isolated copy of the game for the portable export." >&2
    exit 2
fi
printf '%s  %s\n' \
    1769b2c75fa50838d8ced5a271969330205404cfbba7a96ee41722a843f8f615 "$terrain" \
    14bb69f507413b75063705f39bbd8f25dadd0460d50c4fa8eb7a6a092917a03e "$cpp" |
    sha256sum --check
mkdir -- "$1"
cd "$1"
export OSXCROSS_ROOT="$PWD" GIT_CEILING_DIRECTORIES="$PWD"
uv venv --python 3.12 tool
uv pip install --python "$PWD/tool/bin/python" ziglang==0.14.1 scons==4.9.1
mkdir -p target/bin terrain/godot-cpp
tar -xzf "$terrain" --strip-components=1 -C terrain
tar -xzf "$cpp" --strip-components=1 -C terrain/godot-cpp
(
    cd terrain
    git apply "$here/terrain3d-godot48.patch"
    git apply --reverse --check "$here/terrain3d-godot48.patch"
    grep -Fq 'D_METHOD("get_asset_name")' src/terrain_3d_mesh_asset.cpp
)
cp -a terrain terrain-arm64
# godot-cpp looks up these compiler names under OSXCROSS_ROOT. This target
# only uses C++ and system primitives. No Cocoa APIs are referenced.
cat > target-tool <<'TOOL'
#!/bin/bash
set -eu
# Godot adds an ad hoc signature at export. Reserve space for LC_CODE_SIGNATURE.
target_tool=${0##*/}
home=$(dirname "$(dirname "$(dirname "$0")")")
zig="$home/tool/lib/python3.12/site-packages/ziglang/zig"
export ZIG_GLOBAL_CACHE_DIR="$home/zig-cache" ZIG_LOCAL_CACHE_DIR="$home/zig-local"
case "$target_tool" in
  *-ar) exec "$zig" ar "$@";;
  *-ranlib) exec "$zig" ranlib "$@";;
  arm64-*) target=aarch64-macos.13.0;;
  x86_64-*) target=x86_64-macos.11.0;;
  *) exit 1;;
esac
flags=()
while (($#)); do
 case "$1" in
  *.os) ln -sf "$(basename "$1")" "$1.o"; flags+=("$1.o");;
  -arch) shift;;
  -framework) shift; [[ "$1" = Cocoa ]] || exit 3;;
  -Wl,-undefined,dynamic_lookup) ;;
  -shared|-dynamiclib) flags+=(-dynamiclib -Wl,-install_name,@rpath/libterrain.macos.release.framework/libterrain.macos.release -Wl,-dead_strip -Wl,-headerpad,0x1000);;
  *) flags+=("$1");;
 esac
 shift
done
exec "$zig" c++ -target "$target" -fno-sanitize=all -Wno-unused-command-line-argument "${flags[@]}"
TOOL
chmod +x target-tool
for arch in x86_64 arm64; do
    for command in ar ranlib clang clang++ as; do
        ln -s ../../target-tool "target/bin/$arch-apple-darwin16-$command"
    done
    src=terrain
    if [[ "$arch" == arm64 ]]; then src=terrain-arm64; fi
    (
        cd "$src"
        "$OSXCROSS_ROOT/tool/bin/scons" platform=macos arch="$arch" target=template_release \
            -j"${JOBS:-8}" use_static_cpp=no
    ) > "$arch.log" 2>&1 || { tail -n 30 "$arch.log" >&2; exit 1; }
done
python3 "$here/combine_terrain_macos.py" terrain terrain-arm64 "$game"
