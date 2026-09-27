@tool
# Builds the city from res://data/world.json + landmarks.json at runtime (and in the editor for preview).
# ponytail: rebuilds every launch (~seconds); bake to world.tscn with PackedScene.pack() if startup gets slow.
extends Node3D
const FOCUS = preload("res://world/focus.gd")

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
# Shrubs (external CC0: Quaternius Ultimate Stylized Nature bushes, docs/CHECKPOINT-external.md): groundcover-class ids
# (no age suffix): foundation plantings in front yards, park edges and the trail's understory.
const SHRUBS = ["shrub_round", "shrub_hedge", "shrub_flowering"]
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
const FOREST_TIERS = {"High": {"full": 30.0, "young": 95.0, "fade": 650.0, "margin": 80.0},
	"Low": {"full": 30.0, "young": 70.0, "fade": 380.0, "margin": 50.0}}
var forest := {}  # unused since the lazy forest (forest_data() generates a region's trees for checks)
const FOREST_IDS = ["loblolly_pine_young", "loblolly_pine_medium", "loblolly_pine_mature", "willow_oak_young", "willow_oak_medium",
	"willow_oak_mature", "red_maple_young", "red_maple_medium", "red_maple_mature", "dogwood_young", "dogwood_medium", "dogwood_mature",
	"southern_magnolia_young", "southern_magnolia_medium", "southern_magnolia_mature",
	"river_birch_young", "river_birch_medium", "river_birch_mature"]  # river birch: external CC0 (USN birch), riparian stands
var _imps := {}   # id -> _impostor(id), built once (its material is the one apply_season tints)
# City tree inventory (tools/osm trees_inventory(): 21,382 living street / park trees, exact positions, species -> model,
# DBH -> age + scale). Placed first; every synthetic tree (_tree: parks, streets, yards, trail rows) and the canopy
# forest skip spots within INV_CLEAR m of one, so the real trees are not doubled.
const INV_CLEAR = 3.0  # perf round: was 6 m, which left no tree 3-6 m from a real one (no hammock pairs by the Cafe)
var _inv_cells := {}  # Vector2i (8 m cell) -> PackedVector2Array of inventory trunks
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
# Perf round: Low (phones, the Iris Xe laptop class) has impostors from 90 m (full trees to 35 m).
# Perf round: High (the default desktop tier) draws full trees to 30 m and LOD1 to 110 m (impostors beyond, to 380 m) (the LOD0 trees' alpha-tested
# leaf cards were ~7 ms of the M1's Forward+ frame in the Unity Park poses: the depth prepass runs their discard);
# Ultra keeps the earlier
# High distances (80 / 190).
const TIERS = {"High": {"full": 30.0, "young": 110.0, "fade": 380.0, "margin": 80.0, "ground": 90.0, "gmargin": 25.0,
		"stream": 1200.0, "hyst": 200.0, "terrain": 4000.0},
	"Ultra": {"full": 80.0, "young": 190.0, "fade": 450.0, "margin": 100.0, "ground": 100.0, "gmargin": 30.0,
		"stream": 1200.0, "hyst": 200.0, "terrain": 4000.0},
	"Low": {"full": 35.0, "young": 90.0, "fade": 250.0, "margin": 50.0, "ground": 50.0, "gmargin": 15.0,
		"stream": 600.0, "hyst": 150.0, "terrain": 1600.0}}
const STREAM_NEAR := 300.0  # tiles this close build at once (teleports); farther ones a few per frame
# Seasonal foliage tint until Codex's seasonal variants: [tint, mix, desaturate, thin] per species.
const DECIDUOUS = ["red_maple", "willow_oak", "crepe_myrtle", "dogwood", "river_birch"]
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
const POOL = {"High": [32, 120.0], "Low": [16, 60.0]}  # perf round: High 48 -> 32 lamp lights (Main St at night)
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
	"loblolly_pine": Color("#465A33"), "crepe_myrtle": Color("#7C7A4A"), "dogwood": Color("#5E7440"), "river_birch": Color("#6E8440")}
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
var world_json := {}  # main.gd's parsed world.json (read only here), set before the build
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
var _tree_grid := {}    # Vector2i (64 m) -> Array of tree_spots indices (trees_near), indexed lazily as trees are added
var _tree_indexed := 0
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
	lamp_grid.clear(); lamp_pool.clear(); cobra_grid.clear(); cobra_pool.clear(); seats.clear(); food_trucks.clear(); market_tents.clear(); bcycle_docks.clear(); bcycle_refs.clear(); counters.clear(); leaf_cells.clear(); porch_grid.clear(); porch_pool.clear(); house_porch.clear(); house_counts.clear(); _house_spots.clear(); _emissive.clear(); night_on = false; slides.clear(); elevators.clear(); trail_bridges.clear(); span_decks.clear(); berm = {}; _berm_rect = Rect2(); _berm_grass.clear(); trail_gates.clear(); kiosks.clear(); jets.clear(); path_lights = 0; windsocks.clear(); anchors.clear()
	river_gaps = 0; _river_x.clear()
	nature.clear(); forest.clear(); _imps.clear(); _inv_cells.clear(); props.clear(); bld_spots.clear(); kit.clear(); seg_grid.clear(); bld_grid.clear(); stats.clear()
	dt_shown.clear(); _dt_fill_q.clear()
	if is_instance_valid(dt_root): dt_root.free()
	dt_root = null
	sts.clear(); tiles.clear(); tile_bodies.clear(); lm_rects.clear(); mills.clear(); mill_done.clear(); kits.clear()
	hero_lights.clear(); _hero_n.clear(); _dropped.clear(); trolley_stops.clear(); lm_keep.clear(); _keep_grid.clear(); lobbies.clear(); _lobby_grid.clear(); _lobby_pool.clear()
	_canopy = {}; _forest_seen.clear(); _forest_n = 0; _card_ids.clear(); _imp_h.clear(); _heights.clear()
	_lm_inv.clear(); _falls_inv = null; _falls_h = PackedFloat32Array(); _styles.clear(); _kit_n = 0; _style_order.clear(); _kit_boxes.clear()
	_packed = false; _seg_tab = PackedFloat32Array(); _seg_trail = PackedByteArray(); _cw_tab = PackedFloat32Array(); _cw_ki = PackedByteArray(); _cw_kinds = PackedStringArray()
	_later.clear(); _built.clear(); _passes.clear(); _specs.clear(); _mms.clear(); _mm_src.clear(); _mm_use.clear(); _bspecs.clear(); _bcol.clear(); _cols.clear(); _em_rules.clear(); _em_mats.clear(); _seasoned.clear()
	var q: String = force_quality if force_quality != "" else load("res://world/env.gd").load_quality()
	fx_quality = q
	# the Low / mobile world: the Low tier (desktop Low runs the Mobile renderer too) or a phone; perf round: no longer the
	# renderer alone, so a desktop High on the Mobile renderer keeps the full world (render_stills: --quality=Low for phones)
	density = 0.5 if q == "Low" or OS.has_feature("mobile") or (RenderingServer.get_current_rendering_method() == "gl_compatibility") else 1.0
	tier = TIERS.Low if density < 1.0 else (TIERS.Ultra if q == "Ultra" else TIERS.High)
	stats.quality = "%s renderer=%s" % [q, RenderingServer.get_current_rendering_method()]
	_cache_open(q)
	_bc_start(q)  # the build cache's signature (md5 of the data) and its read + unpack, on a worker from here
	tree_spots.clear()
	tree_species.clear()
	_tree_grid.clear()
	_tree_indexed = 0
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
	lms = lms.filter(func(lm): return FOCUS.contains(Vector2(lm.x, lm.z)))
	_bc_open(q)
	var lmc := _bc_side_load("lm")  # the landmark glbs' footprints and the falls grid, from the last launch
	var lmc_new := {}
	for lm in lms:  # all positions first (_lm_xf aims Furman's tower at the lake landmark)
		landmarks_xz[lm.id] = Vector2(lm.x, lm.z)
	for lm in lms:
		lm.model = _model(lm)
		if lm.id == "springer_street_tunnel" and _has(lm.model):
			_berm(lm)  # before anything is draped: roads, sidewalks, lamps and grass ride on the embankment
		if lm.id == "falls_park" and ResourceLoader.exists(lm.model):
			falls = _lm_xf(lm)
			_falls_inv = falls.affine_inverse()
			if lmc.has("falls_h"):  # the build cache (launch time): the falls grid and gardens as the glb gave them
				_falls_h = lmc.falls_h
				stats.falls_grid = lmc.falls_grid
				for g in lmc.gardens:
					gardens.append(g)
			else:
				var fp: Node3D = load(lm.model).instantiate()
				for g in fp.find_children("garden_*", "Node3D", true, false):
					gardens.append(falls * g.position)
				_falls_grid(fp)
				fp.free()
				lmc_new.falls_h = _falls_h
				lmc_new.falls_grid = stats.get("falls_grid", "")
				lmc_new.gardens = gardens.duplicate()
		if lm.get("mill"):
			mills.append(Vector2(lm.x, lm.z))
		if ResourceLoader.exists(lm.model):
			var r := Rect2()
			if lmc.get("rects", {}).has(lm.model):
				r = lmc.rects[lm.model]
			else:
				var inst: Node3D = load(lm.model).instantiate()
				for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
					var a := m.get_aabb()
					r = r.merge(Rect2(a.position.x, a.position.z, a.size.x, a.size.z)) if r.has_area() else Rect2(a.position.x, a.position.z, a.size.x, a.size.z)
				inst.free()
			lmc_new.get_or_add("rects", {})[lm.model] = r
			if r.get_area() > 100 and not lm.get("statue"):
				lm_rects.append([_lm_xf(lm), r])
			if r.has_area() and lm.id not in FALLS_IDS:  # world-content round: no tree or prop on any landmark (Rusty, statues)
				_lm_keep_add(_lm_xf(lm), r.grow(1.5 if r.get_area() > 100 else 2.0))
			_lm_pads(lm)
	for ring in lm_keep:  # every landmark glb (statues too) and its pads: no tree, groundcover or prop on it
		_index_poly(ring)
		var r := Rect2(ring[0], Vector2.ZERO)
		for rq in ring:
			r = r.expand(rq)
		for x in range(_gcell(r.position).x, _gcell(r.end).x + 1):
			for y in range(_gcell(r.position).y, _gcell(r.end).y + 1):
				_keep_grid.get_or_add(Vector2i(x, y), []).append(ring)
	for e in lm_rects:  # landmark glb footprints block scatter and lamps like building footprints do
		var r: Rect2 = e[1]
		_index_poly(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)].map(
			func(v): var w3: Vector3 = e[0] * Vector3(v.x, 0, v.y); return Vector2(w3.x, w3.z))))
	# the data after the landmark glbs (loaded one at a time for their footprints above): its many small blocks then
	# fill the heap those textures passed through instead of growing it (resident memory, docs/CHECKPOINT-memory.md)
	if lmc.is_empty() and not lmc_new.is_empty():
		_bc_side_save("lm", lmc_new)
	lap.call("landmark_rects")
	# world.json: main.gd's parse when it gave one (world_json), else ours (launch time: it was parsed twice, ~0.3 s each)
	var shared_w := not world_json.is_empty()
	var w: Dictionary = world_json if shared_w else JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	_dt_load()  # the city's downtown model (needs lm_rects and falls, set above)
	_fb_open()  # the footprints (buildings.bin packed, else buildings.json lines); dicts made per use, not all at once
	var pj = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json")) if FileAccess.file_exists("res://data/places.json") else {}
	nb_polys = pj.get("neighborhoods", [])
	parks_zones = pj.get("parks", [])
	counter_sites = []  # trail counters removed (Bennett): not placed, read or shown
	profiles = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/profiles.json")) if FileAccess.file_exists("res://data/content/profiles.json") else {}
	patios = 0
	nb_house_counts.clear(); nb_signs = 0; churches = 0; bells.clear(); church_types.clear(); schools = 0; markers = 0; fence_runs = 0
	lap.call("json")
	_rails = w.get("railroads", [])
	_kgmu(w)
	lap.call("kgmu")
	if falls != null:
		terrain.hole(falls, FALLS_HALF)  # falls_park.glb brings its own gorge terrain
	var parks: Array = w.parks.filter(func(p): return not _in_falls(_centroid(p)))
	# parks: Terrain3D paints their lawn (tools/osm control_map); `parks` still drives the park tree scatter
	_bc_journal.clear()
	var cached := _bc_load()
	if cached:
		_fb = {}
		_forest_canopy(w)
		for k in ["ribbons+polys", "b_filter_index", "b_mills", "buildings", "commit", "kits", "scatter"]:
			lap.call(k)
	else:
		_bc_rec = true
		_cached_span(w, lms, parks, lap)
		_bc_rec = false
		_pack_grids()  # pack round: before the save, so the cache holds the packed tables (39 -> ~6 MB of Variants to unpack)
		_bc_save()
	_bc_journal.clear()
	_furniture(w)
	_mice(w)
	lap.call("furniture")
	_landmarks()
	if falls != null and ResourceLoader.exists("res://world/falls_district.gd"):
		var falls_scene := FallsDistrict.new()
		falls_scene.configure(self, falls, q)
		add_child(falls_scene)
		stats.falls_district = {"paths": falls_scene.plan.get("paths", []).size(), "features": falls_scene.plan.get("features", []).size(),
			"colliders": falls_scene.collision_count}
	lap.call("landmarks")
	_trail_features(w)
	_dt_decks_place()
	lap.call("trail_features")
	if not shared_w:
		w.clear()  # world.json + footprints: everything is data or deferred tile content now (main keeps a shared one)
	world_json = {}
	# bld_grid stays: the lazy forest's _free_spot reads it when a tile streams in
	_house_spots.clear()
	_pack_grids()
	_pack_boxes()
	stream([stream_focus])  # the first ring (STREAM_NEAR) at once; the rest streams in over the next frames (_pump)
	for c in get_children():  # Low / mobile: half-size maps on the glbs that are not streamed (props, trail features)
		if not tiles.values().has(c):
			_mob_node(c)
	set_quality(fx_quality)  # terrain shadow casting (and the tiles built so far)
	lap.call("stream")
	stats.ms.erase("_t")
	stats.build_cache = bc_stats

# The cached span of build() (_bc_save / _bc_load): streets and trail ribbons, footprint filter, mills, buildings, kits,
# the scatter.
func _cached_span(w: Dictionary, lms: Array, parks: Array, lap: Callable):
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
	_trail_junctions(w)
	_trail_crossings(w)
	_trail_marks(w)
	_ribbons("river", w.river, 14.0, Y.river, COL.river, true)
	for p in w.water.filter(func(p): return not _in_falls(_centroid(p))):
		_water_plane(PackedVector2Array(p.map(_v2)))
	lap.call("ribbons+polys")
	var blds := PackedInt32Array()  # footprint indices
	_fb_h.clear()
	var dt_main := _seg_index(_segments(w.roads, func(r): return r.get("name", "") in MAIN and r.pts[0][1] > DOWNTOWN_Z)) if not dt_polys.is_empty() else {}
	_overrides_load()
	_works.clear()
	for bi in _fb_n():  # outside the falls footprint and the landmark glbs; indexed for scatter and lamps
		var fp := _fb_pts(bi)
		if _fb_type(bi) == "construction":
			_works.append(fp)  # _kerb_props: cones round the works (the footprint list is gone by then)
		var inside := false
		for fq in fp:
			if _in_falls(fq):
				inside = true
				break
		if inside:
			continue
		var c := _centroid(fp)
		if _under_landmark(c):
			continue
		if _override_at(fp) != {}:  # BUILDING_OVERRIDES (The Commons): built by _overrides, never a box or a church
			_index_poly(fp)
			continue
		if _dt_covers(fp):  # the city's downtown model stands here (docs/CHECKPOINT-downtown.md)
			var mi := _dt_match(fp) if _dt_frontage(fp, dt_main) else -1
			if mi < 0:
				dt_stats.suppressed = dt_stats.get("suppressed", 0) + 1
				continue
			dt_skip[dt_list[mi].slug] = "main_st_storefronts"  # the Codex storefront modules win on this Main St lot
			_fb_h[bi] = float(dt_list[mi].height_m)  # at the surveyed height
			dt_stats.storefront_lots = dt_stats.get("storefront_lots", 0) + 1
		blds.append(bi)
		_index_poly(fp)
		bld_spots.append(fp[0] + (fp[0] - c).normalized() * 2.0)
	for e in dt_polys:  # scatter, lamps and props keep out of the downtown buildings as they do of the boxes
		if not dt_skip.has(dt_list[e[2]].slug):
			_index_poly(e[0])
	lap.call("b_filter_index")
	blds = _mills(blds, lms)
	lap.call("b_mills")
	_buildings(blds, w.roads)
	_overrides()
	blds.clear()
	_fb = {}  # the footprints are boxes / kits / grids now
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
	_layout_trees(lms)
	_scatter(parks, w)
	_duke_lamps(w)  # data only (props + colliders): cached with the span
	_kerb_props()  # hydrants, dumpsters, works cones (external CC0 props; signals / stop signs come with _junctions)
	lap.call("scatter")

# --- build cache (world-content round, task D: "launch to title under 10 s on the M1") ---------------------------------
# The global build's longest span, the footprint filter + mills + the house / storefront placement pass + the kits +
# the tree scatter (~17 of ~25 s headless), leaves only data behind: containers of transforms, footprints, specs and
# the deferred tile emitters (bound methods with data arguments). After it runs once, that state (every script
# variable but the node / renderer ones in BC_SKIP) is written with the tile cache (user://cache/tiles/<hash>/build.bin,
# the same data + code hash, so any data or builder change rebuilds it); the next launch restores it instead of
# running the span, then replays the few node-making calls the span made (_placeholder, _historic_marker: churches,
# schools, park and neighbourhood signs, markers). Objects inside the state are encoded: shapes by size, textures and
# shaders by path, shader materials by shader + parameters, the impostor / card meshes by their foliage id.
# Off on servers and phones (memory), and headless unless -- --build-cache (checks: --no-build-cache forces it off).
const BC_VER := "bc1"
const BC_SKIP := ["terrain", "landmarks", "_glbs", "anchors", "bells", "_emissive", "foliage_mats", "_imps", "_cards", "_canopy",
	"_mats", "_surfs", "_bmat", "_water", "_berm_mat", "dt_root", "dt_shown", "tiles", "tile_bodies", "sts", "_mm_src", "_mm_use",
	"_em_mats", "_half", "jets", "mists", "windsocks", "market_tents", "lamp_pool", "cobra_pool", "porch_pool", "stadium_lights",
	"hero_lights", "trolley_stops", "mice", "_lobby_pool", "_lobby_meshes", "_lobby_mat", "_lobby_t", "_cache_dir", "_cache_man",
	"_cache_new", "_save_q", "cache_stats", "_glb_req", "_glb_ready", "_queue", "_cur", "_built", "stream_focus", "server",
	"force_quality", "density", "tier", "fx_quality", "_mrd", "_drape_v", "rng", "_fb", "_litter_quad", "_litter_mats",
	"_head_mat", "_win_mat", "_sf_mats", "_reloading", "_stream_t", "_collide_t", "_lamp_t", "_jet_t", "_wet_t", "_wet_last",
	"_snow_last", "load_progress", "slow_steps", "_bc_rec", "_bc_journal", "_bc_path", "bc_stats", "season", "night_on",
	"_seasoned", "_falls_h", "_falls_inv", "_kind_re", "pump_budget_ms", "_forest_trunk", "_tdup", "_dt_ready_c",
	"_bc_objs", "_bc_oid", "_bc_fail", "_bc_dec_objs", "_bc_io", "_bc_tasks", "_sig_grid", "_trail_segs", "world_json", "dt_decks", "_dt_fill_q", "_river_x", "_ways", "_bc_late"]
var _bc_path := ""
var _bc_rec := false
var _bc_journal := []   # [method, args, node] node-making calls made during the cached span
var bc_stats := {}

# Pack round (docs/CHECKPOINT-pack.md): the cache is read off the main thread. build() starts _bc_start at its top:
# task 1 hashes the data files (~70 MB of md5, was on the main thread in _bc_open) while the terrain loads; _bc_open
# waits for it (the landmark stage needs the path for its side file) and starts task 2, the read + zstd unpack +
# bytes_to_var of the 162 MB state, which runs under the landmark glbs, world.json and the KGMU stage; _bc_load
# waits for that (bc_stats.loaded: "wait" is what the main thread still paid).
var _bc_io := {}          # the workers' results: path, data, ms
var _bc_tasks := [-1, -1]
func _bc_start(q: String):
	for t in _bc_tasks:  # a rebuild while the last launch's reader ran
		if t >= 0:
			WorkerThreadPool.wait_for_task_completion(t)
	_bc_io = {}
	_bc_tasks = [-1, -1]
	var args := OS.get_cmdline_user_args()
	if server or OS.has_feature("mobile") or "--no-build-cache" in args or (DisplayServer.get_name() == "headless" and "--build-cache" not in args):
		return
	var sig := "%s|%s|%s|%s|%.2f" % [BC_VER, CACHE_VER, ProjectSettings.get_setting("application/config/version", ""), q, density]
	var files: Array = CACHE_DATA + ["res://assets/v2/downtown/downtown_catalog.json", "res://data/content/profiles.json", "res://data/railbed.json"]
	_bc_tasks[0] = WorkerThreadPool.add_task(_bc_sig_worker.bind(sig, files, _bc_io), false, "build cache signature")

static func _bc_sig_worker(sig: String, files: Array, io: Dictionary):
	var t0 := Time.get_ticks_usec()
	for f in files:
		sig += "|" + (FileAccess.get_md5(f) if FileAccess.file_exists(f) else "-")
	io.path = "user://cache/build".path_join(sig.md5_text() + ".bin")
	io.sig_ms = (Time.get_ticks_usec() - t0) / 1000

static func _bc_read_worker(path: String, io: Dictionary):
	var t0 := Time.get_ticks_usec()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var n := f.get_32()
	var raw := f.get_buffer(f.get_length() - 4)
	var t1 := Time.get_ticks_usec()
	var data = bytes_to_var(raw.decompress(n, FileAccess.COMPRESSION_ZSTD)) if raw.size() > 0 else null
	io.data = data
	io.read_ms = [(t1 - t0) / 1000, (Time.get_ticks_usec() - t1) / 1000]

func _bc_open(_q: String):
	_bc_path = ""
	if _bc_tasks[0] < 0:
		return
	var tw := Time.get_ticks_usec()
	WorkerThreadPool.wait_for_task_completion(_bc_tasks[0])
	_bc_tasks[0] = -1
	_bc_io.sig_wait_ms = (Time.get_ticks_usec() - tw) / 1000
	var dir := "user://cache/build"
	DirAccess.make_dir_recursive_absolute(dir)
	_bc_path = _bc_io.path
	if FileAccess.file_exists(_bc_path):
		_bc_tasks[1] = WorkerThreadPool.add_task(_bc_read_worker.bind(_bc_path, _bc_io), false, "build cache read")
	var d := DirAccess.open(dir)
	for f in (d.get_files() if d else PackedStringArray()):  # stale caches (other data, code, tier)
		if f.get_basename() != _bc_path.get_file().get_basename():
			d.remove(f)

# --- the encoder: plain Variants as they are, Objects through a table -----------------------------------------------
var _bc_objs := []    # encoded objects (their descriptors)
var _bc_oid := {}     # instance id -> index
var _bc_fail := ""
func _bc_enc(v):
	match typeof(v):
		TYPE_OBJECT:
			if v == null:
				return null
			return {"__o": _bc_obj(v)}
		TYPE_CALLABLE:
			var c: Callable = v
			if c.get_object() != self or not has_method(c.get_method()):  # a lambda came back as "<anonymous lambda>" and never ran
				_bc_fail = "callable %s on %s" % [c.get_method(), c.get_object()]
				return null
			return {"__c": [c.get_method(), _bc_enc(c.get_bound_arguments())]}
		TYPE_ARRAY:
			var a: Array = v
			if a.is_empty() or not _bc_deep(a):
				return a
			return {"__a": a.map(func(x): return _bc_enc(x))}
		TYPE_DICTIONARY:
			var d: Dictionary = v
			if d.is_empty() or not _bc_deep(d):
				return d
			var out := []
			for k in d:
				out.append([k, _bc_enc(d[k])])
			return {"__d": out}
	return v

# Does a container hold an Object or Callable anywhere? (first 64 entries per level: containers are homogeneous)
func _bc_deep(c, depth := 0) -> bool:
	if depth > 6:
		return false
	var vals: Array = c.values() if c is Dictionary else c
	var n := 0
	for x in vals:
		n += 1
		if n > 64:
			break
		var t := typeof(x)
		if t == TYPE_OBJECT or t == TYPE_CALLABLE:
			return true
		if (t == TYPE_ARRAY or t == TYPE_DICTIONARY) and _bc_deep(x, depth + 1):
			return true
	return false

