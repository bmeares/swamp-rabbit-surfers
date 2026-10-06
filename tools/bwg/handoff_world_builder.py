#!/usr/bin/env python3
"""Hand-off for game/world/world_builder.gd (owned by another agent this window; docs/CHECKPOINT-terrain.md
"Hand-off edits"). Applies the canopy forest scatter, the terrain season API and the park-lawn change as exact text
replacements to the given file (default: a scratch copy, never the shared checkout unless its owner runs it):

    python3 tools/bwg/handoff_world_builder.py path/to/world_builder.gd [path/to/check_world.gd] [--inventory]

Every edit asserts its anchor text exists exactly once, so a stale anchor fails loudly instead of patching blind."""
import sys

EDITS = [
    # 1. forest constants + state (after TREE_CAP)
    ("const TREE_CAP = 45000\n",
     """const TREE_CAP = 100000  # was 45000: parks + streets + yards spent it before the trail rows (~40 trees near Furman)
# Canopy forest (docs/CHECKPOINT-terrain.md): res://data/canopy_8m.bin (tools/osm canopy_raster: NLCD 2021 tree canopy
# cover + land cover, OSM woods) on a jittered FOREST_STEP grid (x 3.0 on Low / mobile: its 1.2 GB budget): a tree where
# rand < smoothstep(25, 80, canopy %) (x 0.6 in developed classes, whose yards and streets already get trees),
# species by land cover. Own draw tiers: LOD0 / LOD1 close, impostors far; the terrain's painted canopy mips carry
# the forest beyond (terrain.gd, tools/osm terrain_textures).
const FOREST_CAP = 1000000
const FOREST_STEP = 13.0
const FOREST_TILE_CAP = {"High": 400, "Low": 80}  # trees per 256 m tile (a full-canopy tile at 13 m holds ~390)
const FOREST_TIERS = {"High": {"full": 40.0, "young": 95.0, "fade": 650.0, "margin": 80.0},
	"Low": {"full": 30.0, "young": 70.0, "fade": 380.0, "margin": 50.0}}
var forest := {}  # <species>_<age> -> Array[Transform3D]: canopy forest trees (FOREST_TIERS)
var _imps := {}   # id -> _impostor(id), built once (its material is the one apply_season tints)
"""),
    # 1b. trail tree rows: not inside the Liberty Bridge triangle budget zone (Falls Park, downtown streets and parks
    #     already line the trail there; check_world's 4M estimate), everywhere else they now get placed
    ("""			if rng.randf() >= 0.3:
				_tree(p + n * 5.0 * side, "willow_oak" if rng.randf() < 0.5 else "red_maple"))""",
     """			if rng.randf() >= 0.3 and p.length() > 1200.0:
				_tree(p + n * 5.0 * side, "willow_oak" if rng.randf() < 0.5 else "red_maple"))"""),
    # 2. reset per build
    ("\tnature.clear(); props.clear(); bld_spots.clear();",
     "\tnature.clear(); forest.clear(); _imps.clear(); props.clear(); bld_spots.clear();"),
    # 3. canopy forest after the leaf litter (litter follows tree_spots; the forest floor texture has its own)
    ("\t_leaf_litter(w)\n\tfor e in _berm_grass:",
     "\t_leaf_litter(w)\n\t_forest(w)\n\tfor e in _berm_grass:"),
    # 5. impostors once per id, forest MultiMeshes after the nature ones
    ("""			var imp := _impostor(id)
			_multimesh("nature_" + id + "_card",""",
     """			var imp := _impostor_once(id)
			_multimesh("nature_" + id + "_card","""),
    ("""	for m in foliage_mats.values():  # the impostors (every species, loaded above): half size on Low / mobile""",
     """	var ft: Dictionary = FOREST_TIERS.Low if density < 1.0 else FOREST_TIERS.High
	for id in forest:
		var lod1: String = FOLIAGE % (id + "_lod1")
		_multimesh("nature_f_" + id, FOLIAGE % id, forest[id], "trees", [0.0, ft.full, 0.0])
		_multimesh("nature_f_" + id + "_mid", lod1 if _has(lod1) else FOLIAGE % id, forest[id], "trees", [ft.full, ft.young, 0.0])
		var fimp := _impostor_once(id)
		_multimesh("nature_f_" + id + "_card", FOLIAGE % id, forest[id], "trees", [ft.young, ft.fade, ft.margin], fimp[0] if fimp else _card(id), fimp[1] if fimp else null)
	for m in foliage_mats.values():  # the impostors (every species, loaded above): half size on Low / mobile"""),
    ("""# Codex impostor: a unit quad (the shader billboards and sizes it from the JSON framing) + its material.
func _impostor(id: String) -> Array:""",
     """func _impostor_once(id: String) -> Array:
	if not _imps.has(id):
		_imps[id] = _impostor(id)
	return _imps[id]

func _forest_species(cls: int, r: float) -> String:
	match cls:
		42:  # evergreen: loblolly / shortleaf pine stands
			return "loblolly_pine" if r < 0.8 else ("willow_oak" if r < 0.9 else "red_maple")
		43:  # mixed: Paris Mountain's pine-hardwood slopes
			return "loblolly_pine" if r < 0.5 else ("willow_oak" if r < 0.75 else ("red_maple" if r < 0.93 else "dogwood"))
		90:  # riparian (the Reedy and county streams): ponytail: no sycamore / river birch asset yet
			return "red_maple" if r < 0.5 else ("willow_oak" if r < 0.9 else "loblolly_pine")
		21, 22, 23, 24:  # town canopy: willow oak and red maple streets, magnolias
			return "willow_oak" if r < 0.5 else ("red_maple" if r < 0.75 else ("southern_magnolia" if r < 0.87 else ("loblolly_pine" if r < 0.95 else "dogwood")))
		_:  # 41 deciduous hardwoods, shrub, the rest
			return "loblolly_pine" if r < 0.2 else ("willow_oak" if r < 0.55 else ("red_maple" if r < 0.88 else "dogwood"))

func _forest(w: Dictionary):
	var c: Dictionary = w.get("canopy", {})
	if c.is_empty() or not FileAccess.file_exists(c.file):
		return
	var im := Image.create_from_data(int(c.cols), int(c.rows), false, Image.FORMAT_RG8,
		FileAccess.get_file_as_bytes(c.file).decompress(int(c.bytes), FileAccess.COMPRESSION_DEFLATE))
	var hm: Dictionary = terrain.meta
	var o := Vector2(c.top_left_x_m, c.top_left_z_m)
	var top := Vector2i(int(c.cols) - 1, int(c.rows) - 1)
	var g := FOREST_STEP * (1.0 if density >= 1.0 else 3.0)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.3
	trunk.height = 4.0
	var n := 0
	var per_tile := {}
	var tcap: int = FOREST_TILE_CAP.High if density >= 1.0 else FOREST_TILE_CAP.Low
	var x := float(hm.top_left_x_m)
	while x < hm.top_left_x_m + hm.cols * hm.px_m and n < FOREST_CAP:
		if has_method("loading_tick"):
			call("loading_tick")  # the loading screen's progress / frame pump
		var z := float(hm.top_left_z_m)
		while z < hm.top_left_z_m + hm.rows * hm.px_m:
			var p := Vector2(x, z) + Vector2(rng.randf(), rng.randf()) * g
			var v := im.get_pixelv(Vector2i(((p - o) / c.px_m).floor()).clamp(Vector2i.ZERO, top))
			var cov := v.r * 255.0
			var cls := roundi(v.g * 255.0)
			var tk := _tkey(p)
			if cov >= 25.0 and rng.randf() < smoothstep(25.0, 80.0, cov) * (0.6 if cls >= 21 and cls <= 24 else 1.0) and per_tile.get(tk, 0) < tcap and _free_spot(p):
				per_tile[tk] = per_tile.get(tk, 0) + 1
				var sp := _forest_species(cls, rng.randf())
				var age := _age()
				forest.get_or_add(sp + "_" + age, []).append(_yaw(p, rng.randf_range(0.85, 1.2)))
				tree_spots.append(p)
				tree_species.append(sp + "_" + age)
				if age != "young":
					_collide(trunk, Transform3D(Basis(), _at(p, 2.0)))
				n += 1
			z += g
		x += g
	stats.forest = n
	var per := {}
	for id in forest:
		per[id] = forest[id].size()
	stats.forest_ids = per

# Codex impostor: a unit quad (the shader billboards and sizes it from the JSON framing) + its material.
func _impostor(id: String) -> Array:"""),
    # 6. parks: the terrain paints park lawns (control map lawn, painted texture); the flat COL.park polygon hid it
    ("""	_polys("parks", parks, Y.parks, COL.park)\n""",
     """	# parks: Terrain3D paints their lawn (tools/osm control_map); `parks` still drives the park tree scatter\n"""),
    # 7. terrain season + snow through terrain.gd (all six painted layers)
    ("""		for i in terrain.MATS.size():
			var base: Color = _season_grass if i == 0 else terrain.MATS[i][0]
			terrain.t3d.assets.get_texture(i).albedo_color = base.lerp(Color(0.86, 0.88, 0.92), snow * 0.8) / terrain.MATS[i][0]
	if _berm_mat:  # the embankment's grass follows the terrain's
		_berm_mat.albedo_color = _season_grass.lerp(Color(0.86, 0.88, 0.92), snow * 0.8) / terrain.MATS[0][0]""",
     """		terrain.apply_season(season if season != "" else "fall", snow)
	if _berm_mat:  # the embankment's grass follows the terrain's lawn
		_berm_mat.albedo_color = terrain.tint(0, season if season != "" else "fall", snow)"""),
    ("""	grass.albedo_color = _season_grass / terrain.MATS[0][0]""",
     """	grass.albedo_color = terrain.tint(0, season if season != "" else "fall")"""),
]

