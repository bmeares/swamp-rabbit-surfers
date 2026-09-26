@tool
# Builds the city from res://data/world.json + landmarks.json at runtime (and in the editor for preview).
# ponytail: rebuilds every launch (~seconds); bake to world.tscn with PackedScene.pack() if startup gets slow.
extends Node3D

const ROAD_W = {"motorway": 14.0, "trunk": 12.0, "primary": 10.0, "secondary": 9.0, "tertiary": 8.0,
	"residential": 6.0, "unclassified": 6.0, "living_street": 5.0, "pedestrian": 4.0, "cycleway": 3.0}
const COL = {"runway": Color("#2B3136"), "road": Color("#343D44"), "trail": Color("#C07A45"), "river": Color("#43868A"),
	"park": Color("#659751"), "water": Color("#285B63"), "ground": Color("#A3BC64"), "landmark": Color("#DFA63D")}
const WALLS = [Color("#A65341"), Color("#D9B78C"), Color("#ADAFA7"), Color("#E8E5D7"), Color("#CA7852")]
const FLOOR_H = 3.2
const KIT = "res://assets/models/buildings/storefront_%s.glb"
const MAIN = ["North Main Street", "South Main Street"]
const CROSS = ["primary", "secondary", "tertiary", "residential"]
const FRONT_DIST = 16.0   # edge midpoint to Main St centerline, m
const DOWNTOWN_Z = -3000.0
const FALLS_HALF = Vector2(62, 40)  # falls_park.glb footprint 124 x 80 m (Codex manifest)
const FOLIAGE = "res://assets/v2/foliage/%s.glb"  # Codex v2: <species>_<age>.glb + groundcover
const AGES = [["young", 30], ["medium", 45], ["mature", 25]]  # random weights
const GROUND = ["grass_cluster_1", "grass_cluster_2", "grass_cluster_3", "fern_cluster"]
const FLOWERS = ["wildflowers_black_eyed_susan", "wildflowers_coneflower"]
const BANK = ["river_cane", "fern_cluster"]
const PINE_M = 350.0                 # absolute elevation above which trees are loblolly pine
const TREE_CAP = 100000  # was 45000: parks + streets + yards spent it before the trail rows (~40 trees near Furman)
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
const GROUND_CAP = 80000
const PROPS = "res://assets/models/props/%s.glb"
const CELL = 32.0                   # spatial hash cell, m
const MILE = 1609.0
const TILE = 256.0                  # world chunk size, m
const RANGE = {"roads": 900.0, "buildings": 900.0, "mills": 600.0, "landmarks": 1500.0, "houses": 300.0, "trees": 500.0, "props": 250.0, "grass": 120.0}
# MultiMesh cell per category: visibility range is measured to the cell's AABB center, so cells must be
# small next to the range (grass 120 m needs 64 m cells, not 256 m tiles).
const CELLS = {"buildings": 256.0, "mills": 256.0, "houses": 256.0, "trees": 128.0, "props": 128.0, "grass": 64.0}
# Foliage draw tiers per quality (m), measured in check_world against the 4M (High) / 1.5M (Low) budget:
#   [0, full) the real variant; [full, young) medium/mature swap to their young mesh scaled to the same height;
#   [young, fade + margin) a 4-triangle crossed card, fading out over the margin; groundcover fades over
#   [ground, ground + gmargin]. The importer LODs can't do this alone (see check_world: LOD1 edge errors of
#   8-12 m keep full detail inside ~1.4 km at 4 px).
# With Codex's _lod1.glb + _impostor files (round D): LOD0 to `full`, LOD1 to `young`, impostor beyond.
# Round N: High LOD1 -> impostor at 190 m (was 220): foliage 2.18M -> 1.88M, combined with the rest under 4M.
# Streaming (memory, docs/CHECKPOINT-memory.md): tiles whose square is within `stream` m of the camera are built,
# freed beyond stream + `hyst`; `terrain` = Terrain3D region radius (coarse far field beyond; High covers the title
# camera's 4 km far plane); glb nodes (landmarks, KGMU, churches, signs, markers) load within the farthest draw
# distance of their meshes + `hyst`. High's 1200 m covers every tile-content range (900 m); Low / mobile keeps
# 600 m of city (its buildings / props already end at 540 m) and draws textures at <= 1024 px (_mob).
const TIERS = {"High": {"full": 80.0, "young": 190.0, "fade": 450.0, "margin": 100.0, "ground": 100.0, "gmargin": 30.0,
		"stream": 1200.0, "hyst": 200.0, "terrain": 4000.0},
	"Low": {"full": 50.0, "young": 130.0, "fade": 250.0, "margin": 50.0, "ground": 60.0, "gmargin": 20.0,
		"stream": 600.0, "hyst": 150.0, "terrain": 1600.0}}
const STREAM_NEAR := 300.0  # tiles this close build at once (teleports); farther ones a few per frame
# Seasonal foliage tint until Codex's seasonal variants: [tint, mix, desaturate, thin] per species.
const DECIDUOUS = ["red_maple", "willow_oak", "crepe_myrtle", "dogwood"]
const SEASON_TINT = {
	"spring": {"_all": [Color("#8FD35A"), 0.25, 0.0, 0.0]},
	"summer": {"_all": [Color("#3E7A2E"), 0.3, 0.0, 0.0]},
	"fall": {"red_maple": [Color("#D8261A"), 0.85, 0.0, 0.0], "willow_oak": [Color("#A06C2E"), 0.7, 0.0, 0.0],
		"crepe_myrtle": [Color("#F07A1E"), 0.8, 0.0, 0.0], "_ground": [Color("#B8A45A"), 0.35, 0.0, 0.0]},
	"winter": {"_deciduous": [Color("#8A7456"), 0.3, 0.6, 0.6], "_ground": [Color("#B8A878"), 0.6, 0.3, 0.0]},
}
const SEASON_GRASS = {"spring": Color("#7FA044"), "summer": Color("#5E7F32"), "fall": Color("#8A8A45"), "winter": Color("#9A9068")}
const SEASON_WATER = {"spring": Color("#1C3E3E"), "summer": Color("#1E3A30"), "fall": Color("#253A36"), "winter": Color("#2A3C46")}
const SEASON_MULCH = {"spring": Color(1, 1, 1), "summer": Color(1, 1, 1), "fall": Color("#E08A40"), "winter": Color("#B0A898")}
var season := ""
# Night (DESIGN.md): lamp heads glow; the nearest lamps within POOL range of the camera get one of a
# fixed pool of OmniLight3D (no shadows); windows overlay on buildings; landmark _emissive.png maps.
const POOL = {"High": [48, 120.0], "Low": [16, 60.0]}
const LAMP_HEAD = 5.0   # m above the lamp post base (v1 lamp_post.glb is 5.3 m)
const LAMP_COLOR = Color(1.0, 0.72, 0.45)  # ~2700 K
var lamp_grid := {}     # Vector2i (64 m cell) -> PackedVector3Array of lamp heads
var lamp_pool: Array[Light3D] = []
var cobra_grid := {}
var cobra_pool: Array[Light3D] = []
var lit_cobras := 0
var house_porch := PackedVector3Array()   # v2 house porch `light` markers
var porch_grid := {}
var porch_pool: Array[Light3D] = []
var lit_porches := 0
const PORCH_POOL = {"High": [24, 60.0], "Low": [8, 40.0]}
var lit_lamps := 0
var night_on := false
var _lamp_t := 0.0
var _head_mat: StandardMaterial3D
var _win_mat: ShaderMaterial
var _emissive := []     # landmark materials with an _emissive.png
var foliage_mats := {}   # glb path (or "impostor:" + id) -> ShaderMaterial, for apply_season
# card tint per species. ponytail: hand-picked leaf colors; sample the atlas per species when Codex adds regions
const CARD_TINT = {"willow_oak": Color("#58703A"), "red_maple": Color("#6A7436"), "southern_magnolia": Color("#3E5630"),
	"loblolly_pine": Color("#465A33"), "crepe_myrtle": Color("#7C7A4A"), "dogwood": Color("#5E7440")}
const COLLIDE_RANGE = 300.0
const BLD = "res://assets/models/buildings/%s.glb"
# mill kit footprints (X along the row, Z depth) and heights, from blender/asset_manifest.json
const MILL = {"mill_wing_24m": Vector3(24, 8, 12), "mill_wing_12m": Vector3(12, 8, 12),
	"mill_smokestack": Vector3(4, 28, 4), "mill_water_tower": Vector3(7, 18.74, 7),
	# Codex mains: 24 x 16 m, 4.2 m storeys (walls 12.6 / 16.8 m), snap on both 24 m ends; tower 6 x 6 m, 21 m walls.
	"mill_main_3f": Vector3(24, 12.6, 16), "mill_main_4f": Vector3(24, 16.8, 16), "mill_tower": Vector3(6, 21, 6)}
# house shells (w, h, d) from the manifest; porch projects 2.55 m beyond the shell front (-Z)
const HOUSE = {"house_small": Vector3(6, 6.05, 8), "house_medium": Vector3(10, 9.05, 10), "house_mill_village": Vector3(4, 6.05, 12)}
const PORCH = 2.55
const HOUSE_TYPES = ["house", "residential", "detached"]

var landmarks := {}  # id -> Node3D, read by main for mini-games/shop
var server := false  # dedicated server: skip glb landmarks + MultiMesh visuals, keep geometry/collision
var kit := {}        # storefront id -> Array[Transform3D]
var stats := {}
var falls = null     # Transform3D of falls_park (shared origin with liberty_bridge) when its glb exists
var gardens: Array[Vector3] = []
var slides := []      # [top, bottom] world points of the Unity Park playground slides
var elevators := []   # [base, viewpoint] world points (Honor Tower)
var span_decks := []  # Unity Park's own bridges (landmarks with span_m): [Transform3D, half span m]
var trail_bridges := []  # SRT truss bridges at water crossings: [Transform3D, span m, deck y start, deck y end, centre xz, trail dir]
var trail_gates := {}    # no bollard gates on the SRT (removed); kept empty for crowd.gd
var kiosks := []         # trailhead kiosks: [Vector3 read point, Vector2 kiosk xz, String trailhead]
var path_lights := 0
var anchors := {}     # landmark id -> {empty name: world position}  # Falls Park path_light_* empties added to the lamp pool
var jets: Array[GPUParticles3D] = []
var mists: Array[GPUParticles3D] = []
var _jet_t := 0.0
const JET_ON := 6.0   # s on, then 2 s off
const JET_OFF := 2.0  # falls_park.glb garden_N empties, world space (one tree each)
const FALLS_IDS = ["liberty_bridge", "falls_park"]
var nature := {}     # nature id -> Array[Transform3D]
var props := {}      # prop id -> Array[Transform3D]
var seg_grid := {}   # Vector2i -> [[a, b, clearance, is_trail]] roads + trail
var bld_grid := {}   # Vector2i -> [PackedVector2Array] building footprints
var bld_spots := PackedVector2Array()  # one point 2 m outside each footprint (delivery targets)
var rng := RandomNumberGenerator.new()
var sts := {}          # "kind|x|y" -> [SurfaceTool, Color, vcol, kind, tile]
var tiles := {}        # Vector2i -> Node3D (built tiles only)
var tile_bodies := {}  # Vector2i -> StaticBody3D; in the tree only near a rider
var _later := {}       # Vector2i -> Array[Callable]: everything a tile's nodes are (re)built from
var _built := {}       # Vector2i -> true while the tile's nodes exist
var force_quality := ""  # checks: "Low" = the mobile tier (tools/check_world.gd -- --mobile)
var stream_focus := Vector2.ZERO  # first build around here (the title vista at the Liberty Bridge); then the camera
var _stream_t := 0.0
var _passes := []      # ribbon / polygon passes: [kind, lines or polys, width, up, color, shift] (replayed per tile)
var _bspecs := {}      # Vector2i -> [PackedVector2Array footprint, height, wall color, window seed] boxes of that tile
var _bcol := {}        # Vector2i -> the tile's current wall color (SurfaceTool.set_color semantics)
var _cols := {}        # Vector2i -> [shape, Transform3D, ...] colliders of that tile
var _specs := []       # _multimesh calls: [name, glb, category, vis, card, card material, customs, pick, transforms]
var _mms := {}         # Vector2i -> [spec index, cell, PackedInt32Array instance indices, ...] MultiMeshes of that tile
var _shapes := {}      # shared BoxShape3D / CylinderShape3D by size
var _mm_src := {}      # "path|pick|card" -> [mesh, mesh transform, wind material or null]
var _mm_use := {}      # _mm_src key / emissive prefix -> live MultiMeshes using it (kit / prop assets drop at 0)
var _em_rules := []    # [MultiMesh name prefix, emissive png] (_mmi_emissive), applied as MultiMeshes are built
var _em_mats := {}     # prefix -> its emissive material (null: the mesh has no material)
var _seasoned := {}    # foliage_mats key -> season its uniforms were set for
var _glbs := []        # [node, its glb instance nodes (empty = unloaded), loader Callable -> Array, radius]: landmark,
                       # KGMU, church / sign / marker glbs, loaded within radius of the camera (_stream_glbs)
var _reloading := false  # a glb streaming back in: visuals only (anchors, colliders, lights, lists were kept)
var _half := {}        # Low / mobile: texture path -> WeakRef of its half-size copy (_mob)
var _collide_t := 1.0
var lm_rects := []   # [Transform3D, Rect2 local xz] of landmark glbs; OSM boxes under them are dropped
var mills := []      # mill landmark positions (Vector2)
var mill_done := {}  # mill landmark id -> wings placed
var kits := {}       # mill + house module id -> Array[Transform3D]
var density := 1.0   # foliage: 0.5 on Low quality or a non-Forward+ renderer
var tier: Dictionary = TIERS.High  # TIERS.Low with density 0.5
var tree_spots := PackedVector2Array()  # every scattered tree trunk (hammock)
var tree_species := PackedStringArray() # parallel: <species>_<age>
var terrain: Node3D  # world/terrain.gd; height() is the ground everything below sits on
const Y = {"sidewalk": 0.16, "shoulder": 0.12, "main_walk": 0.17, "riverbank": 0.11, "roads": 0.15, "runway": 0.18, "trail": 0.2, "river": 0.1, "parks": 0.08, "water": 0.12, "aprons": 0.14}
# Codex v2 surfaces (game/assets/v2/roads/<name>_{albedo,normal,orm}.png, 4 m period): kind -> [name, uv scale].
# Ribbon UV is U = meters along, V = 0..1 across, so U scale 0.25 = one 4 m repeat; V scale = width / 4.
# Streets, sidewalks and the trail are stylised shaders now (_surf); only the river banks keep Codex's surface.
const SURF = {"riverbank": ["river_rock", Vector2(0.25, 0.75)]}
const ROADS_V2 = "res://assets/v2/roads/%s_%s.png"
const DRAPE = 12.0   # max edge, m, of ribbon pieces and draped polygon triangles (terrain pixel is 4 m)

func _ready():
	build()

func build():
	for c in get_children():
		c.free()
	lamp_grid.clear(); lamp_pool.clear(); cobra_grid.clear(); cobra_pool.clear(); seats.clear(); food_trucks.clear(); market_tents.clear(); bcycle_docks.clear(); counters.clear(); leaf_cells.clear(); porch_grid.clear(); porch_pool.clear(); house_porch.clear(); house_counts.clear(); _house_spots.clear(); _emissive.clear(); night_on = false; slides.clear(); elevators.clear(); trail_bridges.clear(); span_decks.clear(); berm = {}; _berm_rect = Rect2(); _berm_grass.clear(); trail_gates.clear(); kiosks.clear(); jets.clear(); path_lights = 0; windsocks.clear(); anchors.clear()
	nature.clear(); forest.clear(); _imps.clear(); props.clear(); bld_spots.clear(); kit.clear(); seg_grid.clear(); bld_grid.clear(); stats.clear()
	sts.clear(); tiles.clear(); tile_bodies.clear(); lm_rects.clear(); mills.clear(); mill_done.clear(); kits.clear()
	hero_lights.clear(); _hero_n.clear(); _dropped.clear(); trolley_stops.clear()
	_later.clear(); _built.clear(); _passes.clear(); _specs.clear(); _mms.clear(); _mm_src.clear(); _mm_use.clear(); _bspecs.clear(); _bcol.clear(); _cols.clear(); _em_rules.clear(); _em_mats.clear(); _seasoned.clear()
	var q: String = force_quality if force_quality != "" else load("res://world/env.gd").load_quality()
	density = 0.5 if q == "Low" or RenderingServer.get_current_rendering_method() != "forward_plus" or OS.has_feature("mobile") else 1.0
	tier = TIERS.Low if density < 1.0 else TIERS.High
	stats.quality = "%s renderer=%s" % [q, RenderingServer.get_current_rendering_method()]
	tree_spots.clear()
	tree_species.clear()
	stats.ms = {"_t": Time.get_ticks_msec()}  # stage timings for check_world
	stats.mem = {}  # stage -> [static MB, resident MB (Linux /proc; -1 elsewhere)] after it (check_world memory budget)
	var lap := func(k): stats.ms[k] = Time.get_ticks_msec() - stats.ms._t; stats.ms._t = Time.get_ticks_msec(); stats.mem[k] = [OS.get_static_memory_usage() / 1000000, rss_mb()]; loading_tick(STAGE_DONE.get(k, load_progress))
	load_progress = 0.0
	terrain = load("res://world/terrain.gd").new()
	terrain.server = server
	terrain.radius = tier.terrain
	terrain.focus0 = stream_focus
	add_child(terrain)
	lap.call("terrain")
	var lms: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json"))
	_extra_lms = _extra_landmarks(lms)
	lms.append_array(_extra_lms)
	for lm in lms:  # all positions first (_lm_xf aims Furman's tower at the lake landmark)
		landmarks_xz[lm.id] = Vector2(lm.x, lm.z)
	for lm in lms:
		lm.model = _model(lm)
		if lm.id == "springer_street_tunnel" and _has(lm.model):
			_berm(lm)  # before anything is draped: roads, sidewalks, lamps and grass ride on the embankment
		if lm.id == "falls_park" and ResourceLoader.exists(lm.model):
			falls = _lm_xf(lm)
			var fp: Node3D = load(lm.model).instantiate()
			for g in fp.find_children("garden_*", "Node3D", true, false):
				gardens.append(falls * g.position)
			fp.free()
		if lm.get("mill"):
			mills.append(Vector2(lm.x, lm.z))
		if ResourceLoader.exists(lm.model) and not lm.get("statue"):
			var inst: Node3D = load(lm.model).instantiate()
			var r := Rect2()
			for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
				var a := m.get_aabb()
				r = r.merge(Rect2(a.position.x, a.position.z, a.size.x, a.size.z)) if r.has_area() else Rect2(a.position.x, a.position.z, a.size.x, a.size.z)
			inst.free()
			if r.get_area() > 100:
				lm_rects.append([_lm_xf(lm), r])
	for e in lm_rects:  # landmark glb footprints block scatter and lamps like building footprints do
		var r: Rect2 = e[1]
		_index_poly(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)].map(
			func(v): var w3: Vector3 = e[0] * Vector3(v.x, 0, v.y); return Vector2(w3.x, w3.z))))
	# the data after the landmark glbs (loaded one at a time for their footprints above): its many small blocks then
	# fill the heap those textures passed through instead of growing it (resident memory, docs/CHECKPOINT-memory.md)
	lap.call("landmark_rects")
	var w: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	w.buildings = _footprints()
	var pj = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json")) if FileAccess.file_exists("res://data/places.json") else {}
	nb_polys = pj.get("neighborhoods", [])
	parks_zones = pj.get("parks", [])
	counter_sites = pj.get("trail_counters", [])
	profiles = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/profiles.json")) if FileAccess.file_exists("res://data/content/profiles.json") else {}
	patios = 0
	nb_house_counts.clear(); nb_signs = 0; churches = 0; bells.clear(); church_types.clear(); schools = 0; markers = 0; fence_runs = 0
	lap.call("json")
	_rails = w.get("railroads", [])
	_kgmu(w)
	lap.call("kgmu")
	if falls != null:
		terrain.hole(falls, FALLS_HALF)  # falls_park.glb brings its own gorge terrain
	_road_net(w)  # streets, Main St, sidewalks, junction patches, crosswalks, curb extensions (docs/CHECKPOINT-roads.md)
	for r in w.get("runways", []):
		_ribbons("runway", [r.pts], r.width, Y.runway, COL.runway)
		_index_line(r.pts, r.width / 2 + 5)
	_polys("aprons", w.get("aprons", []), Y.aprons, COL.runway)
	_find_bridges(w)
	_ribbons("trail", w.trail, 4.0, Y.trail, COL.trail)  # trail.gdshader: asphalt, MUTCD dashed centre line, edge lines
	for side in [-1.0, 1.0]:  # crushed-stone shoulders just outside the asphalt; river rock banks
		_ribbons("shoulder", w.trail, 0.7, Y.shoulder, COL.park, false, side * 2.35)
		_ribbons("riverbank", w.river, 3.0, Y.riverbank, COL.river, true, side * 8.5)
	for l in w.trail:
		_index_line(l, 3.0, true)
	_trail_crossings(w)
	_trail_marks(w)
	_ribbons("river", w.river, 14.0, Y.river, COL.river, true)
	var parks: Array = w.parks.filter(func(p): return not _in_falls(_centroid(p)))
	# parks: Terrain3D paints their lawn (tools/osm control_map); `parks` still drives the park tree scatter
	for p in w.water.filter(func(p): return not _in_falls(_centroid(p))):
		_water_plane(PackedVector2Array(p.map(_v2)))
	lap.call("ribbons+polys")
	var blds: Array = w.buildings.filter(func(b): return not b.pts.any(func(q): return _in_falls(_v2(q))) and not _under_landmark(_centroid(b.pts)))
	for bl in blds:
		var fp := PackedVector2Array(bl.pts.map(_v2))
		_index_poly(fp)
		var c := _centroid(bl.pts)
		bld_spots.append(fp[0] + (fp[0] - c).normalized() * 2.0)
	lap.call("b_filter_index")
	blds = _mills(blds, lms)
	lap.call("b_mills")
	_buildings(blds, w.roads)
	blds.clear()
	w.erase("buildings")  # the footprints are boxes / kits / grids now (~136 MB as Dictionaries)
	lap.call("buildings")
	_commit()
	lap.call("commit")
	_storefronts()
	for id in kits:
		var cat := "houses" if id.begins_with("house") else "mills"  # budget: houses 300 m, mills 600 m
		_kit_tiers(id, _bld(id), kits[id], cat)
		if sel_cells.has(id) and id.begins_with("warehouse"):  # warehouse ghost signs: one random cell per building
			_selectable("wsign_" + id, _bld(id), kits[id], "sign", "res://assets/v2/buildings/warehouse_ghost_signs_atlas.json", sel_cells[id], "mills")
		elif sel_cells.has(id) and id == "mixed_use_3f":  # three independent shop signs (defaults 0 / 2 / 14)
			for k in 3:
				var nm: String = ["sign", "sign_2", "sign_3"][k]
				_selectable("musign%d_%s" % [k, id], _bld(id), kits[id], nm, "res://assets/v2/buildings/storefront_signs_atlas.json",
					sel_cells[id].map(func(cs): return cs[k]), "mills", true, [0, 2, 14][k])
		elif sel_cells.has(id) and id.begins_with("townhouse"):  # one door colour per unit
			_doors(id, sel_cells[id])
	stats.houses = kits.keys().filter(func(k): return k.begins_with("house")).map(func(k): return "%s=%d" % [k, kits[k].size()])
	stats.mill_modules = kits.keys().filter(func(k): return k.begins_with("mill")).map(func(k): return "%s=%d" % [k, kits[k].size()])
	lap.call("kits")
	_scatter(parks, w)
	lap.call("scatter")
	_furniture(w)
	lap.call("furniture")
	_landmarks()
	lap.call("landmarks")
	_trail_features(w)
	lap.call("trail_features")
	w.clear()  # world.json + footprints: everything is data or deferred tile content now
	bld_grid.clear()  # placement-only grids (_free_spot, _house): ~60 MB
	_house_spots.clear()
	stream([stream_focus], -1)  # the tiles around the start, all at once
	for c in get_children():  # Low / mobile: half-size maps on the glbs that are not streamed (props, trail features)
		if not tiles.values().has(c):
			_mob_node(c)
	lap.call("stream")
	stats.ms.erase("_t")

# Loading screen (docs/CHECKPOINT-mobile.md hand-off): the build blocks the main thread for ~10 s, so its long loops
# call loading_tick() every few thousand items: it lets menus.gd (group "loading_tick", throttled to 30 draws a second)
# draw a frame and advance the fact fade. load_progress is a coarse 0..1 of the build for the loading screen to read,
# set at each stage end (STAGE_DONE: roughly each stage's share of the ~50 s headless build) and inside the loops.
const STAGE_DONE = {"terrain": 0.12, "landmark_rects": 0.14, "json": 0.2, "kgmu": 0.21, "ribbons+polys": 0.26, "b_filter_index": 0.33,
	"b_mills": 0.4, "buildings": 0.72, "commit": 0.72, "kits": 0.73, "scatter": 0.8, "furniture": 0.85, "landmarks": 0.87, "trail_features": 0.88, "stream": 1.0}
var load_progress := 0.0
func loading_tick(frac := -1.0):
	if frac >= 0.0:
		load_progress = maxf(load_progress, clampf(frac, 0.0, 1.0))
	if is_inside_tree():
		get_tree().call_group("loading_tick", "loading_tick")

# Resident set size (VmRSS, or VmHWM = its peak) in MB from /proc/self/status; -1 where there is none.
static func rss_mb(key := "VmRSS") -> int:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ) if FileAccess.file_exists("/proc/self/status") else null
	while f and not f.eof_reached():
		var l := f.get_line()
		if l.begins_with(key + ":"):
			return int(l.split(":")[1].strip_edges().split(" ")[0]) / 1000
	return -1

# --- tiles ------------------------------------------------------------------------------

# buildings.json (tools/osm): one footprint per line; pts become Vector2s (what _v2 made of them anyway), h0 keeps
# hash() of the original first point (the per-building style seed), keys and string values are shared between
# footprints. ~136 MB while the city is built, instead of ~290 MB as one parsed JSON tree (189 MB unshared).
func _footprints() -> Array:
	var out := []
	var intern := {}
	var f := FileAccess.open("res://data/buildings.json", FileAccess.READ)
	while f and not f.eof_reached():
		var line := f.get_line()
		if line.is_empty():
			continue
		var bj = JSON.parse_string(line)
		if not bj is Dictionary or not bj.has("pts") or bj.pts.is_empty():
			continue  # a partial line (the file being rewritten by tools/osm): skip it
		var b: Dictionary = bj
		if out.size() % 4000 == 0:
			loading_tick(0.14 + 0.06 * out.size() / 110000.0)
		var d := {"pts": b.pts.map(func(q): return Vector2(q[0], q[1])), "h0": hash(b.pts[0])}
		for k in b:
			if k != "pts":
				d[intern.get_or_add(k, k)] = intern.get_or_add(b[k], b[k]) if b[k] is String else b[k]
		out.append(d)
	return out

func _tkey(p: Vector2, size := TILE) -> Vector2i:
	return Vector2i(floori(p.x / size), floori(p.y / size))

func _tile(k: Vector2i) -> Node3D:
	if not tiles.has(k):
		var t := Node3D.new()
		t.name = "tile_%d_%d" % [k.x, k.y]
		add_child(t)
		tiles[k] = t
	return tiles[k]

func _body(p: Vector3) -> StaticBody3D:
	var k := _tkey(Vector2(p.x, p.z))
	if not tile_bodies.has(k):
		tile_bodies[k] = StaticBody3D.new()
		tile_bodies[k].name = "colliders"
	return tile_bodies[k]

# Colliders are data until their tile builds; box and cylinder shapes are shared by size.
func _collide(shape: Shape3D, xf: Transform3D):
	var key := []  # exact sizes (Dictionary keys compare arrays by value)
	if shape is BoxShape3D:
		key = ["b", shape.size]
	elif shape is CylinderShape3D:
		key = ["c", shape.radius, shape.height]
	if key:
		shape = _shapes.get_or_add(key, shape)
	var k := _tkey(Vector2(xf.origin.x, xf.origin.z))
	if not _cols.has(k):
		_cols[k] = []
		_defer(k, _cols_emit.bind(k))
	_cols[k].append(shape)
	_cols[k].append(xf)

func _cols_emit(k: Vector2i):
	var c: Array = _cols[k]
	for i in range(0, c.size(), 2):
		var cs := CollisionShape3D.new()
		cs.shape = c[i]
		cs.transform = c[i + 1]
		_body(c[i + 1].origin).add_child(cs)

func _defer(k: Vector2i, f: Callable):
	_later.get_or_add(k, []).append(f)

# --- streaming --------------------------------------------------------------------------

# Build the tiles within tier.stream of any focus point (nearest first; beyond STREAM_NEAR only while under
# budget_ms, < 0 = no budget) and free the built ones beyond stream + hyst.
func stream(focus: Array, budget_ms := 8):
	var r: float = tier.stream
	var want := []
	for k: Vector2i in _later:
		var rect := Rect2(Vector2(k) * TILE, Vector2.ONE * TILE)
		var d := INF
		for p: Vector2 in focus:
			d = minf(d, p.distance_to(p.clamp(rect.position, rect.end)))
		if _built.has(k):
			if d > r + tier.hyst:
				_free_tile(k)
		elif d < r:
			want.append([d, k])
	want.sort_custom(func(a, b): return a[0] < b[0])
	var t0 := Time.get_ticks_msec()
	for e in want:
		if budget_ms >= 0 and e[0] > STREAM_NEAR and Time.get_ticks_msec() - t0 > budget_ms:
			break
		_build_tile(e[1])
	stats.tiles_built = _built.size()
	_stream_glbs(focus)

func _build_tile(k: Vector2i):
	_built[k] = true
	for f: Callable in _later[k]:
		f.call()
	_commit()
	var t: Node3D = tiles.get(k)
	if t == null or server:
		return
	_mob_node(t)
	for g in t.get_children():  # the state apply_night / apply_season gave everything already built
		if g.is_in_group("night_only"):
			g.visible = night_on
		elif g.is_in_group("fall_only"):
			g.visible = season == "fall"
		if night_on and g is GeometryInstance3D and _win_ok(g):
			g.material_overlay = _win_mat
		if season != "" and g is MultiMeshInstance3D and g.name.begins_with("nature_"):
			_season_mmi(g, season)
	if season != "":
		for key in foliage_mats:
			if _seasoned.get(key, "") != season:
				_season_key(key, season)

func _free_tile(k: Vector2i):
	_built.erase(k)
	var b: StaticBody3D = tile_bodies.get(k)
	tile_bodies.erase(k)
	if b and b.get_parent() == null:
		b.free()
	if not tiles.has(k):
		return
	for g in tiles[k].get_children():  # kit / prop meshes, materials and maps no MultiMesh uses any more are dropped
		for m in ["src", "em"]:
			var key: String = g.get_meta(m, "")
			if key != "":
				_mm_use[key] -= 1
				if _mm_use[key] <= 0 and not key.begins_with("res://assets/v2/foliage/"):  # foliage: few, shared atlases
					_mm_use.erase(key)
					if m == "src":
						_mm_src.erase(key)
					else:
						_emissive.erase(_em_mats[key])
						_em_mats.erase(key)
	tiles[k].free()
	tiles.erase(k)

