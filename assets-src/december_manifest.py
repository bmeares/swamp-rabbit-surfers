#!/usr/bin/env python3
"""Check the December 2026 model rows in asset_manifest.json against installed GLBs.

Run python3 assets-src/december_manifest.py [--write] from a full art checkout.
Only --write updates the manifest. No model generators or imports are run.
"""
import argparse
import hashlib
import json
import re
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = "assets-src/asset_manifest.json"


def models():
    """Reviewed outputs and their build entry points. Never infer a source from a loose GLB."""
    result = {}

    def add(folder, names, source, writer, *, pair=False):
        for name in names.split():
            for suffix in ("", "_lod1") if pair else ("",):
                stem = f"{folder}/{name}{suffix}"
                # Keep the original landmarks/* keys. New keys retain the v3 or game subdirectory.
                key = stem.removeprefix("assets/v2/").removeprefix("assets/")
                result[key] = (f"game/{stem}.glb", f"assets-src/{source}", writer)

    add("games/art", "arch duck foam_ball foam_block fox golden_carrot kart_1 kart_2 kart_3 kart_4 "
        "kart_5 kart_6 lily_1 lily_2 lily_3 peach_crate podium produce_bread produce_carrot "
        "produce_corn produce_melon produce_peach produce_tomato rabbit stand",
        "party/build.py", "Swamp Rabbit Surfers Party")
    shapes = "swamp-rabbit-surfers assets-src/room_to_grow"
    add("content/room_to_grow/art", "day toys yard", "room_to_grow/build.py", shapes)
    add("content/gigs", "parcels", "gigs/build.py", shapes)
    add("content/gigs", "orders", "gigs/orders.py", shapes)
    add("content/gigs", "courier", "gigs/courier.py", shapes)

    downtown = "swamp-rabbit-surfers assets-src/downtown/glb.py"
    add("assets/v3", "falls_core", "landmarks/falls_2026.py", "assets-src/landmarks/falls_2026.py")
    add("assets/v3/heroes", "chamber_commerce city_hall courthouse_tower east_court m_judson "
        "main_st_block poinsett_plaza westin_poinsett", "downtown/v3_hero_facades.py", downtown)
    # Named buildings only. tools/install_december_buildings.py also installs the dt_* frontage set.
    for name in ("408_jackson custom_house custom_house_wing davenport falls_tower landmark_building "
                 "one_greenville one_insignia wells_fargo_center wells_fargo_place").split():
        add("assets/v3/december", name, f"downtown/december/{name}.py", downtown, pair=True)
    add("assets/v3/december/statues", "charles_townes_statue max_heller_statue shoeless_joe_statue "
        "sterling_high_statue", "downtown/december/statues.py", "assets-src/downtown/december/statues.py",
        pair=True)
    add("assets/v3/zoo", "aldabra_tortoise american_alligator chilean_flamingo gibbon giant_anteater lion",
        "wildlife/sunday_residents.py", "Sunday Rides")
    add("assets/v3/zoo", "amur_leopard masai_giraffe orangutan red_panda", "wildlife/zoo.py", "Sunday Rides")
    add("assets/v3/north", "scouts_window shop_brewery shop_farmhouse shop_pink_mamas shop_shortfields "
        "shop_sidewall shop_tandem shop_tipsy shop_topsoil shop_treehouse shop_whistle",
        "december24/north/shops.py", downtown)
    add("assets/v3/north", "chalk_signs", "december24/north/chalk_signs.py", downtown)
    add("assets/v3/town", "bank_shrub", "december24/town/bank_shrub.py", downtown)
    add("assets/v3/town", "lantern planter", "december24/town/flowers.py", downtown)
    add("assets/v3/town", "bed_plants peace_beds", "december24/town/plaza_beds.py", downtown)
    add("assets/v3/town", "hyatt_beds", "december24/town/hyatt_beds.py", downtown)
    for name, script in (("cafe_corner", "cafe"), ("honor_plaza", "plaza"), ("park_lamp", "lamp"),
                         ("tower_sign", "tower_sign"), ("unity_grounds", "grounds"), ("unity_shelter", "shelter")):
        add("assets/v3/unity", name, f"december24/unity/{script}.py", downtown)

    landmarks = "assets/v2/landmarks"
    add(landmarks, "childrens_museum_upstate furman_bell_tower greenville_county_museum_of_art "
        "hampton_station hughes_main_library kgmu_hangar kgmu_hangar_large kgmu_terminal sigal_music_museum "
        "upcountry_history_museum", "december24/landmarks/build.py", "assets-src/december24/landmarks", pair=True)
    add(landmarks, "liberty_bridge", "landmarks/liberty_2026.py", "assets-src/landmarks/liberty_2026.py", pair=True)
    # build_sunday_zoo replaces mesh payloads but keeps the Blender template's generator string.
    blender = "Khronos glTF Blender I/O v5.2.40"
    add(landmarks, "greenville_zoo_gate", "build_sunday_zoo.py", blender, pair=True)
    add(landmarks, "rusty_the_rabbit", "build_sunday_zoo.py", blender)
    add(landmarks, "adaptive_sports_pavilion", "build_sunday_stops.py", "Sunday Rides / Street stops", pair=True)
    add(landmarks, "fluor_field", "build_sunday_fluor.py", "Sunday Rides / build_sunday_fluor.py")
    add(landmarks, "hyatt_regency", "build_sunday_hyatt.py", "Sunday Rides / Hyatt Regency Greenville", pair=True)
    add(landmarks, "lanneau_norwood_funderburk_house", "build_sunday_lanneau.py", "Sunday Rides / Belmont Avenue",
        pair=True)
    add(landmarks, "paris_mountain_fire_tower_ruin", "build_sunday_lookout.py", "Sunday Rides / Paris Mountain",
        pair=True)
    add(landmarks, "peace_center", "build_sunday_peace.py", "Sunday Rides / Peace Center")
    add(landmarks, "sirrine_stadium", "build_sunday_sirrine.py", "Sunday Rides / build_sunday_sirrine.py", pair=True)
    add(landmarks, "springer_street_tunnel srt_truss_bridge_30m srt_truss_bridge_60m",
        "build_sunday_crossings.py", "build_sunday_crossings.py", pair=True)
    add(landmarks, "swamp_rabbit_cafe", "build_cafe_exterior.py", "build_cafe_exterior.py")
    add(landmarks, "travelers_rest_depot", "build_sunday_uptrail.py", "build_sunday_uptrail.py", pair=True)
    add(landmarks, "unity_park_bridge unity_park_bridge_west", "build_sunday_unity_bridges.py",
        "build_sunday_unity_bridges.py")
    add(landmarks, "unity_park_observation_tower", "build_sunday_honor.py", "build_sunday_honor.py")
    add(landmarks, "unity_park_playground unity_park_splash_pad", "build_sunday_unity_play.py",
        "build_sunday_unity_play.py")
    return result