func _bc_obj(o: Object) -> int:
	var id := o.get_instance_id()
	if _bc_oid.has(id):
		return _bc_oid[id]
	var desc = null
	if o.has_meta("srs_src"):
		desc = {"src": o.get_meta("srs_src")}
	elif o is BoxShape3D:
		desc = {"box": o.size}
	elif o is CylinderShape3D:
		desc = {"cyl": [o.radius, o.height]}
	elif o is CapsuleShape3D:
		desc = {"cap": [o.radius, o.height]}
	elif o is ConcavePolygonShape3D:
		desc = {"con": o.get_faces(), "bf": o.backface_collision}
	elif o is ConvexPolygonShape3D:
		desc = {"cvx": o.points}
	elif o is Resource and o.resource_path != "" and not o.resource_path.contains("::"):
		desc = {"res": o.resource_path}
	elif o is ShaderMaterial:
		var ps := {}
		for u in o.shader.get_shader_uniform_list():
			var pv = o.get_shader_parameter(u.name)
			if pv != null:
				ps[u.name] = _bc_enc(pv)
		desc = {"shm": o.shader.resource_path, "p": ps}
	else:
		_bc_fail = "object %s" % o
		desc = null
	var i := _bc_objs.size()
	_bc_oid[id] = i
	_bc_objs.append(desc)
	return i

var _bc_dec_objs := []
func _bc_dec(v):
	match typeof(v):
		TYPE_DICTIONARY:
			var d: Dictionary = v
			if d.size() == 1:
				if d.has("__o"):
					return _bc_dec_objs[int(d.__o)]
				if d.has("__c"):
					return Callable(self, d.__c[0]).bindv(_bc_dec(d.__c[1]))
				if d.has("__a"):
					return d.__a.map(func(x): return _bc_dec(x))
				if d.has("__d"):
					var out := {}
					for e in d.__d:
						out[e[0]] = _bc_dec(e[1])
					return out
			return d
	return v

func _bc_make(desc) -> Object:
	if desc == null:
		return null
	if desc.has("src"):  # impostor / card of a foliage id
		var s: Array = desc.src
		match s[0]:
			"imp":
				return _impostor_once(s[1])[0]
			"imp_mat":
				return _impostor_once(s[1])[1]
			"card":
				return _card(s[1])
		return null
	if desc.has("box"):
		var b := BoxShape3D.new()
		b.size = desc.box
		return _shapes.get_or_add(["b", b.size], b)
	if desc.has("cyl"):
		var c := CylinderShape3D.new()
		c.radius = desc.cyl[0]
		c.height = desc.cyl[1]
		return _shapes.get_or_add(["c", c.radius, c.height], c)
	if desc.has("cap"):
		var cp := CapsuleShape3D.new()
		cp.radius = desc.cap[0]
		cp.height = desc.cap[1]
		return cp
	if desc.has("con"):
		var cc := ConcavePolygonShape3D.new()
		cc.set_faces(desc.con)
		cc.backface_collision = desc.bf
		return cc
	if desc.has("cvx"):
		var cv := ConvexPolygonShape3D.new()
		cv.points = desc.cvx
		return cv
	if desc.has("res"):
		return load(desc.res)
	if desc.has("shm"):
		var m := ShaderMaterial.new()
		m.shader = load(desc.shm)
		for k in desc.p:
			m.set_shader_parameter(k, _bc_dec(desc.p[k]))
		return m
	return null

# A small side file next to the build cache (same signature): the landmark stage's data (_bc_side_load("lm")).
func _bc_side_load(tag: String) -> Dictionary:
	var p := _bc_path.get_basename() + "." + tag
	if _bc_path == "" or not FileAccess.file_exists(p):
		return {}
	var d = bytes_to_var(FileAccess.get_file_as_bytes(p))
	return d if d is Dictionary else {}

func _bc_side_save(tag: String, d: Dictionary):
	if _bc_path == "":
		return
	var f := FileAccess.open(_bc_path.get_basename() + "." + tag, FileAccess.WRITE)
	if f:
		f.store_buffer(var_to_bytes(d))

func _bc_vars() -> Array:
	var out := []
	for pr in get_property_list():
		if pr.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and pr.name not in BC_SKIP:
			out.append(pr.name)
	return out

func _bc_save():
	if _bc_path == "":
		return
	var t0 := Time.get_ticks_msec()
	_bc_objs.clear(); _bc_oid.clear(); _bc_fail = ""
	var state := {}
	for n in _bc_vars():
		state[n] = _bc_enc(get(n))
	var journal := _bc_journal.map(func(e): return [e[0], _bc_enc(e[1]), str(e[2].name) if e[2] is Node and is_instance_valid(e[2]) else ""])
	if _bc_fail != "":
		print("BUILD CACHE not written: %s" % _bc_fail)
		bc_stats.saved = "failed: " + _bc_fail
		_bc_objs.clear(); _bc_oid.clear()
		return
	var objs := _bc_objs.duplicate()
	var blob := var_to_bytes({"ver": BC_VER, "state": state, "objs": objs, "journal": journal, "rng": [rng.seed, rng.state]})
	var f := FileAccess.open(_bc_path, FileAccess.WRITE)
	if f:
		f.store_32(blob.size())
		f.store_buffer(blob.compress(FileAccess.COMPRESSION_ZSTD))
	_bc_objs.clear(); _bc_oid.clear()
	bc_stats.saved = "%d vars, %d objects, %d replays, %.1f MB, %d ms" % [state.size(), objs.size(), journal.size(), blob.size() / 1e6, Time.get_ticks_msec() - t0]
	print("BUILD CACHE saved: %s" % bc_stats.saved)

# Restores the span's state; false (the span runs) when there is no usable cache.
func _bc_load() -> bool:
	if _bc_path == "" or _bc_tasks[1] < 0:
		return false
	var t0 := Time.get_ticks_msec()
	WorkerThreadPool.wait_for_task_completion(_bc_tasks[1])  # the read + unpack started in _bc_open
	_bc_tasks[1] = -1
	var data = _bc_io.get("data")
	_bc_io.erase("data")
	if not data is Dictionary or data.get("ver") != BC_VER:
		return false
	var t1 := Time.get_ticks_msec()
	_bc_dec_objs = []
	for desc in data.objs:
		_bc_dec_objs.append(_bc_make(desc))
	var ms0: Dictionary = stats.get("ms", {})
	var mem0: Dictionary = stats.get("mem", {})
	for k in data.state:
		set(k, _bc_dec(data.state[k]))
	var t2 := Time.get_ticks_msec()
	var slow := []
	stats.ms = ms0  # this launch's stage timings, not the cached launch's
	stats.mem = mem0
	rng.seed = data.rng[0]
	rng.state = data.rng[1]
	var keep_markers := markers
	_bc_late.clear()
	var focus2: Vector2 = stream_focus if stream_focus is Vector2 else Vector2.ZERO
	for e in data.journal:  # the node-making calls, as the span made them; far ones after the title (_bc_late_step)
		var args: Array = _bc_dec(e[1])
		var at := Vector2.INF
		for a in args:
			if a is Transform3D:
				at = Vector2(a.origin.x, a.origin.z)
				break
		if at != Vector2.INF and at.distance_to(focus2) > BC_LATE_R:
			_bc_late.append([e[0], args, e[2]])
			continue
		var node = callv(e[0], args)
		if node is Node and e[2] != "":
			node.name = e[2]
	markers = keep_markers
	_bc_dec_objs = []
	var rm: Array = _bc_io.get("read_ms", [0, 0])
	bc_stats.loaded = "%d vars, %d replays, %d ms on the main thread (wait for the reader %d, decode %d, replay %d); off it: md5 %d ms (waited %d), read %d + unpack %d ms" % [
		data.state.size(), data.journal.size(), Time.get_ticks_msec() - t0, t1 - t0, t2 - t1, Time.get_ticks_msec() - t2,
		_bc_io.get("sig_ms", 0), _bc_io.get("sig_wait_ms", 0), rm[0], rm[1]]
	print("BUILD CACHE loaded: %s; %d replays deferred past %d m" % [bc_stats.loaded, _bc_late.size(), BC_LATE_R])
	return true

# Journal replays beyond BC_LATE_R of the stream focus (placeholders, historic markers, mile plates: ~2 ms each on the
# M1, 0.8 s at launch for all 417) run after the title, a time box a frame. They use no rng.
const BC_LATE_R := 700.0
var _bc_late := []
func _bc_late_step(budget_ms: float):
	var t0 := Time.get_ticks_usec()
	var keep := markers
	while not _bc_late.is_empty() and Time.get_ticks_usec() - t0 < budget_ms * 1000.0:
		var e: Array = _bc_late.pop_front()
		var node = callv(e[0], e[1])
		if node is Node and e[2] != "":
			node.name = e[2]
	markers = keep

# Loading screen (docs/CHECKPOINT-mobile.md hand-off): the build blocks the main thread for ~10 s, so its long loops
# call loading_tick() every few thousand items: it lets menus.gd (group "loading_tick", throttled to 30 draws a second)
# draw a frame and advance the fact fade. load_progress is a coarse 0..1 of the build for the loading screen to read,
# set at each stage end (STAGE_DONE: roughly each stage's share of the ~50 s headless build) and inside the loops.
const STAGE_DONE = {"terrain": 0.06, "landmark_rects": 0.09, "json": 0.11, "kgmu": 0.12, "ribbons+polys": 0.2, "b_filter_index": 0.29,
	"b_mills": 0.3, "buildings": 0.63, "commit": 0.63, "kits": 0.64, "scatter": 0.77, "furniture": 0.85, "landmarks": 0.88, "trail_features": 0.89, "stream": 1.0}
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
func _footprints() -> Array:  # the JSON lines (fallback when there is no buildings.bin: _fb_open)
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
			loading_tick(0.09 + 0.02 * out.size() / 110000.0)
		var d := {"pts": b.pts.map(func(q): return Vector2(q[0], q[1])), "h0": hash(b.pts[0])}
		for k in b:
			if k != "pts":
				d[intern.get_or_add(k, k)] = intern.get_or_add(b[k], b[k]) if b[k] is String else b[k]
		out.append(d)
	return out

# Footprint source for the build (memory, perf round: the 107k footprints as Dictionaries were ~120 MB at once):
# the packed arrays of buildings.bin (or the JSON lines' Dictionaries when there is no .bin), a Dictionary per
# footprint made only where a stage needs one (_fbd) and dropped after.
var _fb := {}
func _fb_open():
	_fb = {}
	var f := FileAccess.open("res://data/buildings.bin", FileAccess.READ) if FileAccess.file_exists("res://data/buildings.bin") else null
	if f and f.get_buffer(4).get_string_from_ascii() == "SRB1":
		var n := f.get_32()
		var np := f.get_32()
		var ns := f.get_32()
		var strs := PackedStringArray()
		for i in ns:
			strs.append(f.get_buffer(f.get_16()).get_string_from_utf8())
		var d := {"n": n, "strs": strs, "off": f.get_buffer(4 * (n + 1)).to_int32_array(), "type": f.get_buffer(2 * n), "src": f.get_buffer(2 * n),
			"flags": f.get_buffer(n), "h": f.get_buffer(4 * n).to_float32_array(), "lv": f.get_buffer(4 * n).to_float32_array(),
			"nb": f.get_buffer(4 * n).to_int32_array(), "xy": f.get_buffer(16 * np).to_float64_array()}
		if d.xy.size() == 2 * np:
			_fb = d
			return
	_fb = {"list": _footprints()}  # no / truncated .bin: the JSON lines

func _fb_n() -> int:
	return _fb.list.size() if _fb.has("list") else int(_fb.get("n", 0))

func _fb_pts(i: int) -> PackedVector2Array:
	if _fb.has("list"):
		return _pv(_fb.list[i].pts)
	var a: int = _fb.off[i]
	var b: int = _fb.off[i + 1]
	var xy: PackedFloat64Array = _fb.xy
	var pts := PackedVector2Array()
	pts.resize(b - a)
	for j in b - a:
		pts[j] = Vector2(xy[2 * (a + j)], xy[2 * (a + j) + 1])
	return pts

func _fb_first(i: int) -> Vector2:
	if _fb.has("list"):
		return _v2(_fb.list[i].pts[0])
	var a: int = _fb.off[i]
	return Vector2(_fb.xy[2 * a], _fb.xy[2 * a + 1])

func _fb_type(i: int) -> String:
	return str(_fb.list[i].get("type", "")) if _fb.has("list") else _fb.strs[_fb.type.decode_u16(2 * i)]

func _fb_src(i: int) -> String:
	if _fb.has("list"):
		return str(_fb.list[i].get("src", ""))
	var si: int = _fb.src.decode_u16(2 * i)
	return "" if si == 0xFFFF else _fb.strs[si]

func _fbd(i: int) -> Dictionary:  # footprint i as the Dictionary the stages read (pts a PackedVector2Array)
	if _fb.has("list"):
		var b: Dictionary = _fb.list[i]
		b.pts = _pv(b.pts)
		return b
	var a: int = _fb.off[i]
	var fl: int = _fb.flags[i]
	var d := {"pts": _fb_pts(i), "h0": hash([_fb.xy[2 * a], _fb.xy[2 * a + 1]]), "type": _fb_type(i), "hub": fl & 1 != 0,
		"height": null if fl & 4 else float(_fb.h[i]), "levels": null if fl & 8 else float(_fb.lv[i]), "nb": int(_fb.nb[i])}
	var sr := _fb_src(i)
	if sr != "":
		d.src = sr
	if fl & 2:
		d.church = true
	return d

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

func _cols_emit(k: Vector2i, from := 0) -> Array:
	var t_start := Time.get_ticks_usec()
	var c: Array = _cols[k]
	for i in range(from, c.size(), 2):
		var cs := CollisionShape3D.new()
		cs.shape = c[i]
		cs.transform = c[i + 1]
		_body(c[i + 1].origin).add_child(cs)
		if i + 2 < c.size() and Time.get_ticks_usec() - t_start > ITEM_US:
			return [_cols_emit.bind(k, i + 2)]
	return []

func _defer(k: Vector2i, f: Callable):
	_later.get_or_add(k, []).append(f)

# --- streaming --------------------------------------------------------------------------

# Build the tiles within tier.stream of any focus point, nearest first, and free the built ones beyond stream + hyst.
# Tiles within STREAM_NEAR are built at once (the first ring at launch, teleports); farther ones join a queue that
# _pump() works through a few items at a time within STREAM_BUDGET_MS per frame (a tile's items: its deferred emitters,
# every MultiMesh cell one item, then the commit). budget_ms < 0: everything in range at once (checks, servers).
const STREAM_BUDGET_MS := 4.0
var pump_budget_ms := STREAM_BUDGET_MS  # main raises it while a loading screen is up (Continue / New game)
var _queue := []       # [distance, tile] waiting, nearest first
var _cur := {}         # the tile being built across frames: {k, items: Array[Callable], i}
func stream(focus: Array, budget_ms := STREAM_BUDGET_MS):
	var r: float = tier.stream
	for k: Vector2i in _built.keys():
		if _tile_dist(k, focus) > r + tier.hyst:
			_free_tile(k)
	var want := []
	var seen := {}
	for p: Vector2 in focus:
		var lo := _tkey(p - Vector2.ONE * r)
		var hi := _tkey(p + Vector2.ONE * r)
		for tx in range(lo.x, hi.x + 1):
			for tz in range(lo.y, hi.y + 1):
				var k := Vector2i(tx, tz)
				if seen.has(k) or _built.has(k) or not _later.has(k):
					continue
				seen[k] = true
				var d := _tile_dist(k, focus)
				if d < r:
					want.append([d, k])
	want.sort_custom(func(a, b): return a[0] < b[0])
	_queue.clear()
	for e in want:
		if budget_ms < 0 or e[0] <= STREAM_NEAR:
			_build_tile(e[1])
		else:
			_queue.append(e[1])
	stats.tiles_built = _built.size()
	stats.tiles_queued = _queue.size() + int(not _cur.is_empty())
	_stream_glbs(focus, -1, -1.0, budget_ms < 0)
	_dt_stream(focus, budget_ms < 0)

func _tile_dist(k: Vector2i, focus: Array) -> float:
	var rect := Rect2(Vector2(k) * TILE, Vector2.ONE * TILE)
	var d := INF
	for p: Vector2 in focus:
		d = minf(d, p.distance_to(p.clamp(rect.position, rect.end)))
	return d

# Streaming progress for the loading bar / title: 1.0 once no tile is waiting.
func stream_pending() -> int:
	return _queue.size() + int(not _cur.is_empty())

# Continue / New game (main.begin): the share of tiles within r of xz that are built, and of the glbs within their
# range there that are loaded (0..1): the loading screen stays up (its bar) until the place round the rider is there.
func ring_progress(xz: Vector2, r := 450.0, glbs := true) -> float:
	var want := 0
	var have := 0
	var lo := _tkey(xz - Vector2.ONE * r)
	var hi := _tkey(xz + Vector2.ONE * r)
	for tx in range(lo.x, hi.x + 1):
		for tz in range(lo.y, hi.y + 1):
			var k := Vector2i(tx, tz)
			if _later.has(k) and _tile_dist(k, [xz]) < r:
				want += 1
				have += int(_built.has(k) and not (not _cur.is_empty() and _cur.k == k))
	for e in (_glbs if glbs else []):
		var c: Vector3 = e[0].global_position if e[0].is_inside_tree() else e[0].position
		if Vector2(c.x, c.z).distance_to(xz) < minf(e[3], r):
			want += 1
			have += int(not e[1].is_empty())
	return 1.0 if want == 0 else float(have) / want

# Work through queued tiles for up to budget_ms (called every frame by _process).
func _pump(budget_ms: float):
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < budget_ms * 1000.0:
		if _cur.is_empty():
			if _queue.is_empty():
				return
			var k: Vector2i = _queue.pop_front()
			if _built.has(k) or not _later.has(k):
				continue
			_built[k] = true
			_cur = {"k": k, "items": _tile_items(k), "i": 0}
		if not _step(_cur):
			if not _cur.get("commits", false):  # the tile's meshes: one commit (normals + upload) per item
				_cur.commits = true
				for key in sts.keys():
					if sts[key][4] == _cur.k:
						_cur.items.append(_commit_key.bind(key))
				continue
			_finish_tile(_cur.k)
			_cur = {}
	stats.tiles_built = _built.size()

# One item of a tile in progress; false when none is left. An item may return more items (a tile's MultiMesh cells,
# its forest cells): they run next.
func _step(c: Dictionary) -> bool:
	var items: Array = c.items
	if c.i >= items.size():
		return false
	var t0 := Time.get_ticks_usec()
	var res = items[c.i].call()
	_slow(items[c.i].get_method(), Time.get_ticks_usec() - t0)
	c.i += 1
	if res is Array and not res.is_empty():
		var rest := items.slice(c.i)
		items.resize(c.i)
		items.append_array(res)
		items.append_array(rest)
	return true

func _build_tile(k: Vector2i):
	var c: Dictionary = _cur if not _cur.is_empty() and _cur.k == k else {"k": k, "items": _tile_items(k), "i": 0}
	if c == _cur:
		_cur = {}
	_built[k] = true
	while _step(c):
		pass
	_finish_tile(k)

# The slowest streaming steps since the last read (render_stills prints them after each pose): [usec, what].
var slow_steps := []
func _slow(what: String, us: int):
	if us < 3000:
		return
	slow_steps.append([us, what])
	if slow_steps.size() > 40:
		slow_steps.sort_custom(func(a, b): return a[0] > b[0])
		slow_steps.resize(20)

func _finish_tile(k: Vector2i):
	var t0 := Time.get_ticks_usec()
	_commit(k)
	_cache_queue(k)
	_slow("commit", Time.get_ticks_usec() - t0)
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
	if not _cur.is_empty() and _cur.k == k:  # half built: drop the rest and its open SurfaceTools
		_cur = {}
		for key in sts.keys():
			if sts[key][4] == k:
				sts.erase(key)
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
const MOB_SMALL := 512  # px: foliage (leaf atlases, impostors) and street props on Low / mobile (memory, perf round)
const MOB_TEX = ["albedo_texture", "normal_texture", "orm_texture", "roughness_texture", "metallic_texture", "emission_texture", "ao_texture"]
func _mob(t: Texture2D, cap := MOB_MAX) -> Texture2D:
	var key := (t.resource_path if t.resource_path != "" else str(t.get_instance_id())) + "@%d" % cap
	var wr: WeakRef = _half.get(key)
	var h: Texture2D = wr.get_ref() if wr else null
	if h:
		return h
	if t.get_width() <= cap and t.get_height() <= cap:
		return t  # imports are capped at 1024 (hero landmarks 2048): only maps over the cap lose levels, no readback
	var img := t.get_image()
	if img == null or not img.has_mipmaps():
		return t
	var lv := 1
	while (img.get_width() >> lv) > cap or (img.get_height() >> lv) > cap:
		lv += 1
	var small := Image.create_from_data(img.get_width() >> lv, img.get_height() >> lv, true, img.get_format(), img.get_data().slice(img.get_mipmap_offset(lv)))
	h = ImageTexture.create_from_image(small)
	_half[key] = weakref(h)
	return h

func _mob_mat(m: Material, cap := MOB_MAX):
	if density >= 1.0 or server or m == null:
		return
	if m is BaseMaterial3D:
		for p in MOB_TEX:
			var t = m.get(p)
			if t is CompressedTexture2D:
				m.set(p, _mob(t, cap))
	elif m is ShaderMaterial and m.shader:
		for u in m.shader.get_shader_uniform_list():
			var t = m.get_shader_parameter(u.name)
			if t is CompressedTexture2D:
				m.set_shader_parameter(u.name, _mob(t, cap))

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
	# world-content round (High on the Mobile renderer): the Mobile renderer lights a mesh with at most 8 omni lights, so a
	# tile-wide street or trail mesh showed a few lamp pools at night; below Ultra (Forward+, clustered) they are cut into
	# SPLIT_M pieces ("streets+<sx>+<sz>"), each seeing the lamps round it
	if (street or kind == "trail") and fx_quality != "Ultra":
		var sc := Vector2i((p / SPLIT_M).floor())
		group += "+%d+%d" % [sc.x, sc.y]
	var key := "%s|%d|%d" % [group, k.x, k.y]
	if not sts.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts[key] = [st, c, vcol, group, k]
	if street:
		sts[key][0].set_color(_street_col(kind))  # for the vertices this caller adds next
	return sts[key][0]

# One mesh per (kind, tile); buildings also give the tile its trimesh collider.
func _commit_key(key: String):
	if sts.has(key):
		var e: Array = sts[key]
		_commit_entry(key, e)

func _commit(only = null):
	for key in sts.keys():
		var e: Array = sts[key]
		if only != null and e[4] != only:
			continue
		_commit_entry(key, e)

func _commit_entry(key: String, e: Array):
	sts.erase(key)
	var st: SurfaceTool = e[0]
	st.generate_normals()
	var mesh := st.commit()
	if mesh.get_surface_count() == 0:
		return  # nothing drawn in this piece (a split street cell whose pieces were all cut)
	_mesh_node(e[3], e[4], mesh, e[1], e[2])
	if _cache_dir != "" and not _cache_man.has(e[4]):  # the tile cache: saved a mesh per frame after the tile (_cache_step)
		_cache_new.get_or_add(e[4], []).append([e[3], mesh, e[1], e[2]])

const SPLIT_M := 64.0
static var _kind_re: RegEx
static func kind_of(n: String) -> String:  # a tile mesh's kind from its node name ("streets_s3x-8_0_-1" -> "streets")
	if _kind_re == null:
		_kind_re = RegEx.create_from_string("_s-?\\d+x-?\\d+$")
	return _kind_re.sub(n.rsplit("_", true, 2)[0], "")
func _mesh_node(kind_sub: String, k: Vector2i, mesh: Mesh, col: Color, vcol: bool):
	var kind := kind_sub.get_slice("+", 0)
	var m := MeshInstance3D.new()
	# a split piece: "<kind>_s<sx>x<sz>_<x>_<y>" (checks: world_builder.kind_of(name) strips the piece)
	m.name = "%s_%d_%d" % [kind, k.x, k.y] if kind == kind_sub else "%s_s%sx%s_%d_%d" % [kind, kind_sub.get_slice("+", 1), kind_sub.get_slice("+", 2), k.x, k.y]
	m.mesh = mesh
	var sm := _surf(kind)
	m.material_override = sm if sm else (_water_mat() if kind in ["water", "river"] else (_bld_mat() if kind == "buildings" else _mat(col, vcol)))
	m.visibility_range_end = RANGE.buildings if kind == "buildings" else RANGE.roads
	if kind != "buildings":  # flat ground ribbons and patches: no shadow-map passes (they only receive)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tile(k).add_child(m)
	if kind == "buildings":  # the trimesh collider is made when the tile's body joins the tree (update_colliders)
		var cs := CollisionShape3D.new()
		cs.set_meta("trimesh", m.mesh)
		_body(Vector3((k.x + 0.5) * TILE, 0, (k.y + 0.5) * TILE)).add_child(cs)