# Low / mobile tier: every VRAM texture over 1024 px is drawn from its first mip level of at most MOB_MAX px (2K:
# half size, 4K: quarter), cut out of the imported mip chain (no recompression) and shared through _half. Applied to
# the materials of each tile, glb and MultiMesh source as it is built, so the full-size maps are freed as we go.
const MOB_MAX := 1024  # px: 4K maps drop two mip levels, 2K ones one
const MOB_TEX = ["albedo_texture", "normal_texture", "orm_texture", "roughness_texture", "metallic_texture", "emission_texture", "ao_texture"]
func _mob(t: Texture2D) -> Texture2D:
	var key := t.resource_path if t.resource_path != "" else str(t.get_instance_id())
	var wr: WeakRef = _half.get(key)
	var h: Texture2D = wr.get_ref() if wr else null
	if h:
		return h
	if t.get_width() <= MOB_MAX and t.get_height() <= MOB_MAX:
		return t  # imports are capped at 1024 (hero landmarks 2048): only maps over MOB_MAX lose levels, no readback
	var img := t.get_image()
	if img == null or not img.has_mipmaps():
		return t
	var lv := 1
	while (img.get_width() >> lv) > MOB_MAX or (img.get_height() >> lv) > MOB_MAX:
		lv += 1
	var small := Image.create_from_data(img.get_width() >> lv, img.get_height() >> lv, true, img.get_format(), img.get_data().slice(img.get_mipmap_offset(lv)))
	h = ImageTexture.create_from_image(small)
	_half[key] = weakref(h)
	return h

func _mob_mat(m: Material):
	if density >= 1.0 or server or m == null:
		return
	if m is BaseMaterial3D:
		for p in MOB_TEX:
			var t = m.get(p)
			if t is CompressedTexture2D:
				m.set(p, _mob(t))
	elif m is ShaderMaterial and m.shader:
		for u in m.shader.get_shader_uniform_list():
			var t = m.get_shader_parameter(u.name)
			if t is CompressedTexture2D:
				m.set_shader_parameter(u.name, _mob(t))

func _mob_node(n: Node):
	if density >= 1.0 or server:
		return
	for g: GeometryInstance3D in ([n] if n is GeometryInstance3D else []) + n.find_children("*", "GeometryInstance3D", true, false):
		_mob_mat(g.material_override)
		var mesh: Mesh = g.multimesh.mesh if g is MultiMeshInstance3D and g.multimesh else (g.mesh if g is MeshInstance3D else null)
		if mesh:
			for i in mesh.get_surface_count():
				_mob_mat(mesh.surface_get_material(i))
		if g is MeshInstance3D:
			for i in g.get_surface_override_material_count():
				_mob_mat(g.get_surface_override_material(i))

# Camera (title vista, player, free-fly), else the local rider, else stream_focus; a dedicated server: every rider.
func _focus() -> Array:
	var f := get_tree().get_nodes_in_group("collide_focus")
	if server:
		return f.map(func(n): return Vector2(n.global_position.x, n.global_position.z)) if f else [stream_focus]
	var cam := get_viewport().get_camera_3d()
	var p: Vector3 = cam.global_position if cam else (f[0].global_position if f else Vector3(stream_focus.x, 0, stream_focus.y))
	return [Vector2(p.x, p.z)]

# Every road.gdshader kind of a tile (roads_<class>, Main St, its walks, sidewalks, junction patches, crosswalks, curb
# extensions) shares one "streets" mesh and draw call per tile (perf budget): the kind's look travels in the vertex
# colour (r mode, g centre line, b lanes + 4 x edge lines, a the kind's index in STREET_KINDS; 8-bit exact).
const STREET_KINDS = ["roads_motorway", "roads_trunk", "roads_primary", "roads_secondary", "roads_tertiary", "roads_residential",
	"roads_unclassified", "roads_living_street", "roads_pedestrian", "roads_cycleway", "main_st", "main_walk", "sidewalk",
	"junction", "crosswalk", "crosswalk_brick", "bulbout"]
func _street_col(kind: String) -> Color:
	var look: Array = ROAD_LOOK.get(kind.trim_prefix("roads_"), [0, 1, false])
	return Color(ROAD_MODE.get(kind, 0) / 255.0, look[0] / 255.0, (look[1] + (4 if look[2] else 0)) / 255.0, STREET_KINDS.find(kind) / 255.0)

func _st(kind: String, p: Vector2, c: Color, vcol := false) -> SurfaceTool:
	var k := _tkey(p)
	var street := kind in STREET_KINDS
	var group := "streets" if street else kind
	var key := "%s|%d|%d" % [group, k.x, k.y]
	if not sts.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts[key] = [st, c, vcol, group, k]
	if street:
		sts[key][0].set_color(_street_col(kind))  # for the vertices this caller adds next
	return sts[key][0]

# One mesh per (kind, tile); buildings also give the tile its trimesh collider.
func _commit():
	for key in sts:
		var e: Array = sts[key]
		var st: SurfaceTool = e[0]
		st.generate_normals()
		var m := MeshInstance3D.new()
		m.name = "%s_%d_%d" % [e[3], e[4].x, e[4].y]
		m.mesh = st.commit()
		var sm := _surf(e[3])
		m.material_override = sm if sm else (_water_mat() if e[3] in ["water", "river"] else _mat(e[1], e[2]))
		m.visibility_range_end = RANGE.buildings if e[3] == "buildings" else RANGE.roads
		if e[3] != "buildings":  # flat ground ribbons and patches: no shadow-map passes (they only receive)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tile(e[4]).add_child(m)
		if e[3] == "buildings":
			var cs := CollisionShape3D.new()
			cs.shape = m.mesh.create_trimesh_shape()
			_body(Vector3((e[4].x + 0.5) * TILE, 0, (e[4].y + 0.5) * TILE)).add_child(cs)
	sts.clear()

# Every second: tile colliders in the tree only within 300 m of a rider (group "collide_focus").
func _physics_process(dt):
	if Engine.is_editor_hint():
		return
	_collide_t += dt
	if _collide_t < 1.0:
		return
	_collide_t = 0.0
	update_colliders(get_tree().get_nodes_in_group("collide_focus").map(func(n): return n.global_position))

func update_colliders(focus: Array):
	var on := 0
	for k: Vector2i in tile_bodies:
		var r := Rect2(Vector2(k) * TILE, Vector2.ONE * TILE)
		var near := false
		for f: Vector3 in focus:
			var p := Vector2(f.x, f.z)
			near = near or p.distance_to(p.clamp(r.position, r.end)) < COLLIDE_RANGE
		var b: StaticBody3D = tile_bodies[k]
		if near and b.get_parent() == null:
			_tile(k).add_child(b)
		elif not near and b.get_parent() != null:
			b.get_parent().remove_child(b)
		on += int(near)
	stats.collider_tiles_on = on

func _exit_tree():
	for b in tile_bodies.values():
		if b.get_parent() == null:
			b.free()

func _under_landmark(p: Vector2) -> bool:
	for e in lm_rects:
		var l: Vector3 = e[0].affine_inverse() * Vector3(p.x, 0, p.y)
		if e[1].has_point(Vector2(l.x, l.z)):
			return true
	return false

func _area(pts: PackedVector2Array) -> float:
	var a := 0.0
	for i in pts.size():
		a += pts[i].cross(pts[(i + 1) % pts.size()])
	return absf(a) / 2

# Unit vector from c toward the nearest road, perpendicular to that road (so kits align with the street).
func _road_dir(c: Vector2) -> Vector2:
	var best := INF
	var out := Vector2(0, -1)
	var k := _cell(c)
	for dx in range(-3, 4):
		for dy in range(-3, 4):
			for sg in seg_grid.get(k + Vector2i(dx, dy), []):
				if sg[3]:
					continue
				var cp := Geometry2D.get_closest_point_to_segment(c, sg[0], sg[1])
				if c.distance_to(cp) < best:
					best = c.distance_to(cp)
					var n: Vector2 = (sg[1] - sg[0]).orthogonal().normalized()
					out = n if n.dot(cp - c) >= 0 else -n
	return out

# Kit colliders: the catalog's collision_bounds (Codex mill/house catalogs: shell, roof, porch ... boxes)
# when the v2 module is in use, else one box of `box` size on the ground.
var kit_bounds := {}  # module id -> [[min, max], ...]

func _kit(id: String, xf: Transform3D, box: Vector3):
	kits.get_or_add(id, []).append(xf)
	if kit_bounds.has(id) and _bld(id).contains("/v2/"):
		for bb in kit_bounds[id]:
			var lo := Vector3(bb[0][0], bb[0][1], bb[0][2])
			var hi := Vector3(bb[1][0], bb[1][1], bb[1][2])
			var cs := BoxShape3D.new()
			cs.size = (hi - lo).abs()
			_collide(cs, xf * Transform3D(Basis(), (lo + hi) / 2))
		return
	var bs := BoxShape3D.new()
	bs.size = box
	_collide(bs, xf * Transform3D(Basis(), Vector3(0, box.y / 2, 0)))

func _load_catalogs():
	kit_bounds.clear()
	house_catalog.clear()
	for f in ["mill_catalog.json", "house_catalog.json", "warehouse_catalog.json", "neighborhood_civic_catalog.json"]:
		var path: String = "res://assets/v2/buildings/" + f
		if not FileAccess.file_exists(path):
			continue
		for md in JSON.parse_string(FileAccess.get_file_as_string(path)).modules:
			kit_bounds[md.name] = md.get("collision_bounds_godot_m", {}).values()
			if f.begins_with("house") and _has("res://assets/v2/buildings/%s.glb" % md.name):
				house_catalog[md.name] = md

func _front_xf(at: Vector2, front: Vector2) -> Transform3D:
	var z := -Vector3(front.x, 0, front.y)
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), _at(at))

# Mills: largest footprint >= 1000 m2 (not a house/church) within 150 m of each mill landmark becomes
# rows of wings parallel to its longest edge, front row on the road side, fronts (-Z) toward the road;
# smokestack + water tower just outside the two back corners. That footprint gets no extruded box.
func _mills(blds: Array, lms: Array) -> Array:
	if not ResourceLoader.exists(_bld("mill_wing_24m")):
		return blds
	var used := {}
	for lm in lms:
		if not lm.get("mill"):
			continue
		var best := -1
		var best_a := 1000.0
		for i in blds.size():
			var b: Dictionary = blds[i]
			if used.has(i) or b.get("type", "") in HOUSE_TYPES + ["church", "apartments", "garage"]:
				continue
			if _v2(b.pts[0]).distance_to(Vector2(lm.x, lm.z)) > 400:  # cheap reject before the polygon work
				continue
			var fp := PackedVector2Array(b.pts.map(_v2))
			var a := _area(fp)
			if a >= best_a and _centroid(b.pts).distance_to(Vector2(lm.x, lm.z)) < 150:
				best = i
				best_a = a
		if best < 0:
			continue
		used[best] = true
		mill_done[lm.id] = _mill_lot(PackedVector2Array(blds[best].pts.map(_v2)))
		for i in blds.size():  # the mill's other big footprints (>= 400 m2 within 150 m): wings only
			var b: Dictionary = blds[i]
			if used.has(i) or b.get("type", "") in HOUSE_TYPES + ["church", "apartments", "garage"] or _v2(b.pts[0]).distance_to(Vector2(lm.x, lm.z)) > 300:
				continue
			var fp := PackedVector2Array(b.pts.map(_v2))
			if _area(fp) >= 400.0 and _centroid(b.pts).distance_to(Vector2(lm.x, lm.z)) < 150:
				var n := _mill_lot(fp, true)
				if n > 0:
					used[i] = true
					mill_done[lm.id] += n
	var keep := []
	for i in blds.size():
		if not used.has(i):
			keep.append(blds[i])
	return keep

func _mill_lot(pts: PackedVector2Array, wings_only := false) -> int:
	var c := _centroid(Array(pts))
	var e := Vector2.RIGHT
	var longest := 0.0
	for i in pts.size():
		var d := pts[(i + 1) % pts.size()] - pts[i]
		if d.length() > longest:
			longest = d.length()
			e = d.normalized()
	var n := e.orthogonal()
	n = n if n.dot(_road_dir(c)) >= 0 else -n  # rows face the road side
	var u0 := INF; var u1 := -INF; var v0 := INF; var v1 := -INF
	for p in pts:
		u0 = minf(u0, (p - c).dot(e)); u1 = maxf(u1, (p - c).dot(e))
		v0 = minf(v0, (p - c).dot(n)); v1 = maxf(v1, (p - c).dot(n))
	var wings := 0
	var v := v1 - 6.0
	if not wings_only and _has(_bld("mill_main_3f")) and v1 - v0 >= 16.0:
		# road-side row: a chain of 24 m mains along the long axis, the tower at the front corner; wings behind
		var u := u0
		var k := 0
		var big := _area(pts) > 2000.0 and _has(_bld("mill_main_4f"))  # 4 storeys on the big lots (Codex brief)
		while u + 24.0 <= u1 + 2.0:
			var id := "mill_main_4f" if big else "mill_main_3f"
			var at := c + e * (u + 12.0) + n * (v1 - 8.0)
			if Geometry2D.is_point_in_polygon(at, pts):
				_kit(id, _front_xf(at, n), MILL[id])
				wings += 1
			u += 24.0
			k += 1
		if _has(_bld("mill_tower")):
			_kit("mill_tower", _front_xf(c + e * (u0 - 3.0) + n * (v1 - 3.0), n), MILL.mill_tower)
		v = v1 - 16.0 - 6.0
	while v >= v0 + 6.0 - 3.0 or wings == 0 and v > v0 - 6.0:
		var u := u0
		while u + 12.0 <= u1 + 2.0:
			var id := "mill_wing_24m" if u + 24.0 <= u1 + 2.0 else "mill_wing_12m"
			var half: float = MILL[id].x / 2
			var at := c + e * (u + half) + n * v
			if Geometry2D.is_point_in_polygon(at, pts):
				_kit(id, _front_xf(at, n), MILL[id])
				wings += 1
			u += MILL[id].x
		v -= 12.0
	if wings_only:
		return wings
	_kit("mill_smokestack", _front_xf(c + e * (u0 - 3.0) + n * (v0 - 3.0), n), MILL.mill_smokestack)
	_kit("mill_water_tower", _front_xf(c + e * (u1 + 4.5) + n * (v0 - 4.5), n), MILL.mill_water_tower)
	return wings

# Houses: residential-looking hub footprints away from Main St storefronts. Variant by area / mill
# proximity, 50% alt palette, front toward the nearest road, centered, shifted back so the porch line
# stays inside the street edge (max 3 m). Returns true if placed (then no box).
# Houses. v2 (Codex house_catalog.json): hub or mill-village footprints of 45..320 m2 away from Main St
# storefronts. Type by lot: shotgun on narrow lots (short side < 7 m or 2:1) and within 500 m of a mill,
# ranch on wide shallow ones (frontage >= 14 m and depth < 0.8 x frontage), victorian within 1.5 km of
# Main St downtown or 1 km of Travelers Rest, craftsman elsewhere; falls through the other types if
# the body doesn't fit (area 0.45..2.6 x the body, short side >= 0.7 x the body's). Palette alternates
# with the nearest placed house; front toward the nearest road; shifted back so the stairs stay inside
# the lot's street edge (max 4 m). Then v1's kit rules, then a box.
var house_catalog := {}
var house_counts := {}
var _house_spots := {}  # Vector2i (16 m cell) -> [Vector2, alt]

func _house(bld: Dictionary, pts: PackedVector2Array, fronts: Array, alt: bool) -> bool:
	var c := _centroid(Array(pts))
	var near_mill := mills.any(func(m): return c.distance_to(m) < 500)
	var a := _area(pts)
	var t: String = bld.get("type", "")
	var prof: Dictionary = nb_profile(int(bld.get("nb", -1)))
	if not (bld.get("hub") or c.distance_to(_nearest(mills, c)) < 600 or not prof.is_empty()):
		return false
	if not (t in HOUSE_TYPES or (t == "yes" and a >= 45 and a <= 320)):
		return false
	for f: Vector2 in fronts:
		if c.distance_to(f) < 30:
			return false
	var fdir := _road_dir(c)
	if house_catalog:
		var along := fdir.orthogonal()
		var wf := 0.0; var wf0 := INF; var d1 := -INF; var d0 := INF
		for p in pts:
			wf0 = minf(wf0, (p - c).dot(along)); wf = maxf(wf, (p - c).dot(along))
			d0 = minf(d0, (p - c).dot(fdir)); d1 = maxf(d1, (p - c).dot(fdir))
		var front_w := wf - wf0
		var depth := d1 - d0
		var short := minf(front_w, depth)
		var want := "craftsman"
		if not prof.is_empty():  # neighborhood profile: architecture_mix by weight, seeded per building
			want = _profile_style(prof, bld.h0)
			if want == "mill_cottage" and front_w >= 11.0 and house_catalog.has("house_mill_duplex"):
				want = "mill_duplex"
			var key: String = nb_polys[int(bld.nb)].key
			if key in MIDCENTURY and want in ["ranch", "split_level"] and rng.randf() < 0.5:  # Codex mid-century modules
				want = "brick_ranch_stone" if want == "ranch" else "contemporary_1970s"
			if want in ["townhouse_row", "mixed_use"] and a >= 150:  # Codex townhouse rows / mixed-use blocks
				var long := maxf(front_w, depth)
				var tid := "mixed_use_3f" if want == "mixed_use" else ("townhouse_row_5" if long >= 28.0 else "townhouse_row_3")
				if _has(_bld(tid)):
					_kit(tid, _front_xf(c, fdir), Vector3(30 if tid.ends_with("_5") else 18, 10, 12))
					if tid == "mixed_use_3f":  # three shop signs, cells differ from each other and the neighbours
						var cells := []
						for k2 in 3:
							cells.append(_sf_cell_pick(c + fdir.orthogonal() * (k2 * 6 - 6), bld.h0 + k2)[0])
						sel_cells.get_or_add(tid, []).append(cells)
					else:
						var doors := []
						for k2 in (5 if tid.ends_with("_5") else 3):
							doors.append(DOOR_COLORS[rng.randi() % DOOR_COLORS.size()])
						sel_cells.get_or_add(tid, []).append(doors)
					house_counts[tid] = house_counts.get(tid, 0) + 1
					nb_house_counts.get_or_add(prof.display_name, {})[tid] = nb_house_counts.get(prof.display_name, {}).get(tid, 0) + 1
					return true
			if want == "brick_warehouse" and _has(_bld("warehouse_brick_2f")) and a >= 150:  # Codex warehouses + ghost sign
				var wid := "warehouse_brick_%df" % (2 if a < 400 else (3 if a < 900 else 4))
				_kit(wid, _front_xf(c, fdir), Vector3(18, 3.8 * int(wid[-2]), 16))
				sel_cells.get_or_add(wid, []).append(rng.randi() % 8)
				house_counts[wid] = house_counts.get(wid, 0) + 1
				return true
			if want == "storefront" and sf_catalog:  # the real storefront tiler along this lot's own street frontage
				var segs := []
				for dx in range(-1, 2):
					for dy in range(-1, 2):
						for sg in seg_grid.get(_cell(c) + Vector2i(dx, dy), []):
							if not sg[3]:
								segs.append([sg[0], sg[1]])
				_sf_floors = clampi(int(bld.levels) if bld.levels else (int(round(bld.height / 3.3)) if bld.height else 2), 2, 5)
				_sf_building = bld.h0
				var n0 := _kit_count()
				var rest: Array = _front(pts, segs, segs, "")
				if _kit_count() > n0:
					var bst := _tkey(c)
					_bcol[bst] = WALLS[rng.randi() % WALLS.size()]
					for poly in rest:
						_extrude(bst, poly, bld.height if bld.height else _sf_floors * 3.3)
					house_counts["storefront_tiled"] = house_counts.get("storefront_tiled", 0) + 1
					return true
			if not house_catalog.has("house_" + want):  # kit not delivered: storefront / warehouse stand-ins
				var sub: String = STYLE_FALLBACK.get(want, "craftsman")
				if not sub.begins_with("house_"):
					if _has(_bld(sub)) and a >= 60:
						_kit(sub, _front_xf(c, fdir), MILL.get(sub, Vector3(8, 6.4, 10)))
						house_counts["%s->%s" % [want, sub]] = house_counts.get("%s->%s" % [want, sub], 0) + 1
						return true
					sub = "house_craftsman"
				house_counts["mapped_" + want] = house_counts.get("mapped_" + want, 0) + 1
				want = sub.trim_prefix("house_")
		elif near_mill or short < 7.0 or maxf(front_w, depth) / maxf(short, 0.1) > 2.0:
			want = "shotgun"
		elif front_w >= 14.0 and depth < 0.8 * front_w:
			want = "ranch"
		elif c.distance_to(landmarks_xz.get("main_street", Vector2.INF)) < 1500 or c.distance_to(landmarks_xz.get("travelers_rest_main_st", Vector2.INF)) < 1000:
			want = "victorian"
		var styles: Array = house_catalog.keys().filter(func(k): return not k.ends_with("_alt")).map(func(k): return k.trim_prefix("house_"))
		for style in [want] + styles.filter(func(x): return x != want):
			var md: Dictionary = house_catalog.get("house_" + style, {})
			if md.is_empty():
				continue
			var body := Vector2(md.body_footprint_m[0], md.body_footprint_m[1])
			if a < 0.45 * body.x * body.y or a > 2.6 * body.x * body.y or short < 0.7 * minf(body.x, body.y):
				continue
			var k := Vector2i((c / 16.0).floor())
			var nb = null
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for e in _house_spots.get(k + Vector2i(dx, dz), []):
						if nb == null or e[0].distance_to(c) < nb[0].distance_to(c):
							nb = e
			var use_alt: bool = (not nb[1]) if nb != null and nb[0].distance_to(c) < 30.0 else alt
			var id: String = "house_" + style + ("_alt" if use_alt and house_catalog.has("house_%s_alt" % style) else "")
			var stairs: float = -md.visual_bounds_godot_m[0][2]  # stairs reach, m in front of the origin
			var shift := clampf(stairs - d1, 0.0, 4.0)
			if not prof.is_empty():  # profile setback: front of the stairs lot_setback_m behind the street edge
				var dr := _road_dist(c)
				shift = clampf(stairs + float(prof.get("lot_setback_m", 6)) + 3.0 - dr, -4.0, 6.0)
			var xf := _front_xf(c - fdir * shift, fdir)
			_kit(id, xf, Vector3(body.x, md.visual_bounds_godot_m[1][1], body.y))
			house_porch.append(xf * Vector3(md.markers_godot_m.light[0], md.markers_godot_m.light[1], md.markers_godot_m.light[2]))
			_house_spots.get_or_add(k, []).append([c, use_alt])
			house_counts[id] = house_counts.get(id, 0) + 1
			if not prof.is_empty():
				nb_house_counts.get_or_add(prof.display_name, {})[style] = nb_house_counts.get(prof.display_name, {}).get(style, 0) + 1
				_lot_tree(c, fdir, prof)
				if style == "contemporary_1970s":  # wooded lot
					for k3 in 4:
						_tree(c + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(9, 16), "loblolly_pine" if k3 % 2 == 0 else "willow_oak")
				_lot_front(xf, md, prof, nb_polys[int(bld.nb)].key)
			return true
	if not bld.get("hub") or not _has(BLD % "house_small"):
		return false
	if not (t in HOUSE_TYPES or (t == "yes" and a >= 50 and a <= 250)):
		return false
	var id := "house_small" if a < 90 else "house_medium"
	if near_mill:
		id = "house_mill_village"
	var shell: Vector3 = HOUSE[id]
	var edge := 0.0
	for p in pts:
		edge = maxf(edge, (p - c).dot(fdir))
	var shift := clampf(shell.z / 2 + PORCH - edge, 0.0, 3.0)
	_kit(id + ("_alt" if alt else ""), _front_xf(c - fdir * shift, fdir), shell)
	house_counts["v1_" + id] = house_counts.get("v1_" + id, 0) + 1
	return true

# --- neighborhood layer (docs/CONTENT.md profiles; places.json neighborhoods from tools/osm) -----------------
# Profile styles map straight to house_<style> catalog modules; types Codex has not delivered use stand-ins.
const STYLE_FALLBACK = {"brick_ranch_stone": "house_ranch", "contemporary": "house_ranch", "contemporary_1970s": "house_ranch",
	"townhouse_row": "storefront_brick_2f", "mixed_use": "storefront_painted_2f", "storefront": "storefront_brick_2f", "brick_warehouse": "mill_wing_12m"}
const CANOPY_P = {"low": 0.15, "medium": 0.3, "high": 0.5}
var nb_polys := []       # places.json neighborhoods (profile polygons)
var profiles := {}       # profile key -> profile
var nb_house_counts := {}
var nb_signs := 0
var fence_runs := 0
var churches := 0

var _nb_grid := {}
func _nb_at(p: Vector2) -> int:  # profile polygon containing p (256 m grid of bounding boxes), -1 if none
	if _nb_grid.is_empty():
		for i in nb_polys.size():
			for ring in nb_polys[i].rings:
				var r := Rect2(_v2(ring[0]), Vector2.ZERO)
				for q in ring:
					r = r.expand(_v2(q))
				for gx in range(floori(r.position.x / 256), floori(r.end.x / 256) + 1):
					for gz in range(floori(r.position.y / 256), floori(r.end.y / 256) + 1):
						_nb_grid.get_or_add(Vector2i(gx, gz), []).append([i, PackedVector2Array(ring.map(_v2))])
		_nb_grid[Vector2i(1 << 20, 0)] = []
	for e in _nb_grid.get(Vector2i(floori(p.x / 256), floori(p.y / 256)), []):
		if Geometry2D.is_point_in_polygon(p, e[1]):
			return e[0]
	return -1

func nb_profile(i: int) -> Dictionary:
	return profiles.get(nb_polys[i].key, {}) if i >= 0 and i < nb_polys.size() else {}

func _profile_style(prof: Dictionary, seed: int) -> String:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var x := r.randf()
	var acc := 0.0
	for st in prof.architecture_mix:
		acc += float(prof.architecture_mix[st])
		if x <= acc:
			return st
	return prof.architecture_mix.keys()[-1]

func _pick(weights: Dictionary, r: float) -> String:
	var acc := 0.0
	for k in weights:
		acc += float(weights[k])
		if r <= acc:
			return k
	return weights.keys()[-1]

func _road_dist(c: Vector2) -> float:
	var best := 30.0
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for sg in seg_grid.get(_cell(c) + Vector2i(dx, dy), []):
				if not sg[3]:
					best = minf(best, c.distance_to(Geometry2D.get_closest_point_to_segment(c, sg[0], sg[1])))
	return best

const MURAL_HOODS = ["WEST END", "VILLAGE OF WEST GREENVILLE"]
const MIDCENTURY = ["GOWER ESTATES", "CLEVELAND FOREST", "BOTANY WOODS", "CHANTICLEER", "PARKINS MILL"]
const DOOR_COLORS = [Color("#1F3F5B"), Color("#7A1E1E"), Color("#2F4A2B"), Color("#C9A13B"), Color("#3B3B3B"), Color("#5B7F86")]
var bells := []          # church `bell` empties (world): Audio rings them at noon
var church_types := {}
var schools := 0
var markers := 0
# Church type by neighborhood (Codex brief): stone downtown / Hampton-Pinckney, white clapboard in mill
# villages and Travelers Rest, brick gothic in the older brick neighborhoods (everything else).
func _church_type(key: String) -> String:
	if key in ["DOWNTOWN", "HAMPTON-PINCKNEY", "PETTIGRU"]:
		return "church_stone"
	var mix: Dictionary = profiles.get(key, {}).get("architecture_mix", {})
	if key == "TRAVELERS REST" or "MILL" in key or float(mix.get("mill_cottage", 0.0)) >= 0.2:
		return "church_white_clapboard"
	return "church_brick_gothic"
var _mural_last := []  # [xz, cell] recent murals (never two adjacent alike)
func _murals(bld: Dictionary, pts: PackedVector2Array, h: float):
	var i := int(bld.get("nb", -1))
	if i < 0 or nb_polys[i].key not in MURAL_HOODS or h < 6.0 or not _has("res://assets/v2/props/mural_panel.glb"):
		return
	var c := _centroid(Array(pts))
	var road := _road_dir(c)
	for k in pts.size():
		var a := pts[k]
		var b := pts[(k + 1) % pts.size()]
		var L := a.distance_to(b)
		var out := (b - a).orthogonal().normalized()
		out = out if out.dot(a - c) > 0 else -out
		if L < 8.0 or out.dot(road) < 0.8:
			continue  # only long walls facing the street
		var n := maxi(1, int(L / 40.0))
		for j in n:
			var at := a.lerp(b, (j + 0.5) / n) + out * 0.04
			var cell := rng.randi() % 12
			for e in _mural_last:
				if e[0].distance_to(at) < 50.0 and e[1] == cell:
					cell = (cell + 1 + rng.randi() % 11) % 12
			_mural_last.append([at, cell])
			if _mural_last.size() > 8:
				_mural_last.pop_front()
			var xf := _facing_xf(at, out)
			xf.origin.y += 1.0
			props.get_or_add("mural_panel", []).append(xf)
			sel_cells.get_or_add("mural_panel", []).append(cell)

# Front of the lot (Codex garden kit): a fence run along the street edge with a gap at the stairs, by
# neighborhood (brick walls in Hampton-Pinckney / Pettigru / Downtown, picket where bungalows and mill
# cottages dominate, a little chain-link in mill villages, none in mid-century suburbs); a curbside mailbox
# where the profile has no sidewalks; a porch swing on ~20% of porches (a seat for the player and NPCs).
func _fence_kind(key: String, prof: Dictionary) -> String:
	if key in ["HAMPTON-PINCKNEY", "PETTIGRU", "DOWNTOWN"]:
		return "garden_fence_brick_wall"
	var mix: Dictionary = prof.get("architecture_mix", {})
	var old := float(mix.get("craftsman", 0)) + float(mix.get("mill_cottage", 0)) + float(mix.get("shotgun", 0)) + float(mix.get("foursquare", 0)) + float(mix.get("victorian", 0)) + float(mix.get("queen_anne", 0))
	var mid := float(mix.get("ranch", 0)) + float(mix.get("split_level", 0)) + float(mix.get("contemporary", 0))
	if mid > old:
		return ""
	if float(mix.get("mill_cottage", 0)) >= 0.2 and rng.randf() < 0.15:
		return "garden_fence_chain_link"
	return "garden_fence_picket" if rng.randf() < 0.55 else ""