# --- tree inventory (City of Greenville TreePlotter, game/data/trees_inventory.*): applied with --inventory ---
EDITS_INV = [
    # state
    ("var _imps := {}   # id -> _impostor(id), built once (its material is the one apply_season tints)\n",
     """var _imps := {}   # id -> _impostor(id), built once (its material is the one apply_season tints)
# City tree inventory (tools/osm trees_inventory(): 21,382 living street / park trees, exact positions, species -> model,
# DBH -> age + scale). Placed first; every synthetic tree (_tree: parks, streets, yards, trail rows) and the canopy
# forest skip spots within INV_CLEAR m of one, so the real trees are not doubled.
const INV_CLEAR = 6.0
var _inv_cells := {}  # Vector2i (8 m cell) -> PackedVector2Array of inventory trunks
"""),
    ("\tnature.clear(); forest.clear(); _imps.clear();", "\tnature.clear(); forest.clear(); _imps.clear(); _inv_cells.clear();"),
    # synthetic trees yield to inventoried ones
    ('\tif nature.get("_trees", 0) >= TREE_CAP or not _free_spot(p):',
     '\tif nature.get("_trees", 0) >= TREE_CAP or _near_inv(p) or not _free_spot(p):'),
    # the forest too
    ("or n >= tcap or not _free_spot(p):", "or n >= tcap or _near_inv(p) or not _free_spot(p):"),
    # placed first in _scatter
    ("\trng.seed = 7\n\tvar d := density\n", "\trng.seed = 7\n\tvar d := density\n\t_inventory_trees()\n"),
    ("func _impostor_once(id: String) -> Array:",
     """func _near_inv(p: Vector2) -> bool:
	var c := Vector2i((p / 8.0).floor())
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for q: Vector2 in _inv_cells.get(c + Vector2i(dx, dz), PackedVector2Array()):
				if q.distance_squared_to(p) < INV_CLEAR * INV_CLEAR:
					return true
	return false

func _inventory_trees():
	var js := "res://data/trees_inventory.json"
	if not FileAccess.file_exists(js):
		return
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(js))
	var b := FileAccess.get_file_as_bytes(meta.file)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.3
	trunk.height = 4.0
	var n := 0
	for o in range(0, b.size(), 12):  # <ffBBBB: x, z, model, age, scale * 100, form
		var p := Vector2(b.decode_float(o), b.decode_float(o + 4))
		if _in_falls(p):
			continue  # falls_park.glb's own planting beds
		var id: String = "%s_%s" % [meta.models[b[o + 8]], meta.ages[b[o + 9]]]
		nature.get_or_add(id, []).append(_yaw(p, b[o + 10] / 100.0))
		tree_spots.append(p)
		tree_species.append(id)
		_inv_cells.get_or_add(Vector2i((p / 8.0).floor()), PackedVector2Array()).append(p)
		if b[o + 9] > 0:
			_collide(trunk, Transform3D(Basis(), _at(p, 2.0)))
		n += 1
	stats.inventory_trees = n

func _impostor_once(id: String) -> Array:"""),
]