def glb_document(data, writer):
    if struct.unpack_from("<4sII", data) != (b"glTF", 2, len(data)):
        raise ValueError("bad GLB header")
    size, kind = struct.unpack_from("<I4s", data, 12)
    if kind != b"JSON" or size % 4:
        raise ValueError("bad JSON chunk")
    doc = json.loads(data[20:20 + size])
    length, kind = struct.unpack_from("<I4s", data, 20 + size)
    buffer, = doc["buffers"]
    if (kind != b"BIN\0" or 28 + size + length != len(data) or length % 4
            or "uri" in buffer or not 0 <= length - buffer["byteLength"] <= 3):
        raise ValueError("bad geometry buffer")
    if doc["asset"].get("version") != "2.0" or doc["asset"].get("generator") != writer:
        raise ValueError("unexpected GLB generator, review the source before refreshing")
    return doc


def triangles(doc):
    # The Godot suffix is on the node, even when the mesh itself has a different name.
    visible = collision = 0
    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        collider = node.get("name", "").endswith(("-col", "-colonly", "-convcol", "-convcolonly"))
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            if prim.get("mode", 4) != 4:
                raise ValueError("expected triangle lists")
            if "indices" in prim:
                accessor = doc["accessors"][prim["indices"]]
                view = doc["bufferViews"][accessor["bufferView"]]
                count = accessor["count"]
                width = {5121: 1, 5123: 2, 5125: 4}[accessor["componentType"]]
                if (accessor["type"] != "SCALAR" or accessor.get("byteOffset", 0) + count * width > view["byteLength"]
                        or view.get("byteOffset", 0) + view["byteLength"] > doc["buffers"][0]["byteLength"]):
                    raise ValueError("bad index buffer")
            else:
                count = doc["accessors"][prim["attributes"]["POSITION"]]["count"]
            if count <= 0 or count % 3:
                raise ValueError("incomplete triangle list")
            if collider:
                collision += count // 3
            else:
                visible += count // 3
    if not visible:
        raise ValueError("no visual triangles")
    return visible, collision


