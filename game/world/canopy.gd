extends RefCounted
# b40 CANOPY: stylised opaque trees (soft clustered blob crowns, vertex AO, wind sway) in place of the ps2 alpha-tested
# leaf clumps, which were ~half of the M1's 1080p frame (docs/CHECKPOINT-b39-perf.md "foliage fill",
# docs/CHECKPOINT-b40-canopy.md). Assets: assets-src/build_tree_canopy.py -> res://assets/v2/foliage/canopy/ (same ids,
# heights, crown radii and impostor framing as the ps2 set, so the scatter, its scales, tiers and the launch caches are
# unchanged). Shader: world/canopy.gdshader (near + LOD1), the existing world/impostor.gdshader for the cards (its season
# tint carries the species colour: the canopy atlases are grey).
# world_builder hooks (all no-ops when off): _mm_source / _mm_prefetch / _mm_ready load src(path); _imp_json -> imp_json();
# apply_season -> apply_season(); _season_key -> season_imp(); _season_mmi skips redirected paths.
# The flag (art change, Bennett approves): DEFAULT_ON, overridden by SRS_CANOPY=0/1 or -- --canopy / --no-canopy.

const DEFAULT_ON := true
const DIR := "res://assets/v2/foliage/canopy/"
const IDS := ["willow_oak", "red_maple", "loblolly_pine", "dogwood", "southern_magnolia", "crepe_myrtle", "river_birch"]
const SHADER := "res://world/canopy.gdshader"
# Shrubs (the Quaternius foundation / park-edge shrubs, alpha-tested cards that read bright green at night) get canopy twins too.
const SHRUB_IDS := ["shrub_round", "shrub_hedge", "shrub_flowering"]
# Colours: sRGB. Per species and season: [leaf, leaf 2 (per-blob variation), bloom colour, bloom share, thin, shrink].
# Greenville: willow oaks go russet-gold, red maples scarlet, crepe myrtles bloom pink all summer and turn orange,
# dogwoods bloom white in spring and go wine-red, river birches turn yellow; pines and magnolias stay green.
const BARK := {"willow_oak": "#4F4238", "red_maple": "#5E5650", "loblolly_pine": "#6A4433", "dogwood": "#4E433B",
	"southern_magnolia": "#5E5C55", "crepe_myrtle": "#A88068", "river_birch": "#D6CEC2"}
const SUMMER := {
	"willow_oak": ["#4B7232", "#6A8B3A"], "red_maple": ["#4A7531", "#68913C"], "loblolly_pine": ["#2E5232", "#40683C"],
	"dogwood": ["#4C7835", "#679040"], "southern_magnolia": ["#2A4A2A", "#3C5E34"], "crepe_myrtle": ["#557F38", "#729A44"],
	"river_birch": ["#5F8A3E", "#80A64C"],
	"shrub_round": ["#365C2C", "#4A7034"], "shrub_hedge": ["#2F5129", "#416530"], "shrub_flowering": ["#3E6630", "#527A38"]}
const PALETTE := {
	"spring": {"willow_oak": ["#76A443", "#98BE58"], "red_maple": ["#7EA84A", "#A4C062", "#B8463A", 0.25],
		"loblolly_pine": ["#36603A", "#4C7642"], "dogwood": ["#7AA84C", "#9CC060", "#F2EEE6", 0.8],
		"southern_magnolia": ["#2E5230", "#456A3A"], "crepe_myrtle": ["#7EAA48", "#A2C460"], "river_birch": ["#8AB656", "#ACCE6C"],
		"shrub_flowering": ["#4A7434", "#5E8A3E", "#E06A9A", 0.5]},  # azaleas
	"summer": {"crepe_myrtle": ["#557F38", "#729A44", "#D8608C", 0.55], "shrub_flowering": ["#3E6630", "#527A38", "#F0EEE4", 0.15]},
	"fall": {"willow_oak": ["#A8692C", "#C49038"], "red_maple": ["#C0301E", "#DE5E26"], "dogwood": ["#8E2630", "#B4403A"],
		"crepe_myrtle": ["#D0602A", "#E6922E"], "river_birch": ["#D2AC36", "#E6C64C"],
		"loblolly_pine": ["#34553A", "#456840"], "southern_magnolia": ["#2C4A2C", "#3E5E36"], "shrub_flowering": ["#5B4D28", "#8A3E2A"]},
	"winter": {"willow_oak": ["#6E5D4C", "#837060", "", 0.0, 0.55, 0.3], "red_maple": ["#6A5A50", "#806C62", "", 0.0, 0.6, 0.3],
		"dogwood": ["#625248", "#76645A", "", 0.0, 0.6, 0.3], "crepe_myrtle": ["#7A6656", "#90786A", "", 0.0, 0.65, 0.35],
		"river_birch": ["#7A6E62", "#908478", "", 0.0, 0.6, 0.3],
		"loblolly_pine": ["#2C4A32", "#3A5A3A"], "southern_magnolia": ["#28442A", "#384F33"]},
}