def _cw_estimate(s):
    """check_world foliage_estimate: count the forest MultiMeshes too, with FOREST_TIERS."""
    a = s.index("\tfor id in w.nature:\n\t\tvar age: String = id.get_slice")
    b = s.index("\t\t\tc[1] += 1\n", a) + len("\t\t\tc[1] += 1\n")
    body = s[a:b].replace("\tfor id in w.nature:\n", "\t\tfor id in src:\n", 1)
    lines = body.split("\n")
    body = "\n".join([lines[0]] + ["\t" + l if l else l for l in lines[1:]])
    body = body.replace("w.nature[id]", "src[id]").replace(" t.", " tt.")
    head = ("\tvar sets := [[w.nature, t]]  # + the canopy forest (world_builder FOREST_TIERS)\n"
            "\tif \"forest\" in w:\n"
            "\t\tsets.append([w.forest, t.merged(w.FOREST_TIERS.High if t.full >= 80.0 else w.FOREST_TIERS.Low, true)])\n"
            "\tfor st in sets:\n\t\tvar src: Dictionary = st[0]\n\t\tvar tt: Dictionary = st[1]\n")
    return s[:a] + head + body + s[b:]


EDITS_CW = [
    # canopy forest: trees exist, most of them within 3 km of the Paris Mountain summit are forest trees
    ('\tprint("foliage per species %s" % [w.stats.get("species")])\n',
     '\tprint("foliage per species %s" % [w.stats.get("species")])\n'
     '\tvar pm_n := 0\n'
     '\tfor id in w.forest:\n'
     '\t\tfor x: Transform3D in w.forest[id]:\n'
     '\t\t\tpm_n += int(Vector2(x.origin.x + 929.0, x.origin.z + 10678.0).length() < 3000.0)\n'
     '\tprint("canopy forest: %d trees (%s), %d within 3 km of the Paris Mountain summit (want >= 20000)" % [w.stats.get("forest", 0), w.stats.get("forest_ids", {}), pm_n])\n'
     '\tbad += int(pm_n < 20000)\n'
     '\tvar fcam := Vector3(-500.0, w.terrain.height(-500.0, -9800.0) + 1.7, -9800.0)  # inside the Paris Mountain forest\n'
     '\tvar fe_h := foliage_estimate(w, fcam, w.TIERS.High, 4.0, 1920.0, 1)\n'
     '\tvar fe_l := foliage_estimate(w, fcam, w.TIERS.Low, 8.0, 1280.0, 1)\n'
     '\tprint("foliage tris inside the Paris Mountain forest: High %.2fM (budget 3.0M), Low %.2fM (budget 1.2M), cards %d / %d" % [fe_h[1] / 1e6, fe_l[1] / 1e6, fe_h[2], fe_l[2]])\n'
     '\tbad += int(fe_h[1] > 3e6 or fe_l[1] > 1.2e6)\n'),
]