def textures(root, asset, doc, cache):
    result = {}
    for image in doc.get("images", []):
        uri = image.get("uri", "")
        match = re.fullmatch(r"[a-z0-9_]+_(albedo|normal|orm|emissive|coat)\.png", uri)
        if uri == "neighborhood_murals_atlas.png":
            role = "mural_atlas"
        elif match:
            role = match[1]
        else:
            raise ValueError("expected a known local PNG texture")
        if role in result:
            raise ValueError(f"multiple {role} textures")
        rel = Path(asset).with_name(uri)
        if rel not in cache:
            data = (root / rel).read_bytes()
            if not data.startswith(b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR"):
                raise ValueError(f"bad PNG header in {rel}")
            cache[rel] = dict(file=rel.as_posix(), size=list(struct.unpack_from(">II", data, 16)),
                              sha256=hashlib.sha256(data).hexdigest())
        result[role] = cache[rel]
    return result


def refresh(root, entries, selected):
    """Return refreshed rows only. Keep authored notes and any extra catalog fields intact."""
    rows, cache = {}, {}
    for key, (asset, source, writer) in selected.items():
        if not (root / source).is_file():
            raise ValueError(f"missing source {source}")
        old = entries.get(key, {})
        if old.get("asset", asset) != asset:
            raise ValueError(f"manifest key {key} already points to another asset")
        data = (root / asset).read_bytes()
        try:
            doc = glb_document(data, writer)
            visible, collision = triangles(doc)
            maps = textures(root, asset, doc, cache)
        except (ValueError, KeyError, IndexError, TypeError, struct.error) as exc:
            raise ValueError(f"{asset}: {exc}") from exc
        rows[key] = dict(old, asset=asset, source=source, bytes=len(data), sha256=hashlib.sha256(data).hexdigest(),
                         triangles=visible, collision_triangles=collision, textures=maps)
        rows[key].setdefault("metadata", {"lod": 1} if key.endswith("_lod1") else {})
    return rows


def audit(root, selected, *, write=False):
    with (root / MANIFEST).open("r+" if write else "r", encoding="utf-8") as stream:
        if write:
            import fcntl
            fcntl.flock(stream, fcntl.LOCK_EX)  # Same lock as pipeline.py.
        entries = json.load(stream)
        rows = refresh(root, entries, selected)
        changed = sorted(key for key, row in rows.items() if entries.get(key) != row)
        if write and changed:
            entries.update(rows)
            stream.seek(0)
            stream.write(json.dumps(entries, indent=2, sort_keys=True) + "\n")
            stream.truncate()
        return changed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="update only after all models and maps pass")
    args = parser.parse_args()
    selected = models()
    try:
        changed = audit(ROOT, selected, write=args.write)
    except FileNotFoundError as exc:
        missing = Path(exc.filename).relative_to(ROOT)
        parser.exit(1, f"Missing {missing}. For a source-only checkout run python3 tools/check_december_manifest.py.\n")
    except (ValueError, OSError) as exc:
        parser.exit(1, f"Cannot refresh December manifest: {exc}\n")
    if changed and not args.write:
        parser.exit(1, f"{len(changed)} missing or stale December rows: {', '.join(changed)}\n")
    print(f"December manifest: {len(selected)} models checked, {len(changed)} updated")


if __name__ == "__main__":
    main()