# b41 TREES2: limbed-up street trees (assets-src/build_tree_canopy.py LIMBED: crown raised on a longer clear trunk, as the
# City prunes trees over sidewalks), ids <species>_limbed_<age>. world_builder plants them only where a real street tree's
# crown would hang below CROWN_CLEAR over a walk. They are canopy-only: their glb paths are virtual ps2 paths that src()
# resolves to the canopy file (or, with the canopy off, to the base ps2 tree); colours and bark are the base species'.
const LIMB := "_limbed"
# Flip back (art change, Bennett approves): LIMBED_ON = false, or SRS_LIMBED=0 at launch, plants the base trees as POLISH2
# left them (kept as surveyed, crowns low over the walk). Changing it changes the world: rebake the launch caches.
const LIMBED_ON := true
static var _limbed_on := -1
static func limbed_on() -> bool:
	if _limbed_on < 0:
		var e := OS.get_environment("SRS_LIMBED")
		_limbed_on = int(e == "1" if e != "" else LIMBED_ON)
	return _limbed_on == 1

static func is_limbed(id: String) -> bool:
	return id.contains(LIMB + "_") or id.ends_with(LIMB)

static func _base(sp: String) -> String:  # palette / bark species of a (limbed) species
	return sp.replace(LIMB, "")

static var _meta := {}
static func meta() -> Dictionary:
	if _meta.is_empty() and FileAccess.file_exists(DIR + "canopy_meta.json"):
		var d = JSON.parse_string(FileAccess.get_file_as_string(DIR + "canopy_meta.json"))
		_meta = d if d is Dictionary else {"_": {}}
	return _meta

# The limbed variant of a base tree id, "" when there is none (or the canopy is off: the ps2 trees have no limbed twins).
static func limbed_id(id: String) -> String:
	var age := id.get_slice("_", id.get_slice_count("_") - 1)
	var lid := id.trim_suffix("_" + age) + LIMB + "_" + age
	return lid if on() and limbed_on() and meta().has(lid) and ResourceLoader.exists(DIR + lid + ".glb") else ""

# A limbed id's tree height (m at planting scale 1) and its impostor height for card scaling (= its height: the family
# card's own json frames it); -1 when unknown.
static func limbed_height(id: String) -> float:
	var e = meta().get(id.trim_suffix("_lod1"))
	return float(e.height_m) if e is Dictionary else -1.0

static var _on := -1
static var mats := {}       # canopy glb path -> ShaderMaterial
static var season := "summer"
static var _exists := {}

static func on() -> bool:
	if _on < 0:
		var v := DEFAULT_ON
		var e := OS.get_environment("SRS_CANOPY")
		if e != "":
			v = e == "1"
		for a in OS.get_cmdline_user_args():
			if a == "--canopy":
				v = true
			elif a == "--no-canopy":
				v = false
		_on = 1 if v and FileAccess.file_exists(DIR + "canopy_meta.json") else 0
	return _on == 1

# <species>_<age>[_low][_lod1] (ps2 or v2 foliage) -> its canopy id ("" when it is not a tree we replace)
static func _id(path: String) -> String:
	var b := path.get_file().get_basename().trim_suffix("_lod1").trim_suffix("_low")
	if b in SHRUB_IDS:
		return b
	var age := b.get_slice("_", b.get_slice_count("_") - 1)
	if not age in ["young", "medium", "mature"]:
		return ""
	return b if _base(b.trim_suffix("_" + age)) in IDS else ""

# The glb to load for a foliage path: its canopy twin when the canopy is on.
static func src(path: String) -> String:
	if is_limbed(path.get_file()) and not path.begins_with(DIR):  # b41: a limbed id's virtual ps2 path
		var lp := DIR + path.get_file()
		return lp if on() and ResourceLoader.exists(lp) else path.replace(LIMB, "")
	if not path.begins_with("res://assets/v2/foliage/") or path.begins_with(DIR) or not on():
		return path
	var id := _id(path)
	if id == "":
		return path
	var cp := DIR + id + ("_lod1" if path.get_file().get_basename().ends_with("_lod1") else "") + ".glb"
	if not _exists.has(cp):
		_exists[cp] = ResourceLoader.exists(cp)
	return cp if _exists[cp] else path