# --- tile mesh cache (perf round, Bennett: "later launches load instead of rebuild") ---------------------------------
# The meshes a tile's geometry emitters make (streets, trail, shoulders, river, banks, water, box buildings, painted
# codes: CACHED_EMIT) are saved after its first build to user://cache/tiles/<md5 of the data files, CACHE_VER, the
# game version and tier>/<x>_<y>_<kind>.res plus a <x>_<y>.txt manifest (written last: a tile is cached only once all
# of its meshes are); when it streams in again, on this or a later launch, the manifest's meshes are loaded instead of
# running those emitters. Other data (world.json, footprints, heightmap, code) change the hash; stale sets are
# deleted. Off on servers, headless (the dummy renderer has no mesh data) and with -- --no-tile-cache.
const CACHE_VER := "world1"
const CACHED_EMIT := ["_ribbon_emit", "_polys_emit", "_boxes_emit", "_water_emit", "_marks_emit"]
const CACHE_DATA := ["res://data/world.json", "res://data/buildings.bin", "res://data/landmarks.json", "res://data/places.json",
	"res://data/heightmap_4m.bin", "res://data/trees_inventory.bin", "res://data/content/profiles.json", "res://world/world_builder.gd"]
var _cache_dir := ""   # "" = off
var _cache_man := {}   # Vector2i -> [[kind, color, vcol], ...] from the manifests on disk
var _cache_new := {}   # Vector2i -> [[kind, mesh, color, vcol], ...] committed this build, not saved yet
var _save_q := []      # [tile, [[kind, mesh, color, vcol], ...], manifest lines]
var cache_stats := {"loaded": 0, "saved": 0}
func _cache_open(q: String):
	_cache_dir = ""
	_cache_man.clear(); _cache_new.clear(); _save_q.clear()
	if server or DisplayServer.get_name() == "headless" or "--no-tile-cache" in OS.get_cmdline_user_args():
		return
	var sig := "%s|%s|%s|%.2f" % [CACHE_VER, ProjectSettings.get_setting("application/config/version", ""), q, density]
	for f in CACHE_DATA:
		sig += "|" + (FileAccess.get_md5(f) if FileAccess.file_exists(f) else "-")
	var root := "user://cache/tiles"
	var dir := root.path_join(sig.md5_text())
	DirAccess.make_dir_recursive_absolute(dir)
	var d := DirAccess.open(root)
	if d:  # older sets (other data, code or tier): removed
		for sub in d.get_directories():
			if root.path_join(sub) != dir and sub.length() == 32:
				var dd := DirAccess.open(root.path_join(sub))
				for f in (dd.get_files() if dd else PackedStringArray()):
					dd.remove(f)
				d.remove(sub)
	_cache_dir = dir
	var dm := DirAccess.open(dir)
	for f in (dm.get_files() if dm else PackedStringArray()):
		if not f.ends_with(".txt"):
			continue
		var xy := f.trim_suffix(".txt").split("_")
		var lines := []
		for l in FileAccess.get_file_as_string(dir.path_join(f)).split("\n", false):
			var c := l.split("|")
			if c.size() == 3:
				lines.append([c[0], Color.html(c[1]), c[2] == "1"])
		_cache_man[Vector2i(int(xy[0]), int(xy[1]))] = lines
	stats.tile_cache = "%s: %d tiles cached" % [dir.get_file(), _cache_man.size()]

func _cache_load(k: Vector2i):
	var t0 := Time.get_ticks_usec()
	for l in _cache_man[k]:
		var mesh: Mesh = ResourceLoader.load(_cache_dir.path_join("%d_%d_%s.res" % [k.x, k.y, l[0]]), "", ResourceLoader.CACHE_MODE_IGNORE)
		if mesh:
			_mesh_node(l[0], k, mesh, l[1], l[2])
	cache_stats.loaded += 1
	_slow("cache load", Time.get_ticks_usec() - t0)

# A tile's items to run: its deferred emitters, the cached ones replaced by one load when its meshes are on disk.
func _tile_items(k: Vector2i) -> Array:
	if _cache_dir == "" or not _cache_man.has(k):
		return _later[k].duplicate()
	var out := [_cache_load.bind(k)]
	for f: Callable in _later[k]:
		if f.get_method() not in CACHED_EMIT:
			out.append(f)
	return out

func _cache_queue(k: Vector2i):  # a tile finished its first build: its meshes to save
	if _cache_dir == "" or _cache_man.has(k):
		return
	_save_q.append([k, _cache_new.get(k, []), []])
	_cache_new.erase(k)

func _cache_step():  # one mesh a frame; the manifest once the tile's last mesh is written
	if _save_q.is_empty():
		return
	var q: Array = _save_q[0]
	var k: Vector2i = q[0]
	if not q[1].is_empty():
		var e: Array = q[1].pop_back()
		var t0 := Time.get_ticks_usec()
		var ok := ResourceSaver.save(e[1], _cache_dir.path_join("%d_%d_%s.res" % [k.x, k.y, e[0]]), ResourceSaver.FLAG_COMPRESS) == OK
		_slow("cache save " + e[0], Time.get_ticks_usec() - t0)
		if ok:
			q[2].append("%s|%s|%s" % [e[0], e[2].to_html(true), "1" if e[3] else "0"])
		else:
			q[1].clear()
			q[2] = null  # a failed save: no manifest (the tile builds from data next time)
		return
	_save_q.pop_front()
	if q[2] != null:
		var f := FileAccess.open(_cache_dir.path_join("%d_%d.txt" % [k.x, k.y]), FileAccess.WRITE)
		if f:
			f.store_string("\n".join(PackedStringArray(q[2])))
			_cache_man[k] = q[2].map(func(l): var c: PackedStringArray = l.split("|"); return [c[0], Color.html(c[1]), c[2] == "1"])
			cache_stats.saved += 1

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
			for cs in b.get_children():  # box buildings: their trimesh only while near a rider (memory, mobile tier)
				if cs.has_meta("trimesh") and cs.shape == null:
					cs.shape = cs.get_meta("trimesh").create_trimesh_shape()
			_tile(k).add_child(b)
		elif not near and b.get_parent() != null:
			b.get_parent().remove_child(b)
			for cs in b.get_children():
				if cs.has_meta("trimesh"):
					cs.shape = null
		on += int(near)
	stats.collider_tiles_on = on

func _exit_tree():
	for b in tile_bodies.values():
		if b.get_parent() == null:
			b.free()

var _lm_inv := []  # lm_rects' inverse transforms (per footprint)
var _lm_disc := []  # [centre xz, radius] of each lm_rects rect (world), a cheap reject
func _under_landmark(p: Vector2) -> bool:
	if _lm_inv.size() != lm_rects.size():
		_lm_inv = lm_rects.map(func(e): return e[0].affine_inverse())
		_lm_disc = lm_rects.map(func(e):
			var r: Rect2 = e[1]
			var c3: Vector3 = e[0] * Vector3(r.get_center().x, 0, r.get_center().y)
			return [Vector2(c3.x, c3.z), r.size.length() / 2.0 + 1.0])
	for i in lm_rects.size():
		if p.distance_to(_lm_disc[i][0]) > _lm_disc[i][1]:
			continue
		var e: Array = lm_rects[i]
		var l: Vector3 = _lm_inv[i] * Vector3(p.x, 0, p.y)
		if e[1].has_point(Vector2(l.x, l.z)):
			return true
	return false

# Landmark keep-outs (world-content round, Bennett: "Rusty the Rabbit disappeared", under a street tree): every
# landmark glb's footprint (+ 1.5..2 m) and its layout's flat pads block trees (the city inventory too), the canopy
# forest, groundcover and props, as building footprints do.
var lm_keep := []    # PackedVector2Array world rings
var _keep_grid := {} # Vector2i (GCELL) -> [ring]
func _lm_keep_add(xf: Transform3D, r: Rect2):
	var ring := PackedVector2Array()
	for v in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var w3: Vector3 = xf * Vector3(v.x, 0, v.y)
		ring.append(Vector2(w3.x, w3.z))
	lm_keep.append(ring)

func _lm_pads(lm: Dictionary):
	var js := "res://assets/v2/landmarks/%s_layout.json" % lm.id
	if not FileAccess.file_exists(js):
		return
	var lay = JSON.parse_string(FileAccess.get_file_as_string(js))
	if not lay is Dictionary:
		return
	var pads = lay.get("terrain_flat_pads_godot_m", lay.get("terrain_flat_pad_godot_m", []))
	for p in (pads if pads is Array else [pads]):
		if p is Dictionary and p.has("min") and p.has("max"):
			var r := Rect2(Vector2(p.min[0], p.min[2]), Vector2.ZERO).expand(Vector2(p.max[0], p.max[2]))
			if r.get_area() < 20000.0:  # a hero's plaza / platform (not a whole stadium field)
				_lm_keep_add(_lm_xf(lm), r)
		elif p is Dictionary and p.get("shape") == "circle":
			var rad := float(p.radius)
			_lm_keep_add(_lm_xf(lm), Rect2(Vector2(p.centre[0], p.centre[2]) - Vector2.ONE * rad, Vector2.ONE * rad * 2.0))

func _in_keep(p: Vector2) -> bool:
	for ring in _keep_grid.get(_gcell(p), []):
		if Geometry2D.is_point_in_polygon(p, ring):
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
	for r in 4:  # rings of cells outward (7 x 7 at most, as before); a ring r + 1 cell is >= r * CELL away
		if best <= (r - 1) * CELL:
			break
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				for sg in _sg(k + Vector2i(dx, dy)):
					if sg[3]:
						continue
					var cp := Geometry2D.get_closest_point_to_segment(c, sg[0], sg[1])
					var dd := c.distance_to(cp)
					if dd < best:
						best = dd
						var n: Vector2 = (sg[1] - sg[0]).orthogonal().normalized()
						out = n if n.dot(cp - c) >= 0 else -n
	return out

# Kit colliders: the catalog's collision_bounds (Codex mill/house catalogs: shell, roof, porch ... boxes)
# when the v2 module is in use, else one box of `box` size on the ground.
var kit_bounds := {}  # module id -> [[min, max], ...]

var _kit_boxes := {}  # module id -> [[shared BoxShape3D, local Transform3D], ...] from its catalog collision bounds
func _kit(id: String, xf: Transform3D, box: Vector3):
	kits.get_or_add(id, []).append(xf)
	if not _kit_boxes.has(id):
		var bx := []
		if kit_bounds.has(id) and _bld(id).contains("/v2/"):
			for bb in kit_bounds[id]:
				var lo := Vector3(bb[0][0], bb[0][1], bb[0][2])
				var hi := Vector3(bb[1][0], bb[1][1], bb[1][2])
				var cs := BoxShape3D.new()
				cs.size = (hi - lo).abs()
				bx.append([_shapes.get_or_add(["b", cs.size], cs), Transform3D(Basis(), (lo + hi) / 2)])
		_kit_boxes[id] = bx
	if not _kit_boxes[id].is_empty():
		for e in _kit_boxes[id]:
			_collide(e[0], xf * e[1])
		return
	var ent = kit_markers.get(id, {}).get("entrance")
	if id.begins_with("warehouse") and ent is Array and not server:  # a walk-in lobby behind the loading-dock door
		_lobby(xf, box, Vector3(ent[0], ent[1], ent[2]))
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
			kit_markers[md.name] = md.get("markers_godot_m", {})
			if f.begins_with("house") and _has("res://assets/v2/buildings/%s.glb" % md.name):
				house_catalog[md.name] = md

func _front_xf(at: Vector2, front: Vector2) -> Transform3D:
	var z := -Vector3(front.x, 0, front.y)
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), _at(at))

# Mills: largest footprint >= 1000 m2 (not a house/church) within 150 m of each mill landmark becomes
# rows of wings parallel to its longest edge, front row on the road side, fronts (-Z) toward the road;
# smokestack + water tower just outside the two back corners. That footprint gets no extruded box.
const MILL_SKIP = ["house", "residential", "detached", "church", "apartments", "garage"]  # HOUSE_TYPES + non-mill types
func _mills(blds: PackedInt32Array, lms: Array) -> PackedInt32Array:  # footprint indices in, those left out
	if not ResourceLoader.exists(_bld("mill_wing_24m")):
		return blds
	var used := {}
	var near := {}  # Vector2i (400 m, by first point) -> footprint indices: each mill reads the 3 x 3 cells round it
	for i in blds.size():
		near.get_or_add(Vector2i((_fb_first(blds[i]) / 400.0).floor()), []).append(i)
	for lm in lms:
		if not lm.get("mill"):
			continue
		var best := -1
		var best_a := 1000.0
		var cand := []
		var mk := Vector2i((Vector2(lm.x, lm.z) / 400.0).floor())
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				cand.append_array(near.get(mk + Vector2i(dx, dz), []))
		cand.sort()  # the original scan order
		for i in cand:
			if _fb_first(blds[i]).distance_to(Vector2(lm.x, lm.z)) > 400 or used.has(i) or _fb_type(blds[i]) in MILL_SKIP:
				continue  # cheap reject before the polygon work
			var fp := _fb_pts(blds[i])
			var a := _area(fp)
			if a >= best_a and _centroid(fp).distance_to(Vector2(lm.x, lm.z)) < 150:
				best = i
				best_a = a
		if best < 0:
			continue
		used[best] = true
		mill_done[lm.id] = _mill_lot(_fb_pts(blds[best]))
		for i in cand:  # the mill's other big footprints (>= 400 m2 within 150 m): wings only
			if used.has(i) or _fb_first(blds[i]).distance_to(Vector2(lm.x, lm.z)) > 300 or _fb_type(blds[i]) in MILL_SKIP:
				continue
			var fp := _fb_pts(blds[i])
			if _area(fp) >= 400.0 and _centroid(fp).distance_to(Vector2(lm.x, lm.z)) < 150:
				var n := _mill_lot(fp, true)
				if n > 0:
					used[i] = true
					mill_done[lm.id] += n
	var keep := PackedInt32Array()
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
var _styles := []  # house_catalog styles (no _alt), cached
var _style_order := {}  # wanted style -> [it, then every other style]
var house_counts := {}
var _house_spots := {}  # Vector2i (16 m cell) -> [Vector2, alt]

func _house(bld: Dictionary, pts: PackedVector2Array, fronts: Dictionary, alt: bool) -> bool:
	var c := _centroid(Array(pts))
	var near_mill := mills.any(func(m): return c.distance_to(m) < 500)
	var a := _area(pts)
	var t: String = bld.get("type", "")
	var prof: Dictionary = nb_profile(int(bld.get("nb", -1)))
	if not (bld.get("hub") or c.distance_to(_nearest(mills, c)) < 600 or not prof.is_empty()):
		return false
	if not (t in HOUSE_TYPES or (t == "yes" and a >= 45 and a <= 320)):
		return false
	var fk := Vector2i((c / 32.0).floor())  # fronts: 32 m grid of storefront positions (was a scan of all of them per house)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for f: Vector2 in fronts.get(fk + Vector2i(dx, dz), []):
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
						for sg in _sg(_cell(c) + Vector2i(dx, dy)):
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
		if _styles.is_empty():
			_styles = house_catalog.keys().filter(func(k): return not k.ends_with("_alt")).map(func(k): return k.trim_prefix("house_"))
		var styles: Array = _styles
		if not _style_order.has(want):
			_style_order[want] = [want] + styles.filter(func(x): return x != want)
		for style in _style_order[want]:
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
			for sg in _sg(_cell(c) + Vector2i(dx, dy)):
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
	if rng.randf() < 0.3 and _has(FOLIAGE % "shrub_round"):  # foundation plantings on ~30% of lots: 1-2 shrubs in front
		for i in 1 + rng.randi() % 2:  # of the porch, either side of the walk
			var sd := -1.0 if i % 2 == 0 else 1.0
			var q := xf * Vector3(sx + sd * rng.randf_range(2.2, 4.2), 0, -(stairs + rng.randf_range(0.4, 1.0)))
			_shrub(Vector2(q.x, q.z))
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
			var m0: Vector2 = landmarks_xz[lm_id] + Vector2(18, 0)
			if lm_id in FALLS_IDS and falls != null:  # 18 m east of the shared origin is the plunge pool: the bank-top lawns
				var b: Vector3 = falls * Vector3(34.0 if lm_id == "falls_park" else -34.0, 0, -12.0)
				m0 = Vector2(b.x, b.z)
			var mq := _free_near(m0, 15.0)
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
	if _bc_rec:
		_bc_journal.append(["_historic_marker", [xf, title, line], null])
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
	if _bc_rec:
		_bc_journal.append(["_placeholder", [module, xf, size, col, text, cell_key], node])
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
	if not dt_decks.is_empty():
		var dy := deck_top(p)
		if not is_nan(dy):
			return dy
	var fy := falls_y(p) if not _falls_h.is_empty() else NAN
	if not is_nan(fy):
		# a street crossing the footprint's edge (S Main St's approach to its bridge): the street's own level, where the glb's
		# lawn lies lower (the bus dipped to the pool's edge beside the Liberty Bridge)
		if _on_street(p):
			var sy := maxf(fy, terrain.height(p.x, p.y))
			for d in dt_decks:  # ramps up to the city deck's level over the last 20 m (no step onto the bridge)
				var r: Rect2 = d[1]
				if r.grow(20.0).has_point(p):
					var dirc := (r.get_center() - p).normalized()
					for k in 21:  # the first deck cell toward the deck's centre, within 20 m
						var ey := deck_top(p + dirc * float(k))
						if not is_nan(ey) and ey > sy - 0.5:  # (an edge cell of the massing's side is not the deck)
							for k2 in range(1, 4):  # the deck's top just inside its edge
								var e2 := deck_top(p + dirc * float(k + k2))
								if not is_nan(e2):
									ey = maxf(ey, e2)
							sy = maxf(sy, lerpf(ey, sy, float(k) / 20.0))
							break
			return sy
		return fy
	var t: float = terrain.height(p.x, p.y)
	return maxf(t, berm_y(p, under)) if _berm_rect.has_point(p) else t

# --- the walkable surface (world-content round: "bike wheels sink into the ground") ----------------------------------
# The ribbons (trail, streets, walks) are drawn a few cm over the terrain they drape on and have no colliders, so
# riders, NPCs and cars standing on the terrain sank 12-20 cm into them. ground_y() is the top of whatever is drawn
# there: the terrain (the falls_park.glb gorge surface inside its footprint, the Springer embankment), a deck, plus
# the lift of the ribbon at xz. main.ground() (crowd, traffic, content, wildlife) reads it; player.gd raises its
# visual by lift_at() over the terrain collider.
func ground_y(xz: Vector2, under := false, lift := true) -> float:
	if under and _berm_rect.has_point(xz) and in_tunnel(xz):
		lift = false  # the Springer tunnel's own floor: no ribbon there (the street's is above)
	return maxf(surface_y(xz, under), deck_y(xz, under) + (Y.trail if _on_bridge(xz, 2.1) >= 0 and lift else 0.0)) + (lift_at(xz) if lift else 0.0)

func lift_at(xz: Vector2) -> float:
	var best := 0.0
	if _packed:  # a box reject per entry first (this runs for every walker, car and bus as they move)
		var x := xz.x
		var z := xz.y
		for i: int in seg_grid.get(_cell(xz), PackedInt32Array()):
			if _seg_trail[i] != 1:
				continue
			var o := i * 5
			if x < minf(_seg_tab[o], _seg_tab[o + 2]) - 2.75 or x > maxf(_seg_tab[o], _seg_tab[o + 2]) + 2.75 \
					or z < minf(_seg_tab[o + 1], _seg_tab[o + 3]) - 2.75 or z > maxf(_seg_tab[o + 1], _seg_tab[o + 3]) + 2.75:
				continue
			var d := xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, Vector2(_seg_tab[o], _seg_tab[o + 1]), Vector2(_seg_tab[o + 2], _seg_tab[o + 3])))
			if d < 2.05:
				return Y.trail
			if d < 2.75:
				best = Y.shoulder
		for i: int in _cw.get(_gcell(xz), PackedInt32Array()):
			var o := i * 5
			var r: float = _cw_tab[o + 4]
			if x < minf(_cw_tab[o], _cw_tab[o + 2]) - r or x > maxf(_cw_tab[o], _cw_tab[o + 2]) + r \
					or z < minf(_cw_tab[o + 1], _cw_tab[o + 3]) - r or z > maxf(_cw_tab[o + 1], _cw_tab[o + 3]) + r:
				continue
			var d := xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, Vector2(_cw_tab[o], _cw_tab[o + 1]), Vector2(_cw_tab[o + 2], _cw_tab[o + 3])))
			if d < r:
				best = maxf(best, Y.main_walk if _cw_kinds[_cw_ki[i]] == "zone" else Y.roads)
		return best
	for sg in _sg(_cell(xz)):
		if sg[3] and xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, sg[0], sg[1])) < 2.05:
			return Y.trail
	for e in _cws(_gcell(xz)):
		if xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, e[0], e[1])) < e[2]:
			best = maxf(best, Y.main_walk if e[3] == "zone" else Y.roads)
	return best

# falls_park.glb's terrain (its gorge, lawns and walks) as a 1 m height grid in the footprint frame, so the trail and
# everything standing inside the footprint follow the model's surface, not the heightmap it hides (title vista: the
# trail ribbon ran down in the plunge pool).
var _falls_h := PackedFloat32Array()
const FALLS_CELL := 1.0
func _falls_grid(fp: Node3D):
	_falls_h = PackedFloat32Array()
	var mi: MeshInstance3D = fp.find_child("falls_park_terrain", true, false)
	if mi == null or mi.mesh == null:
		return
	var nx := int(FALLS_HALF.x * 2 / FALLS_CELL) + 1
	var nz := int(FALLS_HALF.y * 2 / FALLS_CELL) + 1
	_falls_h.resize(nx * nz)
	_falls_h.fill(-INF)
	var xf := mi.transform
	var par := mi.get_parent()
	while par and par != fp:
		if par is Node3D:
			xf = par.transform * xf
		par = par.get_parent()
	for si in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(si)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix = a[Mesh.ARRAY_INDEX]
		var idx: PackedInt32Array = ix if ix is PackedInt32Array and not ix.is_empty() else PackedInt32Array(range(v.size()))
		for t in range(0, idx.size() - 2, 3):
			var p0: Vector3 = xf * v[idx[t]]
			var p1: Vector3 = xf * v[idx[t + 1]]
			var p2: Vector3 = xf * v[idx[t + 2]]
			var lo := Vector2(minf(p0.x, minf(p1.x, p2.x)), minf(p0.z, minf(p1.z, p2.z)))
			var hi := Vector2(maxf(p0.x, maxf(p1.x, p2.x)), maxf(p0.z, maxf(p1.z, p2.z)))
			var den := (p1.z - p2.z) * (p0.x - p2.x) + (p2.x - p1.x) * (p0.z - p2.z)
			if absf(den) < 1e-9:
				continue
			for gx in range(maxi(0, ceili((lo.x + FALLS_HALF.x) / FALLS_CELL)), mini(nx - 1, floori((hi.x + FALLS_HALF.x) / FALLS_CELL)) + 1):
				for gz in range(maxi(0, ceili((lo.y + FALLS_HALF.y) / FALLS_CELL)), mini(nz - 1, floori((hi.y + FALLS_HALF.y) / FALLS_CELL)) + 1):
					var x := gx * FALLS_CELL - FALLS_HALF.x
					var z := gz * FALLS_CELL - FALLS_HALF.y
					var w0 := ((p1.z - p2.z) * (x - p2.x) + (p2.x - p1.x) * (z - p2.z)) / den
					var w1 := ((p2.z - p0.z) * (x - p2.x) + (p0.x - p2.x) * (z - p2.z)) / den
					var w2 := 1.0 - w0 - w1
					if w0 < -1e-4 or w1 < -1e-4 or w2 < -1e-4:
						continue
					var y := w0 * p0.y + w1 * p1.y + w2 * p2.y
					var k := gz * nx + gx
					if y > _falls_h[k]:
						_falls_h[k] = y
	stats.falls_grid = "%d x %d" % [nx, nz]

# The glb's surface y (world) at p inside the footprint, else NAN.
func falls_y(p: Vector2) -> float:
	if _falls_h.is_empty() or not _in_falls(p):
		return NAN
	var l: Vector3 = _falls_inv * Vector3(p.x, 0, p.y)
	var nx := int(FALLS_HALF.x * 2 / FALLS_CELL) + 1
	var nz := int(FALLS_HALF.y * 2 / FALLS_CELL) + 1
	var u := clampf((l.x + FALLS_HALF.x) / FALLS_CELL, 0.0, nx - 1.001)
	var v := clampf((l.z + FALLS_HALF.y) / FALLS_CELL, 0.0, nz - 1.001)
	var i := int(u)
	var j := int(v)
	var q := [_falls_h[j * nx + i], _falls_h[j * nx + i + 1], _falls_h[(j + 1) * nx + i], _falls_h[(j + 1) * nx + i + 1]]
	if q.any(func(h): return is_inf(h)):
		var m: float = q.max()
		return NAN if is_inf(m) else m + falls.origin.y
	var fu := u - i
	var fv := v - j
	return lerpf(lerpf(q[0], q[1], fu), lerpf(q[2], q[3], fu), fv) + falls.origin.y