def main(path, cw=None, inventory=False):
    if inventory and "func _forest(" in open(path).read():  # the canopy hand-off already landed: inventory edits only
        s = open(path).read()
        for old, new in EDITS_INV:
            assert s.count(old) == 1, f"inventory anchor: {old[:80]!r}"
            s = s.replace(old, new)
        open(path, "w").write(s)
        print(f"applied {len(EDITS_INV)} inventory edits to {path}")
        return
    if cw:
        s = open(cw).read()
        import re  # park lawns are Terrain3D now (no flat polygon mesh): drop "parks" from the tile-kind tris list
        s, k = re.subn(r'(\tfor k in \[[^\n]*?)"parks", ([^\n]*"water", "buildings"\]:)', r'\1\2  # parks: Terrain3D lawn (tools/osm control_map)', s)
        assert k == 1, "check_world tile-kind list"
        for old, new in EDITS_CW:
            assert s.count(old) == 1, f"check_world anchor: {old[:80]!r}"
            s = s.replace(old, new)
        s = _cw_estimate(s)
        open(cw, "w").write(s)
        print(f"applied {len(EDITS_CW) + 1} edits to {cw}")
    s = open(path).read()
    import re  # 4. the old elevation rule (pine above 350 m on a 32 m grid, run after TREE_CAP was spent) goes
    s, k = re.subn(r"\tvar hm: Dictionary = terrain\.meta\n\tvar g := 32\.0 / sqrt\(d\)\n.*?\n\t\tx \+= g\n", "", s, count=1, flags=re.S)
    assert k == 1, "pine grid loop"
    for old, new in EDITS + (EDITS_INV if inventory else []):
        n = s.count(old)
        assert n == 1, f"anchor found {n} times: {old[:80]!r}"
        s = s.replace(old, new)
    open(path, "w").write(s)
    print(f"applied {len(EDITS)} edits to {path}")


if __name__ == "__main__":
    import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("game/world code patch")  # b36: real data build only with --write (docs/TESTING.md)
    a = [x for x in sys.argv[1:] if not x.startswith("--")]
    main(a[0], a[1] if len(a) > 1 else None, "--inventory" in sys.argv)