func _lot_front(xf: Transform3D, md: Dictionary, prof: Dictionary, key: String):
	var stairs: float = -md.visual_bounds_godot_m[0][2]
	var sx: float = md.markers_godot_m.stairs_entry[0]
	var fk := _fence_kind(key, prof)
	if fk != "" and _has("res://assets/v2/props/%s.glb" % fk):
		var half: float = float(prof.get("typical_lot_width_m", 15)) / 2.0
		var z := -(stairs + 1.2)
		var x := -half + 1.0
		while x <= half - 1.0:
			if absf(x - sx) > 1.6:  # gap at the stairs_entry
				props.get_or_add(fk, []).append(xf * Transform3D(Basis(), Vector3(x, 0, z)))
			x += 2.0
		var bs := BoxShape3D.new()  # one collider per run side
		bs.size = Vector3(half - 1.6, 1.1, 0.12)
		_collide(bs, xf * Transform3D(Basis(), Vector3((-half + sx - 1.6) / 2.0, 0.55, z)))
		_collide(bs, xf * Transform3D(Basis(), Vector3((half + sx + 1.6) / 2.0, 0.55, z)))
		fence_runs += 1
	if prof.get("sidewalks", "one") == "none" and _has("res://assets/v2/props/mailbox_post.glb"):
		props.get_or_add("mailbox_post", []).append(xf * Transform3D(Basis(), Vector3(sx + 1.5, 0, -(stairs + 2.5))))
	if rng.randf() < 0.2 and _has("res://assets/v2/props/porch_swing.glb"):
		var pm: Array = md.markers_godot_m.porch
		var sw := xf * Transform3D(Basis(), Vector3(pm[0] + 1.6, pm[1], pm[2]))
		props.get_or_add("porch_swing", []).append(sw)
		seats.append([sw * Vector3(0, 0.55, 0), xf.basis.get_euler().y])

# A yard tree from the profile canopy (species weights, density = chance, age bias), behind the house.
func _lot_tree(c: Vector2, fdir: Vector2, prof: Dictionary):
	var cn: Dictionary = prof.get("canopy", {})
	if cn.is_empty() or rng.randf() > CANOPY_P.get(cn.get("density", "medium"), 0.3) * density:
		return
	var sp := _pick(cn.species, rng.randf())
	if not _has(FOLIAGE % (sp + "_mature")):
		return
	_tree(c - fdir * rng.randf_range(8, 12) + fdir.orthogonal() * rng.randf_range(-4, 4), sp)

# Verge trees (street_trees_in_verge), entry signs and church placeholders per profile polygon.
func _neighborhood_dressing(w: Dictionary):
	for r in w.roads:
		var prof := nb_profile(int(r.get("nb", -1)))
		if prof.is_empty() or not prof.get("street_trees_in_verge", false) or r["class"] not in ["residential", "tertiary", "unclassified"]:
			continue
		var off: float = ROAD_W.get(r["class"], 6.0) / 2 + 2.0
		_along([r.pts], 14.0 / density, func(p, n):
			for side in [-1, 1]:
				if rng.randf() < 0.7:
					_tree(p + n * off * side, _pick(prof.canopy.species, rng.randf())))
	if server:
		return
	for lm_id in landmarks_xz:  # historic markers at the hero landmarks
		var mp := "res://assets/v2/landmarks/%s.glb" % lm_id
		if _has(mp) and not lm_id.begins_with("kgmu") and not lm_id.begins_with("unity_park_"):
			var mq := _free_near(landmarks_xz[lm_id] + Vector2(18, 0), 15.0)
			_historic_marker(_facing_xf(mq, _road_dir(mq)), _lm_name(lm_id), "")
	for i in nb_polys.size():
		var np: Dictionary = nb_polys[i]
		if "historic" in str(np.get("kind", "")) or np.key in ["HAMPTON-PINCKNEY", "PETTIGRU", "EARLE STREET", "PARK AVENUE", "OVERBROOK", "COLONEL ELIAS EARLE"]:
			var hq := _free_near(_v2(np.entry) + Vector2(-4, 4), 12.0)
			_historic_marker(_facing_xf(hq, _road_dir(hq)), np.name, str(profiles.get(np.key, {}).get("banner", ["", ""])[1]))
		if not profiles.get(np.key, {}).get("entry_sign", false):
			continue
		var q := _free_near(_v2(np.entry) + Vector2(4, 4), 12.0)
		var sign := _placeholder("neighborhood_sign", _facing_xf(q, _road_dir(q)), Vector3(2.4, 1.2, 0.3), Color("#3D5A45"), np.name, np.key)
		sign.name = "nb_sign_%d" % i
		nb_signs += 1

# Name-atlas signs (neighborhood_sign, park_sign): <glb>_names_atlas.json / names atlas with cells keyed by
# profile key (or park name); the selectable `name` mesh's UV shifts to that cell. No atlas: the Label3D reads.
const NAME_ATLAS = {"neighborhood_sign": "res://assets/v2/props/neighborhood_names_atlas.json",
	"park_sign": "res://assets/v2/props/park_names_atlas.json", "park_sign_county": "res://assets/v2/props/park_names_atlas.json"}
func _name_cell(inst: Node3D, path: String, key: String):
	var aj: String = NAME_ATLAS.get(path.get_file().get_basename(), path.get_basename() + "_names_atlas.json")
	var mi: MeshInstance3D = inst.find_child("sign", true, false)
	if mi == null:
		mi = inst.find_child("name", true, false)
	if key == "" or mi == null or not FileAccess.file_exists(aj):
		return
	var atlas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(aj))
	if atlas.has("name_to_cell") and atlas.name_to_cell.has(key):  # park names atlas: exact park name -> cell id
		var cid := int(atlas.name_to_cell[key])
		for c in atlas.cells:
			if int(c.id) == cid:
				c["key"] = key
	for c in atlas.get("cells", []):
		if str(c.get("profile_key", c.get("key", ""))) == key:
			var m := (mi.get_active_material(0) as BaseMaterial3D).duplicate()
			var def: Dictionary = atlas.cells[0]
			m.uv1_offset = Vector3(c.uv_offset[0] - def.uv_offset[0], c.uv_offset[1] - def.uv_offset[1], 0)
			mi.material_override = m
			return

func _lm_name(id: String) -> String:
	for lm in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		if lm.id == id:
			return lm.name
	return id.capitalize()

# Codex historic_marker: title + one line painted on the blank text plate at its `marker_text` anchor.
func _historic_marker(xf: Transform3D, title: String, line: String):
	if server or not _has("res://assets/v2/props/historic_marker.glb"):
		return
	var node := Node3D.new()
	node.transform = xf
	add_child(node)
	var hm := func() -> Array:
		var inst: Node3D = load("res://assets/v2/props/historic_marker.glb").instantiate()
		node.add_child(inst)
		node.move_child(inst, 0)
		_dress("historic_marker", xf, inst, "res://assets/v2/props/historic_marker.glb")
		return [inst]
	_glb_track(node, hm.call(), hm)
	var l := Label3D.new()
	l.text = title.to_upper() + ("\n" + line if line else "")
	l.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 2.04, -0.125))
	l.pixel_size = 0.0022
	l.font_size = 40
	l.width = 430.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.modulate = Color(0.95, 0.9, 0.7)
	l.visibility_range_end = 40.0
	node.add_child(l)
	markers += 1

# Codex modules by catalog name when present (props/<name>.glb or landmarks/<name>.glb), else a labeled box.
func _placeholder(module: String, xf: Transform3D, size: Vector3, col: Color, text: String, cell_key := "") -> Node3D:
	var node := Node3D.new()
	node.transform = xf
	add_child(node)
	for path in ["res://assets/v2/props/%s.glb" % module, "res://assets/v2/landmarks/%s.glb" % module, "res://assets/v2/buildings/%s.glb" % module]:
		if _has(path):
			var kids := _ph_load(node, module, xf, path, cell_key)
			for b in kids[0].find_children("bell", "Node3D", true, false):
				bells.append(xf * b.position)
			node.set_meta("module", module)
			_glb_track(node, kids, _ph_load.bind(node, module, xf, path, cell_key))
			return node
	if node.get_child_count() == 0:
		var box := MeshInstance3D.new()
		box.mesh = BoxMesh.new()
		box.mesh.size = size
		box.position.y = size.y / 2 + (0.6 if module == "neighborhood_sign" else 0.0)
		box.material_override = _mat(col)
		node.add_child(box)
	var l := Label3D.new()
	l.text = text
	l.position = Vector3(0, size.y + (0.9 if module == "neighborhood_sign" else 1.5), 0)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.01 if module == "neighborhood_sign" else 0.02
	node.add_child(load("res://content/content.gd").floating_tag(l, 30.0))
	return node

func _ph_load(node: Node3D, module: String, xf: Transform3D, path: String, cell_key: String) -> Array:
	var inst: Node3D = load(path).instantiate()
	node.add_child(inst)
	node.move_child(inst, 0)
	_dress(module, xf, inst, path)
	_name_cell(inst, path, cell_key)
	var l1: String = path.get_basename() + "_lod1.glb"
	if not _has(l1):
		return [inst]
	var far: Node3D = load(l1).instantiate()  # LOD0 to 80 m, LOD1 beyond
	node.add_child(far)
	node.move_child(far, 1)
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_end = KIT_NEAR
	for m: MeshInstance3D in far.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_begin = KIT_NEAR
		m.visibility_range_end = RANGE.mills
	for b in far.find_children("*", "StaticBody3D", true, false):
		b.get_parent().remove_child(b)  # colliders from LOD0 only
		b.free()
	return [inst, far]

func _nearest(pts: Array, c: Vector2) -> Vector2:
	var best := Vector2.INF
	for p: Vector2 in pts:
		if p.distance_to(c) < best.distance_to(c):
			best = p
	return best

func _lm_xf(lm) -> Transform3D:
	# heading clockwise from north; model front is -Z
	var h: float = lm.heading_deg
	if lm.id == "furman_bell_tower" and _has(LANDMARK_V2 % lm.id) and landmarks_xz.has("furman_lake"):
		var d: Vector2 = landmarks_xz.furman_lake - Vector2(lm.x, lm.z)  # Codex's layout: the peninsula tip (-Z) into the lake
		h = fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0)
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(-h)), _at(Vector2(lm.x, lm.z)))
	if lm.get("summit", false):  # the ruin's footings (~3.5 m out) on the lowest ground under them, never floating
		var lo := INF
		for k in 8:
			var q := Vector2(lm.x, lm.z) + Vector2.from_angle(k * TAU / 8.0) * 3.5
			lo = minf(lo, surface_y(q))
		xf.origin.y = lo
	elif lm.id in FALLS_IDS:  # bridge + falls: bank tops (Y 0 in the glb) at the mean terrain of the footprint corners
		xf.origin.y = falls_corners(xf).reduce(func(a, c): return a + terrain.height(c.x, c.z), 0.0) / 4.0
	elif lm.id == "springer_street_tunnel" and _has(_model(lm)):  # Codex tunnel: floor tilted from portal to portal (40 m on Z)
		var pn: Vector3 = xf * Vector3(0, 0, -20)
		var ps: Vector3 = xf * Vector3(0, 0, 20)
		var fl: Array = lm.get("floor_m", [terrain.height(pn.x, pn.z), terrain.height(ps.x, ps.z)])  # tools/osm tunnel_cut
		xf.origin.y = (fl[0] + fl[1]) / 2.0
		xf.basis = xf.basis * Basis(Vector3.RIGHT, -atan2(fl[1] - fl[0], 40.0))  # +Z (south portal) rises by fl[1] - fl[0]
	elif lm.has("span_m"):  # Unity Park bridges: deck ends (Y -0.35 in the glb) on the higher bank
		var e0: Vector3 = xf * Vector3(-lm.span_m / 2, 0, 0)
		var e1: Vector3 = xf * Vector3(lm.span_m / 2, 0, 0)
		xf.origin.y = maxf(terrain.height(e0.x, e0.z), terrain.height(e1.x, e1.z)) + 0.35
	return xf

func falls_corners(xf: Transform3D) -> Array:
	return [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)].map(
		func(c): return xf * (c * Vector3(FALLS_HALF.x, 0, FALLS_HALF.y)))

# Ground point on the terrain (or the Springer St road embankment over it; under: the tunnel floor through it).
func _at(p: Vector2, up := 0.0, under := false) -> Vector3:
	return Vector3(p.x, surface_y(p, under) + up, p.y)

func surface_y(p: Vector2, under := false) -> float:
	var t: float = terrain.height(p.x, p.y)
	return maxf(t, berm_y(p, under)) if _berm_rect.has_point(p) else t

func _centroid(pts: Array) -> Vector2:
	var c := Vector2.ZERO
	for q in pts:
		c += _v2(q)
	return c / maxf(1, pts.size())

func _in_falls(p: Vector2) -> bool:
	if falls == null:
		return false
	var l: Vector3 = falls.affine_inverse() * Vector3(p.x, 0, p.y)
	return absf(l.x) <= FALLS_HALF.x and absf(l.z) <= FALLS_HALF.y

# --- spatial hash for scatter rejection ---------------------------------------------

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))

func _index_line(line: Array, clear: float, is_trail := false):
	for i in line.size() - 1:
		var a := _v2(line[i])
		var b := _v2(line[i + 1])
		var lo := _cell(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * clear)
		var hi := _cell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * clear)
		var e := [a, b, clear, is_trail]  # one entry shared by every cell it covers (read-only)
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				seg_grid.get_or_add(Vector2i(x, y), []).append(e)

func _index_poly(pts: PackedVector2Array):
	var r := Rect2(pts[0], Vector2.ZERO)
	for q in pts:
		r = r.expand(q)
	var lo := _cell(r.position)
	var hi := _cell(r.end)
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			bld_grid.get_or_add(Vector2i(x, y), []).append(pts)

func _free_spot(p: Vector2, check_roads := true) -> bool:
	if _in_falls(p):
		return false
	var c := _cell(p)
	for poly in bld_grid.get(c, []):
		if Geometry2D.is_point_in_polygon(p, poly):
			return false
	if check_roads:
		for sg in seg_grid.get(c, []):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])) < sg[2]:
				return false
	return true

# --- nature --------------------------------------------------------------------------

func _yaw(p: Vector2, scale := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale), _at(p))

func _age() -> String:
	var r := rng.randi() % 100
	return "young" if r < AGES[0][1] else ("medium" if r < AGES[0][1] + AGES[1][1] else "mature")

# One tree: species by place, pine above PINE_M, 20% red maple mixed in everywhere else; medium and
# mature trunks collide (0.3 m cylinder).
func _tree(p: Vector2, species: String) -> bool:
	if nature.get("_trees", 0) >= TREE_CAP or not _free_spot(p):
		return false
	if terrain.height(p.x, p.y) + terrain.meta.ground_m > PINE_M:
		species = "loblolly_pine"
	elif rng.randf() < 0.2:
		species = "red_maple"
	var age := _age()
	nature.get_or_add(species + "_" + age, []).append(_yaw(p, rng.randf_range(0.85, 1.15)))
	nature._trees = nature.get("_trees", 0) + 1
	tree_spots.append(p)
	tree_species.append(species + "_" + age)
	if age != "young":
		var trunk := CylinderShape3D.new()
		trunk.radius = 0.3
		trunk.height = 4.0
		_collide(trunk, Transform3D(Basis(), _at(p, 2.0)))
	return true

func _ground(id: String, p: Vector2):
	if nature.get("_ground", 0) < GROUND_CAP and _free_spot(p):
		nature.get_or_add(id, []).append(_yaw(p, rng.randf_range(0.8, 1.25)))
		nature._ground = nature.get("_ground", 0) + 1

# Calls f(point, normal) every `step` m along each line (carrying the remainder across vertices).
func _along(lines: Array, step: float, f: Callable):
	for line in lines:
		var carry := 0.0
		for i in line.size() - 1:
			var a := _v2(line[i])
			var b := _v2(line[i + 1])
			var L := a.distance_to(b)
			if L < 0.01:
				continue
			var nrm := (b - a).orthogonal() / L
			var s := step - carry
			while s <= L:
				f.call(a.lerp(b, s / L), nrm)
				s += step
			carry = L - (s - step)

# v2 foliage by land use (docs: round B). Densities scale with `density`.
#  parks: willow oak 1/120 m2, groundcover 1/40 m2; downtown streets: willow oak rows every 15 m;
#  Main St downtown + Travelers Rest: crepe myrtle every 10 m; houses: southern magnolia beside 30%;
#  trail: tree rows 5 m out every 12 m, groundcover both edges (3.1-3.8 m) every 4 m, wildflowers every 9 m;
#  Reedy banks: river cane / fern every 6 m; above 350 m: loblolly pine forest on a jittered 32 m grid.
func _scatter(parks: Array, w: Dictionary):
	if not ResourceLoader.exists(FOLIAGE % "willow_oak_mature"):
		return
	rng.seed = 7
	var d := density
	for g in gardens:  # Falls Park planting beds: one crepe myrtle or magnolia each, never swapped for pine/maple
		var sp := "crepe_myrtle" if gardens.find(g) % 2 == 0 else "southern_magnolia"
		var age := _age()
		var xf := _yaw(Vector2(g.x, g.z), rng.randf_range(0.9, 1.1))
		xf.origin = g
		nature.get_or_add(sp + "_" + age, []).append(xf)
		nature._trees = nature.get("_trees", 0) + 1
	stats.garden_trees = gardens.size()
	for poly in parks:
		var pts := PackedVector2Array(poly.map(_v2))
		var r := Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			r = r.expand(q)
		var area := _area(pts)
		for kind in [["tree", 120.0], ["ground", 40.0]]:
			var want := int(area / kind[1] * d)
			for i in want * 3:
				if want <= 0:
					break
				var p := r.position + Vector2(rng.randf(), rng.randf()) * r.size
				if not Geometry2D.is_point_in_polygon(p, pts):
					continue
				if kind[0] == "tree":
					_tree(p, "dogwood" if rng.randf() < 0.15 and _has(FOLIAGE % "dogwood_mature") else "willow_oak")
				else:
					_ground(GROUND[rng.randi() % GROUND.size()], p)
				want -= 1
	var dt: Vector2 = Vector2(landmarks_xz.get("main_street", Vector2.ZERO))
	var tr: Vector2 = Vector2(landmarks_xz.get("travelers_rest_main_st", Vector2(1e9, 1e9)))
	for rd in w.roads:
		var c := _v2(rd.pts[0])
		var main: bool = rd.get("name", "") in MAIN and (c.distance_to(dt) < 1500 or c.distance_to(tr) < 1000)
		if not main and not (rd["class"] in CROSS and c.distance_to(dt) < 2000):
			continue
		var mh := _main_hw(rd, _clean(rd.pts)) if main else 0.0
		var off: float = mh + 1.3 if mh > 0.0 else ROAD_W.get(rd["class"], 8.0) / 2 + 2.5  # Main St: tree wells in the kerb band
		_along([rd.pts], (10.0 if main else 15.0) / d, func(p, n):
			for side in [-1, 1]:
				if main or rng.randf() < 0.6:
					_tree(p + n * off * side, "crepe_myrtle" if main else "willow_oak"))
	for id in kits:
		if id.begins_with("house"):
			for xf: Transform3D in kits[id]:
				if rng.randf() < 0.3 * d:
					var p := xf * Vector3(rng.randf_range(5, 7) * (1 if rng.randf() < 0.5 else -1), 0, 5)
					_tree(Vector2(p.x, p.z), "dogwood" if rng.randf() < 0.4 and _has(FOLIAGE % "dogwood_mature") else "southern_magnolia")
	_along(w.trail, 12.0 / d, func(p, n):
		for side in [-1, 1]:
			if rng.randf() >= 0.3 and p.length() > 1200.0:
				_tree(p + n * 5.0 * side, "willow_oak" if rng.randf() < 0.5 else "red_maple"))
	_along(w.trail, 4.0 / d, func(p, n):
		for side in [-1, 1]:
			_ground(GROUND[rng.randi() % 3], p + n * rng.randf_range(3.1, 3.8) * side))  # just past the 3 m trail clearance
	_along(w.trail, 9.0 / d, func(p, n):
		_ground(FLOWERS[rng.randi() % 2], p + n * 3.3 * (1 if rng.randf() < 0.5 else -1)))
	_along(w.river, 6.0 / d, func(p, n):
		for side in [-1, 1]:
			_ground(BANK[rng.randi() % 2], p + n * rng.randf_range(8.0, 10.0) * side))
	_neighborhood_dressing(w)
	_pocket_parks()
	_leaf_litter(w)
	_forest(w)
	for e in _berm_grass:
		nature.get_or_add(e[0], []).append(e[1])
	_berm_grass.clear()
	stats.nature = nature.get("_trees", 0) + nature.get("_ground", 0)
	nature.erase("_trees")
	nature.erase("_ground")
	var per := {}
	for id in nature:
		var sp: String = id.trim_suffix("_young").trim_suffix("_medium").trim_suffix("_mature")
		per[sp] = per.get(sp, 0) + nature[id].size()
	stats.species = per
	var t := tier
	for id in nature:
		var age: String = id.get_slice("_", id.get_slice_count("_") - 1)
		if not age in ["young", "medium", "mature"]:
			_multimesh("nature_" + id, FOLIAGE % id, nature[id], "grass", [0.0, t.ground, t.gmargin])
		else:
			var young: String = id.trim_suffix(age) + "young"
			var lod1: String = FOLIAGE % (id + "_lod1")
			_multimesh("nature_" + id, FOLIAGE % id, nature[id], "trees", [0.0, t.full, 0.0])
			if _has(lod1):  # Codex LOD1 (3.9k tris) for the mid tier
				_multimesh("nature_" + id + "_mid", lod1, nature[id], "trees", [t.full, t.young, 0.0])
			elif age != "young":  # fallback: the young mesh scaled up to this variant's height
				var k := _height(FOLIAGE % id) / _height(FOLIAGE % young)
				_multimesh("nature_" + id + "_mid", FOLIAGE % young, nature[id].map(func(x): return x.scaled_local(Vector3.ONE * k)), "trees", [t.full, t.young, 0.0])
			else:
				_multimesh("nature_" + id + "_mid", FOLIAGE % id, nature[id], "trees", [t.full, t.young, 0.0])
			var imp := _impostor_once(id)
			_multimesh("nature_" + id + "_card", FOLIAGE % id, nature[id], "trees", [t.young, t.fade, t.margin], imp[0] if imp else _card(id), imp[1] if imp else null)
	var ft: Dictionary = FOREST_TIERS.Low if density < 1.0 else FOREST_TIERS.High
	for id in forest:
		var lod1: String = FOLIAGE % (id + "_lod1")
		_multimesh("nature_f_" + id, FOLIAGE % id, forest[id], "trees", [0.0, ft.full, 0.0])
		_multimesh("nature_f_" + id + "_mid", lod1 if _has(lod1) else FOLIAGE % id, forest[id], "trees", [ft.full, ft.young, 0.0])
		var fimp := _impostor_once(id)
		_multimesh("nature_f_" + id + "_card", FOLIAGE % id, forest[id], "trees", [ft.young, ft.fade, ft.margin], fimp[0] if fimp else _card(id), fimp[1] if fimp else null)
	for m in foliage_mats.values():  # the impostors (every species, loaded above): half size on Low / mobile
		_mob_mat(m)

func _impostor_once(id: String) -> Array:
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
func _impostor(id: String) -> Array:
	var js := "res://assets/v2/foliage/%s_impostor.json" % id
	if not FileAccess.file_exists(js):  # dogwood: seasonal impostors only; bind fall until apply_season
		js = "res://assets/v2/foliage/%s_fall_impostor.json" % id
	if not FileAccess.file_exists(js) or not _has(js.get_basename() + ".png"):
		return []
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(js))
	var q := QuadMesh.new()  # x, y in [-0.5, 0.5]; UV v = 0 at the top, as the atlas
	var m := ShaderMaterial.new()
	m.shader = load("res://world/impostor.gdshader")
	m.set_shader_parameter("albedo_tex", load(js.get_basename() + ".png"))
	m.set_shader_parameter("normal_tex", load(js.get_basename() + "_normal.png"))
	m.set_shader_parameter("frame_w", meta.frame_width_m)
	m.set_shader_parameter("frame_h", meta.frame_height_m)
	m.set_shader_parameter("center_h", meta.center_height_m)
	m.set_shader_parameter("alpha_cut", meta.get("alpha_cutoff", 0.5))
	foliage_mats["impostor:" + id] = m
	q.custom_aabb = AABB(Vector3(-meta.frame_width_m / 2, 0, -meta.frame_width_m / 2), Vector3(meta.frame_width_m, meta.frame_height_m, meta.frame_width_m))
	return [q, m]

# Two crossed quads the size of the variant's AABB, a soft round alpha blob tinted per species.
var _cards := {}
func _card(id: String) -> Mesh:
	if _cards.has(id):
		return _cards[id]
	var src: Node3D = load(FOLIAGE % id).instantiate()
	var box := AABB()
	for m: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		box = box.merge(m.get_aabb()) if box.size != Vector3.ZERO else m.get_aabb()
	src.free()
	var r := maxf(box.size.x, box.size.z) / 2
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ax in [Vector3.RIGHT, Vector3.BACK]:
		var q := [[-r, box.position.y, 0.0, 1.0], [r, box.position.y, 1.0, 1.0], [r, box.end.y, 1.0, 0.0], [-r, box.end.y, 0.0, 0.0]]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)  # ponytail: up normals light the card like a canopy, not a flat sign
			st.set_uv(Vector2(q[i][2], q[i][3]))
			st.add_vertex(ax * q[i][0] + Vector3.UP * q[i][1])
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.45)
	g.fill_to = Vector2(0.5, 0.0)
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color(1, 1, 1, 1))
	g.gradient.set_color(1, Color(0.8, 0.8, 0.8, 0))
	m.albedo_texture = g
	m.albedo_color = CARD_TINT.get(id.trim_suffix("_" + id.get_slice("_", id.get_slice_count("_") - 1)), Color("#58703A"))
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, m)
	_cards[id] = mesh
	return mesh

func _height(path: String) -> float:
	var src: Node3D = load(path).instantiate()
	var h := 0.0
	for m: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		h = maxf(h, m.get_aabb().end.y)
	src.free()
	return h

# --- street furniture -----------------------------------------------------------------

func _prop(id: String, xf: Transform3D, box := Vector3.ZERO):
	props.get_or_add(id, []).append(xf)
	if box != Vector3.ZERO:
		var bs := BoxShape3D.new()
		bs.size = box
		_collide(bs, xf * Transform3D(Basis(), Vector3(0, box.y / 2, 0)))

func _facing_xf(at: Vector2, front: Vector2) -> Transform3D:
	var f := Vector3(front.x, 0, front.y).normalized()
	return Transform3D(Basis(Vector3.UP.cross(-f), Vector3.UP, -f), _at(at))

# Lamp families on the Duke positions (Codex v2): the Main St lantern along Main St downtown and the
# Cultural Corridor, the cobra head everywhere else; v1's lamp_post when the v2 files are missing.
const LAMPS = {"lamp_post_main_st": [Vector3(0, 4.87, 0), Vector3(0.3, 5.6, 0.3)], "lamp_post_cobra": [Vector3(0, 9.015, -2.45), Vector3(0.3, 9.3, 0.3)]}

func _lamp_id(p: Vector2, main_segs: Array) -> String:
	if not _has("res://assets/v2/props/lamp_post_main_st.glb"):
		return "lamp_post"
	if p.distance_to(landmarks_xz.get("cultural_corridor", Vector2.INF)) < 300.0:
		return "lamp_post_main_st"
	for sg in main_segs:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])) < 25.0:
			return "lamp_post_main_st"
	return "lamp_post_cobra"

func _furniture(w: Dictionary):
	if not ResourceLoader.exists(PROPS % "lamp_post"):
		return
	# lamp posts: the Duke Energy points (tools/bwg) facing the nearest road; else v1's
	# every 20 m both sides of Main St downtown, 1.5 m beyond the curb, facing the street
	var main_segs := _segments(w.roads, func(r): return r.get("name", "") in MAIN and _v2(r.pts[0]).distance_to(landmarks_xz.get("main_street", Vector2.ZERO)) < 1500)
	for q in w.get("lamps", []):
		var lp := _v2(q)
		if _free_spot(lp, false):
			var lid := _lamp_id(lp, main_segs)
			var lp_prof: Dictionary = nb_profile(_nb_at(lp))
			if lid != "lamp_post" and lp_prof.get("lamp", "") == "main_st":
				lid = "lamp_post_main_st"
			_prop(lid, _facing_xf(lp, _road_dir(lp)), LAMPS[lid][1] if LAMPS.has(lid) else Vector3(0.3, 5.3, 0.3))
	for r in ([] if w.has("lamps") else w.roads):
		if r.get("name", "") not in MAIN or r.pts[0][1] <= DOWNTOWN_Z:
			continue
		var off: float = ROAD_W.get(r["class"], 8.0) / 2 + 1.5
		var carry := 0.0
		for i in r.pts.size() - 1:
			var a := _v2(r.pts[i])
			var b := _v2(r.pts[i + 1])
			var L := a.distance_to(b)
			var nrm := (b - a).orthogonal().normalized()
			var s := 20.0 - carry
			while s <= L:
				for side in [-1, 1]:
					var p: Vector2 = a.lerp(b, s / L) + nrm * off * side
					if _free_spot(p, false):
						_prop("lamp_post", _facing_xf(p, -nrm * side), Vector3(0.3, 5.3, 0.3))
				s += 20.0
			carry = L - (s - 20.0)
	# bench + bike rack in front of every 4th storefront, trash can beside every 3rd bench
	var n := 0
	var benches := 0
	for id in kit:
		for t: Transform3D in kit[id]:
			n += 1
			if n % 4:
				continue
			var bench := t * Transform3D(Basis(), Vector3(-1, 0, -5.5))
			_prop("bench", bench, Vector3(1.8, 1.0, 0.6))
			_prop("bike_rack", t * Transform3D(Basis(), Vector3(1.3, 0, -5.5)))
			benches += 1
			if benches % 3 == 0:
				_prop("trash_can", bench * Transform3D(Basis(), Vector3(-1.4, 0, 0)))
	# trail signs where the SRT crosses a road (one per 60 m cell, crossing angle > 30 deg), facing oncoming riders.
	# Connector routes are skipped: they run on streets, so every node would count as a crossing.
	var used := {}
	for idx in w.get("srt", []):
		var line: Array = w.trail[idx]
		for i in line.size() - 1:
			var a := _v2(line[i])
			var b := _v2(line[i + 1])
			for sg in seg_grid.get(_cell((a + b) / 2), []):
				if sg[3]:
					continue  # trail vs trail
				if absf((b - a).normalized().dot((sg[1] - sg[0]).normalized())) > 0.87:
					continue  # running alongside a road, not crossing it (< 30 deg)
				var hit = Geometry2D.segment_intersects_segment(a, b, sg[0], sg[1])
				if hit == null or used.has(Vector2i(hit / 60.0)):
					continue
				used[Vector2i(hit / 60.0)] = true
				var dir := (b - a).normalized()
				_prop("trail_sign", _facing_xf(hit - dir * 6 + dir.orthogonal() * 3, -dir))
	_kiosks(w)
	# mile signposts: _trail_marks (official mileage)
	_street_props(w)
	if _has("res://assets/v2/props/sidewalk_planter.glb"):  # planters on the Main St / Pendleton St sidewalks every 25 m
		# (Main St's streetscape core has its planters on the curb extensions: _junctions)
		for r in w.roads.filter(func(r): return r.get("name", "") in MAIN + ["Pendleton Street"] and _v2(r.pts[0]).distance_to(landmarks_xz.get("main_street", Vector2.ZERO)) < 2500 \
				and _main_hw(r, _clean(r.pts)) == 0.0):
			var off2: float = ROAD_W.get(r["class"], 8.0) / 2 + 2.2
			_along([r.pts], 25.0, func(p, n):
				for sd in [-1, 1]:
					var q: Vector2 = p + n * off2 * sd
					if _free_spot(q, false):
						_prop("sidewalk_planter", _facing_xf(q, -n * sd), Vector3(1.1, 0.75, 0.6)))
	if _has("res://assets/v2/props/gallery_sign.glb"):  # Pendleton St arts district: a gallery sign every 60 m, alternating sides
		var side := [1.0]
		for r in w.roads.filter(func(r): return r.get("name", "") == "Pendleton Street"):
			var off: float = ROAD_W.get(r["class"], 8.0) / 2 + 1.5
			_along([r.pts], 60.0, func(p, n):
				var q: Vector2 = p + n * off * side[0]
				if _free_spot(q, false):
					_prop("gallery_sign", _facing_xf(q, -n * side[0]), Vector3(0.6, 2.2, 0.3))
				side[0] = -side[0])
	_lamp_setup()
	stats.props = props.keys().map(func(k): return "%s=%d" % [k, props[k].size()])
	for id in props:
		var pv2: String = "res://assets/v2/props/%s.glb" % id
		var path: String = pv2 if _has(pv2) else PROPS % id
		var far: float = 450.0 if id.begins_with("lamp_post") else RANGE.props
		var l1: String = pv2.get_basename() + "_lod1.glb"
		if _has(l1):  # Codex LOD1: LOD0 to 40 m, LOD1 beyond
			_multimesh("props_" + id, path, props[id], "props", [0.0, 40.0, 0.0])
			_multimesh("propslod1_" + id, l1, props[id], "props", [40.0, far, 0.0])
			_mmi_emissive("propslod1_" + id + "_", l1.get_basename() + "_emissive.png")
		else:
			_multimesh("props_" + id, path, props[id], "props", [0.0, far, 0.0])
		if path.contains("/v2/"):  # night emissive, imported strength kept (x night)
			_mmi_emissive("props_" + id + "_", path.get_basename() + "_emissive.png")
		if id == "mural_panel" and sel_cells.has(id):
			_selectable("murals_" + id, path, props[id], "mural", "res://assets/v2/props/neighborhood_murals_atlas.json", sel_cells[id], "props")
		if id.ends_with("edge_light"):  # their `light` points join the pool
			for t: Transform3D in props[id]:
				_pool_mark(t * Vector3(0, 0.56, 0))