func _centroid(pts) -> Vector2:  # Array of [x, z] / Vector2, or a PackedVector2Array
	var c := Vector2.ZERO
	if pts is PackedVector2Array:
		for q in pts:
			c += q
	else:
		for q in pts:
			c += _v2(q)
	return c / maxf(1, pts.size())

func _pv(pts) -> PackedVector2Array:  # footprint points as a PackedVector2Array (buildings.bin gives one already)
	return pts if pts is PackedVector2Array else PackedVector2Array(pts.map(_v2))

var _falls_inv = null  # falls.affine_inverse(), cached (called per footprint point and per scatter candidate)
func _in_falls(p: Vector2) -> bool:
	if falls == null:
		return false
	if _falls_inv == null:
		_falls_inv = falls.affine_inverse()
	if p.distance_squared_to(Vector2(falls.origin.x, falls.origin.z)) > 6400.0:  # 80 m: outside the 124 x 80 m footprint
		return false
	var l: Vector3 = _falls_inv * Vector3(p.x, 0, p.y)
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
		if (hi.x - lo.x + 1) * (hi.y - lo.y + 1) <= 9:
			for x in range(lo.x, hi.x + 1):
				for y in range(lo.y, hi.y + 1):
					seg_grid.get_or_add(Vector2i(x, y), []).append(e)
			continue
		# long diagonal segments: only the cells within `clear` of the segment, not its whole box (mobile memory: the
		# grid held ~2x the entries it needed)
		var seen := {}
		var L := a.distance_to(b)
		var n := ceili(L / (CELL * 0.5)) + 1
		for j in n + 1:
			var q := a.lerp(b, float(j) / n)
			var c0 := _cell(q - Vector2.ONE * (clear + CELL * 0.25))
			var c1 := _cell(q + Vector2.ONE * (clear + CELL * 0.25))
			for x in range(c0.x, c1.x + 1):
				for y in range(c0.y, c1.y + 1):
					var k := Vector2i(x, y)
					if not seen.has(k):
						seen[k] = true
						seg_grid.get_or_add(k, []).append(e)

const GCELL := 64.0  # bld_grid and _cw cells (memory: 4x fewer Dictionary cells than CELL; they stay for the whole game)
func _gcell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / GCELL), floori(p.y / GCELL))

# Memory (mobile tier): after the build both segment grids become a packed table (a.x, a.z, b.x, b.z, width) plus
# per-cell PackedInt32Array indices: they stay for the whole game (lazy forest, sidewalk cuts at tile build, audio's
# surface test, trolley stops) and as Arrays of Arrays of Variants they were ~90 MB. _sg / _cws give the entries as
# before ([a, b, clearance / half width, is_trail / kind]) for the few non-hot readers.
var _packed := false
var _seg_tab := PackedFloat32Array()
var _seg_trail := PackedByteArray()
var _cw_tab := PackedFloat32Array()
var _cw_ki := PackedByteArray()
var _cw_kinds := PackedStringArray()
func _sg(k: Vector2i) -> Array:
	if not _packed:
		return seg_grid.get(k, [])
	var out := []
	for i: int in seg_grid.get(k, PackedInt32Array()):
		var o := i * 5
		out.append([Vector2(_seg_tab[o], _seg_tab[o + 1]), Vector2(_seg_tab[o + 2], _seg_tab[o + 3]), _seg_tab[o + 4], _seg_trail[i] == 1])
	return out

func _cws(k: Vector2i) -> Array:
	if not _packed:
		return _cw.get(k, [])
	var out := []
	for i: int in _cw.get(k, PackedInt32Array()):
		var o := i * 5
		out.append([Vector2(_cw_tab[o], _cw_tab[o + 1]), Vector2(_cw_tab[o + 2], _cw_tab[o + 3]), _cw_tab[o + 4], _cw_kinds[_cw_ki[i]]])
	return out

func _pack_grids():
	if _packed:
		return
	var ids := {}
	var tab := PackedFloat32Array()
	var fl := PackedByteArray()
	var out := {}
	for k in seg_grid:
		var arr := PackedInt32Array()
		for e in seg_grid[k]:
			var i: int = ids.get(e, -1)
			if i < 0:
				i = fl.size()
				ids[e] = i
				tab.append_array([e[0].x, e[0].y, e[1].x, e[1].y, e[2]])
				fl.append(1 if e[3] else 0)
			arr.append(i)
		out[k] = arr
	seg_grid = out
	_seg_tab = tab
	_seg_trail = fl
	ids = {}
	tab = PackedFloat32Array()
	var ki := PackedByteArray()
	var kinds := PackedStringArray()
	out = {}
	for k in _cw:
		var arr := PackedInt32Array()
		for e in _cw[k]:
			var i: int = ids.get(e, -1)
			if i < 0:
				i = ki.size()
				ids[e] = i
				tab.append_array([e[0].x, e[0].y, e[1].x, e[1].y, e[2]])
				var kn: String = e[3]
				if kn not in kinds:
					kinds.append(kn)
				ki.append(kinds.find(kn))
			arr.append(i)
		out[k] = arr
	_cw = out
	_cw_tab = tab
	_cw_ki = ki
	_cw_kinds = kinds
	_packed = true

# audio.gd surface sounds: is xz on a road or trail (within its clearance)?
func on_road(xz: Vector2) -> bool:
	for sg in _sg(_cell(xz)):
		if xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, sg[0], sg[1])) < sg[2]:
			return true
	return false

# checks: every road / trail segment once, as [a, b, clearance, is_trail]
func seg_entries() -> Array:
	var out := []
	if not _packed:
		var seen := {}
		for k in seg_grid:
			for e in seg_grid[k]:
				if not seen.has(e):
					seen[e] = true
					out.append(e)
		return out
	for i in _seg_trail.size():
		var o := i * 5
		out.append([Vector2(_seg_tab[o], _seg_tab[o + 1]), Vector2(_seg_tab[o + 2], _seg_tab[o + 3]), _seg_tab[o + 4], _seg_trail[i] == 1])
	return out

func _index_poly(pts: PackedVector2Array):
	var r := Rect2(pts[0], Vector2.ZERO)
	for q in pts:
		r = r.expand(q)
	var lo := _gcell(r.position)
	var hi := _gcell(r.end)
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			bld_grid.get_or_add(Vector2i(x, y), []).append(pts)

func _free_spot(p: Vector2, check_roads := true) -> bool:
	if not FOCUS.contains(p):
		return false
	if _in_falls(p):
		return false
	var c := _cell(p)
	for poly in bld_grid.get(_gcell(p), []):
		if Geometry2D.is_point_in_polygon(p, poly):
			return false
	if check_roads:
		if _packed:  # after the build (the lazy forest): the packed table, no per-entry Arrays
			for i: int in seg_grid.get(c, PackedInt32Array()):
				var o := i * 5
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(_seg_tab[o], _seg_tab[o + 1]), Vector2(_seg_tab[o + 2], _seg_tab[o + 3]))) < _seg_tab[o + 4]:
					return false
			return true
		for sg in _sg(c):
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
	if nature.get("_trees", 0) >= TREE_CAP or _near_inv(p) or not _free_spot(p):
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

# Shrubs have their own cap (they took the whole GROUND_CAP from the grass, ferns and flowers once every house had some).
const SHRUB_CAP = 14000
func _shrub(p: Vector2):
	if nature.get("_shrubs", 0) < SHRUB_CAP and _free_spot(p):
		nature.get_or_add(SHRUBS[rng.randi() % SHRUBS.size()], []).append(_yaw(p, rng.randf_range(0.8, 1.2)))
		nature._shrubs = nature.get("_shrubs", 0) + 1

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
	_inventory_trees()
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
					if rng.randf() < 0.12 and _has(FOLIAGE % "shrub_round"):
						_shrub(p)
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
	if _has(FOLIAGE % "shrub_round"):  # understory along the trail edges, past the flowers
		_along(w.trail, 22.0 / d, func(p, n):
			if rng.randf() < 0.7:
				_shrub(p + n * rng.randf_range(4.6, 6.5) * (1 if rng.randf() < 0.5 else -1)))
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
	stats.nature = nature.get("_trees", 0) + nature.get("_ground", 0) + nature.get("_shrubs", 0)
	nature.erase("_shrubs")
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
			if _has(lod1):  # LOD1 mid tier + LOD0's shadow twin: merged per species below (draw calls)
				pass
			elif age != "young":  # fallback: the young mesh scaled up to this variant's height
				var k := _height(FOLIAGE % id) / _height(FOLIAGE % young)
				_multimesh("nature_" + id + "_mid", FOLIAGE % young, nature[id].map(func(x): return x.scaled_local(Vector3.ONE * k)), "trees", [t.full, t.young, 0.0])
			else:
				_multimesh("nature_" + id + "_mid", FOLIAGE % id, nature[id], "trees", [t.full, t.young, 0.0])
	var trees := {}
	var l1 := {}
	for id in nature:
		if id.get_slice("_", id.get_slice_count("_") - 1) in ["young", "medium", "mature"] and _has(FOLIAGE % (id + "_lod1")):
			l1[id] = nature[id]  # trees only: the shrubs' _lod1 files are groundcover (drawn by the grass tier)
	var ls := _lod1_by_species(l1)  # one LOD1 MultiMesh per species and cell for the mid tier and the LOD0 shadow twin
	for sp in ls:
		_multimesh("nature_" + sp + "_mid", ls[sp][0], ls[sp][1], "trees", [t.full, t.young, 0.0])
		_multimesh("nature_" + sp + "_shadow", ls[sp][0], ls[sp][1], "trees", [0.0, t.full, 0.0])
	for id in nature:
		if id.get_slice("_", id.get_slice_count("_") - 1) in ["young", "medium", "mature"]:
			trees[id] = nature[id]
	var cs := _cards_by_species(trees)
	for sp in cs:
		var cid: String = cs[sp][0]
		var imp := _impostor_once(cid)
		_multimesh("nature_" + sp + "_card", FOLIAGE % cid, cs[sp][1], "trees", [t.young, t.fade, t.margin], imp[0] if imp else _card(cid), imp[1] if imp else null)
	for id in FOREST_IDS:  # the lazy forest's card materials exist before any tile builds (apply_season tints them)
		var cid := _card_id(id.substr(0, id.rfind("_")))  # <species>_<age> -> the species' card
		if cid != "":
			_impostor_once(cid)
		if _has(FOLIAGE % id):
			_height_c(FOLIAGE % id)  # the per-species LOD1 scale (_lod1_by_species) at stream time: no glb load then
	for m in foliage_mats.values():  # the impostors (every species, loaded above): half size on Low / mobile
		_mob_mat(m, MOB_SMALL)

# Draw calls (perf round): one card MultiMesh per species and cell instead of one per species x age. Every age draws
# the species' medium impostor (else mature / young), each instance scaled by its own impostor's height over the card's,
# so the silhouettes keep their size; at 95-650 m the ages' shapes are indistinguishable.
var _imp_h := {}  # impostor id -> frame height m (from its JSON; -1 = no impostor)
func _imp_height(id: String) -> float:  # without loading the atlases (memory: only the card ids' textures are loaded)
	if not _imp_h.has(id):
		var js := "res://assets/v2/foliage/%s_impostor.json" % id
		if not FileAccess.file_exists(js):
			js = "res://assets/v2/foliage/%s_fall_impostor.json" % id
		var meta = JSON.parse_string(FileAccess.get_file_as_string(js)) if FileAccess.file_exists(js) and _has(js.get_basename() + ".png") else null
		_imp_h[id] = float(meta.frame_height_m) if meta is Dictionary else -1.0
	return _imp_h[id]

var _card_ids := {}
# Draw calls (perf round, Forward+ on the M1 is bound by objects x passes): the LOD1 tier of every age of a species as one
# MultiMesh per cell, the species' medium LOD1 (else another age's) with each instance scaled by its age's LOD0 height
# over the reference's. ids: <species>_<age> -> transforms; out: species -> [lod1 path, transforms].
var _heights := {}
func _height_c(path: String) -> float:
	if not _heights.has(path):
		_heights[path] = _height(path)
	return _heights[path]

func _lod1_by_species(ids: Dictionary) -> Dictionary:
	var out := {}
	for id in ids:
		var age: String = id.get_slice("_", id.get_slice_count("_") - 1)
		var sp: String = id.trim_suffix("_" + age)
		if not out.has(sp):
			var ref := ""
			for a in ["medium", "mature", "young"]:
				if _has(FOLIAGE % (sp + "_" + a + "_lod1")):
					ref = sp + "_" + a
					break
			out[sp] = [FOLIAGE % (ref + "_lod1"), [], ref]
		var e: Array = out[sp]
		var k: float = _height_c(FOLIAGE % id) / maxf(_height_c(FOLIAGE % e[2]), 0.01) if id != e[2] else 1.0
		if is_equal_approx(k, 1.0):
			e[1].append_array(ids[id])
		else:
			for x: Transform3D in ids[id]:
				e[1].append(x.scaled_local(Vector3.ONE * k))
	for sp in out:
		out[sp].resize(2)
	return out

func _card_id(sp: String) -> String:
	if not _card_ids.has(sp):
		_card_ids[sp] = ""
		for age in ["medium", "mature", "young"]:
			if _imp_height(sp + "_" + age) > 0.0:
				_card_ids[sp] = sp + "_" + age
				break
	return _card_ids[sp]

# id (<species>_<age>) -> transforms  ==>  species -> [card id, transforms scaled to the card id's impostor]
func _cards_by_species(ids: Dictionary) -> Dictionary:
	var out := {}
	for id in ids:
		var age: String = id.get_slice("_", id.get_slice_count("_") - 1)
		var sp: String = id.trim_suffix("_" + age)
		var cid := _card_id(sp)
		if cid == "":
			out[id] = [id, ids[id]]  # no impostor: its own crossed card
			continue
		var e: Array = out.get_or_add(sp, [cid, []])
		var k: float = _imp_height(id) / _imp_height(cid) if _imp_height(id) > 0.0 else 1.0
		if is_equal_approx(k, 1.0):
			e[1].append_array(ids[id])
		else:
			for x: Transform3D in ids[id]:
				e[1].append(x.scaled_local(Vector3.ONE * k))
	return out

func _near_inv(p: Vector2) -> bool:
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
		if _in_falls(p) or _in_keep(p):
			continue  # falls_park.glb's own planting beds; a landmark / its pad (Rusty)
		var id: String = "%s_%s" % [meta.models[b[o + 8]], meta.ages[b[o + 9]]]
		nature.get_or_add(id, []).append(_yaw(p, b[o + 10] / 100.0))
		tree_spots.append(p)
		tree_species.append(id)
		_inv_cells.get_or_add(Vector2i((p / 8.0).floor()), PackedVector2Array()).append(p)
		if b[o + 9] > 0:
			_collide(trunk, Transform3D(Basis(), _at(p, 2.0)))
		n += 1
	stats.inventory_trees = n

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
		90:  # riparian (the Reedy and county streams): river birch, red maple, willow oak (ponytail: no sycamore asset yet)
			if _has(FOLIAGE % "river_birch_mature"):
				return "river_birch" if r < 0.35 else ("red_maple" if r < 0.6 else ("willow_oak" if r < 0.9 else "loblolly_pine"))
			return "red_maple" if r < 0.5 else ("willow_oak" if r < 0.9 else "loblolly_pine")
		21, 22, 23, 24:  # town canopy: willow oak and red maple streets, magnolias
			return "willow_oak" if r < 0.5 else ("red_maple" if r < 0.75 else ("southern_magnolia" if r < 0.87 else ("loblolly_pine" if r < 0.95 else "dogwood")))
		_:  # 41 deciduous hardwoods, shrub, the rest
			return "loblolly_pine" if r < 0.2 else ("willow_oak" if r < 0.55 else ("red_maple" if r < 0.88 else "dogwood"))

# Lazy canopy forest (perf round, docs/CHECKPOINT-perf.md): the canopy raster is kept and every tile of the heightmap
# gets a deferred emitter that generates its trees when the tile streams in (seeded by the tile key, so a tile always
# grows the same trees): no 2.4M-cell loop at load and no 789k transforms held in memory. The trees of a tile join
# tree_spots / tree_species the first time it is built (hammocks, tree shake, wildlife); trunk colliders and the three
# draw tiers (LOD0, LOD1, impostor cards) are built with the tile and freed with it.
var _canopy := {}        # {im: Image RG8 (canopy %, NLCD class), o: Vector2, top: Vector2i, px: float}
var _forest_seen := {}   # tile -> true once its trees are in tree_spots
var _forest_trunk: CylinderShape3D
var _forest_n := 0       # trees generated into tree_spots so far
func _forest(w: Dictionary):
	if not _forest_canopy(w):
		return
	var hm: Dictionary = terrain.meta
	var lo := _tkey(Vector2(hm.top_left_x_m, hm.top_left_z_m))
	var hi := _tkey(Vector2(hm.top_left_x_m + hm.cols * hm.px_m, hm.top_left_z_m + hm.rows * hm.px_m))
	for tx in range(lo.x, hi.x + 1):
		for tz in range(lo.y, hi.y + 1):
			_defer(Vector2i(tx, tz), _forest_emit.bind(Vector2i(tx, tz)))
	stats.forest = 0

func _forest_canopy(w: Dictionary) -> bool:  # the canopy raster (the lazy forest reads it as tiles stream in)
	var c: Dictionary = w.get("canopy", {})
	if c.is_empty() or not FileAccess.file_exists(c.file):
		return false
	var im := Image.create_from_data(int(c.cols), int(c.rows), false, Image.FORMAT_RG8,
		FileAccess.get_file_as_bytes(c.file).decompress(int(c.bytes), FileAccess.COMPRESSION_DEFLATE))
	var cpx := float(c.px_m)
	if density < 1.0:  # Low / mobile (39 m forest grid): the raster at 16 m, a quarter of the memory
		im.resize(im.get_width() / 2, im.get_height() / 2, Image.INTERPOLATE_NEAREST)
		cpx *= 2.0
	_canopy = {"im": im, "o": Vector2(c.top_left_x_m, c.top_left_z_m), "top": Vector2i(im.get_width() - 1, im.get_height() - 1), "px": cpx}
	_forest_trunk = CylinderShape3D.new()
	_forest_trunk.radius = 0.3
	_forest_trunk.height = 4.0
	return true

# The trees of tile k: [id -> Array[Transform3D], PackedVector2Array spots, PackedStringArray species, trunk origins].
# A tile-local jittered FOREST_STEP grid (x 3.0 on Low / mobile), a tree where rand < smoothstep(25, 80, canopy %) (x 0.6
# in NLCD developed classes, whose yards and streets already get trees), _free_spot, at most FOREST_TILE_CAP per tile.
func _forest_gen(k: Vector2i) -> Array:
	var ids := {}
	var spots := PackedVector2Array()
	var species := PackedStringArray()
	var trunks := PackedVector3Array()
	if _canopy.is_empty():
		return [ids, spots, species, trunks]
	var r := RandomNumberGenerator.new()
	r.seed = hash(k) ^ 0x5EED
	var im: Image = _canopy.im
	var o: Vector2 = _canopy.o
	var top: Vector2i = _canopy.top
	var cpx: float = _canopy.px
	var g := FOREST_STEP * (1.0 if density >= 1.0 else 3.0)
	var tcap: int = FOREST_TILE_CAP.High if density >= 1.0 else FOREST_TILE_CAP.Low
	var t0 := Vector2(k) * TILE
	var cells := ceili(TILE / g)
	var n := 0
	for i in cells:
		for j in cells:
			var p := t0 + (Vector2(i, j) + Vector2(r.randf(), r.randf())) * g
			var u := r.randf()
			if p.x >= t0.x + TILE or p.y >= t0.y + TILE:
				continue
			var v := im.get_pixelv(Vector2i(((p - o) / cpx).floor()).clamp(Vector2i.ZERO, top))
			var cov := v.r * 255.0
			if cov < 25.0:
				continue
			var cls := roundi(v.g * 255.0)
			if u >= smoothstep(25.0, 80.0, cov) * (0.6 if cls >= 21 and cls <= 24 else 1.0) or n >= tcap or _near_inv(p) or not _free_spot(p):
				continue
			n += 1
			var sp := _forest_species(cls, r.randf())
			var ar := r.randi() % 100
			var age := "young" if ar < AGES[0][1] else ("medium" if ar < AGES[0][1] + AGES[1][1] else "mature")
			var id := sp + "_" + age
			ids.get_or_add(id, []).append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.85, 1.2)), _at(p)))
			spots.append(p)
			species.append(id)
			if age != "young":
				trunks.append(_at(p, 2.0))
	return [ids, spots, species, trunks]

# tree_spots indices within r of p (wildlife perches, squirrels): a 64 m grid instead of a scan of every tree.
func trees_near(p: Vector2, r: float) -> PackedInt32Array:
	for i in range(_tree_indexed, tree_spots.size()):
		_tree_grid.get_or_add(Vector2i((tree_spots[i] / 64.0).floor()), []).append(i)
	_tree_indexed = tree_spots.size()
	var out := PackedInt32Array()
	var lo := Vector2i(((p - Vector2.ONE * r) / 64.0).floor())
	var hi := Vector2i(((p + Vector2.ONE * r) / 64.0).floor())
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			for i: int in _tree_grid.get(Vector2i(x, z), []):
				if tree_spots[i].distance_to(p) < r:
					out.append(i)
	return out

# Checks and stills: the forest trees of every tile within r of c (data only, nothing built).
func forest_data(c: Vector2, r: float) -> Dictionary:
	var out := {}
	var lo := _tkey(c - Vector2.ONE * r)
	var hi := _tkey(c + Vector2.ONE * r)
	for tx in range(lo.x, hi.x + 1):
		for tz in range(lo.y, hi.y + 1):
			var ids: Dictionary = _forest_gen(Vector2i(tx, tz))[0]
			for id in ids:
				out.get_or_add(id, []).append_array(ids[id])
	return out

func _forest_emit(k: Vector2i) -> Array:
	var f := _forest_gen(k)
	var ids: Dictionary = f[0]
	var out := []
	if ids.is_empty():
		return out
	if not _forest_seen.has(k):
		_forest_seen[k] = true
		tree_spots.append_array(f[1])
		tree_species.append_array(f[2])
		_forest_n += f[1].size()
		stats.forest = _forest_n
	if not tile_bodies.has(k):
		tile_bodies[k] = StaticBody3D.new()
		tile_bodies[k].name = "colliders"
	for q: Vector3 in f[3]:
		var cs := CollisionShape3D.new()
		cs.shape = _forest_trunk
		cs.position = q
		tile_bodies[k].add_child(cs)
	if server:
		return out
	var ft: Dictionary = FOREST_TIERS.Low if density < 1.0 else FOREST_TIERS.High
	for id in ids:
		var ts: Array = ids[id]
		var groups := {}
		for i in ts.size():
			groups.get_or_add(_tkey(Vector2(ts[i].origin.x, ts[i].origin.z), CELLS.trees), PackedInt32Array()).append(i)
		var lod1: String = FOLIAGE % (id + "_lod1")
		var specs := [["nature_f_" + id, FOLIAGE % id, "trees", [0.0, ft.full, 0.0], null, null, [], "", ts]]
		if not _has(lod1):
			specs.append(["nature_f_" + id + "_mid", FOLIAGE % id, "trees", [ft.full, ft.young, 0.0], null, null, [], "", ts])
		for cell: Vector2i in groups:
			for sp in specs:
				out.append(_mm_build.bind(sp, cell, groups[cell]))
	var l1 := {}
	for id in ids:
		if _has(FOLIAGE % (id + "_lod1")):
			l1[id] = ids[id]
	var ls := _lod1_by_species(l1)  # LOD1 mid tier + LOD0's shadow twin, one MultiMesh per species and cell
	for sp in ls:
		var lts: Array = ls[sp][1]
		var lg := {}
		for i in lts.size():
			lg.get_or_add(_tkey(Vector2(lts[i].origin.x, lts[i].origin.z), CELLS.trees), PackedInt32Array()).append(i)
		for spec in [["nature_f_" + sp + "_mid", ls[sp][0], "trees", [ft.full, ft.young, 0.0], null, null, [], "", lts],
				["nature_f_" + sp + "_shadow", ls[sp][0], "trees", [0.0, ft.full, 0.0], null, null, [], "", lts]]:
			for cell: Vector2i in lg:
				out.append(_mm_build.bind(spec, cell, lg[cell]))
	var cs := _cards_by_species(ids)  # impostor cards: one MultiMesh per species and cell
	for sp in cs:
		var cid: String = cs[sp][0]
		var cts: Array = cs[sp][1]
		var imp := _impostor_once(cid)
		var spec := ["nature_f_" + sp + "_card", FOLIAGE % cid, "trees", [ft.young, ft.fade, ft.margin], imp[0] if imp else _card(cid), imp[1] if imp else null, [], "", cts]
		var cg := {}
		for i in cts.size():
			cg.get_or_add(_tkey(Vector2(cts[i].origin.x, cts[i].origin.z), CELLS.trees), PackedInt32Array()).append(i)
		for cell: Vector2i in cg:
			out.append(_mm_build.bind(spec, cell, cg[cell]))
	return out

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
	m.set_shader_parameter("albedo_tex", TexAlias.tex(js.get_basename() + ".png"))
	m.set_shader_parameter("normal_tex", TexAlias.tex(js.get_basename() + "_normal.png"))
	m.set_shader_parameter("frame_w", meta.frame_width_m)
	m.set_shader_parameter("frame_h", meta.frame_height_m)
	m.set_shader_parameter("center_h", meta.center_height_m)
	m.set_shader_parameter("alpha_cut", meta.get("alpha_cutoff", 0.5))
	foliage_mats["impostor:" + id] = m
	q.set_meta("srs_src", ["imp", id])  # the build cache names it by its foliage id
	m.set_meta("srs_src", ["imp_mat", id])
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
	mesh.set_meta("srs_src", ["card", id])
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

