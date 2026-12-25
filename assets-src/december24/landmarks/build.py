"""python3 assets-src/december24/landmarks/build.py [NAME ...] [--install]
Writes NAME.glb and NAME_lod1.glb to build/round-2026-12-24/landmarks/out, with --install to the game."""
import importlib
import sys

import kit

WHERE = dict(hughes_main_library="library", childrens_museum_upstate="childrens", upcountry_history_museum="upcountry",
             greenville_county_museum_of_art="art_museum", sigal_music_museum="sigal", hampton_station="hampton",
             kgmu_terminal="airport", kgmu_hangar="airport", kgmu_hangar_large="airport", furman_bell_tower="furman")


def main():
    install = "--install" in sys.argv
    for name in [a for a in sys.argv[1:] if a[0] != "-"] or WHERE:
        module = importlib.import_module(WHERE[name])
        out = kit.GAME if install else kit.ROOT / "build/round-2026-12-24/landmarks/out"
        near = kit.Model(name)
        module.draw(near)
        near.finish()
        t, v, size, lo, hi = kit.write(out / f"{name}.glb", near, kit.OLD / f"{name}.glb", drop=getattr(module, "DROP", ()), moved=getattr(module, "MOVED", {}).get(name) if name in getattr(module, "MOVED", {}) else None)
        print(f"{name}: {t} triangles, {v} points, {size // 1024} KB, {lo.round(2)} .. {hi.round(2)}")
        for join in (1, 2, 3, 4, 6, 9, 14):
            far = kit.Model(name, low=True)
            far.join = join
            module.draw(far)
            far.finish()
            if far.mesh.triangles + sum(p.triangles for p in far.parts.values()) <= 1500:
                break
        was = kit.OLD / f"{name}_lod1.glb"       # a far version that had markers and colliders keeps them
        t, v, size, lo, hi = kit.write(out / f"{name}_lod1.glb", far, was if was.exists() else None)
        print(f"   far: {t} triangles (windows joined by {join}), {size // 1024} KB, {lo.round(2)} .. {hi.round(2)}")


if __name__ == "__main__":
    main()