# v2 street props that are more than decoration (Codex street_prop_catalog.json).
#  picnic tables in parks (1 per 5000 m2, max 4); seats of benches + tables for sitting;
#  food trucks (fictional vendors, restaurant menus) at Falls Park, Unity Park and Main St;
#  Saturday Market: 8 tents in Main St between Washington St and McBee Ave, Saturdays 8:00-12:00;
#  BCycle stations with docked bikes at the 14 stations; 6 trail counters along the SRT (approx).
const SEAT_MARKS = {"bench": [Vector3(-0.48, 0.53, 0), Vector3(0.48, 0.53, 0)], "picnic_table": [Vector3(0, 0.49, -0.73), Vector3(0, 0.49, 0.73)],
	"park_swing_set": [Vector3(-0.8, 0.53, 0), Vector3(0.8, 0.53, 0)]}
const TRUCK_VENDORS = ["Reedy Tacos", "Falls Dog Stand", "Swamp Rabbit Scoops", "Mill Village Crepes", "Liberty Lemonade"]
var seats := []          # [world position, yaw] for sitting
var food_trucks := []    # [name, Transform3D, counter world position]
var market_tents: Array[Node3D] = []
var bcycle_docks := []   # [station xz, Array[Node3D] docked bikes]
var counters := []       # [name, interact world position]
var leaf_cells := {}

func _prop_node(id: String, xf: Transform3D, label: String) -> Node3D:
	var path := "res://assets/v2/props/%s.glb" % id
	if server or not _has(path):
		return null
	var node := Node3D.new()
	node.name = label
	node.transform = xf
	add_child(node)
	var inst: Node3D = load(path).instantiate()
	node.add_child(inst)
	_dress(label, xf, inst, path)
	var box := AABB()
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		box = box.merge(m.get_aabb()) if box.size != Vector3.ZERO else m.get_aabb()
	var body := StaticBody3D.new()  # one coarse collider
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = box.size
	cs.position = box.get_center()
	body.add_child(cs)
	node.add_child(body)
	return node

func _free_near(p: Vector2, r: float) -> Vector2:
	for i in 40:
		var q := p + Vector2.from_angle(i * 2.39996) * (r * sqrt(i / 40.0))
		if _free_spot(q):
			return q
	return p

func _street_props(w: Dictionary):
	if not _has("res://assets/v2/props/bench.glb"):
		return
	for poly in w.parks:
		var pts := PackedVector2Array(poly.map(_v2))
		var n := mini(4, int(_area(pts) / 5000.0))
		var r := Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			r = r.expand(q)
		var tries := 0
		while n > 0 and tries < 60:
			tries += 1
			var q := r.position + Vector2(rng.randf(), rng.randf()) * r.size
			if Geometry2D.is_point_in_polygon(q, pts) and _free_spot(q):
				_prop("picnic_table", _yaw(q), Vector3(2.25, 0.83, 1.73))
				n -= 1
	for id in SEAT_MARKS:
		for xf: Transform3D in props.get(id, []):
			for m in SEAT_MARKS[id]:
				seats.append([xf * m, xf.basis.get_euler().y + (PI if m.z > 0 else 0.0)])
	var fx: Transform3D = falls if falls != null else Transform3D(Basis(), _at(landmarks_xz.get("falls_park", Vector2.ZERO)))
	var spots := [fx * Vector3(-30, 0, -52), fx * Vector3(30, 0, -52), _at(landmarks_xz.get("unity_park", Vector2.ZERO) + Vector2(25, 25)),
		_at(landmarks_xz.get("main_street", Vector2.ZERO) + Vector2(12, 0))]
	for i in spots.size():
		var q := _free_near(Vector2(spots[i].x, spots[i].z), 25.0)
		var xf := _facing_xf(q, _road_dir(q))
		var node := _prop_node("food_truck", xf, "food_truck_%d" % i)
		if node:
			food_trucks.append([TRUCK_VENDORS[i % TRUCK_VENDORS.size()], xf, xf * Vector3(1.65, 0, 0.55)])
	# Saturday Market: Main St between the Washington St and McBee Ave crossings
	var mainr: Array = _segments(w.roads, func(r): return r.get("name", "") in MAIN and _v2(r.pts[0]).distance_to(landmarks_xz.get("main_street", Vector2.ZERO)) < 1500)
	var ends := []
	for cross_name in ["Washington Street", "McBee Avenue"]:
		var cs := _segments(w.roads, func(r): return r.get("name", "").ends_with(cross_name))
		for a in mainr:
			for b in cs:
				var hit = Geometry2D.segment_intersects_segment(a[0], a[1], b[0], b[1])
				if hit != null and ends.size() < 2 and (ends.is_empty() or ends[0].distance_to(hit) > 50.0):
					ends.append(hit)
					break
			if ends.size() > (0 if cross_name == "Washington Street" else 1):
				break
	if ends.size() == 2:
		var dir: Vector2 = (ends[1] - ends[0]).normalized()
		for i in 8:
			var side := -1.0 if i % 2 == 0 else 1.0
			var q: Vector2 = ends[0].lerp(ends[1], (i + 0.5) / 8.0) + dir.orthogonal() * 2.8 * side
			var node := _prop_node("market_tent", _facing_xf(q, -dir.orthogonal() * side), "market_tent_%d" % i)
			if node:
				node.visible = false
				market_tents.append(node)
	stats.market_span_m = ends[0].distance_to(ends[1]) if ends.size() == 2 else 0.0
	var pj := "res://data/places.json"
	var pl = JSON.parse_string(FileAccess.get_file_as_string(pj)) if FileAccess.file_exists(pj) else {}
	# restaurant patios (real OSM places): a picnic table on the nearest sidewalk within 12 m of each
	var sw_grid := {}
	for line in w.get("sidewalks", []):
		for q in line:
			sw_grid.get_or_add(Vector2i((_v2(q) / 32.0).floor()), []).append(_v2(q))
	for rid in pl.get("restaurants", {}):
		var rp := _v2(pl.restaurants[rid])
		var best := Vector2.INF
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for q: Vector2 in sw_grid.get(Vector2i((rp / 32.0).floor()) + Vector2i(dx, dz), []):
					if q.distance_to(rp) < 12.0 and q.distance_to(rp) < best.distance_to(rp):
						best = q
		if best != Vector2.INF and _free_spot(best + (best - rp).normalized() * 1.5, false):
			_prop("picnic_table", _facing_xf(best + (best - rp).normalized() * 1.5, rp - best), Vector3(2.25, 0.83, 1.73))
			patios += 1
	for i in pl.get("bcycle", []).size():
		var q := _v2(pl.bcycle[i].xz)
		var xf := _facing_xf(q, _road_dir(q))
		var node := _prop_node("bcycle_station", xf, "bcycle_%d" % i)
		if node == null:
			continue
		var bikes: Array[Node3D] = []
		for d in 5:
			var dm: Vector3 = anchors.get("bcycle_%d" % i, {}).get("dock_%d" % d, Vector3.INF)
			if dm == Vector3.INF or not _has("res://assets/v2/props/bcycle_bike.glb"):
				continue
			var bike: Node3D = load("res://assets/v2/props/bcycle_bike.glb").instantiate()
			for bm: MeshInstance3D in bike.find_children("*", "MeshInstance3D", true, false):
				bm.visibility_range_end = RANGE.props
			bike.transform = Transform3D(xf.basis, dm) * Transform3D(Basis(), Vector3(0, 0, 0.72))  # dock_mount (0, 0.34, -0.72) onto the dock
			add_child(bike)
			bikes.append(bike)
		bcycle_docks.append([q, bikes])
	for i in counter_sites.size():  # real SRA counter sites (data/geo/trail_counters.geojson), facing their heading
		var cs2: Dictionary = counter_sites[i]
		var q := _v2(cs2.xz)
		var h := deg_to_rad(float(cs2.heading))
		var xf := _facing_xf(q, Vector2(sin(h), -cos(h)))
		if _prop_node("trail_counter", xf, "trail_counter_%d" % i):
			counters.append([cs2.name, xf * Vector3(0, 0, -0.7), cs2.get("daily_avg"), cs2.get("install_date", "")])
	if counters:
		return
	# no site file: 6 evenly along the longest SRT chain (approximate)
	var longest: Array = []
	for line in w.trail:
		if line.size() > longest.size():
			longest = line
	var total := 0.0
	for i in longest.size() - 1:
		total += _v2(longest[i]).distance_to(_v2(longest[i + 1]))
	var k := [0]  # lambdas capture by value: count in an array
	_along([longest], total / 7.0, func(p, nrm):
		if k[0] < 6:
			var xf := _facing_xf(p + nrm * 3.2, -nrm)
			if _prop_node("trail_counter", xf, "trail_counter_%d" % k[0]):
				counters.append(["SRT counter %d" % (k[0] + 1), xf * Vector3(0, 0, -0.7), null, ""])
			k[0] += 1)

# Park furniture by class (Codex park kit, names final): every park gets a city or county park sign at its
# entrance (the boundary point nearest a named road) with its name cell; pocket parks a bench or two and a
# little free library or a garden bed with flower edging; neighborhood parks add a swing set and a picnic
# shelter; community and regional parks add a gazebo, shelters and drinking fountains, plus a fenced dog
# run where the amenities list one. Label3D posts stand in if the sign glb is missing.
var pocket_signs := 0
var patios := 0
var park_signs := 0
var park_counts := {}
func _in_park(pk: Dictionary, q: Vector2) -> bool:
	for ring in pk.rings:
		if Geometry2D.is_point_in_polygon(q, PackedVector2Array(ring.map(_v2))):
			return true
	return false

func _park_spot(pk: Dictionary, near: Vector2, r: float) -> Vector2:
	for i in 40:
		var q := near + Vector2.from_angle(i * 2.39996) * (r * sqrt(i / 40.0))
		if _in_park(pk, q) and _free_spot(q):
			return q
	return Vector2.INF

func _park_put(kind: String, id: String, xf: Transform3D, box := Vector3.ZERO):
	park_counts[kind] = park_counts.get(kind, 0) + 1
	_prop(id, xf, box)

func _pocket_parks():
	for pk in parks_zones:
		var c := _v2(pk.c)
		var cls: String = pk["class"]
		if not server:  # entrance sign
			var e := _v2(pk.get("entry", pk.c))
			var dir := _v2(pk.get("entry_dir", [0, -1])).normalized()
			var q := e - dir * 2.0
			var module := "park_sign" if pk.get("owner", "city") == "city" else "park_sign_county"
			var sign := _placeholder(module, _facing_xf(q, dir if dir != Vector2.ZERO else _road_dir(q)), Vector3(0.12, 1.6, 0.12), Color("#5A4632"), pk.display, pk.name)
			park_signs += 1
			pocket_signs += int(cls == "pocket")
			park_counts[module] = park_counts.get(module, 0) + 1
		var put := func(kind: String, id: String, near: Vector2, r: float, box: Vector3):
			var q := _park_spot(pk, near, r)
			if q != Vector2.INF:
				_park_put(kind, id, _facing_xf(q, c - q if c.distance_to(q) > 0.5 else _road_dir(q)), box)
			return q
		for k in (2 if cls == "pocket" else 3):
			put.call("bench", "bench", c + Vector2.from_angle(k * 2.1 + 0.5) * 6.0, 5.0, Vector3(1.95, 1.13, 0.8))
		if cls == "pocket":
			if rng.randf() < 0.5:
				put.call("little_free_library", "little_free_library", c + Vector2(3, -3), 4.0, Vector3(0.6, 1.8, 0.5))
			else:
				var g = put.call("garden_bed", "garden_bed", c + Vector2(-3, 3), 4.0, Vector3(1.0, 0.45, 3.0))
				if g != Vector2.INF:
					for k in 2:
						_park_put("flower_bed_edging", "flower_bed_edging", Transform3D(Basis(Vector3.UP, k * PI), _at(g)))
			for k in 14:
				_ground(FLOWERS[k % 2], c + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2, 9))
		else:
			put.call("park_swing_set", "park_swing_set", c + Vector2(10, 4), 12.0, Vector3(3.2, 2.4, 1.6))
			var sh := _park_spot(pk, c + Vector2(-12, -6), 16.0)
			if sh != Vector2.INF and not server:
				_placeholder("picnic_shelter", _facing_xf(sh, c - sh), Vector3(6, 3, 10), Color.WHITE, "")
				park_counts.picnic_shelter = park_counts.get("picnic_shelter", 0) + 1
		if cls in ["community", "regional"]:
			var gz := _park_spot(pk, c + Vector2(18, -10), 20.0)
			if gz != Vector2.INF and not server:
				_placeholder("gazebo", _facing_xf(gz, c - gz), Vector3(4, 3, 4), Color.WHITE, "")
				park_counts.gazebo = park_counts.get("gazebo", 0) + 1
			var sh2 := _park_spot(pk, c + Vector2(-20, 14), 20.0)
			if sh2 != Vector2.INF and not server:
				_placeholder("picnic_shelter", _facing_xf(sh2, c - sh2), Vector3(6, 3, 10), Color.WHITE, "")
				park_counts.picnic_shelter = park_counts.get("picnic_shelter", 0) + 1
			for k in 2:
				put.call("drinking_fountain", "drinking_fountain", c + Vector2.from_angle(k * PI) * 9.0, 6.0, Vector3(0.6, 1.1, 0.6))
			if pk.get("dog_park", false):  # 12 x 12 m fenced run, 2 m modules, a gap on the first side
				var dc := _park_spot(pk, c + Vector2(30, 20), 30.0)
				if dc != Vector2.INF:
					for side in 4:
						var ang := side * PI / 2
						for m in 6:
							if side == 0 and m == 2:
								continue  # the gate
							var local := Vector2(-5 + m * 2, -6).rotated(ang)
							_park_put("dog_park_fence", "dog_park_fence", Transform3D(Basis(Vector3.UP, -ang), _at(dc + local)), Vector3(2.0, 1.2, 0.1))
	stats.park_furniture = park_counts

func set_market(open: bool):
	for t in market_tents:
		t.visible = open
		for b in t.find_children("*", "StaticBody3D", true, false):
			b.collision_layer = 1 if open else 0

# One MultiMeshInstance3D per (asset, cell), parented to its tile, with the category's visibility range.
# vis: optional [range begin, range end, fade margin] (fade = self: the far edge dissolves over the margin)
# customs: per-instance Color for INSTANCE_CUSTOM (v2 storefront sign / awning UV offsets), parallel to ts.
# pick: use that mesh node of the glb (sign, awning) instead of the largest visual mesh.
func _multimesh(n: String, path: String, ts: Array, cat: String, vis := [], card: Mesh = null, card_mat: Material = null, customs := [], pick := ""):
	if server or ts.is_empty():
		return
	var si := _specs.size()
	_specs.append([n, path, cat, vis, card, card_mat, customs, pick, ts])
	var groups := {}  # cell -> indices into ts
	for i in ts.size():
		var t: Transform3D = ts[i]
		groups.get_or_add(_tkey(Vector2(t.origin.x, t.origin.z), CELLS[cat]), PackedInt32Array()).append(i)
	for k: Vector2i in groups:
		var tk := _tkey((Vector2(k) + Vector2.ONE * 0.5) * CELLS[cat])
		if not _mms.has(tk):
			_mms[tk] = []
			_defer(tk, _mms_emit.bind(tk))
		_mms[tk].append_array([si, k, groups[k]])

func _mms_emit(tk: Vector2i):  # the tile's MultiMesh cells: [spec, cell, instance indices, ...]
	var e: Array = _mms[tk]
	for i in range(0, e.size(), 3):
		_mm_build(_specs[e[i]], e[i + 1], e[i + 2])

# The glb's visual mesh (most faces, never `trunk`; or the `pick` node; or the card), its transform and, for v2
# foliage, the wind material. Cached: MultiMeshes of every tile share one mesh + material per asset.
func _mm_key(path: String, pick: String, card: Mesh) -> String:
	return "%s|%s|%d" % [path, pick, card.get_instance_id() if card else 0]

func _mm_source(path: String, pick: String, card: Mesh) -> Array:
	var key := _mm_key(path, pick, card)
	if _mm_src.has(key):
		return _mm_src[key]
	var src: Node3D = load(path).instantiate()
	var mi: MeshInstance3D = src.find_child(pick, true, false) if pick else null
	for m: MeshInstance3D in ([] if pick else src.find_children("*", "MeshInstance3D", true, false)):
		if not m.name.begins_with("trunk") and (mi == null or _nfaces(m.mesh) > _nfaces(mi.mesh)):
			mi = m
	var e := [card, Transform3D(), null] if card else [mi.mesh, mi.transform, _wind_mat(mi, path) if path.begins_with("res://assets/v2/foliage/") else null]
	src.free()
	_mob_mat(e[2])
	for i in e[0].get_surface_count():
		_mob_mat(e[0].surface_get_material(i))
	_mm_src[key] = e
	return e

# Triangle-vertex count = Mesh.get_faces().size(), without get_faces()' cached TriangleMesh + BVH on every mesh.
static func _nfaces(mesh: Mesh) -> int:
	if not mesh is ArrayMesh:
		return mesh.get_faces().size()  # primitive meshes: tiny
	var n := 0
	for i in mesh.get_surface_count():
		if mesh is ArrayMesh and mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var ix: int = mesh.surface_get_array_index_len(i)
		n += ix if ix > 0 else int(mesh.surface_get_array_len(i))
	return n

func _mm_build(spec: Array, k: Vector2i, idx: PackedInt32Array):
	var n: String = spec[0]
	var path: String = spec[1]
	var cat: String = spec[2]
	var vis: Array = spec[3]
	var card: Mesh = spec[4]
	var card_mat: Material = spec[5]
	var customs: Array = spec[6]
	var ts: Array = spec[8]
	var sm := _mm_source(path, spec[7], card)
	var mmi := MultiMeshInstance3D.new()
	var key := _mm_key(path, spec[7], card)
	mmi.set_meta("src", key)
	_mm_use[key] = _mm_use.get(key, 0) + 1
	mmi.name = "%s_%d_%d" % [n, k.x, k.y]
	mmi.multimesh = MultiMesh.new()
	mmi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	mmi.multimesh.use_custom_data = not customs.is_empty()
	mmi.multimesh.mesh = sm[0]
	if sm[2]:
		mmi.material_override = sm[2]
	elif card_mat:
		mmi.material_override = card_mat
	mmi.multimesh.instance_count = idx.size()
	var c := Vector3.ZERO
	for i in idx.size():
		var t: Transform3D = ts[idx[i]]
		mmi.multimesh.set_instance_transform(i, t * sm[1])
		if customs:
			mmi.multimesh.set_instance_custom_data(i, customs[idx[i]])
		c += t.origin
	var lo := 0.6 if density < 1.0 and cat in ["buildings", "houses", "mills", "props"] else 1.0  # Low / mobile: shorter
	mmi.visibility_range_end = RANGE[cat] * lo
	if vis:
		mmi.visibility_range_begin = vis[0] * lo
		mmi.visibility_range_end = vis[1] * lo
		mmi.visibility_range_end_margin = vis[2]
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if vis[2] > 0 else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mmi.set_meta("path", path)  # checks: LOD triangle counts per mesh
	mmi.set_meta("center", c / idx.size())  # for checks: headless MultiMesh AABBs/transforms read back empty
	if n.begins_with("nature_") and n.ends_with("_card"):
		mmi.set_meta("card", true)
	for rule in _em_rules:
		_emissive_on(mmi, rule[0], rule[1])
	_tile(_tkey((Vector2(k) + Vector2.ONE * 0.5) * CELLS[cat])).add_child(mmi)

# Codex v2 foliage: the wind shader reads COLOR.r as sway weight and takes color from the glb's maps,
# so the importer's vertex_color_use_as_albedo (set because COLOR_0 exists) can't tint trunks black.
func _wind_mat(mi: MeshInstance3D, path: String) -> ShaderMaterial:
	if foliage_mats.has(path):
		return foliage_mats[path]
	var src := mi.get_active_material(0) as BaseMaterial3D
	var m := ShaderMaterial.new()
	foliage_mats[path] = m
	var dsh := "res://interact/foliage_wind_disturb.gdshader"  # interact/: wind + player disturbance field
	m.shader = load(dsh if ResourceLoader.exists(dsh) else "res://world/foliage_wind.gdshader")
	if m.shader.resource_path == dsh:
		m.set_shader_parameter("flatten", 1.0 if ["grass_cluster", "fern_cluster", "wildflowers", "river_cane"].any(func(g): return path.get_file().begins_with(g)) else 0.0)
	if src:
		m.set_shader_parameter("albedo_tex", src.albedo_texture)
		m.set_shader_parameter("normal_tex", src.normal_texture)
		m.set_shader_parameter("orm_tex", src.roughness_texture)  # Codex: ORM png in the roughness slot
	return m

func _lamp_setup():
	var heads := PackedVector3Array()
	for xf: Transform3D in props.get("lamp_post", []):
		var h := xf * Vector3(0, LAMP_HEAD, 0)
		heads.append(h)
		_pool_mark(h)
	for xf: Transform3D in props.get("lamp_post_main_st", []):  # lantern: omni at its `light` marker
		_pool_mark(xf * LAMPS.lamp_post_main_st[0])
	for xf: Transform3D in props.get("lamp_post_cobra", []):  # cobra: downward spot at its `light` marker
		var h: Vector3 = xf * LAMPS.lamp_post_cobra[0]
		var k := Vector2i(floori(h.x / 64.0), floori(h.z / 64.0))
		if not cobra_grid.has(k):
			cobra_grid[k] = PackedVector3Array()
		cobra_grid[k].append(h)
	if server:
		return
	var cp: Array = POOL.Low if density < 1.0 else POOL.High
	for i in cp[0]:
		var sl := SpotLight3D.new()
		sl.name = "cobra_light_%d" % i
		sl.light_color = Color(1.0, 0.86, 0.7)
		sl.spot_range = 14.0
		sl.spot_angle = 55.0
		sl.rotation = Vector3(-PI / 2, 0, 0)  # straight down
		sl.shadow_enabled = false
		sl.visible = false
		add_child(sl)
		cobra_pool.append(sl)
	if heads.is_empty() and not props.has("lamp_post_main_st") and not props.has("lamp_post_cobra"):
		return
	_head_mat = StandardMaterial3D.new()
	_head_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_head_mat.albedo_color = LAMP_COLOR
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	sphere.radial_segments = 8
	sphere.rings = 4
	sphere.material = _head_mat
	var groups := {}
	for h in heads:
		groups.get_or_add(_tkey(Vector2(h.x, h.z), 128.0), []).append(h)
	for k: Vector2i in groups:
		_defer(_tkey((Vector2(k) + Vector2.ONE * 0.5) * 128.0), _lamp_heads.bind(k, groups[k], sphere))
	var pool: Array = POOL.Low if density < 1.0 else POOL.High
	for i in pool[0]:
		var l := OmniLight3D.new()
		l.name = "lamp_light_%d" % i
		l.light_color = LAMP_COLOR
		l.omni_range = 16.0
		l.omni_attenuation = 1.4
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		lamp_pool.append(l)
	for h in house_porch:
		var pk := Vector2i(floori(h.x / 64.0), floori(h.z / 64.0))
		if not porch_grid.has(pk):
			porch_grid[pk] = PackedVector3Array()
		porch_grid[pk].append(h)
	for i in (PORCH_POOL.Low if density < 1.0 else PORCH_POOL.High)[0]:
		var l := OmniLight3D.new()  # dim warm porch lights
		l.name = "porch_light_%d" % i
		l.light_color = Color(1.0, 0.68, 0.4)
		l.omni_range = 5.0
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		porch_pool.append(l)
	_win_mat = ShaderMaterial.new()
	_win_mat.shader = load("res://world/windows.gdshader")

func _lamp_heads(k: Vector2i, hs: Array, sphere: Mesh):
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "lamp_heads_%d_%d" % [k.x, k.y]
	mmi.multimesh = MultiMesh.new()
	mmi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	mmi.multimesh.mesh = sphere
	mmi.multimesh.instance_count = hs.size()
	for i in hs.size():
		mmi.multimesh.set_instance_transform(i, Transform3D(Basis(), hs[i]))
	mmi.visibility_range_end = 600.0
	mmi.visible = false
	mmi.add_to_group("night_only")
	mmi.set_meta("center", hs[0])
	_tile(_tkey((Vector2(k) + Vector2.ONE * 0.5) * 128.0)).add_child(mmi)

# Called every frame by main with env.night (0 day .. 1 night) and the camera position.
func apply_night(nt: float, cam: Vector3):
	if server:
		return
	var on := nt > 0.0
	var floods := on and sirrine_event()
	for l in hero_lights.get("sirrine_stadium", []):
		l.visible = floods
	if on != night_on:
		night_on = on
		for n in get_tree().get_nodes_in_group("night_only"):
			n.visible = on
		for g in find_children("*", "GeometryInstance3D", true, false):  # windows: only while dark
			if _win_ok(g):
				g.material_overlay = _win_mat if on else null
	if _head_mat:
		_head_mat.albedo_color = LAMP_COLOR * (1.0 + 3.0 * nt)
	for m: BaseMaterial3D in _emissive:  # imported strength (glTF KHR_materials_emissive_strength) x night
		m.emission_energy_multiplier = float(m.get_meta("base_e", 2.0)) * nt
	_lamp_t -= get_process_delta_time()
	if _lamp_t > 0.0 and on == (lit_lamps > 0):
		return
	_lamp_t = 0.25
	var pool: Array = POOL.Low if density < 1.0 else POOL.High
	var near: Array = []
	if on:
		var c := Vector2i(floori(cam.x / 64.0), floori(cam.z / 64.0))
		var r := ceili(pool[1] / 64.0)
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				for h in lamp_grid.get(c + Vector2i(dx, dz), PackedVector3Array()):
					if h.distance_to(cam) < pool[1]:
						near.append(h)
		near.sort_custom(func(a, b): return a.distance_squared_to(cam) < b.distance_squared_to(cam))
	lit_lamps = _retarget(near, lamp_pool, 1.4 * nt)
	lit_cobras = _retarget(_near(cobra_grid, cam, pool[1]) if on else [], cobra_pool, 2.0 * nt)
	var pp: Array = PORCH_POOL.Low if density < 1.0 else PORCH_POOL.High
	lit_porches = _retarget(_near(porch_grid, cam, pp[1]) if on else [], porch_pool, 0.5 * nt)

func _win_ok(g: Node) -> bool:
	return (g.name.begins_with("buildings_") or g.name.begins_with("storefront_") or g.name.begins_with("house") or g.name.begins_with("mill_")) and not g.has_meta("emissive")

func _near(grid: Dictionary, cam: Vector3, radius: float) -> Array:
	var out := []
	var c := Vector2i(floori(cam.x / 64.0), floori(cam.z / 64.0))
	var r := ceili(radius / 64.0)
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			for h in grid.get(c + Vector2i(dx, dz), PackedVector3Array()):
				if h.distance_to(cam) < radius:
					out.append(h)
	out.sort_custom(func(a, b): return a.distance_squared_to(cam) < b.distance_squared_to(cam))
	return out

func _retarget(near: Array, pool: Array[Light3D], energy: float) -> int:
	var n := mini(near.size(), pool.size())
	for i in pool.size():
		pool[i].visible = i < n
		if i < n:
			pool[i].global_position = near[i] + Vector3.DOWN * 0.3
			pool[i].light_energy = energy
	return n

# Seasons: foliage tint uniforms (wind shader + impostors), groundcover, terrain grass, water, trail mulch.
# Codex seasonal glbs (<species>_<age>_<season>.glb) replace the mesh of every matching MultiMesh when present.
func apply_season(s: String):
	season = s
	_seasonal_load()
	# 1) mesh tiers: a nature MultiMesh whose glb has a seasonal twin in seasonal_catalog.json swaps mesh +
	#    material (instance transforms untouched, nothing pops); otherwise it returns to its base mesh.
	for mmi in find_children("nature_*", "MultiMeshInstance3D", true, false):
		_season_mmi(mmi, s)
	# 2) tint uniforms, 3) impostor atlases (per material; tiles streamed in later get the same in _build_tile)
	for key in foliage_mats:
		_season_key(key, s)
	for n in get_tree().get_nodes_in_group("fall_only"):  # leaf litter
		n.visible = s == "fall"
	if _water:
		_water.set_shader_parameter("deep", SEASON_WATER[s])
	if _surfs.has("shoulder"):
		_surfs.shoulder.set_shader_parameter("tint", SEASON_MULCH[s])  # fall: leaf colour on the trail shoulders
	if terrain.t3d and terrain.t3d.assets:
		_season_grass = SEASON_GRASS[s]
		_terrain_snow(maxf(_snow_last, 0.0))  # grass texture tint (+ weather snow dusting)