func _lamp_id(p: Vector2, main_segs) -> String:  # main_segs: a _seg_index(.., 25) of the Main St segments
	if not _has("res://assets/v2/props/lamp_post_main_st.glb"):
		return "lamp_post"
	if p.distance_to(landmarks_xz.get("cultural_corridor", Vector2.INF)) < 300.0:
		return "lamp_post_main_st"
	for sg in (main_segs.get(_cell(p), []) if main_segs is Dictionary else main_segs):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])) < 25.0:
			return "lamp_post_main_st"
	return "lamp_post_cobra"

# A Duke pole (world-content round: "street lights in the middle of roads"): inside a carriageway it moves to the
# nearest kerb line (half width + 0.6 m, the side it stands on); never on the trail (out to 3.3 m from its centre
# line); INF when no spot within a few moves is clear of both (a junction's middle).
func _lamp_fix(p: Vector2) -> Vector2:
	var q := p
	for it in 4:
		var moved := false
		for e in _cws(_gcell(q)):
			if e[3] == "zone":
				continue  # Main St's walks: lamps belong there
			var cp := Geometry2D.get_closest_point_to_segment(q, e[0], e[1])
			var d := q.distance_to(cp)
			if d < e[2] + 0.3:
				var n: Vector2 = (q - cp).normalized() if d > 0.05 else (e[1] - e[0]).normalized().orthogonal()
				q = cp + n * (e[2] + 0.6)
				moved = true
				stats.lamps_snapped = stats.get("lamps_snapped", 0) + int(it == 0)
				break
		if not moved:
			for sg in _sg(_cell(q)):
				if not sg[3]:
					continue
				var cp := Geometry2D.get_closest_point_to_segment(q, sg[0], sg[1])
				var d := q.distance_to(cp)
				if d < 3.0:
					var n: Vector2 = (q - cp).normalized() if d > 0.05 else (sg[1] - sg[0]).normalized().orthogonal()
					q = cp + n * 3.3
					moved = true
					stats.lamps_off_trail = stats.get("lamps_off_trail", 0) + int(it == 0)
					break
		if not moved:
			return q
	return Vector2.INF

func _furniture(w: Dictionary):
	if not ResourceLoader.exists(PROPS % "lamp_post"):
		return
	# lamp posts: _duke_lamps (in the build cache's span; world-content round)
	var ft := Time.get_ticks_usec()
	var fms := {}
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
			for sg in _sg(_cell((a + b) / 2)):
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
	fms.signs_kiosks = (Time.get_ticks_usec() - ft) / 1000
	ft = Time.get_ticks_usec()
	# mile signposts: _trail_marks (official mileage)
	_street_props(w)
	fms.street_props = (Time.get_ticks_usec() - ft) / 1000
	ft = Time.get_ticks_usec()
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
	fms.planters_galleries = (Time.get_ticks_usec() - ft) / 1000
	ft = Time.get_ticks_usec()
	_lamp_setup()
	fms.lamp_setup = (Time.get_ticks_usec() - ft) / 1000
	ft = Time.get_ticks_usec()
	stats.furniture_ms = fms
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

# The Duke Energy lamp points (tools/bwg), deduped, off the carriageways and the trail, facing the nearest road; else v1's
# every 20 m both sides of Main St downtown (called at the end of the cached span: ~1.3 s of the build, pure data).
func _duke_lamps(w: Dictionary):
	if not ResourceLoader.exists(PROPS % "lamp_post"):
		return
	var main_segs := _seg_index(_segments(w.roads, func(r): return r.get("name", "") in MAIN and _v2(r.pts[0]).distance_to(landmarks_xz.get("main_street", Vector2.ZERO)) < 1500), 25.0)
	var lamp_seen := {}  # 2 m cells: Duke's layer lists some poles twice (dedupe within 2 m)
	for q in w.get("lamps", []):
		var lp := _lamp_fix(_v2(q))
		if lp == Vector2.INF:
			stats.lamps_dropped = stats.get("lamps_dropped", 0) + 1
			continue
		var lk := Vector2i((lp / 2.0).floor())
		var dup := false
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for o: Vector2 in lamp_seen.get(lk + Vector2i(dx, dz), []):
					dup = dup or o.distance_to(lp) < 2.0
		if dup:
			stats.lamps_deduped = stats.get("lamps_deduped", 0) + 1
			continue
		lamp_seen.get_or_add(lk, []).append(lp)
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

# v2 street props that are more than decoration (Codex street_prop_catalog.json).
#  picnic tables in parks (1 per 5000 m2, max 4); seats of benches + tables for sitting;
#  food trucks (fictional vendors, restaurant menus) at Falls Park, Unity Park and Main St;
#  Saturday Market: 8 tents in Main St between Washington St and McBee Ave, Saturdays 8:00-12:00;
#  BCycle stations with docked bikes at the 14 stations (off the ribbons).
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

# Unit vector from c toward the nearest drawn path (trail or street ribbon), and that distance minus its half width.
func _path_dir(c: Vector2) -> Vector2:
	return _path_near(c)[1]

func _path_near(c: Vector2) -> Array:  # [clear m from the nearest ribbon edge (shoulder incl.), unit toward it]
	var best := INF
	var dir := Vector2(0, -1)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for sg in _sg(_cell(c) + Vector2i(dx, dz)):
				var cp := Geometry2D.get_closest_point_to_segment(c, sg[0], sg[1])
				var hw: float = 2.75 if sg[3] else maxf(sg[2] - 1.0, 1.5)  # trail + shoulder; road clearance is hw + 1
				var d := c.distance_to(cp) - hw
				if d < best:
					best = d
					dir = (cp - c).normalized() if c.distance_to(cp) > 0.01 else (sg[1] - sg[0]).normalized().orthogonal()
	return [best, dir]

# BCycle stations (world-content round: "the BCycle station belongs on the curved spur by Rusty, not on the main
# trail"): at the station's own geojson point, unless its 6.7 x 2.8 m footprint (dock + docked bikes, fronts toward the
# nearest path) would lie on a ribbon: then the nearest point (spiral, 0.5 m steps) where it clears every ribbon by 0.3 m.
var bcycle_refs := {}  # geojson point on the trail -> the point on the spur's side the station was placed from (checks)
func _bcycle_spot(q: Vector2) -> Array:
	# a point on the trail ribbon itself (Unity Park - Rusty Rabbit: 1.7 m off the centre line) has no side: the station
	# goes to the side of the nearest other path within 15 m (the curved spur round Rusty), fronts toward that path
	var ref := q
	var spur := Vector2.INF
	var on_trail := false
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for sg in _sg(_cell(q) + Vector2i(dx, dz)):
				if sg[3] and q.distance_to(Geometry2D.get_closest_point_to_segment(q, sg[0], sg[1])) < 2.75:
					on_trail = true
	if on_trail:
		var best := 15.0
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for sg in _sg(_cell(q) + Vector2i(dx, dz)):
					if sg[3]:
						continue
					var cp := Geometry2D.get_closest_point_to_segment(q, sg[0], sg[1])
					if cp.distance_to(q) < best:
						best = cp.distance_to(q)
						spur = cp
		if spur != Vector2.INF:  # the spur's body: its vertex within 25 m farthest from the trail (the curve round Rusty)
			var body := spur
			var far := -1.0
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for sg in _sg(_cell(q) + Vector2i(dx, dz)):
						if sg[3]:
							continue
						for v: Vector2 in [sg[0], sg[1]]:
							var tdist := INF
							for tg in _sg(_cell(v)):
								if tg[3]:
									tdist = minf(tdist, v.distance_to(Geometry2D.get_closest_point_to_segment(v, tg[0], tg[1])))
							if v.distance_to(q) < 25.0 and tdist < INF and tdist > far:
								far = tdist
								body = v
			for k in range(5, 12):  # off the trail ribbon toward it
				ref = q + (body - q).normalized() * float(k)
				if _path_near(ref)[0] > 0.8:
					break
			spur = body
	if ref != q:
		bcycle_refs[q] = ref
	for i in 1200:
		var c := ref + Vector2.from_angle(i * 2.39996) * (0.5 * sqrt(float(i)) * 1.2)
		var pn := _path_near(c)
		var fr: Vector2 = pn[1]  # the dock parallel to the nearest path, its bikes toward it
		var ok := _same_side(ref, c, spur != Vector2.INF)  # by the spur: either side of it, never back across the trail
		for k in [Vector2(-3.4, 2.7), Vector2(3.4, 2.7), Vector2(-3.4, -0.35), Vector2(3.4, -0.35), Vector2(0, 2.7), Vector2(0, 0)]:
			var pt: Vector2 = c + fr * k.y + fr.orthogonal() * k.x
			if _path_near(pt)[0] < 0.3 or not _poly_at(pt).is_empty() or _in_keep(pt):  # (a park-sized landmark area is fine)
				ok = false
				break
		if ok:
			return [c, fr]
	return [q, _path_dir(q)]

# true when the move q -> c crosses no trail or street centre line (a station stays on its own side of the path)
func _same_side(q: Vector2, c: Vector2, trail_only := false) -> bool:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for sg in _sg(_cell(q) + Vector2i(dx, dz)):
				if trail_only and not sg[3]:
					continue
				if Geometry2D.segment_intersects_segment(q, c, sg[0], sg[1]) != null:
					return false
	return true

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
		var q := _v2(pl.bcycle[i].xz)  # data/geo/bcycle_stations.geojson (places.json), exactly
		var at := _bcycle_spot(q)
		stats.bcycle_moved_m = maxf(stats.get("bcycle_moved_m", 0.0), at[0].distance_to(q))
		q = at[0]
		var xf := _facing_xf(q, at[1])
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
	# trail counters: removed everywhere (Bennett, world-content round); `counters` stays empty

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

# Shadow casters (perf round): groundcover never casts; foliage casts from its LOD0 tier only (nature 80 m, canopy
# forest 40 m) below Ultra, whose 4 cascades to 500 m keep every tier casting as before.
var fx_quality := "High"  # env.gd desktop tier (Low / Medium / High / Ultra)
# Below Ultra the LOD0 trees (the heaviest shadow casters: ~4 ms of the M1's frame under the Unity Park trail canopy)
# cast through a "_shadow" twin drawing their LOD1 mesh into the shadow maps only.
func _no_shadow(n: String, cat: String) -> bool:
	if cat == "grass" or not n.begins_with("nature_"):
		return cat == "grass"
	if n.ends_with("_shadow"):
		return fx_quality == "Ultra"
	if fx_quality == "Ultra":
		return false
	return n.ends_with("_mid") or n.ends_with("_card") or n.ends_with("_young") or n.ends_with("_medium") or n.ends_with("_mature")

# Night (perf round): the street / cobra / porch lamp pools light everything but visual layer 2, where the trees sit
# below Ultra: lamp light through their alpha-tested crowns was 13 ms of the M1's Main St night frame on the Mobile
# renderer (up to 8 lights per MultiMesh cell, per pixel of leaf overdraw). Sun and moon still light them; the street
# trees read as dark canopies over the lit pavement and facades. Ultra: lamp-lit crowns.
const FOLIAGE_LAYER := 2   # visual layer bit for trees below Ultra
const LAMP_MASK := 0xFFFFF & ~FOLIAGE_LAYER
func _tree_layers(n: String) -> int:
	return FOLIAGE_LAYER if fx_quality != "Ultra" and n.begins_with("nature_") else 1

func _cast_mode(n: String, cat: String) -> int:
	if _no_shadow(n, cat):
		return GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if n.ends_with("_shadow") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func set_quality(q: String):  # env.apply: the tier changed in Settings (or the first-launch probe)
	fx_quality = q
	if terrain and terrain.t3d and "cast_shadows" in terrain.t3d:  # terrain self-shadowing: Ultra only (2-3 ms of shadow passes)
		terrain.t3d.cast_shadows = RenderingServer.SHADOW_CASTING_SETTING_ON if q == "Ultra" else RenderingServer.SHADOW_CASTING_SETTING_OFF
	for t in tiles.values():
		for g in t.get_children():
			if g is MultiMeshInstance3D and g.name.begins_with("nature_"):
				var nm := String(g.name).rsplit("_", true, 2)[0]
				var cat := "trees" if nm.ends_with("_mid") or nm.ends_with("_card") or nm.ends_with("_shadow") or nm.ends_with("_young") or nm.ends_with("_medium") or nm.ends_with("_mature") else "grass"
				g.cast_shadow = _cast_mode(nm, cat)
				g.layers = _tree_layers(nm)

func _mms_emit(tk: Vector2i) -> Array:  # the tile's MultiMesh cells: [spec, cell, instance indices, ...], one item each
	var e: Array = _mms[tk]
	var out := []
	for i in range(0, e.size(), 3):
		out.append(_mm_build.bind(_specs[e[i]], e[i + 1], e[i + 2]))
	return out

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
	var cap := MOB_SMALL if path.contains("/foliage/") or path.contains("/props/") else MOB_MAX
	_mob_mat(e[2], cap)
	for i in e[0].get_surface_count():
		_mob_mat(e[0].surface_get_material(i), cap)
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
	# the whole instance buffer at once (perf round: set_instance_transform per instance was most of a tile's build):
	# per instance the 3 x 4 transform rows, then the custom data (MultiMesh buffer layout)
	var stride := 12 + (4 if customs else 0)
	var buf := PackedFloat32Array()
	buf.resize(idx.size() * stride)
	var c := Vector3.ZERO
	var mt: Transform3D = sm[1]
	var o := 0
	for i in idx.size():
		var t: Transform3D = ts[idx[i]]
		var x := t * mt
		var b := x.basis
		buf[o] = b.x.x; buf[o + 1] = b.y.x; buf[o + 2] = b.z.x; buf[o + 3] = x.origin.x
		buf[o + 4] = b.x.y; buf[o + 5] = b.y.y; buf[o + 6] = b.z.y; buf[o + 7] = x.origin.y
		buf[o + 8] = b.x.z; buf[o + 9] = b.y.z; buf[o + 10] = b.z.z; buf[o + 11] = x.origin.z
		if customs:
			var cd: Color = customs[idx[i]]
			buf[o + 12] = cd.r; buf[o + 13] = cd.g; buf[o + 14] = cd.b; buf[o + 15] = cd.a
		o += stride
		c += t.origin
	mmi.multimesh.buffer = buf
	var lo := 0.6 if density < 1.0 and cat in ["buildings", "houses", "mills", "props"] else 1.0  # Low / mobile: shorter
	mmi.visibility_range_end = RANGE[cat] * lo
	if vis:
		mmi.visibility_range_begin = vis[0] * lo
		mmi.visibility_range_end = vis[1] * lo
		mmi.visibility_range_end_margin = vis[2]
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if vis[2] > 0 else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mmi.cast_shadow = _cast_mode(n, cat)
	mmi.layers = _tree_layers(n)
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
		sl.light_cull_mask = LAMP_MASK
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
		l.light_cull_mask = LAMP_MASK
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
		l.light_cull_mask = LAMP_MASK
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
	var pp: Array = PORCH_POOL.Low if density < 1.0 else PORCH_POOL.High
	var porches: Array = _near(porch_grid, cam, pp[1]) if on else []
	var cobras: Array = _near(cobra_grid, cam, pool[1]) if on else []
	if _mobile_rd():
		# world-content round (High on the Mobile renderer): it lights a mesh with at most MOBILE_LIGHTS omni and as many
		# spot lights, and with more of them paired it lit none (Main St at night read unlit); so only the nearest
		# lamps + porch lights (hero omni lights in range count against it) and the nearest cobra spots are on
		var cap := maxi(0, MOBILE_LIGHTS - _hero_lit(cam))
		near = near.slice(0, cap)
		porches.sort_custom(func(a, b): return a.distance_squared_to(cam) < b.distance_squared_to(cam))
		porches = porches.slice(0, maxi(0, cap - near.size()))
		cobras.sort_custom(func(a, b): return a.distance_squared_to(cam) < b.distance_squared_to(cam))
		cobras = cobras.slice(0, MOBILE_LIGHTS)
	lit_lamps = _retarget(near, lamp_pool, (1.8 if _mobile_rd() else 1.4) * nt)
	lit_cobras = _retarget(cobras, cobra_pool, 2.0 * nt)
	lit_porches = _retarget(porches, porch_pool, 0.5 * nt)

const MOBILE_LIGHTS := 8
var _mrd = null
func _mobile_rd() -> bool:
	if _mrd == null:
		_mrd = RenderingServer.get_current_rendering_method() != "forward_plus"
	return _mrd

func _hero_lit(cam: Vector3) -> int:
	var n := 0
	for id in hero_lights:
		for l: Light3D in hero_lights[id]:
			if l.visible and l is OmniLight3D and l.global_position.distance_to(cam) < 200.0:
				n += 1
	return n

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
		_mob_mat(m, MOB_SMALL)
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
	for idx in place:
		var c: Dictionary = atlas.cells[idx]
		var groups := {}
		for xf: Transform3D in place[idx]:
			groups.get_or_add(_tkey(Vector2(xf.origin.x, xf.origin.z), 128.0), []).append(xf)
		for k: Vector2i in groups:
			_defer(_tkey((Vector2(k) + Vector2.ONE * 0.5) * 128.0), _litter.bind(idx, k, groups[k]))
		leaf_cells[c.species + "_" + c.density] = place[idx].size()

# The litter quad and each atlas cell's material, made once when the first litter cell builds (world-content round: the
# deferred emitters bind data only, so the build cache can store them).
var _litter_quad: PlaneMesh
var _litter_mats := {}
func _litter_mat(idx: int) -> Material:
	if not _litter_mats.has(idx):
		var atlas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/v2/roads/leaf_litter_atlas.json"))
		var c: Dictionary = atlas.cells[idx]
		var m := ORMMaterial3D.new()
		m.albedo_texture = TexAlias.tex("res://assets/v2/roads/leaf_litter_albedo.png")
		m.normal_enabled = true
		m.normal_texture = TexAlias.tex("res://assets/v2/roads/leaf_litter_normal.png")
		m.orm_texture = TexAlias.tex("res://assets/v2/roads/leaf_litter_orm.png")
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = float(atlas.get("alpha_cutoff", 0.5))
		m.uv1_scale = Vector3(c.uv_size[0], c.uv_size[1], 1)
		m.uv1_offset = Vector3(c.uv_top_left[0], c.uv_top_left[1], 0)
		_litter_mats[idx] = m
	return _litter_mats[idx]

func _litter(idx: int, k: Vector2i, xfs: Array):
	if _litter_quad == null:
		_litter_quad = PlaneMesh.new()
		_litter_quad.size = Vector2(2, 2)
	var quad: Mesh = _litter_quad
	var m: Material = _litter_mat(idx)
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
	m.set_shader_parameter("albedo_tex", TexAlias.tex(png))
	m.set_shader_parameter("normal_tex", TexAlias.tex(js.get_basename() + "_normal.png"))
	m.set_shader_parameter("frame_w", meta.frame_width_m)
	m.set_shader_parameter("frame_h", meta.frame_height_m)
	m.set_shader_parameter("center_h", meta.center_height_m)
	m.set_meta("atlas", png)

var _bmat: ShaderMaterial
func _bld_mat() -> ShaderMaterial:  # footprint boxes: colour block + trim + windows (building.gdshader)
	if _bmat == null:
		_bmat = ShaderMaterial.new()
		_bmat.shader = load("res://world/building.gdshader")
	return _bmat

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
			if skip_falls and _in_falls((a + b) / 2) and (kind in ["river", "riverbank"] or (is_nan(deck_top((a + b) / 2)) and not _street_over_falls((a + b) / 2))):
				continue  # (streets on the city's S Main St bridge deck are drawn)
			if kind in ["river", "riverbank"] and _at_crossing(a, b, 0.0 if kind == "river" else 9.0):
				river_gaps += 1
				continue  # a street crosses here on its level fill: the water passes under it, not over the road
			var k := _tkey((a + b) / 2)
			if not per.has(k):
				per[k] = []
			per[k].append(li)
			per[k].append(i)
	for k in per:  # packed (memory: a Variant per int before), bound once complete
		_defer(k, _ribbon_emit.bind(pi, PackedInt32Array(per[k])))

# World-content round (the title vista: a Greenlink bus in the river under the Liberty Bridge): the carve keeps every
# street crossing's ground (tools/osm river_carve), so the river ribbon is left out where a street crosses it (the street's
# half width + 2 m either side of its line): the water reads as passing under the road, never drawn over it.
var river_gaps := 0
var _river_x := []  # [crossing point, street half width] (lazy)
func _at_crossing(a: Vector2, b: Vector2, extra := 0.0) -> bool:  # does river segment a-b pass under a street crossing?
	if _river_x.is_empty():
		_river_x.append([Vector2.INF, 0.0])
		for l: PackedVector2Array in _river_lines:
			for i in l.size() - 1:
				var seen := {}
				for c in [_cell(l[i]), _cell(l[i + 1]), _cell((l[i] + l[i + 1]) / 2.0)]:
					for sg in _sg(c):
						if sg[3] or seen.has(sg):
							continue
						seen[sg] = true
						var x = Geometry2D.segment_intersects_segment(l[i], l[i + 1], sg[0], sg[1])
						if x != null:
							_river_x.append([x, sg[2] - 1.0])
	for e in _river_x:
		if Geometry2D.get_closest_point_to_segment(e[0], a, b).distance_to(e[0]) < e[1] + 2.0 + extra:
			return true
	return false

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
# Returns the rest as a follow-up item once ITEM_US is spent (the streaming pump's per-frame budget: a tile's street
# ribbons took up to ~100 ms in one piece).
const ITEM_US := 2500
func _ribbon_emit(pi: int, recs: PackedInt32Array) -> Array:
	var t_start := Time.get_ticks_usec()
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
							if not pieces.is_empty() and absf(pieces[-1][1] - s0) < 1e-6:
								pieces[-1][1] = s1  # world-content round: runs of kept 1.5 m pieces as one piece (a third of the tile build time)
							else:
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
			if j < recs.size() and Time.get_ticks_usec() - t_start > ITEM_US:
				return [_ribbon_emit.bind(pi, recs.slice(j))]
	return []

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
	if _packed:  # world-content round: the packed table directly (_cws built an Array per entry per 1.5 m piece: the
		# sidewalk emitter was ~55 % of all tile building)
		var zi := _cw_kinds.find("zone")
		var mi := _cw_kinds.find("main_st")
		for i: int in _cw.get(_gcell(p), PackedInt32Array()):
			var o := i * 5
			var ki: int = _cw_ki[i]
			var r: float = _cw_tab[o + 4]
			if ki == zi:
				if kind != "sidewalk":
					continue
			elif kind == "shoulder":
				r += 0.35
			elif kind == "main_walk" and ki == mi:
				continue
			else:
				r -= 0.25
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(_cw_tab[o], _cw_tab[o + 1]), Vector2(_cw_tab[o + 2], _cw_tab[o + 3]))) < r + grow:
				return true
		return false
	for e in _cw.get(_gcell(p), []):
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

func _polys_emit(pi: int, idxs: Array, from := 0) -> Array:
	var t_start := Time.get_ticks_usec()
	var P: Array = _passes[pi]
	for n in range(from, idxs.size()):
		var i: int = idxs[n]
		var pts: PackedVector2Array = P[1][i]
		var st := _st(P[0], _centroid(Array(pts)), P[4])
		var idx := Geometry2D.triangulate_polygon(pts)
		var maxe := 3.0 if P[0] in ["junction", "bulbout", "trail"] else DRAPE  # street patches follow the terrain as closely as the ribbons
		_drape_v = 0.78 if P[0] == "trail" else -1.0  # trail junction patches: the plain asphalt between centre and edge
		for t in range(0, idx.size(), 3):
			_drape(st, pts[idx[t]], pts[idx[t + 1]], pts[idx[t + 2]], P[3], 12, maxe)
		_drape_v = -1.0
		if n + 1 < idxs.size() and Time.get_ticks_usec() - t_start > ITEM_US:
			return [_polys_emit.bind(pi, idxs, n + 1)]
	return []