const DECIDUOUS_SP := ["willow_oak", "red_maple", "dogwood", "crepe_myrtle", "river_birch"]

static func imp_json(id: String, s := "") -> String:
	if not on() and is_limbed(id):  # b41: the base tree's sprite when the canopy is off
		return "res://assets/v2/foliage/ps2/%s_impostor.json" % id.replace(LIMB, "")
	if not on() or _id(id + ".x") == "":
		return ""
	if s == "winter" and _base(_sp(id)) in DECIDUOUS_SP:
		var wjs := DIR + id + "_winter_impostor.json"
		if FileAccess.file_exists(wjs) and ResourceLoader.exists(DIR + id + "_winter_impostor.png"):
			return wjs
	var js := DIR + id + "_impostor.json"
	return js if FileAccess.file_exists(js) else ""

static func _sp(id: String) -> String:
	return id if id in SHRUB_IDS else id.substr(0, id.rfind("_"))

static func _row(sp: String, s: String) -> Array:
	sp = _base(sp)
	var r: Array = PALETTE.get(s, {}).get(sp, SUMMER[sp])
	return r

static func material(path: String, s: String, flower_bed := false) -> ShaderMaterial:
	var key := path + ":bed" if flower_bed else path
	if mats.has(key):
		return mats[key]
	var m := ShaderMaterial.new()
	m.shader = load(SHADER)
	var sp := _base(_sp(_id(path)))
	m.set_shader_parameter("bark_color", Color(BARK.get(sp, "#4F4238")))
	m.set_shader_parameter("leaf_roughness", 0.55 if sp == "southern_magnolia" else 0.85)  # glossy magnolia leaves
	m.set_shader_parameter("bark_detail", 0.07 if sp == "crepe_myrtle" else 0.18)
	m.set_shader_parameter("bark_peel", 1.0 if sp == "river_birch" else 0.0)
	m.set_meta("canopy_sp", sp)
	if flower_bed:
		m.set_meta("flower_bed", true)
	mats[key] = m
	_paint(m, sp, s if s != "" else season)
	return m

# Poinsett's lacebark elms use the limbed tree mesh. Keep the grey,
# exfoliating bark separate from the street oaks sharing that mesh.
static func lacebark(path: String) -> ShaderMaterial:
	var key := path + ":lacebark"
	if not mats.has(key):
		var m := material(path,"").duplicate() as ShaderMaterial
		m.set_shader_parameter("bark_color", Color("938571"))
		m.set_shader_parameter("lacebark", true)
		mats[key] = m
	return mats[key]

static func _paint(m: ShaderMaterial, sp: String, s: String):
	var r := _row(sp, s)
	m.set_shader_parameter("leaf_color", Color(r[0]))
	m.set_shader_parameter("leaf_color2", Color(r[1]))
	m.set_shader_parameter("bloom", float(r[3]) if r.size() > 3 and r[2] != "" else 0.0)
	if r.size() > 3 and r[2] != "":
		m.set_shader_parameter("bloom_color", Color(r[2]))
	m.set_shader_parameter("thin", float(r[4]) if r.size() > 4 else 0.0)
	m.set_shader_parameter("shrink", float(r[5]) if r.size() > 5 else 0.0)

static func apply_season(s: String):
	if s == "":
		return
	season = s
	for m: ShaderMaterial in mats.values():
		_paint(m, m.get_meta("canopy_sp"), s)

# world_builder._season_key: a canopy impostor's grey atlas takes the species' leaf colour through the season tint.
static func season_imp(m: ShaderMaterial, key: String, s: String):
	if not on() or not key.begins_with("impostor:") or not str(m.get_meta("atlas", "")).begins_with(DIR):
		return
	var sp := _sp(key.trim_prefix("impostor:"))
	if s == "winter" and str(m.get_meta("atlas", "")).ends_with("_winter_impostor.png"):
		m.set_shader_parameter("season_tint", Color(BARK.get(_base(sp), "#4F4238")))
	else:
		var r := _row(sp, s)
		var a := Color(r[0])
		var b := Color(r[1])
		m.set_shader_parameter("season_tint", a.lerp(b, 0.5))
	m.set_shader_parameter("tint_mix", 1.0)
	m.set_shader_parameter("desat", 0.0)
	m.set_shader_parameter("variety", 0.12)  # = canopy.gdshader: per-tree size spread, matched across the tiers