func _season_mmi(mmi: MultiMeshInstance3D, s: String):
	var p: String = mmi.get_meta("path", "")
	if p == "" or mmi.has_meta("card"):
		return
	if not mmi.has_meta("base_mesh"):
		mmi.set_meta("base_mesh", mmi.multimesh.mesh)
		mmi.set_meta("base_mat", mmi.material_override)
	var base := p.get_file().get_basename()
	var name: String = (base.trim_suffix("_lod1") + "_" + s + "_lod1") if base.ends_with("_lod1") else base + "_" + s
	var sv := "res://assets/v2/foliage/%s.glb" % name
	if seasonal.has(name) and _has(sv):
		var sm := _mm_source(sv, "", null)
		mmi.multimesh.mesh = sm[0]
		mmi.material_override = sm[2]
		seasonal_swaps += 1
	else:
		mmi.multimesh.mesh = mmi.get_meta("base_mesh")
		mmi.material_override = mmi.get_meta("base_mat")

# Tint uniforms: neutral on seasonal materials, the SEASON_TINT fallback on base ones; impostor atlases + framing
# from the seasonal sidecar (winter frames differ), else the base set.
func _season_key(key: String, s: String):
	_seasoned[key] = s
	var table: Dictionary = SEASON_TINT[s]
	var id: String = key.trim_prefix("impostor:").get_file().get_basename().trim_suffix("_lod1")
	var seasonal_file := false
	for ss in ["spring", "summer", "fall", "winter"]:
		if id.ends_with("_" + ss):
			seasonal_file = true
	var sp := id
	for a in ["_young", "_medium", "_mature"]:
		sp = sp.trim_suffix(a)
	var tree := sp != id
	var v: Array = table.get(sp, table.get("_deciduous", []) if tree and sp in DECIDUOUS else table.get("_all" if tree else "_ground", table.get("_all", [])))
	if v.is_empty() or seasonal_file or (key.begins_with("impostor:") and foliage_mats[key].get_meta("seasonal", false)):
		v = [Color.WHITE, 0.0, 0.0, 0.0]
	var m: ShaderMaterial = foliage_mats[key]
	m.set_shader_parameter("season_tint", v[0])
	m.set_shader_parameter("tint_mix", v[1])
	m.set_shader_parameter("desat", v[2])
	m.set_shader_parameter("thin", v[3])
	if key.begins_with("impostor:"):
		var iid: String = key.trim_prefix("impostor:")
		var js := "res://assets/v2/foliage/%s_%s_impostor.json" % [iid, s]
		var seas := FileAccess.file_exists(js) and _has(js.get_basename() + ".png")
		if not seas:
			js = "res://assets/v2/foliage/%s_impostor.json" % iid
		_bind_impostor(m, js)
		_mob_mat(m)
		m.set_meta("seasonal", seas)
		if seas:  # tints may have been set before the seasonal flag was known
			m.set_shader_parameter("tint_mix", 0.0)
			m.set_shader_parameter("desat", 0.0)

# Fall leaf litter (Codex roads/leaf_litter_atlas.json): 2 m alpha-scissor quads, one MultiMesh per atlas
# cell; on both trail shoulders every 5 m (mixed) and under half the deciduous trees (the tree's species,
# dense under mature ones), 1 cm over the ground layer; group fall_only (apply_season shows them in fall).
const LITTER_CELL = {"red_maple": "maple", "willow_oak": "willow", "crepe_myrtle": "myrtle", "dogwood": "mixed"}
func _leaf_litter(w: Dictionary):
	var js := "res://assets/v2/roads/leaf_litter_atlas.json"
	if server or not FileAccess.file_exists(js):
		return
	var atlas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(js))
	var cell_of := {}
	for c in atlas.cells:
		cell_of["%s_%s" % [c.species, c.density]] = c
	var place := {}  # cell index -> Array[Transform3D]
	var put := func(p: Vector2, key: String, up: float):
		var c: Dictionary = cell_of.get(key, cell_of.values()[0])
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), _at(p, up))
		place.get_or_add(int(c.index), []).append(xf)
	_along(w.trail, 5.0, func(p, n):
		for side in [-1, 1]:
			put.call(p + n * 2.5 * side, "mixed_dense" if rng.randf() < 0.5 else "mixed_sparse", Y.shoulder + 0.01))
	for i in tree_spots.size():
		var id: String = tree_species[i]
		var sp := id.get_slice("_mature", 0).get_slice("_medium", 0).get_slice("_young", 0)
		if LITTER_CELL.has(sp) and rng.randf() < 0.5:
			put.call(tree_spots[i] + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * 2.0, "%s_%s" % [LITTER_CELL[sp], "dense" if id.ends_with("mature") else "sparse"], Y.parks + 0.02)
	var tex := {"albedo": load("res://assets/v2/roads/leaf_litter_albedo.png"), "normal": load("res://assets/v2/roads/leaf_litter_normal.png"), "orm": load("res://assets/v2/roads/leaf_litter_orm.png")}
	var quad := PlaneMesh.new()
	quad.size = Vector2(2, 2)
	for idx in place:
		var c: Dictionary = atlas.cells[idx]
		var m := ORMMaterial3D.new()
		m.albedo_texture = tex.albedo
		m.normal_enabled = true
		m.normal_texture = tex.normal
		m.orm_texture = tex.orm
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = float(atlas.get("alpha_cutoff", 0.5))
		m.uv1_scale = Vector3(c.uv_size[0], c.uv_size[1], 1)
		m.uv1_offset = Vector3(c.uv_top_left[0], c.uv_top_left[1], 0)
		var groups := {}
		for xf: Transform3D in place[idx]:
			groups.get_or_add(_tkey(Vector2(xf.origin.x, xf.origin.z), 128.0), []).append(xf)
		for k: Vector2i in groups:
			_defer(_tkey((Vector2(k) + Vector2.ONE * 0.5) * 128.0), _litter.bind(idx, k, groups[k], quad, m))
		leaf_cells[c.species + "_" + c.density] = place[idx].size()

func _litter(idx: int, k: Vector2i, xfs: Array, quad: Mesh, m: Material):
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "leaf_litter_%d_%d_%d" % [idx, k.x, k.y]
	mmi.multimesh = MultiMesh.new()
	mmi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	mmi.multimesh.mesh = quad
	mmi.multimesh.instance_count = xfs.size()
	for j in xfs.size():
		mmi.multimesh.set_instance_transform(j, xfs[j])
	mmi.material_override = m
	mmi.visibility_range_end = 150.0
	mmi.visible = false
	mmi.add_to_group("fall_only")
	mmi.set_meta("center", xfs[0].origin)
	_tile(_tkey((Vector2(k) + Vector2.ONE * 0.5) * 128.0)).add_child(mmi)

# Codex seasonal_catalog.json: name -> entry (the lookup key; no name probing)
var seasonal := {}
var seasonal_swaps := 0
func _seasonal_load():
	if seasonal.is_empty() and FileAccess.file_exists("res://assets/v2/foliage/seasonal_catalog.json"):
		for md in JSON.parse_string(FileAccess.get_file_as_string("res://assets/v2/foliage/seasonal_catalog.json")).modules:
			seasonal[md.name] = md

func _bind_impostor(m: ShaderMaterial, js: String):
	if not FileAccess.file_exists(js):
		return
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(js))
	var png := js.get_basename() + ".png"
	m.set_shader_parameter("albedo_tex", load(png))
	m.set_shader_parameter("normal_tex", load(js.get_basename() + "_normal.png"))
	m.set_shader_parameter("frame_w", meta.frame_width_m)
	m.set_shader_parameter("frame_h", meta.frame_height_m)
	m.set_shader_parameter("center_h", meta.center_height_m)
	m.set_meta("atlas", png)

var _mats := {}
func _mat(c: Color, vcol := false) -> StandardMaterial3D:
	if _mats.has([c, vcol]):
		return _mats[[c, vcol]]
	var mat := StandardMaterial3D.new()
	_mats[[c, vcol]] = mat
	mat.albedo_color = c
	mat.vertex_color_use_as_albedo = vcol
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # ponytail: hides winding mistakes; fix winding if overdraw matters
	return mat

# Ribbons follow the terrain: each segment is cut into <= DRAPE m pieces and every edge vertex sits `up` m above the
# terrain under it (roads 0.15 m), so they tilt with the slope both ways. Joins (docs/CHECKPOINT-roads.md): lines are
# cleaned of repeated points; a bend is mitred when the mitre stays inside both segments (`_join`), otherwise the two
# segments end square and a round fan fills the outside of the bend; line ends get a round cap, so ribbons of
# different lines meeting at a vertex leave no notch. Fans and caps sit 4 mm under the ribbon (no z-fight) and carry
# marking code 0 (plain surface). Every triangle faces up (`_tri`): the stylised materials cull back faces.
# UV: U = metres along the line (continuous across segments), V = 0..1 across (0 = right of the line's direction);
# UV2 = (marking code, ribbon width m): road.gdshader / trail.gdshader.
# width, shift and code may be one value for every line or an Array with one per line; shifted ribbons (sidewalks
# along Main St, shoulders, river banks) are built on the mitred offset polyline.
func _ribbons(kind: String, lines: Array, width, up: float, c: Color, skip_falls := false, shift = 0.0, code = 1.0):
	var pi := _passes.size()
	var pl := []
	var ws := PackedFloat32Array()
	var cs := PackedFloat32Array()
	for li in lines.size():
		var pts := _clean(lines[li])
		var s: float = shift[li] if shift is Array else float(shift)
		if s != 0.0 and pts.size() >= 2:
			pts = _offset(pts, s)
		pl.append(pts)
		ws.append(width[li] if width is Array else float(width))
		cs.append(code[li] if code is Array else float(code))
	_passes.append([kind, pl, ws, up, c, cs])
	var per := {}  # tile -> [line, segment, line, segment, ...] of the segments whose midpoint is in it
	for li in pl.size():
		var line: PackedVector2Array = pl[li]
		for i in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			if skip_falls and _in_falls((a + b) / 2):
				continue
			var k := _tkey((a + b) / 2)
			if not per.has(k):
				per[k] = []
				_defer(k, _ribbon_emit.bind(pi, per[k]))
			per[k].append(li)
			per[k].append(i)

# A polyline without repeated points (closer than 5 cm), as a PackedVector2Array.
func _clean(l) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in l:
		var v: Vector2 = q if q is Vector2 else Vector2(q[0], q[1])
		if out.is_empty() or out[-1].distance_to(v) >= 0.05:
			out.append(v)
	return out

# The polyline moved sideways by s m (+ = left of its direction), mitred at the vertices (mitre length capped at 3x).
func _offset(pts: PackedVector2Array, s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var n0 := (pts[i] - pts[i - 1]).normalized().orthogonal() if i > 0 else (pts[1] - pts[0]).normalized().orthogonal()
		var n1 := (pts[i + 1] - pts[i]).normalized().orthogonal() if i < n - 1 else n0
		var m := (n0 + n1).normalized() if (n0 + n1).length() > 0.01 else n0
		out.append(pts[i] + m * s / maxf(m.dot(n0), 0.33))  # orthogonal() is the left of the direction (x east, z south)
	return out

# The ribbon's edge points at vertex i: [right_in, left_in, right_out, left_out, fan] ("in" ends segment i-1, "out"
# starts segment i). right = the V = 0 side. A mitre when both segments can take it (the inside corner moves at most
# 45% of the shorter segment and the bend is under ~100 deg); else square ends and fan = true.
func _join(line: PackedVector2Array, i: int, hw: float) -> Array:
	var n := line.size()
	var p := line[i]
	if i == 0 or i == n - 1:
		var d := (line[1] - line[0]).normalized() if i == 0 else (line[n - 1] - line[n - 2]).normalized()
		var r := p - d.orthogonal() * hw  # orthogonal() is the left
		var l := p + d.orthogonal() * hw
		return [r, l, r, l, true]
	var d0 := (p - line[i - 1]).normalized()
	var d1 := (line[i + 1] - p).normalized()
	var r0 := -d0.orthogonal()  # right normals
	var r1 := -d1.orthogonal()
	var cosb := d0.dot(d1)
	var half := sqrt(maxf(0.0, (1.0 - cosb) / (1.0 + maxf(cosb, -0.999))))  # tan(bend / 2)
	var room := 0.45 * minf(p.distance_to(line[i - 1]), p.distance_to(line[i + 1]))
	if cosb > -0.15 and hw * half <= room:
		var m := (r0 + r1).normalized() if (r0 + r1).length() > 0.001 else r0
		var ml := hw / maxf(m.dot(r0), 0.2)
		return [p + m * ml, p - m * ml, p + m * ml, p - m * ml, false]
	return [p + r0 * hw, p - r0 * hw, p + r1 * hw, p - r1 * hw, true]

# One ribbon vertex: UV (metres along, 0..1 across), UV2 (marking code, width).
func _rv(st: SurfaceTool, q: Vector2, u: float, v: float, code: float, wd: float, up: float, under: bool):
	st.set_uv(Vector2(u, v))
	st.set_uv2(Vector2(code, wd))
	st.add_vertex(_at(q, up, under))

# A triangle turned to face up (+Y: cross of its xz edges > 0 in Godot's winding); degenerate ones are dropped.
func _tri(st: SurfaceTool, a: Array, b: Array, c: Array, up: float, under: bool) -> bool:
	var cr: float = (b[0] - a[0]).cross(c[0] - a[0])
	if absf(cr) < 1e-5:
		return false
	for v in ([a, b, c] if cr > 0.0 else [a, c, b]):
		_rv(st, v[0], v[1], v[2], v[3], v[4], up, under)
	return true

# Kinds whose pieces on a carriageway are left out (sidewalks crossing a street, the trail shoulders at a road);
# kinds that end square (no round cap at the line ends).
const CUT = ["sidewalk", "shoulder", "main_walk"]
const NOCAP = ["crosswalk", "crosswalk_brick", "runway"]

# One tile's pieces of a ribbon pass; u (metres along) summed from the start of each line as before.
func _ribbon_emit(pi: int, recs: Array):
	var kind: String = _passes[pi][0]
	var lines: Array = _passes[pi][1]
	var ws: PackedFloat32Array = _passes[pi][2]
	var up: float = _passes[pi][3]
	var c: Color = _passes[pi][4]
	var cs: PackedFloat32Array = _passes[pi][5]
	var under := kind in ["trail", "shoulder"]  # through the Springer St tunnel, not over its embankment
	var clip := under and not trail_bridges.is_empty()  # the truss deck carries the trail there
	var cut := kind in CUT
	var caps := kind not in NOCAP
	var j := 0
	while j < recs.size():
		var li: int = recs[j]
		var line: PackedVector2Array = lines[li]
		var wd: float = ws[li]
		var hw := wd * 0.5
		var code: float = cs[li]
		var u := 0.0
		var seg := 0
		while j < recs.size() and recs[j] == li:
			var i: int = recs[j + 1]
			while seg < i:
				u += line[seg].distance_to(line[seg + 1])
				seg += 1
			var a := line[i]
			var b := line[i + 1]
			var L := a.distance_to(b)
			var st := _st(kind, (a + b) / 2, c)
			var ja := _join(line, i, hw)
			var jb := _join(line, i + 1, hw)
			# wide streets and the trail (its switchbacks on steep ground, the Paperclip): 4 m pieces, one terrain pixel
			var n := ceili(L / (4.0 if wd > 7.0 or under else DRAPE))
			var pieces := []  # [t0, t1]
			for k in n:
				var t0 := float(k) / n
				var t1 := float(k + 1) / n
				if cut and _cut(kind, a.lerp(b, (t0 + t1) / 2), hw + L / n * 0.5):
					var m := ceili(L / n / 1.5)  # near a carriageway: 1.5 m pieces, each tested
					for q in m:
						var s0 := lerpf(t0, t1, float(q) / m)
						var s1 := lerpf(t0, t1, float(q + 1) / m)
						if not _cut(kind, a.lerp(b, (s0 + s1) / 2), 0.0):
							pieces.append([s0, s1])
				else:
					pieces.append([t0, t1])
			var nx := maxi(1, ceili(wd / 6.0))  # wide ribbons: a vertex row every <= 6 m across, so they follow the terrain's crown
			for pc in pieces:
				var mid := a.lerp(b, (pc[0] + pc[1]) / 2)
				if clip and _on_bridge(mid) >= 0 or under and in_tunnel(mid):
					continue  # the tunnel's own floor is the trail inside it
				var u0: float = u + L * pc[0]
				var u1: float = u + L * pc[1]
				var e0: Vector2 = ja[2].lerp(jb[0], pc[0])  # right edge (V 0) and left edge (V 1) at both ends of the piece
				var e1: Vector2 = ja[2].lerp(jb[0], pc[1])
				var f0: Vector2 = ja[3].lerp(jb[1], pc[0])
				var f1: Vector2 = ja[3].lerp(jb[1], pc[1])
				for sx in nx:
					var v0 := float(sx) / nx
					var v1 := float(sx + 1) / nx
					var r0: Array = [e0.lerp(f0, v0), u0, v0, code, wd]
					var r1: Array = [e1.lerp(f1, v0), u1, v0, code, wd]
					var l0: Array = [e0.lerp(f0, v1), u0, v1, code, wd]
					var l1: Array = [e1.lerp(f1, v1), u1, v1, code, wd]
					_quad(st, r0, r1, l1, l0, up, under, 2)
			if ja[4] and (i > 0 or caps) and not (cut and _cut(kind, a, 0.0)) and not (clip and _on_bridge(a) >= 0 or under and in_tunnel(a)):
				_fan(st, a, (b - a) / L, hw, u, wd, up - 0.004, under)
			if i + 2 == line.size() and caps and not (cut and _cut(kind, b, 0.0)) and not (clip and _on_bridge(b) >= 0 or under and in_tunnel(b)):
				_fan(st, b, (b - a) / L, hw, u + L, wd, up - 0.004, under)
			u += L
			seg = i + 1
			j += 2

# A ribbon quad (corners r0, r1, l1, l0: [xz, u, v, code, width]) as two up-facing triangles, split 2 x 2 (up to
# `depth` times) where the terrain under its centre departs more than 12 cm from its corners' mean: steep, kinked
# ground (the Paperclip's switchbacks) keeps the ribbon on the terrain instead of bridging or burying it.
func _quad(st: SurfaceTool, r0: Array, r1: Array, l1: Array, l0: Array, up: float, under: bool, depth: int):
	if depth > 0:
		var c: Vector2 = (r0[0] + r1[0] + l1[0] + l0[0]) / 4.0
		var mean := (surface_y(r0[0], under) + surface_y(r1[0], under) + surface_y(l1[0], under) + surface_y(l0[0], under)) / 4.0
		if absf(surface_y(c, under) - mean) > 0.12:
			var mid := func(a: Array, b: Array) -> Array: return [(a[0] + b[0]) / 2.0, (a[1] + b[1]) / 2.0, (a[2] + b[2]) / 2.0, a[3], a[4]]
			var rm: Array = mid.call(r0, r1)
			var lm: Array = mid.call(l0, l1)
			var m0: Array = mid.call(r0, l0)
			var m1: Array = mid.call(r1, l1)
			var cc: Array = mid.call(m0, m1)
			_quad(st, r0, rm, cc, m0, up, under, depth - 1)
			_quad(st, rm, r1, m1, cc, up, under, depth - 1)
			_quad(st, m0, cc, lm, l0, up, under, depth - 1)
			_quad(st, cc, m1, l1, lm, up, under, depth - 1)
			return
	_tri(st, r0, l1, r1, up, under)
	_tri(st, r0, l0, l1, up, under)

# Round join / cap: a disc of radius hw at p (code 0: no markings), V measured across `dir`.
func _fan(st: SurfaceTool, p: Vector2, dir: Vector2, hw: float, u: float, wd: float, up: float, under: bool):
	var n := 12 if hw > 2.0 else 8
	var ctr := [p, u, 0.5, 0.0, wd]
	var left := dir.orthogonal()
	for k in n:
		var q0 := p + Vector2.from_angle(TAU * k / n) * hw
		var q1 := p + Vector2.from_angle(TAU * (k + 1) / n) * hw
		_tri(st, ctr, [q0, u + (q0 - p).dot(dir), 0.5 + (q0 - p).dot(left) / (2.0 * hw), 0.0, wd],
			[q1, u + (q1 - p).dot(dir), 0.5 + (q1 - p).dot(left) / (2.0 * hw), 0.0, wd], up, under)

# Is p on a carriageway for this kind? (sidewalks: inside a street's kerbs or under Main St's own walks; shoulders:
# within a street + 0.35 m; Main St walks: on a crossing street). `grow` widens the test (a whole piece's reach).
func _cut(kind: String, p: Vector2, grow: float) -> bool:
	for e in _cw.get(_cell(p), []):
		var r: float
		if e[3] == "zone":
			if kind != "sidewalk":
				continue
			r = e[2]
		elif kind == "shoulder":
			r = e[2] + 0.35
		elif kind == "main_walk" and e[3] == "main_st":
			continue
		else:
			r = e[2] - 0.25
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < r + grow:
			return true
	return false

# Polygons draped on the terrain: triangulated, then split until no edge is longer than DRAPE; faces up.
# UV = world xz, UV2 = (0, 0) (road.gdshader: a plain surface), so they share a material with ribbons.
func _polys(kind: String, polys: Array, up: float, c: Color):
	var pi := _passes.size()
	var pp := polys.map(func(p): return p if p is PackedVector2Array else PackedVector2Array(p.map(_v2)))
	_passes.append([kind, pp, 0.0, up, c, 0.0])
	var per := {}
	for i in pp.size():
		var k := _tkey(_centroid(Array(pp[i])))
		if not per.has(k):
			per[k] = []
			_defer(k, _polys_emit.bind(pi, per[k]))
		per[k].append(i)

func _polys_emit(pi: int, idxs: Array):
	var P: Array = _passes[pi]
	for i: int in idxs:
		var pts: PackedVector2Array = P[1][i]
		var st := _st(P[0], _centroid(Array(pts)), P[4])
		var idx := Geometry2D.triangulate_polygon(pts)
		var maxe := 3.0 if P[0] in ["junction", "bulbout"] else DRAPE  # street patches follow the terrain as closely as the ribbons
		for t in range(0, idx.size(), 3):
			_drape(st, pts[idx[t]], pts[idx[t + 1]], pts[idx[t + 2]], P[3], 12, maxe)

func _drape(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, up: float, depth: int, maxe := DRAPE):
	var ab := a.distance_squared_to(b)
	var bc := b.distance_squared_to(c)
	var ca := c.distance_squared_to(a)
	var m := maxf(ab, maxf(bc, ca))
	if depth == 0 or m <= maxe * maxe:
		_tri(st, [a, a.x, a.y, 0.0, 0.0], [b, b.x, b.y, 0.0, 0.0], [c, c.x, c.y, 0.0, 0.0], up, false)
	elif m == ab:
		_drape(st, a, (a + b) / 2, c, up, depth - 1, maxe); _drape(st, (a + b) / 2, b, c, up, depth - 1, maxe)
	elif m == bc:
		_drape(st, a, b, (b + c) / 2, up, depth - 1, maxe); _drape(st, a, (b + c) / 2, c, up, depth - 1, maxe)
	else:
		_drape(st, a, b, (c + a) / 2, up, depth - 1, maxe); _drape(st, (c + a) / 2, b, c, up, depth - 1, maxe)

# --- streets (docs/CHECKPOINT-roads.md) ---------------------------------------------------------------------------
# Every OSM road of a drawn class is one ribbon line of its kind (roads_<class>, Main St's own kind); junctions (a
# vertex three or more arms meet at) get a plain asphalt patch over the ribbons, so lane lines stop at the
# intersection and nothing tears where streets meet. Downtown (DOWNTOWN_R of the main_street landmark) every arm of a
# junction gets a crosswalk: continental white bars, brick with white borders where Main St is one of the arms.
# Main St: the downtown core (MAIN_CORE) is 17 m kerb to kerb, two 3.5 m lanes with a double yellow line and 5 m
# angled-parking bands, 7.5 m sidewalks with a brick band along the kerb (to the storefronts at FRONT_DIST), and a
# curb extension with a planter on both sides of every crosswalk (the parking band becomes sidewalk there);
# Travelers Rest's Main St the same at 13 m with parallel parking and 3.5 m walks.
const MAIN_CORE := 850.0
const DOWNTOWN_R := 1500.0
const MAIN_LANE := 3.5
const CROSSWALK_W := 3.0
var _cw := {}          # Vector2i(32 m cell) -> [[a, b, half width or zone radius, kind]] carriageways (+ "zone": Main St walks)
var main_junctions := PackedVector2Array()  # junctions on Main St (render_stills)
var road_stats := {}   # check_world: junction patches, crosswalks, curb extensions, trail crossings, painted codes

func _main_hw(r: Dictionary, pts: PackedVector2Array) -> float:
	if r.get("name", "") not in MAIN:
		return 0.0
	var mid := pts[pts.size() / 2]
	if mid.distance_to(landmarks_xz.get("main_street", Vector2.INF)) < MAIN_CORE:
		return 8.5
	if mid.distance_to(landmarks_xz.get("travelers_rest_main_st", Vector2.INF)) < 1000.0:
		return 6.5
	return 0.0

func _cw_add(a: Vector2, b: Vector2, r: float, kind: String):
	var lo := _cell(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * (r + 8.0))
	var hi := _cell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * (r + 8.0))
	var e := [a, b, r, kind]
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			_cw.get_or_add(Vector2i(x, y), []).append(e)

func _road_net(w: Dictionary):
	_cw.clear()
	road_stats = {}
	var mst: Vector2 = landmarks_xz.get("main_street", Vector2.ZERO)
	var ways := []  # [points, half width, kind, marking code]
	for r in w.roads:
		if ways.size() % 1500 == 0:
			loading_tick()
		if not ROAD_W.has(r["class"]):
			continue
		var pts := _clean(r.pts)
		if pts.size() < 2:
			continue
		var mh := _main_hw(r, pts)
		var hw: float = mh if mh > 0.0 else ROAD_W[r["class"]] / 2.0
		var down: bool = pts[pts.size() / 2].distance_to(mst) < DOWNTOWN_R and not r["class"] in ["pedestrian", "cycleway"]
		var kind: String = "main_st" if mh > 0.0 else "roads_" + r["class"]
		ways.append([pts, hw, kind, 2.0 if down or mh > 0.0 else 1.0])
		_index_line(pts, maxf(3.0, hw + 1.0))
		for i in pts.size() - 1:
			_cw_add(pts[i], pts[i + 1], hw, kind)
	var by := {}  # kind -> [lines, widths, codes]
	for e in ways:
		var g: Array = by.get_or_add(e[2], [[], [], []])
		g[0].append(e[0]); g[1].append(e[1] * 2.0); g[2].append(e[3])
	for k in by:  # Falls Park: its glb has the paths
		_ribbons(k, by[k][0], by[k][1], Y.roads + (0.005 if k == "main_st" else 0.0), COL.road, true, 0.0, by[k][2])
	var mw := [[], [], [], []]  # Main St walks: lines, widths, shifts, codes (curb side)
	for e in ways.filter(func(e): return e[2] == "main_st"):
		var sw := 7.5 if e[1] > 7.0 else 3.5
		for sd in [1.0, -1.0]:
			mw[0].append(e[0]); mw[1].append(sw); mw[2].append(sd * (e[1] + sw / 2.0)); mw[3].append(3.0 if sd > 0.0 else 4.0)
		for i in e[0].size() - 1:
			_cw_add(e[0][i], e[0][i + 1], e[1] + sw + 0.3, "zone")
	_ribbons("main_walk", mw[0], mw[1], Y.main_walk, COL.road, true, mw[2], mw[3])
	_ribbons("sidewalk", w.get("sidewalks", []).filter(func(l): return nb_profile(_nb_at(_v2(l[0]))).get("sidewalks", "one") != "none"), 1.5, Y.sidewalk, COL.road, true)
	_junctions(ways)

# Point and direction d m along pts from vertex i, walking toward index i + stp (clamped at the line's end).
func _walk_pts(pts: PackedVector2Array, i: int, stp: int, d: float) -> Array:
	var p := pts[i]
	var j := i
	var left := d
	var dir := (pts[i + stp] - pts[i]).normalized()
	while j + stp >= 0 and j + stp < pts.size():
		var nxt := pts[j + stp]
		dir = (nxt - pts[j]).normalized()
		var L := p.distance_to(nxt)
		if L >= left:
			return [p + dir * left, dir]
		left -= L
		p = nxt
		j += stp
	return [p, dir]

func _junctions(ways: Array):
	var inc := {}  # vertex (10 cm) -> [[way, vertex index], ...]
	for wi in ways.size():
		var pts: PackedVector2Array = ways[wi][0]
		for i in pts.size():
			inc.get_or_add(Vector2i((pts[i] * 10.0).round()), []).append([wi, i])
	var mst: Vector2 = landmarks_xz.get("main_street", Vector2.ZERO)
	var patches := []
	var cws := {"crosswalk": [[], []], "crosswalk_brick": [[], []]}
	var bulbs := []
	var n_bulb := 0
	main_junctions.clear()
	var nk := 0
	for key in inc:
		nk += 1
		if nk % 20000 == 0:
			loading_tick()
		var hits: Array = inc[key]
		var deg := 0
		for h in hits:
			deg += 1 if h[1] == 0 or h[1] == ways[h[0]][0].size() - 1 else 2
		if deg < 3:
			continue
		var p: Vector2 = ways[hits[0][0]][0][hits[0][1]]
		if _in_falls(p):
			continue
		var arms := []  # [way, vertex, step, direction, half width, kind, code, reach, [point, dir] at the reach]
		for h in hits:
			var pts: PackedVector2Array = ways[h[0]][0]
			for stp in [-1, 1]:
				if h[1] + stp >= 0 and h[1] + stp < pts.size():
					arms.append([h[0], h[1], stp, (pts[h[1] + stp] - p).normalized(), ways[h[0]][1], ways[h[0]][2], ways[h[0]][3]])
		var hull := PackedVector2Array()
		for a in arms:
			var reach := 0.0
			for b in arms:
				if b != a:
					reach = maxf(reach, b[4] / maxf(absf(a[3].cross(b[3])), 0.5))
			reach = minf(reach, a[4] * 2.0 + 4.0) + 0.6
			var at := _walk_pts(ways[a[0]][0], a[1], a[2], reach)
			a.append(reach)
			a.append(at)
			hull.append(at[0] + at[1].orthogonal() * a[4])
			hull.append(at[0] - at[1].orthogonal() * a[4])
		hull = Geometry2D.convex_hull(hull)
		if hull.size() > 1 and hull[0] == hull[-1]:
			hull.remove_at(hull.size() - 1)
		if hull.size() >= 3:
			patches.append(hull)
		if p.distance_to(mst) > DOWNTOWN_R:
			continue
		var main := arms.any(func(a): return a[5] == "main_st")
		if main:
			main_junctions.append(p)
		for a in arms:
			if a[5] in ["roads_pedestrian", "roads_cycleway", "roads_unclassified"] or ways[a[0]][0].size() < 2:
				continue
			var at: Array = _walk_pts(ways[a[0]][0], a[1], a[2], a[7] + CROSSWALK_W / 2.0)
			if at[0].distance_to(p) < a[7]:
				continue  # a stub shorter than the patch
			var nrm: Vector2 = at[1].orthogonal()
			var half: float = a[4] - 0.2
			if a[5] == "main_st":
				half = MAIN_LANE + 0.35  # curb extensions carry the walk across the parking bands
				for sd in [-1.0, 1.0]:
					var c0: Array = _walk_pts(ways[a[0]][0], a[1], a[2], 0.0)  # from the junction (under its patch): no parking band at the corner
					var c1: Array = _walk_pts(ways[a[0]][0], a[1], a[2], a[7] + CROSSWALK_W + 5.5)
					var n0: Vector2 = c0[1].orthogonal() * sd
					var n1: Vector2 = c1[1].orthogonal() * sd
					var lane := MAIN_LANE + 0.15
					var kerb: float = a[4] + 0.15
					bulbs.append(PackedVector2Array([c0[0] + n0 * lane, c1[0] - c1[1] * 1.5 + n1 * lane, c1[0] + n1 * (lane + 1.5),
						c1[0] + n1 * kerb, c0[0] + n0 * kerb]))
					var pc: Array = _walk_pts(ways[a[0]][0], a[1], a[2], a[7] + CROSSWALK_W + 2.6)
					var pn: Vector2 = pc[1].orthogonal() * sd
					_prop("sidewalk_planter", _facing_xf(pc[0] + pn * ((lane + kerb) / 2.0 + 0.2), -pn), Vector3(1.1, 0.75, 0.6))
					n_bulb += 1
			var g: Array = cws["crosswalk_brick" if main else "crosswalk"]
			g[0].append(PackedVector2Array([at[0] - nrm * half, at[0] + nrm * half]))
			g[1].append(CROSSWALK_W)
	_polys("junction", patches, Y.roads + 0.09, COL.road)
	for k in cws:
		_ribbons(k, cws[k][0], cws[k][1], Y.roads + 0.1, COL.road, true, 0.0, 1.0)
	_polys("bulbout", bulbs, Y.main_walk + 0.006, COL.road)
	road_stats.junctions = patches.size()
	road_stats.crosswalks = cws.crosswalk[0].size()
	road_stats.brick_crosswalks = cws.crosswalk_brick[0].size()
	road_stats.curb_extensions = n_bulb