var _drape_v := -1.0
func _drape(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, up: float, depth: int, maxe := DRAPE):
	var ab := a.distance_squared_to(b)
	var bc := b.distance_squared_to(c)
	var ca := c.distance_squared_to(a)
	var m := maxf(ab, maxf(bc, ca))
	if depth == 0 or m <= maxe * maxe:
		if _drape_v >= 0.0:  # UV (x, fixed across), UV2 (no markings, 4 m wide): trail.gdshader's plain asphalt tone
			_tri(st, [a, a.x, _drape_v, 0.0, 4.0], [b, b.x, _drape_v, 0.0, 4.0], [c, c.x, _drape_v, 0.0, 4.0], up, false)
		else:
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
		return 0.0 if _over_river(pts) else 8.5  # S Main's bridge over the Reedy: no parking, trees or planters on it
	if mid.distance_to(landmarks_xz.get("travelers_rest_main_st", Vector2.INF)) < 1000.0:
		return 6.5
	return 0.0

# A way crossing the Reedy (any point within 30 m of its line): S Main St's bridge by Falls Park.
var _river_lines := []
func _over_river(pts: PackedVector2Array) -> bool:
	for q in pts:
		for l in _river_lines:
			for i in l.size() - 1:
				if q.distance_to(Geometry2D.get_closest_point_to_segment(q, l[i], l[i + 1])) < 30.0:
					return true
	return false

func _cw_add(a: Vector2, b: Vector2, r: float, kind: String):
	var lo := _gcell(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * (r + 8.0))
	var hi := _gcell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * (r + 8.0))
	var e := [a, b, r, kind]
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			_cw.get_or_add(Vector2i(x, y), []).append(e)

func _road_net(w: Dictionary):
	_cw.clear()
	_tdup.clear()
	road_stats = {}
	sign_stats = {}
	_sig_grid = {}
	for s in w.get("signals", []):
		var sp := _v2(s)
		_sig_grid.get_or_add(_cell(sp), []).append(sp)
	sign_stats.osm_signal_nodes = w.get("signals", []).size()
	_trail_segs = {}
	for l in w.trail:
		for i in l.size() - 1:
			var a := _v2(l[i])
			var b := _v2(l[i + 1])
			var lo := _cell(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * 3.0)
			var hi := _cell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * 3.0)
			for x in range(lo.x, hi.x + 1):
				for y in range(lo.y, hi.y + 1):
					_trail_segs.get_or_add(Vector2i(x, y), []).append([a, b])
	_river_lines = w.river.map(func(l): return PackedVector2Array(l.map(_v2)))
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
		if r["class"] in ["pedestrian", "cycleway"] and _trail_dup(pts, w.trail):
			road_stats.paths_on_trail = road_stats.get("paths_on_trail", 0) + 1
			continue  # the trail again (OSM double-mapping): the trail ribbon is the path
		var mh := _main_hw(r, pts)
		# the Main St bridge over the Reedy keeps the street's width and walks, as a plain two-way road (no stalls)
		var bridge: bool = mh == 0.0 and r.get("name", "") in MAIN and pts[pts.size() / 2].distance_to(mst) < MAIN_CORE and _over_river(pts)
		var hw: float = mh if mh > 0.0 else (8.5 if bridge else ROAD_W[r["class"]] / 2.0)
		var down: bool = pts[pts.size() / 2].distance_to(mst) < DOWNTOWN_R and not r["class"] in ["pedestrian", "cycleway"]
		var kind: String = "main_st" if mh > 0.0 else ("roads_primary" if bridge else "roads_" + r["class"])
		ways.append([pts, hw, kind, 2.0 if down or mh > 0.0 else 1.0, bridge])
		road_stats.main_bridge = road_stats.get("main_bridge", 0) + int(bridge)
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
	for e in ways.filter(func(e): return e[2] == "main_st" or e[4]):
		var sw := 7.5 if e[1] > 7.0 else 3.5
		for sd in [1.0, -1.0]:
			mw[0].append(e[0]); mw[1].append(sw); mw[2].append(sd * (e[1] + sw / 2.0)); mw[3].append(3.0 if sd > 0.0 else 4.0)
		for i in e[0].size() - 1:
			_cw_add(e[0][i], e[0][i + 1], e[1] + sw + 0.3, "zone")
	_ribbons("main_walk", mw[0], mw[1], Y.main_walk, COL.road, true, mw[2], mw[3])
	_ribbons("sidewalk", _off_trail(w.get("sidewalks", []).filter(func(l): return nb_profile(_nb_at(_v2(l[0]))).get("sidewalks", "one") != "none"), w.trail, 3.4), 1.5, Y.sidewalk, COL.road, true)
	_junctions(ways)
	_ways = ways  # _kerb_props (after the footprints are indexed), then cleared

# Street props (external CC0, docs/CHECKPOINT-external.md): traffic signals on every downtown junction of two or more
# through streets (one pole per arm on the approaching traffic's right kerb, just past the crosswalk, heads toward it;
# four corners on a 4-way), stop signs elsewhere where residential streets meet: every residential arm meeting a bigger
# street, all arms of a residential 4-way, the stem of a residential T. All batched props with a box collider.
const SIGNAL_KINDS = ["main_st", "roads_primary", "roads_secondary", "roads_tertiary", "roads_trunk"]
const STOP_KINDS = ["roads_residential", "roads_unclassified", "roads_living_street"]
# Pack round (docs/CHECKPOINT-pack.md): signals from data first: world.json "signals" (OSM highway=traffic_signals, 462
# nodes in the bounds) mark a junction within SIGNAL_SNAP; every junction of two arterials citywide gets them too (OSM
# misses some); downtown keeps its two-through-streets rule. Stop signs only where the junction is residential /
# tertiary (no arterial arm, no signal), on the residential arms. Nothing on a carriageway or the trail.
const ARTERIAL_KINDS = ["main_st", "roads_primary", "roads_secondary", "roads_trunk"]
const SIGNAL_SNAP := 22.0
var _sig_grid := {}        # 32 m cell -> OSM signal points (world.json "signals")
var _trail_segs := {}      # 32 m cell -> [a, b] trail segments (the prop keep-off; seg_grid has no trail yet here)
var sign_stats := {}       # check_world: signal junctions by source, stop-sign junctions, props dropped off the trail
var _ways := []            # _road_net's ways, until _kerb_props has run
var _works := []           # construction footprints, until _kerb_props has run
var _jgrid := {}           # 32 m cell -> junction points (hydrant spacing)
var street_props := {}     # check_world: placements per prop id

func _junction_props(p: Vector2, arms: Array, ways: Array, downtown: bool):
	var drive := arms.filter(func(a): return not a[5] in ["roads_pedestrian", "roads_cycleway"])
	if drive.size() < 3:
		return
	_jgrid.get_or_add(_cell(p), []).append(p)
	var major := drive.filter(func(a): return a[5] in SIGNAL_KINDS).size()
	var art_arms := drive.filter(func(a): return a[5] in ARTERIAL_KINDS)
	var arterial := art_arms.size()
	# two arterials meet: 3+ arterial arms, or 2 that are not one road running straight through (a side street's T)
	var art_x: bool = arterial >= 3 or (arterial == 2 and art_arms[0][3].dot(art_arms[1][3]) > -0.7)
	var place := func(id: String, a: Array, along: float, side_in: float, box: Vector3):
		var at: Array = _walk_pts(ways[a[0]][0], a[1], a[2], along)
		var q: Vector2 = at[0] + at[1].orthogonal() * (a[4] + side_in)  # right of the traffic driving in (GEO.right)
		if _in_falls(q) or _in_keep(q) or _on_street(q):
			return
		if _on_trail(q):
			sign_stats.off_trail = sign_stats.get("off_trail", 0) + 1
			return
		_prop(id, _facing_xf(q, at[1]), box)
		street_props[id] = street_props.get(id, 0) + 1
	var src := ""
	if _signal_near(p):
		src = "osm"
	elif art_x:
		src = "arterial"
	elif downtown and major >= 2:
		src = "downtown"
	if src != "":
		sign_stats["signals_" + src] = sign_stats.get("signals_" + src, 0) + 1
		if _has("res://assets/v2/props/traffic_signal.glb"):
			for a in drive:
				place.call("traffic_signal", a, a[7] + CROSSWALK_W + 0.8, 0.15 + 0.7, Vector3(0.35, 4.5, 0.35))
		return
	if not _has("res://assets/v2/props/stop_sign.glb") or arterial > 0:
		return
	var minor := drive.filter(func(a): return a[5] in STOP_KINDS)
	if minor.is_empty():
		return
	sign_stats.stop_junctions = sign_stats.get("stop_junctions", 0) + 1
	var signs := minor
	if minor.size() == drive.size() and drive.size() == 3:  # residential T: the stem (the arm not in line with another)
		var best := -2.0
		for a in drive:
			var m := 2.0
			for b in drive:
				if b != a:
					m = minf(m, a[3].dot(b[3]))
			if m > best:
				best = m
				signs = [a]
	for a in signs:
		place.call("stop_sign", a, a[7] + 0.6, 0.9, Vector3(0.12, 2.4, 0.12))

# Hydrants every ~90 m on downtown kerbs (0.6 m in, alternating sides, clear of junctions), dumpsters behind the Main St
# storefront rows (the first free spot 22-40 m back from the walk), cones round the construction footprints' street side.
func _kerb_props():
	var mst: Vector2 = landmarks_xz.get("main_street", Vector2.ZERO)
	var has := func(id): return _has("res://assets/v2/props/%s.glb" % id)
	var ok := func(q: Vector2) -> bool: return _free_spot(q, false) and not _in_keep(q) and not _on_street(q)
	var near_j := func(q: Vector2, r: float) -> bool:
		var c := _cell(q)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for jp: Vector2 in _jgrid.get(c + Vector2i(dx, dz), []):
					if jp.distance_to(q) < r:
						return true
		return false
	for e in _ways:
		var pts: PackedVector2Array = e[0]
		if e[2] in ["roads_pedestrian", "roads_cycleway", "roads_motorway"] or pts[pts.size() / 2].distance_to(mst) > DOWNTOWN_R:
			continue
		var hw: float = e[1]
		var k := [0]
		if has.call("fire_hydrant"):
			_along([pts], 90.0, func(q, n):
				k[0] += 1
				var h: Vector2 = q + n * (hw + 0.6) * (1.0 if k[0] % 2 == 0 else -1.0)
				if not near_j.call(h, 14.0) and ok.call(h):
					_prop("fire_hydrant", _facing_xf(h, -n), Vector3(0.45, 0.8, 0.45))
					street_props.fire_hydrant = street_props.get("fire_hydrant", 0) + 1)
		if e[2] == "main_st" and has.call("dumpster"):
			_along([pts], 45.0, func(q, n):
				for sd in [-1.0, 1.0]:
					for back in [22.0, 28.0, 34.0, 40.0]:
						var dq: Vector2 = q + n * sd * (hw + 7.5 + back)
						if ok.call(dq) and _free_spot(dq):
							_prop("dumpster", _facing_xf(dq, -n * sd), Vector3(1.9, 1.1, 1.2))
							street_props.dumpster = street_props.get("dumpster", 0) + 1
							break)
	_ways = []
	stats.street_props = street_props
	if not has.call("traffic_cone"):
		return
	for pts: PackedVector2Array in _works:
		var c := _centroid(pts)
		var n_c := 0
		for i in pts.size():
			var a := pts[i]
			var b := pts[(i + 1) % pts.size()]
			var L := a.distance_to(b)
			var t := 1.2
			while t < L and n_c < 14:
				var m := a.lerp(b, t / L)
				var q := m + (m - c).normalized() * 1.2
				if _path_near(q)[0] < 5.0 and ok.call(q):  # the street side only
					_prop("traffic_cone", _yaw(q, 1.0), Vector3(0.5, 0.7, 0.5))
					n_c += 1
				t += 2.6
		street_props.traffic_cone = street_props.get("traffic_cone", 0) + n_c
		street_props.works = street_props.get("works", 0) + int(n_c > 0)
	_works.clear()
	stats.street_props = street_props

# World-content round (the pale concrete patches on the trail): OSM maps many SRT stretches a second time as a footway /
# sidewalk. Pieces of a line within `clear` m of the trail centre line are dropped (the trail ribbon is the path there),
# the rest of the line kept as runs.
func _off_trail(lines: Array, trail: Array, clear: float) -> Array:
	var grid := {}
	for l in trail:
		for i in l.size() - 1:
			var a := _v2(l[i])
			var b := _v2(l[i + 1])
			var lo := _cell(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * clear)
			var hi := _cell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * clear)
			for x in range(lo.x, hi.x + 1):
				for y in range(lo.y, hi.y + 1):
					grid.get_or_add(Vector2i(x, y), []).append([a, b])
	var near := func(q: Vector2) -> bool:
		for sg in grid.get(_cell(q), []):
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q, sg[0], sg[1])) < clear:
				return true
		return false
	var out := []
	var dropped := 0
	for l in lines:
		var run := []
		for i in l.size():
			var q := _v2(l[i])
			var bad: bool = near.call(q)
			if not bad and i + 1 < l.size():
				bad = false
			if bad:
				dropped += 1
				if run.size() >= 2:
					out.append(run)
				run = []
			else:
				if not run.is_empty() and i > 0 and near.call((_v2(l[i - 1]) + q) / 2.0):
					if run.size() >= 2:
						out.append(run)
					run = []
				run.append(l[i])
		if run.size() >= 2:
			out.append(run)
	road_stats.sidewalk_pts_on_trail = road_stats.get("sidewalk_pts_on_trail", 0) + dropped
	return out

var _tdup := {}  # 32 m cell -> trail segments (the path-duplicate test)
func _trail_dup(pts: PackedVector2Array, trail: Array) -> bool:
	if _tdup.is_empty():
		for l in trail:
			for i in l.size() - 1:
				var a := _v2(l[i])
				var b := _v2(l[i + 1])
				for c in [_cell(a), _cell(b), _cell((a + b) / 2.0)]:
					_tdup.get_or_add(c, []).append([a, b])
		_tdup[Vector2i(1 << 20, 0)] = []
	var n := 0
	for q in pts:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for sg in _tdup.get(_cell(q) + Vector2i(dx, dz), []):
					if q.distance_to(Geometry2D.get_closest_point_to_segment(q, sg[0], sg[1])) < 3.0:
						n += 1
						break
	return n >= maxi(2, int(pts.size() * 0.8))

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

func _signal_near(p: Vector2) -> bool:
	var c := _cell(p)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for q: Vector2 in _sig_grid.get(c + Vector2i(dx, dz), []):
				if q.distance_to(p) < SIGNAL_SNAP:
					return true
	return false

func _on_trail(q: Vector2) -> bool:  # within the 4 m asphalt + 0.6 m
	for sg in _trail_segs.get(_cell(q), []):
		if q.distance_to(Geometry2D.get_closest_point_to_segment(q, sg[0], sg[1])) < 2.6:
			return true
	return false

func _junctions(ways: Array):
	_jgrid.clear()
	street_props.clear()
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
		_junction_props(p, arms, ways, p.distance_to(mst) < DOWNTOWN_R)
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
					# from just inside the junction patch's edge: started at the junction vertex it lay across the cross street's
					# carriageway and its finer drape poked through the coarser patch (the grey sliver at (149.2, -461.6))
					var c0: Array = _walk_pts(ways[a[0]][0], a[1], a[2], maxf(0.0, a[7] - 1.0))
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

# Trail junctions (world-content round: "trail-to-trail junction clipping at the perpendicular spur near Rusty"): where a
# trail line ends on another (a T or a Y) or three or more trail arms meet, a plain asphalt patch (trail.gdshader, no
# markings) 2 cm over the ribbons, the convex hull of each arm's edge at the reach the other arms need (as the street
# junction patches), so edge lines and centre dashes stop at the mouth instead of crossing each other.
var trail_junctions := PackedVector2Array()
func _trail_junctions(w: Dictionary):
	trail_junctions.clear()
	var lines := []
	for l in w.trail:
		var c := _clean(l)
		if c.size() >= 2:
			lines.append(c)
	var grid := {}
	for li in lines.size():
		var l: PackedVector2Array = lines[li]
		for i in l.size() - 1:
			for c in [_cell(l[i]), _cell(l[i + 1]), _cell((l[i] + l[i + 1]) / 2.0)]:
				grid.get_or_add(c, {})[Vector2i(li, i)] = true
	var patches := []
	for li in lines.size():
		var l: PackedVector2Array = lines[li]
		for e in [0, l.size() - 1]:
			var p := l[e]
			var best := [1.6, -1, -1, Vector2.ZERO]
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for key: Vector2i in grid.get(_cell(p) + Vector2i(dx, dz), {}):
						if key.x == li:
							continue
						var m: PackedVector2Array = lines[key.x]
						var cp := Geometry2D.get_closest_point_to_segment(p, m[key.y], m[key.y + 1])
						if p.distance_to(cp) < best[0]:
							best = [p.distance_to(cp), key.x, key.y, cp]
			if best[1] < 0:
				continue
			var cp: Vector2 = best[3] if p.distance_to(best[3]) > 0.3 else p
			# every trail arm leaving cp: each line passing within 1.6 m of it, toward its next and previous vertices
			var arms := []
			var seen_l := {}
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for key: Vector2i in grid.get(_cell(cp) + Vector2i(dx, dz), {}):
						var ln: PackedVector2Array = lines[key.x]
						var q := Geometry2D.get_closest_point_to_segment(cp, ln[key.y], ln[key.y + 1])
						if q.distance_to(cp) > 1.6:
							continue
						if seen_l.has(key.x):
							continue
						seen_l[key.x] = true
						if q.distance_to(ln[0]) > 0.5 or key.y > 0:  # an arm back toward the line's start
							var back: Vector2 = ln[key.y] if q.distance_to(ln[key.y]) > 0.3 else (ln[key.y - 1] if key.y > 0 else ln[key.y])
							if back.distance_to(q) > 0.3:
								arms.append((back - q).normalized())
						if q.distance_to(ln[ln.size() - 1]) > 0.5:  # and toward its end
							var fwd: Vector2 = ln[key.y + 1] if q.distance_to(ln[key.y + 1]) > 0.3 else (ln[key.y + 2] if key.y + 2 < ln.size() else ln[key.y + 1])
							if fwd.distance_to(q) > 0.3:
								arms.append((fwd - q).normalized())
			var uniq := []  # the same arm seen twice (two segments of one line at a vertex)
			for av: Vector2 in arms:
				if not uniq.any(func(u): return u.dot(av) > 0.98):
					uniq.append(av)
			arms = uniq
			if arms.size() < 3:
				if arms.size() == 2 and arms[0].dot(arms[1]) < -0.85:
					continue  # a joint in one path
				if arms.size() < 2:
					continue
			if trail_junctions.size() > 0:
				var dup := false
				for q in trail_junctions:
					if q.distance_to(cp) < 3.0:
						dup = true
						break
				if dup:
					continue
			trail_junctions.append(cp)
			var hull := PackedVector2Array()
			var hw := 2.05
			for a: Vector2 in arms:
				var reach := 0.0
				for b: Vector2 in arms:
					if b != a:
						reach = maxf(reach, hw / maxf(absf(a.cross(b)), 0.35))
				reach = minf(reach, 7.0) + 0.5
				var q: Vector2 = cp + a * reach
				hull.append(q + a.orthogonal() * hw)
				hull.append(q - a.orthogonal() * hw)
			hull.append_array(PackedVector2Array([cp + Vector2(hw, 0), cp - Vector2(hw, 0), cp + Vector2(0, hw), cp - Vector2(0, hw)]))
			hull = Geometry2D.convex_hull(hull)
			if hull.size() > 1 and hull[0] == hull[-1]:
				hull.remove_at(hull.size() - 1)
			if hull.size() >= 3 and not _in_falls(cp):
				patches.append(hull)
	_polys("trail", patches, Y.trail + 0.02, COL.trail)
	road_stats.trail_junctions = patches.size()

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
			for e in _cws(_gcell((a + b) / 2)):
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
			_mile_plate(num, xf)
	road_stats.painted_codes = placed.size()
	road_stats.mile_signs = signs
	road_stats.codes_in_data = ms.size()

func _mile_plate(num: int, xf: Transform3D):  # the whole-mile signpost's number (a node: journaled for the build cache)
	if not server:
		if _bc_rec:
			_bc_journal.append(["_mile_plate", [num, xf], null])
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
	elif SURF.has(kind) and TexAlias.exists(ROADS_V2 % [SURF[kind][0], "albedo"]):
		var n: String = SURF[kind][0]
		var om := ORMMaterial3D.new()
		om.albedo_texture = TexAlias.tex(ROADS_V2 % [n, "albedo"])
		om.normal_enabled = true
		om.normal_texture = TexAlias.tex(ROADS_V2 % [n, "normal"])  # OpenGL convention = Godot's
		om.orm_texture = TexAlias.tex(ROADS_V2 % [n, "orm"])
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

# Segments bucketed by 32 m cell, each in every cell within FRONT_DIST of its box: _facing then reads one cell
# (it scanned every Main St / cross-street segment per footprint edge: ~14 s of the buildings stage).
func _seg_index(segs: Array, reach := FRONT_DIST) -> Dictionary:
	var out := {}
	for sg in segs:
		var lo := _cell(Vector2(minf(sg[0].x, sg[1].x), minf(sg[0].y, sg[1].y)) - Vector2.ONE * reach)
		var hi := _cell(Vector2(maxf(sg[0].x, sg[1].x), maxf(sg[0].y, sg[1].y)) + Vector2.ONE * reach)
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				out.get_or_add(Vector2i(x, y), []).append(sg)
	return out

# Nearest parallel road segment to an edge: returns outward normal toward it, or ZERO if none within FRONT_DIST.
# segs: an Array of [a, b] or a _seg_index() of them.
func _facing(a: Vector2, b: Vector2, segs) -> Vector2:
	var mid := (a + b) / 2
	var dir := (b - a).normalized()
	var best := FRONT_DIST
	var n := Vector2.ZERO
	for sg in (segs.get(_cell(mid), []) if segs is Dictionary else segs):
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
func _buildings(list: PackedInt32Array, roads: Array):  # footprint indices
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
	var main_i := _seg_index(main)
	var cross_i := _seg_index(cross)
	var later := []
	var nb := 0
	for bi in list:
		var bld := _fbd(bi)
		if _fb_h.has(bi):
			bld.height = _fb_h[bi]
		nb += 1
		if nb % 1500 == 0:
			loading_tick(0.3 + 0.1 * nb / maxf(list.size(), 1.0))
		var pts := _pv(bld.pts)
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
			polys = _front(pts, main_i, cross_i, "_3f" if tall else ("_alt" if alt else ""))
		if _kit_count() == n0:
			later.append([bi, pts, st, h, alt])  # no storefront: maybe a house (needs all storefronts first); its dict remade then
			continue
		for poly in polys:
			_extrude(st, poly, h)
			_murals(bld, poly, h)
	var fronts := {}  # Vector2i (32 m) -> [storefront xz]
	for id in kit:
		for t: Transform3D in kit[id]:
			fronts.get_or_add(Vector2i((Vector2(t.origin.x, t.origin.z) / 32.0).floor()), []).append(Vector2(t.origin.x, t.origin.z))
	for li in later.size():
		var e: Array = later[li]
		if li % 3000 == 0:
			loading_tick(0.4 + 0.23 * li / maxf(later.size(), 1.0))
		var eb := _fbd(e[0])
		if not _house(eb, e[1], fronts, e[4]):
			_extrude(e[2], e[1], e[3])
			_murals(eb, e[1], e[3])
			if _area(e[1]) >= 45 and _area(e[1]) <= 320 and (eb.get("hub") or mills.any(func(m): return _centroid(e[1]).distance_to(m) < 600)):
				house_counts["box_fallback"] = house_counts.get("box_fallback", 0) + 1

var landmarks_xz := {}  # id -> Vector2, filled in build()
var parks_zones := []   # places.json parks (Park Finder)
var counter_sites := [] # places.json trail_counters (real SRA sites)
var _exists := {}
func _has(path: String) -> bool:  # ResourceLoader.exists is a filesystem hit; called per building
	if not _exists.has(path):
		_exists[path] = ResourceLoader.exists(TexAlias.of(path))  # a deduped texture resolves to its canonical png
	return _exists[path]

var _kit_n := 0  # storefront modules placed (_place): was a sum over every kit id per footprint
func _kit_count() -> int:
	return _kit_n