# Where the SRT crosses a street: a continental crosswalk along the trail from kerb to kerb (over the trail's own
# markings, which stop there), 4.2 m wide.
func _trail_crossings(w: Dictionary):
	var lines := []
	var seen := {}
	for idx in w.get("srt", []):
		var line: Array = w.trail[idx]
		for i in line.size() - 1:
			var a := _v2(line[i])
			var b := _v2(line[i + 1])
			if a.distance_to(b) < 0.05:
				continue
			var t := (b - a).normalized()
			for e in _cw.get(_cell((a + b) / 2), []):
				if e[3] == "zone" or e[3] in ["roads_pedestrian", "roads_cycleway"]:
					continue
				var hit = Geometry2D.segment_intersects_segment(a, b, e[0], e[1])
				if hit == null or _in_falls(hit) or _on_bridge(hit) >= 0 or in_tunnel(hit):
					continue  # under a street (the Springer St tunnel): no crossing
				var sn := absf(t.cross((e[1] - e[0]).normalized()))
				var k := Vector2i((hit / 6.0).floor())
				if sn < 0.35 or seen.has(k):
					continue
				seen[k] = true
				var reach: float = e[2] / sn + 0.3
				lines.append(PackedVector2Array([hit - t * reach, hit + t * reach]))
	_ribbons("crosswalk", lines, 4.2, Y.trail + 0.025, COL.road, false, 0.0, 1.0)
	road_stats.trail_crossings = lines.size()

# Painted mile codes on the SRT (game/world/srt_markers.json from tools/trail_paint.py: where each official 0.1 mi
# segment starts, "G385" = Green Line mile 38.5) snapped to the trail ribbon within 25 m, in the right-hand lane for
# riders going up the mileage, reading toward them; the physical mile signposts at every whole mile beside it.
var painted := []      # [Vector2 trail point, Vector2 direction of increasing mileage, code] (render_stills, checks)
const MARK_H := 0.9    # glyph height along the trail, m
const MARK_W := 0.36   # glyph width across, m
func _trail_marks(w: Dictionary):
	var js := "res://world/srt_markers.json"
	var ms = JSON.parse_string(FileAccess.get_file_as_string(js)) if FileAccess.file_exists(js) else []
	var grid := {}  # 64 m cell -> [a, b] SRT + connector segments
	for idx in w.get("srt", []) + w.get("connectors", []):
		var line: Array = w.trail[idx]
		for i in line.size() - 1:
			var a := _v2(line[i])
			var b := _v2(line[i + 1])
			if a.distance_to(b) >= 0.05:
				grid.get_or_add(_tkey((a + b) / 2, 64.0), []).append([a, b])
	painted.clear()
	var quads := {}  # tile -> [[corners x4, number, letter glyph], ...]
	var placed := []
	var signs := 0
	for m in ms:
		var code: String = m[0]
		var at := Vector2(m[1], m[2])
		var od := Vector2(m[3], m[4])
		var best := [25.0, Vector2.ZERO, Vector2.ZERO]
		var c0 := _tkey(at, 64.0)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for sg in grid.get(c0 + Vector2i(dx, dz), []):
					var q := Geometry2D.get_closest_point_to_segment(at, sg[0], sg[1])
					if q.distance_to(at) < best[0]:
						best = [q.distance_to(at), q, (sg[1] - sg[0]).normalized()]
		if best[0] >= 25.0:
			continue
		var t: Vector2 = best[2] if best[2].dot(od) >= 0.0 else -best[2]
		var q: Vector2 = best[1]
		if _in_falls(q) or _on_bridge(q) >= 0 or in_tunnel(q) or placed.any(func(e): return e.distance_to(q) < 20.0):
			continue
		placed.append(q)
		painted.append([q, t, code])
		var right := -t.orthogonal()
		var num := int(code.substr(1))
		var nch := str(num).length() + 1
		var cw: float = MARK_W * nch
		var ctr: Vector2 = q + right * 0.98
		var tl: Vector2 = ctr - right * cw / 2.0 + t * MARK_H / 2.0  # the reader's top left (far edge, left)
		var corners := [tl, tl + right * cw, tl + right * cw - t * MARK_H, tl - t * MARK_H]
		var k := _tkey(ctr)
		if not quads.has(k):
			quads[k] = []
			_defer(k, _marks_emit.bind(quads[k]))
		quads[k].append([corners, float(num), 10.0 if code.begins_with("G") else 11.0])
		if num % 10 == 0:  # a whole mile: the signpost too, beside the trail on the right, its plate toward the rider
			var sp: Vector2 = q + right * 2.6
			var xf := _facing_xf(sp, -t)
			_prop("mile_marker", xf)
			signs += 1
			if not server:
				var lab := Label3D.new()
				lab.text = str(num / 10)
				lab.visibility_range_end = 60.0
				if _has("res://assets/v2/props/mile_marker.glb"):  # painted on the blank plate (mile_number marker)
					lab.transform = xf * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.91, -0.125))
					lab.pixel_size = 0.004
					lab.font_size = 64
					lab.modulate = Color(0.95, 0.95, 0.9)
					lab.outline_size = 0
				else:
					lab.text = "Mile " + lab.text
					lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
					lab.position = xf.origin + Vector3.UP * 2
				add_child(lab)
	road_stats.painted_codes = placed.size()
	road_stats.mile_signs = signs
	road_stats.codes_in_data = ms.size()

func _marks_emit(list: Array):
	for e in list:
		var cs: Array = e[0]
		var st := _st("trailmark", _centroid(cs), COL.trail)
		var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		var v := []
		for i in 4:
			v.append([cs[i], uv[i].x, uv[i].y, e[1], e[2]])
		_tri(st, v[0], v[1], v[2], Y.trail + 0.015, true)
		_tri(st, v[0], v[2], v[3], Y.trail + 0.015, true)

# Lakes/ponds: one flat plane per polygon at its lowest shore point + Y.water (a lake is level; draping
# it on the contour-interpolated terrain would tilt it).
func _water_plane(pts: PackedVector2Array):
	_defer(_tkey(_centroid(Array(pts))), _water_emit.bind(pts))

func _water_emit(pts: PackedVector2Array):
	var lo := INF
	for q in pts:
		lo = minf(lo, terrain.height(q.x, q.y))
	var st := _st("water", _centroid(Array(pts)), COL.water)
	st.set_normal(Vector3.UP)
	for i in Geometry2D.triangulate_polygon(pts):
		st.add_vertex(Vector3(pts[i].x, lo + Y.water, pts[i].y))

var _water: ShaderMaterial
func _water_mat() -> ShaderMaterial:
	if _water == null:
		_water = ShaderMaterial.new()
		_water.shader = load("res://world/water.gdshader")
		var nt := NoiseTexture2D.new()
		nt.seamless = true
		nt.as_normal_map = true
		nt.bump_strength = 4.0
		nt.noise = FastNoiseLite.new()
		nt.noise.frequency = 0.02
		_water.set_shader_parameter("ripples", nt)
	return _water

var _surfs := {}
# Stylised street and trail materials (road.gdshader / trail.gdshader, shared per kind); Codex's photo surfaces only
# for the river banks. null: a plain colour (_mat).
# roads_<class>: [centre line (0 none, 1 dashed yellow, 2 double yellow), lanes per direction, white edge lines]
const ROAD_LOOK = {"motorway": [0, 2, true], "trunk": [2, 2, true], "primary": [2, 1, true], "secondary": [2, 1, false],
	"tertiary": [1, 1, false], "residential": [0, 1, false], "unclassified": [0, 1, false], "living_street": [0, 1, false],
	"cycleway": [0, 1, false]}
const ROAD_MODE = {"main_st": 4, "crosswalk": 1, "crosswalk_brick": 2, "sidewalk": 3, "main_walk": 3, "bulbout": 3,
	"roads_pedestrian": 3, "junction": 0}
func _surf(kind: String) -> Material:
	if _surfs.has(kind):
		return _surfs[kind]
	var m: Material = null
	if kind in ["trail", "shoulder", "trailmark"]:
		m = ShaderMaterial.new()
		m.shader = load("res://world/trail.gdshader")
		m.set_shader_parameter("mode", {"trail": 0, "trailmark": 1, "shoulder": 2}[kind])
		if kind == "trailmark":
			m.set_shader_parameter("glyphs", load("res://world/trail_glyphs.png"))
		if kind == "shoulder" and season != "":
			m.set_shader_parameter("tint", SEASON_MULCH[season])
	elif kind == "streets":  # one material: each kind's look is in the vertex colour (_street_col)
		m = ShaderMaterial.new()
		m.shader = load("res://world/road.gdshader")
	elif SURF.has(kind) and ResourceLoader.exists(ROADS_V2 % [SURF[kind][0], "albedo"]):
		var n: String = SURF[kind][0]
		var om := ORMMaterial3D.new()
		om.albedo_texture = load(ROADS_V2 % [n, "albedo"])
		om.normal_enabled = true
		om.normal_texture = load(ROADS_V2 % [n, "normal"])  # OpenGL convention = Godot's
		om.orm_texture = load(ROADS_V2 % [n, "orm"])
		om.uv1_scale = Vector3(SURF[kind][1].x, SURF[kind][1].y, 1)
		om.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m = om
	if m:
		_surfs[kind] = m
	return m

func _v2(q) -> Vector2:
	return Vector2(q[0], q[1])

func _segments(roads: Array, pred: Callable) -> Array:
	var out := []
	for r in roads:
		if pred.call(r):
			for i in r.pts.size() - 1:
				out.append([_v2(r.pts[i]), _v2(r.pts[i + 1])])
	return out

# Nearest parallel road segment to an edge: returns outward normal toward it, or ZERO if none within FRONT_DIST.
func _facing(a: Vector2, b: Vector2, segs: Array) -> Vector2:
	var mid := (a + b) / 2
	var dir := (b - a).normalized()
	var best := FRONT_DIST
	var n := Vector2.ZERO
	for sg in segs:
		var cp := Geometry2D.get_closest_point_to_segment(mid, sg[0], sg[1])
		var d := mid.distance_to(cp)
		if d < best and absf(dir.dot((sg[1] - sg[0]).normalized())) > 0.9:
			best = d
			n = dir.orthogonal()
			n = n if n.dot(cp - mid) > 0 else -n
	return n

# Main St rule: downtown footprint, one edge parallel to and within 16 m of North/South Main St gets
# storefront modules (8 m then 4 m, centered); if a neighbouring edge faces a named primary..residential
# street, the shared vertex gets a corner module. The rest of the lot stays an extruded box.
func _buildings(list: Array, roads: Array):
	var rng := RandomNumberGenerator.new()
	rng.seed = 42  # same city every launch
	_sf_load()
	_load_catalogs()
	var main := _segments(roads, func(r): return r.get("name", "") in MAIN and r.pts[0][1] > DOWNTOWN_Z) if ResourceLoader.exists(KIT % "1w") or sf_catalog else []
	var reach := Rect2(main[0][0], Vector2.ONE) if main else Rect2()
	for sg in main:
		reach = reach.expand(sg[0]).expand(sg[1])
	reach = reach.grow(FRONT_DIST + 10)
	var cross := _segments(roads, func(r): return r["class"] in CROSS and r.get("name", "") != "" and r.name not in MAIN) \
		.filter(func(sg): return reach.has_point(sg[0]) or reach.has_point(sg[1]))
	var later := []
	var nb := 0
	for bld in list:
		nb += 1
		if nb % 1500 == 0:
			loading_tick(0.4 + 0.32 * nb / maxf(list.size(), 1.0))
		var pts := PackedVector2Array(bld.pts.map(_v2))
		if bld.get("type", "") == "school" and int(bld.get("nb", -1)) >= 0 and _area(pts) > 1500.0 and _has("res://assets/v2/buildings/school_1920s.glb") and not server:
			var scc := _centroid(bld.pts)
			_placeholder("school_1920s", _facing_xf(scc, _road_dir(scc)), Vector3(28, 12, 18), Color.WHITE, "")
			schools += 1
			continue
		if bld.get("church") and not server:  # church_* module when Codex delivers; labeled steeple box until then
			var cc := _centroid(bld.pts)
			var np: Dictionary = nb_polys[int(bld.nb)] if int(bld.get("nb", -1)) >= 0 else {"name": ""}
			var node := _placeholder(_church_type(np.get("key", "")), _facing_xf(cc, _road_dir(cc)), Vector3(10, 9, 16), Color("#B9A58E"), "%s church" % np.name)
			church_types[node.get_meta("module", "placeholder")] = church_types.get(node.get_meta("module", "placeholder"), 0) + 1
			if node.has_meta("module"):
				churches += 1
				continue
			var steeple := MeshInstance3D.new()
			steeple.mesh = BoxMesh.new()
			steeple.mesh.size = Vector3(3, 18, 3)
			steeple.position = Vector3(0, 9, -6.5)
			steeple.material_override = _mat(Color("#E8E5D7"))
			if node.get_child(0) is MeshInstance3D:
				node.add_child(steeple)
			var bs := BoxShape3D.new()
			bs.size = Vector3(10, 9, 16)
			_collide(bs, node.transform * Transform3D(Basis(), Vector3(0, 4.5, 0)))
			churches += 1
			continue
		var st := _tkey(_centroid(bld.pts))  # the tile's "buildings" mesh (boxes are data until the tile builds)
		var floors := rng.randi_range(1, 3)
		var h: float = bld.height if bld.height else (bld.levels * FLOOR_H if bld.levels else floors * FLOOR_H)
		_bcol[st] = WALLS[rng.randi() % WALLS.size()]
		var tall: bool = (bld.levels and bld.levels >= 3) or rng.randf() < 0.4
		var alt: bool = rng.randf() < 0.5 and _has(KIT % "1w_alt")
		var polys := [pts]
		var n0 := _kit_count()
		_sf_building = bld.h0  # one seed per building (its modules, both corner faces)
		_sf_floors = clampi(int(bld.levels) if bld.levels else (int(round(bld.height / 3.3)) if bld.height else rng.randi_range(2, 4)), 2, 5)
		if main and pts[0].y > DOWNTOWN_Z and reach.has_point(pts[0]):
			polys = _front(pts, main, cross, "_3f" if tall else ("_alt" if alt else ""))
		if _kit_count() == n0:
			later.append([bld, pts, st, h, alt])  # no storefront: maybe a house (needs all storefronts first)
			continue
		for poly in polys:
			_extrude(st, poly, h)
			_murals(bld, poly, h)
	var fronts := []
	for id in kit:
		for t: Transform3D in kit[id]:
			fronts.append(Vector2(t.origin.x, t.origin.z))
	for e in later:
		if not _house(e[0], e[1], fronts, e[4]):
			_extrude(e[2], e[1], e[3])
			_murals(e[0], e[1], e[3])
			if _area(e[1]) >= 45 and _area(e[1]) <= 320 and (e[0].get("hub") or mills.any(func(m): return _centroid(e[0].pts).distance_to(m) < 600)):
				house_counts["box_fallback"] = house_counts.get("box_fallback", 0) + 1

var landmarks_xz := {}  # id -> Vector2, filled in build()
var parks_zones := []   # places.json parks (Park Finder)
var counter_sites := [] # places.json trail_counters (real SRA sites)
var _exists := {}
func _has(path: String) -> bool:  # ResourceLoader.exists is a filesystem hit; called per building
	if not _exists.has(path):
		_exists[path] = ResourceLoader.exists(path)
	return _exists[path]

func _kit_count() -> int:
	var n := 0
	for id in kit:
		n += kit[id].size()
	return n

# Box from 0.3 m under the lowest terrain point of the footprint up to h above the highest one, in tile k's
# "buildings" mesh with the tile's current wall color; recorded here, emitted when the tile builds.
func _extrude(k: Vector2i, pts: PackedVector2Array, h: float):
	if not _bspecs.has(k):
		_bspecs[k] = []
		_defer(k, _boxes_emit.bind(k))
	_bspecs[k].append([pts, h, _bcol.get(k, Color.WHITE), rng.randf()])  # rng: per-building window seed (windows.gdshader)

func _boxes_emit(k: Vector2i):
	var st := _st("buildings", (Vector2(k) + Vector2.ONE * 0.5) * TILE, Color.WHITE, true)
	for e in _bspecs[k]:
		st.set_color(e[2])
		_box(st, e[0], e[1], e[3])

func _box(st: SurfaceTool, pts: PackedVector2Array, h: float, seed: float):
	st.set_uv(Vector2(seed, 0))
	var lo := INF
	var hi := -INF
	for q in pts:
		lo = minf(lo, terrain.height(q.x, q.y))
		hi = maxf(hi, terrain.height(q.x, q.y))
	lo -= 0.3
	hi += h
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		for v in [Vector3(a.x, lo, a.y), Vector3(b.x, lo, b.y), Vector3(b.x, hi, b.y),
				Vector3(a.x, lo, a.y), Vector3(b.x, hi, b.y), Vector3(a.x, hi, a.y)]:
			st.add_vertex(v)
	for i in Geometry2D.triangulate_polygon(pts):
		st.add_vertex(Vector3(pts[i].x, hi, pts[i].y))

# Places modules along the Main St edge; returns what is left of the footprint behind them.
func _front(pts: PackedVector2Array, main: Array, cross: Array, suffix: String) -> Array:
	var m := pts.size()
	for i in m:
		var a := pts[i]
		var b := pts[(i + 1) % m]
		var L := a.distance_to(b)
		if L < 4:
			continue
		var nrm := _facing(a, b, main)
		if nrm == Vector2.ZERO:
			continue
		var dir := (b - a) / L
		var s0 := 0.0
		var s1 := L
		var corner := 0  # +1 corner at b, -1 corner at a
		var cid := _sf_pick(8, true) if sf_catalog else "corner" + suffix.replace("_alt", "")
		if L >= 8 and _facing(b, pts[(i + 2) % m], cross) != Vector2.ZERO:
			_place(cid, a + dir * (L - 4) - nrm * 4, nrm, dir)
			s1 = L - 8
			corner = 1
		elif L >= 8 and _facing(pts[(i - 1 + m) % m], a, cross) != Vector2.ZERO:
			_place(cid, a + dir * 4 - nrm * 4, nrm, -dir)
			s0 = 8.0
			corner = -1
		var widths := []
		var rest := s1 - s0
		while rest >= 8:
			widths.append(8); rest -= 8
		if rest >= 4:
			widths.append(4); rest -= 4
		var at: float = s0 + (rest if corner == 1 else (0.0 if corner == -1 else rest / 2))
		var lo := 0.0 if corner == -1 else at
		var depth := 10.0 if sf_catalog else 8.0  # v2 row modules are 10 m deep, v1 8 m
		for wd in widths:
			_place(_sf_pick(wd, false) if sf_catalog else ("2w" if wd == 8 else "1w") + suffix, a + dir * (at + wd / 2.0) - nrm * depth / 2, nrm, dir)
			at += wd
		var hi := L if corner == 1 else at
		if hi - lo < 1:
			return [pts]
		var strip := PackedVector2Array([a + dir * (lo - 0.3) + nrm, a + dir * (hi + 0.3) + nrm,
			a + dir * (hi + 0.3) - nrm * depth, a + dir * (lo - 0.3) - nrm * depth])
		return Geometry2D.clip_polygons(pts, strip)
	return [pts]

# Module front (-Z) faces the street normal; corner's +X facade must face the cross street (side),
# otherwise rotate it so the front takes the cross street and +X takes Main St.
func _place(id: String, at: Vector2, front: Vector2, side: Vector2):
	var f := Vector3(front.x, 0, front.y)
	var x := Vector3.UP.cross(-f)
	if "corner" in id and x.dot(Vector3(side.x, 0, side.y)) < 0:
		f = Vector3(side.x, 0, side.y)
		x = Vector3.UP.cross(-f)
	kit.get_or_add(id, []).append(Transform3D(Basis(x, Vector3.UP, -f), _at(at)))
	if sf_catalog.has(id):
		sf_cells.get_or_add(id, []).append(_sf_cell_pick(at, _sf_building))

# v2 storefront kit (Codex catalog game/assets/v2/buildings/storefront_catalog.json): 8 x 10 m row
# modules by style x floors, 4 x 10 m narrow ones, 8 x 8 m corners. Floors from building:levels or county
# height / 3.3 m (2..5); styles alternate so neighbours differ; the nearest-floors narrow / corner module.
const SF2 = "res://assets/v2/buildings/%s.glb"
var sf_catalog := {}   # module name -> catalog entry
var _sf_floors := 3
var _sf_last := ""
var _sf_building := 0

func _sf_load():
	sf_catalog.clear(); sf_cells.clear(); _sf_placed.clear()
	var f := "res://assets/v2/buildings/storefront_catalog.json"
	if not FileAccess.file_exists(f):
		return
	for md in JSON.parse_string(FileAccess.get_file_as_string(f)).modules:
		if _has(SF2 % md.name):
			sf_catalog[md.name] = md

func _sf_pick(width: int, corner: bool) -> String:
	var want := "corner" if corner else ("narrow" if width == 4 else "row")
	var best := ""
	var score := INF
	for n in sf_catalog:
		var md: Dictionary = sf_catalog[n]
		if md.variant != want:
			continue
		var sc: float = absf(md.total_floors - _sf_floors) + (0.6 if md.style == _sf_last else 0.0) + rng.randf() * 0.5
		if sc < score:
			score = sc
			best = n
	_sf_last = sf_catalog[best].style if best else _sf_last
	return best

# Selectable sign + awning (catalog schema 2): per instance INSTANCE_CUSTOM = (sign uv offset, awning uv
# offset) relative to the mesh defaults; cells chosen at placement (_sf_cells) so neighbours differ.
var sf_atlas := {}       # cell id -> uv_offset
var sf_cells := {}       # module id -> Array of [sign cell, awning cell], parallel to kit[id]
var _sf_placed := []     # [Vector2 position, sign cell, awning cell] for the neighbour test
var _sf_mats := {}

func _sf_cell_pick(at: Vector2, building_seed: int) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = building_seed
	var near_s := {}
	var near_a := {}
	for e in _sf_placed:
		if e[0].distance_to(at) < 12.0:
			near_s[e[1]] = true
			near_a[e[2]] = true
	var signs := range(24).filter(func(c): return not near_s.has(c))
	var awns := range(24, 30).filter(func(c): return not near_a.has(c))
	var out := [signs[r.randi() % signs.size()] if signs else r.randi() % 24, awns[r.randi() % awns.size()] if awns else 24 + r.randi() % 6]
	_sf_placed.append([at, out[0], out[1]])
	return out

func _sf_parts(id: String, path: String, ts: Array):
	if sf_atlas.is_empty():
		var aj := "res://assets/v2/buildings/storefront_signs_atlas.json"
		if not FileAccess.file_exists(aj):
			return
		for c in JSON.parse_string(FileAccess.get_file_as_string(aj)).cells:
			sf_atlas[int(c.id)] = Vector2(c.uv_offset[0], c.uv_offset[1])
	var md: Dictionary = sf_catalog[id]
	var sel: Dictionary = md.get("selectable_meshes", {})
	if sel.is_empty():
		return
	var customs := []
	for c in sf_cells.get(id, []):
		var so: Vector2 = sf_atlas[c[0]] - sf_atlas[int(sel.sign.default_cell)]
		var ao: Vector2 = sf_atlas[c[1]] - sf_atlas[int(sel.awning.default_cell)]
		customs.append(Color(so.x, so.y, ao.x, ao.y))
	for part in ["sign", "awning"]:
		if not _sf_mats.has(part):
			var m := ShaderMaterial.new()
			m.shader = load("res://world/storefront_sign.gdshader")
			m.set_shader_parameter("atlas", load("res://assets/v2/buildings/storefront_signs_atlas.png"))
			m.set_shader_parameter("emissive", load("res://assets/v2/buildings/storefront_signs_atlas_emissive.png"))
			m.set_shader_parameter("is_sign", part == "sign")
			_sf_mats[part] = m
		_multimesh("sf%s_%s" % [part, id], path, ts, "buildings", [0.0, 250.0, 0.0], null, _sf_mats[part], customs, str(sel[part].node))

# Kit LOD tiers: Codex's <module>_lod1.glb (same pivot / materials) beyond KIT_NEAR m, LOD0 inside; LOD0
# alone to the category range when there is no LOD1 file. Emissive on both tiers.
const KIT_NEAR = 80.0  # Codex brief: LOD0 to 80 m, LOD1 beyond; colliders always from LOD0 (_kit boxes)
# A selectable atlas mesh (warehouse ghost sign, mural) as its own MultiMesh: INSTANCE_CUSTOM.ba = the chosen
# cell's uv_offset minus the default cell's (Codex: UV_selected = UV_default + selected - default).
var sel_cells := {}      # module id -> cell per instance (parallel to kits / props)
var _sel_atlas := {}
func _selectable(n: String, path: String, ts: Array, node: String, atlas_json: String, cells: Array, cat: String, sign := false, default_cell := 0):
	if server or not FileAccess.file_exists(atlas_json):
		return
	var aj: Dictionary = _sel_atlas.get_or_add(atlas_json, JSON.parse_string(FileAccess.get_file_as_string(atlas_json)))
	var off := {}
	for c in aj.cells:
		off[int(c.id)] = Vector2(c.uv_offset[0], c.uv_offset[1])
	var customs := cells.map(func(ci): var o: Vector2 = off.get(int(ci), Vector2.ZERO) - off.get(default_cell, Vector2.ZERO); return Color(o.x, o.y, o.x, o.y))
	var m := ShaderMaterial.new()
	m.shader = load("res://world/storefront_sign.gdshader")
	m.set_shader_parameter("atlas", load(atlas_json.get_base_dir() + "/" + str(aj.atlas)))
	if aj.has("emissive"):
		m.set_shader_parameter("emissive", load(atlas_json.get_base_dir() + "/" + str(aj.emissive)))
	m.set_shader_parameter("is_sign", sign)
	_multimesh(n, path, ts, cat, [0.0, 200.0, 0.0], null, m, customs, node)

# Townhouse doors: each door_N its own MultiMesh with the per-unit colour ratio (linear selected / default).
func _doors(id: String, colors: Array):
	var mask := "res://assets/v2/buildings/townhouse_door_mask.png"
	if server or not _has(mask):
		return
	var def := Color(0.12941176470588237, 0.27450980392156865, 0.23529411764705882).srgb_to_linear()  # catalog default_color_srgb
	var src: Node3D = load(_bld(id)).instantiate()
	for k in colors[0].size():
		var dm: MeshInstance3D = src.find_child("door_%d" % (k + 1), true, false)
		if dm == null:
			continue
		var bm := dm.get_active_material(0) as BaseMaterial3D
		var m := ShaderMaterial.new()
		m.shader = load("res://world/door_tint.gdshader")
		m.set_shader_parameter("albedo_tex", bm.albedo_texture if bm else null)
		m.set_shader_parameter("normal_tex", bm.normal_texture if bm else null)
		m.set_shader_parameter("mask_tex", load(mask))
		var customs := colors.map(func(cs): var sel: Color = cs[k].srgb_to_linear(); return Color(sel.r / def.r, sel.g / def.g, sel.b / def.b))
		_multimesh("door%d_%s" % [k, id], _bld(id), kits[id], "mills", [0.0, 150.0, 0.0], null, m, customs, "door_%d" % (k + 1))
	src.free()

func _kit_tiers(n: String, path: String, ts: Array, cat: String):
	var l1 := path.get_basename() + "_lod1.glb"
	if path.contains("/v2/") and _has(l1):
		_multimesh(n, path, ts, cat, [0.0, KIT_NEAR, 0.0])
		_multimesh("kitlod1_" + n, l1, ts, cat, [KIT_NEAR, RANGE[cat], 0.0])
		_mmi_emissive("kitlod1_" + n + "_", l1.get_basename() + "_emissive.png")
		if not _has(l1.get_basename() + "_emissive.png"):
			_mmi_emissive("kitlod1_" + n + "_", path.get_basename() + "_emissive.png")
	else:
		_multimesh(n, path, ts, cat)
	_mmi_emissive(n + "_", path.get_basename() + "_emissive.png")

func _bld(id: String) -> String:  # Codex v2 mill/house kit under the v1 names when present
	var v2 := "res://assets/v2/buildings/%s.glb" % id
	return v2 if _has(v2) else BLD % id

func _mmi_emissive(prefix: String, em: String):
	if _has(em):
		_em_rules.append([prefix, em])

func _emissive_on(mmi: MultiMeshInstance3D, prefix: String, em: String):
	if not mmi.name.begins_with(prefix):
		return
	var rest: PackedStringArray = mmi.name.trim_prefix(prefix).split("_")
	if rest.size() != 2 or not rest[0].lstrip("-").is_valid_int():  # exact module: not house_x_alt_* for house_x
		return
	if not _em_mats.has(prefix):
		var src := mmi.multimesh.mesh.surface_get_material(0) as BaseMaterial3D
		var mat: BaseMaterial3D = null
		if src:
			mat = src.duplicate()
			mat.set_meta("base_e", src.emission_energy_multiplier if src.emission_enabled else 2.0)  # keep KHR_materials_emissive_strength
			mat.emission_enabled = true
			mat.emission_texture = load(em)
			mat.emission_energy_multiplier = 0.0
			_emissive.append(mat)
		_em_mats[prefix] = mat
	if _em_mats[prefix] == null:
		return
	mmi.set_meta("em", prefix)
	_mm_use[prefix] = _mm_use.get(prefix, 0) + 1
	mmi.material_override = _em_mats[prefix]
	mmi.set_meta("emissive", true)  # its own night windows: no procedural window overlay

# One MultiMesh per module + one shell-box collider per module (awning excluded, per Codex).
func _storefronts():
	var total := 0
	for id in kit:
		var ts: Array = kit[id]
		total += ts.size()
		var size := Vector3(4 if id.begins_with("1w") else 8, 12 if id.ends_with("_3f") else 6, 8)
		var path: String = KIT % id
		if sf_catalog.has(id):  # v2: footprint + roof height from Codex's catalog
			var md: Dictionary = sf_catalog[id]
			size = Vector3(md.footprint_m[0], md.roof_height_m, md.footprint_m[1])
			path = SF2 % id
		var box := BoxShape3D.new()
		box.size = size
		for t in ts:
			_collide(box, t * Transform3D(Basis(), Vector3(0, size.y / 2, 0)))
		if sf_catalog.has(id):
			_kit_tiers("storefront_" + id, path, ts, "buildings")
			_sf_parts(id, path, ts)
		else:
			_multimesh("storefront_" + id, path, ts, "buildings")
	stats.storefronts = total
	stats.kit = kit.keys().map(func(k): return "%s=%d" % [k, kit[k].size()])

# glb from Codex if present (docs/ASSET_SPEC.md path = landmarks.json "model"), else only a near name tag.
# Heroes placed from code until they are data (docs/CHECKPOINT-roads.md hand-off: the landmarks.json lines):
# Paris Mountain's fire tower ruin on a summit: the highest local maximum of the heightmap (higher than every point
# 150 m round it) inside the Paris Mountain State Park polygon (places.json) and within 1.5 km of 34.937 N,
# -82.386 W, searched on a 16 m grid, refined on 2 m; its -Z (the overlook) toward the Liberty Bridge.
var _extra_lms := []
func _extra_landmarks(lms: Array) -> Array:
	var out := []
	var id := "paris_mountain_fire_tower_ruin"
	if lms.any(func(l): return l.id == id) or not _has(LANDMARK_V2 % id):
		return out
	var c := Vector2((-82.386 + 82.40113) * 111320.0 * cos(deg_to_rad(34.84545)), -(34.937 - 34.84545) * 110574.0)
	var pj = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json")) if FileAccess.file_exists("res://data/places.json") else {}
	var rings := []
	for pk in pj.get("parks", []):
		if pk.name == "Paris Mountain State Park":
			rings = pk.rings.map(func(r): return PackedVector2Array(r.map(_v2)))
	var cands := []  # [height, xz]
	for ix in range(-94, 95):
		for iz in range(-94, 95):
			var q := c + Vector2(ix, iz) * 16.0
			if q.distance_to(c) <= 1500.0 and (rings.is_empty() or rings.any(func(r): return Geometry2D.is_point_in_polygon(q, r))):
				cands.append([terrain.height(q.x, q.y), q])
	cands.sort_custom(func(a, b): return a[0] > b[0])
	var top := Vector2.INF
	for e in cands.slice(0, 4000):
		var ok := true
		for k in 24:
			var r: Vector2 = e[1] + Vector2.from_angle(k * TAU / 24.0) * (150.0 if k % 2 == 0 else 75.0)
			ok = ok and terrain.height(r.x, r.y) < e[0]
		if ok:
			top = e[1]
			break
	if top == Vector2.INF:
		top = cands[0][1] if cands else c
	var best := Vector3(top.x, terrain.height(top.x, top.y), top.y)
	for ix in range(-12, 13):
		for iz in range(-12, 13):
			var q := top + Vector2(ix, iz) * 2.0
			var y: float = terrain.height(q.x, q.y)
			if y > best.y:
				best = Vector3(q.x, y, q.y)
	var heading := fposmod(rad_to_deg(atan2(-best.x, best.z)), 360.0)  # bearing from the summit to the Liberty Bridge
	out.append({"id": id, "name": "Paris Mountain Fire Tower (ruin)", "x": snappedf(best.x, 0.1), "z": snappedf(best.z, 0.1),
		"heading_deg": snappedf(heading, 0.1), "model": LANDMARK_V2 % id, "placeholder": false, "summit": true})
	stats.fire_tower_ruin = out[0].merged({"ground_m": snappedf(best.y + terrain.meta.get("ground_m", 0.0), 0.1)})
	return out

func _landmarks():
	for lm in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")) + _extra_lms:
		var node := Node3D.new()
		node.name = lm.id
		node.transform = _lm_xf(lm)
		add_child(node)
		landmarks[lm.id] = node
		if lm.has("span_m"):  # data only, so the server's crowds cross on the deck too
			span_decks.append([node.transform, lm.span_m / 2.0])
		if server or lm.get("hidden"):
			continue  # positions only (reedy_river_falls lives inside falls_park.glb)
		var top := 8.0
		if lm.id == "springer_street_tunnel" and not _has(_model(lm)):
			_tunnel(node)
			continue  # easter egg: no label
		lm.model = _model(lm)
		if ResourceLoader.exists(lm.model):
			var inst: Node3D = load(lm.model).instantiate()
			node.add_child(inst)
			_dress(lm.id, node.transform, inst, lm.model)
			if lm.id == "falls_park":
				_falls_setup(inst)
			if lm.id == "rusty_the_rabbit":
				_rusty_setup(inst)
			if lm.id == "unity_park_splash_pad":
				_jets(inst)
			if lm.id == "springer_street_tunnel":
				_tunnel_glb(node, inst)
			for pair in [["slide_0_top", "slide_0_bottom"], ["slide_1_top", "slide_1_bottom"], ["slide_2_top", "slide_2_bottom"]]:
				var sa: Node3D = inst.find_child(pair[0], true, false)
				var sb: Node3D = inst.find_child(pair[1], true, false)
				if sa and sb:
					slides.append([node.transform * sa.position, node.transform * sb.position])
			var vp: Node3D = inst.find_child("viewpoint", true, false)
			if vp:
				elevators.append([node.transform.origin, node.transform * vp.position])
			if lm.has("span_m"):
				_span(inst, lm.span_m)
			for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
				top = max(top, m.get_aabb().end.y)
			_glb_track(node, [inst] + _lm_lod1(node, inst, lm.model), _lm_load.bind(lm, node))
		else:  # no glb: an area or place (Main Street, Unity Park, Furman Lake, the Cultural Corridor ...): nothing drawn; the
			continue  # map, park plates and banners name it (the old gold box stood in Main St and on the Unity Park trail)
		if not lm.get("placeholder", true) or lm.model.begins_with("res://assets/v2/") and ResourceLoader.exists(lm.model):
			continue  # Codex hero landmarks (and retired entries): no floating name label
		var label := Label3D.new()
		label.text = lm.name
		label.position.y = top + 3
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = 0.012
		label.font_size = 48
		node.add_child(load("res://content/content.gd").floating_tag(label, 30.0))

# A landmark glb streaming back in: the visual setup of _landmarks (its data was kept when it streamed out).
func _lm_load(lm: Dictionary, node: Node3D) -> Array:
	var inst: Node3D = load(lm.model).instantiate()
	node.add_child(inst)
	node.move_child(inst, 0)
	_dress(lm.id, node.transform, inst, lm.model)
	if lm.id == "falls_park":
		_falls_setup(inst)
	if lm.id == "rusty_the_rabbit":
		_rusty_setup(inst)
	if lm.id == "unity_park_splash_pad":
		_jets(inst)
	if lm.id == "springer_street_tunnel" and inst.find_child("mural", true, false):
		inst.find_child("mural", true, false).visible = false
	if lm.has("span_m"):
		_span(inst, lm.span_m)
	return [inst] + _lm_lod1(node, inst, lm.model)

# A v2 landmark with Codex's <id>_lod1.glb (Hyatt, Sirrine, the Lanneau house): LOD0 to FEATURE_NEAR, LOD1 beyond to
# the landmark range, colliders from LOD0 only (as the trail features).
func _lm_lod1(node: Node3D, inst: Node3D, path: String) -> Array:
	var l1 := path.get_basename() + "_lod1.glb"
	if not path.begins_with("res://assets/v2/") or not _has(l1):
		return []
	var i1: Node3D = load(l1).instantiate()
	for b in i1.find_children("*", "CollisionObject3D", true, false):
		b.get_parent().remove_child(b)
		b.free()
	node.add_child(i1)
	node.move_child(i1, 1)
	for n in _dropped.get(node.name, []):
		var d: Node = i1.find_child(n, true, false)
		if d:
			d.get_parent().remove_child(d)
			d.free()
	for h in inst.find_children("*", "Node3D", true, false):  # what LOD0 hides (the Springer tunnel's mural) LOD1 hides
		if not h.visible and i1.find_child(h.name, true, false):
			i1.find_child(h.name, true, false).visible = false
	var far: float = RANGE.landmarks * (0.6 if density < 1.0 else 1.0)
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_end = FEATURE_NEAR
	for m: MeshInstance3D in i1.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_begin = FEATURE_NEAR
		m.visibility_range_end = far
	return [i1]

# Stream a glb node: tracked with its instance(s); unloaded at once if the build focus is already too far.
func _glb_track(node: Node3D, kids: Array, loader: Callable):
	var r := 0.0  # the farthest its meshes draw (landmarks 1.5 km, props 250 m, x0.6 on Low)
	for k: Node in kids:
		_mob_node(k)
		for g: GeometryInstance3D in k.find_children("*", "GeometryInstance3D", true, false):
			r = maxf(r, g.visibility_range_end if g.visibility_range_end > 0.0 else RANGE.landmarks)
	_glbs.append([node, kids, loader, r + tier.hyst])
	_stream_glbs([stream_focus], _glbs.size() - 1, 0.0)

# Load the tracked glbs within their radius (e[3]) of a focus point, free the instances of those beyond it + hyst
# (their emissive materials leave the night list; jets, mists and windsocks drop freed nodes). only: one entry.
func _stream_glbs(focus: Array, only := -1, hyst := -1.0):
	if hyst < 0.0:
		hyst = tier.hyst
	var dirty := false
	for i in (range(_glbs.size()) if only < 0 else [only]):
		var e: Array = _glbs[i]
		var c: Vector3 = e[0].global_position if e[0].is_inside_tree() else e[0].position
		var d := INF
		for p: Vector2 in focus:
			d = minf(d, p.distance_to(Vector2(c.x, c.z)))
		if e[1].is_empty() and d < e[3]:
			_reloading = true
			e[1] = e[2].call()
			_reloading = false
			for k: Node in e[1]:
				_mob_node(k)  # apply_night (every frame) sets the new emissive materials' energy
		elif not e[1].is_empty() and d > e[3] + hyst:
			for k: Node in e[1]:
				for g: GeometryInstance3D in k.find_children("*", "GeometryInstance3D", true, false):
					_emissive.erase(g.material_override)
				k.free()
			e[1] = []
			dirty = true
	if dirty:
		jets = jets.filter(func(j): return is_instance_valid(j))
		mists = mists.filter(func(j): return is_instance_valid(j))
		windsocks = windsocks.filter(func(j): return is_instance_valid(j))
	stats.glbs_loaded = _glbs.filter(func(e): return not e[1].is_empty()).size()

# A Codex landmark's v2 glb (res://assets/v2/landmarks/<id>.glb) wins over landmarks.json "model".
func _model(lm: Dictionary) -> String:
	var v2 := "res://assets/v2/landmarks/%s.glb" % lm.id
	return v2 if _has(v2) else str(lm.get("model", ""))

# Everything a v2 glb brings: its _emissive.png on at night, empties as world anchors, furniture
# proximity boxes (Cafe), light empties (`light`, *_light_*) into the night lamp pool, stadium lights
# as dedicated wide lights.
const FURNITURE = {"picnic_table": Vector3(2.25, 0.71, 1.73), "bike_rack": Vector3(0.766, 0.903, 0.066), "planter": Vector3(1.1, 0.745, 1.5)}
var stadium_lights: Array[OmniLight3D] = []
var pooled_marks := 0  # landmark light empties added to the lamp pool

func _dress(id: String, xf: Transform3D, inst: Node3D, path: String, em := ""):
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		# hero landmarks: 1.5 km (900 m on Low; the title vista is ~0.1 km); props placed as nodes: 250 m
		m.visibility_range_end = (RANGE.props if path.contains("/props/") else RANGE.landmarks) * (0.6 if density < 1.0 else 1.0)
	_night_map(inst, em if em != "" else path.get_basename() + "_emissive.png")
	for e in ([] if _reloading else inst.get_children()):
		if e.get_class() != "Node3D":
			continue
		var at: Vector3 = xf * e.position
		anchors.get_or_add(id, {})[e.name] = at
		var kind: String = e.name.rstrip("0123456789_-")
		if FURNITURE.has(kind):
			var bs := BoxShape3D.new()
			bs.size = FURNITURE[kind]
			_collide(bs, xf * e.transform * Transform3D(Basis(), Vector3(0, bs.size.y / 2, 0)))
		elif e.name.begins_with("stadium_light"):
			var l := OmniLight3D.new()
			l.omni_range = 140.0
			l.light_energy = 6.0
			l.light_color = Color(1.0, 0.96, 0.9)
			l.position = at
			l.visible = false
			l.add_to_group("night_only")
			add_child(l)
			stadium_lights.append(l)
		elif HERO_LIGHTS.has(id) and ("light" in e.name or "lamp" in e.name):
			_hero_light(id, e.name, at, xf)
		elif e.name == "bell" and id == "furman_bell_tower":
			bells.append(at)  # Audio's noon bells: the Furman carillon
		elif (e.name == "light" or e.name.begins_with("light_") or "_light" in e.name) and id != "springer_street_tunnel":
			_pool_mark(at)
			pooled_marks += 1
	for n in _drop_nodes(id, xf):  # (the Hampton water tower if it would stand in the rail corridor)
		var d: Node = inst.find_child(n, true, false)
		if d:
			d.get_parent().remove_child(d)
			d.free()

# Codex's accepted heroes (polish_catalog.json, *_layout.json): engine OmniLights at their light markers instead of
# the shared lamp pool. [marker name (exact) or prefix + "*", range m, energy, colour, group]; "night_only" lights
# follow apply_night, Sirrine's floodlights only on its event nights (sirrine_event()).
const HERO_LIGHTS = {
	"hyatt_regency": [["light", 9.0, 1.2, Color(1.0, 0.8, 0.58), "night_only"], ["canopy_light*", 9.0, 1.2, Color(1.0, 0.8, 0.58), "night_only"],
		["atrium_light", 28.0, 2.4, Color(1.0, 0.85, 0.65), "night_only"]],
	"sirrine_stadium": [["light_*", 115.0, 5.0, Color(1.0, 0.97, 0.92), "sirrine_floods"]],
	"hampton_station": [["light", 18.0, 1.8, Color(1.0, 0.72, 0.42), "night_only"], ["dock_light*", 9.0, 1.1, Color(1.0, 0.8, 0.55), "night_only", "omni", 2]],
	# Furman's bell tower: eight ground uplights washing the tower (spots aimed at its layout light_aim_target), the
	# walk's lamps into the shared lamp pool
	"furman_bell_tower": [["light_*", 30.0, 4.0, Color(1.0, 0.9, 0.74), "night_only", "spot"], ["lamp_*", 0.0, 0.0, Color.WHITE, "", "pool"]],
}
const HERO_AIM = {"furman_bell_tower": Vector3(0, 12, 0)}  # layout light_aim_target_godot_m
var hero_lights := {}  # landmark id -> [OmniLight3D / SpotLight3D], all without shadows
var _hero_n := {}
func _hero_light(id: String, marker: String, at: Vector3, xf: Transform3D):
	for spec in HERO_LIGHTS[id]:
		var nm: String = spec[0]
		if not (marker == nm or nm.ends_with("*") and marker.begins_with(nm.trim_suffix("*"))):
			continue
		var kind: String = spec[5] if spec.size() > 5 else "omni"
		if spec.size() > 6:  # every Nth marker only (perf budget: Hampton's 12 dock downlights -> 6, a little wider)
			_hero_n[id + nm] = _hero_n.get(id + nm, -1) + 1
			if _hero_n[id + nm] % int(spec[6]) != 0:
				return
		if kind == "pool":
			_pool_mark(at)
			pooled_marks += 1
			return
		var l: Light3D
		if kind == "spot":
			var sl := SpotLight3D.new()
			var aim: Vector3 = xf * HERO_AIM.get(id, Vector3(0, 10, 0)) - at
			sl.transform = Transform3D(Basis.looking_at(aim, Vector3.RIGHT if absf(aim.normalized().y) > 0.9 else Vector3.UP), at)
			sl.spot_range = spec[1]
			sl.spot_angle = 24.0
			sl.spot_angle_attenuation = 0.8
			l = sl
		else:
			var ol := OmniLight3D.new()
			ol.position = at
			ol.omni_range = spec[1]
			l = ol
		l.name = "%s_%s" % [id, marker]
		l.light_energy = spec[2]
		l.light_color = spec[3]
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 600.0 if spec[4] == "sirrine_floods" else 160.0
		l.distance_fade_length = 60.0
		l.visible = false
		l.add_to_group(spec[4])
		add_child(l)
		hero_lights.get_or_add(id, []).append(l)
		return

# Sirrine Stadium's floodlights: home football on Friday nights, late August to mid November (Greenville High).
func sirrine_event() -> bool:
	var ev := get_node_or_null("/root/Events")
	if ev == null or not ev.has_method("date"):
		return false
	var d: Dictionary = ev.date()
	var h: float = ev.now_hour()
	return int(d.weekday) == 5 and (int(d.month) in [9, 10] or int(d.month) == 8 and int(d.day) >= 20 or int(d.month) == 11 and int(d.day) <= 15) \
		and h >= 18.0 and h <= 22.5

# glb nodes a landmark leaves out: Hampton Station's relocated water tower (layout "water_tower") when its footprint
# would reach into the rail corridor (world.json "railroads" when the pipeline exports them, else the SRT, the old
# Greenville & Northern line, with a 7.5 m half right-of-way). Decided once per build.
var _dropped := {}
var _rails := []
func _drop_nodes(id: String, xf: Transform3D) -> Array:
	if id != "hampton_station":
		return []
	if not _dropped.has(id):
		var lp := "res://assets/v2/landmarks/%s_layout.json" % id
		var lay: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lp)) if FileAccess.file_exists(lp) else {}
		var wt: Dictionary = lay.get("water_tower", {})
		var out := []
		if wt.has("anchor_godot_m"):
			var a: Array = wt.anchor_godot_m
			var c3: Vector3 = xf * Vector3(a[0], 0, a[2])
			var c := Vector2(c3.x, c3.z)
			var clear := INF
			for line in _rails:
				for i in line.size() - 1:
					clear = minf(clear, c.distance_to(Geometry2D.get_closest_point_to_segment(c, _v2(line[i]), _v2(line[i + 1]))))
			for dx in range(-2, 3):
				for dz in range(-2, 3):
					for sg in seg_grid.get(_cell(c) + Vector2i(dx, dz), []):
						if sg[3]:
							clear = minf(clear, c.distance_to(Geometry2D.get_closest_point_to_segment(c, sg[0], sg[1])))
			var r_tower := 6.0  # the tower's legs and foot blocks (7 m square) + margin
			if clear < r_tower + 7.5:
				out.append(wt.get("node", "water_tower"))
			stats.hampton_water_tower = "%s (%.1f m from the rail / trail corridor centre line)" % ["removed" if out else "kept", clear]
		_dropped[id] = out
	return _dropped[id]

# A glb's night-lit texture (Codex _emissive.png) on its meshes, energy driven by apply_night.
func _night_map(inst: Node3D, em: String):
	if not _has(em):
		return
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		var mat := m.get_active_material(0) as BaseMaterial3D
		if mat:
			mat = mat.duplicate()
			mat.set_meta("base_e", mat.emission_energy_multiplier if mat.emission_enabled else 2.0)  # keep KHR_materials_emissive_strength
			mat.emission_enabled = true
			mat.emission_texture = load(em)
			mat.emission_energy_multiplier = 0.0
			m.material_override = mat
			_emissive.append(mat)

# Heritage TROLLEY STOP signs (Codex vehicles/trolley_stop{,_lod1}.glb, the trolley_* atlas; origin the post base, -Z
# to the road) at the crowd trolley's stops (crowd/trolley.gd stop_points(): [kerb xz 5 m right of the centreline, road
# forward, name]); on Main St's streetscape the sign stands on the real kerb (half width + 0.6 m). LOD0 to 60 m, LOD1 to
# 250 m, the `light` lantern into the lamp pool, night emissive on both, a post collider. Called by main.gd once the
# crowd is set up (docs/CHECKPOINT-roads.md hand-off), since the world builds before the crowd.
const TROLLEY_STOP := "res://assets/v2/vehicles/trolley_stop%s.glb"
var trolley_stops := []  # [Node3D, name]
func place_trolley_stops(trolley: Node) -> void:
	if server or trolley == null or not trolley.has_method("stop_points") or not _has(TROLLEY_STOP % ""):
		return
	for n in trolley_stops:
		if is_instance_valid(n[0]):
			n[0].free()
	trolley_stops.clear()
	var geo = load("res://crowd/geo.gd")
	for sp in trolley.stop_points():
		var f: Vector2 = sp[1].normalized()
		var right: Vector2 = geo.right(f)
		var kerb: Vector2 = sp[0]
		for e in _cw.get(_cell(kerb), []):  # Main St: from the centre line to its kerb
			if e[3] == "main_st":
				var c := Geometry2D.get_closest_point_to_segment(kerb, e[0], e[1])
				if c.distance_to(kerb) < e[2] + 1.0:
					kerb = c + right * (e[2] + 0.6)
					break
		var xf := _facing_xf(kerb, -right)  # sign front (-Z) looks from the kerb to the road
		var node := Node3D.new()
		node.name = "trolley_stop_%s" % str(sp[2]).to_snake_case()
		node.transform = xf
		add_child(node)
		for suf in ["", "_lod1"]:
			var inst: Node3D = load(TROLLEY_STOP % suf).instantiate()
			node.add_child(inst)
			if suf == "":
				_dress(node.name, xf, inst, TROLLEY_STOP % suf, "res://assets/v2/vehicles/trolley_emissive.png")  # anchors + lantern
			else:
				_night_map(inst, "res://assets/v2/vehicles/trolley_emissive.png")
			for m: GeometryInstance3D in inst.find_children("*", "GeometryInstance3D", true, false):
				m.visibility_range_begin = 0.0 if suf == "" else 60.0
				m.visibility_range_end = 60.0 if suf == "" else 250.0
			_mob_node(inst)
		var body := StaticBody3D.new()  # post collider
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.06
		cap.height = 2.9
		cs.shape = cap
		cs.position.y = 1.45
		body.add_child(cs)
		node.add_child(body)
		trolley_stops.append([node, str(sp[2])])
	stats.trolley_stops = trolley_stops.size()

func _pool_mark(h: Vector3):
	var k := Vector2i(floori(h.x / 64.0), floori(h.z / 64.0))
	if not lamp_grid.has(k):
		lamp_grid[k] = PackedVector3Array()
	lamp_grid[k].append(h)

# KGMU (Codex): hangars on the OSM aeroway=hangar footprints, the terminal on the apron edge nearest the
# airport landmark facing the apron, a windsock beside runway 01/19, edge lights every 60 m (white
# along the runways, blue along the taxiways) as MultiMeshes whose `light` points join the lamp pool,
# and a spare plane parking spot in the hangar nearest the apron.
const KGMU_PARTS = "res://assets/v2/landmarks/kgmu_%s.glb"
var hangar_parking: Array[Transform3D] = []
var windsocks: Array[Node3D] = []
var wind_dir := 0.0   # rad, wandering slowly
var kgmu_counts := {}

func _kgmu(w: Dictionary):
	var c: Vector2 = landmarks_xz.get("kgmu_downtown_airport", Vector2.INF)
	if c == Vector2.INF or not _has(KGMU_PARTS % "hangar"):
		return
	var rw: Array = w.get("runways", []).filter(func(r): return r.ref == "01/19")
	var runway: Array = rw[0].pts if rw else []
	var toward_runway := func(p: Vector2) -> Vector2:
		var best := Vector2.ZERO
		var bd := INF
		for i in runway.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, _v2(runway[i]), _v2(runway[i + 1]))
			if q.distance_to(p) < bd:
				bd = q.distance_to(p)
				best = (q - p).normalized()
		return best
	var parts := []  # [kind, Transform3D]
	for b in w.get("aeroway_buildings", []):
		var pts := PackedVector2Array(b.pts.map(_v2))
		var cen := _centroid(b.pts)
		if cen.distance_to(c) > 2000.0 or b.kind != "hangar":
			continue
		var e := Vector2.RIGHT
		var longest := 0.0
		for i in pts.size():
			var d := pts[(i + 1) % pts.size()] - pts[i]
			if d.length() > longest:
				longest = d.length()
				e = d.normalized()
		var f: Vector2 = toward_runway.call(cen)  # doors toward the runway, snapped to the footprint axes
		var axes := [e, -e, e.orthogonal(), -e.orthogonal()]
		axes.sort_custom(func(x, y): return x.dot(f) > y.dot(f))
		parts.append(["hangar_large" if longest > 30.0 and _has(KGMU_PARTS % "hangar_large") else "hangar", _front_xf(cen, axes[0])])
	var aprons: Array = w.get("aprons", [])
	if aprons:
		aprons.sort_custom(func(x, y): return _centroid(x).distance_to(c) < _centroid(y).distance_to(c))
		var ap := PackedVector2Array(aprons[0].map(_v2))
		var ac := _centroid(aprons[0])
		var edge := ap[0]
		for q in ap:
			edge = q if q.distance_to(c) < edge.distance_to(c) else edge
		var face := (ac - edge).normalized()
		var txf := _front_xf(edge - face * 14.0, face)  # fallback: on the apron edge
		var tbest := 600.0
		for b in w.buildings:  # the county footprint nearest the apron centroid, 500..3000 m2
			if b.get("src") != "county" or _v2(b.pts[0]).distance_to(ac) > 700:
				continue
			var bp := PackedVector2Array(b.pts.map(_v2))
			var ba := _area(bp)
			var bc := _centroid(b.pts)
			if ba >= 500 and ba <= 3000 and bc.distance_to(ac) < tbest and not Geometry2D.is_point_in_polygon(bc, ap):
				tbest = bc.distance_to(ac)
				var le := Vector2.RIGHT
				var ll := 0.0
				for i in bp.size():
					var dd := bp[(i + 1) % bp.size()] - bp[i]
					if dd.length() > ll:
						ll = dd.length()
						le = dd.normalized()
				var axes := [le, -le, le.orthogonal(), -le.orthogonal()]
				var tf := (ac - bc).normalized()
				axes.sort_custom(func(x, y): return x.dot(tf) > y.dot(tf))
				txf = _front_xf(bc, axes[0])
				kgmu_counts.terminal_footprint_m2 = snappedf(ba, 1)
		parts.append(["terminal", txf])
		if runway:
			var mid := (_v2(runway[0]) + _v2(runway[-1])) / 2
			var n := (_v2(runway[-1]) - _v2(runway[0])).orthogonal().normalized()
			n = n if n.dot(ac - mid) > 0 else -n
			parts.append(["windsock", _front_xf(mid + n * 70.0, n)])
	for i in parts.size():
		var kind: String = parts[i][0]
		var path: String = "res://assets/v2/props/airport_windsock.glb" if kind == "windsock" else KGMU_PARTS % kind
		if not _has(path):
			continue
		var rect := Rect2(-12.5, -12, 25, 24) if kind == "hangar" else (Rect2(-20, -18, 40, 36) if kind == "hangar_large" else (Rect2(-19, -13, 38, 26) if kind == "terminal" else Rect2(-1, -1, 2, 2)))
		lm_rects.append([parts[i][1], rect])
		kgmu_counts[kind] = kgmu_counts.get(kind, 0) + 1
		if server:
			continue
		var node := Node3D.new()
		node.name = "kgmu_%s_%d" % [kind, i]
		node.transform = parts[i][1]
		add_child(node)
		var inst: Node3D = load(path).instantiate()
		node.add_child(inst)
		_dress(node.name, node.transform, inst, path)
		if kind == "windsock":
			windsocks.append(inst)
		var pp: Node3D = inst.find_child("plane_parking", true, false)
		if pp:
			hangar_parking.append(node.transform * Transform3D(Basis(), pp.position))
		_glb_track(node, [inst], func():
			var i2: Node3D = load(path).instantiate()
			node.add_child(i2)
			_dress(node.name, node.transform, i2, path)
			if kind == "windsock":
				windsocks.append(i2)
			return [i2])
	if aprons:  # nearest hangar to the apron first (the spare plane goes there)
		var ac2 := _centroid(aprons[0])
		hangar_parking.sort_custom(func(x, y): return Vector2(x.origin.x, x.origin.z).distance_to(ac2) < Vector2(y.origin.x, y.origin.z).distance_to(ac2))
	for line_set in [["runway_edge_light", w.get("runways", []).map(func(r): return [r.pts, r.width / 2 + 1.5])], ["taxiway_edge_light", w.get("taxiways", []).map(func(t): return [t, 6.0])]]:
		for e in line_set[1]:
			if e[0].is_empty() or _v2(e[0][0]).distance_to(c) > 2500.0:
				continue
			_along([e[0]], 60.0, func(p, nrm):
				for side in [-1, 1]:
					var q: Vector2 = p + nrm * e[1] * side
					props.get_or_add(line_set[0], []).append(_facing_xf(q, nrm * side)))
	kgmu_counts.edge_lights = props.get("runway_edge_light", []).size() + props.get("taxiway_edge_light", []).size()

# Stretch a bridge along its span (local X) to the OSM way length; Y/Z stay 1. Colliders are rebuilt
# with scaled faces instead of scaling the physics node (non-uniform physics scale is unsupported).
func _span(inst: Node3D, span: float):
	var r := AABB()
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		r = r.merge(m.get_aabb()) if r.size != Vector3.ZERO else m.get_aabb()
	var sx := span / r.size.x
	if not _reloading:
		stats.get_or_add("spans", []).append("%s x%.3f" % [inst.name, sx])
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		m.scale.x *= sx
		m.position.x *= sx
	for cs: CollisionShape3D in inst.find_children("*", "CollisionShape3D", true, false):
		if cs.shape is ConcavePolygonShape3D:
			var faces: PackedVector3Array = cs.shape.get_faces()
			for i in faces.size():
				faces[i].x *= sx
			var s2 := ConcavePolygonShape3D.new()
			s2.set_faces(faces)
			cs.shape = s2