# Box from 0.3 m under the lowest terrain point of the footprint up to h above the highest one, in tile k's
# "buildings" mesh with the tile's current wall color; recorded here, emitted when the tile builds.
func _extrude(k: Vector2i, pts: PackedVector2Array, h: float):
	if not _bspecs.has(k):
		_bspecs[k] = []
		_defer(k, _boxes_emit.bind(k))
	_bspecs[k].append([pts, h, _bcol.get(k, Color.WHITE), rng.randf()])  # rng: per-building window seed (windows.gdshader)

func _boxes_emit(k: Vector2i, from := 0) -> Array:
	var st := _st("buildings", (Vector2(k) + Vector2.ONE * 0.5) * TILE, Color.WHITE, true)
	var b = _bspecs[k]
	if b is Dictionary:  # packed after the build (_pack_boxes)
		var t_start := Time.get_ticks_usec()
		var off: PackedInt32Array = b.off
		for i in range(from, off.size() - 1):
			st.set_color(b.col[i])
			_box(st, b.pts.slice(off[i], off[i + 1]), b.h[i], b.seed[i])
			if i + 2 < off.size() and Time.get_ticks_usec() - t_start > ITEM_US:
				return [_boxes_emit.bind(k, i + 1)]
		return []
	for e in b:
		st.set_color(e[2])
		_box(st, e[0], e[1], e[3])
	return []

# Memory: a tile's box specs as packed arrays once the build is done (they wait for the tile to stream in).
func _pack_boxes():
	for k in _bspecs:
		var b = _bspecs[k]
		if b is Dictionary:
			continue
		var pts := PackedVector2Array()
		var off := PackedInt32Array([0])
		var h := PackedFloat32Array()
		var col := PackedColorArray()
		var sd := PackedFloat32Array()
		for e in b:
			pts.append_array(e[0])
			off.append(pts.size())
			h.append(e[1])
			col.append(e[2])
			sd.append(e[3])
		_bspecs[k] = {"pts": pts, "off": off, "h": h, "col": col, "seed": sd}

# building.gdshader reads: UV = (floor(wall length) + seed, metres along the wall), UV2 = (base y, top y).
func _box(st: SurfaceTool, pts: PackedVector2Array, h: float, seed: float):
	var lo := INF
	var hi := -INF
	for q in pts:
		lo = minf(lo, terrain.height(q.x, q.y))
		hi = maxf(hi, terrain.height(q.x, q.y))
	lo -= 0.3
	hi += h
	var sd := clampf(seed, 0.0, 0.999)
	st.set_uv2(Vector2(lo, hi))
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var L := a.distance_to(b)
		var ux := floorf(L) + sd
		for v in [[a, lo, 0.0], [b, lo, L], [b, hi, L], [a, lo, 0.0], [b, hi, L], [a, hi, 0.0]]:
			st.set_uv(Vector2(ux, v[2]))
			st.add_vertex(Vector3(v[0].x, v[1], v[0].y))
	st.set_uv(Vector2(sd, 0.0))
	for i in Geometry2D.triangulate_polygon(pts):
		st.add_vertex(Vector3(pts[i].x, hi, pts[i].y))

# Places modules along the Main St edge; returns what is left of the footprint behind them.
func _front(pts: PackedVector2Array, main, cross, suffix: String) -> Array:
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
	_kit_n += 1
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
			m.set_shader_parameter("atlas", TexAlias.tex("res://assets/v2/buildings/storefront_signs_atlas.png"))
			m.set_shader_parameter("emissive", TexAlias.tex("res://assets/v2/buildings/storefront_signs_atlas_emissive.png"))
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
	m.set_shader_parameter("atlas", TexAlias.tex(atlas_json.get_base_dir() + "/" + str(aj.atlas)))
	if aj.has("emissive"):
		m.set_shader_parameter("emissive", TexAlias.tex(atlas_json.get_base_dir() + "/" + str(aj.emissive)))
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
		m.set_shader_parameter("mask_tex", TexAlias.tex(mask))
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
			mat.emission_texture = TexAlias.tex(em)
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
		var ent = sf_catalog[id].get("markers_godot_m", {}).get("entrance") if sf_catalog.has(id) else null
		for t in ts:
			if ent is Array and not server:  # a walk-in lobby behind the door
				_lobby(t, size, Vector3(ent[0], ent[1], ent[2]))
			else:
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
		if server or lm.get("hidden") or not FOCUS.contains(Vector2(lm.x, lm.z)):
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
	var far: float = RANGE.landmarks * (LM_LOW if density < 1.0 else 1.0)
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_end = FEATURE_NEAR
	for m: MeshInstance3D in i1.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_begin = FEATURE_NEAR
		m.visibility_range_end = far
	return [i1]

# --- downtown: the City of Greenville Downtown Design District model (docs/CHECKPOINT-downtown.md) -------------------
# 1,635 surveyed buildings (assets/v2/downtown, catalog positions 1:1 in the game frame). A downtown footprint
# suppresses every kit / box footprint it covers by more than half, except a Main St lot that gets Codex storefront
# modules and matches one city building (IoU > DT_MATCH): there the modules win and that city massing is left out
# (world-content round). Streaming per 256 m tile, own root (not the tile nodes): tiles within DT_TILE_NEAR of a focus
# show per-building nodes (LOD0 to DT_NEAR, LOD1 beyond, the LOD0 -colonly hulls as colliders), farther ones (to
# RANGE.buildings) the tile's merged LOD1 (one draw call; per-building LOD1s where a city building was left out);
# per-building glbs are threaded-loaded one ring early.
const DT_CAT := "res://assets/v2/downtown/downtown_catalog.json"
const DT_NEAR := 150.0          # LOD0 inside, LOD1 beyond (per building)
const DT_PREFETCH := 200.0      # threaded loads start this much farther out
const DT_CELL := 64.0
const DT_MATCH := 0.6           # IoU of an OSM Main St lot and a city building for the storefront modules to win
var dt_tiles := {}   # Vector2i -> {"far": tile LOD1 path, "b": [catalog entries]}
var dt_polys := []   # [PackedVector2Array, Rect2, building index] of every placed ring
var dt_list := []    # catalog entries placed (index = dt_polys[i][2])
var dt_grid := {}    # Vector2i (DT_CELL) -> PackedInt32Array into dt_polys
var dt_shown := {}   # Vector2i -> ["near" | "far", Node3D]
var dt_skip := {}    # slug -> reason: city buildings left out (Main St storefront modules win, BUILDING_OVERRIDES)
var dt_root: Node3D
var dt_stats := {}

func _dt_tile_near() -> float:  # per-building nodes (and their hulls) this close; the merged tile beyond (M1 CPU: instances)
	return 160.0 if density < 1.0 else 220.0

func _dt_far_range() -> float:
	return RANGE.buildings * (0.6 if density < 1.0 else 1.0)

func _dt_load():
	dt_tiles.clear(); dt_polys.clear(); dt_grid.clear(); dt_list.clear(); dt_skip.clear()
	if not FileAccess.file_exists(DT_CAT):
		return
	var cat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DT_CAT))
	var far := {}
	for t in cat.tiles:
		far[Vector2i(t.tile[0], t.tile[1])] = t.path
	dt_decks.clear()
	for b in cat.buildings:
		if b.kind == "bridge" and falls != null:  # a road bridge over the falls footprint (S Main St): the deck the street needs
			var over := false
			for ring in b.footprint:
				for q in ring:
					over = over or _in_falls(Vector2(q[0], q[1]))
			if over:
				_dt_deck_add(b)
		if b.kind != "building" or b.under_landmark != null:  # bridges / decks: the road net has its own; hero glbs win
			continue
		var c := Vector2(b.position[0], b.position[2])
		var k := Vector2i(b.tile[0], b.tile[1])
		dt_tiles.get_or_add(k, {"far": far.get(k, ""), "b": []}).b.append(b)
		var in_f := _in_falls(c)
		for ring in b.footprint:
			for q in ring:
				in_f = in_f or _in_falls(Vector2(q[0], q[1]))
		if _under_landmark(c) or in_f:  # a hero glb / the falls model stands here: left out (its tile draws per-building LOD1s)
			dt_skip[b.slug] = "landmark"
			continue
		var bi := dt_list.size()
		dt_list.append(b)
		for ring in b.footprint:
			var pv := PackedVector2Array()
			for q in ring:
				pv.append(Vector2(q[0], q[1]))
			var r := Rect2(pv[0], Vector2.ZERO)
			for q in pv:
				r = r.expand(q)
			var i := dt_polys.size()
			dt_polys.append([pv, r, bi])
			for x in range(floori(r.position.x / DT_CELL), floori(r.end.x / DT_CELL) + 1):
				for z in range(floori(r.position.y / DT_CELL), floori(r.end.y / DT_CELL) + 1):
					dt_grid.get_or_add(Vector2i(x, z), PackedInt32Array()).append(i)
	dt_stats = {"placeable": dt_list.size(), "tiles": dt_tiles.size()}

# The city buildings under footprint fp: {building index: overlap m2}.
func _dt_overlaps(fp: PackedVector2Array) -> Dictionary:
	var out := {}
	if dt_polys.is_empty():
		return out
	var r := Rect2(fp[0], Vector2.ZERO)
	for q in fp:
		r = r.expand(q)
	var seen := {}
	for x in range(floori(r.position.x / DT_CELL), floori(r.end.x / DT_CELL) + 1):
		for z in range(floori(r.position.y / DT_CELL), floori(r.end.y / DT_CELL) + 1):
			for i in dt_grid.get(Vector2i(x, z), PackedInt32Array()):
				if seen.has(i) or not dt_polys[i][1].intersects(r):
					continue
				seen[i] = true
				var ov := 0.0
				for part: PackedVector2Array in Geometry2D.intersect_polygons(fp, dt_polys[i][0]):
					ov += _area(part) * (-1.0 if Geometry2D.is_polygon_clockwise(part) != Geometry2D.is_polygon_clockwise(fp) else 1.0)
				if ov > 0.01:
					out[dt_polys[i][2]] = out.get(dt_polys[i][2], 0.0) + ov
	return out

# true when more than half of footprint fp lies under downtown model footprints (the kit / box is then not built)
func _dt_covers(fp: PackedVector2Array) -> bool:
	var ov := 0.0
	for v in _dt_overlaps(fp).values():
		ov += v
	return ov > 0.5 * _area(fp)

# The one city building matching fp (IoU > DT_MATCH), else -1.
func _dt_match(fp: PackedVector2Array) -> int:
	var a := _area(fp)
	var ov := _dt_overlaps(fp)
	for bi in ov:
		var ab: float = float(dt_list[bi].footprint_area_m2)
		if ov[bi] / maxf(a + ab - ov[bi], 1e-3) > DT_MATCH:
			return bi
	return -1

# Footprints the data gets wrong (Bennett's playtest): the county footprint holding Unity Park's The Commons, a brick
# warehouse that stretches into the Roger C. Peace Adaptive Sports Center, was one of the neighbourhood's "church"
# corner lots (a gothic church and a noon bell in the park). Matched by a point inside the footprint; the footprint is
# built from the named kit (rows of modules along its long axis, fronts to the road side), never a box or a church,
# and the city model's massing under it is left out.
const BUILDING_OVERRIDES = [
	{"id": "the_commons", "name": "The Commons / Roger C. Peace Adaptive Sports Center", "at": Vector2(-1209.0, -884.3), "kit": "warehouse_brick_2f", "box": Vector3(18, 9.6, 16), "step": Vector2(18, 16)},
]
var _ovr := []  # [override, footprint PackedVector2Array]
var overrides_built := {}  # id -> modules placed
func _overrides_load():
	_ovr.clear()
	overrides_built.clear()
	for o in BUILDING_OVERRIDES:
		for bi in _fb_n():
			var fp := _fb_pts(bi)
			var r := Rect2(fp[0], Vector2.ZERO)
			for q in fp:
				r = r.expand(q)
			if r.grow(1.0).has_point(o.at) and Geometry2D.is_point_in_polygon(o.at, fp):
				_ovr.append([o, fp])
				for bj in _dt_overlaps(fp):  # the city massing there
					if _dt_overlaps(fp)[bj] > 0.3 * float(dt_list[bj].footprint_area_m2):
						dt_skip[dt_list[bj].slug] = o.id
				break

func _override_at(fp: PackedVector2Array) -> Dictionary:
	for e in _ovr:
		if e[1] == fp:
			return e[0]
	return {}

func _overrides():
	for e in _ovr:
		var o: Dictionary = e[0]
		var pts: PackedVector2Array = e[1]
		if not _has(_bld(o.kit)):
			_bcol[_tkey(_centroid(pts))] = WALLS[0]
			_extrude(_tkey(_centroid(pts)), pts, o.box.y)
			continue
		var c := _centroid(pts)
		var ax := Vector2.RIGHT
		var longest := 0.0
		for i in pts.size():
			var d := pts[(i + 1) % pts.size()] - pts[i]
			if d.length() > longest:
				longest = d.length()
				ax = d.normalized()
		var n := ax.orthogonal()
		n = n if n.dot(_road_dir(c)) >= 0 else -n  # fronts toward the road side
		var u0 := INF; var u1 := -INF; var v0 := INF; var v1 := -INF
		for p in pts:
			u0 = minf(u0, (p - c).dot(ax)); u1 = maxf(u1, (p - c).dot(ax))
			v0 = minf(v0, (p - c).dot(n)); v1 = maxf(v1, (p - c).dot(n))
		var placed := 0
		var v: float = v1 - o.step.y / 2.0
		while v >= v0 + o.step.y / 2.0 - 4.0:
			var u: float = u0 + o.step.x / 2.0 - 2.0
			while u <= u1 - o.step.x / 2.0 + 6.0:
				var at: Vector2 = c + ax * u + n * v
				var inside := 0
				for k in [Vector2(-0.4, -0.4), Vector2(0.4, -0.4), Vector2(0.4, 0.4), Vector2(-0.4, 0.4), Vector2.ZERO]:
					inside += int(Geometry2D.is_point_in_polygon(at + ax * k.x * o.step.x + n * k.y * o.step.y, pts))
				if inside >= 3:
					_kit(o.kit, _front_xf(at, n), o.box)
					if o.kit.begins_with("warehouse"):
						sel_cells.get_or_add(o.kit, []).append(rng.randi() % 8)
					placed += 1
				u += o.step.x
			v -= o.step.y
		overrides_built[o.id] = placed

# The city model's road bridges over the falls footprint (world-content round: "a Greenlink bus driving through the river
# below the Liberty Bridge"): falls_park.glb models the gorge, not South Main Street's bridge above the falls, so the
# street and its buses went down to the gorge floor. The model's bridge massing there is placed (LOD0, its -colonly
# hull, building.gdshader), its top rasterized into a 1 m height grid, and surface_y / ground_y there read the deck:
# the street ribbon is drawn on it (not skipped in the footprint), buses and riders cross on it.
var dt_decks := []   # [catalog entry, Rect2 world, PackedFloat32Array heights (1 m, -INF = none), Vector2i size]
func _dt_deck_add(b: Dictionary):
	var r := Rect2(Vector2(b.footprint[0][0][0], b.footprint[0][0][1]), Vector2.ZERO)
	for ring in b.footprint:
		for q in ring:
			r = r.expand(Vector2(q[0], q[1]))
	r = r.grow(1.0)
	var nx := int(ceil(r.size.x)) + 1
	var nz := int(ceil(r.size.y)) + 1
	var h := PackedFloat32Array()
	h.resize(nx * nz)
	h.fill(-INF)
	if not ResourceLoader.exists(b.path):
		return
	var inst: Node3D = load(b.path).instantiate()
	var base := Vector3(b.position[0], b.position[1], b.position[2])
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D(Basis(), base) * mi.transform
		for si in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(si)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var ix = a[Mesh.ARRAY_INDEX]
			var idx: PackedInt32Array = ix if ix is PackedInt32Array and not ix.is_empty() else PackedInt32Array(range(v.size()))
			for t in range(0, idx.size() - 2, 3):
				var p0: Vector3 = xf * v[idx[t]]
				var p1: Vector3 = xf * v[idx[t + 1]]
				var p2: Vector3 = xf * v[idx[t + 2]]
				var den := (p1.z - p2.z) * (p0.x - p2.x) + (p2.x - p1.x) * (p0.z - p2.z)
				if absf(den) < 1e-6:
					continue  # vertical walls: the top faces carry the deck
				for gx in range(maxi(0, ceili(minf(p0.x, minf(p1.x, p2.x)) - r.position.x)), mini(nx - 1, floori(maxf(p0.x, maxf(p1.x, p2.x)) - r.position.x)) + 1):
					for gz in range(maxi(0, ceili(minf(p0.z, minf(p1.z, p2.z)) - r.position.y)), mini(nz - 1, floori(maxf(p0.z, maxf(p1.z, p2.z)) - r.position.y)) + 1):
						var x := r.position.x + gx
						var z := r.position.y + gz
						var w0 := ((p1.z - p2.z) * (x - p2.x) + (p2.x - p1.x) * (z - p2.z)) / den
						var w1 := ((p2.z - p0.z) * (x - p2.x) + (p0.x - p2.x) * (z - p2.z)) / den
						if w0 < -1e-4 or w1 < -1e-4 or 1.0 - w0 - w1 < -1e-4:
							continue
						var y := w0 * p0.y + w1 * p1.y + (1.0 - w0 - w1) * p2.y
						var k := gz * nx + gx
						if y > h[k]:
							h[k] = y
	inst.free()
	var h2 := h.duplicate()  # the massing's sloped edges and sides are not the deck: cells well under a neighbour go
	for gz in nz:
		for gx in nx:
			var m := -INF
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var x2 := gx + dx
					var z2 := gz + dz
					if x2 >= 0 and z2 >= 0 and x2 < nx and z2 < nz:
						m = maxf(m, h[z2 * nx + x2])
			if h[gz * nx + gx] < m - 0.6:
				h2[gz * nx + gx] = -INF
	dt_decks.append([b, r, h2, Vector2i(nx, nz)])

func _on_street(p: Vector2) -> bool:  # on a street carriageway (not Main St's walks)
	if _packed:
		for i: int in _cw.get(_gcell(p), PackedInt32Array()):
			var o := i * 5
			if _cw_kinds[_cw_ki[i]] != "zone" and p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(_cw_tab[o], _cw_tab[o + 1]), Vector2(_cw_tab[o + 2], _cw_tab[o + 3]))) < _cw_tab[o + 4]:
				return true
		return false
	for e in _cw.get(_gcell(p), []):
		if e[3] != "zone" and p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < e[2]:
			return true
	return false

func _street_over_falls(p: Vector2) -> bool:  # a street inside the falls footprint above the glb's ground: drawn at its level
	var fy := falls_y(p)
	return not is_nan(fy) and _on_street(p) and terrain.height(p.x, p.y) > fy + 0.3

func deck_top(p: Vector2) -> float:  # the city bridge deck's top at p, else NAN
	for d in dt_decks:
		var r: Rect2 = d[1]
		if not r.has_point(p):
			continue
		var n: Vector2i = d[3]
		var gx := clampi(roundi(p.x - r.position.x), 0, n.x - 1)
		var gz := clampi(roundi(p.y - r.position.y), 0, n.y - 1)
		var y: float = d[2][gz * n.x + gx]
		if not is_inf(y):
			return y
	return NAN

func _dt_decks_place():
	for d in dt_decks:
		var b: Dictionary = d[0]
		if b.slug == "dt_m0025_m0046" and falls != null:
			continue  # district scene supplies the white S Main bridge; retain this deck's sampled road height
		var n := Node3D.new()
		n.name = "deck_" + b.slug
		n.position = Vector3(b.position[0], b.position[1], b.position[2])
		add_child(n)
		if server:
			continue
		var i0: Node3D = load(b.path).instantiate()
		n.add_child(i0)
		_dt_meshes(i0, b.slug, 0.0, RANGE.buildings)
		_mob_node(n)

var _fb_h := {}  # footprint index -> height m from the city model (Main St storefront lots)
# A downtown lot with an edge on Main St (within FRONT_DIST and parallel): _front would give it storefront modules.
func _dt_frontage(fp: PackedVector2Array, main_i: Dictionary) -> bool:
	if main_i.is_empty() or fp[0].y <= DOWNTOWN_Z:
		return false
	for i in fp.size():
		var a := fp[i]
		var b := fp[(i + 1) % fp.size()]
		if a.distance_to(b) >= 4.0 and _facing(a, b, main_i) != Vector2.ZERO:
			return true
	return false

func _dt_stream(focus: Array, sync := false):  # sync: checks / budget < 0, everything in range at once
	if dt_tiles.is_empty() or server:
		return
	if dt_root == null:
		dt_root = Node3D.new()
		dt_root.name = "downtown"
		add_child(dt_root)
	var near_r := _dt_tile_near()
	var switched := false
	for k: Vector2i in dt_tiles:
		var d := _tile_dist(k, focus)
		var cur: Array = dt_shown.get(k, ["", null])
		var want := ""
		if d < near_r or (cur[0] == "near" and d < near_r + 50.0):
			want = "near"
		elif d < _dt_far_range() + tier.hyst:
			want = "far"
		if d < near_r + DT_PREFETCH and not sync and _dt_threads():
			for b in dt_tiles[k].b:
				for p: String in [b.path, b.lod1]:
					if not ResourceLoader.has_cached(p) and ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
						ResourceLoader.load_threaded_request(p)
		if want == cur[0]:
			continue
		if want == "near" and not sync and (switched or not _dt_ready(k)):
			if cur[0] == "":  # keep the far mesh until the tile's glbs are loaded
				want = "far"
				if want == cur[0]:
					continue
			else:
				continue
		var keep: Node3D = null
		if cur[1]:
			if want == "near" and cur[0] == "far" and not sync:
				keep = cur[1]  # the far mesh stays until the near buildings are all in (_dt_fill)
			else:
				for e in _dt_fill_q:  # a near tile still filling: its kept far mesh goes too
					if e[1] == cur[1] and e[3] and is_instance_valid(e[3]):
						e[3].queue_free()
				cur[1].queue_free()
		dt_shown.erase(k)
		if want == "":
			continue
		dt_shown[k] = [want, _dt_near(k, keep, sync) if want == "near" else _dt_far(k)]
		switched = switched or want == "near"  # at most one tile's per-building nodes a call (instantiate cost)

# Threaded glb loads only with a real renderer: the headless dummy renderer's mesh RIDs are not thread safe (checks
# crashed in the scene cull after a threaded downtown load), so there every load is a plain one on demand.
func _dt_threads() -> bool:
	return DisplayServer.get_name() != "headless"

func _dt_ready(k: Vector2i) -> bool:
	if not _dt_threads():
		return true
	for b in dt_tiles[k].b:
		for p: String in [b.path, b.lod1]:
			if not ResourceLoader.has_cached(p) and ResourceLoader.load_threaded_get_status(p) != ResourceLoader.THREAD_LOAD_LOADED:
				return false
	return true

func _dt_scene(p: String) -> PackedScene:
	return ResourceLoader.load_threaded_get(p) if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_LOADED else load(p)

func _dt_meshes(n: Node, name: String, begin: float, end: float):
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		m.name = "buildings_dt_" + name  # _win_ok: the night windows overlay (windows.gdshader, UV.x seed)
		m.material_override = _bld_mat()
		m.visibility_range_begin = begin
		m.visibility_range_end = end
		if night_on:
			m.material_overlay = _win_mat

# A near tile's buildings are instantiated a few at a time (DT_FILL_MS a frame, _dt_fill) under the tile's far mesh,
# which stays until the last one is in (no hitch of ~40 glbs in one frame, no gap while it fills); sync: all at once.
const DT_FILL_MS := 2.0
var _dt_fill_q := []  # [tile, near node, building index, far node to drop when done]
func _dt_near(k: Vector2i, keep: Node3D = null, sync := true) -> Node3D:
	var n := Node3D.new()
	n.name = "near_%d_%d" % [k.x, k.y]
	dt_root.add_child(n)
	if sync:
		for i in dt_tiles[k].b.size():
			_dt_add(k, n, i)
		_mob_node(n)
		return n
	_dt_fill_q.append([k, n, 0, keep])
	return n

func _dt_fill(budget_ms: float):
	var t0 := Time.get_ticks_usec()
	while not _dt_fill_q.is_empty() and Time.get_ticks_usec() - t0 < budget_ms * 1000.0:
		var e: Array = _dt_fill_q[0]
		if not is_instance_valid(e[1]):
			_dt_fill_q.pop_front()
			continue
		var bs: Array = dt_tiles[e[0]].b
		if e[2] < bs.size():
			_dt_add(e[0], e[1], e[2])
			e[2] += 1
			continue
		_mob_node(e[1])
		if e[3] and is_instance_valid(e[3]):
			e[3].queue_free()
		_dt_fill_q.pop_front()