# Falls Park: the Reedy water shader on its `water` mesh (no collider); terrain-colonly is the walkable
# collider already (v1's trimesh from the visual terrain is not needed any more).
func _falls_setup(inst: Node3D):
	var water: MeshInstance3D = inst.find_child("water", true, false)
	if water:
		var wm := ShaderMaterial.new()  # flow + depth colour + refraction + the foam cell
		wm.shader = load("res://world/falls_water.gdshader")
		wm.set_shader_parameter("ripples", _water_mat().get_shader_parameter("ripples"))
		wm.set_shader_parameter("flow_dir", (falls.basis * Vector3.FORWARD) if falls != null else Vector3.FORWARD)
		var foam := "res://assets/v2/landmarks/falls_park_foam.png"
		if _has(foam):
			wm.set_shader_parameter("foam_tex", load(foam))
			wm.set_shader_parameter("use_foam", true)
		_emissive.erase(water.material_override)  # _dress's night copy: replaced here, not drawn
		water.material_override = wm
		var uvs: PackedVector2Array = water.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		stats.falls_foam_verts = Array(uvs).filter(func(u): return floori(u.x * 4.0) == 0 and floori(u.y * 4.0) == 3).size()
	stats.falls_water_found = water != null
	var ww: MeshInstance3D = inst.find_child("whitewater", true, false)
	if ww:
		var src := ww.get_active_material(0) as BaseMaterial3D
		var m := ShaderMaterial.new()
		m.shader = load("res://world/whitewater.gdshader")
		if src:
			m.set_shader_parameter("albedo_tex", src.albedo_texture)
			m.set_shader_parameter("normal_tex", src.normal_texture)
			m.set_shader_parameter("orm_tex", src.roughness_texture)
		_emissive.erase(ww.material_override)
		ww.material_override = m
	stats.falls_whitewater = ww != null
	mists.clear()
	var pm := ParticleProcessMaterial.new()  # soft mist rising off the plunge (world/spray.gdshader puffs)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.6
	pm.gravity = Vector3(0, 0.05, 0)
	pm.damping_min = 0.2
	pm.damping_max = 0.4
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.8
	pm.scale_min = 0.9
	pm.scale_max = 1.6
	var quad := QuadMesh.new()
	quad.size = Vector2(2.2, 2.2)
	var qm := ShaderMaterial.new()
	qm.shader = load("res://world/spray.gdshader")
	quad.material = qm
	for e in inst.find_children("mist_*", "Node3D", true, false):
		var p := GPUParticles3D.new()
		p.name = "mist"
		p.amount = 6
		p.lifetime = 3.0
		p.process_material = pm
		p.draw_pass_1 = quad
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_range_end = 250.0
		p.emitting = true
		e.add_child(p)
		mists.append(p)

# Splash pad: hide Codex's static `water_jets` fallback; one small GPUParticles3D fountain per jet_NN anchor.
func _jets(inst: Node3D):
	var fallback: Node3D = inst.find_child("water_jets", true, false)
	if fallback:
		fallback.visible = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 6.0
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 5.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = 0.6
	var drop := SphereMesh.new()
	drop.radius = 0.035
	drop.height = 0.07
	drop.radial_segments = 6
	drop.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.8, 0.9, 1.0, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.05
	drop.material = m
	for a in inst.find_children("jet_*", "Node3D", true, false):
		var p := GPUParticles3D.new()
		p.name = "fountain"
		p.amount = 24
		p.lifetime = 1.0
		p.process_material = pm
		p.draw_pass_1 = drop
		p.visibility_range_end = 150.0
		a.add_child(p)
		jets.append(p)

func _process(dt):
	if Engine.is_editor_hint():
		return
	_stream_t -= dt
	if _stream_t <= 0.0:
		_stream_t = 0.25
		stream(_focus())
	# windsock (Codex re-export): the sock hangs under `wind_axis`, which swivels on its local Y toward a wind
	# direction that wanders ~0.1 rad/s; the pole stays put. Older exports without children: the whole model.
	wind_dir += sin(Time.get_ticks_msec() * 0.00007) * 0.1 * dt
	for ws in windsocks:
		var ax: Node3D = ws.find_child("wind_axis", true, false)
		var target: Node3D = ax if ax and ax.get_child_count() > 0 else ws
		var local := wind_dir - ws.global_rotation.y if target == ax else wind_dir
		target.rotation.y = lerp_angle(target.rotation.y, local, clampf(dt * 0.5, 0.0, 1.0))
	_wet(dt)
	if jets.is_empty():
		return
	_jet_t = fmod(_jet_t + dt, JET_ON + JET_OFF)
	var on := _jet_t < JET_ON
	if jets[0].emitting != on:
		for j in jets:
			j.emitting = on

# Weather wetness (weather/): roads, runway, sidewalks, trail and shoulders darken to 65% and turn glossy.
# Snow: the terrain's grass / forest floor / dirt tints go toward a light dusting (foliage shaders read
# the weather_snow global themselves).
var _wet_t := 0.0
var _wet_last := -1.0
var _snow_last := -1.0
var _season_grass := Color("#6E8A3A")
func _terrain_snow(snow: float):
	if terrain and terrain.t3d and terrain.t3d.assets:
		terrain.apply_season(season if season != "" else "fall", snow)
	if _berm_mat:  # the embankment's grass follows the terrain's lawn
		_berm_mat.albedo_color = terrain.tint(0, season if season != "" else "fall", snow)

func _wet(dt: float):
	_wet_t -= dt
	var wx := get_node_or_null("/root/Weather")
	if _wet_t > 0.0 or wx == null:
		return
	_wet_t = 1.0
	if absf(float(wx.snow) - _snow_last) >= 0.02:
		_snow_last = float(wx.snow)
		_terrain_snow(_snow_last)
	var w := float(wx.wetness)
	if absf(w - _wet_last) < 0.02:
		return
	_wet_last = w
	var surf: Array = [_mats.get([COL.road, false]), _mats.get([COL.runway, false])] + _surfs.values()
	for m in surf:
		if m is BaseMaterial3D:
			if not m.has_meta("dry"):
				m.set_meta("dry", [m.albedo_color, m.roughness])
			var dry: Array = m.get_meta("dry")
			m.albedo_color = dry[0] * lerpf(1.0, 0.65, w)
			m.roughness = lerpf(dry[1], 0.08, w)

# Rusty: plinth-colonly from the glb is walkable; the sculpture gets a simple capsule on top of it.
func _rusty_setup(inst: Node3D):
	var top := 0.0
	for cs: CollisionShape3D in inst.find_children("*", "CollisionShape3D", true, false):
		for v in cs.shape.get_faces():
			top = maxf(top, v.y)
	var body := StaticBody3D.new()
	body.name = "sculpture_collider"
	var cs := CollisionShape3D.new()
	cs.shape = CapsuleShape3D.new()
	cs.shape.radius = 0.7
	cs.shape.height = maxf(1.5, 3.7 - top)
	cs.position.y = top + cs.shape.height / 2
	body.add_child(cs)
	inst.add_child(body)
	stats.rusty_plinth_top = top

# Springer St tunnel: 40 m along the landmark's Z axis (heading faces S Church St, 9 m away, so the
# tunnel runs under it). Walls + ceiling with colliders, open ends, trail floor, hidden coin at center.
# ponytail: the world is flat, so Church St's ribbon passes through the ceiling; add terrain height to fix.
func _tunnel(node: Node3D):
	var body := StaticBody3D.new()
	node.add_child(body)
	for part in [[Vector3(0.5, 4, 40), Vector3(-3, 2, 0)], [Vector3(0.5, 4, 40), Vector3(3, 2, 0)], [Vector3(6.5, 0.5, 40), Vector3(0, 4.25, 0)]]:
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		m.mesh.size = part[0]
		m.position = part[1]
		m.material_override = _mat(Color("#ADAFA7"))
		node.add_child(m)
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		cs.shape.size = part[0]
		cs.position = part[1]
		body.add_child(cs)
	var floor := MeshInstance3D.new()
	floor.mesh = PlaneMesh.new()
	floor.mesh.size = Vector2(5.5, 40)
	floor.position.y = 0.09
	floor.material_override = _mat(COL.trail)
	node.add_child(floor)
	_tunnel_coin(node)

# The hidden stash (main.gd: World/springer_street_tunnel/pickup, spun and hidden once found).
# Springer St road embankment (round N): South Church St crosses the Codex tunnel (roof 3.76 m over the floor) on an
# earth berm with grass, in the tunnel's yaw frame (x along Church St, z along the tunnel, origin mid-floor):
#   crest y = top - GRADE * (|x| - XF), top = roof + cover at |z| = ZT (both carriageways and their sidewalks);
#   side slopes 1:1 beyond ZT; over the tube (|x| < BAND) the berm stays on the roof out to the portal headwalls
#   (z = +-PORTAL) and falls 1:1 sideways from it; the trail's approach cut (|x| < WING past the portals, cut to the
#   floor by tools/osm tunnel_cut) is held by concrete wing walls, and the berm edge at each portal by a headwall
#   strip. Surface = max(terrain, berm): roads, sidewalks, lamps and grass drape on it (_at); the tunnel floor is
#   `under` it (trail ribbons, crowd trail walkers). Mesh + trimesh collider in the tunnel's tile; grass clusters on the slopes.
const BERM = {"zt": 15.2, "roof": 3.76, "cover": 0.45, "xf": 12.0, "grade": 0.06, "k": 1.0, "band": 6.45, "wing": 9.0, "portal": 20.2, "zmax": 30.0, "xmax": 90.0}
var berm := {}           # "xf" tunnel yaw frame (origin mid-floor), "inv", "slope" floor rise per m of +z, "top" crest y
var _berm_rect := Rect2()  # world AABB of the berm frame (fast reject for _at)
var _berm_mat: StandardMaterial3D
var _berm_grass := []  # [ground id, Transform3D]: joins `nature` after the scatter (so it follows the scatter's instances)

func berm_y(xz: Vector2, under := false) -> float:  # embankment surface y, -INF off it
	if berm.is_empty():
		return -INF
	var l: Vector3 = berm.inv * Vector3(xz.x, 0.0, xz.y)
	var ax := absf(l.x)
	var az := absf(l.z)
	if ax > BERM.xmax or az > BERM.zmax or (ax < BERM.wing and az > BERM.portal) or (under and ax < BERM.band and az <= BERM.portal):
		return -INF
	return _berm_s(l.x, l.z)

func in_tunnel(p: Vector2) -> bool:
	if berm.is_empty():
		return false
	var l: Vector3 = berm.inv * Vector3(p.x, 0.0, p.y)
	return absf(l.x) < BERM.band and absf(l.z) < BERM.portal

func _berm_s(x: float, z: float) -> float:
	var ax := absf(x)
	var az := absf(z)
	var side: float = berm.top - BERM.grade * maxf(0.0, ax - BERM.xf) - BERM.k * maxf(0.0, az - BERM.zt)
	if az > BERM.portal:
		return side
	return maxf(side, berm.xf.origin.y + berm.slope * z + BERM.roof + 0.04 - BERM.k * maxf(0.0, ax - BERM.band))

func _berm(lm: Dictionary):
	var xf := _lm_xf(lm)
	var fl: Array = lm.get("floor_m", [])
	var slope: float = (fl[1] - fl[0]) / 40.0 if fl.size() == 2 else (xf * Vector3(0, 0, 1)).y - xf.origin.y
	var yaw := Transform3D(Basis(Vector3.UP, deg_to_rad(-lm.heading_deg)), xf.origin)
	berm = {"xf": yaw, "inv": yaw.affine_inverse(), "slope": slope, "top": xf.origin.y + absf(slope) * BERM.zt + BERM.roof + BERM.cover}
	_berm_rect = Rect2(Vector2(xf.origin.x, xf.origin.z), Vector2.ZERO)
	for c in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
		var w3: Vector3 = yaw * (c * Vector3(BERM.xmax, 0, BERM.zmax))
		_berm_rect = _berm_rect.expand(Vector2(w3.x, w3.z))
	var xs := []
	for x in range(-int(BERM.xmax), int(BERM.xmax) + 1, 2):
		xs.append(float(x))
	xs.append_array([-BERM.wing, BERM.wing, -BERM.band, BERM.band])
	xs.sort()
	var zs := []
	for z in range(-int(BERM.zmax), int(BERM.zmax) + 1, 2):
		zs.append(float(z))
	zs.append_array([-BERM.zt, BERM.zt, -BERM.portal, BERM.portal])
	zs.sort()
	var o: Vector3 = yaw.origin
	var gy := func(x: float, z: float) -> Vector3:  # berm vertex (relative to o) and whether it is above the ground
		var w3: Vector3 = yaw * Vector3(x, 0, z)
		var t: float = terrain.height(w3.x, w3.z)
		var y := _berm_s(x, z)
		return Vector3(w3.x - o.x, maxf(y, t - 0.1) - o.y, w3.z - o.z)
	var grass := StandardMaterial3D.new()  # the terrain's grass look, world triplanar like Terrain3D's uv_scale 0.1
	var gt: Array = terrain._noise_tex(terrain.MATS[0][0], terrain.MATS[0][1], terrain.MATS[0][2], 0)
	grass.albedo_texture = gt[0]
	grass.normal_enabled = true
	grass.normal_texture = gt[1]
	grass.uv1_triplanar = true
	grass.uv1_world_triplanar = true
	grass.uv1_scale = Vector3.ONE * 0.1
	grass.roughness = 0.95
	grass.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass.albedo_color = terrain.tint(0, season if season != "" else "fall")
	_berm_mat = grass
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var cells := 0
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var x0: float = xs[i]
			var x1: float = xs[i + 1]
			var z0: float = zs[j]
			var z1: float = zs[j + 1]
			if x1 - x0 < 0.01 or z1 - z0 < 0.01 or (absf((x0 + x1) / 2) < BERM.wing and absf((z0 + z1) / 2) > BERM.portal):
				continue  # the trail's approach cut
			var q := [[x0, z0], [x1, z0], [x1, z1], [x0, z1]]
			var above := false
			for c in q:
				var w3: Vector3 = yaw * Vector3(c[0], 0, c[1])
				above = above or _berm_s(c[0], c[1]) > terrain.height(w3.x, w3.z) + 0.02
			if not above:
				continue
			cells += 1
			var v: Array = q.map(func(c): return gy.call(c[0], c[1]))
			var n: Vector3 = (v[3] - v[0]).cross(v[1] - v[0]).normalized()  # (z x x) = up for a flat cell
			for k in [0, 1, 2, 0, 2, 3]:  # clockwise seen from above = Godot front face
				st.set_normal(n if n.y > 0 else -n)
				st.add_vertex(v[k])
				faces.append(v[k])
			var cx := (x0 + x1) / 2
			var cz := (z0 + z1) / 2
			if not server and absf(cz) > BERM.zt + 0.3 and rng.randf() < 0.55:  # grass clusters on the slopes
				var gid: String = GROUND[rng.randi() % 3]
				var gw: Vector3 = yaw * Vector3(cx + rng.randf_range(-0.8, 0.8), 0, cz + rng.randf_range(-0.8, 0.8))
				if _has(FOLIAGE % gid) and _berm_s(cx, cz) > terrain.height(gw.x, gw.z) + 0.3:
					_berm_grass.append([gid, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.2)),
						Vector3(gw.x, _berm_s(cx, cz) - 0.05, gw.z))])
					stats.berm_grass = stats.get("berm_grass", 0) + 1
	# retaining walls: the berm's edge at each portal headwall (|x| < WING) and the wing walls along the approach cut
	var wall := SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var walls := 0
	var quad := func(a: Vector3, b: Vector3, ya0: float, ya1: float, yb0: float, yb1: float, n: Vector3):
		var u := a.distance_to(b)
		for e in [[a, ya0, 0.0, 0.0], [b, yb0, u, 0.0], [b, yb1, u, yb1 - yb0], [a, ya0, 0.0, 0.0], [b, yb1, u, yb1 - yb0], [a, ya1, 0.0, ya1 - ya0]]:
			wall.set_normal(n)
			wall.set_uv(Vector2(e[2], e[3] / 1.5))  # concrete_sidewalk: U 4 m, V 1.5 m repeats (uv scale 0.25 / 0.375)
			var pv := Vector3(e[0].x, e[1], e[0].z)
			wall.add_vertex(pv)
			faces.append(pv)
	var base := func(x: float, z: float) -> float:
		var w3: Vector3 = yaw * Vector3(x, 0, z)
		return (yaw.origin.y + slope * z + 3.45 if absf(x) < BERM.band and absf(z) <= BERM.portal + 0.01 else terrain.height(w3.x, w3.z)) - o.y
	for sz in [-1.0, 1.0]:
		var z: float = sz * BERM.portal
		for i in xs.size() - 1:
			var x0: float = xs[i]
			var x1: float = xs[i + 1]
			if x1 - x0 < 0.01 or absf((x0 + x1) / 2) > BERM.wing:
				continue
			var y0: float = _berm_s(x0, z) - o.y
			var y1: float = _berm_s(x1, z) - o.y
			var b0: float = base.call(x0, z)
			var b1: float = base.call(x1, z)
			if y0 > b0 + 0.02 or y1 > b1 + 0.02:
				quad.call(yaw * Vector3(x0, 0, z) - o, yaw * Vector3(x1, 0, z) - o, b0, maxf(y0, b0), b1, maxf(y1, b1), yaw.basis * Vector3(0, 0, sz))
				walls += 1
		for sx in [-1.0, 1.0]:  # wing walls face into the cut
			for j in zs.size() - 1:
				var za: float = zs[j]
				var zb: float = zs[j + 1]
				if zb - za < 0.01 or absf((za + zb) / 2) < BERM.portal or signf(za + zb) != sz:
					continue
				var x: float = sx * BERM.wing
				var ya: float = _berm_s(x, za) - o.y
				var yb: float = _berm_s(x, zb) - o.y
				var ba: float = base.call(x, za)
				var bb: float = base.call(x, zb)
				if ya > ba + 0.02 or yb > bb + 0.02:
					quad.call(yaw * Vector3(x, 0, za) - o, yaw * Vector3(x, 0, zb) - o, ba, maxf(ya, ba), bb, maxf(yb, bb), yaw.basis * Vector3(-sx, 0, 0))
					walls += 1
	stats.berm = "%d cells, %d wall quads, top %.2f m over the mid floor" % [cells, walls, berm.top - o.y]
	var cs := ConcavePolygonShape3D.new()
	cs.backface_collision = true
	cs.set_faces(faces)
	_collide(cs, Transform3D(Basis(), o))
	if server:
		return
	for e in [[st, grass, "berm_springer"], [wall, null, "berm_springer_walls"]]:
		var mesh: Mesh = e[0].commit()
		var wm: Material = e[1]
		if wm == null:
			wm = (_surf("sidewalk") as Material).duplicate() if SURF.has("sidewalk") else _mat(COL.road)
			if wm is BaseMaterial3D:
				wm.cull_mode = BaseMaterial3D.CULL_DISABLED
		var nm: String = e[2]
		_defer(_tkey(Vector2(o.x, o.z)), func():
			var m := MeshInstance3D.new()
			m.name = nm
			m.mesh = mesh
			m.material_override = wm
			m.position = o
			m.visibility_range_end = RANGE.roads
			_tile(_tkey(Vector2(o.x, o.z))).add_child(m))

func _tunnel_coin(node: Node3D):
	var coin := MeshInstance3D.new()
	coin.name = "pickup"
	coin.mesh = CylinderMesh.new()
	coin.mesh.top_radius = 0.4
	coin.mesh.bottom_radius = 0.4
	coin.mesh.height = 0.08
	coin.rotation.x = PI / 2
	coin.position.y = 1.0
	coin.material_override = _mat(Color("#DFA63D"))
	node.add_child(coin)

# Codex flat-lintel portal (0107/0110, the Haynie-Sirrine plan photo): plain concrete, so the optional community
# mural stays hidden; the fixtures read as lit day and night via five warm-white lights at every other light_*
# marker (kept out of the night lamp pool); the hidden stash floats mid-tunnel.
func _tunnel_glb(node: Node3D, inst: Node3D):
	var mural: Node3D = inst.find_child("mural", true, false)
	if mural:
		mural.visible = false
	for k in [4, 12, 20, 28, 36]:
		var mk: Node3D = inst.find_child("light_%d" % k, true, false)
		if mk == null:
			continue
		var l := OmniLight3D.new()
		l.position = mk.position + Vector3.DOWN * 0.2
		l.omni_range = 7.0
		l.light_energy = 0.9
		l.light_color = Color(1.0, 0.94, 0.84)
		l.distance_fade_enabled = true
		l.distance_fade_begin = 60.0
		l.distance_fade_length = 20.0
		node.add_child(l)
	_tunnel_coin(node)

# --- trail features (Codex trail group 3: 0110) -------------------------------------------------

const LANDMARK_V2 = "res://assets/v2/landmarks/%s.glb"
const TRISHAW = "res://assets/v2/vehicles/trishaw.glb"
const FEATURE_NEAR = 150.0  # trail features: LOD0 inside, Codex _lod1 beyond (out to the landmark range)
const BRIDGE_SKIP = ["liberty_bridge", "falls_park", "unity_park_bridge", "unity_park_bridge_west"]  # own bridges there
const TRAILHEADS = [["unity_park", "Unity Park"], ["swamp_rabbit_cafe", "Swamp Rabbit Cafe"], ["travelers_rest_main_st", "Travelers Rest"],
	["furman_lake", "Furman"], ["hampton_station", "Hampton Station"], ["park:Cancer Survivors Park", "Falls Park"],
	["park:Cleveland Park", "Cleveland Park"], ["park:Linky Stone Park", "Linky Stone Park"],
	["park:Lake Conestee Nature Park (North Area)", "Lake Conestee"], ["park:Mayberry Park", "Mayberry Park"], ["park:Legacy Park", "Legacy Park"]]

# SRT water crossings (river centre lines; the river ribbon is 14 m plus 3 m banks): a Codex through-truss centred on
# each crossing, 30 m when the trail crosses near square, 60 m when it meets the river at a shallow angle. The deck
# (span along local X, surface Y 0.2) runs from the trail ribbon height at one end to the other. Called before the
# ribbons, which leave the trail out under the decks.
func _find_bridges(w: Dictionary):
	if not _has(LANDMARK_V2 % "srt_truss_bridge_30m"):
		return
	var grid := {}
	for r in w.river:
		for i in r.size() - 1:
			var a := _v2(r[i])
			var b := _v2(r[i + 1])
			var lo := _tkey(Vector2(minf(a.x, b.x), minf(a.y, b.y)), 64.0)
			var hi := _tkey(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)), 64.0)
			for x in range(lo.x, hi.x + 1):
				for y in range(lo.y, hi.y + 1):
					grid.get_or_add(Vector2i(x, y), []).append([a, b])
	for idx in w.get("srt", []):
		var line: Array = w.trail[idx]
		for i in line.size() - 1:
			var a := _v2(line[i])
			var b := _v2(line[i + 1])
			var lo := _tkey(Vector2(minf(a.x, b.x), minf(a.y, b.y)), 64.0)
			var hi := _tkey(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)), 64.0)
			for x in range(lo.x, hi.x + 1):
				for y in range(lo.y, hi.y + 1):
					for rs in grid.get(Vector2i(x, y), []):
						var hit = Geometry2D.segment_intersects_segment(a, b, rs[0], rs[1])
						if hit == null or _in_falls(hit) or trail_bridges.any(func(e): return e[4].distance_to(hit) < 40.0) \
								or BRIDGE_SKIP.any(func(id): return landmarks_xz.get(id, Vector2.INF).distance_to(hit) < 90.0):
							continue
						var t := (b - a).normalized()
						var sn := absf(t.cross((rs[1] - rs[0]).normalized()))
						var span := 30.0 if 20.0 / maxf(sn, 0.2) <= 28.0 else 60.0
						var e0: Vector2 = hit - t * span / 2
						var e1: Vector2 = hit + t * span / 2
						var y0: float = terrain.height(e0.x, e0.y) + Y.trail
						var y1: float = terrain.height(e1.x, e1.y) + Y.trail
						var ax := Vector3(e1.x - e0.x, y1 - y0, e1.y - e0.y).normalized()
						var az := ax.cross(Vector3.UP).normalized()
						var ay := az.cross(ax)
						trail_bridges.append([Transform3D(Basis(ax, ay, az), Vector3(hit.x, (y0 + y1) / 2, hit.y) - ay * 0.2), span, y0, y1, hit, t])
						var hw := t.orthogonal() * 2.4
						_index_poly(PackedVector2Array([e0 - hw, e1 - hw, e1 + hw, e0 + hw]))  # no trees or lamps on the deck
	stats.trail_bridges = trail_bridges.map(func(e): return "%dm@(%d,%d)" % [e[1], e[4].x, e[4].y])

func _on_bridge(p: Vector2, lateral := 3.5) -> int:  # index into trail_bridges, -1 if p is not on one
	for i in trail_bridges.size():
		var b: Array = trail_bridges[i]
		var d: Vector2 = p - b[4]
		if absf(d.dot(b[5])) < b[1] / 2 + 0.5 and absf(d.dot(b[5].orthogonal())) < lateral:
			return i
	return -1

# Ground-equivalent height of an SRT truss deck (a Unity Park bridge deck, the Springer St embankment) under xz (deck surface - Y.trail, like the draped trail), else -INF.
# main.ground() takes the higher of this and the terrain, so NPCs and teleports cross on the deck.
func deck_y(xz: Vector2, under := false) -> float:
	var i := _on_bridge(xz, 2.1)
	if i < 0:
		if _berm_rect.has_point(xz):  # the Springer St embankment (under: a trail walker in the tunnel below it)
			return berm_y(xz, under)
		for sd: Array in span_decks:  # Unity Park bridges: 4 m deck, crown at the origin, ends 0.35 m lower (Codex deck-col)
			var l: Vector3 = sd[0].affine_inverse() * Vector3(xz.x, 0.0, xz.y)
			if absf(l.x) <= sd[1] and absf(l.z) < 1.9:
				return sd[0].origin.y - 0.35 * pow(l.x / sd[1], 2.0) - Y.trail
		return -INF
	var b: Array = trail_bridges[i]
	var u := clampf((xz - b[4]).dot(b[5]) / b[1] + 0.5, 0.0, 1.0)
	return lerpf(b[2], b[3], u) - Y.trail

# The bollard gates at trail / road crossings were removed (Bennett, 2026-09-25: they do not exist on the real SRT;
# props/trail_gate_bollards.glb stays unused). trail_gates stays empty; crowd.gd asks gate_dist (INF).
func gate_dist(p: Vector2) -> float:  # metres to the nearest trail gate (INF beyond ~32 m)
	var k := Vector2i(floori(p.x / 32.0), floori(p.y / 32.0))
	var d := INF
	for x in 3:
		for y in 3:
			for g: Vector2 in trail_gates.get(k + Vector2i(x - 1, y - 1), []):
				d = minf(d, p.distance_to(g))
	return d

# A trailhead kiosk beside the SRT at each real trailhead, on the trailhead's side, map board facing the trail.
# F at its read point opens the map centred there (main.gd).
func _kiosks(w: Dictionary):
	if not _has("res://assets/v2/props/trailhead_kiosk.glb"):
		return
	for th in TRAILHEADS:
		var c: Vector2 = landmarks_xz.get(th[0], Vector2.INF)
		for pk in parks_zones:
			if th[0] == "park:" + pk.name:
				c = Vector2(pk.c[0], pk.c[1])
		if c == Vector2.INF:
			continue
		var best := 400.0
		var at := Vector2.INF
		var dir := Vector2.RIGHT
		for idx in w.get("srt", []):
			var line: Array = w.trail[idx]
			for i in line.size() - 1:
				var a := _v2(line[i])
				var b := _v2(line[i + 1])
				var q := Geometry2D.get_closest_point_to_segment(c, a, b)
				if q.distance_to(c) < best and not _in_falls(q) and _on_bridge(q) < 0:
					best = q.distance_to(c)
					at = q
					dir = (b - a).normalized()
		if at == Vector2.INF:
			continue
		var side := dir.orthogonal()
		if side.dot(c - at) < 0:
			side = -side
		var k := _free_near(at + side * 4.5, 2.0)
		var xf := _facing_xf(k, -side)
		_prop("trailhead_kiosk", xf, Vector3(2.0, 2.7, 0.18))
		kiosks.append([xf * Vector3(0, 0, -1.2), k, th[1]])
	stats.kiosks = kiosks.map(func(e): return e[2])

func near_kiosk(pos: Vector3, r := 2.5) -> Array:  # [read point, kiosk xz, trailhead] within r of the read point, else []
	for e in kiosks:
		if Vector2(pos.x, pos.z).distance_to(Vector2(e[0].x, e[0].z)) < r:
			return e
	return []

# A trail feature glb as a named node: dressed like a landmark (anchors, light empties, ranges), colliders from its
# own -colonly meshes, and the Codex _lod1 beyond FEATURE_NEAR (its colliders dropped: LOD0 keeps them).
func _feature(label: String, path: String, xf: Transform3D) -> Node3D:
	if server or not _has(path):
		return null
	var node := Node3D.new()
	node.name = label
	node.transform = xf
	add_child(node)
	var inst: Node3D = load(path).instantiate()
	node.add_child(inst)
	_dress(label, xf, inst, path)
	var l1 := path.get_basename() + "_lod1.glb"
	if _has(l1):
		var i1: Node3D = load(l1).instantiate()
		for b in i1.find_children("*", "CollisionObject3D", true, false):
			b.get_parent().remove_child(b)
			b.free()
		node.add_child(i1)
		for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
			m.visibility_range_end = FEATURE_NEAR
		for m: MeshInstance3D in i1.find_children("*", "MeshInstance3D", true, false):
			m.visibility_range_begin = FEATURE_NEAR
			m.visibility_range_end = RANGE.landmarks * (0.6 if density < 1.0 else 1.0)
	return node

func _trail_features(w: Dictionary):
	for i in trail_bridges.size():
		var b: Array = trail_bridges[i]
		var id := "srt_bridge_%d" % i  # "bridge" in the id: Audio's under-deck reverb
		var node := _feature(id, LANDMARK_V2 % ("srt_truss_bridge_%dm" % int(b[1])), b[0])
		if node == null:
			continue
		landmarks[id] = node
		var body := StaticBody3D.new()  # thin rails along both deck edges (the glb collides the deck only)
		body.name = "rails"
		for z in [-2.15, 2.15]:
			var cs := CollisionShape3D.new()
			cs.shape = BoxShape3D.new()
			cs.shape.size = Vector3(float(b[1]), 1.1, 0.08)
			cs.position = Vector3(0, 0.75, z)
			body.add_child(cs)
		node.add_child(body)
	_pavilion(w)

# Adaptive sports pavilion by the Roger C. Peace center: between the centre and the trail point where main.gd's
# trishaw passenger waits, open front (accessible entry, -Z) to the trail, a spare trishaw in each of its three bays.
func _pavilion(w: Dictionary):
	var pc: Vector2 = landmarks_xz.get("roger_c_peace_center", Vector2.INF)
	if pc == Vector2.INF:
		return
	var tp := Vector2.INF
	for line in w.trail:
		for q in line:
			if tp == Vector2.INF or _v2(q).distance_to(pc) < tp.distance_to(pc):
				tp = _v2(q)
	var dir := (tp - pc).normalized()
	var at := _free_near(tp - dir * 9.0, 6.0)
	var node := _feature("adaptive_sports_pavilion", LANDMARK_V2 % "adaptive_sports_pavilion", _facing_xf(at, dir))
	if node == null:
		return
	landmarks["adaptive_sports_pavilion"] = node
	var inst: Node3D = node.get_child(0)
	var parked := 0
	for bay in ["trishaw_bay_0", "trishaw_bay_3", "trishaw_bay_5"]:
		var mk: Node3D = inst.find_child(bay, true, false)
		if mk and _has(TRISHAW):
			var t: Node3D = load(TRISHAW).instantiate()
			t.name = "spare_" + bay
			t.position = mk.position
			for m: GeometryInstance3D in t.find_children("*", "GeometryInstance3D", true, false):
				m.visibility_range_end = RANGE.props
			node.add_child(t)
			parked += 1
	stats.pavilion = "at (%d, %d), %d m from the trail, %d spare trishaws" % [at.x, at.y, at.distance_to(tp), parked]