func _dt_add(k: Vector2i, n: Node3D, bi: int):
	var b: Dictionary = dt_tiles[k].b[bi]
	if true:
		if dt_skip.has(b.slug):
			return
		var at := Vector3(b.position[0], b.position[1], b.position[2])
		var i0: Node3D = _dt_scene(b.path).instantiate()
		var i1: Node3D = _dt_scene(b.lod1).instantiate()
		for cb in i1.find_children("*", "CollisionObject3D", true, false):  # colliders from LOD0 only
			cb.get_parent().remove_child(cb)
			cb.free()
		i0.position = at
		i1.position = at
		n.add_child(i0)
		n.add_child(i1)
		_dt_meshes(i0, b.slug, 0.0, DT_NEAR)
		_dt_meshes(i1, b.slug + "_lod1", DT_NEAR, _dt_far_range())

func _dt_far(k: Vector2i) -> Node3D:
	var n := Node3D.new()
	n.name = "far_%d_%d" % [k.x, k.y]
	var p: String = dt_tiles[k].far
	var skipped: bool = dt_tiles[k].b.any(func(b): return dt_skip.has(b.slug))
	if skipped:  # a city building left out here: the tile's per-building LOD1s instead of its merged mesh
		for b in dt_tiles[k].b:
			if dt_skip.has(b.slug):
				continue
			var i1: Node3D = _dt_scene(b.lod1).instantiate()
			for cb in i1.find_children("*", "CollisionObject3D", true, false):
				cb.get_parent().remove_child(cb)
				cb.free()
			i1.position = Vector3(b.position[0], b.position[1], b.position[2])
			n.add_child(i1)
			_dt_meshes(i1, b.slug + "_lod1", 0.0, _dt_far_range())
	elif p != "" and ResourceLoader.exists(p):
		var i: Node3D = load(p).instantiate()  # glb node at the tile centre, vertices relative: identity here
		n.add_child(i)
		_dt_meshes(i, "tile_%d_%d" % [k.x, k.y], 0.0, _dt_far_range())
	dt_root.add_child(n)
	return n

# Stream a glb node: tracked with its instance(s); unloaded at once if the build focus is already too far.
func _glb_track(node: Node3D, kids: Array, loader: Callable):
	var r := 0.0  # the farthest its meshes draw (landmarks 1.5 km, props 250 m, x0.6 on Low)
	for k: Node in kids:
		_mob_node(k)
		for g: GeometryInstance3D in k.find_children("*", "GeometryInstance3D", true, false):
			r = maxf(r, g.visibility_range_end if g.visibility_range_end > 0.0 else RANGE.landmarks)
	var path := ""  # the glb the loader instantiates (threaded preload while streaming): a bound String or landmark dict
	for a in loader.get_bound_arguments():
		if a is String and a.ends_with(".glb"):
			path = a
		elif a is Dictionary and str(a.get("model", "")).ends_with(".glb"):
			path = a.model
	_glbs.append([node, kids, loader, r + tier.hyst, path])
	_stream_glbs([stream_focus], _glbs.size() - 1, 0.0)

# Load the tracked glbs within their radius (e[3]) of a focus point, free the instances of those beyond it + hyst
# (their emissive materials leave the night list; jets, mists and windsocks drop freed nodes). only: one entry.
# sync = false (play): a glb coming into range is first loaded on a worker thread (ResourceLoader threaded request,
# its textures included) and instantiated on a later call once loaded, so streaming it costs the main thread only
# the instantiate; at most GLB_PER_CALL instantiations per call.
const GLB_PER_CALL := 2
var _glb_req := {}  # path -> true while a threaded load is in flight
var _glb_ready := {}  # path -> its loaded PackedScene, held until its entry instantiates it
func _stream_glbs(focus: Array, only := -1, hyst := -1.0, sync := true):
	if hyst < 0.0:
		hyst = tier.hyst
	var dirty := false
	var inst_left := GLB_PER_CALL
	for path in _glb_req.keys():  # finished threaded loads (also of entries that went out of range meanwhile)
		var st0 := ResourceLoader.load_threaded_get_status(path)
		if st0 != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_glb_req.erase(path)
			if st0 == ResourceLoader.THREAD_LOAD_LOADED:
				_glb_ready[path] = ResourceLoader.load_threaded_get(path)  # held until instantiated (a cache hit)
				if _glb_ready.size() > 12:
					_glb_ready.erase(_glb_ready.keys()[0])
	for i in (range(_glbs.size()) if only < 0 else [only]):
		var e: Array = _glbs[i]
		var c: Vector3 = e[0].global_position if e[0].is_inside_tree() else e[0].position
		var d := INF
		for p: Vector2 in focus:
			d = minf(d, p.distance_to(Vector2(c.x, c.z)))
		if e[1].is_empty() and d < e[3]:
			var path: String = e[4] if e.size() > 4 else ""
			if not sync and path != "" and not ResourceLoader.has_cached(path) and not _glb_ready.has(path):
				if not _glb_req.has(path):
					_glb_req[path] = true
					ResourceLoader.load_threaded_request(path, "", true)
				continue  # loading on a worker thread; instantiated on a later call
			if not sync:
				if inst_left <= 0:
					continue
				inst_left -= 1
			_reloading = true
			var tg := Time.get_ticks_usec()
			e[1] = e[2].call()
			_slow("glb " + e[0].name, Time.get_ticks_usec() - tg)
			_reloading = false
			_glb_ready.erase(path if e.size() > 4 else "")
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
	if lm.id == "falls_park" and _has("res://assets/v3/falls_core.glb"):
		return "res://assets/v3/falls_core.glb"
	var v2 := "res://assets/v2/landmarks/%s.glb" % lm.id
	return v2 if _has(v2) else str(lm.get("model", ""))

# Everything a v2 glb brings: its _emissive.png on at night, empties as world anchors, furniture
# proximity boxes (Cafe), light empties (`light`, *_light_*) into the night lamp pool, stadium lights
# as dedicated wide lights.
const FURNITURE = {"picnic_table": Vector3(2.25, 0.71, 1.73), "bike_rack": Vector3(0.766, 0.903, 0.066), "planter": Vector3(1.1, 0.745, 1.5)}
var stadium_lights: Array[OmniLight3D] = []
var pooled_marks := 0  # landmark light empties added to the lamp pool

const LM_LOW := 0.45  # Low / mobile: landmark glb draw (and so load) distance factor (memory: phones; was 0.6)
func _dress(id: String, xf: Transform3D, inst: Node3D, path: String, em := ""):
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		# hero landmarks: 1.5 km (675 m on Low; the title vista is ~0.1 km); props placed as nodes: 250 m (150 m on Low)
		m.visibility_range_end = (RANGE.props if path.contains("/props/") else RANGE.landmarks) * (LM_LOW if density < 1.0 else 1.0)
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
					for sg in _sg(_cell(c) + Vector2i(dx, dz)):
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
			mat.emission_texture = TexAlias.tex(em)
			mat.emission_energy_multiplier = 0.0
			m.material_override = mat
			_emissive.append(mat)

# Heritage TROLLEY STOP signs (Codex vehicles/trolley_stop{,_lod1}.glb, the trolley_* atlas; origin the post base, -Z
# to the road) at the crowd trolley's stops (crowd/trolley.gd stop_points(): [kerb xz 5 m right of the centreline, road
# forward, name]); on Main St's streetscape the sign stands on the real kerb (half width + 0.6 m). LOD0 to 60 m, LOD1 to
# 250 m, the `light` lantern into the lamp pool, night emissive on both, a post collider. Called by main.gd once the
# crowd is set up (docs/CHECKPOINT-roads.md hand-off), since the world builds before the crowd.
# Codex landmark layouts with planted trees (<id>_layout.json "trees": Hampton Station's courtyard tree pits): a medium
# willow oak / red maple at each, in the landmark frame; placed as nature before _scatter (the footprint blocks the
# scatter's _free_spot, so they are not _tree()s), with the trunk collider and a hammock / wildlife spot.
var layout_trees := 0
func _layout_trees(lms: Array):
	layout_trees = 0
	if server:
		return
	var r := RandomNumberGenerator.new()
	r.seed = 1869
	for lm in lms:
		var js := "res://assets/v2/landmarks/%s_layout.json" % lm.id
		if not FileAccess.file_exists(js):
			continue
		var lay = JSON.parse_string(FileAccess.get_file_as_string(js))
		if not lay is Dictionary or not lay.has("trees"):
			continue
		var xf := _lm_xf(lm)
		for t in lay.trees:
			var q: Array = t.get("position_godot_m", [])
			if q.size() < 3:
				continue
			var wp := xf * Vector3(q[0], q[1], q[2])
			var p := Vector2(wp.x, wp.z)
			var id := ("willow_oak" if r.randf() < 0.6 else "red_maple") + "_medium"
			nature.get_or_add(id, []).append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.9, 1.05)), _at(p)))
			tree_spots.append(p)
			tree_species.append(id)
			var trunk := CylinderShape3D.new()
			trunk.radius = 0.3
			trunk.height = 4.0
			_collide(trunk, Transform3D(Basis(), _at(p, 2.0)))
			layout_trees += 1
	stats.layout_trees = layout_trees

# Mice on Main (Codex props/mice_on_main.glb: nine bronze mice, each node at its ground contact, facing -Z): one per
# spot at the foot of a Main St storefront between the Hyatt and the Westin Poinsett (Court St), spread evenly along
# the street, 15 cm in front of the facade on the sidewalk, facing the street. LOD: drawn to 40 m (they are 10 cm).
const MICE := "res://assets/v2/props/mice_on_main.glb"
var mice := []  # [Node3D, spot xz] (render_stills, checks)
func _mice(w: Dictionary):
	mice.clear()
	if server or not _has(MICE):
		return
	var segs := _segments(w.roads, func(r): return r.get("name", "") in MAIN)
	var north: Vector2 = landmarks_xz.get("hyatt_regency", Vector2(371, -861))
	var south: Vector2 = landmarks_xz.get("statue_vardry_mcbee", Vector2(170, -481))  # Court St, by the Poinsett
	var spots := []  # [distance along north->south, module transform]
	var axis := (south - north).normalized()
	for id in kit:
		if not id.begins_with("storefront") or "corner" in id:
			continue
		for t: Transform3D in kit[id]:
			var p := Vector2(t.origin.x, t.origin.z)
			var s := (p - north).dot(axis)
			if s < -20.0 or s > north.distance_to(south) + 20.0:
				continue
			var near := false
			for sg in segs:
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])) < 24.0:
					near = true
					break
			if near:
				spots.append([s, t])
	if spots.size() < 9:
		return
	spots.sort_custom(func(a, b): return a[0] < b[0])
	var src: Node3D = load(MICE).instantiate()
	for i in 9:
		var t: Transform3D = spots[int((i + 0.5) * spots.size() / 9.0)][1]
		var xf := t * Transform3D(Basis(), Vector3(1.4 if i % 2 == 0 else -1.6, 0, -5.15))  # the facade base (modules 10 m deep)
		xf.origin.y = surface_y(Vector2(xf.origin.x, xf.origin.z)) + Y.main_walk + 0.01
		var node := Node3D.new()
		node.name = "mouse_on_main_%d" % (i + 1)
		node.transform = xf
		var m: Node3D = src.find_child("mouse_%d" % (i + 1), true, false)
		if m:
			var mm := m.duplicate() as Node3D
			mm.transform = Transform3D()
			for g: GeometryInstance3D in ([mm] if mm is GeometryInstance3D else []) + mm.find_children("*", "GeometryInstance3D", true, false):
				g.visibility_range_end = 40.0
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mm)
		add_child(node)
		mice.append([node, Vector2(xf.origin.x, xf.origin.z)])
	src.free()
	stats.mice = mice.size()

# Main St's half width (centre line to kerb) at xz on its streetscape core, else 0 (crow/trolley.gd stop points).
func main_hw_at(xz: Vector2) -> float:
	for e in _cws(_gcell(xz)):
		if e[3] == "main_st" and Geometry2D.get_closest_point_to_segment(xz, e[0], e[1]).distance_to(xz) < e[2] + 1.0:
			return e[2]
	return 0.0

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
		for e in _cws(_gcell(kerb)):  # Main St: from the centre line to its kerb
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
		for fi in _fb_n():  # the county footprint nearest the apron centroid, 500..3000 m2
			if _fb_first(fi).distance_to(ac) > 700 or _fb_src(fi) != "county":
				continue
			var bp := _fb_pts(fi)
			var ba := _area(bp)
			var bc := _centroid(bp)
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
		wm.set_shader_parameter("deep", Color(0.075, 0.17, 0.12))
		wm.set_shader_parameter("shallow", Color(0.14, 0.25, 0.18))
		wm.set_shader_parameter("sheet", Color(0.25, 0.27, 0.21))
		wm.set_shader_parameter("foam_col", Color(0.88, 0.86, 0.77))
		var foam := "res://assets/v2/landmarks/falls_park_foam.png"
		if _has(foam):
			wm.set_shader_parameter("foam_tex", TexAlias.tex(foam))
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
	var ledges: MeshInstance3D = inst.find_child("granite_ledges", true, false)
	if ledges and ledges.get_active_material(0) is BaseMaterial3D:  # polish: the ledges read grey-brown, not black slabs
		var lm := ledges.get_active_material(0).duplicate() as BaseMaterial3D
		lm.albedo_color = Color(0.9, 0.9, 0.92)  # granite: the albedo map's warm tan, cooled toward grey-brown
		lm.roughness = 0.9
		lm.rim_enabled = true
		lm.rim = 0.25
		lm.rim_tint = 0.6
		_emissive.erase(ledges.material_override)
		ledges.material_override = lm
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
	_pump(pump_budget_ms)
	if not _bc_late.is_empty():
		_bc_late_step(2.0)
	_dt_fill(DT_FILL_MS)
	_cache_step()
	_lobby_t -= dt
	if _lobby_t <= 0.0:
		_lobby_t = 0.3
		var cam := get_viewport().get_camera_3d()
		if cam:
			_lobbies_tick(cam.global_position)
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

# --- doors and lobbies (world-content round, Bennett: "fast travel to a business traps the player inside the building")
# Every storefront and warehouse module with a Codex `entrance` marker gets a shallow walk-in lobby behind its door:
# its box collider becomes the building behind the lobby (from LOBBY_D m in), the upper floors over it, the front wall
# split round a collision-free 1.6 x 2.6 m doorway and the lobby's side walls. Within LOBBY_SHOW m of the camera a
# pooled interior (floor, walls, ceiling, a warm lit tone) is drawn inside it. safe_spawn() puts fast travel outside
# the door (or the nearest clear spot), never inside a footprint.
const LOBBY_D := 3.6
const DOOR_W := 1.6
const DOOR_H := 2.6
const LOBBY_H := 3.1
const LOBBY_SHOW := 30.0
var lobbies := []       # [module Transform3D, Vector3 size (w, h, d), local entrance x, front z]
var _lobby_grid := {}   # Vector2i (64 m) -> lobby indices
var _lobby_pool := []   # [MeshInstance3D, lobby index or -1]
var _lobby_meshes := {} # "w|d" -> ArrayMesh
var _lobby_t := 0.0
var kit_markers := {}   # module name -> markers_godot_m (catalogs)

func _lobby(xf: Transform3D, size: Vector3, entrance: Vector3):
	var w := size.x
	var d := size.z
	var zf := -d / 2.0  # the front face (modules face -Z)
	var ex := clampf(entrance.x, -w / 2.0 + DOOR_W / 2.0 + 0.35, w / 2.0 - DOOR_W / 2.0 - 0.35)
	var boxes := [  # [centre, size] in the module frame
		[Vector3(0, size.y / 2.0, (zf + LOBBY_D + d / 2.0) / 2.0), Vector3(w, size.y, d - LOBBY_D)],  # the building behind
		[Vector3(0, (LOBBY_H + size.y) / 2.0, zf + LOBBY_D / 2.0), Vector3(w, maxf(size.y - LOBBY_H, 0.2), LOBBY_D)],  # upper floors
		[Vector3((-w / 2.0 + ex - DOOR_W / 2.0) / 2.0, LOBBY_H / 2.0, zf + 0.15), Vector3(ex - DOOR_W / 2.0 + w / 2.0, LOBBY_H, 0.3)],  # front wall, left
		[Vector3((w / 2.0 + ex + DOOR_W / 2.0) / 2.0, LOBBY_H / 2.0, zf + 0.15), Vector3(w / 2.0 - ex - DOOR_W / 2.0, LOBBY_H, 0.3)],  # front wall, right
		[Vector3(ex, (DOOR_H + LOBBY_H) / 2.0, zf + 0.15), Vector3(DOOR_W, LOBBY_H - DOOR_H, 0.3)],  # lintel
		[Vector3(-w / 2.0 + 0.15, LOBBY_H / 2.0, zf + LOBBY_D / 2.0), Vector3(0.3, LOBBY_H, LOBBY_D)],  # side walls
		[Vector3(w / 2.0 - 0.15, LOBBY_H / 2.0, zf + LOBBY_D / 2.0), Vector3(0.3, LOBBY_H, LOBBY_D)]]
	for b in boxes:
		if b[1].x <= 0.05 or b[1].y <= 0.05 or b[1].z <= 0.05:
			continue
		var bs := BoxShape3D.new()
		bs.size = b[1]
		_collide(bs, xf * Transform3D(Basis(), b[0]))
	var i := lobbies.size()
	lobbies.append([xf, size, ex, zf])
	_lobby_grid.get_or_add(Vector2i(floori(xf.origin.x / 64.0), floori(xf.origin.z / 64.0)), []).append(i)

# The lobby interior, inward faces: floor, ceiling, back wall, side walls and the front wall's inner face round the door.
func _lobby_mesh(w: float, ex: float, zf: float) -> ArrayMesh:
	var key := "%.1f|%.2f" % [w, ex]
	if _lobby_meshes.has(key):
		return _lobby_meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := -w / 2.0 + 0.3
	var x1 := w / 2.0 - 0.3
	var z0 := zf + 0.3
	var z1 := zf + LOBBY_D
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color):  # a b c d counter-clockwise seen from inside
		st.set_color(col)
		for v in [a, b, c, a, c, d]:
			st.add_vertex(v)
	var floor_c := Color("#7A5A3E")
	var wall_c := Color("#E9DCC4")
	var ceil_c := Color("#F3EBDD")
	quad.call(Vector3(x0, 0.02, z0), Vector3(x0, 0.02, z1), Vector3(x1, 0.02, z1), Vector3(x1, 0.02, z0), floor_c)
	quad.call(Vector3(x0, LOBBY_H - 0.05, z0), Vector3(x1, LOBBY_H - 0.05, z0), Vector3(x1, LOBBY_H - 0.05, z1), Vector3(x0, LOBBY_H - 0.05, z1), ceil_c)
	quad.call(Vector3(x0, 0, z1 - 0.01), Vector3(x0, LOBBY_H, z1 - 0.01), Vector3(x1, LOBBY_H, z1 - 0.01), Vector3(x1, 0, z1 - 0.01), wall_c)
	quad.call(Vector3(x0 + 0.01, 0, z0), Vector3(x0 + 0.01, LOBBY_H, z0), Vector3(x0 + 0.01, LOBBY_H, z1), Vector3(x0 + 0.01, 0, z1), wall_c.darkened(0.06))
	quad.call(Vector3(x1 - 0.01, 0, z1), Vector3(x1 - 0.01, LOBBY_H, z1), Vector3(x1 - 0.01, LOBBY_H, z0), Vector3(x1 - 0.01, 0, z0), wall_c.darkened(0.06))
	var dl := ex - DOOR_W / 2.0
	var dr := ex + DOOR_W / 2.0
	for seg in [[x0, dl, 0.0, LOBBY_H], [dr, x1, 0.0, LOBBY_H], [dl, dr, DOOR_H, LOBBY_H]]:  # the front wall's inner face
		if seg[1] - seg[0] > 0.02:
			quad.call(Vector3(seg[1], seg[2], z0 + 0.01), Vector3(seg[1], seg[3], z0 + 0.01), Vector3(seg[0], seg[3], z0 + 0.01), Vector3(seg[0], seg[2], z0 + 0.01), wall_c.darkened(0.1))
	st.generate_normals()
	var m := st.commit()
	_lobby_meshes[key] = m
	return m

var _lobby_mat: StandardMaterial3D
func _lobbies_tick(cam: Vector3):
	if server or lobbies.is_empty():
		return
	if _lobby_mat == null:
		_lobby_mat = StandardMaterial3D.new()
		_lobby_mat.vertex_color_use_as_albedo = true
		_lobby_mat.roughness = 0.9
		_lobby_mat.emission_enabled = true
		_lobby_mat.emission = Color(1.0, 0.86, 0.66) * 0.18  # a lit interior tone (no lights: the Mobile renderer's budget)
		for i in 6:
			var mi := MeshInstance3D.new()
			mi.name = "lobby_%d" % i
			mi.material_override = _lobby_mat
			mi.visible = false
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_lobby_pool.append([mi, -1])
	var near := []
	var c := Vector2i(floori(cam.x / 64.0), floori(cam.z / 64.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for i in _lobby_grid.get(c + Vector2i(dx, dz), []):
				var d: float = lobbies[i][0].origin.distance_to(cam)
				if d < LOBBY_SHOW:
					near.append([d, i])
	near.sort_custom(func(a, b): return a[0] < b[0])
	var want := {}
	for e in near.slice(0, _lobby_pool.size()):
		want[e[1]] = true
	for pe in _lobby_pool:  # keep the ones still wanted, free the rest
		if pe[1] >= 0 and not want.has(pe[1]):
			pe[1] = -1
			pe[0].visible = false
		elif pe[1] >= 0:
			want.erase(pe[1])
	for i in want:
		for pe in _lobby_pool:
			if pe[1] < 0:
				var L: Array = lobbies[i]
				pe[1] = i
				pe[0].mesh = _lobby_mesh(L[1].x, L[2], L[3])
				pe[0].transform = L[0]
				pe[0].visible = true
				break

# Fast travel / map travel target at xz: outside any building (city model, boxes, kits, landmarks): a point in a footprint
# moves out through its street side to 1.5 m in front of it; then the nearest spot that is clear of every footprint.
func safe_spawn(xz: Vector2) -> Vector2:
	var poly := _poly_at(xz)
	var p := xz
	if not poly.is_empty():
		var dir := _road_dir(_centroid(poly))
		var best := INF
		for i in poly.size():  # leave through the edge the street side ray crosses (else the nearest edge)
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			var hit = Geometry2D.segment_intersects_segment(xz, xz + dir * 500.0, a, b)
			if hit != null and xz.distance_to(hit) < best:
				best = xz.distance_to(hit)
				p = hit + dir * 1.5
		if best == INF:
			var cp := xz
			for i in poly.size():
				var q := Geometry2D.get_closest_point_to_segment(xz, poly[i], poly[(i + 1) % poly.size()])
				if q.distance_to(xz) < cp.distance_to(xz) or cp == xz:
					cp = q
			p = cp + (cp - xz).normalized() * 1.5
	for k in 60:  # still in a footprint (a neighbour): spiral out
		var q := p + Vector2.from_angle(k * 2.39996) * (0.6 * sqrt(float(k)))
		if _poly_at(q).is_empty() and not _in_falls(q):
			return q
	return p

func _poly_at(p: Vector2) -> PackedVector2Array:  # a building footprint at p (not a park-sized landmark area or a statue keep-out)
	for poly in bld_grid.get(_gcell(p), []):
		if Geometry2D.is_point_in_polygon(p, poly) and _area(poly) < 6000.0 and not lm_keep.has(poly):
			return poly
	return PackedVector2Array()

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
	var grass := _berm_grass_mat()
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
		var mesh: ArrayMesh = e[0].commit()
		if mesh.get_surface_count() > 0:  # plain arrays + a bound method: the build cache stores neither lambdas nor meshes
			_defer(_tkey(Vector2(o.x, o.z)), _berm_emit.bind(e[2], mesh.surface_get_arrays(0), e[1] != null, o))

# The embankment's grass: the terrain's lawn look, world triplanar like Terrain3D's uv_scale 0.1 (made on first use: a
# warm build-cache load has no _berm_mat, which the cache skips, and apply_season tints it).
func _berm_grass_mat() -> StandardMaterial3D:
	if _berm_mat == null:
		var grass := StandardMaterial3D.new()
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
	return _berm_mat

func _berm_emit(nm: String, arrays: Array, grassy: bool, o: Vector3):
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var wm: Material = _berm_grass_mat() if grassy else null
	if wm == null:  # the walls: the sidewalk concrete, both faces
		wm = (_surf("sidewalk") as Material).duplicate() if SURF.has("sidewalk") else _mat(COL.road)
		if wm is BaseMaterial3D:
			wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var m := MeshInstance3D.new()
	m.name = nm
	m.mesh = mesh
	m.material_override = wm
	m.position = o
	m.visibility_range_end = RANGE.roads
	_tile(_tkey(Vector2(o.x, o.z))).add_child(m)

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
