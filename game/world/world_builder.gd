@tool
# Builds the city from res://data/world.json + landmarks.json at runtime (and in the editor for preview).
# ponytail: rebuilds every launch (~seconds); bake to world.tscn with PackedScene.pack() if startup gets slow.
extends Node3D
const BISTRO = preload("res://world/passerelle.gd")
const GARDEN_PATHS = preload("res://world/linky_walks.gd")
const COTTAGE = preload("res://world/falls_cottage.gd")
const OVERPASSES = preload("res://world/laurens_trail.gd")
const WOODRUFF = preload("res://world/woodruff_trail.gd")
const VERDAE = preload("res://world/verdae_trail.gd")
const SURVIVORS = preload("res://world/survivors_park.gd")
const QUARRY = preload("res://world/quarry_garden.gd")
const REEDY_STAGE = preload("res://world/reedy_stage.gd")
const GREEN = preload("res://world/heritage_green.gd")
const CIVIC = preload("res://world/civic_walks.gd")
const HALLS = preload("res://world/meeting_halls.gd")
const TOWER = preload("res://world/tower_drive.gd")
const VILLAGE = preload("res://world/mill_village.gd")
const EXPO_DRIVE = preload("res://world/expo_drive.gd")
const MEMORIAL = preload("res://world/memorial_hospital.gd")
const HAYWOOD_MALL = preload("res://world/haywood_mall.gd")
const WADE_HAMPTON = preload("res://world/wade_hampton.gd")
const SUNRIFT = preload("res://world/sunrift.gd")
const GATHER_GVL = preload("res://world/gather_gvl.gd")
const CU_ICAR = preload("res://world/cu_icar.gd")
const REEDY_ROAD_BRIDGES = preload("res://world/reedy_road_bridges.gd")
const SC_CHILDRENS_THEATRE = preload("res://world/sc_childrens_theatre.gd")
const LEGACY_PARK = preload("res://world/legacy_park.gd")
const TRAILBLAZER_PARK = preload("res://world/trailblazer_park.gd")
const SHOELESS_JOE_MUSEUM = preload("res://world/shoeless_joe_museum.gd")
const MCPHERSON_PARK = preload("res://world/mcpherson_park.gd")
const FURMAN_GARDENS = preload("res://world/furman_gardens.gd")
const CONESTEE_PRESERVE = preload("res://world/conestee_preserve.gd")
const PARIS_MOUNTAIN_PARK = preload("res://world/paris_mountain_park.gd")
const KROC_SPORTS_PARK = preload("res://world/kroc_sports_park.gd")
const GATEWAY_PARK_TR = preload("res://world/gateway_park_tr.gd")
const MOTOR_MILE = preload("res://world/motor_mile.gd")
const DUKE_LIBRARY = preload("res://world/duke_library.gd")
const PINEHURST = preload("res://world/pinehurst.gd")
const MARQUETTE = preload("res://world/marquette.gd")
const PICKWICK = preload("res://world/pickwick.gd")
const PENDLETON = preload("res://world/pendleton.gd")
const NICHOLTOWN = preload("res://world/nicholtown_center.gd")
const POINSETT = preload("res://world/poinsett_plaza.gd")
const CLEVELAND_PLAY = preload("res://world/cleveland_play.gd")
const SPINNING_YARD = preload("res://world/spinning_yard.gd")
const TEXTILE_MILLS = preload("res://world/textile_mills.gd")
const LOGAN = preload("res://world/logan_park.gd")
const CHURCH = preload("res://world/church_bridge.gd")
const ACADEMY = preload("res://world/academy_bridge.gd")
const WELBORN = preload("res://world/welborn.gd")
const FOCUS = preload("res://world/focus.gd")
const LoadGate = preload("res://world/load_gate.gd")  # b33: every threaded load goes through it (Mac / Deck pool deadlock)
const CityPaint = preload("res://world/city_paint.gd")
const Canopy = preload("res://world/canopy.gd")  # b40: stylised opaque trees behind a flag (canopy.gd)
const PAPERCLIP = preload("res://world/paperclip.gd")  # b41 TRAIL3: the SRT's Paperclip switchback ramp as a built structure
const RICHLAND_CREEK = preload("res://world/richland_creek.gd")
const LITTLE_CREEK = preload("res://world/little_creek.gd")
const UNITY_TRAIL_BRIDGES = preload("res://world/unity_trail_bridges.gd")
const CLEVELAND_CROSSINGS = preload("res://world/cleveland_crossings.gd")
const UNITY_GROUNDS = preload("res://world/unity_grounds.gd")
const HONOR = preload("res://world/honor_plaza.gd")
const STATIC_DETAIL = preload("res://world/static_detail_cache.gd")
const SURVEY_WALLS = preload("res://world/survey_walls.gd")
var paperclip = null  # PAPERCLIP instance (its deck bed is surface_y there), made before Terrain3D loads
var prepared_boot := false  # main.gd opts in before build: the ground prepared on the title and the prepared raster
var detail_cook_dir := ""  # Explicit baker destination; normal launches never write cooked assets.
var _static_detail: RefCounted

# The title prepares the exact CPU terrain sampler before Play. The
# worker owns an unattached builder, its input data and its Image; it never
# creates Terrain3D, touches a save or adds a Node to the SceneTree. Adoption
# transfers ownership once, and a title that is left drains the worker safely.
class GroundPreparation extends RefCounted:
	var _task := -1
	var _result: Dictionary = {}
	var _source: Script
	func start(source: Script, terrain_source: Script):
		_source = source
		_task = WorkerThreadPool.add_task(_build.bind(source, terrain_source, _result), false, "Ground preparation")
	static func _build(source: Script, terrain_source: Script, out: Dictionary):
		var began := Time.get_ticks_usec()
		var builder: Node3D = source.new()
		builder.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
		load("res://world/deck_clean.gd").clean(builder.world_json)
		builder.terrain = terrain_source.new(true)
		builder.prepare_ground_raster(false)
		# Hash the actual immutable source files while the title is already
		# preparing this World. Only the data suffix travels with the ground;
		# version, quality and density are still selected by build() at launch.
		var hash_began := Time.get_ticks_usec()
		out.tile_cache_signature_suffix = builder._tile_cache_data_suffix()
		out.tile_cache_hash_ms = (Time.get_ticks_usec() - hash_began) / 1000.0
		out.terrain = builder.terrain
		builder.terrain = null
		out.path_grade = builder._pg
		out.crossings = builder.xing_grade_stats
		out.paperclip = builder.paperclip
		out.stats = builder.stats
		out.elapsed_ms = (Time.get_ticks_usec() - began) / 1000.0
		builder.free()
	func ready() -> bool:
		return _task < 0 or WorkerThreadPool.is_task_completed(_task)
	func take(source: Script) -> Dictionary:
		if source != _source or not ready(): return {}
		if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task); _task = -1
		var result := _result
		_result = {}
		return result
	func discard():
		if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task); _task = -1
		if is_instance_valid(_result.get("terrain")): _result.terrain.free()
		_result.clear()
	func _notification(what: int):
		if what == NOTIFICATION_PREDELETE:
			if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
			if is_instance_valid(_result.get("terrain")): _result.terrain.free()

static func start_ground_preparation(source: Script, terrain_source: Script) -> RefCounted:
	var preparation := GroundPreparation.new()
	preparation.start(source, terrain_source)
	return preparation

var _prepared_ground: Dictionary = {}
func adopt_ground(preparation: RefCounted) -> bool:
	if not prepared_boot or server or not _prepared_ground.is_empty(): return false
	var data: Dictionary = preparation.take(get_script())
	if data.is_empty(): return false
	_prepared_ground = data
	return true

func consume_ground() -> bool:
	if _prepared_ground.is_empty(): return false
	terrain = _prepared_ground.terrain
	_pg = _prepared_ground.path_grade
	_pg_bridge_idx.clear()
	xing_grade_stats = _prepared_ground.crossings
	paperclip = _prepared_ground.paperclip
	stats.merge(_prepared_ground.stats, true)
	print("GROUND_HANDOFF worker_ms=", _prepared_ground.elapsed_ms)
	_prepared_ground.clear()
	return true

func prepare_ground_raster(notify := true):
	if notify: loading_tick()
	_path_grade_apply()
	if notify: loading_tick()
	_xing_grade()
	if notify: loading_tick()
	_falls_srt_south_grade()
	_lm_pad_grade()
	if notify: loading_tick()
	_paperclip_prepare()
	_srt_level_across()
	if paperclip != null: paperclip.land_upper_end(terrain)
	CHURCH.grade(terrain)
	LOGAN.grade(terrain)
	TOWER.grade(terrain)
	VILLAGE.grade(terrain)
	if not OS.has_feature("web"): SPINNING_YARD.grade(terrain)
	NICHOLTOWN.grade(terrain)
	CLEVELAND_PLAY.grade(terrain)
	HALLS.grade(terrain)
	GREEN.grade(terrain)
	QUARRY.grade(terrain)
	REEDY_STAGE.grade(terrain)
	COTTAGE.grade(terrain)
	BISTRO.grade(terrain)
	preload("res://world/trail_landings.gd").grade(terrain)
	terrain.grade_deck_pads()
	SURVIVORS.grade(terrain)
	OVERPASSES.grade(terrain)
	WOODRUFF.grade(terrain)
	VERDAE.grade(terrain)
	if notify: loading_tick()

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
const FALLS_HALF = Vector2(62, 40)  # the lower part of the falls model's ground, 124 x 80 m; all of it: FIELD.boxes
const FIELD = preload("res://world/reedy_field.gd")
const LIBERTY = preload("res://world/liberty.gd")
const CROSSWALK_ROAD_LIFT := 0.06  # paint stays above both asphalt and intersection patches
const FALLS_SIDEWALK_JOIN := Vector2(65.563984,73.976398)  # OSM sidewalk 4090 at the core boundary
const FALLS_SIDEWALK_IN := Vector2(59.8,73.4)
const FALLS_SIDEWALK_OUT := Vector2(83.8,75.8)
const FALLS_WALK_LIFT := 0.055  # matches FallsDistrict's authored walk top
const FOLIAGE = "res://assets/v2/foliage/%s.glb"  # Codex v2: <species>_<age>.glb + groundcover
const AGES = [["young", 30], ["medium", 45], ["mature", 25]]  # random weights
# Ground cover is modeled in metres, with tip flexibility and bloom flags in UV.
# Keep the original species paths as the placement, interaction and cache keys.
const MEADOW := {
	"res://world/market/river_stone.res": preload("res://world/market/river_stone.res"),
	"res://world/market/winterberry.res": preload("res://world/market/winterberry.res"),
	"res://world/market/switchgrass.res": preload("res://world/market/switchgrass.res"),

	FOLIAGE % "grass_cluster_1": preload("res://world/market/grass_cluster_1.res"),
	FOLIAGE % "grass_cluster_2": preload("res://world/market/grass_cluster_2.res"),
	FOLIAGE % "grass_cluster_3": preload("res://world/market/grass_cluster_3.res"),
	FOLIAGE % "fern_cluster": preload("res://world/market/fern_cluster.res"),
	FOLIAGE % "wildflowers_black_eyed_susan": preload("res://world/market/wildflowers_black_eyed_susan.res"),
	FOLIAGE % "wildflowers_coneflower": preload("res://world/market/wildflowers_coneflower.res"),
}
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
const FOREST_TILE_CAP = {"High": 400, "Low": 80, "Mobile": 56}  # trees per 256 m tile (a full-canopy tile at 13 m holds ~390)
const FOREST_TIERS = {"High": {"full": 30.0, "young": 95.0, "fade": 650.0, "margin": 80.0},
	"Low": {"full": 30.0, "young": 70.0, "fade": 380.0, "margin": 50.0},
	"Mobile": {"full": 22.0, "young": 50.0, "fade": 240.0, "margin": 40.0}}  # mobile pass: phones, impostor-only trees beyond 50 m
var forest := {}  # unused since the lazy forest (forest_data() generates a region's trees for checks)
# --- trees round (build3, trees and foliage) ---------------------------------------------------------------------
# PS2-budget trees (assets-src/build_tree_ps2.py): <species>_<age>.glb ~300-750 triangles, _lod1 ~150-230, one shared 512 px
# atlas, no seasonal geometry (apply_season tints the one mesh). Heights come from tree_meta.json (no glb load to measure).
# Forest = data/trees_aerial.bin (tools/build_tree_points.py: crown detection on the SC aerial + NLCD canopy counts, roads /
# buildings / sidewalks already rejected offline); without it the old NLCD grid below still runs.
# Pop-in: every tier overlaps its neighbour by a crossfade (visibility_range begin/end margins, dithered on Forward+); the
# LOD1 -> card handover uses the same 64 m cells on both sides, then the cards go to 128 m cells (draw calls) where two
# card layers are identical and may overlap freely.
var trees_legacy := false  # checks (tools/check_tree_popin.gd -- --legacy): the pre-build-3 trees (v2 meshes, abutting tiers, NLCD grid) for before / after numbers
const TREE_PS2 = "res://assets/v2/foliage/ps2/%s.glb"
const TREE_META = "res://assets/v2/foliage/ps2/tree_meta.json"
const TREE_AERIAL = "res://data/trees_aerial.bin"
const TREE_XF0 := 8.0      # LOD0 <-> LOD1 crossfade half-width, m
const TREE_XF1 := 16.0     # LOD1 <-> impostor card
const TREE_XF2 := 16.0     # near cards (64 m cells) <-> far cards (128 m cells): crossfade width
const TREE_CARD_LAP := 64.0  # ... and both layers stay on this far past the hand-over (the two cell grids' centres differ by up to 45 m)
const TREE_LOW_KEEP := 2   # Low / mobile: keep records with (variation bits % 2) == 0 (half of the aerial trees)
const TREE_ROAD_MARGIN := 1.0   # m past a carriageway half width where no synthetic / inventory tree may stand
const TREE_WALK_MARGIN := 0.9   # m from a sidewalk line
const FOREST_IDS = ["loblolly_pine_young", "loblolly_pine_medium", "loblolly_pine_mature", "willow_oak_young", "willow_oak_medium",
	"willow_oak_mature", "red_maple_young", "red_maple_medium", "red_maple_mature", "dogwood_young", "dogwood_medium", "dogwood_mature",
	"southern_magnolia_young", "southern_magnolia_medium", "southern_magnolia_mature",
	"crepe_myrtle_young", "crepe_myrtle_medium", "crepe_myrtle_mature",
	"river_birch_young", "river_birch_medium", "river_birch_mature"]  # river birch: external CC0 (USN birch), riparian stands
var _imps := {}   # id -> _impostor(id), built once (its material is the one apply_season tints)
# City tree inventory (tools/osm trees_inventory(): 21,382 living street / park trees, exact positions, species -> model,
# DBH -> age + scale). Placed first; every synthetic tree (_tree: parks, streets, yards, trail rows) and the canopy
# forest skip spots within INV_CLEAR m of one, so the real trees are not doubled.
const INV_CLEAR = 3.0  # perf round: was 6 m, which left no tree 3-6 m from a real one (no hammock pairs by the Cafe)
var _inv_cells := {}  # Vector2i (8 m cell) -> PackedVector2Array of inventory trunks
var _inv_pages := {}  # 8x8 page of 16 m cells -> offset in _inv_meta
var _inv_meta := PackedInt32Array([0, 0])
var _inv_pts := PackedVector2Array()
const GROUND_CAP = 80000
const PROPS = "res://assets/models/props/%s.glb"
const CELL = 32.0                   # spatial hash cell, m
const MILE = 1609.0
const TILE = 256.0                  # world chunk size, m
const RANGE = {"roads": 900.0, "buildings": 900.0, "mills": 600.0, "landmarks": 1500.0, "houses": 300.0, "trees": 500.0, "props": 250.0, "grass": 120.0}
# MultiMesh cell per category: visibility range is measured to the cell's AABB center, so cells must be
# small next to the range (grass 120 m needs 64 m cells, not 256 m tiles).
const CELLS = {"buildings": 256.0, "mills": 256.0, "houses": 256.0, "trees": 128.0, "props": 128.0, "grass": 64.0}
const TREE_NEAR_CELL := 64.0  # smaller range-check AABBs for LOD0/LOD1; far impostors keep the 128 m batch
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
	"Ultra": {"full": 48.0, "young": 190.0, "fade": 450.0, "margin": 100.0, "ground": 100.0, "gmargin": 30.0,
		"stream": 1200.0, "hyst": 200.0, "terrain": 4000.0},
	"Low": {"full": 35.0, "young": 90.0, "fade": 250.0, "margin": 50.0, "ground": 50.0, "gmargin": 15.0,
		"stream": 600.0, "hyst": 150.0, "terrain": 1600.0},
	# mobile pass (phones, Mali-G7x / Adreno 6xx): trees full to 25 m, LOD1 to 60 m, cards beyond to 200 m; fog hides the edge
	"Mobile": {"full": 25.0, "young": 60.0, "fade": 200.0, "margin": 35.0, "ground": 35.0, "gmargin": 12.0,
		"stream": 450.0, "hyst": 120.0, "terrain": 1200.0}}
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
var _night_level := 0.0
var _night_emissive_last := -1.0
var night_emissive_update_count := 0
const NIGHT_EMISSIVE_STEP := 0.02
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
var _laurens_overpass := false
var _haywood_overpass := false
var _woodruff_overpass := false
var _verdae_overpass := false
var _verdae_bridge := -1
var _laurel_ext_bridge := -1
var trail_bridges := []  # SRT bridges at water and road crossings: [Transform3D, span m, deck y start, deck y end, centre xz, trail dir]
var _unity_trail_bridges: Array = []  # real bank-to-bank decks and connected curved landing profiles
var _cleveland_crossings: Array = []  # Cleveland Park twin Reedy bridges + Richland Creek crossing
var trail_gates := {}    # no bollard gates on the SRT (removed); kept empty for crowd.gd
var kiosks := []         # trailhead kiosks: [Vector3 read point, Vector2 kiosk xz, String trailhead]
var path_lights := 0
var anchors := {}     # landmark id -> {empty name: world position}  # Falls Park path_light_* empties added to the lamp pool
var jets: Array[Node3D] = []
var _jet_spray: MultiMeshInstance3D
var mists: Array[GPUParticles3D] = []
var _jet_t := 0.0
const JET_ON := 6.0   # s on, then 2 s off
const JET_OFF := 2.0  # falls_park.glb garden_N empties, world space (one tree each)
const FALLS_IDS = ["liberty_bridge", "falls_park"]
const FALLS_MARKERS = {"liberty_bridge": Vector2(62.6, 85.9), "falls_park": Vector2(-35.3, 102.8)}  # their signs: by the plaza path at the bridge's east end, and by the trail on the west bank
var nature := {}     # nature id -> Array[Transform3D]
var props := {}      # prop id -> Array[Transform3D]
var seg_grid := {}   # Vector2i -> [[a, b, clearance, is_trail]] roads + trail
var bld_grid := {}   # Vector2i -> [PackedVector2Array] building footprints
var _mill_solids := {}  # Exact mill walls are solid even where their landscaping is reserved.
var corridor_large := {}  # Confirmed building outlines above the park-sized exclusion threshold.
var bld_spots := PackedVector2Array()  # one point 2 m outside each footprint (delivery targets)
var rng := RandomNumberGenerator.new()
var sts := {}          # "kind|x|y" -> [SurfaceTool, Color, vcol, kind, tile]
var _walk_weld := {}   # SurfaceTool instance -> 1 mm cells of canonical raised-walk vertices
var tiles := {}        # Vector2i -> Node3D (built tiles only)
var walk_tiles := {}   # Vector2i -> merged raised-walk collider and kerb face data
var _walk_road_pts := PackedVector2Array()
var _walk_road_off := PackedInt32Array([0])
var _walk_road_bounds := PackedFloat32Array()
var _walk_road_grid := {}  # 64 m cell -> road polygon indices (packed into _walk_road_pages/ids)
var _walk_road_pages := {}
var _walk_road_ids := PackedInt32Array([0])
var _main_walk_clips := {}  # brick/concrete Main St walks own their paving over duplicate City sidewalks
var _bulbout_polys := []
var _bulbout_grid := {}
var _walk_junction_clips := {}  # 64 m cell -> junction polygons to subtract from raised walks
var tile_bodies := {}  # Vector2i -> StaticBody3D; in the tree only near a rider
var _later := {}       # Vector2i -> Array[Callable]: everything a tile's nodes are (re)built from
var _built := {}       # Vector2i -> true while the tile's nodes exist
var force_quality := ""  # checks: "Low" = the mobile tier (tools/check_world.gd -- --mobile)
var world_json := {}  # main.gd's parsed world.json (read only here), set before the build
var stream_focus := Vector2.ZERO  # first build around here (the title vista at the Liberty Bridge); then the camera
var stream_extra: Array = []  # Vector2 xz points streamed in addition to the camera (cutscenes pre-load the next shot)
var _stream_t := 0.0
var _passes := []      # ribbon / polygon passes: [kind, lines or polys, width, up, color, shift] (replayed per tile)
var _bspecs := {}      # Vector2i -> [PackedVector2Array footprint, height, wall color, window seed] boxes of that tile
var _bcol := {}        # Vector2i -> the tile's current wall color (SurfaceTool.set_color semantics)
# Tile collider indices refer to the shared shape palette. Store the four
# Transform3D columns directly so only live tiles need boxed transforms.
var _cols := {}        # tile -> {shapes: PackedInt32Array, columns: PackedVector3Array}
var _cols_shapes := []
var _cols_sid := {}    # process-local shape id -> palette index, only needed during placement
var _specs := []       # [name, glb, category, vis, card, material, customs, pick, transforms, cell size]
var _mms := {}         # tile -> {cells: [spec, x, z, begin, end, ...], indices: instance indices}
const MM_STRIDE := 5
var _detail_mm_calls := {}  # tile -> fine visual emitters; colliders and LOD1 emitters stay in _later
var _detail_mm_live := {}   # fine visual tiles currently materialized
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
var bakery_stops := []
var kits := {}       # mill + house module id -> Array[Transform3D]
var density := 1.0   # foliage: 0.5 on Low quality or a non-Forward+ renderer
var tier: Dictionary = TIERS.High  # TIERS.Low with density 0.5
var tree_spots := PackedVector2Array()  # every scattered tree trunk (hammock)
var _tree_grid := {}    # Vector2i (64 m) -> Array of tree_spots indices (trees_near), indexed lazily as trees are added
var _tree_indexed := 0
var tree_species := PackedStringArray() # parallel: <species>_<age>
var forest_stands := {} # tree_spots index of a streamed tree -> Vector3(foot, size, turn), for the birds in it (wildlife.gd); the city's trees: camera/canopy.gd planted()
var terrain: Node3D  # world/terrain.gd; height() is the ground everything below sits on
const Y = {"sidewalk": 0.16, "shoulder": 0.12, "main_walk": 0.17, "riverbank": 0.11, "roads": 0.045, "runway": 0.18, "trail": 0.2, "river": 0.1, "parks": 0.08, "water": 0.12, "aprons": 0.14}
const RIVER_ROCK := "res://assets/v2/roads/river_rock_albedo.png"
const UNITY_GARDEN := Rect2(-1260, -904, 539, 497)
const DRAPE = 12.0   # max edge, m, of ribbon pieces and draped polygon triangles (terrain pixel is 4 m)

var async_boot := false
var _boot_complete := false

func _ready():
	if not async_boot:
		build()

func build():
	for c in get_children():
		c.free()
	srt_layer = null
	main_st_layer = null
	_unity_trail_bridges.clear()
	_cleveland_crossings.clear()
	lamp_grid.clear(); lamp_pool.clear(); cobra_grid.clear(); cobra_pool.clear(); seats.clear(); food_trucks.clear(); market_tents.clear(); bcycle_docks.clear(); bcycle_refs.clear(); counters.clear(); leaf_cells.clear(); porch_grid.clear(); porch_pool.clear(); house_porch.clear(); house_ways.clear(); _kit_fit_grid.clear(); bakery_stops.clear(); house_counts.clear(); _house_spots.clear(); _emissive.clear(); night_on = false; _night_level = 0.0; _night_emissive_last = -1.0; night_emissive_update_count = 0; slides.clear(); elevators.clear(); trail_bridges.clear(); span_decks.clear(); berm = {}; _berm_rect = Rect2(); _berm_grass.clear(); trail_gates.clear(); kiosks.clear(); jets.clear(); path_lights = 0; windsocks.clear(); anchors.clear()
	river_gaps = 0; _river_x.clear(); _river_tree_grid.clear()
	nature.clear(); forest.clear(); _imps.clear(); _inv_cells.clear(); _inv_pages.clear(); _inv_meta = PackedInt32Array([0, 0]); _inv_pts = PackedVector2Array(); props.clear(); bld_spots.clear(); kit.clear(); seg_grid.clear(); _seg_pages.clear(); _seg_ids = PackedInt32Array([0]); _cw_pages.clear(); _cw_ids = PackedInt32Array([0])
	bld_grid.clear(); _mill_solids.clear(); corridor_large.clear(); stats.clear()
	dt_shown.clear(); dt_detail_shown.clear(); _dt_fill_q.clear()
	if is_instance_valid(dt_root): dt_root.free()
	dt_root = null
	sts.clear(); _walk_weld.clear(); tiles.clear(); tile_bodies.clear(); lm_rects.clear(); mills.clear(); mill_done.clear(); kits.clear()
	hero_lights.clear(); _hero_n.clear(); _dropped.clear(); trolley_stops.clear(); lm_keep.clear(); _keep_grid.clear(); _keep_pages.clear(); _keep_ids = PackedInt32Array([0]); _keep_pts = PackedVector2Array(); _keep_off = PackedInt32Array([0]); lobbies.clear(); _lobby_grid.clear(); _lobby_pool.clear()
	_canopy = {}; _forest_seen.clear(); _forest_n = 0; _card_ids.clear(); _imp_h.clear(); _heights.clear()
	_lm_inv.clear(); _falls_inv = null; _styles.clear(); _kit_n = 0; _style_order.clear(); _kit_boxes.clear()
	_packed = false; _seg_tab = PackedFloat32Array(); _seg_trail = PackedByteArray(); _cw_tab = PackedFloat32Array(); _cw_ki = PackedByteArray(); _cw_kinds = PackedStringArray()
	_lod_pairs.clear()
	if is_instance_valid(far_field):
		far_field.wait_all()
		far_field.free()
	far_field = null
	_far_off = false
	_later.clear(); _built.clear(); _passes.clear(); _specs.clear(); _mms.clear(); _detail_mm_calls.clear(); _detail_mm_live.clear(); _mm_src.clear(); _mm_use.clear(); _bspecs.clear(); _foot_kits.clear(); _foot_bases.clear(); _bcol.clear(); _cols.clear(); _em_rules.clear(); _em_mats.clear(); _seasoned.clear()
	_cols_shapes.clear(); _cols_sid.clear()
	var q: String = force_quality if force_quality != "" else load("res://world/env.gd").load_quality()
	fx_quality = q
	# the Low / mobile world: the Low tier (desktop Low runs the Mobile renderer too) or a phone; perf round: no longer the
	# renderer alone, so a desktop High on the Mobile renderer keeps the full world (render_stills: --quality=Low for phones)
	density = 0.22 if q == "Basic" else 0.5 if q == "Low" or (RenderingServer.get_current_rendering_method() == "gl_compatibility") else 1.0
	tier = TIERS.Low if density < 1.0 else (TIERS.Ultra if q == "Ultra" else TIERS.High)
	if (OS.has_feature("mobile") or load("res://world/env.gd").steam_deck()) and q in ["Basic","Low"]:
		tier = TIERS.Mobile
	if q == "Basic":
		tier = TIERS.Low.duplicate()
		tier.merge({"full": 15.0, "young": 40.0, "fade": 140.0, "ground": 18.0, "stream": 330.0, "terrain": 900.0}, true)
	stats.quality = "%s renderer=%s" % [q, RenderingServer.get_current_rendering_method()]
	_cache_open(q)
	_bc_start(q)  # the build cache's signature (md5 of the data) and its read + unpack, on a worker from here
	if _static_detail: _static_detail.finish_read()
	_static_detail=STATIC_DETAIL.new()
	_static_detail.begin(q,density,prepared_boot and not server,detail_cook_dir,{"tier":tier.duplicate(true),"canopy":Canopy.on()})
	tree_spots.clear()
	tree_species.clear()
	forest_stands.clear()
	_tree_grid.clear()
	_tree_indexed = 0
	stats.ms = {"_t": Time.get_ticks_msec()}  # stage timings for check_world
	stats.mem = {}  # stage -> [static MB, resident MB (Linux /proc; -1 elsewhere)] after it (check_world memory budget)
	var lap := func(k): stats.ms[k] = Time.get_ticks_msec() - stats.ms._t; stats.ms._t = Time.get_ticks_msec(); stats.mem[k] = [OS.get_static_memory_usage() / 1000000, rss_mb()]; loading_tick(STAGE_DONE.get(k, load_progress))
	load_progress = 0.0
	var prepared_ground := consume_ground()
	if not prepared_ground: terrain = load("res://world/terrain.gd").new(prepared_boot)
	terrain.server = server
	terrain.radius = tier.terrain
	terrain.focus0 = stream_focus
	if not prepared_ground: prepare_ground_raster()
	add_child(terrain)
	lap.call("terrain")
	if async_boot: await get_tree().process_frame
	var lms: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json"))
	_extra_lms = _extra_landmarks(lms)
	lms.append_array(_extra_lms)
	lms = lms.filter(func(lm): return FOCUS.contains(Vector2(lm.x, lm.z)))
	_bc_open(q)
	var lmc := _bc_side_load("lm")  # the landmark glbs' footprints, from the last launch
	var lmc_new := {}
	var baked_bounds: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmark_bounds.json")) if FileAccess.file_exists("res://data/landmark_bounds.json") else {}
	for lm in lms:  # all positions first (_lm_xf aims Furman's tower at the lake landmark)
		landmarks_xz[lm.id] = Vector2(lm.x, lm.z)
	for lm in lms:
		lm.model = _model(lm)
		if lm.id == "springer_street_tunnel" and _has(lm.model):
			_berm(lm)  # before anything is draped: roads, sidewalks, lamps and grass ride on the embankment
		if lm.id == "falls_park" and ResourceLoader.exists(lm.model):
			falls = _lm_xf(lm)
			_falls_inv = falls.affine_inverse()
			FIELD.ready()
		if lm.get("mill"):
			mills.append(Vector2(lm.x, lm.z))
		if ResourceLoader.exists(lm.model):
			var r := Rect2()
			if baked_bounds.has(lm.model):
				var b: Array = baked_bounds[lm.model]
				r = Rect2(b[0], b[1], b[2], b[3])
			elif lmc.get("rects", {}).has(lm.model):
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
				# Briar and Cleveland have apartments on the opposite
				# blocks, but the Sirrine forecourt and service lot are open.
				if lm.id=="hyatt_regency":
					_lm_keep_add(_lm_xf(lm),Rect2(-12.,-56.,33.,26.))
				if lm.id=="lanneau_norwood_funderburk_house":
					_lm_keep_add(_lm_xf(lm),Rect2(-4.5,-31.8,9.,22.2))
				if lm.id=="sirrine_stadium":
					var site:=_lm_xf(lm)
					# Preserve the forecourt and service parking as open space.
					# Reject conflicting infill without treating them as interiors.
					for lot: Rect2 in [Rect2(-48.,-121.,96.,45.),Rect2(-80.,-57.,26.,114.)]:
						lm_rects.append([site,lot])
						_lm_keep_add(site,lot)
			if r.has_area() and lm.id not in FALLS_IDS:  # world-content round: no tree or prop on any landmark (Rusty, statues)
				if lm.id=="fluor_field":  # the park's real outline: the square round it swallowed the City's oaks along Main Street
					for band: Rect2 in _ballpark_bands(): _lm_keep_add(_lm_xf(lm), band)
				else: _lm_keep_add(_lm_xf(lm), r.grow(1.5 if r.get_area() > 100 else 2.0))
			for kr: Rect2 in load("res://world/landmark_skirts.gd").keep_rects(str(lm.id)):  # b36: landmark_skirts' flights (Peace Center steps) stay clear of trees
				_lm_keep_add(_lm_xf(lm), kr)
			if str(lm.id) == "peace_center":  # b37: sidewalk ribbons draped across the plaza read as a grey ledge through the monument lettering from the street
				_peace_plaza_inv = _lm_xf(lm).affine_inverse()
			if str(lm.id) == "peace_center":  # b37: the street trees that stood between S Main St and the hall's "PEACE CENTER" lettering
				for tc: Vector2 in PEACE_SIGN_CLEAR:
					_lm_keep_add(_lm_xf(lm), Rect2(tc - Vector2(3.5, 3.5), Vector2(7.0, 7.0)))
			_lm_pads(lm)
	# b36 (HOME): the cottage's lot on Traction St (game/home/home.gd SITE): no world tree in its yard hiding the porch
	var home_gd = load("res://home/home.gd") if ResourceLoader.exists("res://home/home.gd") else null
	var hconst: Dictionary = home_gd.get_script_constant_map() if home_gd is Script else {}
	if hconst.get("SITE") is Vector2:
		var hring := PackedVector2Array()
		for i in 12:
			hring.append(hconst.SITE + Vector2.from_angle(TAU * float(i) / 12.0) * HOME_LOT_R)
		lm_keep.append(hring)
	# b36 (UNITY sign): the Unity Park sign's footprint and its lawn east to the Hudson St sidewalk stay clear of scatter
	var us = load("res://world/unity_sign.gd") if ResourceLoader.exists("res://world/unity_sign.gd") else null
	if us is Script and (us as Script).can_instantiate():
		var ur = us.keep_ring()
		if ur is PackedVector2Array and ur.size() >= 3: lm_keep.append(ur)
	# b37 (DISTRICT): no scatter tree, groundcover or prop inside the Conference District lot (district_site.json site_ring): the
	# autumn trees hid the wrecking ball and trucks in build mode. Perimeter sidewalk trees lie outside the ring and stay.
	if FileAccess.file_exists("res://district/district_site.json"):
		var dsj = JSON.parse_string(FileAccess.get_file_as_string("res://district/district_site.json"))
		if dsj is Dictionary and dsj.get("site_ring") is Array and dsj.site_ring.size() >= 3:
			var dring := PackedVector2Array()
			for dq in dsj.site_ring: dring.append(Vector2(float(dq[0]), float(dq[1])))
			lm_keep.append(dring)
			_district_keep = dring
	# b36 (zip lines): the shortcuts' cable corridors (explore/shortcuts.gd tree_clearings(): Paris Mountain, Honor Tower) stay tree-free
	var sc_path := "res://explore/shortcuts.json"
	var sc_gd = load("res://explore/shortcuts.gd") if ResourceLoader.exists("res://explore/shortcuts.gd") else null
	if sc_gd is Script:
		var sc_c: Dictionary = (sc_gd as Script).get_script_constant_map()
		sc_path = str(sc_c.get("DATA", sc_path))
	if FileAccess.file_exists(sc_path):
		var sc_j = JSON.parse_string(FileAccess.get_file_as_string(sc_path))
		for d in (sc_j.get("shortcuts", []) if sc_j is Dictionary else []):
			if str(d.get("type", "")) != "zip" or not d.has("top") or not d.has("bottom"): continue
			var za := Vector2(float(d.top[0]), float(d.top[2]))
			var zb := Vector2(float(d.bottom[0]), float(d.bottom[2]))
			if za.distance_to(zb) < 1.0: continue
			var zn := (zb - za).normalized().orthogonal() * 5.0
			lm_keep.append(PackedVector2Array([za + zn, zb + zn, zb - zn, za - zn]))
			if str(d.get("id", "")) == "zip_paris_summit":  # the summit mast (26 m): a 6 m circle round its foot
				var mr := PackedVector2Array()
				for k in 12: mr.append(za + Vector2.from_angle(TAU * float(k) / 12.0) * 6.0)
				lm_keep.append(mr)
	if paperclip != null:  # b41 TRAIL3: the Paperclip deck
		lm_keep.append_array(paperclip.keep_rings())
	var wt_ring := PackedVector2Array()  # b41 TRAIL3: Hampton Station's water tower on its real spot (_hampton_tower)
	for i in 12:
		wt_ring.append(HAMPTON_TOWER_REAL + Vector2.from_angle(TAU * float(i) / 12.0) * 7.5)
	lm_keep.append(wt_ring)
	# Playing surfaces and the trailside garden own their planting clearances.
	lm_keep.append_array(preload("res://world/unity_destination_layout.gd").clearings())
	if HONOR_PLAZA: lm_keep.append(preload("res://world/honor_plaza.gd").keep_ring())
	lm_keep.append_array(UNITY_GROUNDS.keep_rings())
	lm_keep.append_array(NICHOLTOWN.keep_rings())
	if not OS.has_feature("web"): lm_keep.append(DUKE_LIBRARY.clearing())
	if not OS.has_feature("web"): lm_keep.append(PINEHURST.clearing())
	if not OS.has_feature("web"): lm_keep.append(SUNRIFT.clearing())
	if not OS.has_feature("web"): lm_keep.append(GATHER_GVL.clearing())
	if not OS.has_feature("web"): lm_keep.append_array(CU_ICAR.clearings())
	if not OS.has_feature("web"): lm_keep.append(SC_CHILDRENS_THEATRE.clearing())
	if not OS.has_feature("web"): lm_keep.append_array(LEGACY_PARK.clearings())
	if not OS.has_feature("web"): lm_keep.append_array(TRAILBLAZER_PARK.clearings())
	if not OS.has_feature("web"): lm_keep.append(SHOELESS_JOE_MUSEUM.clearing())
	if not OS.has_feature("web"): lm_keep.append_array(MCPHERSON_PARK.clearings())
	if not OS.has_feature("web"): lm_keep.append_array(FURMAN_GARDENS.clearings())
	if not OS.has_feature("web"): lm_keep.append_array(CONESTEE_PRESERVE.clearings())
	if not OS.has_feature("web"): lm_keep.append_array(PARIS_MOUNTAIN_PARK.clearings())
	if not OS.has_feature("web"): lm_keep.append_array(KROC_SPORTS_PARK.clearings())
	if not OS.has_feature("web"): lm_keep.append_array(GATEWAY_PARK_TR.clearings())
	lm_keep.append_array(VERDAE.clearings())
	if not OS.has_feature("web"): lm_keep.append_array(MEMORIAL.clearings())
	lm_keep.append_array(CLEVELAND_PLAY.keep_rings())
	lm_keep.append_array(preload("res://world/north_town.gd").keep_rings())
	_story_clear_index()
	TOWER.reserve(self)
	VILLAGE.reserve(self)
	TEXTILE_MILLS.reserve(self)
	if not OS.has_feature("web"): SPINNING_YARD.reserve(self)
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
	if async_boot: await get_tree().process_frame
	# world.json: main.gd's parse when it gave one (world_json), else ours (launch time: it was parsed twice, ~0.3 s each)
	var shared_w := not world_json.is_empty()
	var w: Dictionary = world_json if shared_w else JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	if not shared_w: load("res://world/deck_clean.gd").clean(w)  # b38 (main.gd cleaned its own parse)
	_market_plan(w)
	_dt_load()  # the city's downtown model (needs lm_rects and falls, set above)
	_fb_open()  # the footprints (buildings.bin packed, else buildings.json lines); dicts made per use, not all at once
	var pj = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json")) if FileAccess.file_exists("res://data/places.json") else {}
	_nb_grid.clear()
	nb_polys = pj.get("neighborhoods", [])
	parks_zones = pj.get("parks", [])
	counter_sites = []  # trail counters removed (Bennett): not placed, read or shown
	profiles = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/profiles.json")) if FileAccess.file_exists("res://data/content/profiles.json") else {}
	patios = 0
	nb_house_counts.clear(); nb_signs = 0; churches = 0; bells.clear(); church_types.clear(); schools = 0; markers = 0; fence_runs = 0
	lap.call("json")
	if async_boot: await get_tree().process_frame
	_rails = w.get("railroads", [])
	_kgmu(w)
	lap.call("kgmu")
	if async_boot: await get_tree().process_frame
	if falls != null:
		terrain.holes(FIELD.boxes.map(func(b: Rect2): return [falls * Transform3D(Basis(), Vector3(b.get_center().x, 0, b.get_center().y)), b.size / 2.0]))  # the falls model brings its own ground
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
		_pack_bases()
		_bc_save()
	_bc_journal.clear()
	# A compact launch cache already holds the finished overpass batches.
	var compact := not server and not OS.has_feature("web") and q in ["Low", "Basic"]
	for k: Vector2i in _bridge_rail_meshes:
		var batch = _bridge_rail_meshes[k]
		if batch is SurfaceTool:
			_bridge_rail_meshes[k] = _bridge_batch(batch, compact)
	_unity_banks(w.trail)
	_furniture(w)
	_fitted_walk_grid.clear()
	_mice()
	lap.call("furniture")
	if async_boot: await get_tree().process_frame
	_landmarks()
	if not OS.has_feature("web") and not server:
		var corridors := _authored_detail("corridors",func():
			DUKE_LIBRARY.new().build(self)
			PINEHURST.new().build(self)
			if _marquette_lot >= 0: MARQUETTE.new().build(self)
			PICKWICK.build(self)
			MOTOR_MILE.new().build(self)
			EXPO_DRIVE.build(self)
			MEMORIAL.build(self)
			HAYWOOD_MALL.build(self)
			WADE_HAMPTON.build(self)
			SUNRIFT.build(self)
			GATHER_GVL.build(self)
			CU_ICAR.build(self)
			SC_CHILDRENS_THEATRE.build(self)
			LEGACY_PARK.build(self)
			TRAILBLAZER_PARK.build(self)
			SHOELESS_JOE_MUSEUM.build(self)
			MCPHERSON_PARK.build(self)
			FURMAN_GARDENS.build(self)
			CONESTEE_PRESERVE.build(self)
			PARIS_MOUNTAIN_PARK.build(self)
			KROC_SPORTS_PARK.build(self)
			GATEWAY_PARK_TR.build(self)
			SPINNING_YARD.build(self)
			return {})
		if compact:
			_prime_sign_atlases(corridors.nodes)
	NICHOLTOWN.add(self)
	CLEVELAND_PLAY.add(self)
	stats.textile_mills = TEXTILE_MILLS.install(self)
	UNITY_GROUNDS.add_mulch(self, w.trail)
	if paperclip != null and not server:  # b41 TRAIL3: the Paperclip deck, walls and fences (and their collider)
		var deck:=_authored_detail("paperclip",func():
			paperclip.build(self,terrain)
			return {"stats":paperclip.stats.duplicate(true)})
		paperclip.stats=deck.state.get("stats",paperclip.stats)
	if falls != null and ResourceLoader.exists("res://world/falls_district.gd"):
		var district:=_authored_detail("falls_district",func():
			var falls_scene:=FallsDistrict.new()
			falls_scene.name="FallsDistrict"
			falls_scene.configure(self,falls,q)
			add_child(falls_scene)
			stats.falls_district={"paths":falls_scene.plan.get("paths",[]).size(),"features":falls_scene.plan.get("features",[]).size(),"colliders":falls_scene.collision_count}
			return {"bench_segs":falls_scene.bench_segs.duplicate(true),"stats":stats.falls_district})
		if district.cached: STATIC_DETAIL.bind_falls(self,district.nodes,district.state)
	lap.call("landmarks")
	if async_boot: await get_tree().process_frame
	var trail_start := get_child_count()
	_trail_features(w)
	var plazas:=_authored_detail("plazas",func():
		preload("res://world/downtown_plaza_details.gd").build(self)
		POINSETT.build(self)
		preload("res://world/west_end.gd").build(self)
		PENDLETON.build(self)
		preload("res://world/camperdown_plaza.gd").build(self)
		preload("res://world/camperdown_fronts.gd").build(self)
		return {})
	if plazas.cached: STATIC_DETAIL.bind_plaza(self,plazas.nodes)
	preload("res://world/one_west.gd").build(self)
	_dt_decks_place()
	if compact:
		_prime_sign_atlases(get_children().slice(trail_start))
	lap.call("trail_features")
	if async_boot: await get_tree().process_frame
	if not shared_w:
		w.clear()  # world.json + footprints: everything is data or deferred tile content now (main keeps a shared one)
	world_json = {}
	# bld_grid stays: the lazy forest's _free_spot reads it when a tile streams in
	_pack_grids()
	_pack_boxes()
	_pack_bases()
	_cols_sid.clear()
	# The frame-budgeted disposal queue does not run during boot. Finish
	# discarding out-of-range GLBs before allocating the first tile meshes.
	_free_step(1e9)
	stream([stream_focus])  # the first ring (STREAM_NEAR) at once; the rest streams in over the next frames (_pump)
	for c in get_children():  # Low / mobile: half-size maps on the glbs that are not streamed (props, trail features)
		if not tiles.values().has(c):
			_mob_node(c)
	set_quality(fx_quality)  # terrain shadow casting (and the tiles built so far)
	lap.call("stream")
	stats.ms.erase("_t")
	_boot_complete = true
	stats.build_cache = bc_stats
	stats.static_detail=_static_detail.stats.duplicate(true)
	stats.static_detail.validation_ms=_static_detail.io.get("validation_ms",0.0)
	stats.static_detail.fallback=_static_detail.io.get("reason","")

# Godot starts a separate 1024² glyph atlas per large sign font, size and
# outline width. Start with smaller empty pages before Label3D draws.
# Six em fits the widest sign alphabet. The text server can add pages
# and still rasterizes each glyph at full size.
func _prime_sign_atlases(nodes: Array):
	var ts := TextServerManager.get_primary_interface()
	for node: Node in nodes:
		for label: Label3D in node.find_children("*", "Label3D", true, false):
			if not label.font or label.font_size <= 64: continue
			var faces := label.font.get_rids()
			if faces.is_empty() or ts.font_is_multichannel_signed_distance_field(faces[0]): continue
			var rid: RID = faces[0]
			for outline in [0, label.outline_size]:
				var size := Vector2i(label.font_size, outline)
				if ts.font_get_texture_count(rid, size) > 0: continue
				var side := maxi(512, label.font_size * 6) if outline == 0 else 512
				var page := Image.create_empty(side, side, false, Image.FORMAT_LA8)
				page.fill(Color(1, 1, 1, 0))
				ts.font_set_texture_image(rid, size, 0, page)

# Only native authored subtrees use this path. Streaming registrations,
# interactive anchors and mutable actor state continue to come from the builder.
func _authored_detail(key: String, build_geometry: Callable) -> Dictionary:
	var fetched: Dictionary=_static_detail.fetch(key,self) if _static_detail else {}
	if not fetched.is_empty():
		fetched.cached=true;return fetched
	var count:=get_child_count()
	var state: Dictionary=build_geometry.call()
	var nodes:=get_children().slice(count)
	if _static_detail: _static_detail.record(key,nodes,state)
	return {"nodes":nodes,"state":state,"cached":false}

# The cached span of build() (_bc_save / _bc_load): streets and trail ribbons, footprint filter, mills, buildings, kits,
# the scatter.
# Between the two City massings on East Court. The same outline supports
# the brick bed, foot height, the two restaurant approaches and picnic seats.
const EAST_COURT := [Vector2(122.61,-377.14),Vector2(154.91,-365.06),
	Vector2(145.98,-341.18),Vector2(113.68,-353.26)]
const EAST_COURT_BOUNDS := Rect2(113.,-378.,43.,38.)
func _in_east_court(q: Vector2) -> bool:
	return EAST_COURT_BOUNDS.has_point(q) and Geometry2D.is_point_in_polygon(q,PackedVector2Array(EAST_COURT))

const ONE_PLAZA := [Vector2(120,-700),Vector2(148,-758),Vector2(239.324,-724.036),Vector2(216.285,-663.696)]  # western Main St curb, 8.5 m from the centre line
func in_one_plaza(p:Vector2)->bool:
	return Geometry2D.is_point_in_polygon(p,PackedVector2Array(ONE_PLAZA))
func _one_city_plaza(_w: Dictionary):
	# ONE City Plaza and the pedestrianized N Laurens corridor are paved, not lawn.
	# The middle span is the former Bergamo/ONE plaza between the two mapped
	# Laurens Street ends. Keep its wide forecourt and narrower approaches separate.
	var south := PackedVector2Array([Vector2(109.2, -620.2), Vector2(113.1, -629.9), Vector2(140.5, -697.5)])
	var plaza := PackedVector2Array([Vector2(140.5, -697.5), Vector2(155.4, -736.9)])
	var north := PackedVector2Array([Vector2(155.4, -736.9), Vector2(179.4, -812.2)])
	for e in [[south, 18.0], [plaza, 30.0], [north, 18.0]]:
		_ribbons("plaza", [e[0]], e[1], Y.main_walk, COL.road)
		for i in e[0].size() - 1:
			_cw_add(e[0][i], e[0][i + 1], e[1] * 0.5, "zone")
	# Court Plaza continues up to the hotel and the old courthouse steps.
	# The mapped basins have their own coping and water at pedestrian height.
	for apron in [
		EAST_COURT,
		[Vector2(88.1,-388.5),Vector2(105.5,-382.0),Vector2(99.9,-367.2),
			Vector2(88.4,-338.0),Vector2(79.2,-341.7),Vector2(85.8,-359.9),
			Vector2(80.6,-363.3),Vector2(82.4,-374.0)],
		# Meet the hotel apron on its edge, without a second layer of brick.
		[Vector2(81.83464,-340.64042),Vector2(88.4,-338.0),Vector2(85.3,-328.0),
			Vector2(76.2,-331.3),Vector2(78.2,-336.4)]
	]:
		_polys("court_brick", _one_plaza_curb_polys(PackedVector2Array(apron)), Y.main_walk + PLAZA_LIFT, COL.road)
	_polys("plaza", _one_plaza_curb_polys(PackedVector2Array(ONE_PLAZA)), Y.main_walk + PLAZA_LIFT, COL.road)
	_polys("plaza", [PackedVector2Array([Vector2(218.46,-539.25), Vector2(213.34,-536.16), Vector2(207.22,-519.86), Vector2(229.72,-511.45), Vector2(236.93,-530.44), Vector2(237.10,-532.67)])], Y.main_walk + PLAZA_LIFT, COL.road)  # mapped Wells Fargo Place courtyard
	road_stats.one_city_plaza_paved = true

func _one_plaza_curb_polys(plaza: PackedVector2Array) -> Array:
	# Use the same exact carriageway/junction outlines that own the visible road.
	# Triangular subtraction preserves holes instead of accidentally paving them.
	var bounds:=Rect2(plaza[0],Vector2.ZERO)
	for point in plaza: bounds=bounds.expand(point)
	var clips:=_walk_clips_for(bounds)
	var idx:=Geometry2D.triangulate_polygon(plaza)
	var pieces: Array=[]
	for i in range(0,idx.size(),3):
		pieces.append(PackedVector2Array([plaza[idx[i]],plaza[idx[i+1]],plaza[idx[i+2]]]))
	for clip: PackedVector2Array in clips:
		var triangles:=Geometry2D.triangulate_polygon(clip)
		for i in range(0,triangles.size(),3):
			var road:=PackedVector2Array([clip[triangles[i]],clip[triangles[i+1]],clip[triangles[i+2]]])
			var next: Array=[]
			for piece: PackedVector2Array in pieces: next.append_array(_subtract_walk_quad(piece,road))
			pieces=next
	return pieces

func _cached_span(w: Dictionary, lms: Array, parks: Array, lap: Callable):
	_road_net(w)  # streets, Main St, sidewalks, junction patches, crosswalks, curb extensions (docs/CHECKPOINT-roads.md)
	loading_tick()  # b47: ticks between the cold span's long steps (the opening card keeps typing)
	_one_city_plaza(w)
	PENDLETON.surfaces(self)
	if not OS.has_feature("web"):
		DUKE_LIBRARY.reserve(self)
		PINEHURST.reserve(self)
		PICKWICK.reserve(self)
		EXPO_DRIVE.reserve(self)
		MEMORIAL.reserve(self)
		HAYWOOD_MALL.reserve(self)
		WADE_HAMPTON.reserve(self)
		SUNRIFT.reserve(self)
		GATHER_GVL.reserve(self)
		CU_ICAR.reserve(self)
		SC_CHILDRENS_THEATRE.reserve(self)
		LEGACY_PARK.reserve(self)
		TRAILBLAZER_PARK.reserve(self)
		SHOELESS_JOE_MUSEUM.reserve(self)
		MCPHERSON_PARK.reserve(self)
		FURMAN_GARDENS.reserve(self)
		CONESTEE_PRESERVE.reserve(self)
		PARIS_MOUNTAIN_PARK.reserve(self)
		KROC_SPORTS_PARK.reserve(self)
		GATEWAY_PARK_TR.reserve(self)
		SPINNING_YARD.surfaces(self)
	_parking_surfaces()  # county pavement owns its land cover, independent of parked-car caps
	for r in w.get("runways", []):
		_ribbons("runway", [r.pts], r.width, Y.runway, COL.runway)
		_index_line(r.pts, r.width / 2 + 5)
	_polys("aprons", w.get("aprons", []), Y.aprons, COL.runway)
	# Draw and keep clear the full network, including the east and west
	# taxiways that are not part of the single circulating traffic route.
	if not w.get("taxiways",[]).is_empty():
		var lanes:Array=w.taxiways+TOWER.links()
		_ribbons("taxiway",lanes,12.,.121,Color("535d62"))
		_ribbons("taxiway_paint",lanes,.184,.162,Color("efbc5c"))
		for line in lanes: _index_line(line,9.8)
	_find_bridges(w)
	_ribbons("trail", w.trail, 4.0, Y.trail, COL.trail)  # trail.gdshader: asphalt, MUTCD dashed centre line, edge lines
	# At Unity the foot of the steep bank meanders from 3 to 8 m off the
	# mapped centre. Extend the gravel inwards, keeping its dry edge at 10 m.
	var widths := []
	for line in w.river:
		widths.append(7.2 if _in_unity_garden(line) else 3.0)
	for side in [-1.0, 1.0]:
		_ribbons("shoulder", w.trail, 0.7, Y.shoulder, COL.park, false, side * 2.35, side)
		var offsets := []
		for width in widths:
			offsets.append(side * (10.0 - width * .5))
		_ribbons("riverbank", w.river, widths, Y.riverbank, COL.river, true, offsets)
	for l in w.trail:
		_index_line(l, 3.0, true)
	loading_tick()
	_trail_junctions(w)
	loading_tick()
	_trail_crossings(w)
	loading_tick()
	_trail_marks(w)
	loading_tick()
	_ribbons("river", w.river, 14.0, Y.river, COL.river, true)
	for p in w.water.filter(func(p): return not _in_falls(_centroid(p))):
		_water_plane(PackedVector2Array(p.map(_v2)))
	_pack_walk_road_grid()
	lap.call("ribbons+polys")
	var blds := PackedInt32Array()  # footprint indices
	_fb_h.clear()
	_marquette_lot = -1
	var zoo_ring := PackedVector2Array()
	var zoo_bounds := Rect2()
	var zoo_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/zoo_boundary.json"))
	if zoo_data is Dictionary:
		for point in zoo_data.get("ring", []):
			zoo_ring.append(Vector2(float(point[0]),float(point[1])))
	if not zoo_ring.is_empty():
		zoo_bounds = Rect2(zoo_ring[0],Vector2.ZERO)
		for point in zoo_ring:
			zoo_bounds = zoo_bounds.expand(point)
	var dt_main := _seg_index(_segments(w.roads, func(r): return r.get("name", "") in MAIN and r.pts[0][1] > DOWNTOWN_Z)) if not dt_polys.is_empty() else {}
	_overrides_load()
	_works.clear()
	srt_bld_removed = PackedVector2Array()
	srt_bld_info = PackedStringArray()
	for bi in _fb_n():  # outside the falls footprint and the landmark glbs; indexed for scatter and lamps
		var fp := _fb_pts(bi)
		if not zoo_ring.is_empty():
			var zoo_c := _centroid(fp)
			if zoo_bounds.has_point(zoo_c) and Geometry2D.is_point_in_polygon(zoo_c,zoo_ring):
				continue  # authored zoo structures replace generic county extrusions inside the city parcel
			var zoo_vertex := false
			for fq in fp:
				if zoo_bounds.has_point(fq) and Geometry2D.is_point_in_polygon(fq,zoo_ring):
					zoo_vertex = true
					break
			if zoo_vertex:
				continue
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
		if _peace_shell(c) or c.distance_squared_to(SURVIVORS.ROOF_CENTER) < 1.:
			# These outlines reserve the planting area around authored models.
			# In particular, the pavilion roof extends over the public path.
			dt_authored_footprints.append(fp)
			_index_poly(fp)
			continue
		if _under_landmark(c) or VILLAGE.replaces(c) or NICHOLTOWN.exclude_park_prop(c) or CLEVELAND_PLAY.replaces(c) or TEXTILE_MILLS.suppresses(c):
			continue
		if OSM_REMOVED.any(func(q): return c.distance_to(q) < 3.0):
			continue  # b36: an OSM footprint replaced by an authored structure (see OSM_REMOVED)
		if not OS.has_feature("web") and GATHER_GVL.owns_footprint(c):
			continue  # Gather GVL shipping-container food hall replaces raw OSM boxes and floating roof
		if not OS.has_feature("web") and SC_CHILDRENS_THEATRE.owns_footprint(c):
			continue  # South Carolina Children's Theatre replaces raw OSM extrusion
		if not OS.has_feature("web") and TRAILBLAZER_PARK.owns_footprint(c):
			continue  # Trailblazer Park amphitheater, market pavilion, and restroom pavilion
		if not OS.has_feature("web") and SHOELESS_JOE_MUSEUM.owns_footprint(c):
			continue  # Shoeless Joe Jackson Museum & Baseball Library (356 Field St)
		if not OS.has_feature("web") and MCPHERSON_PARK.owns_footprint(c):
			continue  # McPherson Park Sears Shelter, WPA pavilions, Log Cabin, restrooms
		if not OS.has_feature("web") and FURMAN_GARDENS.owns_footprint(c):
			continue  # Furman Place of Peace replaces raw OSM shed
		if not OS.has_feature("web") and PARIS_MOUNTAIN_PARK.owns_footprint(c):
			continue  # Paris Mountain State Park Lake Placid CCC Bathhouse & shelters
		if not OS.has_feature("web") and KROC_SPORTS_PARK.owns_footprint(c):
			continue  # Kroc Tennis Center Clubhouse & court shed
		if not OS.has_feature("web") and GATEWAY_PARK_TR.owns_footprint(c):
			continue  # Gateway Park Travelers Rest concession & picnic pavilion
		if _commons_lots.has(bi):  # The Commons has its own shells, deck and collision.
			_index_poly(fp)
			continue
		if SRT_CLEAR > 0.0 and not _dt_covers(fp) and not SRT_KEEP.any(func(q): return c.distance_to(q) < 4.0) and trail_corridor_hit(fp, SRT_CLEAR):
			srt_bld_removed.append(c)  # b40 (Bennett): an OSM / county footprint standing on the trail: not built
			srt_bld_info.append("%s h=%.0f a=%.0f pts=%s" % [_fb_type(bi), _fb_h.get(bi, -1.0), _area(fp), JSON.stringify(Array(fp).map(func(v): return [snappedf(v.x, 0.1), snappedf(v.y, 0.1)]))])
			continue
		if _dt_hero_replaces(fp):
			dt_stats.hero_osm_suppressed = dt_stats.get("hero_osm_suppressed", 0) + 1
			continue  # authoritative hero host and its exact collision replace the overlapping OSM extrusion
		if _dt_covers(fp) and not _nb_reclaim(fp, _fb_type(bi)):  # the city's downtown model stands here (a home in Haynie-Sirrine / Alta Vista replaces its massing) (docs/CHECKPOINT-downtown.md)
			var mi := _dt_match(fp) if _dt_frontage(fp, dt_main) else -1
			if mi < 0:
				dt_stats.suppressed = dt_stats.get("suppressed", 0) + 1
				continue
			dt_skip[dt_list[mi].slug] = "main_st_storefronts"  # the Codex storefront modules win on this Main St lot
			_fb_h[bi] = float(dt_list[mi].height_m)  # at the surveyed height
			dt_stats.storefront_lots = dt_stats.get("storefront_lots", 0) + 1
		blds.append(bi)
		if c.distance_squared_to(MARQUETTE.CENTER) < .01 and not OS.has_feature("web") \
				and _fb_type(bi) == "retail" and MARQUETTE.matches(fp) and _dt_overlaps(fp).is_empty():
			_marquette_lot = bi
			MARQUETTE.reserve(self)
		else:
			_index_poly(fp)
		bld_spots.append(fp[0] + (fp[0] - c).normalized() * 2.0)
	for e in dt_polys:  # scatter, lamps and props keep out of the downtown buildings as they do of the boxes
		var slug: String = dt_list[e[2]].slug
		if not dt_skip.has(slug):
			_index_poly(e[0])
			if not dt_whole.has(slug) and not dt_hero_skins.has(slug) and _area(e[0]) > FOOT.MIN_AREA: _foot_ring(e[0])
	lap.call("b_filter_index")
	LOGAN.reserve(self)
	_nb_extras()  # Haynie-Sirrine / Alta Vista homes the footprint file lacks (nb-homes)
	blds = _mills(blds, lms)
	lap.call("b_mills")
	_buildings(blds, w.roads)
	VILLAGE.homes(self)
	VILLAGE.paths(self)
	HALLS.walks(self)
	preload("res://world/residential.gd").place(self)
	preload("res://world/corridor_buildings.gd").install(self)
	_boxes_clear_kits()  # b47 GEOMETRY: no box (a county outbuilding outline) through a house model
	# Only the placement pass needs the fit and style lookup tables.
	# Streaming and door lookups use the final grids, kits and markers.
	_kit_fit_grid.clear()
	_house_spots.clear()
	stats.porch = porch_stats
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
	loading_tick()
	_duke_lamps(w)  # data only (props + colliders): cached with the span
	loading_tick()
	_kerb_props()  # hydrants, dumpsters, works cones (external CC0 props; signals / stop signs come with _junctions)
	_tdup.clear()
	_parked_obb.clear()
	_jgrid.clear()
	_off_trail_w.clear()
	_park_grid.clear()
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
const BC_VER := "bc3"  # packed spatial grids, collider columns and MultiMesh placement references
const BC_SKIP := ["terrain", "landmarks", "_glbs", "anchors", "bells", "_emissive", "foliage_mats", "_imps", "_cards", "_canopy",
	"_mats", "_surfs", "_bmat", "_water", "_berm_mat", "dt_root", "dt_shown", "tiles", "tile_bodies", "sts", "_mm_src", "_mm_use",
	"_em_mats", "_half", "jets", "_jet_spray", "mists", "windsocks", "market_tents", "lamp_pool", "cobra_pool", "porch_pool", "stadium_lights",
	"_night_level", "_night_emissive_last", "night_emissive_update_count",
	"hero_lights", "trolley_stops", "mice", "_lobby_pool", "_lobby_meshes", "_lobby_mat", "_lobby_t", "_cache_dir", "_cache_man",
	"_cache_new", "_save_q", "_save_job", "cache_stats", "_glb_req", "_glb_ready", "_queue", "_cur", "_built", "stream_focus", "server",
	"async_boot", "_boot_complete", "_lt_us", "_stream_focus_key", "_stream_plan_radius", "_stream_plan_later_size", "stream_plan_metrics",
	"dt_detail_shown", "detail_bubble_center", "detail_bubble_radius", "detail_bubble_active", "_detail_mm_calls", "_detail_mm_live",
	"_detail_mm_prog", "_cache_pf", "_free_data", "_hurry_left", "_walk_q", "_walk_defer", "_walk_split", "_walk_split_rows", "_mm_pf", "_in_pump", "_ring_built", "_pump_spent", "_zombies", "_cm_jobs", "_cm_orphans", "_cm_seq", "_cm_wait", "_cm_sync", "_cm_rot", "_glb_defer",
	"force_quality", "density", "tier", "fx_quality", "_mrd", "_drape_v", "rng", "_fb", "_litter_quad", "_litter_mats",
	"_head_mat", "_win_mat", "_sf_mats", "_sf_business_mats", "_reloading", "_stream_t", "_collide_t", "_lamp_t", "_jet_t", "_wet_t", "_wet_last",
	"_nb_grid", "_prepared_ground", "_snow_last", "load_progress", "slow_steps", "_bc_rec", "_bc_journal", "_bc_path", "bc_stats", "season", "night_on",
	"_seasoned", "_falls_inv", "_bench_segs", "_bench_grid", "_bench_rect", "_kind_re", "pump_budget_ms", "_forest_trunk", "_tdup", "_dt_ready_c",
	"_bc_objs", "_bc_oid", "_bc_fail", "_bc_dec_objs", "_bc_io", "_bc_tasks", "_sig_grid", "_trail_segs", "world_json", "dt_decks", "_dt_fill_q", "_river_x", "_river_tree_grid", "_ways", "_bc_late", "far_field", "srt_layer", "_mv_pos", "_mv_vel", "_glb_warm", "_lod_pairs", "_far_off", "_pre_inst", "b32_off", "_dt_held", "_poly_tris", "_free_tasks", "_glb_scan_at", "_glb_scan_skip", "_glb_scan_due", "_glb_inst_seen",
	"_river_seg", "_falls_mats", "_falls_near", "_falls_plant", "_string_lights", "paperclip", "prepared_boot", "detail_cook_dir", "_static_detail", "_hero_shrunk", "_hero_cull", "main_st_layer", "_surface_memo", "_surface_memo_active", "_plain", "_plain_rects", "_plain_from", "_walk_cell_memo", "_district_cut", "_cols_sid"]
var _bc_path := ""
var _bc_rec := false
var _bc_journal := []   # [method, args, node] node-making calls made during the cached span
var bc_stats := {}

# Signature, read, zstd unpack and bytes_to_var run as one worker chain from
# _bc_start, overlapping terrain creation. _bc_open joins it before the small
# landmark side file is needed; _bc_load only applies the decoded state.
var _bc_io := {}          # the workers' results: path, data, ms
var _bc_tasks := [-1, -1]
func _bc_start(q: String):
	for t in _bc_tasks:  # a rebuild while the last launch's reader ran
		if t >= 0:
			WorkerThreadPool.wait_for_task_completion(t)
	_bc_io = {}
	_bc_tasks = [-1, -1]
	var args := OS.get_cmdline_user_args()
	if server or OS.has_feature("web") or "--no-build-cache" in args or (DisplayServer.get_name() == "headless" and "--build-cache" not in args):
		return
	var sig := "%s|%s|%s|%s|%.2f" % [BC_VER, CACHE_VER, ProjectSettings.get_setting("application/config/version", ""), q, density]
	# CACHE_DATA includes both builder and terrain scripts, so a grade/code
	# change cannot resurrect a stale trail arch from a prior build snapshot.
	var files: Array = CACHE_DATA + ["res://assets/v2/downtown/downtown_catalog.json", "res://assets/v3/falls_core.glb", "res://data/content/profiles.json", "res://data/railbed.json"]
	_bc_tasks[0] = WorkerThreadPool.add_task(_bc_boot_worker.bind(sig, files, _bc_io), false, "build cache signature and read")

static func _bc_boot_worker(sig: String, files: Array, io: Dictionary):
	_bc_sig_worker(sig,files,io)
	var path: String=io.path
	if not FileAccess.file_exists(path): path="res://data/bootstrap/"+path.get_file()
	if not FileAccess.file_exists(path): return
	_bc_read_worker(path,io)
	# _dt_load shares each placed building with its tile. Variant
	# serialization duplicates the catalog, including every footprint.
	# Restore the sharing on the reader thread before handing it over.
	if not io.get("data") is Dictionary or not io.data.get("state") is Dictionary: return
	var state: Dictionary = io.data.state
	var catalog := {}
	for tile in state.get("dt_tiles", {}).values():
		for building in tile.b:
			catalog[building.slug] = building
	var placed: Array = state.get("dt_list", [])
	for i in placed.size():
		var shared = catalog.get(placed[i].slug)
		if shared == placed[i]: placed[i] = shared
	var polys: Array = state.get("dt_polys", [])
	for e in polys:
		var bi := int(e[2])
		if bi >= 0 and bi < placed.size():
			for ring in placed[bi].footprint:
				if ring == e[0]:
					e[0] = ring
					break

static func _bc_sig_worker(sig: String, files: Array, io: Dictionary):
	var t0 := Time.get_ticks_usec()
	var baked: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/bootstrap/manifest.json")) if FileAccess.file_exists("res://data/bootstrap/manifest.json") else {}
	for f in files:
		sig += "|" + (baked.get("files", {}).get(f, "-") if OS.has_feature("mobile") and baked.get("files", {}).has(f) else (FileAccess.get_md5(f) if FileAccess.file_exists(f) else baked.get("files", {}).get(f, "-")))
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
	var data
	if n == 0 and raw.size() > 4:
		var refs = bytes_to_var(raw.slice(4).decompress(raw.decode_u32(0), FileAccess.COMPRESSION_ZSTD))
		if not refs is Dictionary: return
		data = {"ver": null, "state": {}, "objs": null, "journal": null, "rng": null}
		var ok := [true]
		for group in ["state", "parts"]:
			for key in refs[group]:
				var value = _bc_part(path.get_base_dir(), refs[group][key], ok)
				if not ok[0]: return
				if group == "state": data.state[key] = value
				else: data[key] = value
	else:
		data = bytes_to_var(raw.decompress(n, FileAccess.COMPRESSION_ZSTD)) if raw.size() > 0 else null
	io.data = data
	io.read_ms = [(t1 - t0) / 1000, (Time.get_ticks_usec() - t1) / 1000]

# b36: one baked part. A String names one content-addressed .bsc (u32 size + zstd(var_to_bytes)): the b35 format.
# tools/compact_launch_cache.gd now splits big values into chunks so a rebake only changes the chunks whose data
# changed (patches carry those, not whole 6 MB parts); a Dictionary ref describes how to put them back:
#   {"k": "dkeys", "v": {key: ref}}        a Dictionary, one ref per key (few, big values)
#   {"k": "dchunks", "v": [ref], "t": [..]} a Dictionary split into runs of keys (insertion order kept)
#   {"k": "achunks", "v": [ref], "t": [..]} an Array split into runs of elements; {"k": "one", "v": ref} = one element
#   {"k": "packed", "v": [ref], "t": type}  a Packed*Array split into byte runs
# "t" (typed containers) is the element type, so a typed Array / Dictionary comes back typed.
static func _bc_part(dir: String, ref, ok: Array):
	if ref is String:
		var part := FileAccess.open(dir.path_join(ref), FileAccess.READ)
		if part == null:
			ok[0] = false
			return null
		var part_size := part.get_32()
		return bytes_to_var(part.get_buffer(part.get_length() - 4).decompress(part_size, FileAccess.COMPRESSION_ZSTD))
	if not ref is Dictionary:
		ok[0] = false
		return null
	var v = ref.get("v")
	match str(ref.get("k", "")):
		"dkeys":
			var d := _bc_typed_dict(ref.get("t", []))
			for key in v:
				d[key] = _bc_part(dir, v[key], ok)
			return d
		"dchunks":
			var d := _bc_typed_dict(ref.get("t", []))
			for r in v:
				var c = _bc_part(dir, r, ok)
				if c is Dictionary: d.merge(c)
			return d
		"achunks":
			var t: Array = ref.get("t", [])
			var a: Array = Array([], int(t[0]), StringName(t[1]), null) if t.size() >= 2 and int(t[0]) != TYPE_NIL else []
			for r in v:
				if r is Dictionary and r.get("k", "") == "one":
					a.append(_bc_part(dir, r.v, ok))
				else:
					var c = _bc_part(dir, r, ok)
					if c is Array: a.append_array(c)
			return a
		"packed":
			var b := PackedByteArray()
			for r in v:
				var c = _bc_part(dir, r, ok)
				if c is PackedByteArray: b.append_array(c)
			match int(ref.get("t", TYPE_PACKED_BYTE_ARRAY)):
				TYPE_PACKED_INT32_ARRAY: return b.to_int32_array()
				TYPE_PACKED_INT64_ARRAY: return b.to_int64_array()
				TYPE_PACKED_FLOAT32_ARRAY: return b.to_float32_array()
				TYPE_PACKED_FLOAT64_ARRAY: return b.to_float64_array()
				TYPE_PACKED_VECTOR2_ARRAY: return b.to_vector2_array()
				TYPE_PACKED_VECTOR3_ARRAY: return b.to_vector3_array()
				TYPE_PACKED_COLOR_ARRAY: return b.to_color_array()
				TYPE_PACKED_VECTOR4_ARRAY: return b.to_vector4_array()
			return b
	ok[0] = false
	return null

static func _bc_typed_dict(t: Array) -> Dictionary:
	if t.size() >= 4 and (int(t[0]) != TYPE_NIL or int(t[2]) != TYPE_NIL):
		return Dictionary({}, int(t[0]), StringName(t[1]), null, int(t[2]), StringName(t[3]), null)
	return {}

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
	# Signature, file read and unpack run together from _bc_start, overlapping
	# raster edits and Terrain3D creation rather than starting IO after terrain.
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
	elif o is SurfaceTool:
		# Preserve batched rail geometry for warm launches.
		var mesh: ArrayMesh = o.commit()
		desc = {"surface": mesh.surface_get_arrays(0) if mesh.get_surface_count() else []}
		if fx_quality in ["Low", "Basic"] and _bridge_rail_meshes.find_key(o) != null:
			# Use the same ArrayMesh round trip as a cache hit, preserving its
			# normals and tangents without restoring every SurfaceTool at boot.
			desc = {"bridge": _bridge_batch(_bc_make(desc), true)}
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

func _bc_make(desc) -> Variant:
	if desc == null:
		return null
	if desc.has("bridge"):
		return desc.bridge
	if desc.has("surface"):
		var st := SurfaceTool.new()
		if desc.surface.is_empty():
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
		else:
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, desc.surface)
			st.create_from(mesh, 0)
		return st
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
	if _bc_path == "": return {}
	if not FileAccess.file_exists(p): p = "res://data/bootstrap/" + p.get_file()
	if not FileAccess.file_exists(p): return {}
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

# Variant serialization copies shared arrays. Store references only to
# identical placement arrays, never to independent arrays of equal values.
# The cache may wrap both _specs and individual specs in __a, so resolve
# these references after the entire state has been decoded.
func _bc_specs() -> Array:
	var sources := []
	for group in ["nature", "props", "kits", "kit"]:
		var table: Dictionary = get(group)
		for key in table:
			sources.append([table[key], {"group": group, "key": key}])
	var out := []
	for spec: Array in _specs:
		var copy := spec.duplicate()
		for source in sources:
			if is_same(spec[8], source[0]):
				copy[8] = source[1]
				break
		if copy[8] is Array:
			sources.append([spec[8], {"spec": out.size()}])
		out.append(copy)
	return out

func _bc_save():
	if _bc_path == "":
		return
	var t0 := Time.get_ticks_msec()
	_bc_objs.clear(); _bc_oid.clear(); _bc_fail = ""
	var state := {}
	for n in _bc_vars():
		state[n] = _bc_enc(_bc_specs() if n == "_specs" else get(n))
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
	if _bc_path == "" or not _bc_io.has("data"):
		return false
	var t0 := Time.get_ticks_msec()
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
	for spec: Array in _specs:
		if spec[8] is Dictionary:
			var ref: Dictionary = spec[8]
			spec[8] = _specs[ref.spec][8] if ref.has("spec") else get(ref.group)[ref.key]
	for i in _cols_shapes.size():
		_cols_sid[_cols_shapes[i].get_instance_id()] = i
	var t2 := Time.get_ticks_msec()
	var slow := []
	stats.ms = ms0  # this launch's stage timings, not the cached launch's
	stats.mem = mem0
	if stats.has("residential"):
		# Placement was skipped. The snapshot's timings belong to its bake.
		stats.residential.houses_ms = 0
		stats.residential.total_ms = 0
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
	# Far GLB replays discard out-of-range visuals. Use any spare replay
	# budget to release them before the next tile load.
	if fx_quality in ["Low", "Basic"] and not _zombies.is_empty():
		var left := budget_ms - (Time.get_ticks_usec() - t0) / 1000.0
		if left > 0.0: _free_step(left)

# Loading screen (docs/CHECKPOINT-mobile.md hand-off): the build blocks the main thread for ~10 s, so its long loops
# call loading_tick() every few thousand items: it lets menus.gd (group "loading_tick", throttled to 30 draws a second)
# draw a frame and advance the fact fade. load_progress is a coarse 0..1 of the build for the loading screen to read,
# set at each stage end (STAGE_DONE: roughly each stage's share of the ~50 s headless build) and inside the loops.
const STAGE_DONE = {"terrain": 0.06, "landmark_rects": 0.09, "json": 0.11, "kgmu": 0.12, "ribbons+polys": 0.2, "b_filter_index": 0.29,
	"b_mills": 0.3, "buildings": 0.63, "commit": 0.63, "kits": 0.64, "scatter": 0.77, "furniture": 0.85, "landmarks": 0.88, "trail_features": 0.89, "stream": 1.0}
var load_progress := 0.0
# b47: a loading tick at most every 30 ms from the build's placement loops (_tree / _ground / _shrub and the City tree
# inventory). Cold (no build cache) the scatter ran 63 s headless / 20 s on the M1 without one: the opening card froze.
var _lt_us := 0
func _lt():
	if _boot_complete:
		return
	var now := Time.get_ticks_usec()
	if now - _lt_us >= 30000:
		_lt_us = now
		loading_tick()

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
		if not PerfTelemetry.deckcpu_off:
			# b40 DECKCPU: a tile never moves. With physics interpolation on (the 30 Hz tiers: Low, Basic, the Deck) every
			# node entering the tree joined the interpolation bookkeeping: ~1.5-8 ms per MultiMesh cell on the Deck
			# (bench pm_add), most of Ultra's streaming cost. Its children inherit OFF.
			t.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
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
	var id := shape.get_instance_id()
	if not _cols_sid.has(id):
		_cols_sid[id] = _cols_shapes.size()
		_cols_shapes.append(shape)
	if not _cols.has(k):
		_cols[k] = {"shapes": PackedInt32Array(), "columns": PackedVector3Array()}
		_defer(k, _cols_emit.bind(k))
	var c: Dictionary = _cols[k]
	c.shapes.append(_cols_sid[id])
	c.columns.append_array([xf.basis.x, xf.basis.y, xf.basis.z, xf.origin])

static func _col_transform(columns: PackedVector3Array, i: int) -> Transform3D:
	var o := 4 * i
	return Transform3D(Basis(columns[o], columns[o + 1], columns[o + 2]), columns[o + 3])

func _cols_emit(k: Vector2i, from := 0) -> Array:
	var t_start := Time.get_ticks_usec()
	var c: Dictionary = _cols[k]
	for i in range(from, c.shapes.size()):
		var cs := CollisionShape3D.new()
		cs.shape = _cols_shapes[c.shapes[i]]
		var xf := _col_transform(c.columns, i)
		cs.transform = xf
		_body(xf.origin).add_child(cs)
		if i + 1 < c.shapes.size() and Time.get_ticks_usec() - t_start > ITEM_US:
			return [_cols_emit.bind(k, i + 1)]
	return []

func _defer(k: Vector2i, f: Callable):
	_later.get_or_add(k, []).append(f)

# --- streaming --------------------------------------------------------------------------

# Build the tiles within tier.stream of any focus point, nearest first, and free the built ones beyond stream + hyst.
# The first ring at launch is built under the loading screen. During play, newly reached tiles join the budgeted
# queue too, so crossing a tile boundary cannot synchronously build several city blocks in one frame.
# _pump() works through a few items at a time within STREAM_BUDGET_MS per frame (a tile's items: its deferred emitters,
# every MultiMesh cell one item, then the commit). budget_ms < 0: everything in range at once (checks, servers).
const STREAM_BUDGET_MS := 2.0
const TOUR_RING_M := 160.0
const TOUR_BUDGET_MS := 10.0  # steady pump allowance while pre-streaming tour shots without a warm tile cache
const STREAM_REPLAN_M := 128.0  # half tile: retain queue ordering between small camera movements
var _stream_focus_key: Array[Vector2i] = []
var _stream_plan_radius := -1.0
var _stream_plan_later_size := -1
var stream_plan_metrics := {"calls": 0, "replans": 0, "skips": 0, "candidate_checks": 0}
var pump_budget_ms := STREAM_BUDGET_MS  # main raises it while a loading screen is up (Continue / New game)
var _queue := []       # [distance, tile] waiting, nearest first
const QUIET := preload("res://world/quiet.gd")
const HURRY_MS := 4.0  # tile work can use the existing urgent frame allowance; all producers still share this cap
var _hurry_left := 0   # queued tiles within STREAM_NEAR of a focus point (the queue is nearest first)
var _pump_spent := false  # the last _pump used its whole budget (_stream_glbs then leaves its instantiate to a calmer frame)
var _ring_built := false  # the launch's synchronous first ring was built (a later teleport queues instead)
var _cur := {}         # the tile being built across frames: {k, items: Array[Callable], i}
# b40 ROBUST (Bennett: "riding the SRT the trees and the trail vanish": a fast rider outran the nearest-first queue, which
# spent the pump on tiles beside and behind as much as ahead). While the rider moves faster than AHEAD_MIN_V, the queue is
# ordered by distance scaled by direction (ahead x (1 - AHEAD_BIAS), behind x (1 + AHEAD_BIAS)) and replanned when the
# heading turns a sector; tiles the rider reaches within AHEAD_LEAD_S s count as urgent (the HURRY_MS budget, as a teleport).
# The trail itself never vanishes: world/srt_layer.gd. A / B: -- --b40-stream-off.
const AHEAD_MIN_V := 6.0
const AHEAD_BIAS := 0.5
const AHEAD_LEAD_S := 8.0
const TRAIL_BIAS := 0.7
static var b40_stream_off: bool = "--b40-stream-off" in OS.get_cmdline_user_args()
static var pump_prof: bool = "--pump-prof" in OS.get_cmdline_user_args()  # b40 DECKCPU: per-item pump timing (bench only)
var _mv_pos := Vector2.INF  # the rider's xz and velocity at the last plan (INF: no rider)
var _mv_vel := Vector2.ZERO
var srt_layer: Node3D = null
var main_st_layer: Node3D = null
func _stream_motion():
	_mv_pos = Vector2.INF
	_mv_vel = Vector2.ZERO
	if b40_stream_off or not is_inside_tree():
		return
	var f := get_tree().get_nodes_in_group("collide_focus")
	if not f.is_empty() and f[0] is CharacterBody3D:
		var rider: CharacterBody3D = f[0]
		_mv_pos = Vector2(rider.global_position.x, rider.global_position.z)
		_mv_vel = Vector2(rider.velocity.x, rider.velocity.z)

func prewarm_tour(pts: Array):
	stream_extra = pts
	_stream_t = 0.0
	_stream_focus_key.clear()
	_glb_scan_due = true

func _tour_uncached() -> bool:
	for pt in stream_extra:
		if not pt is Vector2: continue
		var ep: Vector2 = pt
		var lo := _tkey(ep - Vector2.ONE * TOUR_RING_M)
		var hi := _tkey(ep + Vector2.ONE * TOUR_RING_M)
		for tx in range(lo.x, hi.x + 1):
			for tz in range(lo.y, hi.y + 1):
				var k := Vector2i(tx, tz)
				if (not _built.has(k) or (not _cur.is_empty() and _cur.k == k)) and _later.has(k) and not _cache_man.has(k) and _tile_dist(k, [ep]) < TOUR_RING_M:
					return true
	return false

func _tour_boost() -> bool:
	if stream_extra.is_empty():
		return false
	if OS.has_feature("web") or _cache_dir == "":
		return true
	return _tour_uncached()

# The queue order of tile k at distance d from the focus points: d, scaled by the rider's heading when fast.
func _stream_score(k: Vector2i, d: float) -> float:
	if not stream_extra.is_empty():
		for i in stream_extra.size():
			var pt = stream_extra[i]
			if pt is Vector2:
				var ep: Vector2 = pt
				var de := _tile_dist(k, [ep])
				if de < TOUR_RING_M:
					return float(i) * TOUR_RING_M + de
		if d > TOUR_RING_M:
			return 10000.0 + d
		return 5000.0 + d
	if _mv_pos == Vector2.INF or _mv_vel.length_squared() < AHEAD_MIN_V * AHEAD_MIN_V:
		return d
	var to := (Vector2(k) + Vector2(0.5, 0.5)) * TILE - _mv_pos
	if to.length_squared() < 1.0:
		return d
	var f := 1.0 - AHEAD_BIAS * to.normalized().dot(_mv_vel.normalized())
	if srt_layer and srt_layer._segs.has(k):
		f *= TRAIL_BIAS  # a trail tile: where a rider on the trail goes next, round its bends too
	return d * f

# Must tile k (distance d) be there soon: round the rider (STREAM_NEAR), or ahead within AHEAD_LEAD_S s at this speed.
func _stream_urgent(k: Vector2i, d: float) -> bool:
	if d <= STREAM_NEAR:
		return true
	if _mv_pos == Vector2.INF:
		return false
	var v := _mv_vel.length()
	if v < AHEAD_MIN_V:
		return false
	var to := (Vector2(k) + Vector2(0.5, 0.5)) * TILE - _mv_pos
	return d <= STREAM_NEAR + v * AHEAD_LEAD_S and to.normalized().dot(_mv_vel / v) > 0.4

func stream(focus: Array, budget_ms := STREAM_BUDGET_MS):
	stream_plan_metrics.calls += 1
	var r: float = tier.stream
	if srt_layer == null and not server and not preload("res://world/srt_layer.gd").disabled() and not _passes.is_empty():
		srt_layer = preload("res://world/srt_layer.gd").new(self)
		srt_layer.setup(RANGE.roads, Y.trail)
		if not PerfTelemetry.deckcpu_off: srt_layer.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # b40 DECKCPU: static (see _tile)
		add_child(srt_layer)
		if budget_ms < 0.0:
			srt_layer.build_all()
	if main_st_layer == null and not server and not _passes.is_empty():
		main_st_layer = preload("res://world/srt_layer.gd").new(self, "main_st")
		main_st_layer.setup(RANGE.roads, Y.roads)
		main_st_layer.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(main_st_layer)
		if budget_ms < 0.0: main_st_layer.build_all()
	_stream_motion()
	var focus_key: Array[Vector2i] = []
	for p: Vector2 in focus:
		focus_key.append(Vector2i(floori(p.x / STREAM_REPLAN_M), floori(p.y / STREAM_REPLAN_M)))
	if _mv_vel.length_squared() >= AHEAD_MIN_V * AHEAD_MIN_V:  # a new heading sector (45 degrees) replans the order
		focus_key.append(Vector2i(1 << 20, posmod(roundi(_mv_vel.angle() / (PI / 4.0)), 8)))
	var replan := budget_ms < 0.0 or focus_key != _stream_focus_key or r != _stream_plan_radius or _later.size() != _stream_plan_later_size
	if replan:
		stream_plan_metrics.replans += 1
		_stream_focus_key = focus_key
		_stream_plan_radius = r
		_stream_plan_later_size = _later.size()
		PerfTelemetry.span_begin(&"plan_replan")
		for k: Vector2i in _built.keys():
			if _tile_dist(k, focus) > r + tier.hyst:
				_free_tile(k, budget_ms < 0.0)
		var want := []
		var seen := {}
		for p: Vector2 in focus:  # candidates of every focus point first: one sort, one queue
			var lo := _tkey(p - Vector2.ONE * r)
			var hi := _tkey(p + Vector2.ONE * r)
			for tx in range(lo.x, hi.x + 1):
				for tz in range(lo.y, hi.y + 1):
					stream_plan_metrics.candidate_checks += 1
					var k := Vector2i(tx, tz)
					if seen.has(k) or _built.has(k) or not _later.has(k):
						continue
					seen[k] = true
					var d := _tile_dist(k, focus)
					if d < r:
						want.append([_stream_score(k, d), k, d])
		want.sort_custom(func(a, b): return a[0] < b[0])
		_queue.clear()
		_hurry_left = 0
		# Only the loading screen builds a tile inside the replan: the launch's first ring, or a synchronous caller. A
		# teleport in play queues its tiles instead; the nearest ring pumps in over the next frames.
		var first_ring := not async_boot and not _ring_built and _built.is_empty() and _cur.is_empty()
		for e in want:
			if budget_ms < 0.0 or (first_ring and e[2] <= STREAM_NEAR):
				_build_tile(e[1])
				_ring_built = true
			else:
				_queue.append(e[1])
				_hurry_left += int(_stream_urgent(e[1], e[2]))
		PerfTelemetry.span_end(&"plan_replan")
	else:
		stream_plan_metrics.skips += 1
	stats.tiles_built = _built.size()
	stats.tiles_queued = _queue.size() + int(not _cur.is_empty())
	if budget_ms < 0.0:
		_stream_glbs(focus, -1, -1.0, true)
	PerfTelemetry.span_begin(&"plan_dt_stream")
	_dt_stream(focus, budget_ms < 0)
	PerfTelemetry.span_end(&"plan_dt_stream")
	PerfTelemetry.span_begin(&"plan_detail_mm")
	_detail_mm_update(budget_ms < 0)
	PerfTelemetry.span_end(&"plan_detail_mm")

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
	var have := 0.0
	var lo := _tkey(xz - Vector2.ONE * r)
	var hi := _tkey(xz + Vector2.ONE * r)
	for tx in range(lo.x, hi.x + 1):
		for tz in range(lo.y, hi.y + 1):
			var k := Vector2i(tx, tz)
			if _later.has(k) and _tile_dist(k, [xz]) < r:
				want += 1
				if not _cur.is_empty() and _cur.k == k:
					# A dense tile can take many frames. Report progress in
					# both passes, reserving the final fraction for attaching
					# the finished tile. A partial tile is never safe to enter.
					if not glbs:
						var pass_fraction := float(_cur.i) / maxi(1, _cur.items.size())
						have += .45 * (float(_cur.get("commits", false)) + pass_fraction)
				elif _built.has(k):
					have += 1.0
	for e in _glbs:
		var c: Vector3 = e[0].global_position if e[0].is_inside_tree() else e[0].position
		# The gorge replaces a hole in Terrain3D. Its origin can be outside the
		# tiny landing ring even when the landing itself is on that ground.
		# Count it as collision, including during the mandatory (glbs=false)
		# wait; optional scenery's timeout must never uncover the terrain hole.
		var required_ground := false
		if e[0] == landmarks.get("falls_park") and falls != null:
			var local: Vector3 = falls.affine_inverse() * Vector3(xz.x, c.y, xz.y)
			required_ground = FIELD.distance(Vector2(local.x, local.z)) <= r
		if required_ground or (glbs and Vector2(c.x, c.z).distance_to(xz) < minf(e[3], r)):
			want += 1
			have += int(not e[1].is_empty())
	return 1.0 if want == 0 else float(have) / want

# Work through queued tiles for up to budget_ms (called every frame by _process).
func _pump(budget_ms: float):
	var t0 := Time.get_ticks_usec()
	_pump_spent = false
	_cm_rot = 0
	_cm_reap()
	if _hurry_left > 0:
		budget_ms = minf(budget_ms, HURRY_MS * QUIET.QUIET_MOST) if pump_budget_ms <= STREAM_BUDGET_MS * 2 and not _tour_boost() else budget_ms
	while Time.get_ticks_usec() - t0 < budget_ms * 1000.0:
		if _cur.is_empty():
			if _queue.is_empty():
				return
			var k: Vector2i = _queue.pop_front()
			_hurry_left = maxi(_hurry_left - 1, 0)
			if _built.has(k) or not _later.has(k):
				continue
			_built[k] = true
			_cur = {"k": k, "items": _tile_items(k), "i": 0}
			_mm_prefetch(k)
			_cache_prefetch(k)
			for qi in mini(6, _queue.size()):  # the next tiles' glbs and cached meshes load while this one builds
				_mm_prefetch(_queue[qi])
				_cache_prefetch(_queue[qi])
		_in_pump = true
		var more := _step(_cur)
		_in_pump = false
		if not more:
			if not _cur.get("commits", false):  # the tile's meshes: one commit (normals + upload) per item
				_cur.commits = true
				for key in sts.keys():
					if sts[key][4] == _cur.k:
						_cur.items.append(_cm_item.bind(_cm_new(key)))
				continue
			_finish_tile(_cur.k)
			_cur = {}
		elif _cm_wait:  # the item waits on a worker: leave the frame to the others
			_cm_wait = false
			break
	_pump_spent = Time.get_ticks_usec() - t0 >= budget_ms * 1000.0
	stats.tiles_built = _built.size()

# One item of a tile in progress; false when none is left. An item may return more items (a tile's MultiMesh cells,
# its forest cells): they run next.
func _step(c: Dictionary) -> bool:
	var items: Array = c.items
	if c.i >= items.size():
		return false
	var t0 := Time.get_ticks_usec()
	var res = items[c.i].call()
	var elapsed := Time.get_ticks_usec() - t0
	var step_kind: String = items[c.i].get_method()
	if step_kind in ["_polys_emit","_ribbon_emit"]:
		var bound: Array=items[c.i].get_bound_arguments()
		step_kind+="/"+str(_passes[bound[0]][0])+"/"+str(bound[0])
	_slow(step_kind, elapsed)
	var work: Dictionary = stream_plan_metrics.get_or_add("work",{})
	var totals: Array = work.get_or_add(step_kind,[0,0,0])
	totals[0] += elapsed
	totals[1] += 1
	totals[2] = maxi(totals[2],elapsed)
	if pump_prof:  # b40 DECKCPU: per-item-kind pump time in the bench's subsystem_avg ("pi_<method>")
		PerfTelemetry.add(StringName("pi_" + items[c.i].get_method()), elapsed)
	# A single continuation replaces the finished item. Retaining every old
	# callable kept its bound polygon/record arrays alive until the tile ended,
	# and copied the untouched suffix after every one-millisecond batch.
	if res is Array and res.size() == 1:
		items[c.i] = res[0]
		return true
	c.i += 1
	if res is Array and not res.is_empty():
		var rest := items.slice(c.i)
		items.resize(c.i)
		items.append_array(res)
		items.append_array(rest)
	return true

func _build_tile(k: Vector2i):
	_cm_sync = true  # a commit job of this tile (it was half built by the pump) is waited for, not yielded to
	var c: Dictionary = _cur if not _cur.is_empty() and _cur.k == k else {"k": k, "items": _tile_items(k), "i": 0}
	if c == _cur:
		_cur = {}
	_built[k] = true
	while _step(c):
		pass
	_cm_sync = false
	_finish_tile(k, true)

# The slowest streaming steps since the last read (render_stills prints them after each pose): [usec, what].
var slow_steps := []
func _slow(what: String, us: int):
	if us < 3000:
		return
	slow_steps.append([us, what])
	if slow_steps.size() > 40:
		slow_steps.sort_custom(func(a, b): return a[0] > b[0])
		slow_steps.resize(20)

func _finish_tile(k: Vector2i, sync := false):
	if far_field:
		far_field.set_built(k, true)
	var t0 := Time.get_ticks_usec()
	_commit(k)
	# All street jobs and their merge continuations are done. Pending
	# flushes need only the ordered vertices and live boundary slots.
	if walk_tiles.has(k):
		var state: Dictionary = walk_tiles[k]
		if not sync:
			_free_data.append([state.points, state.faces, state.edges])
		state.erase("points")
		state.erase("faces")
		state.erase("edges")
	_cache_queue(k)
	_slow("commit", Time.get_ticks_usec() - t0)
	var t: Node3D = tiles.get(k)
	if t == null or server:
		return
	if not _district_rings.is_empty(): _district_apply_tile(k)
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

# A tile out of range leaves the maps at once (nothing new can find it) and its node is renamed; the
# node's children are freed over the next frames (no hide: it lies past stream + hyst, beyond every visibility range) (_free_step, FREE_STEP_MS a frame), so a big tile never costs a
# frame of teardown. sync: everything now (checks, servers, the loading screen).
const FREE_STEP_MS := 1.5
var _free_data := []  # data of freed tiles and finished work tables, let go on a worker (_free_data_offload)
var _zombies := []  # [tile node, its children (Array[Node]) still to free, next index]
func _free_tile(k: Vector2i, sync := true):
	var _pt := Time.get_ticks_usec()
	_free_tile_body(k, sync)
	PerfTelemetry.add(&"free_tile", Time.get_ticks_usec() - _pt)

func _free_tile_body(k: Vector2i, sync := true):
	_built.erase(k)
	if far_field:
		far_field.set_built(k, false)
	if not sync and walk_tiles.has(k):  # a half-built tile can still own large lookup tables
		_free_data.append(walk_tiles[k])
	walk_tiles.erase(k)
	if not hitch2_off: _cache_new.erase(k)  # b40 HITCH2: a half-built tile's committed meshes (its rebuild appended a second copy)
	_detail_mm_calls.erase(k)
	_detail_mm_live.erase(k)
	if _detail_mm_prog.has(k):
		_detail_mm_prog.erase(k)
		_cm_drop_detail(k)
	if not _cur.is_empty() and _cur.k == k:  # half built: drop the rest and its open SurfaceTools
		_cur = {}
		for key in sts.keys():
			if sts[key][4] == k:
				_release_walk_weld(sts[key][0], sync)
				sts.erase(key)
		_cm_drop(k)
	var b: StaticBody3D = tile_bodies.get(k)
	tile_bodies.erase(k)
	if b and b.get_parent() == null:  # out of the tree (no rider near): thousands of CollisionShape3D children to free
		if sync:
			b.free()
		else:
			_zombies.append([b, b.get_children(), 0])
	if not tiles.has(k):
		return
	var t: Node3D = tiles[k]
	tiles.erase(k)
	if sync:
		_free_children(t, t.get_children(), 0, -1)
		t.free()
		return
	t.name = "freed_%d_%d_%d" % [k.x, k.y, t.get_instance_id() % 100000]  # the tile may build again before this is gone
	_zombies.append([t, t.get_children(), 0])

# Free children[i..] of a tile: their kit / prop meshes, materials and maps no MultiMesh uses any more are dropped.
# Returns the next index (children.size() when done); until_us >= 0: stop when Time.get_ticks_usec() passes it.
func _free_children(t: Node3D, children: Array, i: int, until_us: int) -> int:
	while i < children.size():
		var g: Node = children[i]
		i += 1
		if not is_instance_valid(g):
			continue
		if until_us >= 0 and g is CollisionObject3D and g.get_child_count() > 1 and not PerfTelemetry.b39_off:
			# b39: a body's shapes go one a step before the body (a tile's walk collider in one free: 32 ms on the M1)
			children.append_array(g.get_children())
			children.append(g)
			continue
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
		var _tf := Time.get_ticks_usec()
		var _gn := "free " + String(g.name)
		g.free()
		_slow(_gn, Time.get_ticks_usec() - _tf)
		if until_us >= 0 and Time.get_ticks_usec() >= until_us:
			break
	return i

func _free_step(budget_ms := FREE_STEP_MS):
	if _zombies.is_empty() and _free_data.is_empty():
		return
	var _pt := Time.get_ticks_usec()
	var until := _pt + int(budget_ms * 1000.0)
	if not PerfTelemetry.b39_off:
		_free_data_offload()
	while not _free_data.is_empty() and Time.get_ticks_usec() < until:
		_free_data.pop_back()
	while not _zombies.is_empty() and Time.get_ticks_usec() < until:
		var z: Array = _zombies[0]
		z[2] = _free_children(z[0], z[1], z[2], until)
		if z[2] >= z[1].size():
			z[0].free()
			_zombies.pop_front()
	jets = jets.filter(func(j): return is_instance_valid(j))
	mists = mists.filter(func(j): return is_instance_valid(j))
	windsocks = windsocks.filter(func(j): return is_instance_valid(j))
	PerfTelemetry.add(&"free_tile", Time.get_ticks_usec() - _pt)

# b39: a freed tile's walk tables (tens of thousands of keys and small arrays) took 20-40 ms of the main thread to
# release in one pop (the "free_tile" hitches with no slow step). The last reference now goes to a worker that clears
# them; nothing else holds them (walk_tiles has let go; a queued _walk_q flush only compares the state by identity).
var _free_tasks: Array[int] = []
func _free_data_offload():
	while not _free_tasks.is_empty() and WorkerThreadPool.is_task_completed(_free_tasks[0]):
		WorkerThreadPool.wait_for_task_completion(_free_tasks.pop_front())
	while not _free_data.is_empty():
		var d = _free_data.pop_back()  # a Dictionary or an Array
		_free_tasks.append(WorkerThreadPool.add_task(func(): d.clear(), false, "free walk tables"))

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
	var focus := [Vector2(p.x, p.z)]
	# A newly spawned rider may have physics paused while its local collision loads.
	# Its top-level camera has not followed yet, so retain the rider as a focus too.
	if stream_extra.is_empty():
		for body in f:
			if body is Node3D and (body.is_multiplayer_authority() or server):
				var at := Vector2(body.global_position.x, body.global_position.z)
				if at.distance_to(focus[0]) > 1.0: focus.append(at)
		# A fast bike, jetpack or plane should request the next tiles before its camera reaches them.
		# Keep the current point too, so turning around never drops the ground under the rider.
		if not f.is_empty() and f[0] is CharacterBody3D:
			var rider: CharacterBody3D = f[0]
			var velocity_2d := Vector2(rider.velocity.x, rider.velocity.z)
			if velocity_2d.length_squared() > 144.0:
				focus.append(Vector2(rider.global_position.x, rider.global_position.z) + velocity_2d.limit_length(80.0) * 2.0)
			elif cam and str(rider.get("mode")) in ["jetpack", "plane"]:
				var gaze := Vector2(-cam.global_basis.z.x, -cam.global_basis.z.z).normalized()
				focus.append(Vector2(p.x, p.z) + gaze * 120.0)
	for e in stream_extra:
		if e is Vector2: focus.append(e)  # after the camera and rider: they keep first call on tiles
	return focus

# Every road.gdshader kind of a tile (roads_<class>, Main St, its walks, sidewalks, junction patches, crosswalks, curb
# extensions) shares one "streets" mesh and draw call per tile (perf budget): the kind's look travels in the vertex
# colour (r mode, g centre line, b lanes + 4 x edge lines, a the kind's index in STREET_KINDS; 8-bit exact).
const STREET_KINDS = ["roads_motorway", "roads_trunk", "roads_primary", "roads_secondary", "roads_tertiary", "roads_residential",
	"roads_unclassified", "roads_living_street", "roads_pedestrian", "roads_cycleway", "main_st", "main_walk", "sidewalk",
	"junction", "crosswalk", "crosswalk_brick", "bulbout", "plaza", "court_brick", "parking", "lot_curb"]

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
	var by_tile := {}
	for key in sts.keys():
		var e: Array = sts[key]
		if only != null and e[4] != only:
			continue
		by_tile.get_or_add(e[4], []).append(key)
	for tile in by_tile:
		var prepared := {}
		for key in by_tile[tile]:
			var e: Array = sts[key]
			if not String(e[3]).begins_with("streets"):
				continue
			var st: SurfaceTool = e[0]
			st.generate_normals()
			prepared[key] = st.commit()
		var partner_cells := _walk_foreign_partner_cells(prepared)
		for key in by_tile[tile]:
			_commit_entry(key, sts[key], prepared.get(key), partner_cells)

func _commit_entry(key: String, e: Array, prepared: Mesh = null, partner_cells: Dictionary = {}):
	sts.erase(key)
	var st: SurfaceTool = e[0]
	_release_walk_weld(st, _cm_sync)
	var mesh: Mesh = prepared
	if mesh == null:
		st.generate_normals()
		if OS.has_feature("web") or String(e[3]).begins_with("streets"):
			mesh = st.commit()
		else:
			mesh = _cm_mesh(st.commit_to_arrays())
			if mesh.has_meta(SRS_ARRAYS): mesh.remove_meta(SRS_ARRAYS)
	_commit_finish(key, e, mesh, partner_cells)

# Welding ends when a SurfaceTool stops accepting vertices. A cancelled
# tile can lose its open tools or its queued jobs without a commit.
func _release_walk_weld(st: SurfaceTool, sync: bool):
	var id := st.get_instance_id()
	if not _walk_weld.has(id): return
	if not sync: _free_data.append(_walk_weld[id])
	_walk_weld.erase(id)

func _commit_finish(key: String, e: Array, mesh: Mesh, partner_cells: Dictionary, conformed := false, walk_scan = 0):
	if mesh.get_surface_count() == 0:
		return  # nothing drawn in this piece (a split street cell whose pieces were all cut)
	var _pt := Time.get_ticks_usec()
	if String(e[3]).begins_with("streets") and not conformed:
		mesh = _walk_conform_mesh(mesh, key, partner_cells, e[0])
	var _pn := Time.get_ticks_usec()
	PerfTelemetry.add(&"cm_conform", _pn - _pt)
	var scan = _mesh_node(e[3], e[4], mesh, e[1], e[2], walk_scan)
	PerfTelemetry.add(&"cm_node", Time.get_ticks_usec() - _pn)
	var arrays = mesh.get_meta(SRS_ARRAYS) if mesh.has_meta(SRS_ARRAYS) else null
	if arrays != null:
		mesh.remove_meta(SRS_ARRAYS)
		if _district_wants(e[3], e[4]): mesh.set_meta(DISTRICT_ARRAYS, arrays)
	var wt = mesh.get_meta(WALK_TRIS) if mesh.has_meta(WALK_TRIS) else null  # made on the worker (_cm_conform_work)
	if wt != null: mesh.remove_meta(WALK_TRIS)
	if _cache_dir != "" and not _cache_man.has(e[4]):  # the tile cache: saved by a worker after the tile (_cache_step)
		if arrays == null:  # a synchronous commit (loading screen, _build_tile): read back here
			arrays = mesh.surface_get_arrays(0)
		if not scan is Array: wt = null
		elif wt == null: wt = _scan_tris(scan)  # saved with the mesh (see _cache_mesh)
		if arrays is Array and arrays.size() == Mesh.ARRAY_MAX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array and not arrays[Mesh.ARRAY_VERTEX].is_empty():
			_cache_new.get_or_add(e[4], []).append([e[3], arrays, e[1], e[2], wt, mesh.get_meta(RAISED_ROADS.RAISED) if mesh.has_meta(RAISED_ROADS.RAISED) else null])
		else:  # no data to save (the dummy renderer's read-back): the tile is not cached (a partial set would drop meshes)
			_cache_new.get_or_add(e[4], []).append(null)

# The pump's tile commits run on WorkerThreadPool (the normals + surface arrays of one merged kind, and for a street
# piece the raised-walk conform: 100-400 ms of GDScript for a big tile). A job takes the key's SurfaceTool out of sts
# (nothing on the main thread touches it again; a later _st() for the key opens a fresh one). Task A (worker):
# generate_normals + commit_to_arrays, and for streets the xz list the conform needs heights for. Main: those heights
# (surface_y reads the terrain, so it stays here). Task B (worker): _walk_conform_arrays on the arrays and heights. Main:
# the ArrayMesh surface and the node (_commit_finish). A conform that asks for a height it was not given (the rare
# centre fans) is redone on the main thread, so the meshes are the ones the synchronous path makes.
const CM_MAX := 4  # tasks in flight
var _cm_jobs := {}     # job id -> {key, e, k, task, out, stage, streets}
var _cm_orphans := []  # started jobs of a tile that was freed meanwhile: reaped (_cm_reap) when their task is done
var _cm_seq := 0
var _cm_wait := false  # set by an item that is waiting for its worker
var _cm_sync := false  # _build_tile: block on the task instead of yielding

# with_mesh: the ArrayMesh is made on the worker too (packing a big tile's vertices held a frame up for 10 ms and more).
# solid: and the faces of its collider (buildings).
func _cm_work(st: SurfaceTool, out: Array, streets: bool, with_mesh := false, solid := false):
	st.generate_normals()
	var arrays := st.commit_to_arrays()
	out.append(arrays)
	var need := _walk_conform_need(arrays) if streets and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array else PackedVector2Array()
	out.append(need)
	if with_mesh and need.is_empty():
		var mesh := _cm_mesh(arrays)
		if solid and mesh.get_surface_count() > 0: mesh.set_meta(SOLID_FACES, solid_faces(arrays))
		out.append(mesh)

func _cm_conform_work(arrays: Array, key: String, hc: Dictionary, out: Array, raised := false, profile: Array = [], with_mesh := false):
	var started := Time.get_ticks_usec()
	profile.append(["started",started])
	var res = _walk_conform_arrays(arrays, key, {}, hc)
	profile.append(["conform_us",Time.get_ticks_usec()-started])
	out.append(res)
	if hc[&"miss"].is_empty():  # scan only the mesh the node will show
		var at := Time.get_ticks_usec()
		out.append(_walk_collect_scan(arrays if res == null else res))
		profile.append(["scan_us",Time.get_ticks_usec()-at])
		if raised:  # b40 HITCH2: the raised carriageway's faces too (raised_roads.install only builds the shape)
			at = Time.get_ticks_usec()
			out.append(RAISED_ROADS.collect(arrays if res == null else res, self))
			profile.append(["raised_us",Time.get_ticks_usec()-at])
		if with_mesh:
			hc[&"mesh"] = _cm_mesh(arrays if res == null else res)
			if out[1] is Array: hc.mesh.set_meta(WALK_TRIS, _scan_tris(out[1]))
	profile.append(["done",Time.get_ticks_usec()])

# b40 STREAMFIX: tasks still running. A finished task whose item has not come round yet no longer holds a slot: it
# did, so a tile's commit ran ~1 job at a time behind one slow street conform (4-6 s a tile, the place round a stopped
# rider took 20 s+ to come back), the other jobs waiting unstarted until their item was reached.
func _cm_inflight() -> int:
	var n := 0
	for j: Dictionary in _cm_jobs.values():
		n += int(j.task >= 0 and not WorkerThreadPool.is_task_completed(j.task))
	for j: Dictionary in _cm_orphans:
		n += int(not WorkerThreadPool.is_task_completed(j.task))
	return n

# Start the commit jobs not yet started (tile order), up to CM_MAX running: called while an item waits on a worker.
func _cm_fill():
	if OS.has_feature("web") or _cm_sync:
		return
	var n := _cm_inflight()
	# Finish prepared street jobs before producing more normals, so fast
	# stage-zero completions cannot starve the tile's expensive final stage.
	for stage in [1,0]:
		for j: Dictionary in _cm_jobs.values():
			if n >= CM_MAX: return
			if not j.has("e") or j.task >= 0: continue
			if stage == 1 and j.has("conform_arrays"):
				_cm_conform_dispatch(j)
				n += 1
			elif stage == 0 and j.stage == 0 and j.out.is_empty():
				_cm_start(j)
				n += 1

func _cm_start(j: Dictionary):
	j.task = WorkerThreadPool.add_task(_cm_work.bind(j.e[0], j.out, j.streets, _resource_threads(), _is_solid(j.e[3])), false, "tile mesh")

func _cm_new(key: String) -> int:
	var e: Array = sts[key]
	sts.erase(key)
	_release_walk_weld(e[0], false)
	_cm_seq += 1
	var j := {"key": key, "e": e, "k": e[4], "task": -1, "out": [], "stage": 0, "streets": String(e[3]).begins_with("streets")}
	_cm_jobs[_cm_seq] = j
	if not OS.has_feature("web") and _cm_inflight() < CM_MAX:
		_cm_start(j)
	return _cm_seq

func _cm_conform_start(j: Dictionary, arrays: Array):
	j.hc[&"miss"] = []
	j.out2 = []
	j.conform_arrays = arrays
	j.task = -1
	# Several completed normal jobs can enter this stage together. Apply the
	# same worker cap to conformation rather than launching all of them.
	if not _cm_sync and _cm_inflight() >= CM_MAX: return
	_cm_conform_dispatch(j)

func _cm_conform_dispatch(j: Dictionary):
	var arrays: Array = j.conform_arrays
	j.erase("conform_arrays")
	j.profile = [["dispatched",Time.get_ticks_usec()]]
	var raised := RAISED_ROADS.DISTRICT.grow(TILE * 0.25).intersects(Rect2(Vector2(j.k) * TILE, Vector2.ONE * TILE)) and not hitch2_off
	j.task = WorkerThreadPool.add_task(_cm_conform_work.bind(arrays, j.key, j.hc, j.out2, raised, j.profile, _resource_threads()), false, "tile street conform")

func _cm_mesh(arrays: Array, final_surface := true) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if not arrays.is_empty() and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array and not arrays[Mesh.ARRAY_VERTEX].is_empty():
		# Index the final corners, after normal generation and street conformation.
		# SurfaceTool matches all vertex attributes and preserves triangle order.
		if final_surface and not OS.has_feature("web") and arrays[Mesh.ARRAY_INDEX] == null:
			var tool := SurfaceTool.new()
			tool.create_from_arrays(arrays)
			tool.index()
			arrays = tool.commit_to_arrays()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.set_meta(SRS_ARRAYS, arrays)  # b40: for the tile cache (taken off in _commit_finish)
	return mesh

# b40 STREAMFIX: a commit item whose worker is not done goes to the back of the tile's items while there are others
# (the other commit jobs, finished meanwhile, are taken now); only a full round of waiting items ends the frame. Before,
# the first waiting job ended the pump's frame each time, so a tile's 15-25 commit jobs took 4-6 s of mostly idle
# frames.
var _cm_rot := 0  # waiting items sent to the back since the last progress
func _cm_yield(id: int):
	if _in_pump and not _cm_sync and not _cur.is_empty():
		var left: int = _cur.items.size() - _cur.i - 1  # the items after this one
		if _cm_rot < left:
			_cm_rot += 1
			_cur.items.append(_cm_item.bind(id))
			return null
	_cm_rot = 0
	_cm_wait = not _cm_sync
	return [_cm_item.bind(id)]

func _cm_item(id: int):
	var j: Dictionary = _cm_jobs.get(id, {})
	if j.is_empty():
		return null
	if OS.has_feature("web"):
		# Keep Web mesh activation in the budgeted main-thread item.
		_cm_jobs.erase(id)
		_commit_entry(j.key, j.e)
		return null
	if j.task < 0:
		if _cm_inflight() >= CM_MAX and not _cm_sync:
			return _cm_yield(id)
		if j.has("conform_arrays"): _cm_conform_dispatch(j)
		else: _cm_start(j)
	if not _cm_sync and not WorkerThreadPool.is_task_completed(j.task):
		_cm_fill()
		return _cm_yield(id)
	_cm_rot = 0
	WorkerThreadPool.wait_for_task_completion(j.task)
	j.task = -1
	var arrays: Array = j.out[0]
	if j.stage == 0:
		var need: PackedVector2Array = j.out[1]
		if j.streets and not need.is_empty():  # the conform on a worker, given the heights it needs
			j.stage = 1
			j.hc = {}
			j.reruns = 0
			return _cm_heights_begin(id, arrays, need)
		_cm_jobs.erase(id)
		_commit_finish(j.key, j.e, j.out[2] if j.out.size() > 2 else _cm_mesh(arrays), {})
		return null
	if not j.hc[&"miss"].is_empty():  # heights the conform asked for and was not given (centre fans): look them up, run again
		if j.reruns < 3:
			j.reruns += 1
			return _cm_heights_begin(id, arrays, j.hc[&"miss"].duplicate())
	_cm_jobs.erase(id)
	if not j.hc[&"miss"].is_empty():  # still asking: the conform here, as the synchronous path does
		_commit_finish(j.key, j.e, _cm_mesh(arrays, false), {})
	else:
		var res = j.out2[0]
		var cm: ArrayMesh = j.hc[&"mesh"] if j.hc.has(&"mesh") else _cm_mesh(arrays if res == null else res)
		if j.out2.size() > 2 and cm.get_surface_count() > 0:
			cm.set_meta(RAISED_ROADS.RAISED, j.out2[2])  # b40 HITCH2: made on the worker
		# b40 HITCH2: a street built from data merges its raised-walk rows over pump items too (_walk_merge; 15-21 ms
		# "cm_node" frames on the Deck), as a cached one does since DECKCPU
		_walk_split = _in_pump and not _cm_sync and not hitch2_off
		_commit_finish(j.key, j.e, cm, {}, true, j.out2[1])
		_walk_split = false
		if not _walk_split_rows.is_empty():
			var rows: Array = _walk_split_rows
			_walk_split_rows = []
			return [_walk_merge.bind(j.k, walk_tiles.get(j.k), rows, 0, false)]
	return null

# Height queries touch the scene-owned terrain and stay on the main thread.
# A complete street request was a 36 ms item on Deck; retain every requested
# point but hand the pump a continuation after each short batch.
func _cm_heights_begin(id: int, arrays: Array, need):
	var j: Dictionary = _cm_jobs.get(id, {})
	if j.is_empty(): return null
	j.height_arrays = arrays
	j.height_need = need
	j.height_at = 0
	return [_cm_heights_item.bind(id)]

func _cm_heights_item(id: int):
	var j: Dictionary = _cm_jobs.get(id, {})
	if j.is_empty(): return null  # a freed tile cancels its queued continuation
	var t0 := Time.get_ticks_usec()
	while j.height_at < j.height_need.size():
		var xz: Vector2 = j.height_need[j.height_at]
		j.hc[xz] = surface_y(xz)
		j.height_at += 1
		if not _cm_sync and Time.get_ticks_usec() - t0 >= ITEM_US:
			break
	PerfTelemetry.add(&"cm_heights", Time.get_ticks_usec() - t0)
	if j.height_at < j.height_need.size():
		return [_cm_heights_item.bind(id)]
	var arrays: Array = j.height_arrays
	j.erase("height_arrays")
	j.erase("height_need")
	j.erase("height_at")
	_cm_conform_start(j, arrays)
	return _cm_yield(id)

func _cm_drop(k: Vector2i):  # tile k was freed half built: its jobs are not wanted
	for id in _cm_jobs.keys():
		var j: Dictionary = _cm_jobs[id]
		if j.k != k:
			continue
		_cm_jobs.erase(id)
		if j.task >= 0:
			_cm_orphans.append(j)

func _cm_drop_detail(k: Vector2i):  # the fine visuals of tile k stopped half built: their buffer jobs are not wanted
	for id in _cm_jobs.keys():
		var j: Dictionary = _cm_jobs[id]
		if j.get("detail", false) and j.k == k:
			_cm_jobs.erase(id)
			if j.task >= 0:
				_cm_orphans.append(j)

func _cm_reap():
	for i in range(_cm_orphans.size() - 1, -1, -1):
		var t: int = _cm_orphans[i].task
		if WorkerThreadPool.is_task_completed(t):
			WorkerThreadPool.wait_for_task_completion(t)
			_cm_orphans.remove_at(i)

const SPLIT_M := 64.0

# A street ribbon is assigned to a split group by its source point, so its
# triangles can reach into a neighbouring 64 m group. Record only raised-walk
# triangle edges here; each group's final mesh can then see collinear partner
# vertices in another group of the same tile before render/collider derivation.
func _walk_foreign_partner_cells(meshes: Dictionary) -> Dictionary:
	var cells := {}
	for key in meshes:
		var mesh: Mesh = meshes[key]
		if mesh.get_surface_count() == 0:
			continue
		var arrays: Array = mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		if colors.size() != vertices.size():
			continue
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
		var count := indices.size() if not indices.is_empty() else vertices.size()
		var edge_faces := {}
		var points := {}
		var walk := [STREET_KINDS.find("sidewalk"),STREET_KINDS.find("main_walk"),STREET_KINDS.find("bulbout")]
		for i in range(0, count-2, 3):
			var ia: int = indices[i] if not indices.is_empty() else i
			var kind_i := roundi(colors[ia].a*255.0)
			if kind_i not in walk: continue
			var ids := Vector3i()
			for j in 3:
				var vi: int = indices[i+j] if not indices.is_empty() else i+j
				ids[j] = points.get_or_add(_walk_point_mm(vertices[vi]),points.size())
			for j in 3:
				var edge := _walk_edge_id(ids[j],ids[(j+1)%3])
				edge_faces[edge] = -1 if edge_faces.has(edge) else i+j
		for edge in edge_faces:
			var corner: int = edge_faces[edge]
			if corner < 0: continue
			var next := corner-2 if corner%3 == 2 else corner+1
			var first := corner-corner%3
			var a := vertices[indices[corner] if not indices.is_empty() else corner]
			var b := vertices[indices[next] if not indices.is_empty() else next]
			var kind_i := roundi(colors[indices[first] if not indices.is_empty() else first].a*255.0)
			for offset in 2:
				var p := Vector2(a.x,a.z) if offset == 0 else Vector2(b.x,b.z)
				var q := Vector2(b.x,b.z) if offset == 0 else Vector2(a.x,a.z)
				var cell := Vector2i(floori(p.x*0.5),floori(p.y*0.5))
				cells.get_or_add(cell, []).append([key,kind_i,p,q])
	return cells

# Road clipping, adaptive ribbon subdivision and selective terrain-grid clipping
# can each introduce a vertex partway along a neighbouring raised-walk edge.
# Complete those edges in the *render* mesh before the same mesh is collected
# into the named walk collider and its exposed kerb sides. A 3D check keeps
# nearby street levels from being joined across an intentional step.
func _walk_conform_mesh(mesh: Mesh, group_key: String = "", foreign_cells: Dictionary = {}, source: SurfaceTool = null) -> Mesh:
	var res = _walk_conform_arrays(mesh.surface_get_arrays(0), group_key, foreign_cells, null)
	if res == null:
		# Keep the original normals and colours instead of repacking mesh readback.
		if source and not OS.has_feature("web") and not mesh.has_meta(SRS_ARRAYS):
			source.index()
			return source.commit()
		return mesh
	return _cm_mesh(res)

# The surface heights a conform of these arrays asks for (the raised-walk vertices' xz), for _cm_item to look up on the
# main thread before the conform runs on a worker (surface_y reads the terrain, decks and Falls data).
func _walk_conform_need(src: Array) -> PackedVector2Array:
	var need := {}
	var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = src[Mesh.ARRAY_COLOR] if src[Mesh.ARRAY_COLOR] is PackedColorArray else PackedColorArray()
	if colors.size() != verts.size():
		return PackedVector2Array()
	var indices: PackedInt32Array = src[Mesh.ARRAY_INDEX] if src[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	var count := indices.size() if not indices.is_empty() else verts.size()
	var walk := [STREET_KINDS.find("sidewalk"), STREET_KINDS.find("main_walk"), STREET_KINDS.find("bulbout")]
	for i in range(0, count - 2, 3):
		var a: int = indices[i] if not indices.is_empty() else i
		if roundi(colors[a].a * 255.0) not in walk:
			continue
		for j in 3:
			var vi: int = indices[i + j] if not indices.is_empty() else i + j
			need[Vector2(verts[vi].x, verts[vi].z)] = true
	return PackedVector2Array(need.keys())

# hc: null = ask surface_y (main thread); else a Dictionary xz -> surface_y filled by the caller (a worker): a height it
# does not hold is appended to hc[&"miss"] (an Array) and answered 0; the caller looks those up and runs the conform again.
func _wc_y(p: Vector2, hc) -> float:
	if hc == null:
		return surface_y(p)
	var y = hc.get(p)
	if y == null:
		hc[&"miss"].append(p)
		return 0.0
	return y

# Query only 2 m cells touched by the edge's 1 mm tolerance strip. A full
# bounding rectangle makes long diagonals quadratic in length; retain the same
# x/z order and every cell that could contain a passing candidate.
func _walk_edge_cells(pa: Vector3, pb: Vector3) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lo := Vector2i(floori((minf(pa.x,pb.x)-0.001)*0.5), floori((minf(pa.z,pb.z)-0.001)*0.5))
	var hi := Vector2i(floori((maxf(pa.x,pb.x)+0.001)*0.5), floori((maxf(pa.z,pb.z)+0.001)*0.5))
	var dx := pb.x-pa.x
	for cx in range(lo.x,hi.x+1):
		var zlo := lo.y
		var zhi := hi.y
		if absf(dx) > 0.000001:
			var t0 := clampf((cx*2.0-0.001-pa.x)/dx,0.0,1.0)
			var t1 := clampf(((cx+1)*2.0+0.001-pa.x)/dx,0.0,1.0)
			var za := lerpf(pa.z,pb.z,t0)
			var zb := lerpf(pa.z,pb.z,t1)
			zlo = maxi(lo.y,floori((minf(za,zb)-0.001)*0.5))
			zhi = mini(hi.y,floori((maxf(za,zb)+0.001)*0.5))
		for cz in range(zlo,zhi+1): out.append(Vector2i(cx,cz))
	return out

# Conform result: the new surface arrays, or null when the mesh stays as it is.
func _walk_conform_arrays(src: Array, group_key: String, foreign_cells: Dictionary, hc):
	# Fan centres are the only height queries made after boundary selection.
	# Keep their emitted vertex indices so distinct lifts at the same XZ remain
	# distinct. All topology and attributes stay prepared until heights arrive.
	if hc != null and hc.has(&"fan_resume"):
		var ready: Dictionary = hc[&"fan_resume"]
		hc.erase(&"fan_resume")
		var vertices: PackedVector3Array = ready.v
		for patch: Array in ready.patches:
			var p: Vector3 = vertices[patch[0]]
			p.y = _wc_y(patch[1],hc) + float(patch[2])
			vertices[patch[0]] = p
		return _walk_conform_finish(vertices,ready.n,ready.c,ready.uv,ready.uv2,ready.splits,ready.fixed)
	var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = src[Mesh.ARRAY_COLOR] if src[Mesh.ARRAY_COLOR] is PackedColorArray else PackedColorArray()
	if colors.size() != verts.size():
		return null
	var normals: PackedVector3Array = src[Mesh.ARRAY_NORMAL] if src[Mesh.ARRAY_NORMAL] is PackedVector3Array else PackedVector3Array()  # commit_to_arrays: nil when unused
	var uvs: PackedVector2Array = src[Mesh.ARRAY_TEX_UV] if src[Mesh.ARRAY_TEX_UV] is PackedVector2Array else PackedVector2Array()
	var uv2s: PackedVector2Array = src[Mesh.ARRAY_TEX_UV2] if src[Mesh.ARRAY_TEX_UV2] is PackedVector2Array else PackedVector2Array()
	var indices: PackedInt32Array = src[Mesh.ARRAY_INDEX] if src[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	var count := indices.size() if not indices.is_empty() else verts.size()
	var work_verts := verts.duplicate()
	var raised := {}
	var cells := {}
	var edge_mates := {}
	var indexed := not indices.is_empty()
	var exact := {}
	var walk := [STREET_KINDS.find("sidewalk"), STREET_KINDS.find("main_walk"), STREET_KINDS.find("bulbout")]
	var canonical := {}
	var height_cache := {}
	var height_fixed := false
	for i in range(0, count - 2, 3):
		var a: int = indices[i] if not indices.is_empty() else i
		var kind_i := roundi(colors[a].a * 255.0)
		if kind_i not in walk:
			continue
		var lift: float = Y.sidewalk if kind_i == STREET_KINDS.find("sidewalk") else (Y.main_walk+0.004 if kind_i == STREET_KINDS.find("bulbout") else Y.main_walk)
		raised[i] = true
		var tri_ids := []
		var by_position: Dictionary = exact.get_or_add(kind_i, {})
		for j in 3:
			var vi: int = indices[i+j] if not indices.is_empty() else i+j
			tri_ids.append(vi)
			var p: Vector3 = work_verts[vi]
			var xz := Vector2(p.x,p.z)
			# Cache only points inserted into the canonical set. An off-grid
			# near miss may snap to a different neighbour as that set grows.
			if by_position.has(xz):
				p = by_position[xz]
			else:
				if not height_cache.has(xz):
					height_cache[xz] = _wc_y(xz, hc)
				p.y = float(height_cache[xz]) + (_falls_sidewalk_lift(xz) if kind_i == STREET_KINDS.find("sidewalk") else lift)
				var mm := Vector2i(floori(p.x*1000.0),floori(p.z*1000.0))
				var snapped := false
				for dx in range(-1,2):
					if snapped: break
					for dz in range(-1,2):
						for prior: Vector3 in canonical.get(Vector3i(kind_i,mm.x+dx,mm.y+dz), []):
							if p.distance_squared_to(prior) <= 0.000001:
								p = prior
								snapped = true
								break
						if snapped: break
				if not snapped:
					canonical.get_or_add(Vector3i(kind_i,mm.x,mm.y), []).append(p)
					by_position[xz] = p
			if absf(p.y-work_verts[vi].y) > 0.00001:
				height_fixed = true
			if p.x != work_verts[vi].x or p.z != work_verts[vi].z:
				height_fixed = true
			work_verts[vi] = p
			# A triangle soup repeats each exact point once per incident face.
			# Test the line once per point, retaining every corner for the
			# partner test. Shared indices already have a complete mate list.
			var cell := Vector3i(roundi(colors[vi].a*255.0),floori(p.x*0.5),floori(p.z*0.5))
			var bucket: Dictionary = cells.get_or_add(cell,{})
			if indexed:
				bucket[vi] = [vi]
			else:
				bucket.get_or_add(p,[]).append(vi)
		if indexed:
			for j in 3:
				edge_mates.get_or_add(tri_ids[j], []).append(tri_ids[(j+1)%3])
				edge_mates.get_or_add(tri_ids[j], []).append(tri_ids[(j+2)%3])
	if raised.is_empty():
		return null
	var own_edge_faces := {}
	var points := {}
	if not foreign_cells.is_empty():
		for i in raised:
			var ids := Vector3i()
			for j in 3:
				var vi: int = indices[i+j] if indexed else i+j
				ids[j] = points.get_or_add(_walk_point_mm(work_verts[vi]),points.size())
			for j in 3:
				var key := _walk_edge_id(ids[j],ids[(j+1)%3])
				own_edge_faces[key] = not own_edge_faces.has(key)
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	var out_c := PackedColorArray()
	var out_uv := PackedVector2Array()
	var out_uv2 := PackedVector2Array()
	var splits := 0
	var fan_patches := []  # [emitted index, original centre XZ, this face lift]
	var fan_requests := 0
	var fan_safe := true
	for i in range(0, count - 2, 3):
		if not raised.has(i):
			for j in 3:
				var vi: int = indices[i+j] if indexed else i+j
				out_v.append(work_verts[vi])
				out_n.append(normals[vi])
				out_c.append(colors[vi])
				out_uv.append(uvs[vi])
				out_uv2.append(uv2s[vi])
			continue
		var tri := []
		for j in 3:
			var vi: int = indices[i+j] if indexed else i+j
			tri.append([work_verts[vi], normals[vi], colors[vi], uvs[vi], uv2s[vi]])
		var border := []
		var kind_i := roundi(tri[0][2].a * 255.0)
		for j in 3:
			var a: Array = tri[j]
			var b: Array = tri[(j+1)%3]
			border.append(a)
			var pa: Vector3 = a[0]
			var pb: Vector3 = b[0]
			var ab := Vector2(pb.x-pa.x, pb.z-pa.z)
			var length2 := ab.length_squared()
			if length2 < 0.000004:
				continue
			var edge_cells := _walk_edge_cells(pa,pb)
			var along := []
			var seen := {}
			var length := sqrt(length2)
			var margin := 0.001/length
			for edge_cell: Vector2i in edge_cells:
				var bucket = cells.get(Vector3i(kind_i,edge_cell.x,edge_cell.y))
				if bucket == null: continue
				var matches := []
				for id in bucket:
					var p: Vector3 = work_verts[id] if indexed else id
					var ap := Vector2(p.x-pa.x, p.z-pa.z)
					var t := ap.dot(ab)/length2
					if t <= margin or t >= 1.0-margin:
						continue
					if absf(ap.cross(ab))/length > 0.001:
						continue
					if absf(p.y-lerpf(pa.y,pb.y,t)) > 0.04:
						continue
					for vi: int in bucket[id]:
						var start := vi-vi%3
						var mates: Array = edge_mates[vi] if indexed else [start+(vi+1)%3,start+(vi+2)%3]
						var partner := false
						for other_i: int in mates:
							var q: Vector3 = work_verts[other_i]
							var aq := Vector2(q.x-pa.x, q.z-pa.z)
							if absf(aq.cross(ab))/length <= 0.001 and absf(q.y-lerpf(pa.y,pb.y,aq.dot(ab)/length2)) <= 0.04 and q.distance_to(p) > 0.001:
								partner = true
								break
						if partner:
							matches.append([vi,t,p])
							break
				# A duplicate's first matching partner may be a later face.
				# Restore traversal order before millimetre welding and t ties.
				if not indexed and matches.size() > 1:
					matches.sort_custom(func(x,y): return x[0] < y[0])
				for match_row: Array in matches:
					var p: Vector3 = match_row[2]
					var key := _walk_point_mm(p)
					if seen.has(key): continue
					seen[key] = true
					var t: float = match_row[1]
					along.append([t, [p, a[1], a[2], a[3].lerp(b[3],t), a[4].lerp(b[4],t)]])
			if not foreign_cells.is_empty() and own_edge_faces[_walk_edge_id(points[_walk_point_mm(pa)],points[_walk_point_mm(pb)])]:
				for edge_cell: Vector2i in edge_cells:
					for record: Array in foreign_cells.get(edge_cell, []):
						if record[0] == group_key or record[1] != kind_i:
							continue
						var foreign_p: Vector2 = record[2]
						var foreign_q: Vector2 = record[3]
						var ap: Vector2 = foreign_p-Vector2(pa.x,pa.z)
						var t: float = ap.dot(ab)/length2
						if t <= margin or t >= 1.0-margin:
							continue
						if absf(ap.cross(ab))/length > 0.001:
							continue
						var aq: Vector2 = foreign_q-Vector2(pa.x,pa.z)
						if foreign_q.distance_to(foreign_p) <= 0.001 or absf(aq.cross(ab))/length > 0.001:
							continue
						var lift: float = Y.sidewalk if kind_i == STREET_KINDS.find("sidewalk") else (Y.main_walk+0.004 if kind_i == STREET_KINDS.find("bulbout") else Y.main_walk)
						var py: float = _wc_y(foreign_p, hc)+(_falls_sidewalk_lift(foreign_p) if kind_i == STREET_KINDS.find("sidewalk") else lift)
						var qy: float = _wc_y(foreign_q, hc)+(_falls_sidewalk_lift(foreign_q) if kind_i == STREET_KINDS.find("sidewalk") else lift)
						if absf(py-lerpf(pa.y,pb.y,t)) > 0.04 or absf(qy-lerpf(pa.y,pb.y,aq.dot(ab)/length2)) > 0.04:
							continue
						var p := Vector3(foreign_p.x,py,foreign_p.y)
						var foreign_key := _walk_point_mm(p)
						if seen.has(foreign_key):
							continue
						seen[foreign_key] = true
						along.append([t, [p, a[1], a[2], a[3].lerp(b[3],t), a[4].lerp(b[4],t)]])
			if along.is_empty(): continue
			along.sort_custom(func(x, y): return x[0] < y[0])
			for entry in along:
				border.append(entry[1])
		if border.size() == 3:
			for v in tri:
				_walk_conform_append(out_v, out_n, out_c, out_uv, out_uv2, v)
			continue
		splits += border.size()-3
		# Keep collinear boundary points. Geometry2D.triangulate_polygon drops
		# some of them, while a centre fan adds two unnecessary triangles.
		var face_start := out_v.size()
		var remaining := []
		for bi in border.size():
			remaining.append(bi)
		# Convexity and ear containment need orientation only. Scaling their area
		# tests by the original face area rejected small valid ears and forced a
		# centre fan with two extra triangles.
		var winding: float = signf((Vector2(tri[1][0].x,tri[1][0].z)-Vector2(tri[0][0].x,tri[0][0].z)).cross(Vector2(tri[2][0].x,tri[2][0].z)-Vector2(tri[0][0].x,tri[0][0].z)))
		var ear_guard := border.size()*border.size()
		while remaining.size() > 3 and ear_guard > 0:
			ear_guard -= 1
			var ear := -1
			for ri in remaining.size():
				var ia: int = remaining[(ri+remaining.size()-1)%remaining.size()]
				var ib: int = remaining[ri]
				var ic: int = remaining[(ri+1)%remaining.size()]
				var a2 := Vector2(border[ia][0].x,border[ia][0].z)
				var b2 := Vector2(border[ib][0].x,border[ib][0].z)
				var c2 := Vector2(border[ic][0].x,border[ic][0].z)
				if (b2-a2).cross(c2-a2)*winding <= 0.0002:
					continue
				if not _walk_conform_face_valid(a2,b2,c2):
					continue
				if remaining.size() == 4:
					var last := []
					for other_i in remaining:
						if other_i != ib:
							last.append(Vector2(border[other_i][0].x,border[other_i][0].z))
					if not _walk_conform_face_valid(last[0],last[1],last[2]):
						continue
				var blocked := false
				for other_i in remaining:
					if other_i in [ia,ib,ic]: continue
					if _walk_inside_ear(Vector2(border[other_i][0].x,border[other_i][0].z),a2,b2,c2,winding):
						blocked = true
						break
				if not blocked:
					ear = ri
					break
			if ear < 0:
				break
			var ia: int = remaining[(ear+remaining.size()-1)%remaining.size()]
			var ib: int = remaining[ear]
			var ic: int = remaining[(ear+1)%remaining.size()]
			_walk_conform_emit(out_v,out_n,out_c,out_uv,out_uv2,border[ia],border[ib],border[ic],winding)
			remaining.remove_at(ear)
		if remaining.size() == 3:
			_walk_conform_emit(out_v,out_n,out_c,out_uv,out_uv2,border[remaining[0]],border[remaining[1]],border[remaining[2]],winding)
		else:
			# A rare near-collinear remnant is fanned from its own centre so no
			# accepted shared boundary point disappears.
			var centre := Vector2.ZERO
			for bi in remaining:
				centre += Vector2(border[bi][0].x,border[bi][0].z)
			centre /= float(remaining.size())
			var lift: float = Y.sidewalk if kind_i == STREET_KINDS.find("sidewalk") else (Y.main_walk+0.004 if kind_i == STREET_KINDS.find("bulbout") else Y.main_walk)
			var missing_centre: bool = hc != null and not hc.has(centre)
			if missing_centre:
				fan_requests += 1
				# Named-edge completeness uses 1 mm 3D keys. If a centre can
				# alias a boundary endpoint, its Y could influence that decision;
				# retain the complete rerun for this exceptional geometry.
				var centre_key := Vector2i(roundi(centre.x*1000.0),roundi(centre.y*1000.0))
				for boundary in border:
					if centre_key == Vector2i(roundi(boundary[0].x*1000.0),roundi(boundary[0].z*1000.0)): fan_safe = false
			var middle := [Vector3(centre.x,_wc_y(centre, hc)+lift,centre.y), tri[0][1], tri[0][2],
				(tri[0][3]+tri[1][3]+tri[2][3])/3.0, (tri[0][4]+tri[1][4]+tri[2][4])/3.0]
			for ri in remaining.size():
				var emit_start := out_v.size()
				_walk_conform_emit(out_v,out_n,out_c,out_uv,out_uv2,middle,border[remaining[ri]],border[remaining[(ri+1)%remaining.size()]],winding)
				if missing_centre and out_v.size() > emit_start: fan_patches.append([emit_start,centre,lift])
		var emitted_edges := {}
		var emitted_points := {}
		for oi in range(face_start,out_v.size(),3):
			var ids := Vector3i()
			for side in 3:
				ids[side] = emitted_points.get_or_add(_walk_point_mm(out_v[oi+side]),emitted_points.size())
			for side in 3:
				emitted_edges[_walk_edge_id(ids[side],ids[(side+1)%3])] = true
		var missing_border := false
		for bi in border.size():
			var ka: int = emitted_points.get(_walk_point_mm(border[bi][0]),-1)
			var kb: int = emitted_points.get(_walk_point_mm(border[(bi+1)%border.size()][0]),-1)
			if not emitted_edges.has(_walk_edge_id(ka,kb)):
				missing_border = true
				break
		if missing_border:
			while not fan_patches.is_empty() and fan_patches.back()[0] >= face_start: fan_patches.pop_back()
			out_v.resize(face_start)
			out_n.resize(face_start)
			out_c.resize(face_start)
			out_uv.resize(face_start)
			out_uv2.resize(face_start)
			var centre := Vector2.ZERO
			for v in tri:
				centre += Vector2(v[0].x,v[0].z)
			centre /= 3.0
			var lift: float = Y.sidewalk if kind_i == STREET_KINDS.find("sidewalk") else (Y.main_walk+0.004 if kind_i == STREET_KINDS.find("bulbout") else Y.main_walk)
			var missing_centre: bool = hc != null and not hc.has(centre)
			if missing_centre:
				fan_requests += 1
				# Named-edge completeness uses 1 mm 3D keys. If a centre can
				# alias a boundary endpoint, its Y could influence that decision;
				# retain the complete rerun for this exceptional geometry.
				var centre_key := Vector2i(roundi(centre.x*1000.0),roundi(centre.y*1000.0))
				for boundary in border:
					if centre_key == Vector2i(roundi(boundary[0].x*1000.0),roundi(boundary[0].z*1000.0)): fan_safe = false
			var middle := [Vector3(centre.x,_wc_y(centre, hc)+lift,centre.y), tri[0][1], tri[0][2],
				(tri[0][3]+tri[1][3]+tri[2][3])/3.0, (tri[0][4]+tri[1][4]+tri[2][4])/3.0]
			for bi in border.size():
				var emit_start := out_v.size()
				_walk_conform_emit(out_v,out_n,out_c,out_uv,out_uv2,middle,border[bi],border[(bi+1)%border.size()],winding)
				if missing_centre and out_v.size() > emit_start: fan_patches.append([emit_start,centre,lift])
	if hc != null and fan_safe and fan_requests > 0 and fan_requests == hc[&"miss"].size():
		hc[&"fan_resume"] = {"v":out_v,"n":out_n,"c":out_c,"uv":out_uv,"uv2":out_uv2,
			"patches":fan_patches,"splits":splits,"fixed":height_fixed}
		return null  # the owner supplies heights before the unchanged diagonal flip
	return _walk_conform_finish(out_v,out_n,out_c,out_uv,out_uv2,splits,height_fixed)

func _walk_conform_finish(out_v: PackedVector3Array,out_n: PackedVector3Array,out_c: PackedColorArray,
		out_uv: PackedVector2Array,out_uv2: PackedVector2Array,splits: int,height_fixed: bool):
	var flipped := _walk_flip_skinny_faces(out_v,out_n,out_c,out_uv,out_uv2)
	if splits == 0 and not height_fixed and flipped == 0:
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out_v
	arrays[Mesh.ARRAY_NORMAL] = out_n
	arrays[Mesh.ARRAY_COLOR] = out_c
	arrays[Mesh.ARRAY_TEX_UV] = out_uv
	arrays[Mesh.ARRAY_TEX_UV2] = out_uv2
	return arrays

func _walk_conform_append(out_v: PackedVector3Array, out_n: PackedVector3Array, out_c: PackedColorArray,
		out_uv: PackedVector2Array, out_uv2: PackedVector2Array, v: Array) -> void:
	out_v.append(v[0])
	out_n.append(v[1])
	out_c.append(v[2])
	out_uv.append(v[3])
	out_uv2.append(v[4])

func _walk_inside_ear(p: Vector2, a: Vector2, b: Vector2, c: Vector2, winding: float) -> bool:
	return (b-a).cross(p-a)*winding > 0.000001 and (c-b).cross(p-b)*winding > 0.000001 and (a-c).cross(p-c)*winding > 0.000001

func _walk_conform_face_valid(a: Vector2, b: Vector2, c: Vector2) -> bool:
	var cr := (b-a).cross(c-a)
	var longest := maxf((b-a).length(),maxf((c-b).length(),(a-c).length()))
	return absf(cr) >= 0.0002 and longest > 0.0 and absf(cr)/longest >= 0.001

func _walk_conform_emit(out_v: PackedVector3Array, out_n: PackedVector3Array, out_c: PackedColorArray,
		out_uv: PackedVector2Array, out_uv2: PackedVector2Array, a: Array, b: Array, c: Array, winding: float) -> void:
	var pa := Vector2(a[0].x,a[0].z)
	var pb := Vector2(b[0].x,b[0].z)
	var pc := Vector2(c[0].x,c[0].z)
	var cr := (pb-pa).cross(pc-pa)
	if not _walk_conform_face_valid(pa,pb,pc):
		return
	if cr*winding < 0.0:
		var swap := b
		b = c
		c = swap
	for v in [a,b,c]:
		_walk_conform_append(out_v,out_n,out_c,out_uv,out_uv2,v)

# A skinny boundary triangle can have a named top contact at 1 mm but no room
# for the required 2 cm sole-face inset. Flip its internal diagonal with a
# same-kind neighbour when the union and surface stay sound. Face count stays
# constant, and both the render mesh and derived collider receive the result.
func _walk_flip_skinny_faces(vs: PackedVector3Array, ns: PackedVector3Array, cs: PackedColorArray,
		us: PackedVector2Array, u2s: PackedVector2Array) -> int:
	var edges := {}
	var points := {}
	var walk_kind := {}
	var walk := [STREET_KINDS.find("sidewalk"),STREET_KINDS.find("main_walk"),STREET_KINDS.find("bulbout")]
	for start in range(0,vs.size()-2,3):
		var kind_i := roundi(cs[start].a*255.0)
		if kind_i not in walk: continue
		walk_kind[start] = kind_i
		var ids := Vector3i()
		for side in 3:
			ids[side] = points.get_or_add(_walk_point_mm(vs[start+side]),points.size())
		for side in 3:
			edges.get_or_add(_walk_edge_id(ids[side],ids[(side+1)%3]),[]).append(start+side)
	var used := {}
	var flipped := 0
	for key in edges:
		var hits: Array = edges[key]
		if hits.size() != 1:
			continue
		var ia: int = hits[0]
		var side := ia%3
		var face_start := ia-side
		if used.has(face_start): continue
		var ib := face_start+(side+1)%3
		var ic := face_start+(side+2)%3
		var pa := Vector2(vs[ia].x,vs[ia].z)
		var pb := Vector2(vs[ib].x,vs[ib].z)
		var pc := Vector2(vs[ic].x,vs[ic].z)
		var ab := pb-pa
		if ab.length_squared() < 0.000004:
			continue
		var inward := Vector2(-ab.y,ab.x).normalized()
		if inward.dot(pc-(pa+pb)*0.5) < 0.0:
			inward = -inward
		var inset := (pa+pb)*0.5+inward*0.02
		if _walk_in_triangle(inset,pa,pb,pc):
			continue
		var a := _walk_record(vs,ns,cs,us,u2s,ia)
		var b := _walk_record(vs,ns,cs,us,u2s,ib)
		var c := _walk_record(vs,ns,cs,us,u2s,ic)
		for shared in [0,1]:
			var k0: int = points[_walk_point_mm(a[0] if shared == 0 else b[0])]
			var k1: int = points[_walk_point_mm(c[0])]
			var mates: Array = edges.get(_walk_edge_id(k0,k1),[])
			if mates.size() != 2: continue
			var other: int = mates[0] if mates[1]-mates[1]%3 == face_start else mates[1]
			var other_side := other%3
			var other_start := other-other_side
			if other_start == face_start or used.has(other_start) or walk_kind.get(other_start,-1) != walk_kind[face_start]:
				continue
			var d := _walk_record(vs,ns,cs,us,u2s,other_start+(other_side+2)%3)
			var pd := Vector2(d[0].x,d[0].z)
			if not _walk_in_triangle(inset,pa,pb,pd):
				continue
			var pair1 := [a,b,d]
			var pair2 := [b,c,d] if shared == 0 else [a,c,d]
			var old_area := absf((pb-pa).cross(pc-pa))
			var os: Array = [_walk_record(vs,ns,cs,us,u2s,other_start),
				_walk_record(vs,ns,cs,us,u2s,other_start+1),_walk_record(vs,ns,cs,us,u2s,other_start+2)]
			old_area += absf(_walk_cross(os[0],os[1],os[2]))
			var new_area := absf(_walk_cross(pair1[0],pair1[1],pair1[2]))+absf(_walk_cross(pair2[0],pair2[1],pair2[2]))
			if absf(new_area-old_area) > maxf(0.0002,old_area*0.0001):
				continue
			if not _walk_valid_triangle(pair1) or not _walk_valid_triangle(pair2):
				continue
			var lift: float = Y.sidewalk if walk_kind[face_start] == STREET_KINDS.find("sidewalk") else (Y.main_walk+0.004 if walk_kind[face_start] == STREET_KINDS.find("bulbout") else Y.main_walk)
			var mid1 := (pa+pb+pd)/3.0
			var mid2 := (Vector2(pair2[0][0].x,pair2[0][0].z)+Vector2(pair2[1][0].x,pair2[1][0].z)+Vector2(pair2[2][0].x,pair2[2][0].z))/3.0
			if absf(_walk_plane_y(pair1,mid1)-(surface_y(mid1)+lift)) > 0.05 or absf(_walk_plane_y(pair2,mid2)-(surface_y(mid2)+lift)) > 0.05:
				continue
			_walk_write_triangle(vs,ns,cs,us,u2s,face_start,pair1)
			_walk_write_triangle(vs,ns,cs,us,u2s,other_start,pair2)
			used[face_start] = true
			used[other_start] = true
			flipped += 1
			break
	return flipped

func _walk_record(vs: PackedVector3Array, ns: PackedVector3Array, cs: PackedColorArray,
		us: PackedVector2Array, u2s: PackedVector2Array, i: int) -> Array:
	return [vs[i],ns[i],cs[i],us[i],u2s[i]]

func _walk_cross(a: Array, b: Array, c: Array) -> float:
	return (Vector2(b[0].x,b[0].z)-Vector2(a[0].x,a[0].z)).cross(Vector2(c[0].x,c[0].z)-Vector2(a[0].x,a[0].z))

func _walk_valid_triangle(tri: Array) -> bool:
	var a := Vector2(tri[0][0].x,tri[0][0].z)
	var b := Vector2(tri[1][0].x,tri[1][0].z)
	var c := Vector2(tri[2][0].x,tri[2][0].z)
	var cr := absf((b-a).cross(c-a))
	var longest := maxf((b-a).length(),maxf((c-b).length(),(a-c).length()))
	return cr >= 0.0002 and longest > 0.0 and cr/longest >= 0.001

func _walk_in_triangle(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var sign := signf((b-a).cross(c-a))
	return sign*(b-a).cross(p-a) >= -0.000001 and sign*(c-b).cross(p-b) >= -0.000001 and sign*(a-c).cross(p-c) >= -0.000001

func _walk_plane_y(tri: Array, p: Vector2) -> float:
	var a := Vector2(tri[0][0].x,tri[0][0].z)
	var b := Vector2(tri[1][0].x,tri[1][0].z)
	var c := Vector2(tri[2][0].x,tri[2][0].z)
	var cr := (b-a).cross(c-a)
	if absf(cr) < 0.0000001:
		return NAN
	var wb := (p-a).cross(c-a)/cr
	var wc := (b-a).cross(p-a)/cr
	return tri[0][0].y*(1.0-wb-wc)+tri[1][0].y*wb+tri[2][0].y*wc

func _walk_write_triangle(vs: PackedVector3Array, ns: PackedVector3Array, cs: PackedColorArray,
		us: PackedVector2Array, u2s: PackedVector2Array, start: int, tri: Array) -> void:
	var order := [0,1,2] if _walk_cross(tri[0],tri[1],tri[2]) > 0.0 else [0,2,1]
	for i in 3:
		var rec: Array = tri[order[i]]
		vs[start+i] = rec[0]
		ns[start+i] = rec[1]
		cs[start+i] = rec[2]
		us[start+i] = rec[3]
		u2s[start+i] = rec[4]

static var _kind_re: RegEx
static func _is_solid(kind_sub: String) -> bool:   # these meshes carry their collider
	return kind_sub.begins_with("buildings") or kind_sub.begins_with("foot")
static func kind_of(n: String) -> String:  # a tile mesh's kind from its node name ("streets_s3x-8_0_-1" -> "streets")
	if _kind_re == null:
		_kind_re = RegEx.create_from_string("_s-?\\d+x-?\\d+$")
	return _kind_re.sub(n.rsplit("_", true, 2)[0], "")
func _mesh_node(kind_sub: String, k: Vector2i, mesh: Mesh, col: Color, vcol: bool, walk_scan = 0):
	var kind := kind_sub.get_slice("+", 0)
	var m := MeshInstance3D.new()
	# a split piece: "<kind>_s<sx>x<sz>_<x>_<y>" (checks: world_builder.kind_of(name) strips the piece)
	m.name = "%s_%d_%d" % [kind, k.x, k.y] if kind == kind_sub else "%s_s%sx%s_%d_%d" % [kind, kind_sub.get_slice("+", 1), kind_sub.get_slice("+", 2), k.x, k.y]
	m.mesh = mesh
	var sm := _surf(kind)
	m.material_override = sm if sm else (_water_mat() if kind in ["water", "river"] else (_bld_mat() if _is_solid(kind) else _mat(col, vcol)))
	m.visibility_range_end = RANGE.buildings if kind == "buildings" else (260.0 if kind == "foot" else RANGE.roads)
	if kind != "buildings":  # flat ground ribbons and patches: no shadow-map passes (they only receive)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var _pt := Time.get_ticks_usec()
	_tile(k).add_child(m)
	if pump_prof: PerfTelemetry.add(&"pc_add", Time.get_ticks_usec() - _pt)
	var scan = null
	if kind == "streets":
		_pt = Time.get_ticks_usec()
		scan = _sidewalk_collect(m,k,walk_scan)
		if pump_prof: PerfTelemetry.add(&"pc_walk", Time.get_ticks_usec() - _pt)
		_pt = Time.get_ticks_usec()
		RAISED_ROADS.install(m, self)
		if pump_prof: PerfTelemetry.add(&"pc_raised", Time.get_ticks_usec() - _pt)
	if kind == "trail" and falls != null:
		_falls_trail_support(m)
	if _is_solid(kind):  # the trimesh collider is made when the tile's body joins the tree (update_colliders)
		var cs := CollisionShape3D.new()
		cs.set_meta("trimesh", m.mesh)
		if kind == "buildings":
			# _box follows each parcel's winding. One batch can contain walls facing both ways.
			cs.set_meta("building", true)
			_collide_more = true  # attach newly visible walls on the next physics tick
		if mesh.has_meta(SOLID_FACES):
			cs.set_meta("faces", mesh.get_meta(SOLID_FACES))
			mesh.remove_meta(SOLID_FACES)
		elif mesh.has_meta(SRS_ARRAYS):
			cs.set_meta("faces", solid_faces(mesh.get_meta(SRS_ARRAYS)))
		elif kind == "foot": cs.set_meta("faces", solid_faces(mesh.surface_get_arrays(0)))
		var solid := _body(Vector3((k.x + 0.5) * TILE, 0, (k.y + 0.5) * TILE))
		solid.add_child(cs)
		if solid.get_parent() != null: solid.set_meta("late", true)  # after a jump the tile's boxes are there first: update_colliders makes this one too
	return scan

# Sidewalk and Main walk tops are real raised kerbs. Street ribbons stay in one
# render batch, but only the two raised walk kinds get a physics shape. Boundary
# edges are extended to the carriageway height so the kerb has a visible face
# and a collider; roads continue to use Terrain3D's collider.
# Intern millimetre vertex keys locally. Sorting the two IDs makes
# undirected edges order independent without constructing strings.
func _walk_edge_id(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a,b),maxi(a,b))

func _walk_vertex_key(v: Vector3) -> String:
	return "%d:%d:%d" % [roundi(v.x*1000.0),roundi(v.y*1000.0),roundi(v.z*1000.0)]

# Scan on the worker. Keep the exact positions for physics and cache writes,
# plus the millimetre keys for welding across street meshes in the same tile.
func _walk_collect_scan(arrays: Array):  # null: colours and vertices differ (no walk state for this mesh)
	var out := []
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] is PackedColorArray else PackedColorArray()
	if colors.size() != verts.size():
		return null
	var raw_indices = arrays[Mesh.ARRAY_INDEX]
	var indices: PackedInt32Array = raw_indices if raw_indices is PackedInt32Array else PackedInt32Array()
	var count: int = indices.size() if not indices.is_empty() else verts.size()
	for i in range(0,count-2,3):
		var ia: int = indices[i] if not indices.is_empty() else i
		var ib: int = indices[i+1] if not indices.is_empty() else i+1
		var ic: int = indices[i+2] if not indices.is_empty() else i+2
		var kind_i := roundi(colors[ia].a*255.0)
		if kind_i != STREET_KINDS.find("sidewalk") and kind_i != STREET_KINDS.find("main_walk") and kind_i != STREET_KINDS.find("bulbout"):
			continue
		out.append(_walk_scan_row(verts[ia],verts[ib],verts[ic]))
	return out

func _walk_point_mm(v: Vector3) -> Vector3i:
	return Vector3i(roundi(v.x * 1000.0), roundi(v.y * 1000.0), roundi(v.z * 1000.0))

func _walk_scan_row(a: Vector3, b: Vector3, c: Vector3) -> Array:
	return [a, b, c, _walk_point_mm(a), _walk_point_mm(b), _walk_point_mm(c)]

# Intern the same millimetre coordinates as _walk_vertex_key. Local integer
# IDs let us deduplicate unordered faces and edges without retaining strings.
# Keep the first face's winding and exact positions, even for welded points.
func _walk_add_row(row: Array, points: Dictionary, faces: Dictionary, edges: Dictionary,
		tris: PackedVector3Array, boundary: PackedInt32Array) -> bool:
	var a: int = points.get_or_add(row[3], points.size())
	var b: int = points.get_or_add(row[4], points.size())
	var c: int = points.get_or_add(row[5], points.size())
	var ids := Vector3i(a, b, c)
	var lo := mini(a, mini(b, c))
	var hi := maxi(a, maxi(b, c))
	var key := Vector3i(lo, a + b + c - lo - hi, hi)
	if faces.has(key):
		return false
	faces[key] = true
	var base := tris.size()
	tris.append(row[0])
	tris.append(row[1])
	tris.append(row[2])
	for side in 3:
		var u := ids[side]
		var v := ids[(side + 1) % 3]
		var edge := Vector2i(mini(u, v), maxi(u, v))
		# Index into the insertion-ordered face vertices. Repeated edges
		# are interior, including non-manifold edges with >2 occurrences.
		var slot: int = edges.get_or_add(edge, boundary.size())
		if slot == boundary.size():
			boundary.append(base + side)
		else:
			boundary[slot] = -1
	return true

# The disk cache still stores plain triangles.
func _scan_tris(scan: Array) -> PackedVector3Array:
	var tris := PackedVector3Array()
	for row: Array in scan:
		tris.append(row[0])
		tris.append(row[1])
		tris.append(row[2])
	return tris

func _scan_from_tris(tris: PackedVector3Array, out: Array):
	var rows := []
	for i in range(0, tris.size() - 2, 3):
		rows.append(_walk_scan_row(tris[i], tris[i + 1], tris[i + 2]))
	out.append(rows)

func _sidewalk_collect(street: MeshInstance3D, k: Vector2i, scan = 0):  # scan: a worker's _walk_collect_scan (0: not given); returns it
	if street.mesh.get_surface_count() == 0:
		return null
	if scan is int:
		scan = _walk_collect_scan(street.mesh.surface_get_arrays(0))
	if scan == null:
		return null
	if not walk_tiles.has(k):
		var tile: Node3D = _tile(k)
		var body := StaticBody3D.new()
		body.name = "walkable_sidewalk"
		var cs := CollisionShape3D.new()
		body.add_child(cs)
		tile.add_child(body)
		var side_mesh := MeshInstance3D.new()
		side_mesh.name = "kerb_faces"
		var side_mat := _mat(Color("b3a78f"))
		side_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		side_mesh.material_override = side_mat
		side_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.add_child(side_mesh)
		walk_tiles[k] = {"points": {}, "faces": {}, "edges": {},
			"tris": PackedVector3Array(), "boundary": PackedInt32Array(),
			"body": body, "collision": cs, "sides": side_mesh, "scheduled": false}
	if _walk_split:  # b40 DECKCPU: _cache_attach merges the rows over the next pump items (_walk_merge)
		_walk_split_rows = scan
		return scan
	var state: Dictionary = walk_tiles[k]
	var changed := false
	var faces: Dictionary = state.faces
	var edges: Dictionary = state.edges
	var points: Dictionary = state.points
	var tris: PackedVector3Array = state.tris
	var boundary: PackedInt32Array = state.boundary
	for row: Array in scan:
		if _walk_add_row(row, points, faces, edges, tris, boundary):
			changed = true
	if changed and not state.scheduled:
		state.scheduled = true
		call_deferred("_sidewalk_flush",k)
	return scan

# A tile's raised-walk collider and kerb faces, made after the tile's street meshes joined it. In play the work is
# staged over frames (_walk_step, WALK_STEP_MS a frame): the boundary edges (surface_y each), the
# concave shape, the kerb mesh. Loading screens, checks and servers run the stages back to back.
const WALK_STEP_MS := 1.0
var _walk_defer := 0
var _walk_q := []  # [{k, state, stage, ...}] flushes in progress, first first
func _sidewalk_flush(k: Vector2i) -> void:
	if not walk_tiles.has(k) or not tiles.has(k):
		return
	var state: Dictionary = walk_tiles[k]
	state.scheduled = false
	if pump_budget_ms > STREAM_BUDGET_MS * 2.0 or server or not is_inside_tree():
		var f := {"k": k, "state": state, "stage": 0}
		while _walk_stage(f):
			pass
		return
	for f: Dictionary in _walk_q:
		if f.k == k and f.stage == 0:
			return  # not started: it copies the state as it is then
	_walk_q.append({"k": k, "state": state, "stage": 0})

func _walk_step(budget_ms := WALK_STEP_MS):
	if _walk_q.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	while not _walk_q.is_empty():
		if not _walk_stage(_walk_q[0]):
			_walk_q.pop_front()
		if Time.get_ticks_usec() - t0 >= budget_ms * 1000.0:
			break
	PerfTelemetry.add(&"walk_flush", Time.get_ticks_usec() - t0)

# One stage of a flush; false when it is finished (or its tile is gone). The boundary edges (1) and the collider (2)
# are resumable, with one ConcavePolygonShape3D of at most
# WALK_SHAPE_TRIS triangles a call (2): set_faces builds the shape's BVH on the calling thread, 35-50 ms for a whole tile's walks.
const WALK_SHAPE_TRIS := 600
func _walk_stage(f: Dictionary) -> bool:
	var k: Vector2i = f.k
	var state: Dictionary = f.state
	if not is_same(walk_tiles.get(k), state) or not tiles.has(k):
		return false
	var in_play: bool = pump_budget_ms <= STREAM_BUDGET_MS * 2.0
	match f.stage:
		0:
			# Snapshot the face buffer before appending kerbs. Edge slots
			# stay in insertion order, but a later merge may close an edge.
			f.faces = state.tris.duplicate()
			f.edge_count = state.boundary.size()
			f.ei = 0
			f.side_st = SurfaceTool.new()
			f.side_st.begin(Mesh.PRIMITIVE_TRIANGLES)
			f.side_count = 0
			f.stage = 1
		1:
			var boundary: PackedInt32Array = state.boundary
			var faces: PackedVector3Array = f.faces
			f.faces = PackedVector3Array()
			var side_st: SurfaceTool = f.side_st
			var t0 := Time.get_ticks_usec()
			while f.ei < f.edge_count:
				var edge := boundary[f.ei]
				f.ei += 1
				if edge >= 0:
					var a: Vector3 = faces[edge]
					var b: Vector3 = faces[edge - 2 if edge % 3 == 2 else edge + 1]
					if not _falls_sidewalk_park_end(a,b):  # else continuous with the flush authored Falls path, not a kerb across it
						f.side_count += 1
						var da := Vector3(a.x,minf(a.y-0.05,surface_y(Vector2(a.x,a.z))+Y.roads),a.z)
						var db := Vector3(b.x,minf(b.y-0.05,surface_y(Vector2(b.x,b.z))+Y.roads),b.z)
						for v in [a,db,b,a,da,db]:
							faces.append(v)
							side_st.add_vertex(v)
				if in_play and Time.get_ticks_usec() - t0 > WALK_STEP_MS * 1000.0:
					break
			f.faces = faces
			if f.ei >= f.edge_count:
				f.stage = 2
				f.ci = 0
		2:
			var _pe := Time.get_ticks_usec()
			if f.ci == 0 and _district_rings.has("roads"):
				f.faces = _district_filter_faces(f.faces, Transform3D.IDENTITY, "roads")  # b36: the site's absorbed streets
			var faces: PackedVector3Array = f.faces
			var from: int = f.ci
			var to := faces.size() if not in_play else mini(faces.size(), from + WALK_SHAPE_TRIS * 3)
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(faces if from == 0 and to == faces.size() else faces.slice(from, to))
			shape.backface_collision = true
			if from == 0:
				state.collision.shape = shape
			else:  # the tile's walks in several shapes (a body takes any number)
				var cs2 := CollisionShape3D.new()
				cs2.shape = shape
				state.body.add_child(cs2)
			f.ci = to
			PerfTelemetry.add(&"walk_shape", Time.get_ticks_usec() - _pe)
			if to >= faces.size():
				f.stage = 3
		_:
			if f.side_count == 0:
				state.sides.mesh = null
			else:
				f.side_st.generate_normals()
				state.sides.mesh = f.side_st.commit()
			return false
	return true

func _falls_sidewalk_park_end(a: Vector3, b: Vector3) -> bool:
	if falls == null:
		return false
	var mid := Vector2((a.x+b.x)*0.5,(a.z+b.z)*0.5)
	if mid.distance_squared_to(FALLS_SIDEWALK_JOIN) > 3.0*3.0:
		return false
	if _falls_inv == null:
		_falls_inv = falls.affine_inverse()
	var la: Vector3 = _falls_inv*Vector3(a.x,0.0,a.z)
	var lb: Vector3 = _falls_inv*Vector3(b.x,0.0,b.z)
	if absf(la.x+FALLS_HALF.x) > 0.015 or absf(lb.x+FALLS_HALF.x) > 0.015:
		return false
	return absf((a.y+b.y)*0.5-surface_y(mid)-FALLS_WALK_LIFT) < 0.025

# --- tile mesh cache (perf round, Bennett: "later launches load instead of rebuild") ---------------------------------
# The meshes a tile's geometry emitters make (streets, trail, shoulders, river, banks, water, box buildings, painted
# codes: CACHED_EMIT) are saved after its first build to user://cache/tiles/<md5 of the data files, CACHE_VER, the
# game version and tier>/<x>_<y>_<kind>.res plus a <x>_<y>.txt manifest (written last: a tile is cached only once all
# of its meshes are); when it streams in again, on this or a later launch, the manifest's meshes are loaded instead of
# running those emitters. Other data (world.json, footprints, heightmap, code) change the hash; stale sets are
# deleted. Off on servers, headless (the dummy renderer has no mesh data) and with -- --no-tile-cache.
const CACHE_VER := "world2"  # b40 ROBUST: world2 = the arrays format below (world1 .res meshes are deleted with the old sets)
const RAISED_ROADS := preload("res://world/raised_roads.gd")
const FOOT := preload("res://world/foot.gd")
const CACHED_EMIT := ["_ribbon_emit", "_polys_emit", "_boxes_emit", "_foot_emit", "_water_emit", "_marks_emit"]
const CACHE_DATA := [
	"res://world/poinsett_plaza.gd",
	"res://world/textile_mills.gd", "res://assets/v3/mills/mills_manifest.json",
	"res://world/cleveland_play.gd", "res://assets/v3/cleveland_play/cleveland_play_plan.json",
	"res://world/cleveland_crossings.gd", "res://world/richland_creek.gd", "res://world/trail_decks.gd",
	"res://world/nicholtown_center.gd", "res://assets/v3/nicholtown/nicholtown_center.json",
	"res://world/street_canopy.gd", "res://world/arterial_canopy.gd", "res://data/arterial_trees.bin", "res://data/arterial_trees.json", "res://world/street_names.gd", "res://assets/v3/town/street_names.json",
	"res://world/arterial_signals.gd",
	"res://world/tr_signals.gd",
	"res://world/residential.gd", "res://data/content/residential.json",
	"res://world/duke_library.gd",
	"res://world/spinning_yard.gd",
	"res://world/pinehurst.gd",
	"res://world/marquette.gd", "res://world/haywood_stripes.gdshader",
	"res://world/pickwick.gd", "res://world/pickwick.gdshader", "res://world/motor_mile.gd", "res://world/expo_drive.gd", "res://world/memorial_hospital.gd", "res://world/memorial_hospital.gdshader", "res://world/haywood_mall.gd", "res://world/wade_hampton.gd", "res://world/sunrift.gd", "res://world/gather_gvl.gd", "res://world/cu_icar.gd", "res://world/reedy_road_bridges.gd", "res://world/sc_childrens_theatre.gd", "res://world/legacy_park.gd", "res://world/trailblazer_park.gd", "res://world/shoeless_joe_museum.gd", "res://world/mcpherson_park.gd", "res://world/furman_gardens.gd", "res://world/conestee_preserve.gd", "res://world/paris_mountain_park.gd", "res://world/kroc_sports_park.gd", "res://world/gateway_park_tr.gd",
	"res://world/one_city_plaza.gd", "res://world/one_city_plaza.gdshader", "res://world/poinsett_plaza.gdshader", "res://world/poinsett_fronts.gd", "res://world/poinsett_spring.gd", "res://world/spinning_rail.gdshader",
	"res://world/market/charcoal_shade.res", "res://world/market/one_table.res",
	"res://assets/v2/foliage/canopy/willow_oak_limbed_young_lod1.glb", "res://assets/v3/poinsett_boar/porcellino.glb", "res://assets/v3/poinsett_boar/porcellino_far.glb",
	"res://ui/ui_fonts.gd", "res://ui/fonts/fraunces/Fraunces.ttf", "res://ui/fonts/sourcesans3/SourceSans3.ttf",
	"res://world/pendleton.gd", "res://world/pendleton.gdshader",
	"res://world/corridor_buildings.gd", "res://data/corridor_buildings.bin",
	"res://world/arterial_paint.json", "res://world/arterial_section.gd", "res://world/road_spans.gd", "res://world/bridge_sections.gd", "res://data/content/road_spans.json",
	"res://world/laurens_trail.gd",
	"res://world/woodruff_trail.gd",
	"res://world/verdae_trail.gd",
	"res://world/little_creek.gd",
	"res://world/foot.gd",
	"res://world/passerelle.gd", "res://world/market/passerelle.gdshader", "res://world/market/passerelle.res", "res://world/market/passerelle_far.res", "res://world/market/passerelle_solid.res", "res://world/falls_cottage.gd", "res://world/market/falls_cottage.gdshader", "res://world/market/falls_cottage.res", "res://world/market/falls_cottage_far.res", "res://world/market/falls_cottage_solid.res",
	
	"res://world/survivors_park.gd", "res://world/market/survivors_pavilion.res", "res://world/market/survivors_pavilion_far.res", "res://world/market/survivors_park.gdshader",
	"res://world/market/survivors_leap.res", "res://world/market/survivors_leap_far.res",
	
	"res://world/quarry_garden.gd", "res://world/market/quarry_walk.res", "res://world/market/quarry_stone.res", "res://world/market/quarry_water.res", "res://world/market/quarry_borders.res", "res://world/market/quarry_meadow.res", "res://world/market/quarry_azaleas.res", "res://world/market/quarry_collision.res", "res://world/market/quarry_leaf.gdshader", "res://world/market/quarry_water.gdshader", "res://world/market/quarry_stone.gdshader",
	
	"res://world/huguenot.gd", "res://world/market/huguenot.res", "res://world/market/huguenot_far.res", "res://world/market/huguenot_solid.res", "res://world/market/huguenot_walk.res", "res://world/market/huguenot.gdshader",
	
	"res://world/reedy_stage.gd", "res://world/market/reedy_circle.res", "res://world/market/reedy_circle_collision.res", "res://world/market/ironwork.gdshader",
	"res://world/heritage_green.gd","res://world/trail_landings.gd","res://world/market/bike_bay.res","res://world/civic_walks.gd","res://data/content/community_sites.json","res://world/meeting_halls.gd","res://world/tower_drive.gd","res://world/market/civic_flag.res","res://assets/v3/town/civic_beds.res","res://world/market/porch_path.res","res://world/market/porch_garden.res","res://world/mill_village.gd", "res://data/content/mill_village.json", "res://world/landmark_skirts.gd", "res://world/logan_park.gd", "res://world/academy_bridge.gd", "res://world/church_bridge.gd", "res://world/welborn.gd", "res://world/camperdown_plaza.gd", "res://world/camperdown_fronts.gd", "res://world/camperdown_pavers.gdshader", "res://world/camperdown_totems.gdshader", "res://world/civic_mesh.gd", "res://world/west_end.gd", "res://world/west_end_pavers.gdshader", "res://district/district_site.json", "res://world/falls_district.gd", "res://world/linky_walks.gd", "res://world/market/garden_pavers.gdshader", "res://world/market/river_lodge.res", "res://world/market/river_lodge_far.res", "res://world/market/lodge.gdshader", "res://world/market/riverwalk.gdshader","res://world/raised_roads.gd","res://data/unity_landscape.json","res://data/falls_landscape.json","res://data/falls_district.json", "res://data/world.json", "res://data/buildings.bin", "res://data/landmarks.json", "res://data/places.json", "res://data/zoo_boundary.json",
	"res://data/heightmap_4m.bin", "res://data/heightmap_4m.rgba.bin", "res://data/control_4m_regions.webp.bin", "res://data/trees_inventory.bin", "res://data/content/profiles.json", "res://data/content/nb_footprints.json",
	"res://data/path_grade.json", "res://data/walk_twins.json", "res://data/parking_lots.json", "res://data/corridor_parking.json", "res://data/trees_aerial.bin",
	"res://assets/v2/landmarks/hampton_station.glb", "res://assets/v2/landmarks/hampton_station_lod1.glb", "res://assets/v3/heroes/westin_poinsett.glb", "res://assets/v3/heroes/chamber_commerce.glb", "res://assets/v3/heroes/m_judson.glb",
	"res://assets/v3/heroes/courthouse_tower.glb", "res://assets/v3/heroes/city_hall.glb", "res://assets/v3/heroes/main_st_block.glb", "res://world/court_square.gdshader", "res://assets/v3/heroes/poinsett_plaza.glb", "res://data/v3_hero_facades.json", "res://data/december_buildings.json", "res://data/downtown_far.json", "res://data/prepared_city.json", "res://world/far_field.gd", "res://world/hero_massing.gdshader", "res://world/hero_masonry.gdshader", "res://world/downtown_plaza_details.gd", "res://world/road.gdshader", "res://world/world_builder.gd", "res://world/terrain.gd", "res://assets/v3/business_signs/business_signs.json", "res://world/paperclip.gd", "res://world/static_detail_cache.gd", "res://world/canopy.gd", "res://world/canopy.gdshader", "res://world/reedy_field.gd", "res://data/falls_field.bin", "res://world/liberty.gd", "res://world/falls_cascade.gdshader", "res://world/tex_alias.gd", "res://data/terrain_tex.bin", "res://assets/v2/foliage/canopy/shrub_round.glb", "res://assets/v3/falls_core.glb", "res://assets/v2/downtown/downtown_catalog.json", "res://data/railbed.json", "res://data/landmark_bounds.json", "res://data/texture_alias.json", "res://world/deck_clean.gd", "res://world/focus.gd", "res://world/bridge_timber.gdshader", "res://world/unity_trail_bridges.gd", "res://world/falls_brick.gdshader", "res://world/landmark_skirts.gd", "res://world/landmark_signs.gd", "res://world/honor_plaza.gd", "res://world/unity_grounds.gd", "res://assets/v3/unity/honor_plaza.json", "res://assets/v3/unity/unity_grounds.json", "res://world/north_town.gd", "res://assets/v3/north/north_shops.json", "res://world/unity_destination_layout.gd"]
const TIER_FILE := "tier.cfg"  # b40 HITCH2: the set's quality tier (sets of other tiers are kept)
static var hitch2_off := "--hitch2-off" in OS.get_cmdline_user_args()  # b40 HITCH2 A/B: the b40 DECKCPU behaviour
var _cache_dir := ""   # "" = off
var _cache_man := {}   # Vector2i -> [[kind, color, vcol], ...] from the manifests on disk
var _cache_new := {}   # Vector2i -> [[kind, mesh, color, vcol], ...] committed this build, not saved yet
var _save_q := []      # [tile, [[kind, mesh, color, vcol], ...], manifest lines]
var cache_stats := {"loaded": 0, "saved": 0}
func _cache_open(q: String):
	_cache_dir = ""
	_cache_man.clear(); _cache_new.clear(); _save_q.clear()
	cache_stats.erase("signature")
	if server or OS.has_feature("web") or (DisplayServer.get_name() == "headless" and not OS.has_environment("SRS_TILE_CACHE")) or "--no-tile-cache" in OS.get_cmdline_user_args():
		return
	var sig := "%s|%s|%s|%.2f" % [CACHE_VER, ProjectSettings.get_setting("application/config/version", ""), q, density]
	var data_sig := "%s|%s" % [CACHE_VER, ProjectSettings.get_setting("application/config/version", "")]
	var hash_began := Time.get_ticks_usec()
	# This handle can only be adopted from this World script's completed
	# preparation. Cancellation discards it; Story and ordinary builds hash
	# normally. The ground consumes the handle later in this same build().
	var suffix: String = _prepared_ground.get("tile_cache_signature_suffix", "") if prepared_boot else ""
	var prepared_hash := not suffix.is_empty()
	if not prepared_hash: suffix = _tile_cache_data_suffix()
	sig += suffix
	data_sig += suffix
	cache_stats.signature = {"prepared": prepared_hash, "files": CACHE_DATA.size(),
		"hash_ms": (Time.get_ticks_usec() - hash_began) / 1000.0,
		"worker_hash_ms": _prepared_ground.get("tile_cache_hash_ms", 0.0) if prepared_hash else 0.0}
	var mark := "%s\n%s" % [q, data_sig.md5_text()]
	var root := "user://cache/tiles"
	var dir := root.path_join(sig.md5_text())
	DirAccess.make_dir_recursive_absolute(dir)
	# b40 HITCH2: one set per quality tier. Every launch used to delete every other set, so switching tier (or the Deck
	# bench's Ultra runs before its Low runs) threw the other tier's tiles away and its next launch built them all from
	# data again. Now a set records its tier and data signature (TIER_FILE); another tier's set made from the same data,
	# code and version is kept, everything else (stale or unmarked) is removed as before.
	var tier_file := dir.path_join(TIER_FILE)
	if not FileAccess.file_exists(tier_file):
		var tf := FileAccess.open(tier_file, FileAccess.WRITE)
		if tf: tf.store_string(mark)
	var d := DirAccess.open(root)
	if d:  # older sets (other data or code; other tiers too with -- --hitch2-off): removed
		for sub in d.get_directories():
			if root.path_join(sub) != dir and sub.length() == 32:
				var other := root.path_join(sub).path_join(TIER_FILE)
				if not hitch2_off and FileAccess.file_exists(other):
					var om := FileAccess.get_file_as_string(other).split("\n")
					if om.size() == 2 and om[0] != q and om[1] == mark.get_slice("\n", 1):
						continue  # another tier's set of this data and build: kept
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

static func _tile_cache_data_suffix() -> String:
	var suffix := ""
	for path in CACHE_DATA:
		suffix += "|" + (FileAccess.get_md5(path) if FileAccess.file_exists(path) else "-")
	return suffix

# A tile's cached meshes are loaded on a worker (threaded ResourceLoader requests, _cache_prefetch as the tile is next
# in the queue); the pump only attaches them, one per item. A street mesh's raised-walk state comes with it (its
# "walk_tris" meta: the triangles _sidewalk_collect would scan), rebuilt into rows on a worker. Loading screens and
# checks (_cm_sync, or no pump) load synchronously as before.
# b40 ROBUST: a cached mesh is its surface arrays (+ the street mesh's walk_tris), store_var'd into a zstd file, not a .res
# ArrayMesh: ResourceSaver had to read the mesh back from the GPU and compress it on the main thread (the 18-195 ms
# "cache save" hitches on first plays and after every update). Now the arrays are kept from the commit (meta SRS_ARRAYS,
# dropped once queued) and written by a worker; a load reads and builds the ArrayMesh on a worker too.
var _cache_pf := {}  # path -> [task id, out Array] while requested and not yet taken
const SRS_ARRAYS := &"srs_arrays"
const WALK_TRIS := &"walk_tris"
# A building piece's triangles, kept for its collider. Mesh.create_trimesh_shape() makes the graphics card hand the mesh
# back, and the ride stands still for a frame (16 to 25 ms on a Steam Deck, some six times in 45 s, for shapes of 10 to
# a few hundred triangles).
const SOLID_FACES := &"solid_faces"
static func faces_of(arrays: Array) -> PackedVector3Array:  # any thread
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var order = arrays[Mesh.ARRAY_INDEX]
	if not order is PackedInt32Array or order.is_empty(): return points
	var out := PackedVector3Array()
	out.resize(order.size())
	for i in order.size(): out[i] = points[order[i]]
	return out

# The same without the hedges and flower beds along the blocks (foot.gd): one rides through leaves, and nobody is caught behind them.
static func solid_faces(arrays: Array) -> PackedVector3Array:  # any thread
	var faces := faces_of(arrays)
	var part = arrays[Mesh.ARRAY_TEX_UV2]
	if not part is PackedVector2Array or part.is_empty(): return faces
	var order = arrays[Mesh.ARRAY_INDEX]
	var straight: bool = not order is PackedInt32Array or order.is_empty()
	var out := PackedVector3Array()
	out.resize(faces.size())
	var n := 0
	for i in range(0, faces.size() - 2, 3):
		var look: Vector2 = part[i if straight else order[i]]
		var kind := look.x - look.y
		if kind > 1.5 and kind < 3.5: continue
		out[n] = faces[i]; out[n + 1] = faces[i + 1]; out[n + 2] = faces[i + 2]
		n += 3
	out.resize(n)
	return out

func _resource_threads() -> bool:
	return not OS.has_feature("web") and DisplayServer.get_name() != "headless"

func _cache_path(k: Vector2i, l: Array) -> String:
	return _cache_dir.path_join("%d_%d_%s.arr" % [k.x, k.y, l[0]])

static func _cache_read(path: String, keep := false) -> Mesh:  # any thread; keep: with its arrays (_district_wants)
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return null
	var d = f.get_var()
	f.close()
	if not d is Dictionary or not d.get("arrays") is Array:
		return null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, d.arrays)
	if keep: mesh.set_meta(DISTRICT_ARRAYS, d.arrays)
	if path.ends_with("_buildings.arr") or path.contains("_foot+"):
		mesh.set_meta(SOLID_FACES, solid_faces(d.arrays))
	if d.has("walk_tris"):
		mesh.set_meta("walk_tris", d.walk_tris)
	if d.get("raised") is PackedVector3Array:
		mesh.set_meta(RAISED_ROADS.RAISED, d.raised)
	return mesh

static func _cache_read_task(path: String, out: Array, keep: bool):
	out.append(_cache_read(path, keep))

static func _cache_write(path: String, d: Dictionary, out: Array):  # a worker: the file, then OK / FAILED in out
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		out.append(FAILED)
		return
	f.store_var(d)
	f.close()
	out.append(OK if FileAccess.file_exists(path) else FAILED)

func _cache_request(path: String, k := Vector2i.ZERO, keep := false):
	if not _cache_pf.has(path):
		var out := []
		_cache_pf[path] = [WorkerThreadPool.add_task(_cache_read_task.bind(path, out, keep), false, "tile cache load"), out, k]

func _cache_prefetch(k: Vector2i):
	if _cache_dir == "" or _cm_sync or not _resource_threads() or not _cache_man.has(k):
		return
	if _cache_pf.size() > 48:  # prefetched meshes of tiles that left the queue head (replans): dropped once loaded
		var keep := {k: true}
		if not _cur.is_empty(): keep[_cur.k] = true
		for qi in mini(3, _queue.size()): keep[_queue[qi]] = true
		for path in _cache_pf.keys():
			var job: Array = _cache_pf[path]
			if not keep.has(job[2]) and WorkerThreadPool.is_task_completed(job[0]):
				WorkerThreadPool.wait_for_task_completion(job[0])
				_cache_pf.erase(path)
	for l: Array in _cache_man[k]:
		_cache_request(_cache_path(k, l), k, _district_wants(l[0], k))

func _cache_load(k: Vector2i):
	var items := []
	for i in _cache_man[k].size():
		items.append(_cache_mesh.bind(k, i))
	items.append(_cache_done)
	return items

func _cache_done():
	cache_stats.loaded += 1

func _cache_mesh(k: Vector2i, i: int):
	var t0 := Time.get_ticks_usec()
	var l: Array = _cache_man[k][i]
	var path := _cache_path(k, l)
	var mesh: Mesh
	if _in_pump and not _cm_sync and _resource_threads():
		_cache_request(path, k, _district_wants(l[0], k))
		var job: Array = _cache_pf[path]
		if not WorkerThreadPool.is_task_completed(job[0]):
			_cm_wait = true
			return [_cache_mesh.bind(k, i)]
		WorkerThreadPool.wait_for_task_completion(job[0])
		_cache_pf.erase(path)
		mesh = job[1][0] if not job[1].is_empty() else null
		if mesh and String(l[0]).begins_with("streets") and mesh.has_meta("walk_tris"):
			_cm_seq += 1
			var out := []
			_cm_jobs[_cm_seq] = {"kind": "walk", "k": k, "out": out,
				"task": WorkerThreadPool.add_task(_scan_from_tris.bind(mesh.get_meta("walk_tris"), out), false, "walk scan")}
			_cm_wait = true
			return [_cache_attach.bind(_cm_seq, k, l, mesh)]
	else:
		var job = _cache_pf.get(path)
		if job != null and WorkerThreadPool.is_task_completed(job[0]):  # a prefetch that is done: its mesh
			WorkerThreadPool.wait_for_task_completion(job[0])
			_cache_pf.erase(path)
			mesh = job[1][0] if not job[1].is_empty() else null
		else:  # never block the main thread on a worker that builds a mesh (the request stays; _exit_tree waits on it)
			mesh = _cache_read(path)
	if mesh:
		_mesh_node(l[0], k, mesh, l[1], l[2])
	_slow("cache mesh", Time.get_ticks_usec() - t0)

func _cache_attach(id: int, k: Vector2i, l: Array, mesh: Mesh):  # the street mesh, once its walk rows are made
	var j: Dictionary = _cm_jobs.get(id, {})
	if j.is_empty():
		return null
	if not _cm_sync and not WorkerThreadPool.is_task_completed(j.task):
		_cm_wait = true
		return [_cache_attach.bind(id, k, l, mesh)]
	WorkerThreadPool.wait_for_task_completion(j.task)
	_cm_jobs.erase(id)
	_walk_split = _in_pump and not _cm_sync and not PerfTelemetry.deckcpu_off
	_mesh_node(l[0], k, mesh, l[1], l[2], j.out[0])
	_walk_split = false
	if mesh.has_meta(WALK_TRIS): mesh.remove_meta(WALK_TRIS)
	if _walk_split_rows.is_empty():
		return null
	var rows: Array = _walk_split_rows
	_walk_split_rows = []
	return [_walk_merge.bind(k, walk_tiles.get(k), rows, 0, false)]

# b40 DECKCPU: a cached street mesh's raised-walk rows join the tile's face / edge tables over pump items of at most
# WALK_MERGE_MS (one merge was 10-25 ms on the Deck: the most common streaming hitch left on a warm cache); the collider
# flush is scheduled once, after the last row, as _sidewalk_collect does.
const WALK_MERGE_MS := 1.5
var _walk_split := false      # _cache_attach: _sidewalk_collect hands its rows back (_walk_split_rows) instead of merging
var _walk_split_rows := []
func _walk_merge(k: Vector2i, state, rows: Array, i: int, changed: bool):
	if state == null or not is_same(walk_tiles.get(k), state) or not tiles.has(k):
		_free_data.append(rows)
		return null  # the tile was freed meanwhile
	var faces: Dictionary = state.faces
	var edges: Dictionary = state.edges
	var points: Dictionary = state.points
	var tris: PackedVector3Array = state.tris
	var boundary: PackedInt32Array = state.boundary
	var t0 := Time.get_ticks_usec()
	while i < rows.size():
		if _walk_add_row(rows[i], points, faces, edges, tris, boundary):
			changed = true
		i += 1
		if (i & 63) == 0 and Time.get_ticks_usec() - t0 > WALK_MERGE_MS * 1000.0:
			break
	if i < rows.size():
		return [_walk_merge.bind(k, state, rows, i, changed)]
	_free_data.append(rows)
	if changed and not state.scheduled:
		state.scheduled = true
		call_deferred("_sidewalk_flush", k)
	return null

# A tile's items to run: its deferred emitters, the cached ones replaced by one load when its meshes are on disk.
func _tile_items(k: Vector2i) -> Array:
	if _cache_dir == "" or not _cache_man.has(k):
		var surfaces := []
		var instances := []
		var details := []
		for item: Callable in _later[k]:
			if item.get_method() in ["_ribbon_emit", "_polys_emit", "_water_emit", "_marks_emit"]:
				surfaces.append(item)
			elif item.get_method() == "_mms_emit": instances.append(item)
			else: details.append(item)
		# Upload the ground before trees, furniture and building decoration.
		surfaces.append(_tile_surface_commit.bind(k))
		surfaces.append_array(instances)
		surfaces.append_array(details)
		return surfaces
	var out := [_cache_load.bind(k)]
	for f: Callable in _later[k]:
		if f.get_method() == "_mms_emit": out.append(f)
	for f: Callable in _later[k]:
		if f.get_method() not in CACHED_EMIT and f.get_method() != "_mms_emit":
			out.append(f)
	return out

func _tile_surface_commit(k: Vector2i) -> Array:
	_walk_cell_memo.clear()
	if _cm_sync:
		_commit(k)
		return []
	var out := []
	for key in sts.keys():
		if sts[key][4] == k: out.append(_cm_item.bind(_cm_new(key)))
	return out

func _cache_queue(k: Vector2i):  # a tile finished its first build: its meshes to save
	if _cache_dir == "" or _cache_man.has(k):
		return
	var meshes: Array = _cache_new.get(k, [])
	_cache_new.erase(k)
	if not meshes.has(null):
		_save_q.append([k, meshes, []])

var _save_job := []  # [task id, out Array, manifest line] of the mesh a worker is writing
func _cache_step():  # one mesh at a time, on a worker; the manifest once the tile's last mesh is written
	if _save_q.is_empty():
		return
	var q: Array = _save_q[0]
	var k: Vector2i = q[0]
	if not _save_job.is_empty():
		if not WorkerThreadPool.is_task_completed(_save_job[0]):
			return
		WorkerThreadPool.wait_for_task_completion(_save_job[0])
		if not _save_job[1].is_empty() and _save_job[1][0] == OK:
			if q[2] != null:
				q[2].append(_save_job[2])
		else:
			q[1].clear()
			q[2] = null  # a failed save: no manifest (the tile builds from data next time)
		_save_job = []
	if not q[1].is_empty():
		var e: Array = q[1].pop_back()
		var t0 := Time.get_ticks_usec()
		var d := {"v": 2, "arrays": e[1]}
		if e.size() > 4 and e[4] != null:
			d.walk_tris = e[4]
		if e.size() > 5 and e[5] != null:
			d.raised = e[5]  # b40 HITCH2: raised_roads' faces (a cached street builds only the shape)
		var out := []
		var path := _cache_dir.path_join("%d_%d_%s.arr" % [k.x, k.y, e[0]])
		_save_job = [WorkerThreadPool.add_task(_cache_write.bind(path, d, out), false, "tile cache save"), out,
			"%s|%s|%s" % [e[0], e[2].to_html(true), "1" if e[3] else "0"]]
		_slow("cache save " + e[0], Time.get_ticks_usec() - t0)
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
	if _collide_t < 1.0 and not _collide_more:  # _collide_more: trimesh tiles still waiting, one more per tick
		return
	_collide_t = 0.0
	PerfTelemetry.span_begin(&"colliders")
	update_colliders(get_tree().get_nodes_in_group("collide_focus").map(func(n): return n.global_position), true)
	PerfTelemetry.span_end(&"colliders")

var _collide_more := false
# spread: at most one tile's trimesh shapes are built per call (the physics tick), the rest on the next ticks
func update_colliders(focus: Array, spread := false):
	var on := 0
	var built_trimesh := false
	_collide_more = false
	for k: Vector2i in tile_bodies:
		var r := Rect2(Vector2(k) * TILE, Vector2.ONE * TILE)
		var near := false
		for f: Vector3 in focus:
			var p := Vector2(f.x, f.z)
			near = near or p.distance_to(p.clamp(r.position, r.end)) < COLLIDE_RANGE
		var b: StaticBody3D = tile_bodies[k]
		if near and (b.get_parent() == null or b.has_meta("late")):
			b.remove_meta("late")
			var need := false
			for cs in b.get_children():
				need = need or (cs.has_meta("trimesh") and cs.shape == null)
			if need and spread:
				if built_trimesh:
					_collide_more = true
					if b.get_parent() != null: b.set_meta("late", true)
					on += 1
					continue
				built_trimesh = true
			var tt := Time.get_ticks_usec()
			for cs in b.get_children():  # box buildings: their trimesh only while near a rider (memory, mobile tier)
				if cs.has_meta("trimesh") and cs.shape == null:
					var faces = cs.get_meta("faces") if cs.has_meta("faces") else null
					cs.shape = _solid_of(cs.get_meta("trimesh"), cs.has_meta("building"), faces)
			if need:
				PerfTelemetry.add(&"trimesh", Time.get_ticks_usec() - tt)
			if b.get_parent() == null: _tile(k).add_child(b)
		elif not near and b.get_parent() != null:
			b.get_parent().remove_child(b)
			for cs in b.get_children():
				if cs.has_meta("trimesh"):
					cs.shape = null
		on += int(near)
	stats.collider_tiles_on = on
	if not server and not dt_grid.is_empty():
		var walls = get_node_or_null("SurveyWalls")
		if walls == null:
			walls = SURVEY_WALLS.new()
			walls.name = "SurveyWalls"
			add_child(walls)
		walls.sync_focus(self, focus)

func _exit_tree():
	if _static_detail: _static_detail.finish_read()
	for task: int in _bc_tasks:
		if task>=0: WorkerThreadPool.wait_for_task_completion(task)
	_bc_tasks=[-1,-1]
	if not _save_job.is_empty():  # b40: the tile cache's worker write / reads
		WorkerThreadPool.wait_for_task_completion(_save_job[0])
		_save_job = []
	for path in _cache_pf:
		if _cache_pf[path] is Array:
			WorkerThreadPool.wait_for_task_completion(_cache_pf[path][0])
	_cache_pf.clear()
	for p in _pre_inst:
		LoadGate.wait(_pre_inst[p][0])
		for n: Node in _pre_inst[p][1]:
			n.free()
	_pre_inst.clear()
	if far_field:
		far_field.wait_all()
	for j: Dictionary in _cm_jobs.values() + _cm_orphans:  # every WorkerThreadPool task is waited on before the node goes
		if j.task >= 0:
			WorkerThreadPool.wait_for_task_completion(j.task)
	_cm_jobs.clear()
	_cm_orphans.clear()
	for t in _free_tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	_free_tasks.clear()
	for b in tile_bodies.values():
		if b.get_parent() == null:
			b.free()

var _lm_inv := []  # lm_rects' inverse transforms (per footprint)
var _lm_disc := []  # [centre xz, radius] of each lm_rects rect (world), a cheap reject
func _under_landmark(p: Vector2) -> bool:
	for footprint in dt_authored_footprints:
		if Geometry2D.is_point_in_polygon(p,footprint): return true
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
# b37: Peace Center landmark-local spots (m) where scattered street trees hid the hall lettering (tools/probe_b37_peace_trees.gd)
var _peace_plaza_inv := Transform3D()
func _in_peace_plaza(p: Vector2) -> bool:  # landmark-local plaza slab (landmark_skirts SPECS peace_center rect), world p
	if _peace_plaza_inv == Transform3D(): return false
	var l: Vector3 = _peace_plaza_inv * Vector3(p.x, 0.0, p.y)
	if absf(l.x)>=37. or l.z>=35.: return false
	# The two mapped branches crossing the monument on the Main Street
	# side stop in the grass just outside the plaza. Keep the through walk.
	return l.z > -35. or (l.x > -24. and l.x < 4. and l.z > -41.6)
const PEACE_SIGN_CLEAR := [Vector2(1.3, -39.3), Vector2(11.9, -39.4), Vector2(5.0, -55.6), Vector2(0.2, -59.2), Vector2(3.9, -59.4)]
var lm_keep := []    # PackedVector2Array world rings
var _district_keep := PackedVector2Array()  # b39 fixup: the Conference District ring in lm_keep (scatter only, not parked cars)
var _keep_grid := {} # Vector2i (GCELL) -> [ring]
var _keep_pages := {}
var _keep_ids := PackedInt32Array([0])
var _keep_pts := PackedVector2Array()
var _keep_off := PackedInt32Array([0])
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

func _keep_rings(cell: Vector2i) -> Array:
	var out: Array = []
	if not _keep_pages.is_empty():
		var at := _page_at(_keep_pages, _keep_ids, cell)
		for j in _keep_ids[at]:
			var ri := _keep_ids[at + 1 + j]
			out.append(_keep_pts.slice(_keep_off[ri], _keep_off[ri + 1]))
	var extra: Array = _keep_grid.get(cell, [])
	if not extra.is_empty():
		out.append_array(extra)
	return out

func _in_keep(p: Vector2, skip := PackedVector2Array()) -> bool:
	# b36: nothing grows under S Main St's arch (a canopy would poke through the vault); trees, props, benches keep out
	if terrain and terrain.s_main_in_arch(p, 3.0, 26.0): return true
	var cell := _gcell(p)
	if not _keep_pages.is_empty():
		var at := _page_at(_keep_pages, _keep_ids, cell)
		for j in _keep_ids[at]:
			var ri := _keep_ids[at + 1 + j]
			var ring := _keep_pts.slice(_keep_off[ri], _keep_off[ri + 1])
			if not skip.is_empty() and ring.size() == skip.size() and ring == skip:
				continue
			if Geometry2D.is_point_in_polygon(p, ring):
				return true
	for ring in _keep_grid.get(cell, []):
		if not skip.is_empty() and ring.size() == skip.size() and ring == skip:
			continue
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
var _kit_fit_grid := {}  # accepted home footprints, including porches and roof bounds
func _kit_home_poly(id: String, xf: Transform3D, fallback: Vector3) -> PackedVector2Array:
	var points := PackedVector2Array()
	var bounds: Array = kit_bounds.get(id, [])
	if house_catalog.has(id): bounds = [house_catalog[id].visual_bounds_godot_m]
	if bounds.is_empty(): bounds = [[[-fallback.x*.5,0,-fallback.z*.5],[fallback.x*.5,fallback.y,fallback.z*.5]]]
	for bb in bounds:
		for x in [float(bb[0][0]),float(bb[1][0])]:
			for z in [float(bb[0][2]),float(bb[1][2])]:
				var q := xf * Vector3(x,0,z)
				points.append(Vector2(q.x,q.z))
	return Geometry2D.convex_hull(points)
func _kit(id: String, xf: Transform3D, box: Vector3, screened := PackedVector2Array()):
	if id.begins_with("house"):
		var cell := _cell(Vector2(xf.origin.x,xf.origin.z))
		var nearby := []
		# Supplemental homes have already checked their exact, final roof
		# against the building and keep grids. Do not move their fitted stairs.
		if screened.is_empty():
			for x in range(cell.x-2,cell.x+3):
				for z in range(cell.y-2,cell.y+3): nearby.append_array(_kit_fit_grid.get(Vector2i(x,z),[]))
		for previous in nearby:
			if previous[0].distance_to(Vector2(xf.origin.x,xf.origin.z))<1.0:
				stats.house_duplicates_removed=stats.get("house_duplicates_removed",0)+1
				return
		var original := xf.basis
		var polygon := _kit_home_poly(id,xf,box) if screened.is_empty() else screened
		for attempt in 6:
			var overlaps := false
			for previous in nearby:
				for intersection in Geometry2D.intersect_polygons(polygon,previous[1]):
					if _area(intersection)>.25: overlaps=true; break
				if overlaps: break
			if not overlaps: break
			if attempt==5:
				stats.house_overlapping_lots_removed=stats.get("house_overlapping_lots_removed",0)+1
				return  # duplicate/overlapping survey lots must not produce miniature houses
			xf.basis=original.scaled_local(Vector3(pow(.9,attempt+1),1,pow(.9,attempt+1)))
			polygon=_kit_home_poly(id,xf,box)
			stats.house_clearance_adjustments=stats.get("house_clearance_adjustments",0)+1
		if screened.is_empty() and house_catalog.has(id):
			xf = preload("res://world/residential.gd").fit_steps(self, xf, house_catalog[id])
		_kit_fit_grid.get_or_add(cell,[]).append([Vector2(xf.origin.x,xf.origin.z),polygon])
		# Aerial canopy points may lie beyond the original parcel after
		# porch/road clearance nudged or rotated a kit. Test final roof
		# extents as well, without interfering with neighboring lot fits.
		var roof:=Rect2(polygon[0],Vector2.ZERO)
		for q in polygon: roof=roof.expand(q)
		var lo:=_gcell(roof.position)
		var hi:=_gcell(roof.end)
		for x in range(lo.x,hi.x+1):
			for y in range(lo.y,hi.y+1):
				_keep_grid.get_or_add(Vector2i(x,y),[]).append(polygon)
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
	if id == "rectangular_gazebo":
		for x in [-1.85,1.85]:
			for z in [-2.85,0.0,2.85]:
				var post := BoxShape3D.new()
				post.size = Vector3(.18,2.8,.18)
				var post_xf := Transform3D(Basis(),Vector3(x,1.45,z))
				_kit_boxes[id].append([post,post_xf])
				_collide(post,xf*post_xf)
		return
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
# One group of survey footprints at the mill, the pavilion and the
# combined theatre block. Retain the exclusions for props and greenery.
static func _peace_shell(c: Vector2) -> bool:
	if c.x < -123. or c.x > -54. or c.y < -301. or c.y > -231.: return false
	for p:Vector2 in [Vector2(-89.19,-269.91),Vector2(-119.89,-278.5),Vector2(-118.4,-297.4),
			Vector2(-101.3,-235.3),Vector2(-56.,-233.89)]:
		if c.distance_squared_to(p)<1.: return true
	return false

func _mills(blds: PackedInt32Array, lms: Array) -> PackedInt32Array:  # footprint indices in, those left out
	if not ResourceLoader.exists(_bld("mill_wing_24m")):
		return blds
	var used := {}
	var near := {}  # Vector2i (400 m, by first point) -> footprint indices: each mill reads the 3 x 3 cells round it
	for i in blds.size():
		near.get_or_add(Vector2i((_fb_first(blds[i]) / 400.0).floor()), []).append(i)
	var authored := TEXTILE_MILLS.authored_ids()
	for lm in lms:
		if not lm.get("mill") or lm.id=="huguenot_mill" or lm.id in authored:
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

func _mill_lot(pts: PackedVector2Array, wings_only := false, add_water_tower := true, add_stack := true) -> int:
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
	var foot := []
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
				foot.append([at, e, Vector2(MILL[id].x, MILL[id].z) * .5, _front_xf(at, n).origin.y])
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
				foot.append([at, e, Vector2(MILL[id].x, MILL[id].z) * .5, _front_xf(at, n).origin.y])
				wings += 1
			u += MILL[id].x
		v -= 12.0
	_foot_kit(foot)
	if wings_only:
		return wings
	if add_stack:
		_kit("mill_smokestack", _front_xf(c + e * (u0 - 3.0) + n * (v0 - 3.0), n), MILL.mill_smokestack)
	if add_water_tower:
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
# Original OSM way for a fitted, repositioned house, keyed by its final
# placement. This map travels with the kits through the build cache.
var house_ways := {}
var _house_spots := {}  # Vector2i (16 m cell) -> [Vector2, alt]
var _street_steps: Array[Array] = []  # [bottom step, forward] until the sidewalk index is ready

# The general scatter pass and lamps use _free_spot, which permits keep rings.
# Retain only the new fitted walks until street furniture has been installed.
var _fitted_walk_grid := {}
var _omitted_litter_trees := PackedInt32Array()
const FITTED_WALK_CLEAR := 1.12  # .807 m of paving plus a .3 m tree trunk
func _reserve_fitted_walk(a: Vector2, b: Vector2):
	var bounds := Rect2(a, Vector2.ZERO).expand(b).grow(FITTED_WALK_CLEAR)
	var lo := _gcell(bounds.position)
	var hi := _gcell(bounds.end)
	var segment := [a, b]
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			_fitted_walk_grid.get_or_add(Vector2i(x,z), []).append(segment)

func _near_fitted_walk(p: Vector2) -> bool:
	for seg in _fitted_walk_grid.get(_gcell(p), []):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p,seg[0],seg[1])) < FITTED_WALK_CLEAR:
			return true
	return false

func _house(bld: Dictionary, pts: PackedVector2Array, fronts: Dictionary, alt: bool) -> bool:
	var c := _centroid(Array(pts))
	var near_mill := mills.any(func(m): return c.distance_to(m) < 500)
	var a := _area(pts)
	var t: String = bld.get("type", "")
	var nbi := int(bld.get("nb", -1))
	if nbi < 0:  # buildings.bin has no neighbourhood index: hand-finished homes first, then any authored profile
		nbi = _nb_home_at(c)
		if nbi < 0:
			nbi = _nb_at(c)
		if nbi >= 0:
			bld["nb"] = nbi
	var prof: Dictionary = nb_profile(nbi)
	if _nb_craft_lot(c) and house_catalog:
		return _nb_house(bld, pts, prof, "HAYNIE-SIRRINE")
	if not prof.is_empty() and house_catalog and nb_polys[nbi].key in NB_HOME_KEYS:
		return _nb_house(bld, pts, prof, nb_polys[nbi].key)
	if _in_any_park(c):  # park shelters and structures stay extruded, never suburban houses
		return false
	var way: String = bld.get("src", "")
	var surveyed_home := t in HOUSE_TYPES and way.begins_with("osm/way/")
	if not (surveyed_home or bld.get("hub") or c.distance_to(_nearest(mills, c)) < 600 or not prof.is_empty()):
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
			# The broader district can have shopfronts and warehouses even
			# where the survey identifies this particular lot as a house.
			if surveyed_home and want in ["mixed_use", "townhouse_row", "storefront", "brick_warehouse"]:
				want = "ranch" if front_w >= 14. and depth < .8 * front_w else "craftsman"
			if want == "mill_cottage" and front_w >= 11.0 and house_catalog.has("house_mill_duplex"):
				want = "mill_duplex"
			var key: String = nb_polys[int(bld.nb)].key
			if key in MIDCENTURY and want in ["ranch", "split_level"] and rng.randf() < 0.5:  # Codex mid-century modules
				want = "brick_ranch_stone" if want == "ranch" else "contemporary_1970s"
			if want in ["townhouse_row", "mixed_use"] and a >= 150:  # Codex townhouse rows / mixed-use blocks
				var long := maxf(front_w, depth)
				var tid := "mixed_use_3f" if want == "mixed_use" else ("townhouse_row_5" if long >= 28.0 else "townhouse_row_3")
				var tbox := Vector3(30 if tid.ends_with("_5") else 18, 10, 12)
				if _has(_bld(tid)) and front_w >= tbox.x * 0.85 and depth >= tbox.z * 0.85 and _kit_lot_clear(_front_xf(c, fdir), tbox, pts):
					_kit(tid, _front_xf(c, fdir), tbox)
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
				var wbox := Vector3(18, 3.8 * int(wid[-2]), 16)
				if front_w >= wbox.x * 0.85 and depth >= wbox.z * 0.85 and _kit_lot_clear(_front_xf(c, fdir), wbox, pts):
					_kit(wid, _front_xf(c, fdir), wbox)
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
				# Shortfields already owns the shopfront. Keep the style and paint
				# draws in sequence, but give _extrude the whole lot to trim.
				var authored := not preload("res://world/north_town.gd").frontage(pts).is_empty()
				var rest: Array = _front(pts, segs, segs, "", authored)
				if authored or _kit_count() > n0:
					var bst := _tkey(c)
					_bcol[bst] = WALLS[rng.randi() % WALLS.size()]
					for poly in rest:
						_extrude(bst, poly, bld.height if bld.height else _sf_floors * 3.3)
					house_counts["storefront_tiled"] = house_counts.get("storefront_tiled", 0) + 1
					return true
			if not house_catalog.has("house_" + want):  # kit not delivered: storefront / warehouse stand-ins
				var sub: String = STYLE_FALLBACK.get(want, "craftsman")
				if not sub.begins_with("house_"):
					var sbox: Vector3 = MILL.get(sub, Vector3(8, 6.4, 10))
					if _has(_bld(sub)) and a >= 60 and front_w >= sbox.x * 0.85 and depth >= sbox.z * 0.85 and _kit_lot_clear(_front_xf(c, fdir), sbox, pts):
						_kit(sub, _front_xf(c, fdir), sbox)
						house_counts["%s->%s" % [want, sub]] = house_counts.get("%s->%s" % [want, sub], 0) + 1
						return true
					if want in ["storefront", "brick_warehouse"]:
						return false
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
				shift = clampf(stairs + float(prof.get("lot_setback_m", 6)) + 3.0 - dr, 0.0, 6.0)
			var pf := _porch_fix(c, fdir, shift, md, pts)  # b40 POLISH2: porch and door zone off the street
			if pf.is_empty():
				continue  # the next style (a shallower porch may fit)
			var xf: Transform3D = pf[0]
			var count_before: int = kits.get(id, []).size()
			_kit(id, xf, Vector3(body.x, md.visual_bounds_godot_m[1][1], body.y))
			if kits.get(id, []).size() <= count_before:
				return true
			xf = kits[id].back()
			if way.begins_with("osm/way/"):
				house_ways[Vector2(xf.origin.x, xf.origin.z)] = way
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
			if not server:
				var stairs_entry: Array = md.markers_godot_m.stairs_entry
				var foot := xf * Vector3(stairs_entry[0], 0., stairs_entry[2])
				var outward := -Vector2(xf.basis.z.x, xf.basis.z.z).normalized()
				var step := Vector2(foot.x, foot.z)
				var approach := step + outward * .35
				var ent: Array = md.markers_godot_m.entrance
				var door := xf * Vector3(ent[0], ent[1], ent[2])
				var landing := Vector2(door.x, door.z) + outward * 1.45
				# Keep the entrance within one foot jump and allow a standing capsule beneath the roof.
				var headroom := INF
				for box in md.collision_bounds_godot_m.values():
					if box[0][1] > 2.:
						headroom = minf(headroom, xf.origin.y + box[0][1] - terrain.height(landing.x, landing.y))
				if (absf(foot.y - terrain.height(step.x, step.y)) <= .38 and headroom >= 1.8
						and door.y - terrain.height(approach.x, approach.y) <= 1.9):
					_street_steps.append([step, outward])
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

func _kit_lot_clear(xf: Transform3D, box: Vector3, own: PackedVector2Array) -> bool:
	for corner in [Vector3(-box.x * 0.5, 0, -box.z * 0.5), Vector3(box.x * 0.5, 0, -box.z * 0.5),
			Vector3(-box.x * 0.5, 0, box.z * 0.5), Vector3(box.x * 0.5, 0, box.z * 0.5)]:
		var q3: Vector3 = xf * corner
		var q := Vector2(q3.x, q3.z)
		if in_carriageway(q) or _on_trail(q):
			return false
		for poly in bld_grid.get(_gcell(q), []):
			if poly.size() == own.size() and poly == own: continue
			if Geometry2D.is_point_in_polygon(q, poly):
				return false
	return true

# b40 POLISH2: the porch stays off the street. Some lots are so shallow that the house kit's porch (and the door trigger in
# front of it) reached over the kerb (50 of 6,884 door zones in a carriageway, tools/check_b40_doors.gd). From the planned
# shift, the kit steps back 0.5 m at a time (up to PORCH_PUSH_MAX) until the stairs and the door zone (lifestyle DOOR_DEPTH)
# are off every carriageway; a step back must not put the body's back half in a carriageway or another building's footprint.
# Returns [xf, extra m], or [] when no step clears it.
const PORCH_PUSH_MAX := 6.0
var porch_stats := {"pushed": 0, "failed": 0}  # (reset by build())
func _porch_fix(c: Vector2, face: Vector2, shift: float, md: Dictionary, own: PackedVector2Array, sc := Vector3.ONE) -> Array:
	var mk: Dictionary = md.get("markers_godot_m", {})
	var ent: Array = mk.get("entrance", [0.0, 0.45, float(md.visual_bounds_godot_m[0][2]) + 3.0])
	var front_z: float = md.visual_bounds_godot_m[0][2]
	var body := Vector2(md.body_footprint_m[0], md.body_footprint_m[1])
	var extra := 0.0
	while extra <= PORCH_PUSH_MAX + 0.01:
		var xf := _front_xf(c - face * (shift + extra), face)
		if sc != Vector3.ONE: xf.basis = xf.basis.scaled_local(sc)
		var d3: Vector3 = xf * Vector3(ent[0], ent[1], ent[2])
		var d := Vector2(d3.x, d3.z)
		var st3: Vector3 = xf * Vector3(ent[0], 0.0, front_z)
		var ok := not in_carriageway(d + face * 0.75) and not in_carriageway(d + face * 1.5) and not in_carriageway(Vector2(st3.x, st3.z)) \
			and not _on_trail(d + face * 0.75) and not _on_trail(Vector2(st3.x, st3.z))
		if ok and extra > 0.0:
			for corner in [Vector3(-body.x / 2, 0, body.y / 2), Vector3(body.x / 2, 0, body.y / 2), Vector3(-body.x / 2, 0, 0), Vector3(body.x / 2, 0, 0)]:
				var q3: Vector3 = xf * corner
				var q := Vector2(q3.x, q3.z)
				if in_carriageway(q) or _on_trail(q):
					ok = false
					break
				for poly in bld_grid.get(_gcell(q), []):
					if poly.size() == own.size() and poly == own: continue
					if Geometry2D.is_point_in_polygon(q, poly):
						ok = false
						break
				if not ok: break
		if ok:
			if extra > 0.0: porch_stats.pushed += 1
			return [xf, extra]
		extra += 0.5
	porch_stats.failed += 1
	return []

# --- neighbourhood homes: Haynie-Sirrine and Alta Vista, finished by hand (nb-homes agent, build 3) -----------------------
# buildings.bin carries no neighbourhood index (nb = -1 everywhere), so these two resolve theirs from the places.json
# polygons; every home footprint inside them gets a kit fitted to ITS rectangle (min-area bounding box: the house faces
# the footprint side that looks at the street, no longer just the road normal), a lot front, a driveway; the city
# model's massing under a home is dropped (dt_skip) so the house stands instead of a white block; footprints the
# shipped buildings.json lacks (data/content/nb_footprints.json, county layer) are added by _nb_extras.
const NB_HOME_KEYS = ["HAYNIE-SIRRINE", "ALTA VISTA"]
const NB_HOME_TYPES = ["house", "residential", "detached", "semidetached_house", "terrace", "yes", "apartments", "bungalow"]
const NB_HOME_ORDER = {  # style fall-backs, best first (each must be a house_catalog module)
	"RIVERSIDE": ["mill_cottage","shotgun","craftsman","mill_duplex","ranch"],
	"HAYNIE-SIRRINE": ["mill_cottage", "craftsman", "shotgun", "mill_duplex", "ranch"],
	"ALTA VISTA": ["colonial", "tudor_cottage", "cape_cod", "craftsman", "foursquare", "ranch"]}
const NB_DRIVEWAY_P = {"HAYNIE-SIRRINE": 0.35, "ALTA VISTA": 0.75}
# Bennett 2026-09-29: every house on McHan St and Seawright (Ln) is a two-storey Craftsman bungalow
# (assets-src/build_craftsman_bungalows.py: house_craftsman_bungalow_{a,b,c}[_alt]). Street centre lines from world.json.
const NB_CRAFT_STREETS = [
	[Vector2(-203.8, 883.9), Vector2(-209.9, 884.9), Vector2(-355.1, 908.6), Vector2(-358.9, 908.9), Vector2(-365.4, 909.5)],  # McHan Street
	[Vector2(-367.8, 896.8), Vector2(-365.4, 909.5), Vector2(-358.2, 950.7), Vector2(-357.1, 956.9)]]  # Seawright Lane
const NB_CRAFT_REACH := 45.0  # m from the street line to a lot centre
var nb_home_log := {}   # neighbourhood key -> {homes, sheds, reclaimed, extras, skipped}

func _nb_log(key: String, what: String, n := 1):
	var d: Dictionary = nb_home_log.get_or_add(key, {})
	d[what] = d.get(what, 0) + n

func _nb_home_at(p: Vector2) -> int:  # index of the Haynie-Sirrine / Alta Vista polygon holding p, else -1 (polygons overlap Augusta Road)
	_nb_at(p)  # builds _nb_grid
	for e in _nb_grid.get(Vector2i(floori(p.x / 256), floori(p.y / 256)), []):
		if nb_polys[e[0]].key in NB_HOME_KEYS and Geometry2D.is_point_in_polygon(p, e[1]):
			return e[0]
	return -1

# Min-area bounding rectangle of a footprint: {c: centre, u: unit edge dir, a: extent along u, b: extent along u.orthogonal()}.
func _nb_rect(pts: PackedVector2Array) -> Dictionary:
	var best := {}
	var best_area := INF
	for i in pts.size():
		var e := pts[(i + 1) % pts.size()] - pts[i]
		if e.length() < 0.3:
			continue
		var u := e.normalized()
		var v := u.orthogonal()
		var u0 := INF; var u1 := -INF; var v0 := INF; var v1 := -INF
		for p in pts:
			u0 = minf(u0, p.dot(u)); u1 = maxf(u1, p.dot(u))
			v0 = minf(v0, p.dot(v)); v1 = maxf(v1, p.dot(v))
		if (u1 - u0) * (v1 - v0) < best_area:
			best_area = (u1 - u0) * (v1 - v0)
			best = {"c": u * ((u0 + u1) / 2.0) + v * ((v0 + v1) / 2.0), "u": u, "a": u1 - u0, "b": v1 - v0}
	if best.is_empty():
		var c := _centroid(pts)
		best = {"c": c, "u": Vector2.RIGHT, "a": 8.0, "b": 8.0}
	return best

# The catalog style for a lot: the profile's seeded style when it fits the rectangle, else the closest fit among the
# neighbourhood's own styles (score = log ratios of body to lot width / depth; overshoot beyond the lot is not allowed).
# McHan / Seawright: the lot's front street is one of the Craftsman streets (nearest road to c, within reach)?
func _nb_craft_lot(c: Vector2) -> bool:
	var best := INF
	for line in NB_CRAFT_STREETS:
		for i in line.size() - 1:
			best = minf(best, c.distance_to(Geometry2D.get_closest_point_to_segment(c, line[i], line[i + 1])))
	return best <= NB_CRAFT_REACH

# The Craftsman variant for a lot (a: front gable, b: side gable + dormer, c: narrow front gable), the seeded pick first,
# else the best fit; a lot smaller than every variant still gets the narrowest one (the street is uniformly Craftsman).
func _nb_craft_style(seed: int, front_w: float, depth: float, area: float) -> String:
	var order: Array = [["a", "a", "b", "c"], ["b", "a", "c", "a"], ["c", "b", "a", "a"], ["a", "c", "a", "b"]][absi(seed) % 4]
	var best := ""
	var best_s := INF
	for v: String in order:
		var md: Dictionary = house_catalog.get("house_craftsman_bungalow_" + v, {})
		if md.is_empty():
			continue
		var bw: float = md.body_footprint_m[0]
		var bd: float = md.body_footprint_m[1]
		var sc := absf(log(bw / maxf(front_w, 1.0))) + absf(log(bd / maxf(depth, 1.0)))
		if area >= 0.5 * bw * bd and bw <= front_w * 1.3 + 1.0 and bd <= depth * 1.4 + 2.0:
			return "craftsman_bungalow_" + v
		if sc < best_s:
			best_s = sc
			best = v
	return "" if best == "" else "craftsman_bungalow_" + ("c" if area < 0.5 * 7.4 * 9.2 else best)

func _nb_style(key: String, prof: Dictionary, seed: int, front_w: float, depth: float, area: float, semi: bool, craft := "") -> String:
	if craft != "":
		return craft
	var want := _profile_style(prof, seed)
	if key == "HAYNIE-SIRRINE" and house_catalog.has("house_mill_duplex") and (semi or (want == "mill_cottage" and front_w >= 11.0)):
		want = "mill_duplex"
	var order: Array = [want]
	order.append_array(NB_HOME_ORDER[key])
	var best := ""
	var best_s := INF
	for s: String in order:
		var md: Dictionary = house_catalog.get("house_" + s, {})
		if md.is_empty():
			continue
		var bw: float = md.body_footprint_m[0]
		var bd: float = md.body_footprint_m[1]
		if area < 0.4 * bw * bd or area > 3.2 * bw * bd or bw > front_w * 1.35 + 1.0 or bd > depth * 1.5 + 2.0:
			continue
		var sc := absf(log(bw / maxf(front_w, 1.0))) + absf(log(bd / maxf(depth, 1.0))) + (0.0 if s == want else 0.35)
		if sc < best_s:
			best_s = sc
			best = s
		if s == want and sc < 0.75:
			return s
	if best != "":
		return best
	return "mill_cottage" if key == "HAYNIE-SIRRINE" and house_catalog.has("house_mill_cottage") else str(NB_HOME_ORDER[key][0])

# One home footprint -> house kit (or an outbuilding box). Returns false when the footprint is not a home.
func _nb_house(bld: Dictionary, pts: PackedVector2Array, prof: Dictionary, key: String) -> bool:
	var a := _area(pts)
	var t: String = bld.get("type", "")
	if not (t in NB_HOME_TYPES) or a < 12.0 or a > 340.0 or (t == "apartments" and a > 240.0):
		return false
	var rc := _nb_rect(pts)
	var c: Vector2 = rc.c
	if a < 40.0:  # sheds remain small; the structure next to 4 McHan is an open gazebo
		if c.distance_to(Vector2(-317.1,921.2)) < 24.0:
			_kit("rectangular_gazebo", _front_xf(c, Vector2(0,-1)), Vector3(4,3,6))
			return true
		var h: float = clampf(float(bld.height) if bld.get("height") else 2.7, 2.4, 3.4)
		var st := _tkey(c)
		_bcol[st] = WALLS[int(bld.h0) % WALLS.size()].darkened(0.1)
		_extrude(st, pts, h)
		_nb_log(key, "sheds")
		return true
	var road := _road_dir(c)
	var u: Vector2 = rc.u
	var face := u
	for cand in [u, -u, u.orthogonal(), -u.orthogonal()]:
		if cand.dot(road) > face.dot(road):
			face = cand
	var along_face := absf(face.dot(u)) > 0.7
	for pk in parks_zones:  # a footprint inside a park is its pavilion, not a house
		if _in_park(pk, c):
			if a > 140.0:
				return false
			_placeholder("picnic_shelter", _facing_xf(c, face), Vector3(6, 3, 10), Color.WHITE, "")
			_nb_log(key, "park_pavilions")
			return true
	var front_w: float = rc.b if along_face else rc.a
	var depth: float = rc.a if along_face else rc.b
	var craft := _nb_craft_style(int(bld.h0), front_w, depth, a) if key == "HAYNIE-SIRRINE" and _nb_craft_lot(c) else ""
	var style := _nb_style(key, prof, int(bld.h0), front_w, depth, a, t == "semidetached_house" or t == "terrace" or t == "apartments", craft)
	var md: Dictionary = house_catalog.get("house_" + style, {})
	if md.is_empty():
		return false
	var body := Vector2(md.body_footprint_m[0], md.body_footprint_m[1])
	var k := Vector2i((c / 16.0).floor())
	var nb = null
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for e in _house_spots.get(k + Vector2i(dx, dz), []):
				if nb == null or e[0].distance_to(c) < nb[0].distance_to(c):
					nb = e
	var use_alt: bool = (not nb[1]) if nb != null and nb[0].distance_to(c) < 30.0 else (int(bld.h0) % 2 == 0)
	var id: String = "house_" + style + ("_alt" if use_alt and house_catalog.has("house_%s_alt" % style) else "")
	var stairs: float = -md.visual_bounds_godot_m[0][2]  # reach of the stairs in front of the body centre
	var dr := _road_dist(c)
	var shift := clampf(maxf(stairs - depth / 2.0 - 1.0, stairs + 5.5 - dr), 0.0, 4.5)  # porch stays out of the street
	var nsc := Vector3(minf(1.0, front_w * 0.94 / body.x), 1.0, minf(1.0, depth * 0.94 / body.y))
	var pf := _porch_fix(c, face, shift, md, pts, nsc)  # b40 POLISH2: porch and door zone off the street
	var xf: Transform3D
	if pf.is_empty():
		xf = _front_xf(c - face * shift, face)
		xf.basis = xf.basis.scaled_local(nsc)
	else:
		xf = pf[0]
	var count_before: int = kits.get(id,[]).size()
	_kit(id, xf, Vector3(body.x, md.visual_bounds_godot_m[1][1], body.y))
	if kits.get(id,[]).size()<=count_before: return true
	# A shrunken kit sits inside the survey lot. Fit fence gaps, steps and
	# porch lights to the actual house rather than its first candidate.
	xf=kits[id].back()
	if key=="RIVERSIDE":
		var actual: Transform3D = kits[id].back()
		var step := actual*Vector3(md.markers_godot_m.stairs_entry[0],0.,-stairs-1.98)
		var at := Vector2(step.x,step.z)
		if not in_carriageway(at,.85) and not _on_trail(at) and not _in_pond(at) and not _in_river_water(at,1.5):
			var foot3:=actual*Vector3(md.markers_godot_m.stairs_entry[0],0.,-stairs+.08)
			var foot:=Vector2(foot3.x,foot3.z)
			var curb:=VILLAGE.curb(self,at,foot.direction_to(at))
			bakery_stops.append([_at(at),bld.street,foot,curb])
			# Include the walk on both sides of the fence and the shallow
			# entry stairs, which lie outside the county footprint.
			var side:Vector2=foot.direction_to(at).orthogonal()*1.31
			_index_poly(PackedVector2Array([foot+side,curb+side,curb-side,foot-side]))
	house_porch.append(xf * Vector3(md.markers_godot_m.light[0], md.markers_godot_m.light[1], md.markers_godot_m.light[2]))
	_house_spots.get_or_add(k, []).append([c, use_alt])
	house_counts[id] = house_counts.get(id, 0) + 1
	nb_house_counts.get_or_add(prof.display_name, {})[style] = nb_house_counts.get(prof.display_name, {}).get(style, 0) + 1
	_nb_log(key, "homes")
	_lot_tree(c, face, prof)
	var lp := prof.duplicate()
	lp["typical_lot_width_m"] = clampf(front_w + 6.0, 10.0, 22.0)
	_lot_front(xf, md, lp, key)
	if rng.randf() < float(NB_DRIVEWAY_P.get(key, 0.3)) and _has("res://assets/v2/props/driveway_pad.glb"):
		var side := 1.0 if int(bld.h0) % 3 != 0 else -1.0
		for j in 3:  # three 3 m pads from the street edge towards the house's flank, each on its own ground height
			var q := xf * Vector3(side * (body.x / 2.0 + 1.9), 0, -(stairs - 0.6) + 3.0 * j + 1.5)
			var g := _at(Vector2(q.x, q.z))
			props.get_or_add("driveway_pad", []).append(Transform3D(xf.basis, Vector3(q.x, g.y + 0.02, q.z)))
	return true

# City-model massing (downtown_catalog) under a home footprint: the small buildings there are dropped so the house stands
# instead; returns false (footprint stays covered) when a big block (> 450 m2) is among them. Called from the footprint filter.
func _nb_reclaim(fp: PackedVector2Array, type: String) -> bool:
	var c := _centroid(fp)
	var nbi := _nb_home_at(c)
	if (nbi < 0 and not _nb_craft_lot(c)) or not (type in NB_HOME_TYPES):
		return false
	var a := _area(fp)
	if a < 12.0 or a > 340.0:
		return false
	var ov := _dt_overlaps(fp)
	for bj in ov:
		if float(dt_list[bj].footprint_area_m2) > 450.0:
			return false
	for bj in ov:
		dt_skip[dt_list[bj].slug] = "nb_home"
	_nb_log(nb_polys[nbi].key if nbi >= 0 else "HAYNIE-SIRRINE", "reclaimed")
	return true

# Home footprints the shipped buildings.json lacks (county layer, assets-src/build_neighborhood_footprints.py): placed
# here, before the mills, as the normal pass would have. A footprint whose centroid already lies in an indexed building
# is skipped (another data build may have brought the county layer in).
func _nb_extras():
	var f := "res://data/content/nb_footprints.json"
	if house_catalog.is_empty():
		_load_catalogs()  # (the footprint filter runs before _buildings loads them)
	if not FileAccess.file_exists(f) or house_catalog.is_empty():
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(f))
	if not data is Dictionary:
		return
	var pending := []
	for key in data:
		for e in data[key]:
			var pts := PackedVector2Array()
			for q in e.p:
				pts.append(Vector2(q[0], q[1]))
			var c := _centroid(pts)
			var nbi := _nb_home_at(c)
			if nbi < 0 or nb_polys[nbi].key != key:
				continue
			var taken := _under_landmark(c)  # Sirrine Stadium, the Lanneau house: their glbs stand there
			for poly: PackedVector2Array in bld_grid.get(_gcell(c), []):
				if Geometry2D.is_point_in_polygon(c, poly):
					taken = true
					break
			if taken:
				continue
			if _dt_covers(pts) and not _nb_reclaim(pts, "yes"):
				continue
			if SRT_CLEAR > 0.0 and trail_corridor_hit(pts, SRT_CLEAR):
				srt_bld_removed.append(c)  # b40: a neighbourhood extra on the trail
				srt_bld_info.append("nb_extra")
				continue
			var bld := {"pts": pts, "h0": hash([pts[0].x, pts[0].y]), "type": "yes", "hub": true, "height": e.get("h"), "levels": null, "nb": nbi}
			_index_poly(pts)
			pending.append([bld,key,c])
	# Yard trees must also clear houses on parcels later in the file.
	for row in pending:
		var bld: Dictionary = row[0]
		var pts: PackedVector2Array = bld.pts
		var key: String = row[1]
		var c: Vector2 = row[2]
		if _house(bld, pts, {}, false):
			bld_spots.append(pts[0] + (pts[0] - c).normalized() * 2.0)
			_nb_log(key, "extras")
		else:  # too big for a house (estate, apartments, hall): the plain massing box at the county height
			var st := _tkey(c)
			_bcol[st] = WALLS[int(bld.h0) % WALLS.size()]
			_extrude(st, pts, clampf(float(bld.height) if bld.get("height") else 7.0, 4.0, 14.0))
			_nb_log(key, "boxed")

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
				# Share each immutable polygon across cells. Rebuild this derived
				# grid on demand because Variant serialization loses the sharing.
				var entry := [i, PackedVector2Array(ring.map(_v2))]
				for gx in range(floori(r.position.x / 256), floori(r.end.x / 256) + 1):
					for gz in range(floori(r.position.y / 256), floori(r.end.y / 256) + 1):
						_nb_grid.get_or_add(Vector2i(gx, gz), []).append(entry)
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
var hall_sites := {}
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
	var fk := "" if _nb_craft_lot(Vector2(xf.origin.x, xf.origin.z)) else _fence_kind(key, prof)
	if fk != "" and _has("res://assets/v2/props/%s.glb" % fk):
		var half: float = float(prof.get("typical_lot_width_m", 15)) / 2.0
		var z := -(stairs + 1.2)
		var x := -half + 1.0
		var lx0 := INF; var lx1 := -INF
		var rx0 := INF; var rx1 := -INF
		while x <= half - 1.0:
			if absf(x - sx) > 1.6:  # gap at the stairs_entry
				var ft := _on_lot_ground(xf * Transform3D(Basis(), Vector3(x, 0, z)))
				var fp := Vector2(ft.origin.x, ft.origin.z)
				if not in_carriageway(fp, 0.8) and not _on_trail(fp) and not _in_river_water(fp, 1.0):
					props.get_or_add(fk, []).append(ft)
					if x < sx:
						lx0 = minf(lx0, x); lx1 = maxf(lx1, x)
					else:
						rx0 = minf(rx0, x); rx1 = maxf(rx1, x)
			x += 2.0
		if lx0 <= lx1:
			var lbs := BoxShape3D.new()
			lbs.size = Vector3(lx1 - lx0 + 2.0, 1.1, 0.12)
			_collide(lbs, _on_lot_ground(xf * Transform3D(Basis(), Vector3((lx0 + lx1) * 0.5, 0, z))) * Transform3D(Basis(), Vector3(0, 0.55, 0)))
		if rx0 <= rx1:
			var rbs := BoxShape3D.new()
			rbs.size = Vector3(rx1 - rx0 + 2.0, 1.1, 0.12)
			_collide(rbs, _on_lot_ground(xf * Transform3D(Basis(), Vector3((rx0 + rx1) * 0.5, 0, z))) * Transform3D(Basis(), Vector3(0, 0.55, 0)))
		if lx0 <= lx1 or rx0 <= rx1:
			fence_runs += 1
	if rng.randf() < 0.3 and _has(FOLIAGE % "shrub_round"):  # foundation plantings on ~30% of lots: 1-2 shrubs in front
		for i in 1 + rng.randi() % 2:  # of the porch, either side of the walk
			var sd := -1.0 if i % 2 == 0 else 1.0
			var q := xf * Vector3(sx + sd * rng.randf_range(2.2, 4.2), 0, -(stairs + rng.randf_range(0.4, 1.0)))
			_shrub(Vector2(q.x, q.z))
	if prof.get("sidewalks", "one") == "none" and _has("res://assets/v2/props/mailbox_post.glb"):
		var mt := _on_lot_ground(xf * Transform3D(Basis(), Vector3(sx + 1.5, 0, -(stairs + 2.5))))
		var mp := Vector2(mt.origin.x, mt.origin.z)
		if not in_carriageway(mp, 0.5) and not _on_trail(mp) and not _in_river_water(mp, 1.0):
			props.get_or_add("mailbox_post", []).append(mt)
	if rng.randf() < 0.2 and _has("res://assets/v2/props/porch_swing.glb"):
		var pm: Array = md.markers_godot_m.porch
		var sw := xf * Transform3D(Basis(), Vector3(pm[0] + 1.6, pm[1], pm[2]))
		props.get_or_add("porch_swing", []).append(sw)
		seats.append([sw * Vector3(0, 0.55, 0), xf.basis.get_euler().y])

# b93: a lot-front piece (fence section, mailbox) stands on the ground at its own spot, not at the house's floor level:
# on sloping streets 296 picket sections were sunk up to 0.8 m into the front yard and 314 floated over it.
func _on_lot_ground(t: Transform3D) -> Transform3D:
	var p := Vector2(t.origin.x, t.origin.z)
	var y := surface_y(p)
	if is_finite(y):
		t.origin.y = y + lift_at(p)
	return t

# b93: a street-furniture transform on the drawn surface at its own spot (walk band / lane lift included).
func _grounded(t: Transform3D) -> Transform3D:
	var p := Vector2(t.origin.x, t.origin.z)
	var y := surface_y(p)
	if is_finite(y):
		t.origin.y = y + lift_at(p)
	return t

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
const StreetCanopy = preload("res://world/street_canopy.gd")
const ArterialCanopy = preload("res://world/arterial_canopy.gd")
func _neighborhood_dressing(w: Dictionary):
	LOGAN.register(self)
	VILLAGE.register(self)
	for r in w.roads:
		var prof := nb_profile(int(r.get("nb", -1)))
		if prof.is_empty() or not prof.get("street_trees_in_verge", false) or r["class"] not in ["residential", "tertiary", "unclassified"]:
			continue
		var off: float = ROAD_W.get(r["class"], 6.0) / 2 + 2.0
		var mature: bool = r["class"] == "residential" and StreetCanopy.mature_verge(prof)
		_along([r.pts], 14.0 / density, func(p, n):
			for side in [-1, 1]:
				if rng.randf() < 0.7:
					_tree(p + n * off * side, _pick(prof.canopy.species, rng.randf()), "", mature))
	if server:
		return
	for lm_id in landmarks_xz:  # historic markers at the hero landmarks
		var mp := "res://assets/v2/landmarks/%s.glb" % lm_id
		if (_has(mp) or (lm_id == "falls_park" and _has("res://assets/v3/falls_core.glb"))) and not lm_id.begins_with("kgmu") and not lm_id.begins_with("unity_park_"):  # falls_park.glb itself is not shipped (falls_core replaced it)
			if lm_id=="swamp_rabbit_cafe": continue # the trail entrance has its own community board
			if lm_id=="fluor_field":
				# The shared +18 m offset put this in the outfield. Face the
				# queue at the north end of the Main Street ticket forecourt.
				var post := FIELD_HISTORY.rotated(PI*.25) + Vector2(landmarks_xz[lm_id])
				var marker := _facing_xf(post,Vector2.LEFT.rotated(PI*.25))
				marker.origin.y += CIVIC_PAVING
				_historic_marker(marker,_lm_name(lm_id),"")
				continue
			var mq: Vector2 = FALLS_MARKERS[lm_id] if FALLS_MARKERS.has(lm_id) and falls != null else _free_near(landmarks_xz[lm_id] + Vector2(18, 0), 15.0)
			_historic_marker(_facing_xf(mq, _road_dir(mq)), _lm_name(lm_id), "")
	# Boundary and plat data repeat fifteen entrances. One sign per
	# neighborhood per gate, with distinct boards where boundaries meet.
	var entries := {}
	var sign_sites := PackedVector2Array()
	for i in nb_polys.size():
		var np: Dictionary = nb_polys[i]
		var gate:=_v2(np.entry)
		var labels:Dictionary=entries.get_or_add(gate,{})
		if labels.has(np.key): continue
		labels[np.key]=true
		if "historic" in str(np.get("kind", "")) or np.key in ["HAMPTON-PINCKNEY", "PETTIGRU", "EARLE STREET", "PARK AVENUE", "OVERBROOK", "COLONEL ELIAS EARLE"]:
			var hq := _free_near(_v2(np.entry) + Vector2(-4, 4), 12.0)
			_historic_marker(_facing_xf(hq, _road_dir(hq)), np.name, str(profiles.get(np.key, {}).get("banner", ["", ""])[1]))
		if not profiles.get(np.key, {}).get("entry_sign", false):
			continue
		var q := _neighborhood_board(gate, sign_sites)
		sign_sites.append(q)
		var sign := _placeholder("neighborhood_sign", _facing_xf(q, _road_dir(q)), Vector3(2.4, 1.2, 0.3), Color("#3D5A45"), np.name, np.key)
		sign.name = "nb_sign_%d" % i
		nb_signs += 1

func _neighborhood_board(gate:Vector2,used:PackedVector2Array)->Vector2:
	var start:=gate+Vector2(4.,4.)
	for i in 96:
		var q:=start+Vector2.from_angle(i*2.39996)*(12.*sqrt(i/40.))
		if not _free_spot(q) or _on_trail(q): continue
		var clear:=true
		for p in used:
			if p.distance_squared_to(q)<12.*12.:
				clear=false
				break
		if not clear: continue
		var side:=_road_dir(q).orthogonal()*1.46
		if _free_spot(q+side) and _free_spot(q-side): return q
	return _free_near(gate-Vector2(6.,6.),12.)

# Name-atlas signs (neighborhood_sign, park_sign): <glb>_names_atlas.json / names atlas with cells keyed by
# profile key (or park name); the selectable `name` mesh's UV shifts to that cell. No atlas: the Label3D reads.
const NAME_ATLAS = {"neighborhood_sign": "res://assets/v2/props/neighborhood_names_atlas.json",
	"park_sign": "res://assets/v2/props/park_names_atlas.json", "park_sign_county": "res://assets/v2/props/park_names_atlas.json"}
# The two sign makers and the neighborhood plaques use different source
# cells. Derive that cell from the imported geometry once per model. Their
# UVs are inset slightly from the tile edges to prevent mip bleeding.
var _sign_cells: Dictionary = {}
var _sign_origins: Dictionary = {}

func _name_cell(inst: Node3D, path: String, key: String):
	if key.is_empty(): return
	var aj: String = NAME_ATLAS.get(path.get_file().get_basename(), path.get_basename() + "_names_atlas.json")
	if not _sign_cells.has(aj):
		if not FileAccess.file_exists(aj): return
		var atlas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(aj))
		var by_id := {}
		var cells := {}
		for c in atlas.cells:
			var offset := Vector2(c.uv_offset[0], c.uv_offset[1])
			by_id[int(c.id)] = offset
			if c.has("profile_key"): cells[c.profile_key] = offset
		for label in atlas.get("name_to_cell", {}):
			cells[label] = by_id[int(atlas.name_to_cell[label])]
		_sign_cells[aj] = [cells, Vector2(atlas.cell_uv_size[0], atlas.cell_uv_size[1])]
	var cells: Dictionary = _sign_cells[aj][0]
	if not cells.has(key): return
	var mi := inst.find_child("sign", true, false) as MeshInstance3D
	if not mi: mi = inst.find_child("name", true, false) as MeshInstance3D
	if not mi or not mi.mesh: return
	if not _sign_origins.has(path):
		var step: Vector2 = _sign_cells[aj][1]
		var uvs: PackedVector2Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var bounds := Rect2(uvs[0], Vector2.ZERO)
		for uv in uvs: bounds = bounds.expand(uv)
		_sign_origins[path] = (bounds.get_center() / step).floor() * step
	var shift: Vector2 = cells[key] - _sign_origins[path]
	var mat := mi.get_active_material(0) as BaseMaterial3D
	if mat:
		var copy := mat.duplicate() as BaseMaterial3D
		copy.uv1_offset = Vector3(shift.x, shift.y, 0.)
		mi.material_override = copy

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

# Authored plazas commonly have their collider/rendered floor at local Y=0,
# exactly where their flattened terrain is placed. Move the complete landmark
# (including its collider, furniture and skirts) a small paving thickness above
# that ground rather than letting two surfaces share a depth value.
const LM_GROUND_CLEARANCE := 0.04
var _lm_ground_lifts := {}
func _lm_ground_lift(id: String) -> float:
	if not _lm_ground_lifts.has(id):
		var lift := 0.0
		var spec: Dictionary = preload("res://world/landmark_skirts.gd").SPECS.get(id,{})
		if not spec.is_empty() and absf(float(spec.get("y",1.0))) < LM_GROUND_CLEARANCE:
			lift = LM_GROUND_CLEARANCE
		var path := "res://assets/v2/landmarks/%s_layout.json" % id
		if FileAccess.file_exists(path):
			var layout = JSON.parse_string(FileAccess.get_file_as_string(path))
			if layout is Dictionary and (layout.has("terrain_flat_pads_godot_m") or layout.has("terrain_flat_pad_godot_m")):
				lift = LM_GROUND_CLEARANCE
		_lm_ground_lifts[id] = lift
	return float(_lm_ground_lifts[id])

func _lm_xf(lm) -> Transform3D:
	# heading clockwise from north; model front is -Z
	var h: float = lm.heading_deg
	if lm.id == "furman_bell_tower" and _has(LANDMARK_V2 % lm.id) and landmarks_xz.has("furman_lake"):
		var d: Vector2 = landmarks_xz.furman_lake - Vector2(lm.x, lm.z)  # Codex's layout: the peninsula tip (-Z) into the lake
		h = fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0)
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(-h)), _at(Vector2(lm.x, lm.z)))
	if lm.id in CIVIC_PADS or lm.id=="fluor_field": xf.origin.y += CIVIC_PAVING
	if lm.id in ["joel_poinsett_statue","statue_vardry_mcbee"]:
		xf.origin.y += Y.main_walk+PLAZA_LIFT
	if lm.get("summit", false):  # the ruin's footings (~3.5 m out) on the lowest ground under them, never floating
		var lo := INF
		for k in 8:
			var q := Vector2(lm.x, lm.z) + Vector2.from_angle(k * TAU / 8.0) * 3.5
			lo = minf(lo, surface_y(q))
		xf.origin.y = lo
	elif lm.id in FALLS_IDS:  # they share one frame at a fixed height, so the falls, the bridge and the paths always meet
		xf.origin.y = LIBERTY.FALLS_Y
	elif lm.id == "springer_street_tunnel" and _has(_model(lm)):  # Codex tunnel: floor tilted from portal to portal (40 m on Z)
		var pn: Vector3 = xf * Vector3(0, 0, -20)
		var ps: Vector3 = xf * Vector3(0, 0, 20)
		var fl: Array = lm.get("floor_m", [terrain.height(pn.x, pn.z), terrain.height(ps.x, ps.z)])  # tools/osm tunnel_cut
		xf.origin.y = (fl[0] + fl[1]) / 2.0
		xf.basis = xf.basis * Basis(Vector3.RIGHT, -atan2(fl[1] - fl[0], 40.0))  # +Z (south portal) rises by fl[1] - fl[0]
	elif lm.has("span_m"):  # Unity Park bridges: deck ends (Y -0.35 in the glb) on their banks (span_levels), tilted between
		var lv := span_levels(lm, xf)
		xf.origin.y = (lv.x + lv.y) * 0.5 + 0.35
		xf.basis = xf.basis * Basis(Vector3.BACK, atan2(lv.y - lv.x, float(lm.span_m)))  # +X (the T1 end) rises by T1 - T0
	else:
		xf.origin.y += _lm_ground_lift(str(lm.id))
	return xf

# b40 BRIDGES: a landmark deck's end tops (x: the -X end, y: the +X end). path_grade.py's span_deck_levels: each end on its
# own bank (Spinx's west end was at the east bank's height, a 1.4 m mound across the SRT junction beside it), and the Auro
# raised for 3 m of headroom over the SRT that passes under it. Without that data: both at the higher bank (b39).
func span_levels(lm, xf := Transform3D()) -> Vector2:
	var t = _pg.get("span_decks", {}).get(lm.id, {}).get("t")
	if t is Array and t.size() == 2:
		return Vector2(float(t[0]), float(t[1]))
	if xf == Transform3D():
		xf = Transform3D(Basis(Vector3.UP, deg_to_rad(-float(lm.heading_deg))), Vector3(lm.x, 0.0, lm.z))
	var e0: Vector3 = xf * Vector3(-lm.span_m / 2, 0, 0)
	var e1: Vector3 = xf * Vector3(lm.span_m / 2, 0, 0)
	var hi := maxf(terrain.height(e0.x, e0.z), terrain.height(e1.x, e1.z))
	return Vector2(hi, hi)

func falls_corners(xf: Transform3D) -> Array:
	return [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)].map(
		func(c): return xf * (c * Vector3(FALLS_HALF.x, 0, FALLS_HALF.y)))

# Ground point on the terrain (or the Springer St road embankment over it; under: the tunnel floor through it).
func _at(p: Vector2, up := 0.0, under := false) -> Vector3:
	return Vector3(p.x, surface_y(p, under) + up, p.y)

func surface_y(p: Vector2, under := false) -> float:
	if not under:
		var plaza_y: float=preload("res://world/camperdown_plaza.gd").floor_y(p)
		if not is_nan(plaza_y): return plaza_y
	if under:
		# the SRT (ribbon, riders, walkers below): the raster (+ the Falls district and the Springer embankment), never S Main
		# St's deck grade over it (RiverPlace's underpass at (-38.4, -27): the street runs over the trail there). Until
		# terrain.gd cuts a slot for the trail through its dam, the raster is the dam.
		return _surface_y_ungraded(p, true)
	var grade: Vector2 = terrain.s_main_bridge_grade(p)
	if grade.y >= 0.999:
		return grade.x
	var ordinary := _surface_y_ungraded(p, under)
	return lerpf(ordinary, grade.x, grade.y) if grade.y > 0.0 else ordinary

# A single synchronous ground-emitter slice revisits shared ribbon corners and
# terrain knots many times. Sample each once in that slice; discard everything
# before yielding, when streamed foundations/decks are allowed to change.
var _surface_memo := {}
var _surface_memo_active := false
func _surface_sample(p: Vector2, under := false) -> float:
	if not _surface_memo_active: return surface_y(p,under)
	if under:
		var key := Vector3(p.x,1.0,p.y)
		if not _surface_memo.has(key): _surface_memo[key]=surface_y(p,true)
		return float(_surface_memo[key])
	var y = _surface_memo.get(p)
	if y == null:
		y = terrain.height(p.x,p.y) if _plain_ground(p) else surface_y(p)
		_surface_memo[p] = y
	return y

func _surface_memo_begin():
	_surface_memo.clear()
	_surface_memo_active = true
	_plain_check()

func _surface_memo_end():
	_surface_memo_active = false
	_surface_memo.clear()

# Nearly all of the map is bare terrain, yet each sample asked the plaza, the graded bridge, the trail bridges, the city
# decks, the falls and the tunnel first (8 of its 10 us). One look-up per PLAIN_CELL m says that none of them is near.
const PLAIN_CELL := 32.0
var _plain := {}          # Vector2i cell -> only terrain here
var _plain_rects := []    # everything surface_y reads besides the terrain
var _plain_from := []     # what they were made from
func _plain_check():
	var now := [dt_decks.size(), _unity_trail_bridges.size(), _cleveland_crossings.size(), paperclip != null, falls, _bench_rect, _berm_rect]
	if now == _plain_from: return
	_plain_from = now
	_plain.clear()
	_plain_rects = [Rect2(29, -203, 104, 98), Rect2(-107, -153, 169, 208), Rect2(1257.,-9.,10.,12.), _bench_rect, _berm_rect]
	for d in dt_decks: _plain_rects.append(d[1])
	for rec: Dictionary in _unity_trail_bridges: _plain_rects.append(rec.bounds)
	for rec: Dictionary in _cleveland_crossings: _plain_rects.append(rec.bounds)
	if paperclip != null: _plain_rects.append(paperclip.rect)
	if falls != null:
		_plain_rects.append_array([BISTRO.PATIO, BISTRO.LOOKOUT, REEDY_STAGE.REGION, Rect2(falls.origin.x - 81.0, falls.origin.z - 81.0, 162.0, 162.0)])

func _plain_ground(p: Vector2) -> bool:
	var cell := Vector2i(floori(p.x / PLAIN_CELL), floori(p.y / PLAIN_CELL))
	var known = _plain.get(cell)
	if known != null: return known
	var here := Rect2(Vector2(cell) * PLAIN_CELL, Vector2.ONE * PLAIN_CELL).grow(0.5)
	var plain := true
	for r: Rect2 in _plain_rects:
		if r.has_area() and here.intersects(r, true):
			plain = false
			break
	_plain[cell] = plain
	return plain

func _trail_deck_y(p: Vector2) -> float:
	var y := UNITY_TRAIL_BRIDGES.floor_y(_unity_trail_bridges, p)
	return CLEVELAND_CROSSINGS.floor_y(_cleveland_crossings, p) if is_nan(y) else y

func _near_trail_deck(a: Vector2, b: Vector2) -> bool:
	return UNITY_TRAIL_BRIDGES.near(_unity_trail_bridges, a, b) or CLEVELAND_CROSSINGS.near(_cleveland_crossings, a, b)

func _surface_y_ungraded(p: Vector2, under := false) -> float:
	var trail_floor := _trail_deck_y(p)
	if not is_nan(trail_floor):
		# The Willard approach crosses the carriageway at grade. Its
		# taper is thinner than Y.trail and must not lower the road.
		var bed := trail_floor - float(Y.trail)
		return bed if under else maxf(bed, terrain.height(p.x, p.y))
	if paperclip != null and paperclip.rect.has_point(p):  # b41 TRAIL3: the Paperclip deck's bed (its own collider)
		var pb: float = paperclip.bed(p)
		if not is_nan(pb):
			return pb
	if not dt_decks.is_empty():
		var dy := deck_top(p)
		if not is_nan(dy):
			return dy
	var fy := falls_y(p, under) if falls != null else NAN  # under: the SRT passing beneath a deck (RiverPlace's S Main St underpass)
	if under and not is_nan(fy) and terrain._srt_slot(p).y < 6.0:
		fy = NAN  # the SRT in S Main St's slot: the glb footprint's corner (street level) is the deck above, not the trail bed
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
	if under and _berm_rect.has_point(p) and in_tunnel(p):
		# b36: inside the Springer St tunnel the walking surface is the glb's floor slab (its top is TUNNEL_FLOOR_TOP over the
		# landmark origin, on the tilted floor line), 24 cm over the terrain cut: riders / walkers sank into the floor
		var lz: Vector3 = berm.inv * Vector3(p.x, 0.0, p.y)
		return berm.xf.origin.y + berm.slope * lz.z + TUNNEL_FLOOR_TOP
	var t: float = terrain.height(p.x, p.y)
	if not under and p.distance_squared_to(CLEVELAND_CROSSINGS.CPD_B) < 36. and not _cleveland_crossings.is_empty():
		t = CLEVELAND_CROSSINGS.road_bed(p, t)
	return maxf(t, berm_y(p, under)) if _berm_rect.has_point(p) else t

# --- the walkable surface (world-content round: "bike wheels sink into the ground") ----------------------------------
# The ribbons (trail, streets, walks) are drawn a few cm over the terrain they drape on and have no colliders, so
# riders, NPCs and cars standing on the terrain sank 12-20 cm into them. ground_y() is the top of whatever is drawn
# there: the terrain (the falls_park.glb gorge surface inside its footprint, the Springer embankment), a deck, plus
# the lift of the ribbon at xz. main.ground() (crowd, traffic, content, wildlife) reads it; player.gd raises its
# visual by lift_at() over the terrain collider.
var _rink_rect := Rect2()  # b36: Ice on Main's level deck on the Village Green (events.gd _place): ground_y is its top there
var _rink_y := NAN
var _rink_node: Node3D
func set_rink_deck(r: Rect2, y: float, node: Node3D = null) -> void:
	_rink_rect = r
	_rink_y = y
	_rink_node = node

# near_y (b40 BRIDGES): the caller's current height, when it has one: where a landmark deck passes over a trail, the surface
# nearer to it (the rider under the Auro stays on the SRT; one on the deck stays on the deck), never simply the highest.
func ground_y(xz: Vector2, under := false, lift := true, near_y := NAN) -> float:
	if POINSETT.AREA.has_point(xz) and POINSETT.paved(xz): return POINSETT.FLOOR
	if xz.distance_squared_to(CLEVELAND_PLAY.ORIGIN_XZ) < 80.0 * 80.0:
		var play_surface := CLEVELAND_PLAY.floor_y(xz)
		if is_finite(play_surface): return play_surface
	if NICHOLTOWN.PARK_EXCLUDE_RECT.has_point(xz):
		var plaza := NICHOLTOWN.floor_y(xz)
		if is_finite(plaza): return plaza
	if is_finite(near_y) and SURVIVORS.on_overlook(xz, near_y): return SURVIVORS.LEVEL
	var g := _ground_y_at(xz, under, lift, near_y)
	if is_finite(near_y) and not under:  # the trail level under a street deck (S Main St over the SRT) when that is nearer
		var gu := _ground_y_at(xz, true, lift, near_y)
		if absf(gu - near_y) < absf(g - near_y):
			return gu
	return g

func _overpass_at(p: Vector2) -> Dictionary:
	if _laurens_overpass and OVERPASSES.LAURENS.area.has_point(p): return OVERPASSES.LAURENS
	if _haywood_overpass and OVERPASSES.HAYWOOD.area.has_point(p): return OVERPASSES.HAYWOOD
	if _woodruff_overpass and WOODRUFF.AREA.has_point(p): return WOODRUFF.SITE
	return OVERPASSES.NONE

func _ground_y_at(xz: Vector2, under: bool, lift: bool, near_y: float) -> float:
	# Here it is the SRT ("under" for a trail query) that goes OVER
	# the street. Cars and sidewalk walkers keep the lower level.
	var site := _overpass_at(xz)
	if not site.is_empty():
		if OVERPASSES.on_deck(site, xz, 3.):
			if under and OVERPASSES.on_deck(site, xz, site.hw): return OVERPASSES.top(site, xz) - (0. if lift else Y.trail)
			return terrain.height(xz.x, xz.y) + (Y.roads if lift and in_carriageway(xz) else 0.)
		if under and not lift:  # crowd.gd adds the full trail lift even at a tapered landing
			var paving := OVERPASSES.end_lift(site, xz, Y.trail)
			if paving >= 0.: return terrain.height(xz.x, xz.y) + paving - Y.trail
	if _verdae_overpass:
		if VERDAE.on_verdae(xz, 2.65) or VERDAE.above_road(xz):
			if under and VERDAE.on_verdae(xz, VERDAE.HW): return VERDAE.verdae_top(xz) - (0. if lift else Y.trail)
			return terrain.height(xz.x, xz.y) + (Y.roads if lift and in_carriageway(xz) else 0.)
		if VERDAE.on_laurel(xz, 2.65):
			if under and VERDAE.on_laurel(xz, VERDAE.LAUREL_HW): return VERDAE.laurel_top(xz) - (0. if lift else Y.trail)
			return terrain.height(xz.x, xz.y)
		if under and not lift:
			var vpaving := VERDAE.end_lift(xz, Y.trail)
			if vpaving >= 0.: return terrain.height(xz.x, xz.y) + vpaving - Y.trail
	var trail_floor := _trail_deck_y(xz)
	# The streets cross only water. Use the raised walk where it meets
	# the trail and keep the same 6 cm end overlap as its box collider.
	if not under and (UNITY_TRAIL_BRIDGES.near_street(xz) or CLEVELAND_CROSSINGS.near_street(xz) or REEDY_ROAD_BRIDGES.near_street(xz) or ROAD_SPANS.river_street(xz) < 7.):
		var hit := _bridge_probe(xz, 0., false, .06)
		if not hit.is_empty():
			var rec: Array = _osm_bridge_lines[hit[0]]
			var y := _bridge_deck_y(rec, hit[1], xz)
			var top: float = y + Y.roads + (.1 if hit[3] > rec[1] else 0.)
			if is_nan(trail_floor) or top > trail_floor:
				return top if lift else y
	if not is_nan(trail_floor):
		if is_finite(near_y) and near_y < trail_floor - 1.5:
			var bed: float = terrain.height(xz.x,xz.y)
			if absf(bed-near_y) < absf(trail_floor-near_y): return bed
		if lift: return trail_floor
		return trail_floor-Y.trail if under else maxf(trail_floor-Y.trail,terrain.height(xz.x,xz.y))
	if under and not lift and CLEVELAND_CROSSINGS.PARK.has_point(xz) and not _cleveland_crossings.is_empty():
		var paving := CLEVELAND_CROSSINGS.end_lift(xz)
		if paving >= 0.: return terrain.height(xz.x,xz.y) + paving - Y.trail
	if HONOR_PLAZA and lift:  # the paving round Honor Tower stands a little over the lawn it was laid on
		var paved := HONOR.floor_y(xz)
		if not is_nan(paved): return paved
	if not is_nan(_rink_y) and not under and _rink_rect.has_point(xz) and is_instance_valid(_rink_node) and _rink_node.is_visible_in_tree():
		return _rink_y
	if under and _berm_rect.has_point(xz) and in_tunnel(xz):
		lift = false  # the Springer tunnel's own floor: no ribbon there (the street's is above)
	if not _span_geo.is_empty():  # on a landmark deck: its top, whatever the abutment plateau under its end does
		var sd := _span_deck_top(xz)
		if not is_nan(sd) and not span_below(xz, under, near_y, sd):
			return sd + DECK_WEAR if lift else sd - Y.trail
		if lift:
			var panel := _unity_paving_y(xz)
			if is_finite(panel): return panel
	var drawn := maxf(surface_y(xz, under), deck_y(xz, under, near_y)) + (lift_at(xz) if lift else 0.0)
	var approach := _bridge8_approach_surface_y(xz)
	if not is_inf(approach):
		return approach  # physical top, even when nominal trail lift is higher
	return _bridge8_trail_vertex_y(xz,drawn) if lift else drawn

# --- OSM road bridges (tools/osm/path_grade.py) -------------------------------------------------------------------
# A bridge / viaduct way is a deck on a longitudinal profile baked with the terrain edits (path_grade.json "bridges"): the
# deck is level with the approach roads at both ends, the DEM under it was cut to a 5 m passage, and every ribbon vertex,
# collider and vehicle height reads the same profile (before: the terrain plus a 4.5 m ramp, which followed every valley
# and every DEM spike). rec = [pts, road half width, cumulative, length, deck half width, ramp (legacy), profile y (surface
# height, ribbon top - Y.roads), profile step, piers, median side, extra deck (orthogonal side, other side), slab thickness].
# River St's (way with a 28 m slab) is authored: it crests over the SRT so a rider passes under (falls_district.gd's girders
# and piers take their level from bridge_deck_top()); Academy St's two carriageways share one level, 3.8 m half width each.
const BRIDGE_WALK := 2.1      # m of raised walk + parapet added outside a carriageway's deck (not on the median side)
const BRIDGE_THICK := 0.9     # m of deck slab under the ribbon
var _pg := {}                 # res://data/path_grade.json: {"bridges": key -> record, "road_hw": key -> half width}
var _pg_bridge_idx := {}      # key of a bridge line's ends -> index in _osm_bridge_lines
var _bridge_ribbon_rec := -1  # _osm_bridge_lines index of the ribbon line being emitted (its profile), else -1

func _pg_key(a, b) -> String:  # a, b: [x, z] arrays or Vector2s; tenths of a metre, as tools/osm/path_grade.py key_of
	return ROAD_SPANS.key(a, b)

# Before Terrain3D loads the raster (build(): terrain is made, not yet in the tree): the grading edits, and the bridge /
# dual-carriageway records the road pass reads.
func _path_grade_apply():
	_pg = {}
	_pg_bridge_idx.clear()
	var path := "res://data/path_grade.json"
	if terrain == null or terrain.img == null or not FileAccess.file_exists(path):
		return
	var doc = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not doc is Dictionary:
		return
	var img: Image = terrain.img
	var size: Array = doc.get("size", [0, 0])
	if int(size[0]) != img.get_width() or int(size[1]) != img.get_height():
		push_warning("path_grade.json was cut for another heightmap; ignored")
		return
	for e: Array in doc.get("edits", []):
		# b36: path_grade.py baked the street's dam (and the SRT slot) into these edits; the S Main arch opening keeps the valley
		if terrain.s_main_in_arch(terrain.origin + Vector2(int(e[0]), int(e[1])) * terrain.px, 1.5): continue
		img.set_pixel(int(e[0]), int(e[1]), Color(float(e[2]), 0.0, 0.0))
	var supplement := ROAD_SPANS.survey()
	var spans := {}
	if supplement.get("size", []) == size:
		spans = supplement.get("spans", {})
		for e: Array in supplement.get("edits", []):
			img.set_pixel(int(e[0]), int(e[1]), Color(float(e[2]), 0., 0.))
	var bridges := {}
	for b: Dictionary in doc.get("bridges", []):
		bridges[b.key] = b
	_pg = {"bridges": bridges, "spans": spans, "road_hw": doc.get("road_hw", {}), "sidewalks": doc.get("sidewalks", {}), "edits": doc.get("edits", []).size(),
		"span_decks": doc.get("span_decks", {})}  # b40 BRIDGES: landmark deck end tops (span_levels)

func _bridge_deck_y(rec: Array, u: float, xz := Vector2.ZERO) -> float:  # the deck's surface height at station u
	var py: PackedFloat32Array = rec[6]
	if py.is_empty():  # no baked profile: the terrain and a 4.5 m ramp at each end (the old deck)
		return surface_y(xz) + 4.5 * clampf(minf(u, float(rec[3]) - u) / float(rec[5]), 0.0, 1.0)
	var f := clampf(u / float(rec[7]), 0.0, float(py.size() - 1))
	var i := mini(int(f), py.size() - 2)
	return lerpf(py[i], py[i + 1], f - float(i))

# The deck under xz: [index in _osm_bridge_lines, station u, side (+1 = Vector2.orthogonal() of the line), lateral distance],
# else []. carriage_only: just the carriageway (+ slack); else the whole slab with its walks.
func _bridge_probe(xz: Vector2, slack := 0.0, carriage_only := false, end_slack := 0., heading := Vector2.ZERO) -> Array:
	for bi: int in _osm_bridge_grid.get(_cell(xz), []):
		var rec: Array = _osm_bridge_lines[bi]
		var pts: PackedVector2Array = rec[0]
		var cumulative: PackedFloat32Array = rec[2]
		var ext: Vector2 = rec[10]
		var best := []
		var best_d := INF
		for si in pts.size() - 1:
			var a: Vector2 = pts[si]
			var d: Vector2 = pts[si + 1] - a
			# A transit line crossing a wide deck may fit entirely inside
			# its footprint while following the street below.
			if heading != Vector2.ZERO and absf(heading.dot(d.normalized())) < .8: continue
			var raw := (xz - a).dot(d) / maxf(d.length_squared(), 0.0001)
			var t := clampf(raw, 0.0, 1.0)
			if (si == 0 and raw < 0.0) or (si == pts.size() - 2 and raw > 1.0):
				# A perpendicular lane offset can project past its own endpoint
				# by a float32 ULP several kilometres from the world origin.
				if absf(raw-t)*d.length() > maxf(.001, end_slack): continue
			var q := a + d * t
			var dist := xz.distance_to(q)
			if dist >= best_d:
				continue
			var side := 1.0 if (xz - q).dot(d.orthogonal()) >= 0.0 else -1.0
			var reach: float = float(rec[1]) if carriage_only else float(rec[4]) + (ext.x if side > 0.0 else ext.y)
			if dist <= reach + slack:
				best_d = dist
				best = [bi, float(cumulative[si]) + d.length() * t, side, dist]
		if not best.is_empty():
			return best
	return []

# The top of an OSM bridge deck's driving surface under xz (ribbon top: profile + Y.roads), NAN if no deck is there.
# falls_district.gd's River St girders / piers take their level from this (the deck is authored, not terrain + 4.5 m).
func bridge_deck_top(xz: Vector2) -> float:
	var hit := _bridge_probe(xz, 0.0)
	if hit.is_empty():
		return NAN
	return _bridge_deck_y(_osm_bridge_lines[hit[0]], hit[1], xz) + Y.roads

# Vehicle-only road surface: park walkers and trail riders keep ground_y(), so
# an overpass never lifts someone standing beneath its deck.
func bridge_road_y(xz: Vector2, lift := true, heading := Vector2.ZERO) -> float:
	var hit := _bridge_probe(xz, 1.0, true, 0., heading)
	if hit.is_empty():
		return -INF
	return _bridge_deck_y(_osm_bridge_lines[hit[0]], hit[1], xz) + (lift_at(xz) if lift else 0.0)

# Raise a bridge road gently where it crosses the narrative trail. The deck profile is the ribbon top before Y.roads;
# preserve a 3.2 m underside clearance after the bridge slab and use a 40 m cosine approach to avoid a sharp bump.
func _bridge_profile_clear_srt(pts: PackedVector2Array, cumulative: PackedFloat32Array, prof: PackedFloat32Array, pstep: float, thick: float) -> void:
	if prof.size() < 2 or pstep <= 0.0 or _srt_lines_for_clearance.is_empty():
		return
	var crossings: Array[Array] = []
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		for trail: PackedVector2Array in _srt_lines_for_clearance:
			for j in trail.size() - 1:
				var hit = Geometry2D.segment_intersects_segment(a, b, trail[j], trail[j + 1])
				if hit == null:
					continue
				var u := float(cumulative[i]) + a.distance_to(hit)
				var bed: float = terrain.height(hit.x, hit.y) + Y.trail
				var f := clampf(u / pstep, 0.0, float(prof.size() - 1))
				var k := mini(int(f), prof.size() - 2)
				var current := lerpf(prof[k], prof[k + 1], f - float(k)) + Y.roads
				var required: float = bed + 3.2 + thick
				if required > current + 0.02:
					crossings.append([u, required - current])
	for crossing: Array in crossings:
		var centre := float(crossing[0])
		var lift := float(crossing[1])
		for i in prof.size():
			var dist := absf(float(i) * pstep - centre)
			if dist >= 40.0:
				continue
			var weight := 0.5 + 0.5 * cos(PI * dist / 40.0)
			prof[i] += lift * weight

# Church Street is a long viaduct, with a continuous vertical crest rather
# than a linear DEM grade. Preserve the two street joins and their tangents.
func _church_viaduct_profile(pg: Dictionary) -> Dictionary:
	var out := pg.duplicate(true)
	var samples: Array = out.y
	for i in samples.size():
		var t := float(i) / maxf(float(samples.size() - 1), 1.0)
		samples[i] = lerpf(float(out.y0), float(out.y1), t) + 6.0 * pow(sin(PI * t), 2.0)
	out.hw = 8.5  # four travel lanes
	out.deck_hw = 8.5
	out.walk_m = 3.0  # 2.75 m clear walk plus the outer parapet
	for pier: Dictionary in out.get("piers", []):
		var t := clampf(float(pier.u) / float(out.len), 0.0, 1.0)
		pier.top = lerpf(float(out.y0), float(out.y1), t) + 6.0 * pow(sin(PI * t), 2.0)
	return out

func _osm_bridge_add(pts: PackedVector2Array, half_width: float, deck_half_width: float, ramp_m := 25.0, pg = null, span_key := ""):
	var cumulative := PackedFloat32Array([0.0])
	for i in pts.size() - 1:
		cumulative.append(cumulative[-1] + pts[i].distance_to(pts[i + 1]))
	var index := _osm_bridge_lines.size()
	var prof := PackedFloat32Array()
	var pstep := 2.0
	var piers := []
	var med := 0
	var ext := Vector2.ZERO
	if pg is Dictionary:
		for v in pg.y:
			prof.append(float(v))
		pstep = cumulative[-1] / maxf(float(prof.size() - 1), 1.0)
		_bridge_profile_clear_srt(pts, cumulative, prof, pstep, float(pg.get("thick", BRIDGE_THICK)))
		piers = pg.get("piers", [])
		med = int(pg.get("med", 0))
		if deck_half_width < half_width + 0.5:  # a plain carriageway deck gets raised walks outside it (not on the median side)
			ext = Vector2(0.0 if med == 1 else float(pg.get("walk_m", BRIDGE_WALK)), 0.0 if med == -1 else float(pg.get("walk_m", BRIDGE_WALK)))
	var rec := [pts, half_width, cumulative, cumulative[-1], deck_half_width, ramp_m, prof, pstep, piers, med, ext,
		float(pg.get("thick", BRIDGE_THICK)) if pg is Dictionary else 0.35, span_key]
	_osm_bridge_lines.append(rec)
	if not prof.is_empty():
		_pg_bridge_idx[_pg_key(pts[0], pts[pts.size() - 1])] = index
		# The original survey key is still used by vehicles and walkers.
		if span_key != "": _pg_bridge_idx[span_key] = index
	var margin := deck_half_width + maxf(BRIDGE_WALK, maxf(ext.x, ext.y)) + 3.0
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var lo := _cell(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * margin)
		var hi := _cell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * margin)
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				var bucket: Array = _osm_bridge_grid.get_or_add(Vector2i(x, z), [])
				if not bucket.has(index):
					bucket.append(index)
	_bridge_structure_add(rec, pg if pg is Dictionary else {})
	if not prof.is_empty():  # raised walks (the county sidewalk ribbons draped under the deck) yield to the deck
		# Fitted approaches meet the raised walk at the abutment. Overlap
		# the cuts at bends only, or there is a half-metre gap at each end.
		var fitted: bool = ext != Vector2.ZERO and span_key != ""
		for i in pts.size() - 1:
			var a2: Vector2 = pts[i]
			var b2: Vector2 = pts[i + 1]
			var dir2 := (b2 - a2).normalized()
			var o2 := dir2.orthogonal()
			var wp := deck_half_width + ext.x + 0.4
			var wn := deck_half_width + ext.y + 0.4
			if not fitted or i > 0: a2 -= dir2 * 0.5
			if not fitted or i + 2 < pts.size(): b2 += dir2 * 0.5
			_walk_register_road_poly(PackedVector2Array([a2 - o2 * wn, b2 - o2 * wn, b2 + o2 * wp, a2 + o2 * wp]))

func _bridge_box_add(st: SurfaceTool, centre: Vector3, direction: Vector3, size: Vector3):
	st.set_smooth_group(-1)  # concrete boxes have planar faces
	var basis := Basis() if absf(direction.normalized().dot(Vector3.UP)) > .99 else Basis().looking_at(direction.normalized(),Vector3.UP)
	var xf := Transform3D(basis, centre)
	var h := size * 0.5
	var v := [Vector3(-h.x,-h.y,-h.z),Vector3(h.x,-h.y,-h.z),Vector3(h.x,h.y,-h.z),Vector3(-h.x,h.y,-h.z),Vector3(-h.x,-h.y,h.z),Vector3(h.x,-h.y,h.z),Vector3(h.x,h.y,h.z),Vector3(-h.x,h.y,h.z)]
	for tri in [[0,2,1],[0,3,2],[4,5,6],[4,6,7],[0,1,5],[0,5,4],[1,2,6],[1,6,5],[2,3,7],[2,7,6],[3,0,4],[3,4,7]]:
		# Godot uses clockwise front faces; outward normals come from the
		# reverse of the mathematical cross product.
		for vi in [tri[0],tri[2],tri[1]]:
			st.add_vertex(xf * v[vi])

# Walk tops, bridge slabs and parapets share exact profile endpoints. Tilted
# overlapping boxes expose their end caps and cast diagonal creases at every
# 4 m chord.
func _bridge_strip_add(st: SurfaceTool, p0: Vector2, p1: Vector2, side: Vector2, lateral: float, width: float, y0_lo: float, y0_hi: float, y1_lo: float, y1_hi: float, cap0 := true, cap1 := true):
	st.set_smooth_group(-1)
	var points := []
	for end in [[p0, y0_lo, y0_hi], [p1, y1_lo, y1_hi]]:
		for height in [float(end[1]), float(end[2])]:
			for offset in [-width * 0.5, width * 0.5]:
				var q: Vector2 = end[0] + side * (lateral + offset)
				points.append(Vector3(q.x, height, q.y))
	var centre: Vector3 = (points[0] + points[7]) * 0.5
	var faces := [[0,1,5,4], [2,6,7,3], [0,4,6,2], [1,3,7,5]]
	if cap0: faces.append([0,2,3,1])
	if cap1: faces.append([4,5,7,6])
	for face in faces:
		var a: Vector3 = points[face[0]]
		var b: Vector3 = points[face[1]]
		var c: Vector3 = points[face[2]]
		var outward: Vector3 = (a+b+c+points[face[3]])*0.25-centre
		if (b-a).cross(c-a).dot(outward) > 0.0:
			face.reverse()
		for index in [face[0],face[1],face[2],face[0],face[2],face[3]]:
			st.add_vertex(points[index])

func _bridge_walk_strip_add(st: SurfaceTool, p0: Vector2, p1: Vector2, side: Vector2, lateral: float, width: float, y0: float, y1: float):
	_bridge_strip_add(st, p0, p1, side, lateral, width, y0 - 0.25, y0 + 0.10, y1 - 0.25, y1 + 0.10)

# South Main's Reedy crossing has broad sidewalks; keep its restrained white
# bridge rails at the outside edge so the pedestrian route remains unobstructed.
# Geometry is accumulated in the existing per-tile bridge mesh (one draw call).
func _main_bridge_rail_add(pts: PackedVector2Array, road_half_width: float) -> void:
	var spacing := 3.0
	var sidewalk_half_width := 7.5
	var rail_offset := road_half_width + sidewalk_half_width + 0.35
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var d := b - a
		var length := d.length()
		if length < 0.01:
			continue
		var direction := Vector3(d.x, 0.0, d.y)
		var side := Vector2(-d.y, d.x).normalized()
		var count := maxi(1, ceili(length / spacing))
		for j in count:
			var t0 := float(j) / count
			var t1 := float(j + 1) / count
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			var g0: Vector2 = terrain.s_main_bridge_grade(p0)
			var g1: Vector2 = terrain.s_main_bridge_grade(p1)
			# The deck grade is authored along the centerline; skip approach streets.
			if g0.y < 0.7 or g1.y < 0.7:
				continue
			if terrain.s_main_in_arch(p0, 2.0) and terrain.s_main_in_arch(p1, 2.0):
				continue  # b36: the arch's own stone balustrade (falls_district.gd _s_main_arch) stands here
			var deck_y0 := g0.x + Y.main_walk
			var deck_y1 := g1.x + Y.main_walk
			var seg := Vector3(p1.x - p0.x, deck_y1 - deck_y0, p1.y - p0.y)
			var mid_xz := p0.lerp(p1, 0.5)
			var mid_y := (deck_y0 + deck_y1) * 0.5
			var key := _tkey(mid_xz)
			var st: SurfaceTool = _main_bridge_rail_meshes.get(key)
			if st == null:
				st = SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				_main_bridge_rail_meshes[key] = st
			var piece_len := seg.length() + 0.08
			for sign in [-1.0, 1.0]:
				var edge: Vector2 = mid_xz + side * rail_offset * sign
				# Square posts and two continuous-height rails read as a simple
				# painted steel balustrade at game scale.
				_bridge_box_add(st, Vector3(edge.x, mid_y + 0.48, edge.y), seg, Vector3(0.13, 0.96, piece_len))
				_bridge_box_add(st, Vector3(edge.x, mid_y + 0.91, edge.y), seg, Vector3(0.19, 0.13, piece_len))

func _main_bridge_rail_emit(k: Vector2i) -> void:
	var st: SurfaceTool = _main_bridge_rail_meshes.get(k)
	if st == null:
		return
	st.generate_normals()
	var mesh := st.commit()
	if mesh.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = "south_main_bridge_railings"
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.88, 0.87, 0.82)
	mat.roughness = 0.78
	mi.material_override = mat
	_tile(k).add_child(mi)

# b40 TRAIL2: a road bridge's parapet piece at grade (its foot under 2.5 m over the ground) on a trail's corridor (2.2 m
# either side of its centreline) is left out, mesh and collider: River St's 28 m slab ends level with the bank where the SRT
# passes its west corner, and its last parapet chord stood 1.5 m off the trail's centreline at (-196.8, -323.7), a 1.1 m
# wall in the trail (check_b40_srt_bridges block). Over a trail passing beneath (a deck >= 2.5 m up) the parapet stays.
# (Bridges are built in _road_net, before the trails are indexed: the trail lines come from world.json here.)
var _pt_segs := {}  # Vector2i (32 m cell) -> [[a, b]] trail segments
func _parapet_on_trail(pos: Vector2, half_along: Vector2, foot_y: float) -> bool:
	if foot_y - terrain.height(pos.x, pos.y) >= 2.5:
		return false
	if _pt_segs.is_empty():
		_pt_segs[Vector2i(1 << 20, 0)] = []  # built
		for line in world_json.get("trail", []):
			for i in (line as Array).size() - 1:
				var a := _v2(line[i])
				var b := _v2(line[i + 1])
				var r := Rect2(a, Vector2.ZERO).expand(b).grow(4.0)
				for x in range(floori(r.position.x / 32.0), floori(r.end.x / 32.0) + 1):
					for z in range(floori(r.position.y / 32.0), floori(r.end.y / 32.0) + 1):
						_pt_segs.get_or_add(Vector2i(x, z), []).append([a, b])
	var p0 := pos - half_along
	var p1 := pos + half_along
	for s in _pt_segs.get(Vector2i(floori(pos.x / 32.0), floori(pos.y / 32.0)), []):
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		if Geometry2D.segment_intersects_segment(p0, p1, a, b) != null:
			return true
		var d := minf(minf(p0.distance_to(Geometry2D.get_closest_point_to_segment(p0, a, b)), p1.distance_to(Geometry2D.get_closest_point_to_segment(p1, a, b))),
			minf(a.distance_to(Geometry2D.get_closest_point_to_segment(a, p0, p1)), b.distance_to(Geometry2D.get_closest_point_to_segment(b, p0, p1))))
		if d < 2.2:
			return true
	return false

func _bridge_structure_add(rec: Array, profile: Dictionary = {}):
	var pts: PackedVector2Array = rec[0]
	var academy: bool = profile.get("name","") == "South Academy Street"
	var walk_start: Array = profile.get("walk_start", [])
	var church := CHURCH.matches(pts[0])
	var cumulative: PackedFloat32Array = rec[2]
	var half_width: float = rec[4]  # the deck's half width (the carriageway's, or River St's 14 m slab)
	var ext: Vector2 = rec[10]
	var has_prof: bool = not (rec[6] as PackedFloat32Array).is_empty()
	var thick: float = float(rec[11]) if has_prof else 0.35
	var way: String = rec[12]
	var section := BRIDGE_SECTIONS.section(int(profile.get("way", 0))) if way != "" else BRIDGE_SECTIONS.PLAIN
	var slab := BRIDGE_SECTIONS.slab_depth(section, thick)
	var hull: float = thick + .02 if way != "" else .36
	var w_pos := half_width + ext.x
	var w_neg := half_width + ext.y
	var supports_until := 25.0
	var total := float(cumulative[-1])
	var ramp_m: float = rec[5]
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var length := a.distance_to(b)
		if length < 0.01: continue
		var count := maxi(1, ceili(length / (4.0 if has_prof else 8.0)))  # 4 m chords: a crest's sagitta stays under 2 cm
		var dir_i := (b - a) / length
		var ext0 := 0.0  # at a bend the first / last piece reaches past the vertex by w tan(turn / 2): no wedge left open outside it
		var ext1 := 0.0
		if has_prof:
			var wmax := maxf(w_pos, w_neg)
			if i > 0 and a.distance_to(pts[i - 1]) > 0.01:
				var turn0 := acos(clampf(((a - pts[i - 1]) / a.distance_to(pts[i - 1])).dot(dir_i), -1.0, 1.0))
				ext0 = minf(wmax * tan(turn0 * 0.5), minf(6.0, minf(length, a.distance_to(pts[i - 1])) * 0.5))
			if i + 2 < pts.size() and b.distance_to(pts[i + 2]) > 0.01:
				var turn1 := acos(clampf(dir_i.dot((pts[i + 2] - b) / b.distance_to(pts[i + 2])), -1.0, 1.0))
				ext1 = minf(wmax * tan(turn1 * 0.5), minf(6.0, minf(length, b.distance_to(pts[i + 2])) * 0.5))
		for j in count:
			var t0 := float(j) / count
			var t1 := float(j + 1) / count
			var p0 := a.lerp(b,t0)
			var p1 := a.lerp(b,t1)
			var u0 := float(cumulative[i])+length*t0
			var u1 := float(cumulative[i])+length*t1
			if j == 0 and ext0 > 0.0:
				p0 -= dir_i * ext0
				u0 -= ext0
			if j == count - 1 and ext1 > 0.0:
				p1 += dir_i * ext1
				u1 += ext1
			var y0 := _bridge_deck_y(rec,u0,p0)+Y.roads
			var y1 := _bridge_deck_y(rec,u1,p1)+Y.roads
			var direction := Vector3(p1.x-p0.x,y1-y0,p1.y-p0.y)
			var dl := direction.length()
			var mid := Vector3((p0.x+p1.x)*.5,(y0+y1)*.5,(p0.y+p1.y)*.5)
			var basis := Basis().looking_at(direction.normalized(),Vector3.UP)
			var side2 := (p1-p0).orthogonal().normalized()  # + = w_pos side
			var key := _tkey(Vector2(mid.x,mid.z))
			var st: SurfaceTool
			if _bridge_rail_meshes.has(key):
				st = _bridge_rail_meshes[key]
			else:
				st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);_bridge_rail_meshes[key]=st
			# the slab, its top just under the ribbon; the collider's top is the ribbon's
			st.set_color(Color("af9e85").srgb_to_linear() if academy else (CHURCH.WARM.srgb_to_linear() if church else Color(.52,.52,.49)))
			var off := (w_pos - w_neg) * 0.5
			var centre := Vector3(mid.x+side2.x*off, mid.y-0.02-thick*0.5, mid.z+side2.y*off)
			_bridge_strip_add(st, p0, p1, side2, off, w_pos + w_neg, y0 - 0.02 - slab, y0 - 0.02, y1 - 0.02 - slab, y1 - 0.02, j == 0, j == count - 1)
			if academy: ACADEMY.beams(self,st,centre,direction,side2,w_pos+w_neg,thick,dl)
			elif church: CHURCH.beams(self,st,centre,direction,side2,w_pos+w_neg,thick,dl)
			elif slab < thick:
				BRIDGE_SECTIONS.under(self, st, section, p0, p1, side2, off, w_pos + w_neg, thick,
						y0 - .02, y1 - .02, j == 0, j == count - 1)
			if way == ROAD_SPANS.HILLSIDE: ROAD_SPANS.bike_buffer(st,p0,p1,side2,y0,y1)
			var deck := BoxShape3D.new()
			deck.size=Vector3(w_pos+w_neg,hull,dl+.12)
			_collide(deck,Transform3D(basis,Vector3(centre.x,mid.y-hull*.5,centre.z)))
			# White concrete walks and parapets remain readable above the gray slab.
			st.set_color(Color(.94,.94,.91))
			for sd: float in [1.0,-1.0]:
				# Leave the Cleveland Street fork open at the start of Camperdown.
				if not walk_start.is_empty() and u0 < float(walk_start[0 if sd < 0. else 1]): continue
				var e: float = ext.x if sd > 0.0 else ext.y
				var edge := half_width + e
				var walk_off := 0.10 if e > 0.01 else 0.0
				var walk_top := mid.y + walk_off
				if e > 0.01:
					var ww := e - 0.25
					var lat: float = half_width + ww * 0.5
					var wp := Vector2(mid.x,mid.z) + side2 * (lat * sd)
					_bridge_walk_strip_add(st,p0,p1,side2,lat*sd,ww,y0,y1)
					var walk := BoxShape3D.new();walk.size=Vector3(ww,.35,dl+.12)
					_collide(walk,Transform3D(basis,Vector3(wp.x,mid.y-.075,wp.y)))
				# Willard's upstream edge is the median beside the SRT's path.
				if sd < 0. and pts[0].is_equal_approx(UNITY_TRAIL_BRIDGES.WILLARD_A): continue
				var pw := 0.25 if e > 0.01 else 0.22
				var ph := 1.1 if e > 0.01 else 1.12
				var pos: Vector2 = Vector2(mid.x,mid.z)+side2*((edge-pw*0.5)*sd)
				var cy := walk_top + ph * 0.5
				if _parapet_on_trail(pos, Vector2(direction.x, direction.z).normalized() * (dl * 0.5 + 0.06), walk_top):
					continue
				if church:
					CHURCH.parapet(self,st,Vector3(pos.x,cy,pos.y),direction,pw,ph,dl)
				elif section != BRIDGE_SECTIONS.PLAIN:
					BRIDGE_SECTIONS.parapet(self, st, section, p0, p1, side2, (edge - pw * .5) * sd,
							pw, ph, y0 + walk_off, y1 + walk_off)
				else:
					_bridge_strip_add(st, p0, p1, side2, (edge - pw * 0.5) * sd, pw, y0 + walk_off, y0 + walk_off + ph, y1 + walk_off, y1 + walk_off + ph)
				var rail := BoxShape3D.new();rail.size=Vector3(pw,ph,dl+.12)
				_collide(rail,Transform3D(basis,Vector3(pos.x,cy,pos.y)))
		if not has_prof and float(cumulative[i+1]) >= supports_until and i > 0:  # legacy piers (no baked profile)
			var t := clampf((supports_until-float(cumulative[i]))/length,0.0,1.0)
			var p := a.lerp(b,t)
			var top := _bridge_deck_y(rec,supports_until,p)+Y.roads
			var bottom: float = terrain.height(p.x,p.y)
			if top-bottom > 1.5:
				var direction := Vector3(0,1,0)
				var mid_y: float = (top+bottom)*.5
				var side := Vector2(-(b-a).y,(b-a).x).normalized()*(half_width-.8)
				var key := _tkey(p)
				var st: SurfaceTool
				if _bridge_rail_meshes.has(key):
					st = _bridge_rail_meshes[key]
				else:
					st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);_bridge_rail_meshes[key]=st
				for sign in [-1.0,1.0]:
					var q: Vector2 = p+side*sign
					st.set_color(Color(.52,.52,.49))
					_bridge_box_add(st,Vector3(q.x,mid_y,q.y),direction,Vector3(.7,top-bottom,.7))
			supports_until += 30.0
	# baked pier bents: two columns and a cap beam under the slab, clear of the trail and channel (path_grade.py piers_for)
	for pr: Dictionary in rec[8]:
		var cols: Array = pr.cols
		var dirv: Array = pr.dir
		var pdir := Vector3(float(dirv[0]),0.0,float(dirv[1]))
		var bottom_y: float = float(pr.top) + Y.roads - 0.02 - thick
		var xs := PackedVector3Array()
		for c: Array in cols:
			var ground := float(c[2]) - 0.6
			var hgt := bottom_y - ground
			if hgt < 0.5:
				continue
			var cc := Vector3(float(c[0]),ground + hgt*0.5,float(c[1]))
			xs.append(cc)
			var key := _tkey(Vector2(cc.x,cc.z))
			var st2: SurfaceTool
			if _bridge_rail_meshes.has(key):
				st2 = _bridge_rail_meshes[key]
			else:
				st2=SurfaceTool.new();st2.begin(Mesh.PRIMITIVE_TRIANGLES);_bridge_rail_meshes[key]=st2
			if academy and hgt>1.9:
				ACADEMY.column(st2,cc,pdir,hgt)
			elif church and hgt>1.3:
				CHURCH.column(self,st2,cc,pdir,hgt)
			else:
				st2.set_color(Color(.52,.52,.49))
				_bridge_box_add(st2,cc,pdir,Vector3(1.1,hgt,1.4))
			var col := BoxShape3D.new();col.size=Vector3(1.1,hgt,1.4)
			_collide(col,Transform3D(Basis().looking_at(pdir,Vector3.UP),cc))
		if xs.size() == 2:
			var span := xs[0].distance_to(xs[1])
			var cm := (xs[0]+xs[1])*0.5
			cm.y = bottom_y - 0.45
			var lat_dir := (xs[1]-xs[0]).normalized()
			var key := _tkey(Vector2(cm.x,cm.z))
			var st3: SurfaceTool
			if _bridge_rail_meshes.has(key):
				st3 = _bridge_rail_meshes[key]
			else:
				st3=SurfaceTool.new();st3.begin(Mesh.PRIMITIVE_TRIANGLES);_bridge_rail_meshes[key]=st3
			st3.set_color(Color("bda783").srgb_to_linear() if academy or church else Color(.52,.52,.49))
			_bridge_box_add(st3,cm,Vector3(lat_dir.x,0.0,lat_dir.z),Vector3(1.5,0.9,span+1.4))

func _bridge_batch(st: SurfaceTool, compact: bool):
	st.generate_normals()
	var arrays := st.commit_to_arrays()
	if not compact: return arrays
	# Reconstitute the exact corners when a tile streams in.
	var raw := var_to_bytes(arrays)
	return {"raw_size": raw.size(), "data": raw.compress(FileAccess.COMPRESSION_ZSTD)}

func _bridge_structure_emit(k: Vector2i):
	var batch = _bridge_rail_meshes.get(k, [])
	if batch is Dictionary:
		batch = bytes_to_var(batch.data.decompress(batch.raw_size, FileAccess.COMPRESSION_ZSTD))
	var arrays: Array = batch
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null: return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new();mi.name="overpass_parapets";mi.mesh=mesh
	var mat := StandardMaterial3D.new();mat.vertex_color_use_as_albedo=true;mat.roughness=.92
	mi.material_override=mat
	_tile(k).add_child(mi)

func _bridge8_approach_surface_y(xz: Vector2) -> float:
	if trail_bridges.size() <= 8:
		return -INF
	var b: Array = trail_bridges[8]
	if xz.distance_squared_to(b[4]) > 32.0*32.0:
		return -INF
	var ax := Vector2(b[0].basis.x.x,b[0].basis.x.z)
	var az := Vector2(b[0].basis.z.x,b[0].basis.z.z)
	var delta := xz-Vector2(b[0].origin.x,b[0].origin.z)
	var local_x := delta.dot(ax)/ax.length_squared()
	var local_z := delta.dot(az)/az.length_squared()
	var distance := absf(local_x)-float(b[1])*0.5
	if distance < 0.0 or distance > 13.0 or absf(local_z) > 2.0:
		return -INF
	return _bridge8_approach_top(b,signf(local_x),distance,local_z).y

# Keep the original top triangles of Unity's two paved landings. The
# collision tapers to the terrain at their edges, including where the
# painted crosswalk and the underlying trail have different heights.
var _unity_paving: TriangleMesh

func _unity_paving_y(xz: Vector2) -> float:
	if not _unity_paving or not UNITY_GROUNDS.PARK.grow(10.0).has_point(xz):
		return NAN
	var hit := _unity_paving.intersect_ray(Vector3(xz.x, 12., xz.y), Vector3.DOWN)
	return hit.position.y if hit else NAN

# On trail 28 the ribbon sits 20 cm above Terrain3D. At the two ends of
# the Falls slab and the three walk crossings, carry the rider on the
# clipped paving itself, then ease the support back into the terrain.
const FALLS_JOINS := [Vector2(-31, -18), Vector2(-16, -3.8),
	Vector2(-64.5, 136.5), Vector2(-39, 172), Vector2(7.5, 184)]
const FALLS_APPROACH := Rect2(-75, -55, 95, 252)
const FALLS_RUNOUT := 9.0

func _falls_join_distance(q: Vector2) -> float:
	var d := INF
	for junction: Vector2 in FALLS_JOINS:
		d = minf(d, q.distance_squared_to(junction))
	return sqrt(d)

# A terrain knot just outside a clipped walk left as much as 20 cm of
# rise in a few centimetres. Spread that rise over the approach, using
# the nearest edge of the actual paving quads on both sides of the cut.
func _falls_trail_join_y(q: Vector2, top: float) -> float:
	var best := 3.0
	var y := top
	var lo := Vector2i(((q - Vector2.ONE * best) / BENCH_CELL).floor())
	var hi := Vector2i(((q + Vector2.ONE * best) / BENCH_CELL).floor())
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			for i: int in _bench_grid.get(Vector2i(x, z), PackedInt32Array()):
				var e: Array = _bench_segs[i]
				if e.size() < 8 or e[5] or e[7] != 0: continue  # skip tiers and stairs
				var ring: PackedVector2Array = e[6]
				for j in ring.size():
					var point := Geometry2D.get_closest_point_to_segment(q, ring[j], ring[(j + 1) % ring.size()])
					var d := q.distance_to(point)
					if d >= best: continue
					var joint := SURVIVORS.paving_y(point, e)
					if absf(joint - top) > SEAM_LIP: continue
					y = lerpf(joint + .006, top, smoothstep(0., 3., d))
					best = d
	return y

func _falls_trail_support(m: MeshInstance3D) -> void:
	var box := m.get_aabb()
	if not FALLS_APPROACH.intersects(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)): return
	var faces: PackedVector3Array
	if m.mesh.has_meta(SRS_ARRAYS):
		faces = faces_of(m.mesh.get_meta(SRS_ARRAYS))
	elif m.mesh.has_meta(DISTRICT_ARRAYS):
		faces = faces_of(m.mesh.get_meta(DISTRICT_ARRAYS))
	else:
		faces = m.mesh.get_faces()
	var support := PackedVector3Array()
	for i in range(0, faces.size(), 3):
		var start := support.size()
		for j in range(i, i + 3):
			var v := faces[j]
			if _falls_join_distance(Vector2(v.x, v.z)) < FALLS_RUNOUT:
				support.append_array(faces.slice(i, i + 3))
				break
		for j in range(start, support.size()):
			var v := support[j]
			var d := _falls_join_distance(Vector2(v.x, v.z))
			if d > 4.:
				var bed: float = terrain.height(v.x, v.z)
				v.y = lerpf(v.y, bed - .015, smoothstep(4., FALLS_RUNOUT, d))
				support[j] = v
	if support.is_empty(): return
	var body := StaticBody3D.new()
	body.name = "FallsTrailSupport"
	var cs := CollisionShape3D.new()
	cs.shape = ConcavePolygonShape3D.new()
	cs.shape.set_faces(support)
	body.add_child(cs)
	m.add_child(body)

func rider_lift(xz: Vector2, contact_y: float) -> float:
	# Under S Main the road is overhead. A grounded rider follows the lower
	# ribbon, rising only the amount its support is still below the paving.
	if falls != null and FALLS_APPROACH.has_point(xz) and _on_trail(xz) \
			and (_falls_join_distance(xz) < FALLS_RUNOUT + 3. or (xz.y < 0. and terrain._srt_slot(xz).y < 2.1)):
		var bed: float = terrain.height(xz.x, xz.y)
		if absf(contact_y - bed) < .35:
			return maxf(0., bed + lift_at(xz, true) - contact_y)
	if GARDEN_PATHS.at_entrance(xz) or xz.distance_squared_to(SURVIVORS.FALLS_JOIN) < 36.:
		var path := _falls_bench_y(xz)
		if is_finite(path) and absf(contact_y - path) < .35:
			return maxf(0., path - contact_y)
	# The body rides the collision slab. Only the timber wear layer sits
	# above it. A trail passing below Auro shares XZ but has its own floor.
	if not _span_geo.is_empty():
		var deck := _span_deck_top(xz, 2.0)
		if is_finite(deck) and absf(contact_y - deck) < 0.12:
			return maxf(0.0, deck + DECK_WEAR - contact_y)
	var paving := _unity_paving_y(xz)
	if is_finite(paving) and absf(contact_y - paving) < .35:
		return maxf(0.0, paving - contact_y)
	return lift_at(xz, true) if absf(contact_y - surface_y(xz)) < 0.12 else 0.0

func lift_at(xz: Vector2, from_contact := false) -> float:
	# The 2 m access path ends on the north sidewalk. Its standard trail
	# clearance radius reaches into Haywood, but the asphalt stays level.
	if _haywood_overpass and OVERPASSES.HAYWOOD.area.has_point(xz) \
			and xz.distance_squared_to(_v2(OVERPASSES.NORTH_WALK)) < 2.75 * 2.75 and in_carriageway(xz):
		return Y.roads
	if from_contact:
		var site := _overpass_at(xz)
		if not site.is_empty() and OVERPASSES.on_deck(site, xz, 3.):
			return Y.roads if in_carriageway(xz) else 0.
		if _verdae_overpass and (VERDAE.on_verdae(xz, 2.65) or VERDAE.above_road(xz) or VERDAE.on_laurel(xz, 2.65)):
			return Y.roads if in_carriageway(xz) else 0.
		# The fitted Unity landings carry the player at the paving height, even
		# where they taper to within a few centimetres of the terrain collider.
		var paving := _trail_deck_y(xz)
		if not is_nan(paving):
			# Where Willard's crosswalk overlaps a landing, only the paint
			# above the paving still needs a visual offset.
			if _trail_x_core(xz):
				return maxf(0.0, terrain.height(xz.x, xz.y) + Y.roads + CROSSWALK_ROAD_LIFT - paving)
			return 0.0
	# The Mayberry flare reaches beyond the ordinary ribbon and shoulder.
	# Hold the same riding height across the turn as along the two paths.
	if xz.distance_squared_to(UNITY_GROUNDS.MAYBERRY_FORK) < 15.*15. and Geometry2D.is_point_in_polygon(xz, _mayberry_apron):
		return _trail_lift(xz)
	if TOWER.AREA.has_point(xz):
		var top:=TOWER.paving(xz)
		if top>0.: return top
	if VILLAGE.BOUNDS.has_point(xz):
		var top := VILLAGE.paving(xz)
		if top>0.: return top
	if _in_east_court(xz): return Y.main_walk+PLAZA_LIFT
	if Rect2(120,-758,120,95).has_point(xz) and in_one_plaza(xz) and not in_carriageway(xz):
		return Y.main_walk+PLAZA_LIFT
	if PENDLETON.BOUNDS.has_point(xz) and PENDLETON.paved(xz): return PENDLETON.PAVING
	if not is_nan(preload("res://world/camperdown_plaza.gd").floor_y(xz)): return 0.0
	var west_end_lift: float=preload("res://world/west_end.gd").paving_lift(xz)
	if not is_nan(west_end_lift): return west_end_lift
	if not is_nan(_falls_bench_y(xz)):
		return 0.0  # authored paving has its own collider; the overlay is clipped out
	var best := maxf(maxf(QUARRY.lift(xz),CIVIC.lift(xz)),PARKING_LIFT if _on_parking(xz) else 0.0)
	if not _span_geo.is_empty():
		var dl := _deck_end_lift(xz)
		if dl >= 0.0:
			return dl
	if _packed:  # a box reject per entry first (this runs for every walker, car and bus as they move)
		var x := xz.x
		var z := xz.y
		var sat := _page_at(_seg_pages, _seg_ids, _cell(xz))
		for sj in _seg_ids[sat]:
			var i := _seg_ids[sat + 1 + sj]
			if _seg_trail[i] != 1:
				continue
			var o := i * 5
			if x < minf(_seg_tab[o], _seg_tab[o + 2]) - 2.75 or x > maxf(_seg_tab[o], _seg_tab[o + 2]) + 2.75 \
					or z < minf(_seg_tab[o + 1], _seg_tab[o + 3]) - 2.75 or z > maxf(_seg_tab[o + 1], _seg_tab[o + 3]) + 2.75:
				continue
			var d := xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, Vector2(_seg_tab[o], _seg_tab[o + 1]), Vector2(_seg_tab[o + 2], _seg_tab[o + 3])))
			if d < 2.05:
				return _trail_lift(xz)
			if d < 2.75:
				best = Y.shoulder
		var cat := _page_at(_cw_pages, _cw_ids, _gcell(xz))
		for cj in _cw_ids[cat]:
			var i := _cw_ids[cat + 1 + cj]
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
		if not sg[3]:
			continue
		var sd := xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, sg[0], sg[1]))
		if sd < 2.05:
			return _trail_lift(xz)
		if sd < 2.75:
			best = maxf(best, Y.shoulder)  # b93: the shoulder band, as the packed path above (props placed during the build)
	for e in _cws(_gcell(xz)):
		if xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, e[0], e[1])) < e[2]:
			best = maxf(best, Y.main_walk if e[3] == "zone" else Y.roads)
	return best

# The ground of the falls model (its banks, river bed and walks) at p, world height, else NAN: riders, the trail and everything
# that stands there follow the model, not the heightmap it hides (world/reedy_field.gd).
func falls_y(p: Vector2, under := false) -> float:
	var bench_y := _falls_bench_y(p, under)  # Falls district: authored flat path benches win over the 4 m DEM
	if not is_nan(bench_y):
		return bench_y
	return FIELD.ground(_falls_at(p)) + falls.origin.y if _in_falls(p) else NAN

func _falls_at(p: Vector2) -> Vector2:  # world -> the falls' own frame
	if _falls_inv == null:
		_falls_inv = falls.affine_inverse()
	var l: Vector3 = _falls_inv * Vector3(p.x, 0, p.y)
	return Vector2(l.x, l.z)

# --- Falls district path benches (Falls area; FallsDistrict registers them after it builds) ------------------------
# Bennett: "make the trails in Falls Park flat (the elevation data is too low resolution to depict flat paths next to
# steep walls)". FallsDistrict authors a level-across, graded-along height per path and registers the centre segments
# here; surface_y/ground_y then read the bench inside each corridor, so riders, NPCs and ribbons agree with the mesh.
var _bench_segs := []  # [a: Vector2, b: Vector2, ya: float, yb: float, half_w: float]
var _bench_grid := {}  # Vector2i (8 m cell) -> PackedInt32Array of segment indices
var _bench_rect := Rect2()  # union of all bench corridors: the cheap reject for surface_y
const BENCH_CELL := 8.0
func falls_bench_register(segs: Array) -> void:
	_bench_segs = segs
	_bench_grid.clear()
	_bench_rect = Rect2()
	for i in segs.size():
		var r := Rect2((segs[i][0] as Vector2) - Vector2.ONE * (float(segs[i][4]) + 0.2), Vector2.ONE * (float(segs[i][4]) * 2.0 + 0.4))
		r = r.expand((segs[i][1] as Vector2) + Vector2.ONE * (float(segs[i][4]) + 0.2)).expand((segs[i][1] as Vector2) - Vector2.ONE * (float(segs[i][4]) + 0.2))
		_bench_rect = r if _bench_rect.size == Vector2.ZERO else _bench_rect.merge(r)
	for i in segs.size():
		var e: Array = segs[i]
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		var pad: float = float(e[4]) + 0.1
		var lo := Vector2i(floori((minf(a.x, b.x) - pad) / BENCH_CELL), floori((minf(a.y, b.y) - pad) / BENCH_CELL))
		var hi := Vector2i(floori((maxf(a.x, b.x) + pad) / BENCH_CELL), floori((maxf(a.y, b.y) + pad) / BENCH_CELL))
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				var k := Vector2i(x, z)
				var arr: PackedInt32Array = _bench_grid.get(k, PackedInt32Array())
				arr.append(i)
				_bench_grid[k] = arr

func _falls_bench_y(p: Vector2, under := false) -> float:  # bench surface y under p, else NAN
	if falls!=null and (BISTRO.PATIO.has_point(p) or BISTRO.LOOKOUT.has_point(p)): return BISTRO.FLOOR
	if falls!=null and REEDY_STAGE.REGION.has_point(p):
		var stage:=REEDY_STAGE.floor_y(p)
		if not is_nan(stage): return stage
	if _bench_grid.is_empty() or not _bench_rect.has_point(p):
		return NAN
	var cell: PackedInt32Array = _bench_grid.get(Vector2i(floori(p.x / BENCH_CELL), floori(p.y / BENCH_CELL)), PackedInt32Array())
	var best := NAN
	var best_d := INF
	var best_core := false  # e[5]: a segment authored inside the core (the SRT slab, the stairs' paths): its level is the ground there
	for i in cell:
		var e: Array = _bench_segs[i]
		if e.size() > 6 and not Geometry2D.is_point_in_polygon(p, e[6]): continue
		if e.size() > 8 and e[8]:
			# The east-bank walk passes under the Main Street stair. As on
			# the bridge, ground_y picks the level nearer the rider's feet.
			if under and e.size() > 9 and e[9]: continue
			# The garden walk meets two paths at the plaza. As with
			# the player collider, the uppermost paved triangle wins.
			if e[8] is Plane:  # Liberty's west landing meets three edges at different grades.
				var face: Plane = e[8]
				return (face.d - face.normal.x * p.x - face.normal.z * p.y) / face.normal.y
			var y := SURVIVORS.paving_y(p, e)
			if is_nan(best) or y > best:
				best = y
				best_core = e[5]
			best_d = 0.
			continue
		var a: Vector2 = e[0]
		var ab: Vector2 = (e[1] as Vector2) - a
		var raw := (p - a).dot(ab) / maxf(ab.length_squared(), 1e-6)
		# On a turn each slab ends on the corner bisector. Points in the
		# outer wedge project beyond the segment even though they passed
		# the polygon test above. Give them the height of that shared end.
		# Segments without an explicit polygon still have rectangular caps.
		if e.size() <= 6 and (raw < 0.0 or raw > 1.0): continue
		var t := clampf(raw, 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		# Sampling past a path's physical width projected its height onto adjacent grass,
		# sometimes several metres above the bank. Keep the ground query on the slab.
		if d <= float(e[4]) and d < best_d:
			best_d = d
			var sample_t := ceilf(t * float(e[7])) / float(e[7]) if e.size() > 7 and int(e[7]) > 0 else t
			best = lerpf(float(e[2]), float(e[3]), sample_t)
			best_core = e.size() > 5 and bool(e[5])
	if not is_nan(best) and falls != null and not best_core and _in_falls(p):
		return NAN
	return best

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
var _falls_sidewalk_clip := PackedVector2Array()  # authored core's closed XZ footprint, for imported sidewalk tails

# The City sidewalk that joins Falls Park Trail tapers from its 16 cm street
# kerb to the authored path's 5.5 cm lift over the last 1.5 m outside the core.
# All other sidewalk vertices keep the ordinary lift.
func _falls_sidewalk_lift(p: Vector2) -> float:  # (b36: also the eased ends of walks cut off the trail, _walk_end_lift)
	return _walk_end_lift(p, _falls_sidewalk_lift_core(p))

func _falls_sidewalk_lift_core(p: Vector2) -> float:
	if falls == null or p.distance_squared_to(FALLS_SIDEWALK_JOIN) > 16.0:
		return Y.sidewalk
	var along: float = (p-FALLS_SIDEWALK_JOIN).dot((FALLS_SIDEWALK_OUT-FALLS_SIDEWALK_JOIN).normalized())
	if along < -1.8 or along > 1.5:
		return Y.sidewalk
	var closest := FALLS_SIDEWALK_JOIN + (FALLS_SIDEWALK_OUT-FALLS_SIDEWALK_JOIN).normalized()*maxf(along,0.0)
	if p.distance_squared_to(closest) > 1.8*1.8:
		return Y.sidewalk
	return lerpf(FALLS_WALK_LIFT,Y.sidewalk,clampf(along/1.5,0.0,1.0))
func _in_falls(p: Vector2) -> bool:  # on the falls model's own ground (it lies within 80 m of its origin)
	return falls != null and p.distance_squared_to(Vector2(falls.origin.x, falls.origin.z)) < 6400.0 and FIELD.inside(_falls_at(p), 0.001)

func _falls_upstream_bank(p: Vector2) -> bool:  # river pieces the model's own river replaces above the falls
	return falls != null and FALLS_RIVER.has_point(p)
const FALLS_RIVER := Rect2(-14, -28, 58, 90)

# --- spatial hash for scatter rejection ---------------------------------------------

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))

# b40 (Bennett: "several building models sit on the trail" toward Furman): a generated building whose footprint comes
# within the trail's half width (2 m) + 2 m of any trail centreline is not built (OSM / county footprints drawn a few m
# off). Landmarks and the downtown models are not touched (tools/check_b40_srt_buildings.gd reports any left).
const SRT_CLEAR := 4.0
# Real buildings the trail runs beside (checked on the SC RFA aerial, tools/b40_aerial_check.py): kept. Footprints under
# the city's downtown models (RiverPlace) are never removed here; the model draws them.
# b40 BRIDGES: (1308.6, 292.5) dropped: its 10 x 11 m box stood on the trail centreline (check_b40_srt_bridges: a wall
# across line 33, nothing there on the aerial but canopy).
const SRT_KEEP := [Vector2(111.7, 836.2), Vector2(14.8, 773.6), Vector2(92.6, 231.8)]
var srt_bld_removed := PackedVector2Array()
var srt_bld_info := PackedStringArray()
func trail_corridor_hit(fp: PackedVector2Array, clear: float) -> bool:
	if fp.size() < 3:
		return false
	var r := Rect2(fp[0], Vector2.ZERO)
	for q in fp:
		r = r.expand(q)
	r = r.grow(clear)
	var lo := _cell(r.position)
	var hi := _cell(r.end)
	var seen := {}
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for sg in _sg(Vector2i(x, y)):
				if not sg[3]:
					continue
				var a: Vector2 = sg[0]
				var b: Vector2 = sg[1]
				var key := Vector4(a.x, a.y, b.x, b.y)
				if seen.has(key):
					continue
				seen[key] = true
				if not r.intersects(Rect2(a, Vector2.ZERO).expand(b)):
					continue
				if Geometry2D.is_point_in_polygon(a, fp) or Geometry2D.is_point_in_polygon(b, fp):
					return true
				for i in fp.size():
					var e0: Vector2 = fp[i]
					var e1: Vector2 = fp[(i + 1) % fp.size()]
					if Geometry2D.segment_intersects_segment(a, b, e0, e1) != null:
						return true
					var d := minf(minf(e0.distance_to(Geometry2D.get_closest_point_to_segment(e0, a, b)), e1.distance_to(Geometry2D.get_closest_point_to_segment(e1, a, b))),
						minf(a.distance_to(Geometry2D.get_closest_point_to_segment(a, e0, e1)), b.distance_to(Geometry2D.get_closest_point_to_segment(b, e0, e1))))
					if d < clear:
						return true
	return false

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
var _seg_pages := {}
var _seg_ids := PackedInt32Array([0])
var _seg_tab := PackedFloat32Array()
var _seg_trail := PackedByteArray()
var _cw_pages := {}
var _cw_ids := PackedInt32Array([0])
var _cw_tab := PackedFloat32Array()
var _cw_ki := PackedByteArray()
var _cw_kinds := PackedStringArray()
func _sg(k: Vector2i) -> Array:
	if not _packed:
		return seg_grid.get(k, [])
	var out := []
	var at := _page_at(_seg_pages, _seg_ids, k)
	for j in _seg_ids[at]:
		var i := _seg_ids[at + 1 + j]
		var o := i * 5
		out.append([Vector2(_seg_tab[o], _seg_tab[o + 1]), Vector2(_seg_tab[o + 2], _seg_tab[o + 3]), _seg_tab[o + 4], _seg_trail[i] == 1])
	return out

func _cws(k: Vector2i) -> Array:
	if not _packed:
		return _cw.get(k, [])
	var out := []
	var at := _page_at(_cw_pages, _cw_ids, k)
	for j in _cw_ids[at]:
		var i := _cw_ids[at + 1 + j]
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
	_seg_ids = _pack_cell_pages(out, _seg_pages)
	seg_grid.clear()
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
	_cw_ids = _pack_cell_pages(out, _cw_pages)
	_cw.clear()
	_cw_tab = tab
	_cw_ki = ki
	_cw_kinds = kinds
	if not _inv_cells.is_empty():
		# Re-bucket 8 m cells into 16 m cells (> INV_CLEAR) with 8x8 pages to avoid sparse page bloat.
		var cells16 := {}
		for pts: PackedVector2Array in _inv_cells.values():
			for q: Vector2 in pts:
				var c16 := Vector2i(floori(q.x / 16.0), floori(q.y / 16.0))
				var arr: PackedVector2Array = cells16.get(c16, PackedVector2Array())
				arr.append(q)
				cells16[c16] = arr
		_inv_pages.clear()
		_inv_meta = PackedInt32Array([0, 0])
		_inv_pts = PackedVector2Array()
		for cell: Vector2i in cells16:
			var pts: PackedVector2Array = cells16[cell]
			var key := Vector2i(cell.x >> 3, cell.y >> 3)
			var page: int = _inv_pages.get(key, 0)
			if page == 0:
				page = _inv_meta.size()
				_inv_pages[key] = page
				_inv_meta.resize(page + 64)
			var entry := _inv_meta.size()
			_inv_meta[page + ((cell.x & 7) << 3) + (cell.y & 7)] = entry
			_inv_meta.append(_inv_pts.size())
			_inv_meta.append(pts.size())
			_inv_pts.append_array(pts)
		_inv_cells.clear()
	if not _keep_grid.is_empty():
		var kmap := {}
		var kcells := {}
		_keep_pts = PackedVector2Array()
		_keep_off = PackedInt32Array([0])
		for cell: Vector2i in _keep_grid:
			var arr := PackedInt32Array()
			for ring: PackedVector2Array in _keep_grid[cell]:
				var ri: int = kmap.get(ring, -1)
				if ri < 0:
					ri = _keep_off.size() - 1
					kmap[ring] = ri
					_keep_pts.append_array(ring)
					_keep_off.append(_keep_pts.size())
				arr.append(ri)
			kcells[cell] = arr
		_keep_ids = _pack_cell_pages(kcells, _keep_pages)
		_keep_grid.clear()
	_packed = true

# audio.gd surface sounds: is xz on a road or trail (within its clearance)?
func on_road(xz: Vector2) -> bool:
	for sg in _sg(_cell(xz)):
		if xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, sg[0], sg[1])) < sg[2]:
			return true
	return false

# b33: is xz on a drawn carriageway (the real ribbon half width, parking bands included; "zone" walk bands are not)?
# Street furniture placed from OSM sidewalks / fixed offsets checks this so nothing stands in a lane (S Main St by Falls Park).
func in_carriageway(xz: Vector2, margin := 0.0) -> bool:
	for e in _cws(_gcell(xz)):
		if e[3] != "zone" and xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, e[0], e[1])) < e[2] + margin:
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

func _free_spot(p: Vector2, check_roads := true, skip := PackedVector2Array()) -> bool:
	if BISTRO.clear(p,.35) or COTTAGE.clear(p,.35) or SURVIVORS.reserved(p) or QUARRY.clear(p,.35) or REEDY_STAGE.clear(p,.45): return false
	if not is_nan(preload("res://world/camperdown_plaza.gd").floor_y(p)): return false
	if in_one_plaza(p) or _in_east_court(p) or WELBORN.in_patio(p):return false
	if check_roads and _on_parking(p):
		return false
	if not FOCUS.contains(p):
		return false
	if _in_falls(p) and not _falls_plant:
		return false
	var c := _cell(p)
	for poly in bld_grid.get(_gcell(p), []):
		if not skip.is_empty() and poly.size() == skip.size() and poly == skip:
			continue  # b39 fixup: a keep ring indexed as a footprint (the district lot) that this caller may use
		if _falls_plant and Geometry2D.is_point_in_polygon(Vector2(falls.origin.x, falls.origin.z), poly):
			continue  # b40: the falls_park / liberty_bridge glb rects themselves (their banks are being planted)
		if Geometry2D.is_point_in_polygon(p, poly):
			return false
	if check_roads:
		if _packed:  # after the build (the lazy forest): the packed table, no per-entry Arrays
			var sat := _page_at(_seg_pages, _seg_ids, c)
			for sj in _seg_ids[sat]:
				var i := _seg_ids[sat + 1 + sj]
				var o := i * 5
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(_seg_tab[o], _seg_tab[o + 1]), Vector2(_seg_tab[o + 2], _seg_tab[o + 3]))) < _seg_tab[o + 4]:
					return false
			return true
		for sg in _sg(c):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])) < sg[2]:
				return false
	return true

# --- nature --------------------------------------------------------------------------

# b40 HERO: falls_core.glb (the gorge) brings no planting, and every scatter skips its footprint, so the banks below the
# Liberty Bridge were one bare lawn slope; DJI (parks/Falls Park) shows them wooded. data/falls_landscape.json
# (tools/falls_planting_2026.py: off water, stones, walks and walls, the view of the falls kept open) is planted through the usual
# _tree / _shrub / _ground. Its own seed, the shared rng restored after, so the rest of the city's scatter is unchanged.
const HONOR_PLAZA := true  # b40: Honor Tower's mulch bed and spiral paths (world/honor_plaza.gd)
var hero_plants: Array = []  # b40: [x, z, kind] low plantings from hero dressings (honor_plaza.gd), planted in _falls_planting
const FALLS_PLANTING := true  # b40: false = the b39 bare banks (pending Bennett's approval)
var _falls_plant := false
func _falls_planting():
	var st := rng.state
	rng.seed = 4041
	for t in hero_plants:
		if t[2] == "shrub": _shrub(Vector2(t[0], t[1]))
		else: _ground(str(t[2]), Vector2(t[0], t[1]))
	rng.state = st
	var f := "res://data/falls_landscape.json"
	if not FALLS_PLANTING or falls == null or not FileAccess.file_exists(f):
		return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(f))
	st = rng.state
	rng.seed = 4040
	_falls_plant = true
	var n := [0, 0, 0]
	for t in d.get("trees", []):
		n[0] += int(_tree(Vector2(t[0], t[1]), str(t[2]), str(t[3]) if t.size() > 3 else ""))
	for t in d.get("shrubs", []):  # [x, z, kind]: round / flowering only (a clipped hedge reads wrong on a wild bank)
		var q := Vector2(t[0], t[1])
		if t.size() > 2 and _has(FOLIAGE % str(t[2])) and nature.get("_shrubs", 0) < SHRUB_CAP and _free_spot(q):
			nature.get_or_add(str(t[2]), []).append(_yaw(q, rng.randf_range(0.8, 1.2)))
			nature._shrubs = nature.get("_shrubs", 0) + 1
			n[1] += 1
	for t in d.get("ground", []):
		_ground(str(t[2]), Vector2(t[0], t[1]))
		n[2] += 1
	_falls_plant = false
	rng.state = st
	stats.falls_planting = n

func _plant_at(p:Vector2,up:=0.0)->Vector3:
	# Nature beside the Main St trail slot belongs to the lower bank, never
	# the elevated road interpolation. Trees/colliders/LODs share this anchor.
	var lower := p.distance_to(Vector2(-38.4,-27))<55 and not _on_street(p)
	return _at(p,up,lower)
func _yaw(p: Vector2, scale := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale), _plant_at(p))

func _age() -> String:
	var r := rng.randi() % 100
	return "young" if r < AGES[0][1] else ("medium" if r < AGES[0][1] + AGES[1][1] else "mature")

# One tree: species by place, pine above PINE_M, 20% red maple mixed in everywhere else; medium and
# mature trunks collide (0.3 m cylinder).
func _tree(p: Vector2, species: String, age := "", mature_verge := false) -> bool:   # an age given: exactly this tree, no mixing
	_lt()
	if nature.get("_trees", 0) >= TREE_CAP or _near_inv(p) or not _free_spot(p) or _tree_on_road(p) or _tree_on_walk(p):
		return false
	if terrain.height(p.x, p.y) + terrain.meta.ground_m > PINE_M:
		species = "loblolly_pine"
	elif age == "" and species != "main_st_oak" and rng.randf() < 0.2:
		species = "red_maple"
	if age == "": age = "mature" if species == "main_st_oak" else _age()
	if species == "main_st_oak": species = "willow_oak"
	if not _late_segs.is_empty() and (age == "young" or species == "crepe_myrtle" or species == "dogwood") \
			and _on_late_way(p, LATE_CROWN[AGE_NAMES.find(age)] * 1.15, true):
		return false  # a low crown over a late way's lane
	var sc := rng.randf_range(0.85, 1.15)
	var cp := _crown_spot(p, species + "_" + age, sc)  # b40 POLISH2: no crown at head height over a walk
	if cp == Vector2.INF:
		rng.randf()  # the yaw _yaw would have drawn: the rest of the scatter stays as it was
		crown_walk_stats.dropped += 1; crown_walk_stats["scatter_" + species + "_" + age] = crown_walk_stats.get("scatter_" + species + "_" + age, 0) + 1
		return false
	p = cp
	if _in_river_water(p) or _in_pond(p) or _story_clear(p):
		# b93: a trunk in the drawn river, or at a Story spot. The yaw _yaw would have drawn, and the spot kept reserved (as a planted trunk's
		# would be), leave the rest of the city's scatter exactly as it was.
		rng.randf()
		_inv_cells.get_or_add(Vector2i((p / 8.0).floor()), PackedVector2Array()).append(p)
		stats.trees_in_river = int(stats.get("trees_in_river", 0)) + 1
		return true  # (as planted: callers that count plantings try no extra spot, so the sequence stays the same)
	# Honor the neighborhood age bias after the ordinary placement draws.
	# Preserve small replacements unless they displace a large aerial crown.
	if mature_verge and species == "willow_oak" and age != "mature" \
			and (age == "medium" or (StreetCanopy.displaced_peak(self, p) and _walk_segs_near(p, 0.5).is_empty())) \
			and StreetCanopy.oak_fits(self, p, sc) and _crown_over_walk(p, "willow_oak_mature", sc) == Vector2.ZERO:
		age = "mature"
	if _near_fitted_walk(p) or _overpass_crown(p, species + "_" + age, sc):
		# Keep the same yaw, reservations and leaf-litter draws through scatter.
		rng.randf()
		_omitted_litter_trees.append(tree_spots.size())
		tree_spots.append(p)
		tree_species.append(species + "_" + age)
		_inv_cells.get_or_add(Vector2i((p / 8.0).floor()), PackedVector2Array()).append(p)
		return true
	nature.get_or_add(species + "_" + age, []).append(_yaw(p, sc))
	nature._trees = nature.get("_trees", 0) + 1
	tree_spots.append(p)
	tree_species.append(species + "_" + age)
	_inv_cells.get_or_add(Vector2i((p / 8.0).floor()), PackedVector2Array()).append(p)  # the aerial forest skips spots near it
	if age != "young":
		var trunk := CylinderShape3D.new()
		trunk.radius = 0.3
		trunk.height = 4.0
		_collide(trunk, Transform3D(Basis(), _plant_at(p, 2.0)))
	return true

# b93: is p in the river's drawn water (the 14 m ribbon at its flat level, not up a bank that rises out of it)?
# 96 scattered trunks stood in the Reedy (Unity Park, by the Auro bridge, Cleveland Park) before this.
# Trees can move a few metres away from a walk during planting. Check
# their final positions against the actual pond outlines as well.
var _pond_grid := {}
func _index_ponds(polygons: Array):
	_pond_grid.clear()
	for list in polygons:
		if list.size()<3: continue
		var poly := PackedVector2Array(list.map(_v2))
		var bounds := Rect2(poly[0],Vector2.ZERO)
		for point in poly: bounds = bounds.expand(point)
		for i in range(floori(bounds.position.x/64.),floori(bounds.end.x/64.)+1):
			for j in range(floori(bounds.position.y/64.),floori(bounds.end.y/64.)+1):
				_pond_grid.get_or_add(Vector2i(i,j),[]).append(poly)

func _in_pond(p: Vector2) -> bool:
	var cell := Vector2i(floori(p.x/64.),floori(p.y/64.))
	if _pond_grid.has(cell):
		for poly in _pond_grid[cell]:
			if Geometry2D.is_point_in_polygon(p,poly): return true
	return false

var _river_tree_grid := {}
var _falls_near := Rect2()
func _in_river_water(p: Vector2, margin := 0.6) -> bool:
	if LITTLE_CREEK.BOUNDS.has_point(p) and LITTLE_CREEK.channel(p, margin): return true
	if RICHLAND_CREEK.BOUNDS.has_point(p) and RICHLAND_CREEK.channel(p, margin): return true
	if _river_lines.is_empty():
		return false
	if _river_tree_grid.is_empty():
		if OS.get_thread_caller_id() != OS.get_main_thread_id():
			return false  # the forest workers read it; the main thread builds it (_forest_emit) before they start
		_falls_near = Rect2(falls.origin.x, falls.origin.z, 0, 0).grow(155.0) if falls != null else Rect2()
		_river_tree_grid[Vector2i(1 << 20, 0)] = []
		for l: PackedVector2Array in _river_lines:
			for i in l.size() - 1:
				var r := Rect2(l[i], Vector2.ZERO).expand(l[i + 1]).grow(8.0)
				for x in range(floori(r.position.x / 32.0), floori(r.end.x / 32.0) + 1):
					for z in range(floori(r.position.y / 32.0), floori(r.end.y / 32.0) + 1):
						_river_tree_grid.get_or_add(Vector2i(x, z), []).append([l[i], l[i + 1]])
	if _falls_near.has_point(p) and not is_nan(FIELD.water(_falls_at(p))): return true  # the falls model's pools and its wide river
	for sg in _river_tree_grid.get(Vector2i(floori(p.x / 32.0), floori(p.y / 32.0)), []):
		var c := Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])
		if p.distance_to(c) < 7.0 + margin and not _in_falls(p):
			if terrain.height(p.x, p.y) < river_level(c, sg[1] - sg[0]) + Y.river + 0.3:
				return true
	return false

# The spot moved out to the water's edge (the bank side of the nearest river segment), when it is in the drawn water;
# INF when the edge there is a road, a walk or a building.
func _river_bank_spot(p: Vector2) -> Vector2:
	if not _in_river_water(p):
		return p
	for sg in _river_tree_grid.get(Vector2i(floori(p.x / 32.0), floori(p.y / 32.0)), []):
		var c := Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])
		if p.distance_to(c) < 7.6 and p.distance_to(c) > 0.01:
			var q := c + (p - c).normalized() * 7.8
			if not _in_river_water(q) and not _tree_on_road(q) and not in_carriageway(q, 0.5) and _free_spot(q):
				return q
	return Vector2.INF  # no dry spot at the edge: left out

# b93: no tree trunk within STORY_TREE_CLEAR m of a Story meeting / doorstep spot (data/content/story_places.json): the
# chase camera framed Mike's door and the McHan Street doorsteps through a trunk 2-3 m behind the rider. Trees only (no
# keep ring: a ring is also a building footprint). Read-only by the forest workers once built here.
const STORY_TREE_CLEAR := 4.0
var _story_clear_grid := {}
func _story_clear_index():
	_story_clear_grid.clear()
	var f := "res://data/content/story_places.json"
	var d = JSON.parse_string(FileAccess.get_file_as_string(f)) if FileAccess.file_exists(f) else null
	if not d is Dictionary:
		return
	for k in d:
		var e = d[k]
		if not e is Dictionary:
			continue
		for key in ["xz", "face_xz"]:
			var q = e.get(key)
			if q is Array and q.size() >= 2:
				var v := Vector2(float(q[0]), float(q[1]))
				_story_clear_grid.get_or_add(Vector2i((v / 16.0).floor()), PackedVector2Array()).append(v)

# The zoo (world/zoo.gd) keeps its viewing lawns open too: a trunk there stood between the visitors and the animals,
# and others grew through the roofs.
const ZOO_GROUNDS := Rect2(1117, -244, 269, 190)
const ZOO_CLEAR: Array[Rect2] = [
	Rect2(1355, -244, 31, 21), Rect2(1297, -197, 40, 16), Rect2(1297, -181, 28, 11),  # Asian yards, giraffe's yard, its lawn
	Rect2(1137, -186.5, 22, 18.5), Rect2(1141, -169, 14, 11), Rect2(1317, -215, 16, 12),  # Ektopia, its steps, the barn
	Rect2(1162.5, -191, 15, 12), Rect2(1221, -111.5, 18, 13), Rect2(1129.5, -64.5, 11, 9),  # gifts, education, classroom
	Rect2(1118, -181.5, 14, 11), Rect2(1189.5, -197.5, 21, 15.5)]  # farmyard barn, aviary

func _story_clear(p: Vector2) -> bool:
	if preload("res://world/north_town.gd").open_view(p): return true  # the shore of Lake Placid
	if ZOO_GROUNDS.has_point(p):
		for spot in ZOO_CLEAR:
			if spot.has_point(p):
				return true
	if _story_clear_grid.is_empty():
		return false
	var c := Vector2i((p / 16.0).floor())
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for q: Vector2 in _story_clear_grid.get(c + Vector2i(dx, dz), PackedVector2Array()):
				if q.distance_squared_to(p) < STORY_TREE_CLEAR * STORY_TREE_CLEAR:
					return true
	return false

# Shrubs have their own cap (they took the whole GROUND_CAP from the grass, ferns and flowers once every house had some).
const SHRUB_CAP = 14000
func _shrub(p: Vector2):
	_lt()
	if nature.get("_shrubs", 0) < SHRUB_CAP and _free_spot(p):
		var plant := _yaw(p, rng.randf_range(0.8, 1.2))
		if not _reserved_apron(p):
			nature.get_or_add(SHRUBS[rng.randi() % SHRUBS.size()], []).append(plant)
			nature._shrubs = nature.get("_shrubs", 0) + 1

# Leave the Mayberry flare, the Roger C. Peace pavilion and the Unity Park road
# bridge sidewalks clear without disturbing the scatter sequence.
const PAVILION_CENTER:=Vector2(-1219.437,-864.829)
var _mayberry_clear := PackedVector2Array()
func _reserved_apron(p:Vector2)->bool:
	if GARDEN_PATHS.at_entrance(p): return true
	if VILLAGE.BOUNDS.grow(5.).has_point(p) and VILLAGE.beside_lawn_path(p): return true
	if LITTLE_CREEK.BOUNDS.has_point(p) and LITTLE_CREEK.apron(p): return true
	if RICHLAND_CREEK.BOUNDS.has_point(p) and RICHLAND_CREEK.channel(p, 1.65): return true
	if p.distance_squared_to(UNITY_GROUNDS.MAYBERRY_FORK) < 16.*16.:
		return Geometry2D.is_point_in_polygon(p, _mayberry_clear)
	if p.distance_squared_to(Vector2(-824.5, -479.8)) < 24. * 24.:
		var a := Vector2(-819.1, -490.0); var b := Vector2(-830.0, -469.7)
		var dir := (b - a).normalized(); var rel := p - a
		var u := rel.dot(dir); var v := absf(rel.x * -dir.y + rel.y * dir.x)
		if u >= -2.0 and u <= a.distance_to(b) + 2.0 and v <= 6.8: return true
	if p.distance_squared_to(Vector2(-1393.1, -1008.6)) < 24. * 24.:
		var a := Vector2(-1385.5, -1015.3); var b := Vector2(-1400.7, -1001.8)
		var dir := (b - a).normalized(); var rel := p - a
		var u := rel.dot(dir); var v := absf(rel.x * -dir.y + rel.y * dir.x)
		if u >= -2.0 and u <= a.distance_to(b) + 2.0 and v <= 8.5: return true
	if ROAD_SPANS.river_street(p) < 6.5: return true
	if p.distance_squared_to(PAVILION_CENTER)>48.: return false
	var d:=p-PAVILION_CENTER
	return absf(d.dot(Vector2(.859225,.511598)))<5.1 and absf(d.dot(Vector2(.511598,-.859225)))<4.3

func _ground(id: String, p: Vector2):
	_lt()
	if nature.get("_ground", 0) < GROUND_CAP and _free_spot(p):
		var plant:=_yaw(p, rng.randf_range(0.8, 1.25))
		if not _reserved_apron(p): nature.get_or_add(id, []).append(plant)
		nature._ground = nature.get("_ground", 0) + 1

# Use the hand-simplified near tree on the Low/mobile profile where one was authored.
# A few external species intentionally keep their source mesh until a matching low asset exists.
func _tree_near_mesh(id: String) -> String:
	if Canopy.is_limbed(id):
		return TREE_PS2 % id  # b41 TREES2: virtual, Canopy.src -> the canopy glb
	if fx_quality == "Ultra" and _has(FOLIAGE % id):
		return FOLIAGE % id
	var ps2 := TREE_PS2 % id  # trees round: the PS2-budget near tree on every tier
	if not trees_legacy and _has(ps2):
		return ps2
	var low := FOLIAGE % (id + "_low")
	return low if fx_quality in ["Basic", "Low"] and _has(low) else FOLIAGE % id

# LOD1 glb of a tree id: the PS2 one, else the v2 importer-LOD one, "" when neither exists.
func _lod1_path(id: String) -> String:
	if Canopy.is_limbed(id):
		return TREE_PS2 % (id + "_lod1")  # b41 TREES2: virtual, Canopy.src -> the canopy glb
	var p := TREE_PS2 % (id + "_lod1")
	if not trees_legacy and _has(p):
		return p
	p = FOLIAGE % (id + "_lod1")
	return p if _has(p) else ""

var _tmeta := {}
func _tree_meta() -> Dictionary:  # ps2/tree_meta.json: id -> {height_m, crown_radius_m, tris, tris_lod1}
	if _tmeta.is_empty() and FileAccess.file_exists(TREE_META):
		var d = JSON.parse_string(FileAccess.get_file_as_string(TREE_META))
		if d is Dictionary:
			_tmeta = d
	return _tmeta

# Read-only tables for the forest workers (a worker must not touch _has / _heights, which the main thread writes):
# filled once by _tree_tables() before any tile builds. _tt_h id -> height; _tt_l1 species -> [lod1 path, reference id];
# _tt_card species -> [card id, its tree height]; _tt_imp id -> tree height for card scaling (-1 none).
var _tt_h := {}
var _tt_l1 := {}
var _tt_card := {}
var _tt_imp := {}
var _tt_famcard := {}  # card family -> [card id, its tree height]
var _tt_near := {}   # species -> true when it has a ps2 near mesh (the near tier is per species)
var _tt_ready := false
var _birch_ok := -1
func _tree_tables():
	if _tt_ready:
		return
	_tt_ready = true
	_birch_ok = int(_has(FOLIAGE % "river_birch_mature"))
	var table_ids := FOREST_IDS.duplicate()
	if Canopy.on():
		for id in FOREST_IDS:
			var lid := Canopy.limbed_id(id)
			if lid != "" and not table_ids.has(lid):
				table_ids.append(lid)
	for id in table_ids:
		var sp: String = id.substr(0, id.rfind("_"))
		_tt_h[id] = _height_c(FOLIAGE % id)
		_tt_imp[id] = _imp_height(id)
		if not _tt_l1.has(sp):
			for a in ["medium", "mature", "young"]:
				var p := _lod1_path(sp + "_" + a)
				if p != "":
					_tt_l1[sp] = [p, sp + "_" + a]
					break
		if _near_ref(sp) != "":
			_tt_near[sp] = true
		if not _tt_card.has(sp):
			var cid := _card_id(sp)
			if cid != "":
				_tt_card[sp] = [cid, _imp_height(cid)]
				_tt_famcard[cid.substr(0, cid.rfind("_"))] = [cid, _imp_height(cid)]

# Near tier per species (fewer MultiMeshes): the species' medium near mesh, every age's instances scaled to their own height.
# "" when the species has no ps2 near mesh (that id keeps its own near MultiMesh).
func _near_ref(sp: String) -> String:
	if trees_legacy or Canopy.is_limbed(sp):  # b41 TREES2: limbed ages differ in shape: one near MultiMesh per id
		return ""
	if trees_legacy:
		return ""
	var p := FOLIAGE % (sp + "_medium") if fx_quality == "Ultra" else TREE_PS2 % (sp + "_medium")
	return p if _has(p) else ""
func _is_age_id(key: String) -> bool:
	return key.ends_with("_young") or key.ends_with("_medium") or key.ends_with("_mature")
# id (<species>_<age>) -> transforms  ==>  key -> [near path, transforms]; key = species when it has a ps2 near mesh, else the id.
func _near_by_species(ids: Dictionary) -> Dictionary:
	var out := {}
	for id in ids:
		var sp: String = id.substr(0, id.rfind("_"))
		var ref := _near_ref(sp)
		if ref == "":
			out[id] = [_tree_near_mesh(id), ids[id]]
			continue
		var e: Array = out.get_or_add(sp, [ref, []])
		var k: float = _height_c(FOLIAGE % id) / maxf(_height_c(FOLIAGE % (sp + "_medium")), 0.01)
		if is_equal_approx(k, 1.0):
			e[1].append_array(ids[id])
		else:
			for x: Transform3D in ids[id]:
				e[1].append(x.scaled_local(Vector3.ONE * k))
	return out

# Crossfade windows (see the consts): [range begin, range end, end margin, begin margin, MultiMesh cell m] per tier.
func _cmid(t: Dictionary) -> float:  # near cards (64 m cells) hand over to far cards (128 m cells) here
	return float(t.young) + 0.35 * (float(t.fade) - float(t.young))
func _vis_near(t: Dictionary) -> Array:
	if trees_legacy:
		return [0.0, t.full, 0.0, 0.0, TREE_NEAR_CELL]
	return [0.0, t.full + TREE_XF0, TREE_XF0, 0.0, TREE_NEAR_CELL]
func _vis_lod1(t: Dictionary) -> Array:
	if trees_legacy:
		return [t.full, t.young, 0.0, 0.0, TREE_NEAR_CELL]
	return [t.full - TREE_XF0, t.young + TREE_XF1, TREE_XF1, TREE_XF0, TREE_NEAR_CELL]
func _vis_shadow(t: Dictionary) -> Array:  # [] = none: the ps2 near tree is cheap enough to cast its own shadow (fewer MultiMeshes)
	if not trees_legacy:
		return []
	return [0.0, t.full, 0.0, 0.0, TREE_NEAR_CELL]
func _vis_card1(t: Dictionary) -> Array:
	if trees_legacy:
		return [t.young, t.fade, t.margin, 0.0, CELLS.trees]
	return [t.young - TREE_XF1, _cmid(t) + TREE_CARD_LAP, TREE_XF2, TREE_XF1, TREE_NEAR_CELL]
func _vis_card2(t: Dictionary) -> Array:  # [] = none (legacy: one card layer)
	if trees_legacy:
		return []
	# b32: with the far field on, a built tile's far cards reach the far field's horizon (the far field draws a tile's trees
	# only while the tile is not built, so a built tile must draw all of its own out to there)
	return [_cmid(t) - TREE_CARD_LAP, far_card_end(t) + (FAR_TREE_LAP if far_radius() > 0.0 else 0.0), t.margin, TREE_XF2, CELLS.trees]
# b32: the far cards' own end; with the far field on, its per-tile card layer takes over from here (measured at the tile centre),
# and the cells keep drawing FAR_TREE_LAP further (a 128 m cell's centre is within 90.5 m of its tile's): the two layers draw
# identical cards in the overlap, so no gap and nothing visible doubles
const FAR_TREE_LAP := 100.0
func far_card_end(t: Dictionary) -> float:
	return maxf(float(t.fade), 780.0 if density >= 1.0 else 520.0)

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

# The restored banks in Unity Park. Use the mapped channel, keeping the
# foot of each bridge and all paths open. Its own RNG leaves every existing
# inventory tree, collectible, traffic seed and flower location undisturbed.
func _in_unity_garden(line: Array) -> bool:
	for point in line:
		if UNITY_GARDEN.has_point(_v2(point)): return true
	return false

var _unity_waterline := {}
func _unity_river_garden(lines: Array) -> Dictionary:
	if server: return {}
	var local := lines.filter(_in_unity_garden)
	var plants := RandomNumberGenerator.new()
	plants.seed = 20328
	var groups := {"winterberry": [], "river_stone": [], "switchgrass": []}
	var small: bool = fx_quality in ["Basic","Low","Mobile"]
	_along(local, 1.01, func(p: Vector2, n: Vector2):
		if not UNITY_GARDEN.has_point(p): return
		var water := river_level(p,n.orthogonal()) + float(Y.river)
		for side in [-1.,1.]:
			# Pockets rather than a fence. Let the rider see the water between them.
			var show := sin(p.x*.118 + p.y*.10 + side * 1.27)
			var cycle := cos(p.y*.34 + p.x*.186 + side * 3.59)
			var dense := show + cycle * .4 + plants.randf_range(-.32,.32)
			var out: Vector2 = n * side
			# The old channel is several metres off the surveyed centreline
			# beside the stadium. Follow the actual foot of each bank.
			var shore := _bank_distance(p, out, water)
			if dense > -.55 and (not small or dense > -.27):
				var name := "winterberry" if (plants.randf() < .63 and dense > -.072) else "switchgrass"
				_bank_piece(groups[name], p + out * (shore + plants.randf_range(.08,.94)),
					plants.randf_range(.637,1.04) + maxf(dense,0.)*.218, plants)
			if show < .61 and cycle > -.764:
				_bank_piece(groups.river_stone, p + out * (shore + plants.randf_range(-.43, .74)),
					plants.randf_range(.79, 1.275), plants)
				# Small groups at the waterline leave space between the reeds.
				if not small and cycle > .31:
					_bank_piece(groups.river_stone, p + out * (shore - plants.randf_range(.72, 1.1)),
						plants.randf_range(.637, .889), plants)
			if not small and cycle > .285:
				_bank_piece(groups.switchgrass, p + out * (shore + plants.randf_range(1.38,2.28)),
					plants.randf_range(.704,1.08), plants)
	)
	if not OS.has_feature("web"): LITTLE_CREEK.banks(self, groups, small)
	return groups

# Cache the waterline survey. Fit the steeper upper bank to the active
# render grid after loading, since a Terrain3D bake can run on streamed
# ground. Combine both sets before creating the three MultiMesh batches.
func _unity_banks(trails: Array):
	if _unity_waterline.is_empty(): return
	var groups := _unity_waterline
	_unity_waterline = {}
	var small := fx_quality in ["Basic","Low","Mobile"]
	if not groups.river_stone.is_empty():
		UNITY_TRAIL_BRIDGES.banks(terrain, groups, small)
	UNITY_GROUNDS.auro_bank(terrain, trails, groups, small)
	for id in groups:
		_multimesh("nature_"+id, "res://world/market/%s.res" % id, groups[id], "grass",
			[0., maxf(tier.ground * 1.48, 76.0), tier.gmargin])

static func _unity_water(p: Vector2) -> bool:
	# From the SRT29 bank upstream of Willard to Westfield.
	# Only the Reedy runs through this box (world.json river 0, 25, 33).
	return p.x > -1497. and p.x < -550. and p.y > -1086. and p.y < -326.

func _bank_distance(center: Vector2, out: Vector2, water: float) -> float:
	var lo := 2.6
	var hi := 7.72
	for i in 4:
		var mid := (lo + hi) * .5
		var q := center + out * mid
		if terrain.height(q.x,q.y) > water + .12:
			hi = mid
		else:
			lo = mid
	return hi

func _bank_piece(group: Array, at: Vector2, scale: float, r: RandomNumberGenerator):
	if not _free_spot(at) or _on_bridge(at, 4.2) >= 0 or _tree_on_walk(at): return
	var q := Vector3(at.x, terrain.height(at.x,at.y)+.08, at.y)
	var rotation := Basis(Vector3.UP, r.randf()*TAU)
	group.append(Transform3D(rotation.scaled(Vector3.ONE * scale), q))

# v2 foliage by land use (docs: round B). Densities scale with `density`.
#  parks: willow oak 1/120 m2, groundcover 1/40 m2; downtown streets: willow oak rows every 15 m;
#  Main St downtown + Travelers Rest: crepe myrtle every 10 m; houses: southern magnolia beside 30%;
#  trail: tree rows 5 m out every 12 m, groundcover both edges (3.1-3.8 m) every 4 m, wildflowers every 9 m;
#  Reedy banks: river cane / fern every 6 m; above 350 m: loblolly pine forest on a jittered 32 m grid.
func _scatter(parks: Array, w: Dictionary):
	if not ResourceLoader.exists(FOLIAGE % "willow_oak_mature"):
		return
	var scatter_at := Time.get_ticks_usec()
	stats.scatter_stages_ms = {}
	rng.seed = 7
	main_st_trees = PackedVector2Array()
	var d := density
	_tree_walk_index(w)
	preload("res://world/residential.gd").walks(self)
	_street_steps.clear()
	_inventory_trees()
	if not OS.has_feature("web"): MEMORIAL.plant(self)
	var ul: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/unity_landscape.json"))
	var ul_mask := _park_mask(ul.map(_v2), w)
	for point in ul:
		if _park_wooded(_v2(point), ul_mask):  # b39: the four lawn groves were invented; only the bank-side ones stay
			_tree(_v2(point), "willow_oak")
	_falls_planting()  # b40 HERO: the Falls Park banks (falls_core.glb has no planting markers)
	stats.scatter_stages_ms["inventory_trees"] = (Time.get_ticks_usec() - scatter_at) / 1000.0
	scatter_at = Time.get_ticks_usec()
	for g in gardens:  # Resolve legacy planting markers against the current paths and ground.
		var planting := Vector2(g.x, g.z)
		if _in_keep(planting) or _tree_on_road(planting): continue
		var sp := "crepe_myrtle" if gardens.find(g) % 2 == 0 else "southern_magnolia"
		var age := _age()
		var xf := _yaw(Vector2(g.x, g.z), rng.randf_range(0.9, 1.1))
		var cp := _crown_spot(planting, sp + "_" + age, xf.basis.get_scale().x)  # b40 POLISH2: no crown at head height over a walk
		if cp == Vector2.INF:
			crown_walk_stats.dropped += 1; crown_walk_stats.garden = crown_walk_stats.get("garden", 0) + 1
			continue
		planting = cp
		xf.origin = _plant_at(planting)
		nature.get_or_add(sp + "_" + age, []).append(xf)
		nature._trees = nature.get("_trees", 0) + 1
	stats.garden_trees = gardens.size()
	stats.crown_walk = crown_walk_stats.duplicate()
	var lawns := []  # b39: [polygon, rect, mask] per park: street / trail tree rows skip its open lawn too
	for poly in parks:
		var pts := PackedVector2Array(poly.map(_v2))
		var r := Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			r = r.expand(q)
		var area := _area(pts)
		var mask := _park_mask(Array(pts), w)
		lawns.append([pts, r, mask])
		for kind in [["tree", 300.0], ["ground", 40.0]]:  # trees round: the aerial forest adds the parks' real crowns (was 1 / 120 m2)
			var want := int(area / kind[1] * d)
			for i in want * 3:
				if want <= 0:
					break
				var p := r.position + Vector2(rng.randf(), rng.randf()) * r.size
				if not Geometry2D.is_point_in_polygon(p, pts):
					continue
				var wooded := _park_wooded(p, mask)
				if kind[0] == "tree":
					if wooded:
						_tree(p, "dogwood" if rng.randf() < 0.15 and _has(FOLIAGE % "dogwood_mature") else "willow_oak")
				elif not wooded and rng.randf() > 0.25:
					pass  # b39: mown lawn: a quarter of the ground cover, no shrubs
				else:
					if wooded and rng.randf() < 0.12 and _has(FOLIAGE % "shrub_round"):
						_shrub(p)
					else:
						_ground(GROUND[rng.randi() % GROUND.size()], p)
				want -= 1
	stats.scatter_stages_ms["park_planting"] = (Time.get_ticks_usec() - scatter_at) / 1000.0
	scatter_at = Time.get_ticks_usec()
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
				if (main or rng.randf() < 0.6) and (main or not _park_lawn(p + n * off * side, lawns)):
					if _tree(p + n * off * side, "main_st_oak" if main else "willow_oak") and main and c.distance_to(dt) < 1500:
						main_st_trees.append(p + n * off * side))  # b40: the Main St trees wear string lights
	for id in kits:
		if id.begins_with("house"):
			for xf: Transform3D in kits[id]:
				if rng.randf() < 0.3 * d:
					var p := xf * Vector3(rng.randf_range(5, 7) * (1 if rng.randf() < 0.5 else -1), 0, 5)
					_tree(Vector2(p.x, p.z), "dogwood" if rng.randf() < 0.4 and _has(FOLIAGE % "dogwood_mature") else "southern_magnolia")
	stats.scatter_stages_ms["street_and_house_trees"] = (Time.get_ticks_usec() - scatter_at) / 1000.0
	scatter_at = Time.get_ticks_usec()
	_along(w.trail, 12.0 / d, func(p, n):
		for side in [-1, 1]:
			if rng.randf() >= 0.3 and p.length() > 1200.0 and not _park_lawn(p + n * 5.0 * side, lawns):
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
	_unity_waterline = _unity_river_garden(w.river)
	stats.scatter_stages_ms["trail_and_river"] = (Time.get_ticks_usec() - scatter_at) / 1000.0
	scatter_at = Time.get_ticks_usec()
	_neighborhood_dressing(w)
	stats.scatter_stages_ms["neighborhood_dressing"] = (Time.get_ticks_usec() - scatter_at) / 1000.0
	scatter_at = Time.get_ticks_usec()
	_pocket_parks()
	_leaf_litter(w)
	# Retire omitted trees before wildlife and streamed trees use these arrays.
	for index in range(_omitted_litter_trees.size() - 1, -1, -1):
		tree_spots.remove_at(_omitted_litter_trees[index])
		tree_species.remove_at(_omitted_litter_trees[index])
	_omitted_litter_trees.clear()
	stats.scatter_stages_ms["pockets_and_leaf_litter"] = (Time.get_ticks_usec() - scatter_at) / 1000.0
	scatter_at = Time.get_ticks_usec()
	_forest(w)
	stats.scatter_stages_ms["forest"] = (Time.get_ticks_usec() - scatter_at) / 1000.0
	scatter_at = Time.get_ticks_usec()
	preload("res://world/residential.gd").dress(self)
	for e in _berm_grass:
		if _on_parking(Vector2(e[1].origin.x,e[1].origin.z)): continue  # authored embankment grass uses the same pavement rule
		nature.get_or_add(e[0], []).append(e[1])
	_berm_grass.clear()
	stats.synthetic_trees = nature.get("_trees", 0)  # trees round: parks, streets, yards, trail rows (the inventory and the forest are counted apart)
	stats.nature = nature.get("_trees", 0) + nature.get("_ground", 0) + nature.get("_shrubs", 0)
	stats.nature_split = [nature.get("_trees", 0), nature.get("_shrubs", 0), nature.get("_ground", 0)]  # b40: vs TREE_CAP / SHRUB_CAP / GROUND_CAP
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
			SURVIVORS.clear_garden_walks(self, nature[id])
			_multimesh("nature_" + id, FOLIAGE % id, nature[id], "grass", [0.0, t.ground, t.gmargin])
		else:
			var young: String = id.trim_suffix(age) + "young"
			if _near_ref(id.trim_suffix("_" + age)) == "":  # a species without a ps2 near mesh keeps one MultiMesh per id
				_multimesh("nature_" + id, _tree_near_mesh(id), nature[id], "trees", _vis_near(t))
			if _lod1_path(id) != "":  # LOD1 mid tier + LOD0's shadow twin: merged per species below (draw calls)
				pass
			elif age != "young":  # fallback: the young mesh scaled up to this variant's height
				var k := _height(FOLIAGE % id) / _height(FOLIAGE % young)
				_multimesh("nature_" + id + "_mid", FOLIAGE % young, nature[id].map(func(x): return x.scaled_local(Vector3.ONE * k)), "trees", _vis_lod1(t))
			else:
				_multimesh("nature_" + id + "_mid", FOLIAGE % id, nature[id], "trees", _vis_lod1(t))
	var trees := {}
	var l1 := {}
	for id in nature:
		if id.get_slice("_", id.get_slice_count("_") - 1) in ["young", "medium", "mature"] and _lod1_path(id) != "":
			l1[id] = nature[id]  # trees only: the shrubs' _lod1 files are groundcover (drawn by the grass tier)
	var ls := _lod1_by_species(l1)  # one LOD1 MultiMesh per species and cell for the mid tier and the LOD0 shadow twin
	for sp in ls:
		_multimesh("nature_" + sp + "_mid", ls[sp][0], ls[sp][1], "trees", _vis_lod1(t))
		if not _vis_shadow(t).is_empty():
			_multimesh("nature_" + sp + "_shadow", ls[sp][0], ls[sp][1], "trees", _vis_shadow(t))
	var near_ids := {}
	for id in nature:
		if id.get_slice("_", id.get_slice_count("_") - 1) in ["young", "medium", "mature"]:
			near_ids[id] = nature[id]
	var nsp := _near_by_species(near_ids)
	for key in nsp:
		if _is_age_id(key):
			continue  # kept per id above
		_multimesh("nature_" + key + "_medium", nsp[key][0], nsp[key][1], "trees", _vis_near(t))
	for id in nature:
		if id.get_slice("_", id.get_slice_count("_") - 1) in ["young", "medium", "mature"]:
			trees[id] = nature[id]
	var cs := _cards_by_species(trees)
	for sp in cs:
		var cid: String = cs[sp][0]
		var imp := _impostor_once(cid)
		_multimesh("nature_" + sp + "_card", FOLIAGE % cid, cs[sp][1], "trees", _vis_card1(t), imp[0] if imp else _card(cid), imp[1] if imp else null)
		if not _vis_card2(t).is_empty():
			_multimesh("nature_" + sp + "_far_card", FOLIAGE % cid, cs[sp][1], "trees", _vis_card2(t), imp[0] if imp else _card(cid), imp[1] if imp else null)
	for id in FOREST_IDS:  # the lazy forest's card materials exist before any tile builds (apply_season tints them)
		var cid := _card_id(id.substr(0, id.rfind("_")))  # <species>_<age> -> the species' card
		if cid != "":
			_impostor_once(cid)
		if _has(FOLIAGE % id) or _has(TREE_PS2 % id):
			_height_c(FOLIAGE % id)  # the per-species LOD1 scale (_lod1_by_species) at stream time: no glb load then
	loading_tick()
	_tree_tables()
	for m in foliage_mats.values():  # the impostors (every species, loaded above): half size on Low / mobile
		_mob_mat(m, MOB_SMALL)
	stats.scatter_stages_ms["multimesh_and_materials"] = (Time.get_ticks_usec() - scatter_at) / 1000.0

# Draw calls (perf round): one card MultiMesh per species and cell instead of one per species x age. Every age draws
# the species' medium impostor (else mature / young), each instance scaled by its own impostor's height over the card's,
# so the silhouettes keep their size; at 95-650 m the ages' shapes are indistinguishable.
var _imp_h := {}  # impostor id -> tree height in meters (-1 = no impostor)
# The ps2 sprites (rendered from the ps2 meshes: assets-src/render_tree_ps2_impostors.py) when they exist, else the v2 ones.
func _imp_json(id: String, s := "") -> String:
	var cj := Canopy.imp_json(id, s)
	if cj != "":
		return cj
	var ps := "res://assets/v2/foliage/ps2/%s_impostor.json" % id
	if not trees_legacy and FileAccess.file_exists(ps) and _has(ps.get_basename() + ".png"):
		return ps
	return "res://assets/v2/foliage/%s_impostor.json" % id
func _imp_height(id: String) -> float:  # without loading the atlases (memory: only the card ids' textures are loaded)
	if not _imp_h.has(id) and Canopy.is_limbed(id) and Canopy.on():  # b41 TREES2: its height (only the family card has a sprite)
		_imp_h[id] = Canopy.limbed_height(id)
	if not _imp_h.has(id):
		var js := _imp_json(id)
		if not FileAccess.file_exists(js):
			js = "res://assets/v2/foliage/%s_fall_impostor.json" % id
		var meta = JSON.parse_string(FileAccess.get_file_as_string(js)) if FileAccess.file_exists(js) and _has(js.get_basename() + ".png") else null
		# Family cards have different amounts of empty sky. Scale the tree itself
		# like LOD1, or a crepe myrtle grows 79% on switching to the maple card.
		_imp_h[id] = float(meta.get("tree_height_m", meta.frame_height_m)) if meta is Dictionary else -1.0
	return _imp_h[id]

var _card_ids := {}
# Draw calls (perf round, Forward+ on the M1 is bound by objects x passes): the LOD1 tier of every age of a species as one
# MultiMesh per cell, the species' medium LOD1 (else another age's) with each instance scaled by its age's LOD0 height
# over the reference's. ids: <species>_<age> -> transforms; out: species -> [lod1 path, transforms].
var _heights := {}
func _height_c(path: String) -> float:
	if not _heights.has(path) and Canopy.is_limbed(path.get_file()):  # b41 TREES2: canopy_meta (canopy off: the base tree's)
		var lh := Canopy.limbed_height(path.get_file().get_basename()) if Canopy.on() else -1.0
		_heights[path] = lh if lh > 0.0 else _height_c(path.replace(Canopy.LIMB, ""))
	if not _heights.has(path):
		var m: Dictionary = _tree_meta().get(path.get_file().get_basename(), {})  # ps2 meta: no glb load to measure a tree
		_heights[path] = float(m.height_m) if m.has("height_m") else _height(path)
	return _heights[path]

func _lod1_by_species(ids: Dictionary) -> Dictionary:
	var out := {}
	for id in ids:
		var age: String = id.get_slice("_", id.get_slice_count("_") - 1)
		var sp: String = id if Canopy.is_limbed(id) else id.trim_suffix("_" + age)  # b41 TREES2: limbed: one LOD1 per id
		if not out.has(sp):
			var ref: String = id if sp == id else ""
			for a in ([] if ref != "" else ["medium", "mature", "young"]):
				if _lod1_path(sp + "_" + a) != "":
					ref = sp + "_" + a
					break
			out[sp] = [_lod1_path(ref), [], ref]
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

# Trees round (draw calls): far impostor cards are shared inside a family, so a cell draws 4 card MultiMeshes, not 7. A minor
# species draws its family's card (scaled to its own height): from 100 m on a dogwood and a red maple are one fall-red blob.
const CARD_FAMILY = {"dogwood": "red_maple", "crepe_myrtle": "red_maple", "river_birch": "willow_oak",
	"dogwood_limbed": "red_maple_limbed", "crepe_myrtle_limbed": "red_maple_limbed"}  # b41 TREES2 (= build_tree_canopy.py LIMB_CARD_FAMILY)
func _card_id(sp: String) -> String:
	if not _card_ids.has(sp):
		_card_ids[sp] = ""
		var fam: String = sp if trees_legacy else CARD_FAMILY.get(sp, sp)
		for age in ["medium", "mature", "young"]:
			if _imp_height(fam + "_" + age) > 0.0:
				_card_ids[sp] = fam + "_" + age
				break
		if _card_ids[sp] == "" and fam != sp:  # the family has no impostor: the species' own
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
		var e: Array = out.get_or_add(cid.substr(0, cid.rfind("_")), [cid, []])  # keyed by the card's family
		var k: float = _imp_height(id) / _imp_height(cid) if _imp_height(id) > 0.0 else 1.0
		if is_equal_approx(k, 1.0):
			e[1].append_array(ids[id])
		else:
			for x: Transform3D in ids[id]:
				e[1].append(x.scaled_local(Vector3.ONE * k))
	return out

# --- trees off the road (trees round) -------------------------------------------------------------------------------
# No synthetic tree on a carriageway (+ TREE_ROAD_MARGIN of kerb) or a sidewalk line (+ TREE_WALK_MARGIN); inventory trees
# that the City's coordinates put in a carriageway move to the nearest verge instead. Both grids are read only here:
# _cw (roads' carriageway half widths, the roads code owns it) and w.sidewalks (indexed once here, 16 m cells).
# 16 x 16 cells per page. A page starts with 256 offsets, each pointing at
# a count followed by the original segment IDs. Zero denotes an empty cell.
var _tw_pages := {}
var _tw_ids := PackedInt32Array([0])

func _tw_offset(cell: Vector2i) -> int:
	var page: int = _tw_pages.get(Vector2i(cell.x >> 4, cell.y >> 4), 0)
	if page == 0: return 0
	return _tw_ids[page + ((cell.x & 15) << 4) + (cell.y & 15)]

func _pack_tree_walks(cells: Dictionary):
	_tw_pages.clear()
	_tw_ids = PackedInt32Array([0])
	for cell: Vector2i in cells:
		var key := Vector2i(cell.x >> 4, cell.y >> 4)
		var page: int = _tw_pages.get(key, 0)
		if page == 0:
			page = _tw_ids.size()
			_tw_pages[key] = page
			_tw_ids.resize(page + 256)
		var ids: PackedInt32Array = cells[cell]
		_tw_ids[page + ((cell.x & 15) << 4) + (cell.y & 15)] = _tw_ids.size()
		_tw_ids.append(ids.size())
		_tw_ids.append_array(ids)

var _falls_tree_buildings := []
var _falls_tree_paths := []
var _falls_tree_cells := {}
var _tw_tab := PackedFloat32Array()            # ax, az, bx, bz per segment
const TW_CELL := 16.0
func _tree_walk_index(w: Dictionary):
	var cells := {}
	_falls_tree_paths.clear()
	_falls_tree_buildings.clear()
	var falls_plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/falls_district.json"))
	for feature in falls_plan.get("features", []):
		if feature.has("footprint_xz"):
			_falls_tree_buildings.append(PackedVector2Array(feature.footprint_xz.map(_v2)))
	for path in falls_plan.get("paths", []):
		if not path is Dictionary or not path.has("pts"): continue
		for j in path.pts.size()-1:
			_falls_tree_paths.append([_v2(path.pts[j]), _v2(path.pts[j+1]), float(path.get("width_m",4.0))*.5+.75])
	_tw_tab = PackedFloat32Array()
	crown_lo("")  # b40 POLISH2: load the crown profiles here, on the main thread (the tile workers read them)
	crown_walk_stats = {"moved": 0, "dropped": 0, "kept_inv": 0}
	var n := 0
	for line in w.get("sidewalks", []) + w.get("trail", []):
		for i in line.size() - 1:
			var a := _v2(line[i])
			var b := _v2(line[i + 1])
			_tw_tab.append_array([a.x, a.y, b.x, b.y])
			var lo := Vector2i(floori((minf(a.x, b.x) - 1.5) / TW_CELL), floori((minf(a.y, b.y) - 1.5) / TW_CELL))
			var hi := Vector2i(floori((maxf(a.x, b.x) + 1.5) / TW_CELL), floori((maxf(a.y, b.y) + 1.5) / TW_CELL))
			for x in range(lo.x, hi.x + 1):
				for y in range(lo.y, hi.y + 1):
					var c := Vector2i(x, y)
					cells.get_or_add(c, PackedInt32Array()).append(n)
			n += 1
	_pack_tree_walks(cells)
	if falls != null:
		for carve in falls_plan.get("tiers",{}).get("carve",[]):
			for j in carve.pts.size()-1:
				var a: Vector3 = falls*Vector3(carve.pts[j][0],0,carve.pts[j][1])
				var b: Vector3 = falls*Vector3(carve.pts[j+1][0],0,carve.pts[j+1][1])
				_falls_tree_paths.append([Vector2(a.x,a.z),Vector2(b.x,b.z),float(carve.hw)+.5])
	# The bank paths now protect trees relocated at curbs and on lazy
	# tiles too. Include each segment's full planting margin, in the
	# original order, while indexing the area every crown can reach.
	_falls_tree_cells.clear()
	for seg in _falls_tree_paths:
		var bounds := Rect2(seg[0],Vector2.ZERO).expand(seg[1]).grow(float(seg[2])+CROWN_REACH_MAX)
		var lo := Vector2i((bounds.position/TW_CELL).floor())
		var hi := Vector2i((bounds.end/TW_CELL).floor())
		for x in range(lo.x,hi.x+1):
			for y in range(lo.y,hi.y+1):
				_falls_tree_cells.get_or_add(Vector2i(x,y),[]).append(seg)
	stats.tree_walk_segments = n

func _bank_walks(p: Vector2, reach := 0.) -> Array:
	if reach>CROWN_REACH_MAX: return _falls_tree_paths
	return _falls_tree_cells.get(Vector2i((p/TW_CELL).floor()),[])

# b40 POLISH2: crowns over walks. A crepe myrtle / dogwood / magnolia / young tree beside a sidewalk, trail or Falls bank walk hung
# its leaves to head height over the walk (the follow cam then had nowhere to go; docs/CHECKPOINT-b40-move.md 7). Each crown's
# measured profile (camera/crown_profiles.json: the lowest leaf per 0.5 m ring) must clear every walk it reaches over by
# CROWN_CLEAR. Returns the push (m, away from the worst walk) that clears it, Vector2.ZERO when clear, or Vector2.INF when no push
# of up to CROWN_PUSH_MAX does. heights: compare the tree's foot with the walk's surface (main thread only; a bank tree's crown
# hangs lower over the walk below it); else flat ground (worker-safe).
const CROWN_CLEAR := 2.6
const CROWN_PUSH_MAX := 3.0
const SIDEWALK_HW := 1.0  # sidewalk / trail lines are centre lines
static var _crown_lo := {}
static func crown_lo(id: String) -> PackedFloat32Array:
	if _crown_lo.is_empty():
		_crown_lo["_"] = PackedFloat32Array()
		if FileAccess.file_exists("res://camera/crown_profiles.json"):
			var d = JSON.parse_string(FileAccess.get_file_as_string("res://camera/crown_profiles.json"))
			if d is Dictionary:
				for k in d.get("trees", {}):
					_crown_lo[k] = PackedFloat32Array(d.trees[k].lo)
	return _crown_lo.get(id, PackedFloat32Array())

func _walk_segs_near(p: Vector2, r: float) -> Array:  # [a, b, half width] of the walks within r of p
	var out := []
	for s in _bank_walks(p,r):
		var q := Geometry2D.get_closest_point_to_segment(p, s[0], s[1])
		if p.distance_to(q) < r + float(s[2]):
			out.append([s[0], s[1], maxf(0.5, float(s[2]) - 0.75)])
	var seen := {}
	var lo := Vector2i(floori((p.x - r) / TW_CELL), floori((p.y - r) / TW_CELL))
	var hi := Vector2i(floori((p.x + r) / TW_CELL), floori((p.y + r) / TW_CELL))
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			var offset := _tw_offset(Vector2i(x, y))
			for j in _tw_ids[offset]:
				var i := _tw_ids[offset + 1 + j]
				if seen.has(i): continue
				seen[i] = true
				var o := i * 4
				var a := Vector2(_tw_tab[o], _tw_tab[o + 1])
				var b := Vector2(_tw_tab[o + 2], _tw_tab[o + 3])
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < r + SIDEWALK_HW:
					out.append([a, b, SIDEWALK_HW])
	return out

# The Green Line rides several metres above the trunk bases on these
# approaches. The flat walk check below would put the rider in the canopy.
func _overpass_crown(p: Vector2, id: String, scale_m: float) -> bool:
	if _verdae_overpass and VERDAE.crown_blocked(p, surface_y(p), crown_lo(id), scale_m):
		return true
	var site := OVERPASSES.NONE
	if _laurens_overpass and OVERPASSES.LAURENS.area.grow(10.).has_point(p):
		site = OVERPASSES.LAURENS
	elif _haywood_overpass and OVERPASSES.HAYWOOD.area.grow(27.).has_point(p):
		site = OVERPASSES.HAYWOOD
	elif _woodruff_overpass and WOODRUFF.AREA.grow(14.).has_point(p):
		site = WOODRUFF.SITE
	else:
		return false
	var q: Vector2 = p - site.center
	var x: float = q.dot(site.axis)
	var half := OVERPASSES.half(site)
	# Haywood's northwest rails continue one approach span onto the fill.
	var start := -half - (OVERPASSES.APPROACH if site == OVERPASSES.HAYWOOD else 0.)
	var dx := x - clampf(x, start - 6., half + 6.)
	var edge := maxf(0., absf(q.cross(site.axis)) - float(site.hw) - .30)
	var ring := .5 * scale_m
	var lo := crown_lo(id)
	var first := floori(Vector2(edge, dx).length() / ring)
	if first >= lo.size(): return false
	var foot := surface_y(p)
	var need: float = OVERPASSES.top(site, p) + 3.65 - foot
	for i in range(first, lo.size()):
		if lo[i] * scale_m < need: return true
	return false

func _crown_over_walk(p: Vector2, id: String, s: float, heights := true) -> Vector2:
	if not heights and _overpass_crown(p, id, s): return Vector2.INF
	var lo := crown_lo(id)
	if lo.is_empty(): return Vector2.ZERO
	var ring := 0.5 * s
	var lmin := INF
	for v in lo: lmin = minf(lmin, v)
	if not heights and lmin * s >= CROWN_CLEAR: return Vector2.ZERO
	var reach := ring * lo.size()
	var segs := _walk_segs_near(p, reach)
	if segs.is_empty(): return Vector2.ZERO
	var foot := _plant_at(p).y if heights else 0.0
	var need := 0.0     # how far the trunk must move away from the worst walk
	var away := Vector2.ZERO
	for sg in segs:
		var q := Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])
		var d := p.distance_to(q)
		var edge: float = d - float(sg[2])  # trunk to the walk's near edge
		var dy := (foot - surface_y(q)) if heights else 0.0
		if lmin * s + dy >= CROWN_CLEAR: continue
		# the outermost ring that still hangs too low: the walk's near edge must lie beyond it
		var k_out := -1
		for k in lo.size():
			if lo[k] * s + dy < CROWN_CLEAR: k_out = k
		var clear_r := (k_out + 1) * ring
		if edge < clear_r and clear_r - edge > need:
			need = clear_r - edge
			away = (p - q).normalized() if d > 0.05 else (sg[1] - sg[0]).orthogonal().normalized()
	if need <= 0.0: return Vector2.ZERO
	if need > CROWN_PUSH_MAX: return Vector2.INF
	return away * (need + 0.1)

# b40 POLISH2 (main): a real street tree kept where surveyed is limbed up instead: the vertical stretch of its planting
# transform that lifts every ring hanging over a walk to CROWN_CLEAR (1.0 = already clear).
func _crown_lift(p: Vector2, id: String, s: float) -> float:
	var lo := crown_lo(id)
	if lo.is_empty(): return 1.0
	var ring := 0.5 * s
	var segs := _walk_segs_near(p, ring * lo.size())
	var foot := _plant_at(p).y
	var lift := 1.0
	for sg in segs:
		var q := Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])
		var edge: float = p.distance_to(q) - float(sg[2])
		var dy := foot - surface_y(q)
		for k in lo.size():
			if (k + 1) * ring <= edge: continue  # this ring stops short of the walk
			var low: float = lo[k] * s
			if low + dy < CROWN_CLEAR and low > 0.1:
				lift = maxf(lift, (CROWN_CLEAR - dy) / low)
	return lift

# _crown_over_walk's fix: p itself, p pushed off the walk (and still clear, off roads / walks / footprints), or Vector2.INF.
var crown_walk_stats := {"moved": 0, "dropped": 0, "kept_inv": 0}
const CROWN_REACH_MAX := 8.0  # m: the widest low crown's reach (crepe myrtle mature 6.5 m x 1.15 planting scale)
func _falls_walk_near(p: Vector2, r: float) -> bool:
	for s in _bank_walks(p,r):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, s[0], s[1])) < r + float(s[2]): return true
	return false
func _crown_spot(p: Vector2, id: String, s: float) -> Vector2:
	var push := _crown_over_walk(p, id, s)
	if push == Vector2.ZERO: return p
	if push != Vector2.INF:
		var q := p + push
		if _free_spot(q) and not _tree_on_road(q) and _crown_over_walk(q, id, s) == Vector2.ZERO:
			crown_walk_stats.moved += 1
			return q
	return Vector2.INF

func _tree_on_walk(p: Vector2) -> bool:
	if BISTRO.clear(p,1.10) or COTTAGE.clear(p,1.10) or SURVIVORS.reserved(p) or QUARRY.clear(p,1.10) or REEDY_STAGE.clear(p,2.95): return true
	if TOWER.reserved(p) or (GREEN.BOUNDS.has_point(p) and GREEN.lift(p,1.86)>0.): return true
	if preload("res://world/trail_landings.gd").canopy_clearance(p): return true
	# Auro's bank is below the west rail. Keep the young crowns out of
	# its approach at handlebar height.
	if p.distance_squared_to(Vector2(-1051.,-633.))<5.56*5.56: return true
	# The front lawn between the walk and the Lanneau porch.
	if p.distance_squared_to(Vector2(750.5,1370.5))<8.: return true
	if VILLAGE.BOUNDS.has_point(p) and VILLAGE.plan(p).distance_squared_to(VILLAGE.POST)<10.: return true
	# The 90 cm sidewalk test below is too narrow for the 4 m trail.
	# Use the same shoulder as street furniture, including after a nudge.
	if _on_trail(p) or WELBORN.in_patio(p) or _in_pond(p) or _near_market(p,2.56) or _near_kitchen(p,3.96): return true
	for polygon in _falls_tree_buildings:
		if Geometry2D.is_point_in_polygon(p, polygon): return true
	for segment in _bank_walks(p):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p,segment[0],segment[1])) < segment[2]: return true
	var offset := _tw_offset(Vector2i(floori(p.x / TW_CELL), floori(p.y / TW_CELL)))
	for j in _tw_ids[offset]:
		var i := _tw_ids[offset + 1 + j]
		var o := i * 4
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(_tw_tab[o], _tw_tab[o + 1]), Vector2(_tw_tab[o + 2], _tw_tab[o + 3]))) < TREE_WALK_MARGIN:
			return true
	return false

# The push that takes p out of the carriageway (+ margin) of the nearest offending street segment: Vector2.ZERO when clear.
func _road_push(p: Vector2, margin: float) -> Vector2:
	var best := Vector2.ZERO
	var bestd := INF
	var segs: Array = []
	if _packed:
		var cat := _page_at(_cw_pages, _cw_ids, _gcell(p))
		for cj in _cw_ids[cat]:
			var i := _cw_ids[cat + 1 + cj]
			if _cw_kinds[_cw_ki[i]] == "zone":
				continue
			var o := i * 5
			segs.append([Vector2(_cw_tab[o], _cw_tab[o + 1]), Vector2(_cw_tab[o + 2], _cw_tab[o + 3]), _cw_tab[o + 4]])
	else:
		for e in _cw.get(_gcell(p), []):
			if e[3] != "zone":
				segs.append([e[0], e[1], e[2]])
	for sg in segs:
		var q := Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])
		var d := p.distance_to(q)
		if d < sg[2] + margin and d - sg[2] < bestd:
			bestd = d - sg[2]
			var dir := (p - q)
			if dir.length() < 0.05:  # on the centre line: leave to the side of the segment
				dir = (sg[1] - sg[0]).orthogonal()
			best = dir.normalized() * (sg[2] + margin + 0.4 - d)
	return best

# b33: the aerial forest's points were cleared of the roads offline; ways added since (world.json "width_m": Furman College
# Way) clear their own lane here. Read-only after the build, so _aerial_gen may call it on a worker.
var _late_segs := {}  # 64 m cell -> [a, b, clearance] for added or widened streets
# b33 follow-up: such a lane is graded into its bank (path_grade.py's late pass: cuts / fills of up to 5 m, level across), so
# a tree kept just off the asphalt stood on the cut's lip or at the fill's foot with its crown at head height over the lane
# (the "canopy hanging in mid-air" at the top of Furman College Way). crown > 0: also true when the crown (m, scaled) reaches
# over the lane while the tree's ground is more than LATE_STEP above or below the lane's centre beside it, or (low: a
# young tree, crepe myrtle, dogwood: a crown at head height on thin stems) whenever its crown reaches over the lane.
const LATE_STEP := 1.0
const LATE_CROWN := [2.4, 3.8, 5.5]  # young / medium / mature crown radius (ps2/tree_meta.json, the larger species)
func _late_way_add(a: Vector2, b: Vector2, hw: float):
	# The aerial survey predates these wider ribbons. Include the largest
	# scaled crown in the grid so each tree only tests its own cell.
	var reach := Vector2.ONE * (hw + 8.0)
	var lo := _gcell(a.min(b) - reach)
	var hi := _gcell(a.max(b) + reach)
	var entry := [a, b, hw + 1.2]
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			_late_segs.get_or_add(Vector2i(x,z), []).append(entry)

func _on_late_way(p: Vector2, crown := 0.0, low := false) -> bool:
	var nearby = _late_segs.get(_gcell(p))
	if nearby == null: return false
	for entry: Array in nearby:
		var a: Vector2 = entry[0]
		var b: Vector2 = entry[1]
		var c: float = entry[2]
		var hw := c - 1.2
		var reach := maxf(c, hw + crown)
		if p.x < minf(a.x, b.x) - reach or p.x > maxf(a.x, b.x) + reach or p.y < minf(a.y, b.y) - reach or p.y > maxf(a.y, b.y) + reach:
			continue
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := p.distance_to(q)
		if d < c or (d < reach and (low or absf(surface_y(p) - surface_y(q)) > LATE_STEP)):
			return true
	return false

func _tree_on_road(p: Vector2) -> bool:
	if trees_legacy:
		return false
	return in_one_plaza(p) or _road_push(p, TREE_ROAD_MARGIN) != Vector2.ZERO or _tree_on_walk(p) or not is_nan(_falls_bench_y(p)) \
		or (not _late_segs.is_empty() and _on_late_way(p, LATE_CROWN[2] * 1.15))  # any age, the largest scale: inventory / park trees

# b39 (Bennett: "Unity Park is in real life mostly open fields, some trees clustered by the river"): park planting follows
# the SC aerial. A random park tree (or a shrub) stands only near a crown the aerial detected (trees_aerial.bin records,
# PARK_GROVE_CELL cells and their neighbours: within ~10-20 m) or in the river's bank band (PARK_BANK m from the
# centreline); the rest of a park is mown lawn. Without the aerial file everything counts as wooded (the old scatter).
const PARK_GROVE_CELL := 10.0
const PARK_BANK := Vector2(7.0, 26.0)
func _park_mask(pts: Array, w: Dictionary) -> Dictionary:
	var m := {"crowns": {}, "river": [], "all": not _aerial_open()}
	if m.all or pts.is_empty():
		return m
	var r := Rect2(pts[0], Vector2.ZERO)
	for q: Vector2 in pts:
		r = r.expand(q)
	r = r.grow(PARK_BANK.y + PARK_GROVE_CELL)
	for tx in range(floori(r.position.x / TILE), floori(r.end.x / TILE) + 1):
		for tz in range(floori(r.position.y / TILE), floori(r.end.y / TILE) + 1):
			var k := Vector2i(tx, tz)
			var e: Vector2i = _ta.get(k, Vector2i.ZERO)
			for i in e.y:
				var o := (e.x + i) * 5
				var p := Vector2(k) * TILE + Vector2(_ta_buf.decode_u16(o), _ta_buf.decode_u16(o + 2)) / 256.0
				if r.has_point(p):
					m.crowns[Vector2i((p / PARK_GROVE_CELL).floor())] = true
	for line in w.get("river", []):
		for j in line.size() - 1:
			var a := _v2(line[j])
			var b := _v2(line[j + 1])
			if r.intersects(Rect2(a, Vector2.ZERO).expand(b)):
				m.river.append([a, b])
	return m

func _park_lawn(p: Vector2, lawns: Array) -> bool:  # inside a park polygon, on its open lawn
	for l in lawns:
		if l[1].has_point(p) and Geometry2D.is_point_in_polygon(p, l[0]):
			return not _park_wooded(p, l[2])
	return false

func _park_wooded(p: Vector2, m: Dictionary) -> bool:
	if m.all:
		return true
	var c := Vector2i((p / PARK_GROVE_CELL).floor())
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if m.crowns.has(c + Vector2i(dx, dz)):
				return true
	for s in m.river:
		var dd := p.distance_to(Geometry2D.get_closest_point_to_segment(p, s[0], s[1]))
		if dd > PARK_BANK.x and dd < PARK_BANK.y:
			return true
	return false

func _near_inv(p: Vector2) -> bool:
	if not _inv_pages.is_empty():
		var c16 := Vector2i((p / 16.0).floor())
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var cell := c16 + Vector2i(dx, dz)
				var page: int = _inv_pages.get(Vector2i(cell.x >> 3, cell.y >> 3), 0)
				if page == 0: continue
				var at := _inv_meta[page + ((cell.x & 7) << 3) + (cell.y & 7)]
				if at > 0:
					var start := _inv_meta[at]
					for j in _inv_meta[at + 1]:
						if _inv_pts[start + j].distance_squared_to(p) < INV_CLEAR * INV_CLEAR:
							return true
	if not _inv_cells.is_empty():
		var c := Vector2i((p / 8.0).floor())
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for q: Vector2 in _inv_cells.get(c + Vector2i(dx, dz), PackedVector2Array()):
					if q.distance_squared_to(p) < INV_CLEAR * INV_CLEAR:
						return true
	return false

const FALLS_VIEW_OAK := Vector2(-18.4, 136.4)  # a surveyed oak right before the title picture's camera: it hid the west half of Liberty Bridge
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
	var nudged := 0
	for o in range(0, b.size(), 12):  # <ffBBBB: x, z, model, age, scale * 100, form
		_lt()
		var p := Vector2(b.decode_float(o), b.decode_float(o + 4))
		# These surveyed trunks now stand on the greenway. Test the
		# neighboring soil before the trail clearance pass drops them.
		if p.x > -277. and p.x < -229. and p.y > -437. and p.y < -383.:
			p = ACADEMY.garden_tree(p)
		if _in_falls(p) or _in_keep(p):
			continue  # falls_park.glb's own planting beds; a landmark / its pad (Rusty)
		var push := _road_push(p, TREE_ROAD_MARGIN + 0.6) if not trees_legacy else Vector2.ZERO  # trees round: the City's point falls in the carriageway: nearest verge, never deleted
		if push != Vector2.ZERO:
			p += push
			nudged += 1
		# Resolve intersecting roads at junctions before accepting a trunk.
		for attempt in 4:
			var correction := _road_push(p, TREE_ROAD_MARGIN + 0.6)
			if correction == Vector2.ZERO: break
			p += correction
		if _tree_on_road(p) or _in_keep(p): continue
		p = _parking_tree_spot(p)
		if p == Vector2.INF: continue  # county pavement wins over stale mapped trunk positions
		var id: String = "%s_%s" % [meta.models[b[o + 8]], meta.ages[b[o + 9]]]
		if not _late_segs.is_empty() and (id.ends_with("_young") or id.begins_with("crepe_myrtle") or id.begins_with("dogwood")) \
				and _on_late_way(p, LATE_CROWN[mini(b[o + 9], 2)] * b[o + 10] / 100.0, true):
			continue  # a low crown over a late way's lane
		var cp := _crown_spot(p, id, b[o + 10] / 100.0)  # b40 POLISH2: no crown at head height over a walk
		if cp == Vector2.INF:
			if _falls_walk_near(p, CROWN_REACH_MAX):  # the Falls Park bank walks (tier 1): the crown must clear
				rng.randf()  # _yaw's draw: the rest of the planting stays as it was
				crown_walk_stats.dropped += 1; crown_walk_stats["inv_" + id] = crown_walk_stats.get("inv_" + id, 0) + 1
				continue
			var lid := Canopy.limbed_id(id)  # b41 TREES2: limbed up (crown raised on a longer clear trunk), as the City prunes it
			var lp := _crown_spot(p, lid, b[o + 10] / 100.0) if lid != "" else Vector2.INF
			if lp != Vector2.INF:
				crown_walk_stats.limbed = crown_walk_stats.get("limbed", 0) + 1
				crown_walk_stats["limbed_" + id] = crown_walk_stats.get("limbed_" + id, 0) + 1
				id = lid
				cp = lp
		if cp == Vector2.INF:
			crown_walk_stats.kept_inv += 1  # a real City street tree that can't move 3 m: kept as surveyed
			var lf := _crown_lift(p, id, b[o + 10] / 100.0)
			var bk := "lift_le_1.25" if lf <= 1.25 else ("lift_le_1.5" if lf <= 1.5 else ("lift_le_1.75" if lf <= 1.75 else ("lift_le_2" if lf <= 2.0 else ("lift_le_3" if lf <= 3.0 else "lift_gt_3"))))
			crown_walk_stats[bk] = crown_walk_stats.get(bk, 0) + 1
			crown_walk_stats["kept_" + id] = crown_walk_stats.get("kept_" + id, 0) + 1
			cp = p
		# b93: the surveyed spot stays the reservation (_near_inv), so the rest of the city's scatter is exactly as before;
		# a bank tree whose spot the 14 m water ribbon covers stands at the water's edge, one at a Story spot is left out.
		var reserved := cp
		_inv_cells.get_or_add(Vector2i((reserved / 8.0).floor()), PackedVector2Array()).append(reserved)
		p = _river_bank_spot(cp)
		if p.x > -277. and p.x < -229. and p.y > -437. and p.y < -383.:
			p = ACADEMY.garden_tree(p)
		# A riverbank relocation can cross back over a riding lane.
		if p == Vector2.INF or _story_clear(p) or _tree_on_walk(p) or _near_fitted_walk(p) or not _poly_at(p).is_empty() \
				or p.distance_squared_to(FALLS_VIEW_OAK) < 4.0:
			rng.randf()  # _yaw's draw
			continue
		nature.get_or_add(id, []).append(_yaw(p, b[o + 10] / 100.0))
		tree_spots.append(p)
		tree_species.append(id)
		if b[o + 9] > 0:
			_collide(trunk, Transform3D(Basis(), _plant_at(p, 2.0)))
		n += 1
	stats.inventory_trees = n
	stats.inventory_nudged = nudged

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
			if _birch_ok < 0:
				_birch_ok = int(_has(FOLIAGE % "river_birch_mature"))
			if _birch_ok == 1:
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
	var aerial := _aerial_open()  # trees round: data/trees_aerial.bin drives the forest when present
	if not _forest_canopy(w) and not aerial:
		return
	_in_falls(Vector2.ZERO)  # primes _falls_inv before the forest workers read it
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
	if _ta_ready:
		return _aerial_gen(k)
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
	var tcap: int = FOREST_TILE_CAP.High if density >= 1.0 else (FOREST_TILE_CAP.Mobile if OS.has_feature("mobile") or preload("res://world/env.gd").steam_deck() else FOREST_TILE_CAP.Low)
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
			if u >= smoothstep(25.0, 80.0, cov) * (0.6 if cls >= 21 and cls <= 24 else 1.0) or n >= tcap or _near_inv(p) or not _free_spot(p) or _in_river_water(p) or _story_clear(p):
				continue
			n += 1
			var sp := _forest_species(cls, r.randf())
			var ar := r.randi() % 100
			var age := "young" if ar < AGES[0][1] else ("medium" if ar < AGES[0][1] + AGES[1][1] else "mature")
			var id := sp + "_" + age
			if not _late_segs.is_empty() and _on_late_way(p, LATE_CROWN[AGE_NAMES.find(age)] * 1.2, age == "young" or sp == "crepe_myrtle" or sp == "dogwood"):
				continue
			var yaw := r.randf() * TAU
			var fs := r.randf_range(0.85, 1.2)
			if _tree_on_walk(p) or _crown_over_walk(p, id, fs, false) != Vector2.ZERO:
				continue  # b40 POLISH2: a low crown over a walk
			ids.get_or_add(id, []).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * fs), _at(p)))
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

# --- aerial forest (trees round) ----------------------------------------------------------------------------------
# data/trees_aerial.bin: STA1 header (tile -> first record, count) + 5-byte records <HHB: x, z in 1/256 m in the 256 m tile,
# attr = bit0 evergreen, bits1-2 size class, bits3-4 NLCD group (0 other, 1 evergreen / mixed, 2 developed, 3 riparian),
# bits5-7 variation. A tile's trees are made on a worker (_forest_job) and only the MultiMesh cells / colliders are made here.
var _ta := {}
var _ta_buf := PackedByteArray()
var _ta_ready := false
func _aerial_open() -> bool:
	if trees_legacy:
		return false
	if _ta_ready:
		return true
	var js := TREE_AERIAL.get_basename() + ".json"
	if not FileAccess.file_exists(TREE_AERIAL) or not FileAccess.file_exists(js):
		return false
	var meta = JSON.parse_string(FileAccess.get_file_as_string(js))
	if not meta is Dictionary:
		return false
	var raw := FileAccess.get_file_as_bytes(TREE_AERIAL).decompress(int(meta.bytes), FileAccess.COMPRESSION_DEFLATE)
	if raw.size() < 8 or raw.slice(0, 4).get_string_from_ascii() != "STA1":
		return false
	var n := raw.decode_u32(4)
	var o := 8
	for i in n:
		_ta[Vector2i(raw.decode_s16(o), raw.decode_s16(o + 2))] = Vector2i(raw.decode_u32(o + 4), raw.decode_u32(o + 8))
		o += 12
	_ta_buf = raw.slice(8 + n * 12)
	if _forest_trunk == null:
		_forest_trunk = CylinderShape3D.new()
		_forest_trunk.radius = 0.3
		_forest_trunk.height = 4.0
	_ta_ready = true
	stats.forest_aerial_records = _ta_buf.size() / 5
	ArterialCanopy.open(self)
	return true

# Species of an aerial tree: NLCD group, the aerial's leaf-off green bias (evergreen), one random draw.
func _aerial_species(grp: int, ev: int, r: float) -> String:
	if _birch_ok < 0:
		_birch_ok = int(_has(FOLIAGE % "river_birch_mature"))
	match grp:
		1:  # evergreen / mixed forest: pine stands
			if ev == 1:
				return "loblolly_pine" if r < 0.88 else ("southern_magnolia" if r < 0.94 else "willow_oak")
			return "loblolly_pine" if r < 0.3 else ("willow_oak" if r < 0.58 else ("red_maple" if r < 0.86 else "dogwood"))
		3:  # riparian
			if ev == 1:
				return "loblolly_pine" if r < 0.6 else ("southern_magnolia" if r < 0.8 else ("river_birch" if _birch_ok == 1 else "red_maple"))
			return ("river_birch" if _birch_ok == 1 else "red_maple") if r < 0.35 else ("red_maple" if r < 0.6 else ("willow_oak" if r < 0.9 else "dogwood"))
		2:  # yards, streets, parks: oaks and maples, the yard trees (crepe myrtle, magnolia, dogwood)
			if ev == 1:
				return "southern_magnolia" if r < 0.5 else "loblolly_pine"
			return "willow_oak" if r < 0.38 else ("red_maple" if r < 0.66 else ("crepe_myrtle" if r < 0.78 else ("dogwood" if r < 0.9 else ("southern_magnolia" if r < 0.95 else "willow_oak"))))
		_:  # deciduous hardwoods and the rest
			if ev == 1:
				return "loblolly_pine" if r < 0.85 else "southern_magnolia"
			return "willow_oak" if r < 0.42 else ("red_maple" if r < 0.8 else ("dogwood" if r < 0.93 else "crepe_myrtle"))

# The trees of tile k from the aerial records: [id -> Array[Transform3D], PackedVector2Array spots, PackedStringArray species,
# PackedVector3Array trunk origins], the same shape as _forest_gen's. Low / mobile keeps half the records. Worker-safe.
func _aerial_gen(k: Vector2i) -> Array:
	var ids := {}
	var spots := PackedVector2Array()
	var species := PackedStringArray()
	var trunks := PackedVector3Array()
	var e: Vector2i = _ta.get(k, Vector2i.ZERO)
	if e.y == 0 and not ArterialCanopy.has_tile(k):
		return [ids, spots, species, trunks]
	var r := RandomNumberGenerator.new()
	r.seed = hash(k) ^ 0x7A3E
	var t0 := Vector2(k) * TILE
	var low := density < 1.0
	for i in e.y:
		var o := (e.x + i) * 5
		var attr: int = _ta_buf[o + 4]
		var var3 := attr >> 5
		if low and var3 % TREE_LOW_KEEP != 0:
			continue
		var p := t0 + Vector2(_ta_buf.decode_u16(o), _ta_buf.decode_u16(o + 2)) / 256.0
		var u := r.randf()  # drawn per record whether or not it is used: a record always grows the same tree
		var jit := r.randf()
		var yaw := r.randf() * TAU
		if _in_falls(p) or _in_keep(p) or _near_inv(p) or _in_river_water(p) or _story_clear(p):
			continue  # (b93: a crown detected over the river is a bank tree leaning out: no trunk in the water)
		p = _parking_tree_spot(p)
		if p == Vector2.INF or _tree_on_walk(p) or not _poly_at(p).is_empty(): continue  # actual trunk after curb adjustment
		var sp := _aerial_species((attr >> 3) & 3, attr & 1, u)
		var ai := (attr >> 1) & 3
		ai = 2 if ai > 2 else ai
		if jit < 0.2:
			ai = maxi(ai - 1, 0)
		elif jit > 0.88:
			ai = mini(ai + 1, 2)
		if sp == "crepe_myrtle" or sp == "dogwood":
			ai = mini(ai, 1)
		var id: String = sp + "_" + AGE_NAMES[ai]
		# Falls Park lawn (by Passerelle Bistro & the hammock spot): limb up low evergreen magnolias so their skirt does not fill the rider's camera.
		if sp == "southern_magnolia" and p.distance_squared_to(Vector2(-97.9, 83.2)) < 22.0 * 22.0:
			var lid := Canopy.limbed_id(id)
			if lid != "":
				id = lid
		if not _late_segs.is_empty() and _on_late_way(p, LATE_CROWN[ai] * (0.85 + float(var3) / 7.0 * 0.4), ai == 0 or sp == "crepe_myrtle" or sp == "dogwood"):
			continue
		if _crown_over_walk(p, id, 0.85 + float(var3) / 7.0 * 0.4, false) != Vector2.ZERO:
			continue  # b40 POLISH2: a low crown over a walk
		# A wide leaf-off crown in a developed front yard can otherwise
		# become a medium ornamental via the species cap or age jitter.
		# Only upgrade surviving records, preserving density and colliders.
		if ai == 1 and (attr & 31) == StreetCanopy.LARGE_YARD and sp in ["willow_oak", "dogwood", "crepe_myrtle"] \
				and StreetCanopy.beside_homes(self, p):
			var sc := 0.85 + float(var3) / 7.0 * 0.4
			if StreetCanopy.oak_fits(self, p, sc) and not _on_late_way(p, LATE_CROWN[2] * sc) \
					and _crown_over_walk(p, "willow_oak_mature", sc, false) == Vector2.ZERO:
				id = "willow_oak_mature"
		var g := _at(p)
		var size := 0.85 + float(var3) / 7.0 * 0.4
		var lift := SURVIVORS.leap_crown(p, g.y, crown_lo(id), size)
		if lift == 0.: continue  # its crown would fill the Leap of Faith deck, which stands level with it
		ids.get_or_add(id, []).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1., lift, 1.) * size), g))
		spots.append(p)
		species.append(id)
		if ai > 0 and (attr & 0x20) == 0:  # colliders: medium / mature trunks, half of them (invisible-wall budget)
			trunks.append(g + Vector3(0, 2.0, 0))
	ArterialCanopy.append_tile(self, k, ids, spots, species, trunks)
	return [ids, spots, species, trunks]
const AGE_NAMES = ["young", "medium", "mature"]

# Batches of a tile's trees per draw tier and cell, worker-safe (reads only the _tt_* tables): [tier, key, cell, Array[Transform3D],
# PackedInt32Array idx]. tier 0 near (key = id, 64 m cells), 1 LOD1 (key = species, ages scaled to the reference LOD1), 2 near
# impostor cards (64 m cells), 3 far cards (128 m cells; key = species).
func _forest_batches(ids: Dictionary) -> Array:
	var near := {}    # id -> cell -> Array
	var l1 := {}      # species -> cell -> Array
	var c1 := {}
	var c2 := {}
	for id: String in ids:
		var ts: Array = ids[id]
		var sp := id.substr(0, id.rfind("_"))
		var lref: Array = _tt_l1.get(sp, [])
		var kl := 1.0
		if not lref.is_empty():
			kl = float(_tt_h.get(id, 1.0)) / maxf(float(_tt_h.get(lref[1], 1.0)), 0.01)
		var card: Array = _tt_card.get(sp, [])
		var cfam := ""
		if not card.is_empty():
			cfam = String(card[0]).substr(0, String(card[0]).rfind("_"))  # cards are shared inside a family (CARD_FAMILY)
		var kc := 1.0
		if not card.is_empty() and float(_tt_imp.get(id, -1.0)) > 0.0:
			kc = float(_tt_imp[id]) / float(card[1])
		var nkey := id
		var kn := 1.0
		if _tt_near.has(sp):  # near tier per species: the medium mesh, this age scaled to its height
			nkey = sp
			kn = float(_tt_h.get(id, 1.0)) / maxf(float(_tt_h.get(sp + "_medium", 1.0)), 0.01)
		var nd: Dictionary = near.get_or_add(nkey, {})
		for x: Transform3D in ts:
			var c64 := _tkey(Vector2(x.origin.x, x.origin.z), TREE_NEAR_CELL)
			nd.get_or_add(c64, []).append(x if is_equal_approx(kn, 1.0) else x.scaled_local(Vector3.ONE * kn))
			if not lref.is_empty():
				l1.get_or_add(sp, {}).get_or_add(c64, []).append(x if is_equal_approx(kl, 1.0) else x.scaled_local(Vector3.ONE * kl))
			if not card.is_empty():
				var xc := x if is_equal_approx(kc, 1.0) else x.scaled_local(Vector3.ONE * kc)
				if trees_legacy:  # one card layer, 128 m cells
					c1.get_or_add(cfam, {}).get_or_add(_tkey(Vector2(x.origin.x, x.origin.z), CELLS.trees), []).append(xc)
					continue
				c1.get_or_add(cfam, {}).get_or_add(c64, []).append(xc)
				c2.get_or_add(cfam, {}).get_or_add(_tkey(Vector2(x.origin.x, x.origin.z), CELLS.trees), []).append(xc)
	var out := []
	for pair in [[0, near], [1, l1], [2, c1], [3, c2]]:
		var groups: Dictionary = pair[1]
		for key in groups:
			var cells: Dictionary = groups[key]
			for cell in cells:
				var arr: Array = cells[cell]
				var idx := PackedInt32Array()
				idx.resize(arr.size())
				for i in arr.size():
					idx[i] = i
				out.append([pair[0], key, cell, arr, idx])
	return out

# One tile's forest on a worker: [batches, spots kept for hammocks / wildlife (every 4th tree), their species, colliders, total].
func _forest_job(k: Vector2i, out: Array):
	var g := _forest_gen(k)
	var spots: PackedVector2Array = g[1]
	var species: PackedStringArray = g[2]
	var ks := PackedVector2Array()
	var kp := PackedStringArray()
	var stands := PackedVector3Array()
	var nth := {}
	for i in spots.size():
		var n: int = nth.get(species[i], 0)  # spots, species and the transforms of each id are in the same order
		nth[species[i]] = n + 1
		if i % 4: continue
		var x: Transform3D = g[0][species[i]][n]
		ks.append(spots[i])
		kp.append(species[i])
		stands.append(Vector3(x.origin.y, x.basis.get_scale().x, x.basis.get_euler().y))
	var batches := _forest_batches(g[0])
	out.append(batches)
	out.append(ks)
	out.append(kp)
	out.append(g[3])
	out.append(spots.size())
	out.append(stands)

func _forest_emit(k: Vector2i) -> Array:
	if _ta_ready:
		if not _ta.has(k) and not ArterialCanopy.has_tile(k):
			return []
	elif _canopy.is_empty():
		return []
	_tree_tables()
	_in_river_water(Vector2.ZERO)  # b93: builds the river index here, on the main thread, before a worker reads it
	if _in_pump and not _cm_sync and not OS.has_feature("web"):  # a worker makes the tile's trees and MultiMesh batches; the item waits for it
		var res := []
		_cm_seq += 1
		var task := WorkerThreadPool.add_task(_forest_job.bind(k, res), false, "forest tile")
		_cm_jobs[_cm_seq] = {"kind": "forest", "k": k, "task": task, "out": res}
		_cm_wait = true
		return [_forest_item.bind(_cm_seq, k)]
	var res2 := []
	_forest_job(k, res2)
	return _forest_finish(k, res2)

func _forest_item(id: int, k: Vector2i):
	var j: Dictionary = _cm_jobs.get(id, {})
	if j.is_empty():
		return null
	if not _cm_sync and not WorkerThreadPool.is_task_completed(j.task):
		_cm_wait = true
		return [_forest_item.bind(id, k)]
	WorkerThreadPool.wait_for_task_completion(j.task)
	_cm_jobs.erase(id)
	return _forest_finish(k, j.out)

# Main thread: register the tile's spots, queue the trunk colliders and one emitter per MultiMesh cell.
func _forest_finish(k: Vector2i, f: Array) -> Array:
	var out := []
	if f.size() < 5 or f[0].is_empty():
		return out
	if not _forest_seen.has(k):
		_forest_seen[k] = true
		for i in f[5].size(): forest_stands[tree_spots.size() + i] = f[5][i]
		tree_spots.append_array(f[1])
		tree_species.append_array(f[2])
		_forest_n += int(f[4])
		stats.forest = _forest_n
	if server:
		return out
	var ft: Dictionary = (FOREST_TIERS.Mobile if OS.has_feature("mobile") or preload("res://world/env.gd").steam_deck() else FOREST_TIERS.Low) if density < 1.0 else FOREST_TIERS.High
	for b: Array in f[0]:
		var tier_i: int = b[0]
		var key: String = b[1]
		var cell: Vector2i = b[2]
		var ts: Array = b[3]
		var idx: PackedInt32Array = b[4]
		var specs := []
		match tier_i:
			0:
				var per_sp := not _is_age_id(key)  # near tier per species: "<species>_medium" names it, the medium mesh draws it
				var nid := key + "_medium" if per_sp else key
				specs.append(["nature_f_" + nid, _tree_near_mesh(nid), "trees", _vis_near(ft), null, null, [], "", ts, TREE_NEAR_CELL])
				if not _tt_l1.has(nid.substr(0, nid.rfind("_"))):  # no LOD1: the near mesh stands in for the mid tier
					specs.append(["nature_f_" + nid + "_mid", _tree_near_mesh(nid), "trees", _vis_lod1(ft), null, null, [], "", ts, TREE_NEAR_CELL])
			1:
				var path: String = _tt_l1[key][0]
				specs.append(["nature_f_" + key + "_mid", path, "trees", _vis_lod1(ft), null, null, [], "", ts, TREE_NEAR_CELL])
				if not _vis_shadow(ft).is_empty():
					specs.append(["nature_f_" + key + "_shadow", path, "trees", _vis_shadow(ft), null, null, [], "", ts, TREE_NEAR_CELL])
			_:
				var cid: String = _tt_famcard[key][0]
				var imp := _impostor_once(cid)
				var near_cards := tier_i == 2
				var cv: Array = _vis_card1(ft) if near_cards else _vis_card2(ft)
				specs.append(["nature_f_" + key + ("_card" if near_cards else "_far_card"), FOLIAGE % cid, "trees",
					cv, imp[0] if imp else _card(cid), imp[1] if imp else null, [], "", ts, cv[4]])
		for sp in specs:
			_detail_emit(k, sp, _mm_build.bind(sp, cell, idx), out)
	if not f[3].is_empty():
		if not tile_bodies.has(k):
			tile_bodies[k] = StaticBody3D.new()
			tile_bodies[k].name = "colliders"
		out.append(_forest_cols.bind(k, f[3], 0))
	return out

# The tile's trunk colliders, ITEM_US at a time (a dense tile holds hundreds).
func _forest_cols(k: Vector2i, trunks: PackedVector3Array, from: int) -> Array:
	var body: StaticBody3D = tile_bodies.get(k)
	if body == null:
		return []
	var t0 := Time.get_ticks_usec()
	for i in range(from, trunks.size()):
		var cs := CollisionShape3D.new()
		cs.shape = _forest_trunk
		cs.position = trunks[i]
		body.add_child(cs)
		if i + 1 < trunks.size() and Time.get_ticks_usec() - t0 > ITEM_US:
			return [_forest_cols.bind(k, trunks, i + 1)]
	return []

# Codex impostor: a unit quad (the shader billboards and sizes it from the JSON framing) + its material.
func _impostor(id: String) -> Array:
	var js := _imp_json(id)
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
	var src: Node3D = load(Canopy.src(FOLIAGE % id)).instantiate()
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
	var src: Node3D = load(Canopy.src(path)).instantiate()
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
	# b93: on the drawn surface (Main St's walk band, a shoulder, a lane) as riders and walkers are, not 2.5-17 cm into it
	return Transform3D(Basis(Vector3.UP.cross(-f), Vector3.UP, -f), _at(at, lift_at(at)))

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
	# A terrain-mounted cobra head includes a 2.45 m arm. Keep its entire
	# footprint away from an overhead slab, not just its pole off the road.
	if not _bridge_probe(p, 2.7).is_empty():
		stats.lamps_under_bridge = int(stats.get("lamps_under_bridge", 0)) + 1
		return Vector2.INF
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
			return q if _bridge_probe(q, 2.7).is_empty() else Vector2.INF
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
			# b93: each on the drawn walk at its own spot (the storefront's floor level buried them up to 1.3 m on S Main's grade)
			var bench := _grounded(t * Transform3D(Basis(), Vector3(-1, 0, -5.5)))
			_prop("bench", bench, Vector3(1.8, 1.0, 0.6))
			_prop("bike_rack", _grounded(t * Transform3D(Basis(), Vector3(1.3, 0, -5.5))))
			benches += 1
			if benches % 3 == 0:
				_prop("trash_can", _grounded(bench * Transform3D(Basis(), Vector3(-1.4, 0, 0))))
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
				if hit == null or used.has(Vector2i(hit / 60.0)) or OVERPASSES.above_road(hit) or (_woodruff_overpass and WOODRUFF.above_road(hit)) or (_verdae_overpass and (VERDAE.above_road(hit) or VERDAE.under_i85(hit))):
					continue
				used[Vector2i(hit / 60.0)] = true
				var dir := (b - a).normalized()
				var back := 6.0  # b33: a shallow crossing of a wide street (S Main's bridge, 17 m) left the post in the lane
				while back < 24.0 and in_carriageway(hit - dir * back + dir.orthogonal() * 3, 0.4):
					back += 2.0
				var post: Vector2 = hit - dir * back + dir.orthogonal() * 3
				if not is_nan(_trail_deck_y(post)):
					post -= dir.orthogonal() * 6  # try the grass across the trail
				if is_nan(_trail_deck_y(post)) and not in_carriageway(post, .4):
					_prop("trail_sign", _facing_xf(post, -dir))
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
				and _main_hw(r, _clean(r.pts)) == 0.0 and not _main_bridge(r)):  # b33: the bridge is 17 m wide, its planters stood in the lanes
			var off2: float = ROAD_W.get(r["class"], 8.0) / 2 + 2.2
			_along([r.pts], 25.0, func(p, n):
				for sd in [-1, 1]:
					var q: Vector2 = p + n * off2 * sd
					if _free_spot(q, false) and not in_carriageway(q, 0.6) and not _near_fitted_walk(q):
						_prop("sidewalk_planter", _facing_xf(q, -n * sd), Vector3(1.1, 0.75, 0.6)))
	if _has("res://assets/v2/props/gallery_sign.glb"):  # Pendleton St arts district: a gallery sign every 60 m, alternating sides
		var side := [1.0]
		for r in w.roads.filter(func(r): return r.get("name", "") == "Pendleton Street"):
			var off: float = ROAD_W.get(r["class"], 8.0) / 2 + 1.5
			_along([r.pts], 60.0, func(p, n):
				var q: Vector2 = p + n * off * side[0]
				if _free_spot(q, false) and not in_carriageway(q,.5):
					_prop("gallery_sign", _facing_xf(q, -n * side[0]), Vector3(0.6, 2.2, 0.3))
				side[0] = -side[0])
	_court_square_dress()  # b40 HERO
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
		if id == "trailhead_kiosk" and not server:
			# The kiosk batch picks the timber frame. The inset map has
			# its own UVs and faces the same way as the read point.
			var board := StandardMaterial3D.new()
			board.albedo_texture = TexAlias.tex("res://assets/v2/props/trailhead_map.png")
			board.roughness = .92
			board.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			_multimesh("kiosk_maps", path, props[id], "props", [0., 62., 0.], null, board, [], "map_board")
		if id.ends_with("edge_light"):  # their `light` points join the pool
			for t: Transform3D in props[id]:
				_pool_mark(t * Vector3(0, 0.56, 0))
	for k: Vector2i in _main_signal_specs:
		_defer(k, _main_signal_emit.bind(k))
	for k: Vector2i in _wire_signals:
		_defer(k, _wire_signals_emit.bind(k))
	for k: Vector2i in _street_blades:
		_defer(k, _street_blades_emit.bind(k))

# The Duke Energy lamp points (tools/bwg), deduped, off the carriageways and the trail, facing the nearest road; else v1's
# every 20 m both sides of Main St downtown (called at the end of the cached span: ~1.3 s of the build, pure data).
func _duke_lamps(w: Dictionary):
	if not ResourceLoader.exists(PROPS % "lamp_post"):
		return
	var main_segs := _seg_index(_segments(w.roads, func(r): return r.get("name", "") in MAIN and _v2(r.pts[0]).distance_to(landmarks_xz.get("main_street", Vector2.ZERO)) < 1500), 25.0)
	var lamp_seen := {}  # 2 m cells: Duke's layer lists some poles twice (dedupe within 2 m)
	for q in w.get("lamps", []):
		var lp := _lamp_fix(_v2(q))
		if NICHOLTOWN.exclude_park_prop(lp): continue
		if VILLAGE.BOUNDS.has_point(lp) and VILLAGE.plan(lp).distance_squared_to(Vector2(20.34,-7.8125))<.36:
			lp = VILLAGE.world(Vector2(29.43,-8.91))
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
		if _free_spot(lp, false) and not _near_fitted_walk(lp):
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
	var model := path
	var vendor := id in ["market_tent", "food_truck"]
	if vendor and label != id + "_0":
		var variant := "res://assets/v2/props/%s.glb" % label
		if _has(variant): model = variant
	var inst: Node3D = load(model).instantiate()
	node.add_child(inst)
	# Each stall shares the base light map and carries its own authored
	# collision. A bounding box here would wall off the whole canopy.
	_dress(label, xf, inst, path)
	if vendor and not inst.find_children("*","CollisionShape3D",true,false).is_empty():
		return node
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
	var closest:=[]
	var best_span:=INF
	# The kiosk faces -Z (toward fr), but all five bikes extend behind
	# the posts in +Z. Keep room at the rear wheel and at the screen.
	for i in 1200:
		var c := ref + Vector2.from_angle(i * 2.39996) * (.6 * sqrt(float(i)))
		if q.distance_squared_to(c)>400.: continue
		var pn := _path_near(c)
		if pn[0]<3.0: continue
		var fr:Vector2 = pn[1]
		if not _same_side(ref,c,spur!=Vector2.INF): continue
		if not _bcycle_clear(c,fr): continue
		var level:=_bcycle_level(c,fr)
		if level[1]<.172: return [c,fr,level[0]]
		if level[1]<best_span:
			best_span=level[1]
			closest=[c,fr,level[0]]
	if not closest.is_empty(): return closest
	stats.bcycle_no_site=stats.get("bcycle_no_site",0)+1
	return [q, _path_dir(q)]

# Set the whole rack on one shallow plane, wheels included. Sample the
# corners, lock line and rear strip. Reject landings on steep river banks.
func _bcycle_level(c:Vector2,fr:Vector2)->Array:
	var base:=_facing_xf(c,fr)
	var heights:=PackedFloat32Array()
	var positions:=PackedVector2Array()
	var dx:=.0
	var dz:=.0
	for z:float in [-.76,.7,2.16]:
		for x:float in [-3.88,-2.155,-.43,1.295,3.02]:
			var q:=base*Vector3(x,0.,z)
			var y:=ground_y(Vector2(q.x,q.z))
			heights.append(y)
			positions.append(Vector2(x,z))
			dx+=(x+.43)*y
			dz+=(z-.7)*y
	# Least-squares slope for the 5 x 3 grid. The cross-slope of the pad
	# stays shallow even on the hill down to the River Walk.
	dx=clampf(dx/(30.*1.725*1.725),-.058,.058)
	dz=clampf(dz/(10.*1.46*1.46),-.058,.058)
	var hi:=-INF
	var lo:=INF
	for i in heights.size():
		var level:=heights[i]-positions[i].dot(Vector2(dx,dz))
		hi=maxf(hi,level)
		lo=minf(lo,level)
	base.origin.y=hi+.039
	base.basis=base.basis*Basis(Quaternion(Vector3.UP,Vector3(-dx,1.,-dz).normalized()))
	return [base,hi-lo]

func _bcycle_clear(c:Vector2,fr:Vector2)->bool:
	var right:=fr.orthogonal()
	# A riverbed can be flatter than either bank. Check the kiosk, the
	# five lock positions, the backs of the bikes and the approach.
	for z:float in [-2.21,-.66,.82,2.68]:
		for x:float in [-3.05,-1.41,.34,2.14,3.92]:
			var pt:=c+fr*z+right*x
			if _in_river_water(pt,.96) or _in_pond(pt): return false
	for z:float in [2.7,-2.21,-.35]:
		for x:float in [-3.56,3.56,0.]:
			var pt:=c+fr*z+right*x
			if _path_near(pt)[0]<.283 or _in_keep(pt): return false
	# Test the whole rectangle. Checking corners alone lets a bay catch
	# a narrow wall or an angled corner between two posts.
	var box:=PackedVector2Array([c+fr*1.17-right*3.96,c+fr*1.17+right*3.96,
		c-fr*2.21+right*3.96,c-fr*2.21-right*3.96])
	var start:=_gcell(c-Vector2.ONE*4.65)
	var end:=_gcell(c+Vector2.ONE*4.65)
	for x in range(start.x,end.x+1):
		for z in range(start.y,end.y+1):
			for ring:PackedVector2Array in bld_grid.get(Vector2i(x,z),[]):
				if ring==_district_keep or lm_keep.has(ring): continue
				if not Geometry2D.intersect_polygons(box,ring).is_empty(): return false
	return true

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

# The same reservations govern curb parking, tree clearance and market day.
# Calculate them before loading the cached span so cooked and fresh builds
# share the identical layout.
var _market_sites := PackedVector2Array()
var _market_axis := Vector2.ZERO
var _market_length := 0.

func _market_plan(w: Dictionary):
	_market_sites.clear()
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
			var q: Vector2 = ends[0].lerp(ends[1], (i + 0.5) / 8.0) + dir.orthogonal() * 6.4 * side
			_market_sites.append(q)
		_market_axis = dir
	_market_length = ends[0].distance_to(ends[1]) if ends.size()==2 else 0.

func _near_market(p: Vector2, clearance: float) -> bool:
	if _market_sites.is_empty() or p.distance_squared_to(_market_sites[0])>32400.: return false
	for site in _market_sites:
		if p.distance_squared_to(site)<clearance*clearance: return true
	return false

# Actual pitches, in meters from the city origin. The ordering is also
# the vendors' save identity. The serving window opens on local +X.
const KITCHENS := [
	[Vector2(67., 68.), -PI*.51],                 # Falls Park east bank
	[Vector2(-130., 115.), .216],           # West End walk
	[Vector2(-1022., -729.), -.75],               # Unity Park welcome center
	[Vector2(154.956, -495.428), PI-.35795],     # Main Street curb
]

func _near_kitchen(q: Vector2, radius: float) -> bool:
	for site in KITCHENS:
		if q.distance_squared_to(site[0]) < radius * radius: return true
	return false

func _truck_pose(site: Array) -> Transform3D:
	var center: Vector2 = site[0]
	var frame := Basis(Vector3.UP,site[1])
	var wheels: Array[Vector3] = []
	for z: float in [-2.024,1.976]:
		for x: float in [-1.071,1.071]:
			var foot := frame * Vector3(x,0.,z)
			var q := center + Vector2(foot.x,foot.z)
			wheels.append(_at(q, lift_at(q)))
	# Fit the local grade to both axles. Use only the small suspension
	# allowance for imperfect paving, even on the sloped Main St curb.
	var right := (wheels[1]+wheels[3]-wheels[0]-wheels[2]).normalized()
	var back := (wheels[2]+wheels[3]-wheels[0]-wheels[1]).normalized()
	var y := (wheels[0].y+wheels[1].y+wheels[2].y+wheels[3].y)*.25 - .012
	return Transform3D(Basis(right,back.cross(right),back).orthonormalized(),Vector3(center.x,y,center.y))

const RAMP_LAWN := Vector2(-1161.6, -659.9)  # world mission "Welcome": stops/table.gd, step 4
func _street_props(w: Dictionary):
	if not _has("res://assets/v2/props/bench.glb"):
		return
	for poly in w.parks:
		var pts := PackedVector2Array(poly.map(_v2))
		var n := mini(4, int(_area(pts) / 5000.0))
		var r := Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			r = r.expand(q)
		# The one level picnic spot in Rock Quarry Garden is west of
		# the stream, well clear of the waterfall path and azalea beds.
		var lawn:=QUARRY.PICNIC
		if r.has_point(lawn) and Geometry2D.is_point_in_polygon(lawn,pts) and r.size.x<90.:
			_prop("picnic_table", Transform3D(Basis(Vector3.UP,.2),_plant_at(lawn)), Vector3(2.25,.83,1.73))
			continue
		var tries := 0
		while n > 0 and tries < 60:
			tries += 1
			var q := r.position + Vector2(rng.randf(), rng.randf()) * r.size
			if Geometry2D.is_point_in_polygon(q, pts) and _free_spot(q) and not _tree_on_walk(q) and not _near_kitchen(q,6.):
				n -= 1
				# The four ramps of the welcome day stand on this lawn: a
				# table there is where a rider lands. Move it to the edge.
				if q.distance_squared_to(RAMP_LAWN) < 23.0 * 23.0:
					q = RAMP_LAWN + (q - RAMP_LAWN).normalized() * 25.0
					if not Geometry2D.is_point_in_polygon(q, pts) or not _free_spot(q) or _tree_on_walk(q): continue
				_prop("picnic_table", _yaw(q), Vector3(2.25, 0.83, 1.73))
	for id in SEAT_MARKS:
		for xf: Transform3D in props.get(id, []):
			for m in SEAT_MARKS[id]:
				seats.append([xf * m, xf.basis.get_euler().y + (PI if m.z > 0 else 0.0)])
	for i in KITCHENS.size():
		var xf := _truck_pose(KITCHENS[i])
		var node := _prop_node("food_truck", xf, "food_truck_%d" % i)
		if node:
			food_trucks.append([TRUCK_VENDORS[i % TRUCK_VENDORS.size()], xf, xf * Vector3(1.65, 0, 0.55)])
	for i in _market_sites.size():
		var side := -1. if i%2==0 else 1.
		var q := _market_sites[i]
		var node := _prop_node("market_tent", _facing_xf(q, -_market_axis.orthogonal() * side), "market_tent_%d" % i)
		if node:
			node.visible = false
			for body in node.find_children("*","StaticBody3D",true,false): body.collision_layer = 0
			market_tents.append(node)
	stats.market_span_m = _market_length
	var pj := "res://data/places.json"
	var pl = JSON.parse_string(FileAccess.get_file_as_string(pj)) if FileAccess.file_exists(pj) else {}
	# restaurant patios (real OSM places): a picnic table on the nearest sidewalk within 12 m of each
	var sw_grid := {}
	for line in w.get("sidewalks", []) + w.get("trail", []):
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
		# b33: OSM sidewalk points sit inside the widened Main St parking bands; a patio table must stay off the carriageway
		if best != Vector2.INF and _free_spot(best + (best - rp).normalized() * 1.5, false) and not in_carriageway(best + (best - rp).normalized() * 1.5, 1.2):
			_prop("picnic_table", _facing_xf(best + (best - rp).normalized() * 1.5, rp - best), Vector3(2.25, 0.83, 1.73))
			patios += 1
	for i in pl.get("bcycle", []).size():
		var q := _v2(pl.bcycle[i].xz)  # data/geo/bcycle_stations.geojson (places.json), exactly
		var at := _bcycle_spot(q)
		stats.bcycle_moved_m = maxf(stats.get("bcycle_moved_m", 0.0), at[0].distance_to(q))
		q = at[0]
		var xf:Transform3D = at[2] if at.size()>2 else _facing_xf(q,at[1])
		var node := _prop_node("bcycle_station", xf, "bcycle_%d" % i)
		if node == null:
			continue
		var deck:=MeshInstance3D.new()
		deck.name="DockPaving"
		deck.mesh=preload("res://world/market/bike_bay.res")
		deck.visibility_range_end=RANGE.props
		deck.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(deck)
		var body:=StaticBody3D.new()
		var pad:=CollisionShape3D.new()
		var tray:=BoxShape3D.new()
		tray.size=Vector3(6.86,.305,2.94)
		pad.shape=tray
		pad.position=Vector3(-.43,-.1525,.704)
		body.add_child(pad)
		node.add_child(body)
		var bikes: Array[Node3D] = []
		for d in 5:
			var dm: Vector3 = anchors.get("bcycle_%d" % i, {}).get("dock_%d" % d, Vector3.INF)
			if dm == Vector3.INF or not _has("res://assets/v2/props/bcycle_bike.glb"):
				continue
			var bike: Node3D = load("res://assets/v2/props/bcycle_bike.glb").instantiate()
			for bm: MeshInstance3D in bike.find_children("*", "MeshInstance3D", true, false):
				bm.visibility_range_end = RANGE.props
			# The dock marker is the bike pivot. Its 72 cm offset already
			# puts the front hub and dock_mount over the lock at local z=0.
			bike.transform = Transform3D(xf.basis,dm)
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
var _park_grid := {}
func _in_any_park(q: Vector2) -> bool:
	if _park_grid.is_empty():
		for pk in parks_zones:
			for ring in pk.rings:
				if ring.is_empty(): continue
				var poly := PackedVector2Array(ring.map(_v2))
				var r := Rect2(poly[0], Vector2.ZERO)
				for pt in poly:
					r = r.expand(pt)
				for gx in range(floori(r.position.x / 256), floori(r.end.x / 256) + 1):
					for gz in range(floori(r.position.y / 256), floori(r.end.y / 256) + 1):
						_park_grid.get_or_add(Vector2i(gx, gz), []).append(poly)
		_park_grid[Vector2i(1 << 20, 0)] = []
	for poly: PackedVector2Array in _park_grid.get(Vector2i(floori(q.x / 256), floori(q.y / 256)), []):
		if Geometry2D.is_point_in_polygon(q, poly):
			return true
	return false

func _in_park(pk: Dictionary, q: Vector2) -> bool:
	for ring in pk.rings:
		if Geometry2D.is_point_in_polygon(q, PackedVector2Array(ring.map(_v2))):
			return true
	return false

func _park_spot(pk: Dictionary, near: Vector2, r: float) -> Vector2:
	for i in 40:
		var q := near + Vector2.from_angle(i * 2.39996) * (r * sqrt(i / 40.0))
		if NICHOLTOWN.exclude_park_prop(q): continue
		if _in_park(pk, q) and _free_spot(q) and not _in_river_water(q, 3.0):  # Falls Park's gazebo stood in the Reedy
			return q
	return Vector2.INF

func _park_put(kind: String, id: String, xf: Transform3D, box := Vector3.ZERO):
	park_counts[kind] = park_counts.get(kind, 0) + 1
	_prop(id, xf, box)

func _pocket_parks():
	for pk in parks_zones:
		var c := _v2(pk.c)
		var cls: String = pk["class"]
		if pk.name=="Rock Quarry Garden @ Cleveland Park":
			# A stone marker at the garden gate replaces the roadside post.
			if not server:
				park_signs += 1
				pocket_signs += int(cls == "pocket")
				park_counts["quarry_marker"] = 1
			continue
		if not server:  # entrance sign
			var e := _v2(pk.get("entry", pk.c))
			var dir := _v2(pk.get("entry_dir", [0, -1])).normalized()
			var q := e - dir * 2.0
			# At the Logan pocket park the mapped threshold falls on the
			# corner of a house. The name board stands north along its fence.
			if pk.name=="Ella Mae Logan Park": q+=dir.orthogonal()*2.72
			var module := "park_sign" if pk.get("owner", "city") == "city" else "park_sign_county"
			var sign := _placeholder(module, _facing_xf(q, dir if dir != Vector2.ZERO else _road_dir(q)), Vector3(0.12, 1.6, 0.12), Color("#5A4632"), pk.display, pk.name)
			park_signs += 1
			pocket_signs += int(cls == "pocket")
			park_counts[module] = park_counts.get(module, 0) + 1
		# The riverbank pavilion and its seating follow the real terraces.
		if pk.name=="Cancer Survivors Park": continue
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
			if pk.name != "Linky Stone Park":   # the children's garden has beds and trees there (linky_stone.gd)
				put.call("park_swing_set", "park_swing_set", c + Vector2(10, 4), 12.0, Vector3(3.2, 2.4, 1.6))
			var sh := _park_spot(pk, c + Vector2(-12, -6), 16.0)
			if sh != Vector2.INF and not server:
				if not UNITY_GROUNDS.PARK.has_point(sh):  # it has its own (unity_grounds.gd)
					_placeholder("picnic_shelter", _facing_xf(sh, c - sh), Vector3(6, 3, 10), Color.WHITE, "")
				park_counts.picnic_shelter = park_counts.get("picnic_shelter", 0) + 1
		if cls in ["community", "regional"]:
			var gz := _park_spot(pk, c + Vector2(18, -10), 20.0)
			if gz != Vector2.INF and not server:
				_placeholder("gazebo", _facing_xf(gz, c - gz), Vector3(4, 3, 4), Color.WHITE, "")
				park_counts.gazebo = park_counts.get("gazebo", 0) + 1
			var sh2 := _park_spot(pk, c + Vector2(-20, 14), 20.0)
			if sh2 != Vector2.INF and not server:
				if not UNITY_GROUNDS.PARK.has_point(sh2):  # it has its own (unity_grounds.gd)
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
	# Godot evaluates GeometryInstance3D visibility ranges at the MultiMesh AABB centre, not per tree.
	# Species/age batches can be very uneven inside a 128 m foliage cell, making nearby crowns jump tiers.
	# Keep near foliage batches to 64 m cells; the distant cards remain on the coarser batches for draw-call cost.
	var cell_size: float = TREE_NEAR_CELL if cat == "trees" and not vis.is_empty() and float(vis[1]) <= tier.young else CELLS[cat]
	if vis.size() > 4:  # trees round: the caller names the cell (the LOD0 / LOD1 / near-card layers share 64 m cells)
		cell_size = float(vis[4])
	# Keep both lamp tiers on the same smaller cells so the detailed
	# ironwork can be seen at rider height even near a block boundary.
	if cat=="props" and "_lamp_post_" in n: cell_size=64.
	var si := _specs.size()
	_specs.append([n, path, cat, vis, card, card_mat, PackedColorArray(customs), pick, ts, cell_size])
	var groups := {}  # cell -> indices into ts
	for i in ts.size():
		var t: Transform3D = ts[i]
		groups.get_or_add(_tkey(Vector2(t.origin.x, t.origin.z), cell_size), PackedInt32Array()).append(i)
	for k: Vector2i in groups:
		var tk := _tkey((Vector2(k) + Vector2.ONE * 0.5) * cell_size)
		if not _mms.has(tk):
			_mms[tk] = {"cells": PackedInt32Array(), "indices": PackedInt32Array()}
			_defer(tk, _mms_emit.bind(tk))
		var tile: Dictionary = _mms[tk]
		var start: int = tile.indices.size()
		tile.indices.append_array(groups[k])
		tile.cells.append_array([si, k.x, k.y, start, tile.indices.size()])

# Debug tools use the original triples. Streaming and far-field workers
# can skip whole cells without materializing their instance lists.
func _mms_unpack(tk: Vector2i) -> Array:
	var out := []
	if not _mms.has(tk): return out
	var tile: Dictionary = _mms[tk]
	var cells: PackedInt32Array = tile.cells
	for i in range(0, cells.size(), MM_STRIDE):
		out.append(cells[i])
		out.append(Vector2i(cells[i + 1], cells[i + 2]))
		out.append(tile.indices.slice(cells[i + 3], cells[i + 4]))
	return out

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
		return preload("res://world/env.gd").steam_deck() and (n.ends_with("_mid") or n.ends_with("_card"))
	if not trees_legacy:  # trees round: the near ps2 tree casts its own shadow (no LOD1 twin), LOD1 and the cards do not
		return n.ends_with("_mid") or n.ends_with("_card")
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

func _detail_mm_spec(spec: Array) -> bool:
	var n: String = spec[0]
	if n.begins_with("kitlod1_") or n.begins_with("propslod1_") or n.ends_with("_mid") or n.ends_with("_card") or n.ends_with("_shadow"):
		return false
	if n.begins_with("nature_"):
		return false  # Tree LOD0 must exist before a card/LOD1 hands over on approach.
	if n.begins_with("props_") and not b32_off and _hands_over(n):
		return false  # b32: a prop's LOD0 that hands over to an always-built LOD1 (lamp posts): a detail-only LOD0 left a hole
	if n.begins_with("props_") or n.begins_with("sfsign_") or n.begins_with("sfbusiness_") or n.begins_with("sfawning_") or n.begins_with("door"):
		return true
	if n.begins_with("storefront_") and spec[1].contains("/v2/"):
		return true
	return false

func _detail_mm_near(k: Vector2i, live := false) -> bool:
	if detail_bubble_radius <= 0.0:
		return false
	# b32: riding shrinks main's bubble to 80 m, which made signs, awnings and LOD1-less props of whole tiles pop in at ~130 m
	# (and out, in view, as the bubble shrank on setting off); the world keeps the walking radius as its floor
	var r := detail_bubble_radius if b32_off else maxf(detail_bubble_radius, DETAIL_FLOOR_M)
	return _tile_dist(k, detail_bubble_points()) < r + (100.0 if live else 50.0)
const DETAIL_FLOOR_M := 150.0

func _detail_emit(tk: Vector2i, spec: Array, emitter: Callable, out: Array):
	if detail_bubble_active and _detail_mm_spec(spec):
		_detail_mm_calls.get_or_add(tk, []).append(emitter)
		if _detail_mm_near(tk):
			out.append(emitter)
			_detail_mm_live[tk] = true
	else:
		out.append(emitter)

func _mms_emit(tk: Vector2i) -> Array:  # the tile's MultiMesh cells: [spec, cell, instance indices, ...], one item each
	var tile: Dictionary = _mms[tk]
	var cells: PackedInt32Array = tile.cells
	var out := []
	var details := []
	for i in range(0, cells.size(), MM_STRIDE):
		var spec: Array = _specs[cells[i]]
		var cell := Vector2i(cells[i + 1], cells[i + 2])
		var indices: PackedInt32Array = tile.indices.slice(cells[i + 3], cells[i + 4])
		# Silhouettes first: small signs and furniture must not delay the canopy.
		var target: Array = out if String(spec[0]).begins_with("nature_") else details
		_detail_emit(tk, spec, _mm_build.bind(spec, cell, indices), target)
	out.append_array(details)
	return out

const DETAIL_MM_MS := 3.0
var _detail_mm_prog := {}  # tile -> [emitters, index of the next one] while its fine visuals are being built over frames
func _detail_mm_update(sync := false):
	if not detail_bubble_active:
		return
	var added := false
	for k: Vector2i in _detail_mm_calls:
		if not _built.has(k) or not tiles.has(k):
			continue
		if not _cur.is_empty() and _cur.k == k:
			continue
		var part := _detail_mm_prog.has(k)  # half emitted: counts as live (its children go if it is no longer wanted)
		var live := _detail_mm_live.has(k) or part
		var want := _detail_mm_near(k, live)
		if want == live and not (want and part):
			continue
		if want:
			if added and not sync:
				continue
			var calls: Array = _detail_mm_prog[k][0] if part else _detail_mm_calls[k].duplicate()  # a working copy: items may add items
			var i: int = _detail_mm_prog[k][1] if part else 0
			var t0 := Time.get_ticks_usec()
			_in_pump = not sync  # like a pump item: a cell may hand itself back to wait for its glb or its buffer worker
			_in_detail = not sync
			while i < calls.size():  # a tile's cells over several frames: DETAIL_MM_MS a frame
				var res = calls[i].call()
				i += 1
				if res is Array and not res.is_empty():
					var rest := calls.slice(i)
					calls.resize(i)
					calls.append_array(res)
					calls.append_array(rest)
				if _cm_wait:
					_cm_wait = false
					break
				if not sync and Time.get_ticks_usec() - t0 > DETAIL_MM_MS * 1000.0:
					break
			_in_pump = false
			_in_detail = false
			if i < calls.size():
				_detail_mm_prog[k] = [calls, i]
			else:
				_detail_mm_prog.erase(k)
				_detail_mm_live[k] = true
			added = true
		else:
			_detail_mm_prog.erase(k)
			_cm_drop_detail(k)
			for child: Node in tiles[k].get_children():
				if child.is_in_group("detail_bubble_visual"):
					for kind in ["src", "em"]:
						var key: String = child.get_meta(kind, "")
						if key == "" or not _mm_use.has(key):
							continue
						_mm_use[key] -= 1
						if _mm_use[key] <= 0:
							_mm_use.erase(key)
							if kind == "src":
								_mm_src.erase(key)
							elif _em_mats.has(key):
								_emissive.erase(_em_mats[key])
								_em_mats.erase(key)
					child.free()
			_detail_mm_live.erase(k)

# The glb's visual mesh (most faces, never `trunk`; or the `pick` node; or the card), its transform and, for v2
# foliage, the wind material. Cached: MultiMeshes of every tile share one mesh + material per asset.
func _mm_key(path: String, pick: String, card: Mesh) -> String:
	return "%s|%s|%d" % [path, pick, card.get_instance_id() if card else 0]

func _mm_source(path: String, pick: String, card: Mesh) -> Array:
	var key := _mm_key(path, pick, card)
	if _mm_src.has(key):
		return _mm_src[key]
	if card:  # an impostor card: its own mesh and material, the glb is only its id (trees round: never load the big tree for it)
		var ec := [card, Transform3D(), null]
		var capc := MOB_SMALL if path.contains("/foliage/") or path.contains("/props/") else MOB_MAX
		for i in card.get_surface_count():
			_mob_mat(card.surface_get_material(i), capc)
		_mm_src[key] = ec
		return ec
	if MEADOW.has(path):
		if not foliage_mats.has(path):
			var meadow := ShaderMaterial.new()
			meadow.shader = preload("res://interact/foliage_wind_disturb.gdshader")
			meadow.set_shader_parameter("meadow", true)
			var rock := path.ends_with("/river_stone.res")
			meadow.set_shader_parameter("flatten", 0.0 if rock else 1.0)
			meadow.set_shader_parameter("bend_m", 0.0 if rock else 0.6)
			meadow.set_shader_parameter("sway_m", 0.0 if rock else (0.034 if path.ends_with("/winterberry.res") else 0.066))
			foliage_mats[path] = meadow
			if season != "": _season_key(path, season)
		_mm_src[key] = [preload("res://world/town_flowers.gd").SHRUB if path.ends_with("/winterberry.res") else MEADOW[path], Transform3D.IDENTITY, foliage_mats[path]]
		return _mm_src[key]
	var cp := Canopy.src(path)  # b40: the canopy twin of a tree glb (== path when off)
	var src: Node3D = load(cp).instantiate()
	var mi: MeshInstance3D = src.find_child(pick, true, false) if pick else null
	for m: MeshInstance3D in ([] if pick else src.find_children("*", "MeshInstance3D", true, false)):
		if not m.name.begins_with("trunk") and (mi == null or _nfaces(m.mesh) > _nfaces(mi.mesh)):
			mi = m
	var e := [card, Transform3D(), null] if card else [mi.mesh, mi.transform, (Canopy.material(cp, season) if cp != path else _wind_mat(mi, path)) if path.begins_with("res://assets/v2/foliage/") else null]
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

# A MultiMesh source glb loads on a worker (threaded ResourceLoader request, its textures included) instead of inside the
# pump: _mm_prefetch asks for a tile's glbs as the tile starts, _mm_ready is true once the glb is cached (or cannot be
# waited for: a synchronous build, a path the loader does not know).
var _mm_pf := {}  # path -> true once requested
var _in_pump := false  # _pump is running an item: only then may a MultiMesh cell hand itself back to wait for its glb
func _mm_prefetch(k: Vector2i):
	# WebGL scene activation can stall a threaded shared-mesh request indefinitely.
	# The budgeted emitter loads each shared mesh once on the main thread instead.
	if not _resource_threads(): return
	var e = _mms.get(k)
	if e == null or _cm_sync:
		return
	var cells: PackedInt32Array = e.cells
	for i in range(0, cells.size(), MM_STRIDE):
		var path: String = Canopy.src(_specs[cells[i]][1])
		if _specs[cells[i]][4] != null or MEADOW.has(path):
			continue  # cards and meadow meshes are already resident
		if path != "" and not _mm_pf.has(path) and not ResourceLoader.has_cached(path) and ResourceLoader.exists(path):
			_mm_pf[path] = true
			LoadGate.request(path, "", false)

func _mm_ready(path: String) -> bool:
	if MEADOW.has(path): return true
	path = Canopy.src(path)
	if not _resource_threads(): return true
	if _cm_sync or path == "" or ResourceLoader.has_cached(path):
		return true
	if not _mm_pf.has(path):
		if not ResourceLoader.exists(path):
			return true
		_mm_pf[path] = true
		LoadGate.request(path, "", false)
	match LoadGate.status(path):
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		ResourceLoader.THREAD_LOAD_LOADED:
			LoadGate.fetch(path)  # into the cache; the load() in _mm_source is a hit
	return true

func _mm_build(spec: Array, k: Vector2i, idx: PackedInt32Array):
	var path: String = spec[1]
	var card: Mesh = spec[4]
	var customs: PackedColorArray = spec[6]
	var ts: Array = spec[8]
	var key := _mm_key(path, spec[7], card)
	if _in_pump and not _mm_src.has(key) and card == null and not _mm_ready(path):
		_cm_wait = not _cm_sync
		return [_mm_build.bind(spec, k, idx)]  # its glb loads on a worker: this cell runs again next frame
	var _pt := Time.get_ticks_usec()
	var sm := _mm_source(path, spec[7], card)
	if pump_prof: PerfTelemetry.add(&"pm_src", Time.get_ticks_usec() - _pt)
	if _in_pump and idx.size() >= MM_ASYNC_MIN and not OS.has_feature("web"):  # a big cell: its instance buffer is filled on a worker
		_cm_seq += 1
		var out := []
		var tk := _tkey((Vector2(k) + Vector2.ONE * 0.5) * float(spec[9]))
		var task := WorkerThreadPool.add_task(_mm_fill.bind(ts, idx, sm[1], customs, out), false, "multimesh buffer")
		_cm_jobs[_cm_seq] = {"kind": "mm", "k": tk, "task": task, "out": out, "detail": _in_detail}
		_cm_wait = not _cm_sync
		return [_mm_item.bind(_cm_seq, spec, k, idx, sm, key)]
	var res := _mm_fill(ts, idx, sm[1], customs, [])
	_mm_make(spec, k, idx, sm, key, res[0], res[1])

# A MultiMesh's instance data. Reading `buffer` makes the graphics card hand it back, and the game waits for it (7 to 8 ms
# each time on a Steam Deck), so whoever fills a buffer leaves a copy on the node. All copies together are about 1 MB.
static func instances_of(node: MultiMeshInstance3D, source: MultiMesh = null) -> PackedFloat32Array:
	var mm := source if source else node.multimesh
	var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
	var kept: PackedFloat32Array = node.get_meta(&"instances", PackedFloat32Array())
	return kept if not kept.is_empty() and kept.size() == mm.instance_count * stride else mm.buffer

const MM_ASYNC_MIN := 48  # instances: a cell this big has its buffer filled by a worker (_mm_fill)
var _in_detail := false  # _detail_mm_update is running emitters (they may hand themselves back like pump items)

# The instance buffer of a MultiMesh cell: per instance the 3 x 4 transform rows, then the custom data (MultiMesh buffer
# layout), and the sum of the origins. Pure: a worker runs it. out (worker use): gets [buffer, origin sum].
func _mm_fill(ts: Array, idx: PackedInt32Array, mt: Transform3D, customs: PackedColorArray, out: Array) -> Array:
	# the whole instance buffer at once (perf round: set_instance_transform per instance was most of a tile's build)
	var has_customs: bool = not customs.is_empty()
	var stride := 12 + (4 if has_customs else 0)
	var buf := PackedFloat32Array()
	buf.resize(idx.size() * stride)
	var c := Vector3.ZERO
	var o := 0
	for i in idx.size():
		var t: Transform3D = ts[idx[i]]
		var x := t * mt
		var b := x.basis
		buf[o] = b.x.x; buf[o + 1] = b.y.x; buf[o + 2] = b.z.x; buf[o + 3] = x.origin.x
		buf[o + 4] = b.x.y; buf[o + 5] = b.y.y; buf[o + 6] = b.z.y; buf[o + 7] = x.origin.y
		buf[o + 8] = b.x.z; buf[o + 9] = b.y.z; buf[o + 10] = b.z.z; buf[o + 11] = x.origin.z
		if has_customs:
			var cd: Color = customs[idx[i]]
			buf[o + 12] = cd.r; buf[o + 13] = cd.g; buf[o + 14] = cd.b; buf[o + 15] = cd.a
		o += stride
		c += t.origin
	var res := [buf, c]
	out.append_array(res)
	return res

func _mm_item(id: int, spec: Array, k: Vector2i, idx: PackedInt32Array, sm: Array, key: String):
	var j: Dictionary = _cm_jobs.get(id, {})
	if j.is_empty():
		return null
	if not _cm_sync and not WorkerThreadPool.is_task_completed(j.task):
		_cm_wait = true
		return [_mm_item.bind(id, spec, k, idx, sm, key)]
	WorkerThreadPool.wait_for_task_completion(j.task)
	_cm_jobs.erase(id)
	_mm_make(spec, k, idx, sm, key, j.out[0], j.out[1])
	return null

func _mm_make(spec: Array, k: Vector2i, idx: PackedInt32Array, sm: Array, key: String, buf: PackedFloat32Array, c: Vector3):
	var n: String = spec[0]
	var path: String = spec[1]
	var cat: String = spec[2]
	var vis: Array = spec[3]
	var card: Mesh = spec[4]
	var card_mat: Material = spec[5]
	var customs: PackedColorArray = spec[6]
	var cell_size: float = spec[9]
	var mmi := MultiMeshInstance3D.new()
	mmi.set_meta("src", key)
	_mm_use[key] = _mm_use.get(key, 0) + 1
	mmi.name = "%s_%d_%d" % [n, k.x, k.y]
	mmi.multimesh = MultiMesh.new()
	mmi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	mmi.multimesh.use_custom_data = not customs.is_empty()
	var painted := CityPaint.street_mesh(mmi.name)
	mmi.multimesh.mesh = painted if painted else sm[0]
	if sm[2]:
		mmi.material_override = sm[2]
	elif card_mat:
		mmi.material_override = card_mat
	if "rectangular_gazebo" in path:
		var timber := ShaderMaterial.new()
		timber.shader = load("res://world/gazebo.gdshader")
		mmi.material_override = timber
	var _pt := Time.get_ticks_usec()
	mmi.multimesh.instance_count = idx.size()
	mmi.multimesh.buffer = buf
	mmi.set_meta(&"instances", buf)  # instances_of(): MultiMesh.buffer would fetch it back from the graphics card
	if pump_prof: PerfTelemetry.add(&"pm_buf", Time.get_ticks_usec() - _pt)
	if not _district_rings.is_empty() and (n.begins_with("lamp") or n.begins_with("storefront") or n.begins_with("sf") or n.begins_with("house") or n.begins_with("mill")):
		mmi.set_meta("district_buf", buf)  # b36: _district_apply_tile collapses the instances inside the cleared site
	if cat not in ["trees", "grass"] and idx.size() > 0 and terrain and not b32_off:
		# b32 (docs/PERF-b32-deck.md): the visibility range is measured to the AABB centre, so every non-tree cell gets the
		# cell's own box (as the trees do): LOD0 / LOD1 of one cell hand over at the same centre, and the far proxies
		# (far_field.gd) share it
		var bounds:=_cell_box(k,float(cell_size))
		if cat=="props" and "_lamp_post_" in n:
			# Lamp prop pairs have no FarField surrogate. Centre both on
			# the same real posts. The old vertical offset alone was 60 m,
			# greater than the entire near range.
			var centre:=c/float(idx.size())+Vector3.UP*4.
			var half:=Vector3(cell_size+5.,120.,cell_size+5.)
			bounds=AABB(centre-half,half*2.)
		mmi.multimesh.custom_aabb = bounds
	if cat == "trees" and vis.size() > 4 and idx.size() > 0:
		# trees round: the range checks measure to the AABB centre, so the box is the cell's (a regular grid, the same centre for
		# the near / LOD1 / near-card layers of a species): tiers of one cell hand over at the same distance, never with a gap
		var cs := float(cell_size)
		var my: float = terrain.height((k.x+.5)*cs,(k.y+.5)*cs) if terrain else c.y/idx.size()  # Same survey height for every age/species tier in this cell.
		mmi.multimesh.custom_aabb = AABB(Vector3(k.x * cs - 12.0, my - 100.0, k.y * cs - 12.0), Vector3(cs + 24.0, 240.0, cs + 24.0))  # +12 m: crowns / cards past the cell edge
	var lo := (0.5 if OS.has_feature("mobile") else 0.6) if density < 1.0 and cat in ["buildings", "houses", "mills", "props"] else 1.0  # Low / mobile: shorter
	mmi.visibility_range_end = RANGE[cat] * lo
	if vis:
		mmi.visibility_range_begin = vis[0] * lo
		mmi.visibility_range_end = vis[1] * lo
		mmi.visibility_range_end_margin = vis[2]
		var bm: float = float(vis[3]) if vis.size() > 3 else 0.0  # trees round: begin margin (the near neighbour fades out over it)
		mmi.visibility_range_begin_margin = bm
		# Self fade is Forward+ only; on Mobile/Compatibility Godot disables hysteresis for that mode,
		# so impostor cards can hard-pop at the threshold. Keep the margin as hysteresis there.
		var fade_supported := RenderingServer.get_current_rendering_method() == "forward_plus"
		var no_fade := cat == "trees" and Canopy.on()  # b40: an opaque canopy hands over without alpha (a mid-fade cell drew see-through crowns); margins stay as hysteresis
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED if no_fade else \
			GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if (vis[2] > 0 or bm > 0.0) and fade_supported else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if cat == "trees" and not fade_supported:
			mmi.visibility_range_begin_margin = 0.0
			mmi.visibility_range_end_margin = 0.0
	if cat not in ["trees", "grass"] and not b32_off and not _hands_over(n):
		# b32: the last tier of a cell ends half a cell diagonal later, so no instance leaves before its own distance passes
		# the category range (it used to vanish up to 181 m early in a 256 m cell: houses at ~50 m on Low)
		mmi.visibility_range_end += float(cell_size) * 0.7072
	mmi.cast_shadow = _cast_mode(n, cat)
	# Far prop LODs and single-tier props do not cast long-distance shadow passes.
	# The near prop mesh keeps its existing shadow inside its 40 m draw range.
	if n.begins_with("propslod1_") or (n.begins_with("props_") and (vis.is_empty() or float(vis[1]) > 40.0)):
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.layers = _tree_layers(n)
	mmi.set_meta("path", path)  # checks: LOD triangle counts per mesh
	mmi.set_meta("center", c / idx.size())  # for checks: headless MultiMesh AABBs/transforms read back empty
	if detail_bubble_active and _detail_mm_spec(spec):
		mmi.add_to_group("detail_bubble_visual")
	if n.begins_with("nature_") and n.ends_with("_card"):
		mmi.set_meta("card", true)
	_pt = Time.get_ticks_usec()
	for rule in _em_rules:
		_emissive_on(mmi, rule[0], rule[1])
	if pump_prof: PerfTelemetry.add(&"pm_em", Time.get_ticks_usec() - _pt)
	_pt = Time.get_ticks_usec()
	_tile(_tkey((Vector2(k) + Vector2.ONE * 0.5) * cell_size)).add_child(mmi)
	if pump_prof:
		var _pa := Time.get_ticks_usec() - _pt
		PerfTelemetry.add(&"pm_add", _pa)
		var _pk := n.get_slice("_", 0) + ("_" + n.get_slice("_", 1) if n.begins_with("nature_") else "")
		PerfTelemetry.add(StringName("pa_" + _pk), _pa)
		PerfTelemetry.add(StringName("pn_" + _pk), 1000)  # count x 1000 (ms_per_frame column = adds per frame)
		if _pa > 3000:
			PerfTelemetry.log_line("PM_ADD_SLOW t=%d ms=%.1f name=%s n=%d tile_children=%d" % [Time.get_ticks_msec(), _pa / 1000.0, n, idx.size(), mmi.get_parent().get_child_count()])

# b32: the cell box every non-tree MultiMesh cell (and its far proxy) is measured from. Instances stand inside the cell;
# CELL_BOX_PAD covers their extent past its edge (a 24 m mill wing, a storefront's depth).
const CELL_BOX_PAD := 32.0
func _cell_box(k: Vector2i, cs: float) -> AABB:
	# the raster alone: foundation pads stream in and out, and the box (its centre) must be the same whenever it is made
	var my: float = terrain._base_height((k.x + 0.5) * cs, (k.y + 0.5) * cs) if terrain else 0.0
	return AABB(Vector3(k.x * cs - CELL_BOX_PAD, my - 120.0, k.y * cs - CELL_BOX_PAD), Vector3(cs + 2.0 * CELL_BOX_PAD, 360.0, cs + 2.0 * CELL_BOX_PAD))

# Specs whose range end hands over to a LOD1 sibling (kit "kitlod1_<n>", props "propslod1_<id>"): not the cell's last tier.
var _lod_pairs := {}
func _hands_over(n: String) -> bool:
	if _lod_pairs.is_empty():
		_lod_pairs[""] = true
		for s: Array in _specs:
			var sn: String = s[0]
			if sn.begins_with("kitlod1_"):
				_lod_pairs[sn.trim_prefix("kitlod1_")] = true
			elif sn.begins_with("propslod1_"):
				_lod_pairs["props_" + sn.trim_prefix("propslod1_")] = true
	return _lod_pairs.has(n)

# The draw tiers a tree MultiMesh was made with (the lazy forest has its own): far_field.gd's card hand-over.
func _tree_tier_of(n: String) -> Dictionary:
	if n.begins_with("nature_f_"):
		return (FOREST_TIERS.Mobile if OS.has_feature("mobile") or preload("res://world/env.gd").steam_deck() else FOREST_TIERS.Low) if density < 1.0 else FOREST_TIERS.High
	return tier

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
		var id := path.get_file().get_basename()
		if not path.contains("/ps2/") and ["_young", "_medium", "_mature"].any(func(age): return id.ends_with(age)):
			if src.albedo_texture and src.albedo_texture.resource_path.contains("foliage_atlas_"):
				m.set_shader_parameter("leaf_tiles", 4.0)
		m.set_shader_parameter("normal_tex", src.normal_texture)
		m.set_shader_parameter("orm_tex", src.roughness_texture)  # Codex: ORM png in the roughness slot
	if src == null or src.roughness_texture == null:  # the ps2 tree atlas has no ORM: AO 1, roughness .9, metallic 0
		m.set_shader_parameter("orm_tex", _flat_orm())
	return m

var _flat_orm_tex: ImageTexture
func _flat_orm() -> ImageTexture:
	if _flat_orm_tex == null:
		var img := Image.create(2, 2, false, Image.FORMAT_RGB8)
		img.fill(Color(1.0, 0.9, 0.0))
		_flat_orm_tex = ImageTexture.create_from_image(img)
	return _flat_orm_tex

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
func _apply_emissive_level(nt: float) -> void:
	_night_level = nt
	if _night_emissive_last >= 0.0 and absf(nt - _night_emissive_last) < NIGHT_EMISSIVE_STEP:
		return
	_night_emissive_last = nt
	night_emissive_update_count += 1
	for m: BaseMaterial3D in _emissive:
		m.emission_energy_multiplier = float(m.get_meta("base_e", 2.0)) * nt

# b40 HERO: Main St's trees are wrapped in warm white lights every evening (downtown Greenville's year-round tree lights):
# a spiral up each trunk and four strands draped out under the crown. Tiny billboards in one MultiMesh per 128 m cell,
# night_only (built on the first dark lamp tick from main_st_trees, which the build cache keeps); no lights, no shadows.
const STRING_LIGHTS := true  # b40: false = no tree lights (pending Bennett's approval)
var main_st_trees := PackedVector2Array()
var _string_lights: Array = []
func _string_lights_build():
	var cells := {}
	var r := RandomNumberGenerator.new()
	r.seed = 1876
	for p: Vector2 in main_st_trees:
		var base := _plant_at(p)
		var pts := cells.get_or_add(Vector2i((p / 128.0).floor()), PackedVector3Array()) as PackedVector3Array
		var a0 := r.randf() * TAU
		for k in 14:  # trunk spiral, 1.8 -> 4.2 m
			var a := a0 + k * 0.95
			pts.append(base + Vector3(cos(a) * 0.3, 1.8 + k * 0.17, sin(a) * 0.3))
		for s in 4:  # strands out along the lower limbs, sagging between
			var a := a0 + s * TAU / 4.0 + r.randf_range(-0.3, 0.3)
			var reach := r.randf_range(2.4, 3.4)
			for k in 8:
				var t := (k + 1) / 8.0
				pts.append(base + Vector3(cos(a) * (0.35 + reach * t), 4.3 + 0.7 * t - 0.35 * sin(t * PI), sin(a) * (0.35 + reach * t)))
		cells[Vector2i((p / 128.0).floor())] = pts
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	var m := ShaderMaterial.new()
	m.shader = load("res://world/string_lights.gdshader")
	quad.material = m
	for c in cells:
		var pts: PackedVector3Array = cells[c]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = quad
		mm.instance_count = pts.size()
		for i in pts.size():
			mm.set_instance_transform(i, Transform3D(Basis(), pts[i]))
		var mi := MultiMeshInstance3D.new()
		mi.name = "string_lights"
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 320.0 if density >= 1.0 else 180.0
		mi.add_to_group("night_only")
		mi.visible = night_on
		add_child(mi)
		_string_lights.append(mi)
	stats.string_lights = [main_st_trees.size(), cells.size()]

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
	_apply_emissive_level(nt)  # avoid rewriting every emissive material on every render frame
	_fade_pools(get_process_delta_time(), nt)  # b34: lamp lights fade in / out every frame (never pop)
	_lamp_t -= get_process_delta_time()
	if _lamp_t > 0.0 and on == (lit_lamps > 0):
		return
	_lamp_t = 0.25
	if on and _string_lights.is_empty() and STRING_LIGHTS and not main_st_trees.is_empty():
		_string_lights_build()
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
	if not _district_rings.is_empty():  # b36: no light from a lamp or porch the Conference District cleared
		near = near.filter(func(h): return not _district_lamp(Vector2(h.x, h.z)))
		cobras = cobras.filter(func(h): return not _district_lamp(Vector2(h.x, h.z)))
		porches = porches.filter(func(h): return not district_hidden("buildings", Vector2(h.x, h.z)))
	var caps := [lamp_pool.size(), cobra_pool.size(), porch_pool.size()]  # b34: most lights visible at once per pool
	if _mobile_rd():
		# world-content round (High on the Mobile renderer): it lights a mesh with at most MOBILE_LIGHTS omni and as many
		# spot lights, and with more of them paired it lit none (Main St at night read unlit); so only the nearest
		# lamps + porch lights (hero omni lights in range count against it) and the nearest cobra spots are on
		# b34: the riders' own lamps (bike head / tail light, helmet lamp) count against the same per-mesh budget: with
		# them on top of 8 pool lights the street piece under a cyclist went over 8 and flickered as pairs changed
		var own := _rider_lights(cam)
		var cap := maxi(0, MOBILE_LIGHTS - _hero_lit(cam) - own.x)
		near = _keep_served(near, lamp_pool, cam).slice(0, cap)
		porches = _keep_served(porches, porch_pool, cam).slice(0, maxi(0, cap - near.size()))
		cobras = _keep_served(cobras, cobra_pool, cam).slice(0, maxi(0, MOBILE_LIGHTS - own.y))
		caps = [cap, maxi(0, MOBILE_LIGHTS - own.y), 0]
	else:
		near = _keep_served(near, lamp_pool, cam)
		porches = _keep_served(porches, porch_pool, cam)
		cobras = _keep_served(cobras, cobra_pool, cam)
	lit_lamps = _retarget(near, lamp_pool, 1.8 if _mobile_rd() else 1.4, caps[0])
	if _mobile_rd():  # porches take what the lamps (lit or still fading out) leave of the budget
		caps[2] = maxi(0, caps[0] - lamp_pool.filter(func(l): return l.visible).size())
	lit_cobras = _retarget(cobras, cobra_pool, 2.0, caps[1])
	lit_porches = _retarget(porches, porch_pool, 0.5, caps[2])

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
	if is_inside_tree():
		for l in get_tree().get_nodes_in_group("guest_lamps"):  # lamps that come along on something: Santa's float
			if l is OmniLight3D and l.is_visible_in_tree() and l.light_energy > 0.0 and l.global_position.distance_to(cam) < 80.0:
				n += 1
	return n

func _win_ok(g: Node) -> bool:
	return (g.name.begins_with("buildings_") or g.name.begins_with("storefront_") or g.name.begins_with("house") or g.name.begins_with("mill_")) and not g.has_meta("emissive") \
		and not (_bmat != null and g.get("material_override") == _bmat)  # b33: building.gdshader lights its own windows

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

# b34 (Bennett: "when biking, the street lights flash and flicker"): the pool used to hand light i to the i-th nearest
# lamp every 0.25 s and switch the rest off. Riding, the distance order changes all the time, so lights jumped between
# lamps (under physics interpolation, Deck / Low, a jumped light was drawn sliding across the street for a frame) and
# lamps at the edge of the set popped on and off. Now a lamp keeps its light while it stays in the set (and the set
# prefers lamps already lit, _keep_served), a light only moves once it has faded out, and lights fade in / out over
# ~0.35 s. Pool lights are never physics-interpolated (they are placed from _process, not the physics tick).
const LAMP_FADE := 3.0          # energy fraction per second
const LAMP_KEEP_M := 10.0       # a lit lamp stays in the set until a dark one is this much nearer

func _keep_served(spots: Array, pool: Array[Light3D], cam: Vector3) -> Array:
	var served := {}
	for l in pool:
		if l.has_meta("spot") and float(l.get_meta("want", 0.0)) > 0.0: served[l.get_meta("spot")] = true
	var out := spots.duplicate()
	out.sort_custom(func(a, b): return a.distance_to(cam) - (LAMP_KEEP_M if served.has(a) else 0.0) < b.distance_to(cam) - (LAMP_KEEP_M if served.has(b) else 0.0))
	return out

func _retarget(near: Array, pool: Array[Light3D], energy: float, cap: int) -> int:
	var wanted := {}
	for h in near.slice(0, mini(near.size(), pool.size())): wanted[h] = true
	var visible := 0
	for l in pool:
		if l.physics_interpolation_mode != Node.PHYSICS_INTERPOLATION_MODE_OFF:
			l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		l.set_meta("energy", energy)
		if l.has_meta("spot") and wanted.has(l.get_meta("spot")):
			var spot = l.get_meta("spot")
			l.set_meta("want", 1.0)
			wanted.erase(spot)
		else:
			l.set_meta("want", 0.0)  # fades out; free once dark
		if l.visible: visible += 1
	for l in pool:  # dark, free lights take the lamps not yet served (never above the budget)
		if wanted.is_empty() or visible >= cap: break
		if l.visible: continue
		var h: Vector3 = wanted.keys()[0]
		wanted.erase(h)
		l.set_meta("spot", h)
		l.set_meta("want", 1.0)
		l.set_meta("level", 0.0)
		l.global_position = h + Vector3.DOWN * 0.3
		l.light_energy = 0.0
		l.visible = true
		visible += 1
	var n := 0
	for l in pool: if float(l.get_meta("want", 0.0)) > 0.0: n += 1
	return n

func _fade_pools(dt: float, nt: float) -> void:
	for pool: Array[Light3D] in [lamp_pool, cobra_pool, porch_pool]:
		for l in pool:
			if not l.visible: continue
			var lv := move_toward(float(l.get_meta("level", 0.0)), float(l.get_meta("want", 0.0)), dt * LAMP_FADE)
			l.set_meta("level", lv)
			l.light_energy = float(l.get_meta("energy", 1.0)) * nt * lv
			if lv <= 0.0 and float(l.get_meta("want", 0.0)) <= 0.0:
				l.visible = false
				l.remove_meta("spot")

# Omni (x) and spot (y) lamps carried by riders near the camera (bike lights, helmet lamps): Mobile renderer budget.
func _rider_lights(cam: Vector3) -> Vector2i:
	var o := 0
	var s := 0
	for l in get_tree().get_nodes_in_group("srs_rider_lamp") + get_tree().get_nodes_in_group("srs_gear_lamp"):
		if l is Light3D and l.is_visible_in_tree() and l.global_position.distance_to(cam) < 80.0:
			if l is OmniLight3D: o += 1
			else: s += 1
	return Vector2i(mini(o, 2), mini(s, 2))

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
	Canopy.apply_season(s)
	for n in get_tree().get_nodes_in_group("fall_only"):  # leaf litter
		n.visible = s == "fall"
	if _water:
		_water.set_shader_parameter("deep", SEASON_WATER[s])
	if _falls_mats.has("water"):
		_falls_mats.water.set_shader_parameter("river_deep", SEASON_WATER[s])
	if _surfs.has("shoulder"):
		_surfs.shoulder.set_shader_parameter("tint", SEASON_MULCH[s])  # fall: leaf colour on the trail shoulders
	if terrain and ((terrain.t3d and terrain.t3d.assets) or terrain._web):
		_season_grass = SEASON_GRASS[s]
		_terrain_snow(maxf(_snow_last, 0.0))  # grass texture tint (+ weather snow dusting)

func _season_mmi(mmi: MultiMeshInstance3D, s: String):
	var p: String = mmi.get_meta("path", "")
	if p == "" or MEADOW.has(p) or mmi.has_meta("card") or p.contains("/foliage/ps2/") or Canopy.src(p) != p:
		return  # trees round: the ps2 trees are one mesh for every season (apply_season tints it)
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
	var id: String = key.trim_prefix("impostor:").get_file().get_basename().trim_suffix("_lod1").trim_suffix("_low")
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
	if MEADOW.has(key) or key.ends_with("/reedy_garden.res"):
		if key.ends_with("/river_stone.res"):
			# Wet stone and snow are handled by the shader. Never shrink boulders.
			return
		m.set_shader_parameter("dormant", s == "winter")
	m.set_shader_parameter("season_tint", v[0])
	m.set_shader_parameter("tint_mix", v[1])
	m.set_shader_parameter("desat", v[2])
	m.set_shader_parameter("thin", v[3])
	if key.begins_with("impostor:"):
		var iid: String = key.trim_prefix("impostor:")
		var js := "res://assets/v2/foliage/%s_%s_impostor.json" % [iid, s]
		var seas := FileAccess.file_exists(js) and _has(js.get_basename() + ".png")
		if _imp_json(iid).contains("/ps2/") or _imp_json(iid).begins_with(Canopy.DIR):
			seas = false  # the ps2 sprite is one set for every season (tinted below), like the ps2 meshes
		if not seas:
			js = _imp_json(iid, s)
		_bind_impostor(m, js)
		_mob_mat(m, MOB_SMALL)
		m.set_meta("seasonal", seas)
		if seas:  # tints may have been set before the seasonal flag was known
			m.set_shader_parameter("tint_mix", 0.0)
			m.set_shader_parameter("desat", 0.0)
		Canopy.season_imp(m, key, s)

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
		if not _reserved_apron(p): place.get_or_add(int(c.index), []).append(xf)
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

# ---- textures agent (build 3): photo surface atlas for road.gdshader / building.gdshader ------------------------------
# 4x4 cells of 128 px cut from Bennett's photographs (tools/textures/build_textures.py, manifest.json); credits: "Surface
# textures: photographs by Bennett Meares; ground colours sampled from Imagery: SC RFA".
const SURFACE_ATLAS := preload("res://assets/v3/textures/surface_atlas.png")

var _bmat: ShaderMaterial
func _bld_mat() -> ShaderMaterial:  # every plain building, near and far: doors, windows and roofs are painted on (building.gdshader)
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
func _ribbons(kind: String, lines: Array, width, up: float, c: Color, skip_falls := false, shift = 0.0, code = 1.0, bridge_ramp = 25.0):
	var pi := _passes.size()
	var pl := []
	var ws := PackedFloat32Array()
	var cs := PackedFloat32Array()
	var ramps := PackedFloat32Array()
	for li in lines.size():
		var pts := _clean(lines[li])
		if _laurens_overpass and kind in ["trail", "shoulder"]: OVERPASSES.split(pts)
		if _woodruff_overpass and kind in ["trail", "shoulder"]: WOODRUFF.split(pts)
		var spur := kind in ["trail", "shoulder"] and pts.size() > 1 and ((_haywood_overpass and OVERPASSES.access(pts)) or (_verdae_overpass and VERDAE.access(pts)))
		var s: float = shift[li] if shift is Array else float(shift)
		if spur and kind == "shoulder": s = signf(s) * 1.35
		if s != 0.0 and pts.size() >= 2:
			pts = _offset(pts, s)
		pl.append(pts)
		if spur and kind == "trail":
			ws.append(2.)
			cs.append(0.)  # narrow, unstriped paths to the Haywood sidewalks
		else:
			ws.append(width[li] if width is Array else float(width))
			cs.append(code[li] if code is Array else float(code))
		ramps.append(float(bridge_ramp[li]) if bridge_ramp is Array else float(bridge_ramp))
	var paving_cuts := {}
	_passes.append([kind, pl, ws, up, c, cs, [], ramps, paving_cuts])
	var paving_grid := {}
	var paving := kind in ["sidewalk", "roads_pedestrian", "roads_trunk", "crosswalk"]
	var carriageway := kind == "main_st" or kind == "crosswalk" or kind == "crosswalk_brick" or kind.begins_with("roads_")
	var per := {}  # tile -> [line, segment, line, segment, ...] of the segments whose midpoint is in it
	for li in pl.size():
		var line: PackedVector2Array = pl[li]
		# The stair path and lawn loop have their own paving all the way
		# across. Leave the GPS lines intact without asphalt edge stripes.
		if kind in ["trail", "shoulder"] and li in [50, 51, 54, 55] \
				and not line.is_empty() and SURVIVORS.LAWN_ENTRIES.has_point(line[0]): continue
		for i in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			if kind in ["river", "riverbank"] and _falls_upstream_bank((a + b) / 2.0):
				continue  # the authored Falls approach replaces these draped ribbons
			if skip_falls and _in_falls((a + b) / 2) and (kind in ["river", "riverbank"] or (is_nan(deck_top((a + b) / 2)) and not _street_over_falls((a + b) / 2))):
				continue  # (streets on the city's S Main St bridge deck are drawn)
			if kind in ["river", "riverbank"] and _at_crossing(a, b, 0.0 if kind == "river" else 9.0):
				river_gaps += 1
				if a.distance_to(b) < RIVER_CUT_PIECE * 2.0:
					continue  # a street crosses here on its level fill: the water passes under it, not over the road
				# b93: only the pieces under the street are left out (_river_cut_pieces); the whole 28-230 m segment was
				# dropped, leaving ~480 m of channel dry beside 18 crossings (RiverPlace, the S Main arch, Unity Park).
			if carriageway:
				var hw: float = ws[li] * 0.5
				var ja := _join(line,i,hw)
				var jb := _join(line,i+1,hw)
				var road_poly := PackedVector2Array([ja[2],jb[0],jb[1],ja[3]])
				_walk_register_road_poly(road_poly)
				_peace_road_register(road_poly,kind,Vector3i(pi,li,i),cs[li])
				var n := 12 if hw > 2.0 else 8
				# The coarse twelve-sided walk cut left a raised curb up
				# to 39 cm inside the new, wider end caps. Match _fan.
				var wide: bool = hw >= 6.0 and _arterial_paint.get(kind, {}).get(_paint_key(a, b), 0) >= 14
				if ja[4] and (i > 0 or kind not in NOCAP):
					_walk_register_road_poly(_fan_outline(a,hw,_fan_arc(line,i)) if wide else _walk_round_poly(a,hw,n))
					_peace_road_register(_walk_round_poly(a,hw,n),kind,Vector3i(pi,li,i),cs[li],true,a,i==0)
				if i + 2 == line.size() and kind not in NOCAP:
					_walk_register_road_poly(_fan_outline(b,hw,_fan_arc(line,i+1)) if wide else _walk_round_poly(b,hw,n))
					_peace_road_register(_walk_round_poly(b,hw,n),kind,Vector3i(pi,li,i),cs[li],true,b,true)
			if (kind == "sidewalk" or kind == "main_walk") and _in_peace_plaza((a + b) / 2.0):
				continue  # the Peace Center's own paving replaces this strip
			if kind == "main_walk":
				var hw: float = ws[li] * 0.5
				var ja := _join(line, i, hw)
				var jb := _join(line, i + 1, hw)
				_register_main_walk_clip(PackedVector2Array([ja[2], jb[0], jb[1], ja[3]]))
				# Clip only the exposed arc that _fan actually draws.
				if ja[4]: _register_main_walk_clip(_fan_outline(a,hw,_fan_arc(line,i)))
				if i + 2 == line.size(): _register_main_walk_clip(_fan_outline(b,hw,_fan_arc(line,i+1)))
			if paving and cs[li] >= 0.0 and _near_main_paving(a, b):
				var hw := ws[li] * 0.5
				var ja := _join(line, i, hw)
				var jb := _join(line, i + 1, hw)
				_paving_register(paving_grid, paving_cuts, Vector3i(li,i,0), PackedVector2Array([ja[2],jb[0],jb[1],ja[3]]))
				if ja[4] and kind not in NOCAP:
					_paving_register(paving_grid, paving_cuts, Vector3i(li,i,1), _fan_outline(a, hw, _fan_arc(line,i)))
				if i + 2 == line.size() and kind not in NOCAP:
					_paving_register(paving_grid, paving_cuts, Vector3i(li,i,2), _fan_outline(b, hw, _fan_arc(line,i+1)))
			var k := _tkey((a + b) / 2)
			if not per.has(k):
				per[k] = []
			per[k].append(li)
			per[k].append(i)
	for k in per:  # packed (memory: a Variant per int before), bound once complete
		_defer(k, _ribbon_emit.bind(pi, PackedInt32Array(per[k])))

# The City and county surveys overlap along Main and at Anderson/Vardry.
# Keep their combined width, but give each point just one set of joints or
# paint. Register only emitted pieces, before tiles can stream in either order.
const ANDERSON_VARDRY := Vector2(-955.2,394.1)
var _paving_cells := {}

func _index_main_paving(a: Vector2, b: Vector2, margin := 48.0) -> void:
	var bounds := Rect2(a,Vector2.ZERO).expand(b).grow(margin)
	var lo := _cell(bounds.position)
	var hi := _cell(bounds.end)
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			_paving_cells[Vector2i(x,z)] = true

func _near_main_paving(a: Vector2, b: Vector2) -> bool:
	return _paving_cells.has(_cell(a)) or _paving_cells.has(_cell(b)) or _paving_cells.has(_cell((a+b)*.5))

# id = (line, segment, part), where 0 is a strip, 1 and 2 its start and end fans.
func _paving_register(grid: Dictionary, cuts: Dictionary, id: Vector3i, poly: PackedVector2Array) -> void:
	var bounds := _surface_bounds(poly)
	var lo := _cell(bounds.position)
	var hi := _cell(bounds.end)
	var seen := {}
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			var cell: Array = grid.get_or_add(Vector2i(x,z),[])
			for other: Array in cell:
				var prior: Vector3i = other[0]
				if seen.has(prior) or not bounds.intersects(other[1]): continue
				seen[prior] = true
				if Geometry2D.intersect_polygons(poly,other[2]).is_empty(): continue
				# A strip owns its full width before any round end. Otherwise
				# the first survey piece wins, including at a bend or a T.
				if prior.z != 0 and id.z == 0:
					cuts.get_or_add(prior,[]).append(poly)
				else:
					cuts.get_or_add(id,[]).append(other[2])
			cell.append([id,bounds,poly])

static func _fan_outline(p: Vector2, hw: float, arc: Vector2) -> PackedVector2Array:
	var n := maxi(1, ceili(absf(arc.y) / deg_to_rad(10.0)))
	var points := PackedVector2Array([p])
	for i in n+1:
		points.append(p + Vector2.from_angle(arc.x + arc.y * i / n) * hw)
	return points

func _walk_round_poly(p: Vector2, radius: float, count: int) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for k in count:
		poly.append(p + Vector2.from_angle(TAU * k / count) * radius)
	return poly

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
						# (a bridge deck passes over the water: no gap; b93: nor under the S Main arch's openings)
						if x != null and _bridge_probe(x, 1.0).is_empty() and not (terrain != null and terrain.s_main_in_arch(x, 0.0, terrain.S_MAIN_ARCH_HW)):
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

# December 2026: the surveys draw a bend as a corner and wobble by a hand on a straight, so every walk had a broken, wavy edge.
# Points that lie within WALK_WOBBLE of the straight line go, and each bend that is left becomes a short curve. Points where
# another walk ends, a line's own ends and the authored Falls joint stay.
const WALK_WOBBLE := 0.14
const WALK_CURVE := 2.6   # m along each arm
func _round_walks(lines: Array) -> Array:
	var keep := {}
	var key := func(p: Vector2) -> Vector2i: return Vector2i((p * 5.0).round())
	for l in lines:
		for e in [_v2(l[0]), _v2(l[-1])]:
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]: keep[key.call(e) + Vector2i(dx, dz)] = true
	var out := []
	for l in lines:
		var pts := _clean(l)
		if pts.size() < 3 or Array(pts).any(func(p): return p.distance_to(FALLS_SIDEWALK_IN) < 30.0 or p.distance_to(FALLS_SIDEWALK_OUT) < 30.0):
			out.append(l)
			continue
		var fixed := PackedByteArray()
		for p in pts: fixed.append(1 if keep.has(key.call(p)) else 0)
		out.append(Array(_rounded(pts, false, fixed)).map(func(p): return [p.x, p.y]))
	return out

func _rounded(pts: PackedVector2Array, closed: bool, fixed := PackedByteArray()) -> PackedVector2Array:
	var line := PackedVector2Array()
	var held := PackedByteArray()
	var m := pts.size()
	for i in m:
		var stay := (not closed and (i == 0 or i == m - 1)) or (not fixed.is_empty() and fixed[i] == 1)
		if not stay and not line.is_empty():
			var nxt := pts[(i + 1) % m]
			if pts[i].distance_to(Geometry2D.get_closest_point_to_segment(pts[i], line[-1], nxt)) < (0.10 if closed else WALK_WOBBLE): continue
		line.append(pts[i])
		held.append(1 if not closed and stay else 0)
	var n := line.size()
	if n < 3: return line
	var out := PackedVector2Array()
	var min_turn := 0.35 if closed else 0.25
	for i in n:
		var p := line[i]
		if held[i] == 1:
			out.append(p)
			continue
		var a := line[(i - 1 + n) % n]
		var b := line[(i + 1) % n]
		var turn := absf((p - a).angle_to(b - p))
		var r := minf(WALK_CURVE if not closed else 1.2, .48 * minf(p.distance_to(a), p.distance_to(b)))
		if turn < min_turn or turn > 2.6 or r < .12:
			out.append(p)
			continue
		var s := p + (a - p).normalized() * r
		var e := p + (b - p).normalized() * r
		var steps := 1 if closed else clampi(ceili(turn / .55), 2, 3)
		for j in steps + 1:
			var t := float(j) / steps
			out.append(s.lerp(p, t).lerp(p.lerp(e, t), t))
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
func _weld_walk_vertex(st: SurfaceTool, vertex: Vector3) -> Vector3:
	var cells: Dictionary = _walk_weld.get_or_add(st.get_instance_id(),{})
	var known = cells.get(vertex)  # most corners come back exactly, from the next triangle
	if known != null: return known
	var cell := Vector2i(floori(vertex.x*1000.0),floori(vertex.z*1000.0))
	for dx in range(-1,2):
		for dz in range(-1,2):
			var near = cells.get(cell+Vector2i(dx,dz))
			if near == null: continue
			for prior: Vector3 in near:
				if vertex.distance_squared_to(prior) <= 0.000001:
					cells[vertex] = prior
					return prior
	cells.get_or_add(cell,[]).append(vertex)
	cells[vertex] = vertex
	return vertex

# b36: a raised sidewalk cut off the trail ends in a 16 cm kerb the bike hits; the cut end eases down to WALK_END_LIFT
# over WALK_RAMP m instead (_rv reads _walk_ends; a long last segment gets a vertex at the ramp's top).
const WALK_RAMP := 3.0   # ramp top: this far from the cut end (the last WALK_FLAT m stay at WALK_END_LIFT: the walk collider stops short of the ribbon's end)
const WALK_FLAT := 1.0
const WALK_END_LIFT := 0.01
var _walk_ends := {}  # Vector2i (1 m cell) -> [Vector2] the eased ends
# The same ends by WALK_END_CELL m cell, each listed in every cell within WALK_RAMP of it: one look-up per vertex. (49
# one-metre cells per vertex were a third of all the time spent building downtown while riding.)
const WALK_END_CELL := 4.0
var _walk_end_grid := {}  # Vector2i -> PackedVector2Array
func _walk_end_add(p: Vector2):
	_walk_ends.get_or_add(Vector2i(floori(p.x), floori(p.y)), []).append(p)
	_walk_end_file(p)

func _walk_end_file(p: Vector2):
	for x in range(floori((p.x - WALK_RAMP) / WALK_END_CELL), floori((p.x + WALK_RAMP) / WALK_END_CELL) + 1):
		for z in range(floori((p.y - WALK_RAMP) / WALK_END_CELL), floori((p.y + WALK_RAMP) / WALK_END_CELL) + 1):
			var list: PackedVector2Array = _walk_end_grid.get(Vector2i(x, z), PackedVector2Array())
			list.append(p)
			_walk_end_grid[Vector2i(x, z)] = list
func _walk_ramp_ends(run: Array, cut_start: bool, cut_end: bool) -> Array:
	var pts := run.duplicate()
	if cut_end:
		var a := _v2(pts[pts.size() - 1])
		var b := _v2(pts[pts.size() - 2])
		if a.distance_to(b) > WALK_RAMP + 0.5:
			var m := a + (b - a).normalized() * WALK_RAMP
			pts.insert(pts.size() - 1, [m.x, m.y])
		_walk_end_add(a)
	if cut_start:
		var a0 := _v2(pts[0])
		var b0 := _v2(pts[1])
		if a0.distance_to(b0) > WALK_RAMP + 0.5:
			var m0 := a0 + (b0 - a0).normalized() * WALK_RAMP
			pts.insert(1, [m0.x, m0.y])
		_walk_end_add(a0)
	return pts

func _walk_end_lift(q: Vector2, up: float) -> float:
	if _walk_ends.is_empty(): return up
	if _walk_end_grid.is_empty():  # a check that sets _walk_ends itself
		for list in _walk_ends.values():
			for e: Vector2 in list: _walk_end_file(e)
	var ends = _walk_end_grid.get(Vector2i(floori(q.x / WALK_END_CELL), floori(q.y / WALK_END_CELL)))
	if ends == null: return up
	var d := WALK_RAMP
	for e: Vector2 in ends:
		d = minf(d, q.distance_to(e))
	return up if d >= WALK_RAMP else lerpf(WALK_END_LIFT, up, clampf((d - WALK_FLAT) / (WALK_RAMP - WALK_FLAT), 0.0, 1.0))

# b40 HERO: the 14 m river ribbon draped over the whole DEM cross-section, so on the narrow carved reaches (S Hudson St,
# the SRT on the bank top) the "water" climbed the banks to near trail level. Now flat across: the level at the
# centreline's bed plus a third of the channel's depth to its lower bank (0.1-1 m); the banks rise out of it and the
# terrain hides the rest. Continuous along the river (it follows the bed there). false = the b39 drape.
const RIVER_FLAT := true
var _river_seg := []
func _river_level(q: Vector2) -> float:
	var a: Vector2 = _river_seg[0]
	var b: Vector2 = _river_seg[1]
	var c := Geometry2D.get_closest_point_to_segment(q, a, b)
	var level := river_level(c, b - a)
	if _river_seg.size() > 3:  # b93: a segment a street crosses: never up the street's fill (_river_cut_caps)
		var la: float = _river_seg[2]
		var lb: float = _river_seg[3]
		var cap := lb if is_inf(la) else (la if is_inf(lb) else lerpf(la, lb, clampf(a.distance_to(c) / maxf(a.distance_to(b), 0.001), 0.0, 1.0)))
		if not is_inf(cap):
			level = minf(level, cap + RIVER_CUT_SLACK)
	return level

# b93: a river / bank segment a street crosses is drawn piece by piece; only the pieces at the crossing itself are left
# out. Water near the crossing keeps the level of the segment's ends away from the street (the channel), so it never
# climbs the road's fill: the fill's ground covers the water's edge there, as at any bank.
const RIVER_CUT_PIECE := 2.0
const RIVER_CUT_SLACK := 0.15
func _river_cut_pieces(a: Vector2, b: Vector2, pieces: Array, extra: float) -> Array:
	# The inlet's steep grass banks show through the broad gravel overlay
	# on both terrain grids. Leave the actual slope exposed on this reach.
	if extra > 0.:  # riverbank only
		var bend := UNITY_TRAIL_BRIDGES.WILLARD_BEND
		if a.distance_squared_to(bend) < 10.*10.: return []  # short arm toward Willard
		if b.distance_squared_to(bend) < 10.*10.:
			var length := a.distance_to(b)
			var reach := UNITY_TRAIL_BRIDGES.INLET_LENGTH + 4.
			pieces = pieces.filter(func(piece): return (1.-piece[1])*length >= reach)
	if not _at_crossing(a, b, extra):
		return pieces
	var out := []
	var L := a.distance_to(b)
	for pc in pieces:
		var m := maxi(1, ceili(L * (pc[1] - pc[0]) / RIVER_CUT_PIECE))
		for q in m:
			var s0 := lerpf(pc[0], pc[1], float(q) / m)
			var s1 := lerpf(pc[0], pc[1], float(q + 1) / m)
			if _at_crossing(a.lerp(b, s0), a.lerp(b, s1), extra):
				continue
			if not out.is_empty() and absf(out[-1][1] - s0) < 1e-6 and L * (s1 - out[-1][0]) <= DRAPE * 2.0:
				out[-1][1] = s1
			else:
				out.append([s0, s1])
	return out

func _river_cut_caps(a: Vector2, b: Vector2) -> Array:
	if not _at_crossing(a, b):
		return []
	var d := b - a
	return [INF if _at_crossing(a, a, RIVER_CUT_PIECE) else river_level(a, d), INF if _at_crossing(b, b, RIVER_CUT_PIECE) else river_level(b, d)]

# Audit hooks (tools/check_b93_world_polish.gd): is the river piece around q left out; the drawn water's top at q.
func river_piece_cut(a: Vector2, b: Vector2, q: Vector2, piece: float) -> bool:
	if _falls_upstream_bank((a + b) / 2.0) or a.distance_to(b) < RIVER_CUT_PIECE * 2.0:
		return _at_crossing(a, b, 0.0)
	var dir := (b - a).normalized() * piece * 0.5
	return _at_crossing(q - dir, q + dir, 0.0)

func river_water_y(a: Vector2, b: Vector2, q: Vector2) -> float:
	var keep := _river_seg
	_river_seg = [a, b] + _river_cut_caps(a, b)
	var y := _river_level(q) + Y.river
	_river_seg = keep
	return y

# The river ribbon's water level at centreline point c (flow direction dir); wildlife floats its ducks on it.
func river_level(c: Vector2, dir: Vector2) -> float:
	if not RIVER_FLAT:
		return terrain.height(c.x, c.y)
	if _unity_water(c):
		# Banks here are asymmetric. Sampling dry land on the high side
		# made metre-high steps in the middle of the channel. The actual
		# bed sets the surface, with a gentle fall toward Westfield.
		# Match the water one full raster cell beyond the inlet cut.
		var level := lerpf(1.66,1.785,smoothstep(-1497.,-1441.,c.x))
		level -= .084*smoothstep(-1383.,-550.,c.x)
		return maxf(terrain.height(c.x,c.y)+RIVER_OVER_GRASS,level)
	var n := dir.normalized().orthogonal()
	var hc := minf(terrain.height(c.x, c.y), minf(terrain.height(c.x + n.x * 3.5, c.y + n.y * 3.5), terrain.height(c.x - n.x * 3.5, c.y - n.y * 3.5)))
	var he := minf(terrain.height(c.x + n.x * 7.0, c.y + n.y * 7.0), terrain.height(c.x - n.x * 7.0, c.y - n.y * 7.0))
	if he - hc < RIVER_UNCARVED:
		# b93: no banks rise out of the water here (the DEM has no channel: under the S Main arch, RiverPlace, Unity Park's
		# crossings). The level a third of the way up nonexistent banks sat 0-10 cm over the grass, coplanar with it, and
		# the river vanished; it lies a hand over the highest ground across its centre instead, as the Duck Derby's does.
		var hm := maxf(terrain.height(c.x, c.y), maxf(terrain.height(c.x + n.x * 3.5, c.y + n.y * 3.5), terrain.height(c.x - n.x * 3.5, c.y - n.y * 3.5)))
		return maxf(hc + clampf((he - hc) * 0.33, 0.0, 0.9), hm + RIVER_OVER_GRASS)
	return hc + clampf((he - hc) * 0.33, 0.0, 0.9)
const RIVER_UNCARVED := 0.35
const RIVER_OVER_GRASS := 0.06


func _rv(st: SurfaceTool, q: Vector2, u: float, v: float, code: float, wd: float, up: float, under: bool) -> Vector3:
	st.set_uv(Vector2(u, v))
	st.set_uv2(Vector2(code, wd))
	var vertex_up := _falls_sidewalk_lift(q) if not under and absf(up-Y.sidewalk) < 0.0001 else up
	var raw_h := _surface_sample(q,under)
	if under and SURVIVORS.near_entry(q):
		if absf(up-Y.trail) < .006 or is_equal_approx(up, Y.trail + .02):
			vertex_up = SURVIVORS.entry_lift(q, Y.trail) + (up-Y.trail)
		elif absf(up-Y.shoulder) < .006:
			vertex_up = minf(up, SURVIVORS.entry_lift(q, Y.trail) - .015)
	var vertex := Vector3(q.x,raw_h+vertex_up,q.y)
	if under and absf(up - Y.trail) < .01 and FALLS_APPROACH.has_point(q) and _falls_join_distance(q) < FALLS_RUNOUT:
		vertex.y = _falls_trail_join_y(q, vertex.y)
	elif under and not _seams.is_empty():
		var seam := _seam_y(q)
		# A path that stands on its own wall there is no path to run flush into.
		if not is_nan(seam) and absf(seam-vertex.y) < SEAM_LIP: vertex.y = seam
	if st.get_meta("water_ribbon",false):
		# A river follows its bed, never a pedestrian deck or stair registered
		# above it. _surface_sample() selects those walkable surfaces for characters.
		vertex.y = terrain.height(q.x,q.y)+vertex_up
		if st.get_meta("river_flat", false):
			vertex.y = _river_level(q) + vertex_up
		elif UNITY_TRAIL_BRIDGES.near_street(q):
			vertex.y -= UNITY_TRAIL_BRIDGES.bank_drop(q)
		elif ROAD_SPANS.river_street(q) < 10.:
			vertex.y -= .35 * (1. - smoothstep(6., 10., ROAD_SPANS.river_street(q)))
		elif REEDY_ROAD_BRIDGES.river_street(q) < 10.:
			vertex.y -= .35 * (1. - smoothstep(6., 10., REEDY_ROAD_BRIDGES.river_street(q)))
		elif UNITY_GARDEN.has_point(q):
			# The bank's raised turf can cover the walking surface at Spinks.
			# Sink only the decorative gravel within the bridge approaches.
			for g in _span_geo:
				var delta: Vector2 = q - g[0]
				var along := absf(delta.dot(g[1]))
				var across := absf(delta.cross(g[1]))
				if along < g[2]+10.0 and across < 8.0:
					vertex.y -= .36 * (1.0-smoothstep(4.6,8.0,across))
	if not under and _bridge_ribbon_active:
		if _bridge_ribbon_rec >= 0:  # the baked deck profile: level with the approaches at both ends (path_grade.py)
			vertex.y = _bridge_deck_y(_osm_bridge_lines[_bridge_ribbon_rec], u, q) + vertex_up
		else:
			# OSM marks only the deck way; taper its first/last 25 m to the
			# terrain at shared endpoints so adjacent at-grade road joins.
			var ramp := minf(u, _bridge_ribbon_length - u)
			vertex.y += 4.5 * clampf(ramp / _bridge_ribbon_ramp, 0.0, 1.0)
	if not under and up >= Y.sidewalk-0.005 and up <= Y.main_walk+0.01:
		vertex = _weld_walk_vertex(st,vertex)
	if under and absf(up-Y.trail) < 0.0001:
		vertex.y = _bridge8_trail_vertex_y(q,vertex.y)
		# The support mesh owns the visible surface on this landing. Keep
		# the continuous underlying asphalt slightly below it.
		if not is_inf(_bridge8_approach_surface_y(q)): vertex.y-=.027
		elif not is_nan(_trail_deck_y(q)):
			vertex.y -= .015  # hide the last asphalt strip beneath the fitted paving
	if under and absf(up-Y.trail) < 0.006:  # the trail ribbon (up = Y.trail) and its round caps (4 mm under it)
		var off := up - Y.trail
		var dl := _deck_end_lift(q) if not _span_geo.is_empty() else -1.0
		if dl >= 0.0:  # within DECK_BLEND of a landmark deck's end: meets its top flush, easing to the usual lift
			var ease_wear := not _overpass_at(q).is_empty() or (_verdae_overpass and VERDAE.end_lift(q, Y.trail) >= 0.0)
			vertex.y = raw_h + (dl if ease_wear else maxf(dl, DECK_WEAR)) + off
		elif not _trail_x.is_empty():
			var xl := _trail_x_lift(q)
			if xl >= 0.0:  # over / into a street crossing: eased to the road
				vertex.y = raw_h + xl + off
	elif not under and _drape_v >= 0.0 and absf(up-(Y.trail+0.02)) < 0.0001:  # a trail junction patch: 2 cm over the ribbon
		# b36: patch and ribbon both on the terrain triangles there (_drape, _tj_near), so the 2 cm is real
		var base := Y.trail
		var dl2 := _deck_end_lift(q) if not _span_geo.is_empty() else -1.0
		if dl2 >= 0.0:  # (Auro's east end: the same easing)
			base = maxf(dl2, DECK_WEAR)
		elif not _trail_x.is_empty():
			var xl2 := _trail_x_lift(q)
			if xl2 >= 0.0:
				base = xl2
		vertex.y = raw_h + base + 0.02
	elif under and absf(up-Y.shoulder) < 0.006:
		var landing := _deck_end_lift(q) if not _span_geo.is_empty() else -1.0
		if landing >= 0.0:
			vertex.y = raw_h + minf(up, maxf(landing, DECK_WEAR) - .026)
		elif not _trail_x.is_empty():
			var xs := _trail_x_lift(q)  # b36: beside a crossing's ramp the crushed stone stays under the trail's edge
			if xs >= 0.0:
				vertex.y = raw_h + minf(up, xs - 0.045)
	# A ribbon corner at a curved tunnel mouth can lie slightly inside
	# the bore. The imported slab is already at its finished height.
	if under and _berm_rect.has_point(q) and in_tunnel(q):
		vertex.y = surface_y(q,true)+minf(0.,up-Y.trail)-.004
	st.add_vertex(vertex)
	return vertex

func _bridge8_trail_vertex_y(q: Vector2, ordinary_y: float) -> float:
	if trail_bridges.size() <= 8:
		return ordinary_y
	var b: Array = trail_bridges[8]
	if q.distance_squared_to(b[4]) > 40.0*40.0:
		return ordinary_y
	var ax := Vector2(b[0].basis.x.x,b[0].basis.x.z)
	var az := Vector2(b[0].basis.z.x,b[0].basis.z.z)
	var delta := q-Vector2(b[0].origin.x,b[0].origin.z)
	var local_x := delta.dot(ax)/ax.length_squared()
	var local_z := delta.dot(az)/az.length_squared()
	if absf(local_z) > 2.005:
		return ordinary_y
	var distance := absf(local_x)-float(b[1])*0.5
	if distance >= 0.0 and distance <= 13.0:
		return _bridge8_approach_top(b,signf(local_x),distance,local_z).y
	if distance > 13.0 and distance <= 21.0:
		var lift := lerpf(.106,Y.trail,(distance-13.0)/8.0)
		return surface_y(q,true)+lift
	return ordinary_y

# A triangle turned to face up (+Y: cross of its xz edges > 0 in Godot's winding).
# Polygon clipping can leave near-collinear, sub-millimetre strips at kerb/grid
# joins. They have no useful visible area and are too narrow for a stable
# matching ray contact, so omit them from both the street mesh and its derived
# sidewalk collider.
func _tri(st: SurfaceTool, a: Array, b: Array, c: Array, up: float, under: bool) -> bool:
	return _tri_xz(st, a[0], b[0], c[0], Vector2(a[1], a[2]), Vector2(b[1], b[2]), Vector2(c[1], c[2]), Vector2(a[3], a[4]), up, under)

# The same with the corners unpacked: a, b, c on the map, their paint coordinates (metres along, across) and the
# ribbon's look (marking code, width).
func _tri_xz(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, ua: Vector2, ub: Vector2, uc: Vector2, look: Vector2, up: float, under: bool) -> bool:
	var cr := (b - a).cross(c - a)
	if absf(cr) < 0.0002:
		return false
	var longest := maxf((b-a).length(),maxf((c-b).length(),(a-c).length()))
	if longest > 0.0 and absf(cr)/longest < 0.001:
		return false  # 1 mm-wide clipped residue cannot carry a stable top/collider contact
	if cr <= 0.0:
		var swap := b
		b = c
		c = swap
		swap = ub
		ub = uc
		uc = swap
	if under or _bridge_ribbon_active or _drape_v >= 0.0 or st.get_meta("water_ribbon",false):
		_rv(st, a, ua.x, ua.y, look.x, look.y, up, under)
		_rv(st, b, ub.x, ub.y, look.x, look.y, up, under)
		_rv(st, c, uc.x, uc.y, look.x, look.y, up, under)
		return true
	# streets, parking and walks: _rv without its trail, bridge and river cases
	var walk := up >= Y.sidewalk-0.005 and up <= Y.main_walk+0.01
	var eased := absf(up-Y.sidewalk) < 0.0001
	st.set_uv2(look)
	for k in 3:
		var q := a if k == 0 else b if k == 1 else c
		st.set_uv(ua if k == 0 else ub if k == 1 else uc)
		var vertex := Vector3(q.x,_surface_sample(q)+(_falls_sidewalk_lift(q) if eased else up),q.y)
		st.add_vertex(_weld_walk_vertex(st,vertex) if walk else vertex)
	return true

# Terrain3D collides with two planar triangles per 4 m height cell. A draped
# ribbon triangle crossing a cell edge or its diagonal can disagree with that
# collider even when all three vertices match exactly. Clip only those crossing
# triangles to the grid planes; UVs follow the original ribbon edges.
func _ribbon_mix(a: Array, b: Array, t: float) -> Array:
	return [a[0].lerp(b[0], t), lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), a[3], a[4]]

func _ribbon_clip(poly: Array, axis: int, line: float, positive: bool) -> Array:
	var out := []
	if poly.is_empty():
		return out
	var prev: Array = poly[-1]
	var pd: float = (prev[0].x if axis == 0 else prev[0].y if axis == 1 else prev[0].x-prev[0].y) - line
	for now in poly:
		var nd: float = (now[0].x if axis == 0 else now[0].y if axis == 1 else now[0].x-now[0].y) - line
		var pi: bool = pd >= -0.00001 if positive else pd <= 0.00001
		var ni: bool = nd >= -0.00001 if positive else nd <= 0.00001
		if pi != ni and absf(pd-nd) > 0.0000001:
			out.append(_ribbon_mix(prev, now, clampf(pd/(pd-nd), 0.0, 1.0)))
		if ni:
			out.append(now)
		prev = now
		pd = nd
	return out

func _tri_terrain_grid(st: SurfaceTool, a: Array, b: Array, c: Array, up: float, under: bool, exact := false, planarity := false) -> void:  # exact: always on the terrain triangles (b36 overlays)
	# The authored courtyard owns its concrete and timber surfaces. Old mapped
	# walks must not be re-draped on top of the terrace or its wooden stage.
	if not under:
		var bounds:=Rect2(a[0],Vector2.ZERO).expand(b[0]).expand(c[0])
		if bounds.intersects(Rect2(29,-203,104,98)) and not st.get_meta("camperdown_clipping",false):
			st.set_meta("camperdown_clipping",true)
			_surface_clip_tri(st,a,b,c,up,preload("res://world/camperdown_plaza.gd").paving_polygons(),planarity)
			st.remove_meta("camperdown_clipping")
			return
	var p0: Vector2 = a[0]
	# Junction paint is only 15 mm above the street. Both must follow the same
	# terrain triangles; a separately approximated road poked through at Park Ave.
	if not under and (up >= Y.sidewalk - 0.005 and up <= Y.main_walk + 0.01 or is_equal_approx(up, Y.main_walk + PLAZA_LIFT)):
		exact = true  # raised strips, their join fans and the brick aprons share the terrain grid
	if not under and not exact and st.get_meta("road_owner_kind", "") in ["crosswalk", "crosswalk_brick", "lot_curb"]:
		exact = true  # paint and downtown lot curbs must stay above the asphalt on slopes
	if not under and not exact and (_walk_junction_clips.has(_gcell(p0)) or _walk_junction_clips.has(_gcell(b[0])) or _walk_junction_clips.has(_gcell(c[0]))):
		exact = true
	var p1: Vector2 = b[0]
	var p2: Vector2 = c[0]
	var h0 := _surface_sample(p0,under)
	var h1 := _surface_sample(p1,under)
	var h2 := _surface_sample(p2,under)
	# The long edges of adjacent trail strips must share the same knots.
	# If only one strip fits the 4 m cells, a sliver of grass shows through
	# at the T junction, even with just a few mm of disagreement.
	if under: exact = true
	if planarity or exact or (not under and up <= Y.roads + JUNCTION_LIFT):
		# Four probes can miss an entire 4 m terrain ridge between them. A
		# road only 25 mm above grass needs a bound over every crossed cell,
		# as do layers explicitly required to follow the terrain exactly.
		_parking_terrain_fit(st,a,b,c,up,under,exact,h0,h1,h2,planarity)
		return
	var error := absf(_surface_sample((p0+p1)*.5,under)-(h0+h1)*.5)
	error = maxf(error,absf(_surface_sample((p1+p2)*.5,under)-(h1+h2)*.5))
	error = maxf(error,absf(_surface_sample((p2+p0)*.5,under)-(h2+h0)*.5))
	error = maxf(error,absf(_surface_sample((p0+p1+p2)/3.0,under)-(h0+h1+h2)/3.0))
	# b36: in a trail crossing's core road, paint and trail lie 3 cm apart: there every layer follows the terrain triangles
	# exactly (an 18 mm chord on each would eat the gap and flicker)
	if error < .001 or error <= .018 and not exact and (_trail_x.is_empty() or not _xing_exact((p0+p1+p2)/3.0)) and not (under and _tj_near((p0+p1+p2)/3.0)):
		_tri(st,a,b,c,up,under)
		return
	var low := Vector2(minf(p0.x,minf(p1.x,p2.x)),minf(p0.y,minf(p1.y,p2.y)))
	var high := Vector2(maxf(p0.x,maxf(p1.x,p2.x)),maxf(p0.y,maxf(p1.y,p2.y)))
	var origin: Vector2 = terrain.origin
	var cell: float = terrain.px
	var polys := [[a,b,c]]
	for axis in 2:
		var base: float = origin.x if axis == 0 else origin.y
		var first := floori(((low.x if axis == 0 else low.y)-base)/cell)+1
		var last := ceili(((high.x if axis == 0 else high.y)-base)/cell)-1
		for grid_i in range(first,last+1):
			var line := base+float(grid_i)*cell
			var next := []
			for poly in polys:
				var lo := _ribbon_clip(poly,axis,line,false)
				var hi := _ribbon_clip(poly,axis,line,true)
				if lo.size() >= 3: next.append(lo)
				if hi.size() >= 3: next.append(hi)
			polys = next
	for poly in polys:
		var centre := Vector2.ZERO
		for v in poly:
			centre += v[0]
		centre /= float(poly.size())
		var ci := floori((centre.x-origin.x)/cell)
		var cj := floori((centre.y-origin.y)/cell)
		var diagonal := origin.x-origin.y+float(ci-cj)*cell
		for half in [_ribbon_clip(poly,2,diagonal,false),_ribbon_clip(poly,2,diagonal,true)]:
			for i in range(1,half.size()-1): _tri(st,half[0],half[i],half[i+1],up,under)

# Visit each occupied terrain cell once. Splitting the growing polygon list
# against every global grid line rescanned all earlier cells, making a large
# county triangle a hundreds-of-milliseconds streaming item.
func _parking_terrain_fit(st: SurfaceTool, a: Array, b: Array, c: Array, up: float, under: bool, exact: bool, h0: float, h1: float, h2: float, report_parking := true):
	var p0: Vector2=a[0]
	var p1: Vector2=b[0]
	var p2: Vector2=c[0]
	var ab := p1-p0
	var ac := p2-p0
	var determinant := ab.cross(ac)
	if absf(determinant)<0.0002: return
	var gradient := Vector2((h1-h0)*ac.y-(h2-h0)*ab.y,ab.x*(h2-h0)-ac.x*(h1-h0))/determinant
	var cell: float=terrain.px
	var origin: Vector2=terrain.origin
	var min_x := minf(p0.x,minf(p1.x,p2.x))
	var max_x := maxf(p0.x,maxf(p1.x,p2.x))
	var min_z := minf(p0.y,minf(p1.y,p2.y))
	var max_z := maxf(p0.y,maxf(p1.y,p2.y))
	var first_x := floori((min_x-origin.x)/cell)
	var end_x := ceili((max_x-origin.x)/cell)
	var first_z := floori((min_z-origin.y)/cell)
	var end_z := ceili((max_z-origin.y)/cell)
	if end_x-first_x<=1 and end_z-first_z<=1:
		# Inside one terrain triangle: nothing to cut.
		var diagonal := origin.x-origin.y+float(first_x-first_z)*cell
		var d0 := p0.x-p0.y-diagonal
		var d1 := p1.x-p1.y-diagonal
		var d2 := p2.x-p2.y-diagonal
		if minf(d0,minf(d1,d2))>=-0.00001 or maxf(d0,maxf(d1,d2))<=0.00001:
			_tri(st,a,b,c,up,under)
			return
	var tolerance := 0.0001 if exact else PARKING_PLANAR_ERROR
	if not report_parking:
		# Certify a planar street against every surrounding terrain knot
		# before allocating clipped polygons. This is conservative (it may
		# inspect knots just outside the triangle), and a planar difference
		# attains its extrema at the terrain triangle's vertices.
		var planar := true
		for ci in range(first_x,end_x+1):
			for cj in range(first_z,end_z+1):
				var p := origin+Vector2(ci,cj)*cell
				if absf(_surface_sample(p,under)-h0-gradient.dot(p-p0)) > tolerance:
					planar=false
					break
			if not planar: break
		if planar:
			_tri(st,a,b,c,up,under)
			return
	# Column by column, cell by cell, each cell along its diagonal: one pass splits off the next strip and keeps the rest.
	var fitted := []  # [corners, paint coordinates] of each piece
	var maximum := 0.0
	var saved := -1
	var rest := [PackedVector2Array([p0,p1,p2]),PackedVector2Array([Vector2(a[1],a[2]),Vector2(b[1],b[2]),Vector2(c[1],c[2])])]
	for ci in range(first_x,end_x):
		var column := rest
		if ci+1<end_x:
			var halves := _grid_split(rest[0],rest[1],0,origin.x+float(ci)*cell+cell)
			column=[halves[0],halves[1]]
			rest=[halves[2],halves[3]]
		var corners: PackedVector2Array=column[0]
		if corners.size()<3: continue
		var min_y := corners[0].y
		var max_y := min_y
		for v in corners:
			min_y=minf(min_y,v.y)
			max_y=maxf(max_y,v.y)
		var last_z := ceili((max_y-origin.y)/cell)
		for cj in range(floori((min_y-origin.y)/cell),last_z):
			var square := column
			if cj+1<last_z:
				var halves := _grid_split(column[0],column[1],1,origin.y+float(cj)*cell+cell)
				square=[halves[0],halves[1]]
				column=[halves[2],halves[3]]
			if square[0].size()<3: continue
			var parts := _grid_split(square[0],square[1],2,origin.x-origin.y+float(ci-cj)*cell)
			for k in [0,2]:
				var half: PackedVector2Array=parts[k]
				if half.size()<3: continue
				fitted.append([half,parts[k+1]])
				saved+=half.size()-2
				if maximum>tolerance: continue
				for p in half:
					maximum=maxf(maximum,absf(_surface_sample(p,under)-h0-gradient.dot(p-p0)))
	if maximum<=tolerance:
		_tri(st,a,b,c,up,under)
		if report_parking:
			_parking_fit_worst=maxf(_parking_fit_worst,maximum)
			_parking_fit_saved+=saved
	else:
		var look := Vector2(a[3],a[4])
		for piece in fitted:
			var half: PackedVector2Array=piece[0]
			var paint: PackedVector2Array=piece[1]
			for i in range(1,half.size()-1): _tri_xz(st,half[0],half[i],half[i+1],paint[0],paint[i],paint[i+1],look,up,under)

# A convex polygon and its paint coordinates, split along one line of the terrain grid (axis 0: x, 1: z, 2: its cells'
# diagonal, x - z). A corner within 10 um of the line belongs to both sides. [low, low paint, high, high paint]
static func _grid_split(points: PackedVector2Array, paint: PackedVector2Array, axis: int, line: float) -> Array:
	var low := PackedVector2Array()
	var low_paint := PackedVector2Array()
	var high := PackedVector2Array()
	var high_paint := PackedVector2Array()
	var last := points.size()-1
	if last<0: return [low,low_paint,high,high_paint]
	var from := points[last]
	var from_paint := paint[last]
	var from_d := (from.x if axis==0 else from.y if axis==1 else from.x-from.y)-line
	for i in last+1:
		var to := points[i]
		var to_paint := paint[i]
		var to_d := (to.x if axis==0 else to.y if axis==1 else to.x-to.y)-line
		var into_low := to_d<=0.00001
		var into_high := to_d>=-0.00001
		var cuts_low := (from_d<=0.00001)!=into_low
		var cuts_high := (from_d>=-0.00001)!=into_high
		if (cuts_low or cuts_high) and absf(from_d-to_d)>0.0000001:
			var t := clampf(from_d/(from_d-to_d),0.0,1.0)
			var at := from.lerp(to,t)
			var at_paint := from_paint.lerp(to_paint,t)
			if cuts_low:
				low.append(at)
				low_paint.append(at_paint)
			if cuts_high:
				high.append(at)
				high_paint.append(at_paint)
		if into_low:
			low.append(to)
			low_paint.append(to_paint)
		if into_high:
			high.append(to)
			high_paint.append(to_paint)
		from=to
		from_paint=to_paint
		from_d=to_d
	return [low,low_paint,high,high_paint]

# Authored park slabs own their visible paving. Draping another trail ribbon
# over their stairs produced stretched triangles, stripes and coplanar flicker.
# Cut the actual footprints, preserving the trail outside the authored paths.
func _trail_clip_bench_tri(st: SurfaceTool, a: Array, b: Array, c: Array, up: float, under: bool) -> void:
	if not under or _bench_grid.is_empty():
		if not under and (st.get_meta("junction_clip", false) or st.has_meta("paving_cuts")):
			var bounds := Rect2(a[0],Vector2.ZERO).expand(b[0]).expand(c[0])
			var clips := _junction_clips(bounds) if st.get_meta("junction_clip", false) else []
			if st.has_meta("paving_cuts"): clips.append_array(st.get_meta("paving_cuts"))
			if st.get_meta("peace_cycleway_clip",false):
				clips.append_array(_peace_cycleway_clips(bounds,st.get_meta("peace_cycleway_source"),st.get_meta("peace_cycleway_fan",false),st.get_meta("peace_cycleway_center",Vector2.ZERO),st.get_meta("road_owner_kind","roads_cycleway")))
			_surface_clip_tri(st,a,b,c,up,clips)
		else:
			_tri_terrain_grid(st,a,b,c,up,under)
		return
	var bounds := Rect2(a[0],Vector2.ZERO).expand(b[0]).expand(c[0])
	if not _bench_rect.intersects(bounds):
		_tri_terrain_grid(st,a,b,c,up,under)
		return
	var pieces := [PackedVector2Array([a[0],b[0],c[0]])]
	var seen := {}
	_seams.clear()
	for x in range(floori(bounds.position.x/BENCH_CELL),floori(bounds.end.x/BENCH_CELL)+1):
		for z in range(floori(bounds.position.y/BENCH_CELL),floori(bounds.end.y/BENCH_CELL)+1):
			for idx: int in _bench_grid.get(Vector2i(x,z),PackedInt32Array()):
				if seen.has(idx): continue
				seen[idx]=true
				var bench: Array = _bench_segs[idx]
				if bench.size()<7: continue
				var clip: PackedVector2Array = bench[6]
				var next := []
				for piece in pieces:
					next.append_array(_subtract_walk_quad(piece,clip))
				if next.size()!=pieces.size() or next[0]!=pieces[0]: _seams.append(bench)
				pieces=next
				if pieces.is_empty():
					_seams.clear()
					return
	if bounds.intersects(SURVIVORS.LEAP_CORRIDOR):
		for span in SURVIVORS.LEAP_SPAN: # carried by the timber overlook
			var next := []
			for piece in pieces: next.append_array(_subtract_walk_quad(piece,span))
			pieces=next
	for piece in pieces:
		var indices := Geometry2D.triangulate_polygon(piece)
		for i in range(0,indices.size(),3):
			_tri_terrain_grid(st,_walk_tri_at(a,b,c,piece[indices[i]]),
				_walk_tri_at(a,b,c,piece[indices[i+1]]),_walk_tri_at(a,b,c,piece[indices[i+2]]),up,under)
	_seams.clear()

# Where the trail ends at an authored path it meets that path's own surface. It used to end 20 cm above it: a lip with the
# grass showing under it (Cancer Survivors Park).
const SEAM_LIP := .36
var _seams: Array = []   # the benches that cut the triangle at hand
func _seam_y(q: Vector2) -> float:
	for bench: Array in _seams:
		var ring: PackedVector2Array = bench[6]
		for i in ring.size():
			if q.distance_squared_to(Geometry2D.get_closest_point_to_segment(q,ring[i],ring[(i+1)%ring.size()]))<.0004:
				var ab: Vector2 = bench[1]-bench[0]
				return lerpf(bench[2],bench[3],clampf((q-bench[0]).dot(ab)/maxf(ab.length_squared(),1e-6),0.,1.))+.006
	return NAN

# Convex subtraction returns separate convex pieces, never an outer polygon
# plus a hole that triangulate_polygon would accidentally fill back in.
func _subtract_walk_quad(subject: PackedVector2Array, clip: PackedVector2Array) -> Array:
	# A disjoint convex polygon can straddle early clip half-planes. Cutting
	# those planes before finding its separating edge fragments unchanged
	# asphalt repeatedly, multiplying both emission and later sidewalk work.
	if Geometry2D.intersect_polygons(subject,clip).is_empty(): return [subject]
	var remaining := subject
	var result := []
	# Keep the winding of small cuts stable even kilometers from the origin.
	var area := 0.0
	for i in range(1,clip.size()-1): area += (clip[i]-clip[0]).cross(clip[i+1]-clip[0])
	if absf(area)<0.000001: return [subject]
	var winding := signf(area)
	for i in clip.size():
		if remaining.size()<3: break
		var a := clip[i]
		var edge := clip[(i+1)%clip.size()]-a
		var inside := PackedVector2Array()
		var outside := PackedVector2Array()
		var prev := remaining[-1]
		var pd := edge.cross(prev-a)*winding
		for point in remaining:
			var dist := edge.cross(point-a)*winding
			if (pd>=0.0)!=(dist>=0.0):
				var intersection := prev.lerp(point,pd/(pd-dist))
				inside.append(intersection)
				outside.append(intersection)
			if dist>=0.0: inside.append(point)
			else: outside.append(point)
			prev=point
			pd=dist
		if outside.size()>=3: result.append(outside)
		remaining=inside
	return result

func _walk_tri_at(a: Array, b: Array, c: Array, p: Vector2) -> Array:
	var ab: Vector2 = b[0]-a[0]
	var ac: Vector2 = c[0]-a[0]
	var area := ab.cross(ac)
	if absf(area) < 0.000001:
		return a
	var wb: float = (p-a[0]).cross(ac)/area
	var wc: float = ab.cross(p-a[0])/area
	var wa: float = 1.0-wb-wc
	return [p,wa*a[1]+wb*b[1]+wc*c[1],wa*a[2]+wb*b[2]+wc*c[2],a[3],a[4]]

# Each 16x16 page holds offsets into the same buffer. Zero is the
# empty cell and every non-empty cell starts with its entry count.
static func _pack_cell_pages(cells: Dictionary, pages: Dictionary) -> PackedInt32Array:
	pages.clear()
	var ids := PackedInt32Array([0])
	for cell: Vector2i in cells:
		var key := Vector2i(cell.x >> 4, cell.y >> 4)
		var page: int = pages.get(key, 0)
		if page == 0:
			page = ids.size()
			pages[key] = page
			ids.resize(page + 256)
		var arr: PackedInt32Array = cells[cell]
		ids[page + ((cell.x & 15) << 4) + (cell.y & 15)] = ids.size()
		ids.append(arr.size())
		ids.append_array(arr)
	return ids

static func _page_at(pages: Dictionary, ids: PackedInt32Array, cell: Vector2i) -> int:
	var page: int = pages.get(Vector2i(cell.x >> 4, cell.y >> 4), 0)
	if page == 0: return 0
	return ids[page + ((cell.x & 15) << 4) + (cell.y & 15)]

func _pack_walk_road_grid() -> void:
	if _walk_road_grid.is_empty():
		return
	_walk_road_ids = _pack_cell_pages(_walk_road_grid, _walk_road_pages)
	_walk_road_grid.clear()

func _walk_road_indices(cell: Vector2i) -> PackedInt32Array:
	var at := _page_at(_walk_road_pages, _walk_road_ids, cell)
	var ids := _walk_road_ids.slice(at + 1, at + 1 + _walk_road_ids[at])
	if _walk_road_grid.has(cell): ids.append_array(_walk_road_grid[cell])
	return ids

func _cw_indices(cell: Vector2i) -> PackedInt32Array:
	var at := _page_at(_cw_pages, _cw_ids, cell)
	return _cw_ids.slice(at + 1, at + 1 + _cw_ids[at])

func _walk_road_poly(id: int) -> PackedVector2Array:
	return _walk_road_pts.slice(_walk_road_off[id], _walk_road_off[id + 1])

func _walk_register_road_poly(poly: PackedVector2Array) -> void:
	if poly.size() < 3:
		return
	var bounds := Rect2(poly[0],Vector2.ZERO)
	for p in poly:
		bounds = bounds.expand(p)
	var id := _walk_road_off.size() - 1
	_walk_road_pts.append_array(poly)
	_walk_road_off.append(_walk_road_pts.size())
	_walk_road_bounds.append_array([bounds.position.x, bounds.position.y, bounds.end.x, bounds.end.y])
	_walk_cell_memo.clear()
	var lo := _gcell(bounds.position)
	var hi := _gcell(bounds.end)
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			_walk_road_grid.get_or_add(Vector2i(x,y), PackedInt32Array()).append(id)

func _walk_clips_for(bounds: Rect2) -> Array:
	var clips := []
	var seen := {}
	var lo := _gcell(bounds.position)
	var hi := _gcell(bounds.end)
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			var cell := Vector2i(x,y)
			for i: int in _walk_road_indices(cell):
				if seen.has(i): continue
				seen[i] = true
				var o := i * 4
				if _walk_road_bounds[o] < bounds.end.x and _walk_road_bounds[o + 2] > bounds.position.x \
						and _walk_road_bounds[o + 1] < bounds.end.y and _walk_road_bounds[o + 3] > bounds.position.y:
					clips.append(_walk_road_poly(i))
			for poly in _walk_junction_clips.get(cell,[]):
				var id := "j%d" % hash(poly)
				if seen.has(id): continue
				seen[id] = true
				clips.append(poly)
	return clips

# Subtract carriageway and junction polygons before either rendering a raised
# walk triangle or extracting it into the welded kerb collider.
func _register_main_walk_clip(poly: PackedVector2Array):
	var bounds := Rect2(poly[0], Vector2.ZERO)
	for point in poly: bounds = bounds.expand(point)
	var lo := _gcell(bounds.position)
	var hi := _gcell(bounds.end)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			_main_walk_clips.get_or_add(Vector2i(x, z), []).append(poly)
	_walk_cell_memo.clear()

# What can cut a raised walk in one 64 m cell, made once: the streets and junctions, the curb extensions, Main Street's
# own walks. Each is [bounds, its convex parts, their bounds, id, index].
var _walk_cell_memo := {}
func _walk_cell_clips(cell: Vector2i) -> Array:
	var known = _walk_cell_memo.get(cell)
	if known != null: return known
	if _walk_cell_memo.size() >= 128:
		_walk_cell_memo.clear()
	var out := [[], [], []]
	for i: int in _walk_road_indices(cell):
		out[0].append(_walk_clip_entry(_walk_road_poly(i), i))
	var seen := {}
	for poly: PackedVector2Array in _walk_junction_clips.get(cell,[]):
		var id := "j%d" % hash(poly)
		if seen.has(id): continue
		seen[id] = true
		out[0].append(_walk_clip_entry(poly,id))
	for i: int in _bulbout_grid.get(cell,[]): out[1].append(_walk_clip_entry(_bulbout_polys[i],i))
	for poly: PackedVector2Array in _main_walk_clips.get(cell,[]):
		var id := hash(poly)
		if seen.has(id): continue
		seen[id] = true
		out[2].append(_walk_clip_entry(poly,id))
	_walk_cell_memo[cell] = out
	return out

func _walk_clip_entry(poly: PackedVector2Array, id) -> Array:
	# Convex pieces: an outer ring plus a hole must never be triangulated as a
	# solid polygon (that refills the clipped intersection).
	var parts := _surface_clip_parts(poly)
	return [_surface_bounds(poly), parts, parts.map(_surface_bounds), id]

func _bulbout_clips(bounds: Rect2, before := 2147483647) -> Array:
	var clips := []
	var seen := {}
	var lo := _gcell(bounds.position)
	var hi := _gcell(bounds.end)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			for index: int in _bulbout_grid.get(Vector2i(x,z), []):
				if index >= before or seen.has(index): continue
				seen[index] = true
				var polygon: PackedVector2Array = _bulbout_polys[index]
				if _surface_bounds(polygon).intersects(bounds): clips.append(polygon)
	return clips

func _walk_clip_tri(st: SurfaceTool, a: Array, b: Array, c: Array, up: float, under: bool, bulbout_before := 2147483647) -> void:
	var pa: Vector2 = a[0]
	var pb: Vector2 = b[0]
	var pc: Vector2 = c[0]
	var low := Vector2(minf(pa.x,minf(pb.x,pc.x)),minf(pa.y,minf(pb.y,pc.y)))
	var high := Vector2(maxf(pa.x,maxf(pb.x,pc.x)),maxf(pa.y,maxf(pb.y,pc.y)))
	var whole := PackedVector2Array([pa,pb,pc])
	var pieces := [whole]
	var bounds := Rect2(low,high-low)
	var lo := _gcell(low)
	var hi := _gcell(high)
	var cells := []
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1): cells.append(_walk_cell_clips(Vector2i(x,z)))
	var seen := {}
	for group in (3 if up >= Y.sidewalk - 0.005 and up <= Y.sidewalk + 0.001 else 2):
		seen.clear()
		for cell: Array in cells:
			for clip: Array in cell[group]:
				if not (clip[0] as Rect2).intersects(bounds): continue
				if group == 1 and int(clip[3]) >= bulbout_before: continue
				if cells.size() > 1:
					if seen.has(clip[3]): continue
					seen[clip[3]] = true
				pieces = _walk_subtract(pieces,clip[1],clip[2],bounds)
				if pieces.is_empty(): return
	# Falls Park supplies its own paved core. A City sidewalk whose segment
	# midpoint is outside the core can still reach several metres into it.
	# Subtract only the inside portion, preserving the exterior approach and
	# leaving the authored Main Street bridge walks to their own deck rule.
	# Round sidewalk end caps are emitted 4 mm below the strip.
	if falls != null and up >= Y.sidewalk-0.0041 and up <= Y.sidewalk+0.0001 and \
			((low+high)*0.5-Vector2(falls.origin.x,falls.origin.z)).length_squared() < 10000.0:
		if _falls_sidewalk_clip.is_empty():
			for corner in falls_corners(falls):
				_falls_sidewalk_clip.append(Vector2(corner.x,corner.z))
		if _surface_bounds(_falls_sidewalk_clip).intersects(bounds):
			var core := _surface_clip_parts(_falls_sidewalk_clip)
			pieces = _walk_subtract(pieces,core,core.map(_surface_bounds),bounds)
	for piece: PackedVector2Array in pieces:
		# Measure from the piece's own corner. Kilometres out, a float32 area in world coordinates
		# is all rounding: whole pieces passed for slivers here, or came back untriangulated.
		var local := Transform2D(0., -piece[0]) * piece
		if piece != whole and _area(local) < 0.04:
			continue  # drop razor-thin clipped slivers so grazing overlaps never emit jagged triangles or kerb faces
		var idx := Geometry2D.triangulate_polygon(local)
		if st.has_meta("paving_cuts") and absf(up - Y.sidewalk) < 0.005:
			for i in range(0,idx.size()-2,3):
				_surface_clip_tri(st,_walk_tri_at(a,b,c,piece[idx[i]]),_walk_tri_at(a,b,c,piece[idx[i+1]]),
					_walk_tri_at(a,b,c,piece[idx[i+2]]),up,st.get_meta("paving_cuts"))
			continue
		if piece == whole and idx.size() == 3:
			var ends := [a,b,c]
			_tri_terrain_grid(st,ends[idx[0]],ends[idx[1]],ends[idx[2]],up,under)
			continue
		for i in range(0,idx.size()-2,3):
			_tri_terrain_grid(st,_walk_tri_at(a,b,c,piece[idx[i]]),_walk_tri_at(a,b,c,piece[idx[i+1]]),
				_walk_tri_at(a,b,c,piece[idx[i+2]]),up,under)

func _walk_subtract(pieces: Array, parts: Array, part_bounds: Array, bounds: Rect2) -> Array:
	for i in parts.size():
		if not (part_bounds[i] as Rect2).intersects(bounds): continue
		var next := []
		for piece in pieces: next.append_array(_subtract_walk_quad(piece,parts[i]))
		pieces = next
		if pieces.is_empty(): break
	return pieces

# Kinds whose pieces on a carriageway are left out (sidewalks crossing a street, the trail shoulders at a road);
# kinds that end square (no round cap at the line ends).
const CUT = ["sidewalk", "shoulder", "main_walk", "lot_curb"]
# Peace Center: the two mapped cycle lanes overlap Broad Street and one another.
# Carriageways own their paving; outside them, one stable cycleway source owns each patch.
const PEACE_ROAD_SCOPE := Rect2(Vector2(-140,-340),Vector2(280,190))
# Augusta splits around a narrow median; its wide ribbons and join fans overlap.
const AUGUSTA_ROAD_SCOPE := Rect2(Vector2(-525,85),Vector2(300,1610))
var _peace_road_surfaces := []
var _peace_road_surface_grid := {}
func _peace_road_register(poly: PackedVector2Array, kind: String, source: Vector3i, code: float, cap := false, point := Vector2.ZERO, terminal := false):
	if code < -0.5 or kind in ["roads_pedestrian"]: return # Raised bridge decks retain their separate crossings.
	var bounds := _surface_bounds(poly)
	if not PEACE_ROAD_SCOPE.intersects(bounds) and not AUGUSTA_ROAD_SCOPE.intersects(bounds): return
	var index := _peace_road_surfaces.size()
	_peace_road_surfaces.append({"poly":poly,"bounds":bounds,"kind":kind,"source":source,"cap":cap,"point":point,"terminal":terminal})
	var low := _gcell(bounds.position)
	var high := _gcell(bounds.end)
	for x in range(low.x,high.x+1):
		for z in range(low.y,high.y+1): _peace_road_surface_grid.get_or_add(Vector2i(x,z),[]).append(index)

func _peace_source_before(a: Vector3i, b: Vector3i) -> bool:
	return a.x < b.x if a.x != b.x else a.y < b.y if a.y != b.y else a.z < b.z

func _peace_cycleway_clips(bounds: Rect2, source: Vector3i, fan: bool, center: Vector2, kind := "roads_cycleway") -> Array:
	var clips := []
	if kind != "roads_cycleway" and not AUGUSTA_ROAD_SCOPE.intersects(bounds): return clips
	var seen := {}
	var low := _gcell(bounds.position)
	var high := _gcell(bounds.end)
	for x in range(low.x,high.x+1):
		for z in range(low.y,high.y+1):
			for index: int in _peace_road_surface_grid.get(Vector2i(x,z),[]):
				if seen.has(index): continue
				seen[index] = true
				var surface: Dictionary = _peace_road_surfaces[index]
				if not surface.bounds.intersects(bounds): continue
				if surface.cap and surface.terminal and _butt(surface.kind,surface.point): continue
				if kind != "roads_cycleway" and surface.kind == "roads_cycleway": continue
				if kind != "roads_cycleway" and kind == "main_st" and surface.kind != "main_st": continue
				if surface.kind == "roads_cycleway" or kind != "roads_cycleway" and (surface.kind != "main_st" or kind == "main_st"):
					# Bodies beat every cycleway cap. Bodies/caps otherwise resolve
					# ties by source order, independent of streaming tile order.
					if surface.cap:
						if not fan: continue
						if not _peace_source_before(surface.source,source) and not (surface.source == source and (surface.point.x < center.x or surface.point.x == center.x and surface.point.y < center.y)): continue
					elif not fan and not _peace_source_before(surface.source,source): continue
				clips.append(surface.poly)
	return clips

const PED_RIBBON_DROP := 0.012  # b47: roads_pedestrian ribbons under the carriageways they overlap (_road_net)
# b47 GEOMETRY (Bennett: "clipping on the brick texture on the side of Main St"): the ground layers' height order, each
# step >= 1.3 cm so the drapes never interleave: pedestrian ribbons < streets (Y.roads) < Main St (+MAIN_ST_LIFT) <
# junction patches (+JUNCTION_LIFT) < crosswalks (+CROSSWALK_ROAD_LIFT); Main St walks (Y.main_walk) < ONE City Plaza /
# Court Square / Wells Fargo paving (+PLAZA_LIFT).
const MAIN_ST_LIFT := 0.013
const JUNCTION_LIFT := 0.028
const PLAZA_LIFT := 0.025

# b47 GEOMETRY: where two carriageway ribbons of different kinds continue one another end to end (S Main's main_st onto
# its Reedy bridge's roads_primary, a street changing class), both round end caps lay over the other ribbon (Main St's an
# 8.5 m half disc of stall paint on the bridge deck). At such nodes (exactly two line ends, heading on within ~30
# degrees) the upper layer (main_st over the streets; else the later kind name) drops its cap and the other keeps its
# cap 1.3 cm lower, under the upper ribbon, to fill the bend's outer wedge. Kept with the build cache (a script variable).
var _butt_ends := {}  # "x,y" (5 cm) -> the kind that keeps its (lowered) cap
func _butt_key(p: Vector2) -> String:
	return "%d,%d" % [roundi(p.x * 20.0), roundi(p.y * 20.0)]
func _butt_ends_find(lines: Array) -> void:
	_butt_ends.clear()
	var at := {}  # node -> [outgoing directions]
	var kinds := {}  # node -> [kinds]
	for e in lines:
		var k: String = e[2]
		if not (k == "main_st" or k.begins_with("roads_")) or k in ["roads_pedestrian", "roads_cycleway"] or float(e[3]) < 0.0:
			continue
		var pts: PackedVector2Array = e[0]
		var n := pts.size()
		if n < 2 or pts[0].distance_to(pts[n - 1]) < 0.06:
			continue
		at.get_or_add(_butt_key(pts[0]), []).append((pts[1] - pts[0]).normalized())
		at.get_or_add(_butt_key(pts[n - 1]), []).append((pts[n - 2] - pts[n - 1]).normalized())
		kinds.get_or_add(_butt_key(pts[0]), []).append(k)
		kinds.get_or_add(_butt_key(pts[n - 1]), []).append(k)
	for key in at:
		var d: Array = at[key]
		if d.size() == 2 and (d[0] as Vector2).dot(d[1]) < -0.866:
			var ka: String = kinds[key][0]
			var kb: String = kinds[key][1]
			var rank := func(k: String) -> int: return 2 if k == "main_st" else 1
			if rank.call(ka) != rank.call(kb):
				_butt_ends[key] = ka if rank.call(ka) < rank.call(kb) else kb
			else:
				_butt_ends[key] = ka if ka <= kb else kb
	road_stats.butt_ends = _butt_ends.size()
func _butt(kind: String, p: Vector2) -> bool:  # this end has no cap
	if _bridge_ribbon_active and kind == "roads_motorway" and _butt_ends.get(_butt_key(p)) == kind: return true
	return not _butt_ends.is_empty() and (kind == "main_st" or kind.begins_with("roads_")) and _butt_ends.get(_butt_key(p), kind) != kind
func _cap_drop(kind: String, p: Vector2) -> float:  # how far under the ribbon this end's cap lies
	return 0.013 if not _butt_ends.is_empty() and _butt_ends.get(_butt_key(p), "") == kind else 0.004

# b47 GEOMETRY: OSM splits a street into many ways; each was its own ribbon with round end caps, so at every joint two
# caps (Main St: 8.5 m radius carriageway, 4.5 m walks) lay over the neighbouring ribbon at the same height and their
# paint / brick band / score joints (laid out in each ribbon's own u, v) clipped through each other. Ways of one kind,
# width and marking code that meet end to end with no third such way at the node are joined into one polyline (mitred
# joint, no caps). OSM bridge decks (code < 0: their own profile, keyed by the way's ends) stay separate. Returns new entries in
# _road_net's way format; `ways` itself is untouched (kerb props, parking and the cw grid keep the OSM ways).
func _chain_ways(ways: Array, walk := false) -> Array:
	var key := func(p: Vector2) -> String: return "%d,%d" % [roundi(p.x * 20.0), roundi(p.y * 20.0)]
	# walk: Main St's walks follow the street across the kind change onto its Reedy bridge (main_st -> roads_primary)
	var sig := func(e: Array) -> String: return ("walk|%.2f" % e[1]) if walk else ("%s|%.2f|%.1f|%.1f|%s" % [e[2], e[1], e[3], e[5], e[4]])
	var ok := func(e: Array) -> bool: return float(e[3]) >= 0.0 and e[0].size() >= 2
	var ends := {}  # [sig, node] -> way indices
	for i in ways.size():
		var e: Array = ways[i]
		if not ok.call(e): continue
		for p: Vector2 in [e[0][0], e[0][e[0].size() - 1]]:
			ends.get_or_add(sig.call(e) + "@" + key.call(p), []).append(i)
	var used := {}
	var out := []
	var joined := 0
	for i in ways.size():
		if used.has(i): continue
		var e: Array = ways[i]
		used[i] = true
		if not ok.call(e):
			out.append(e)
			continue
		var pts := PackedVector2Array(e[0])
		var sg: String = sig.call(e)
		for forward in [true, false]:  # grow from the last point, then from the first
			while true:
				var tip: Vector2 = pts[pts.size() - 1] if forward else pts[0]
				var at: Array = ends.get(sg + "@" + key.call(tip), [])
				if at.size() != 2: break  # an end, or a node shared by three or more such ways (a junction)
				var nxt: int = at[0] if used.has(at[1]) else at[1]
				if used.has(nxt) or nxt == i: break
				var q := PackedVector2Array(ways[nxt][0])
				var q_tip: Vector2 = q[0] if forward else q[q.size() - 1]
				if key.call(q_tip) != key.call(tip):
					if e[3] == CHURCH.MARKS: break  # Never reverse a divided road's paint.
					q.reverse()
				used[nxt] = true
				joined += 1
				if forward:
					q.remove_at(0)
					pts.append_array(q)
				else:
					q.remove_at(q.size() - 1)
					q.append_array(pts)
					pts = q
				if pts[0].distance_to(pts[pts.size() - 1]) < 0.06: break  # closed loop
		out.append([pts, e[1], e[2], e[3], e[4], e[5]])
	road_stats["walks_chained" if walk else "ways_chained"] = joined
	return out
const NOCAP = ["crosswalk", "crosswalk_brick", "runway", "taxiway", "taxiway_paint", "lot_curb"]

# One tile's pieces of a ribbon pass; u (metres along) summed from the start of each line as before.
# Returns the rest as a follow-up item once ITEM_US is spent (the streaming pump's per-frame budget: a tile's street
# ribbons took up to ~100 ms in one piece).
const ITEM_US := 1000
# resume: the first piece of recs' first segment still to emit (the pump budget cut that segment short; one segment of a
# long street was 30-235 ms). The segment's pieces are kept in _re_pieces between the slices.
var _re_pieces := {}  # Vector3i(pass, line, segment) -> the pieces of a segment being emitted over several slices
func _ribbon_emit(pi: int, recs: PackedInt32Array, resume := 0) -> Array:
	_surface_memo_begin()
	var next := _ribbon_emit_run(pi,recs,resume)
	_surface_memo_end()
	return next

# Only retessellate ordinary terrain. Keep the original faces on authored
# grades and in the district that clears geometry by triangle centroid.
func _plain_grid_bounds(bounds: Rect2) -> bool:
	if not _district_keep.is_empty() and _surface_bounds(_district_keep).grow(DISTRICT_ROAD_HW).intersects(bounds):
		return false  # the Conference District removes whole faces by centroid
	for r: Rect2 in _plain_rects:
		if r != _bench_rect and r.has_area() and r.intersects(bounds, true): return false
	# The bench union spans whole neighbourhoods between the actual paths.
	# Only their occupied cells can carry a non-terrain grade here.
	if _bench_rect.intersects(bounds, true):
		var lo := Vector2i((bounds.position / BENCH_CELL).floor())
		var hi := Vector2i((bounds.end / BENCH_CELL).floor())
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				if _bench_grid.has(Vector2i(x, z)): return false
	return true

# A normal carriageway is already clipped to every crossed terrain triangle
# (_surface_clip_tri, exact fit). Slicing it every 4 m and again down the
# middle first adds internal edges and many extra grid intersections.
# Keep the finer input on decks, authored grades and around raised roads.
func _road_grid_runs(pieces: Array, kind: String, outline: PackedVector2Array, code: float, length: float) -> Array:
	if outline.size() != 4 or _bridge_ribbon_active or not kind.begins_with("roads_") or kind in ["roads_pedestrian", "roads_cycleway"]:
		return pieces
	# Both edges of the mitred road are parallel, so transverse paint (V)
	# is affine. Dashes also depend on U. Preserve their original triangles
	# unless the two sides have equal runs, i.e. U is affine as well.
	var right := outline[1] - outline[0]
	var left := outline[2] - outline[3]
	if right.dot(left) <= 0.0: return pieces
	if code >= 14.0:
		# The new undivided streets can use full-width grid runs even on
		# gentle bends. Bound the difference in along-road distance between
		# the two edges of a run so its dash ends stay square.
		if right.distance_to(left) * minf(1.0, DRAPE / length) > 0.6: return pieces
	elif code > 2.0 or kind in ["roads_motorway", "roads_trunk", "roads_tertiary"]:
		if right.distance_to(left) > 0.0005: return pieces
	var bounds := _surface_bounds(outline)
	if RAISED_ROADS.DISTRICT.intersects(bounds) or AUGUSTA_ROAD_SCOPE.intersects(bounds): return pieces
	if not _plain_grid_bounds(bounds): return pieces
	# Retain the precise original cut triangles at junctions. Elsewhere,
	# merge adjacent 4 m sections up to DRAPE, still yielding between runs.
	var cuts := _junction_clips(bounds).map(_surface_bounds)
	var runs := []
	var i := 0
	while i < pieces.size():
		var end := i
		while end + 1 < pieces.size() and length * (pieces[end + 1][1] - pieces[i][0]) <= DRAPE:
			end += 1
		var t0: float = pieces[i][0]
		var t1: float = pieces[end][1]
		var a := outline[0].lerp(outline[1], t0)
		var b := outline[0].lerp(outline[1], t1)
		var c := outline[3].lerp(outline[2], t1)
		var d := outline[3].lerp(outline[2], t0)
		var box := Rect2(a, Vector2.ZERO).expand(b).expand(c).expand(d)
		var clear := true
		for cut: Rect2 in cuts:
			if cut.intersects(box, true):
				clear = false
				break
		if clear and _road_grid_clear(a, b, c, d, box):
			runs.append([t0, t1, true])
			i = end + 1
		else:
			runs.append(pieces[i])
			i += 1
	return runs

# Avoid changing the tessellation where a new cut could leave a needle
# _tri_xz would discard. Check strip ends against all three grid axes and
# all five triangle edges against the terrain knots in this short run.
func _road_grid_clear(a: Vector2, b: Vector2, c: Vector2, d: Vector2, bounds: Rect2) -> bool:
	const GAP := 0.025  # metres normal to an edge, including the x - z diagonals
	var cell: float = terrain.px
	var origin: Vector2 = terrain.origin
	for point: Vector2 in [a, b, c, d]:
		var q := point - origin
		var delta := (q - q.snapped(Vector2.ONE * cell)).abs()
		if minf(delta.x, delta.y) < GAP or absf(q.x - q.y - snappedf(q.x - q.y, cell)) < GAP * sqrt(2.0):
			return false
	var lo := Vector2i(((bounds.position - origin - Vector2.ONE * GAP) / cell).ceil())
	var hi := Vector2i(((bounds.end - origin + Vector2.ONE * GAP) / cell).floor())
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var p := origin + Vector2(x, z) * cell
			if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < GAP * GAP \
					or p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, b, c)) < GAP * GAP \
					or p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, c, d)) < GAP * GAP \
					or p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, d, a)) < GAP * GAP \
					or p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, c)) < GAP * GAP:
				return false
	return true

func _ribbon_emit_run(pi: int, recs: PackedInt32Array, resume: int) -> Array:
	var t_start := Time.get_ticks_usec()
	var kind: String = _passes[pi][0]
	var lines: Array = _passes[pi][1]
	var ws: PackedFloat32Array = _passes[pi][2]
	var up: float = _passes[pi][3]
	var c: Color = _passes[pi][4]
	var cs: PackedFloat32Array = _passes[pi][5]
	var ramps: PackedFloat32Array = _passes[pi][7]
	var paving_cuts: Dictionary = _passes[pi][8] if _passes[pi].size() > 8 else {}
	var under := kind in ["trail", "shoulder"]  # through the Springer St tunnel, not over its embankment
	var walkable := kind == "trail" or kind == "shoulder" or kind == "main_walk" or kind == "sidewalk" or kind == "plaza" or kind == "main_st" or kind == "crosswalk" or kind == "crosswalk_brick" or kind.begins_with("roads_")
	var clip := under and (not trail_bridges.is_empty() or not _span_geo.is_empty())  # the truss / landmark deck carries the trail there
	var raised := kind in ["sidewalk","main_walk","plaza"]
	var cut := kind in CUT and not raised  # raised strips are clipped as polygons, never dropped by midpoint tests
	var caps := kind not in NOCAP
	var carriage := kind == "main_st" or kind.begins_with("roads_")
	var j := 0
	while j < recs.size():
		var li: int = recs[j]
		var line: PackedVector2Array = lines[li]
		_bridge_ribbon_active = kind.begins_with("roads_") and cs[li] < -0.5
		_bridge_ribbon_length = 0.0
		_bridge_ribbon_ramp = ramps[li]
		_bridge_ribbon_rec = _pg_bridge_idx.get(_pg_key(line[0], line[line.size() - 1]), -1) if _bridge_ribbon_active else -1
		var deck_line := _bridge_ribbon_rec >= 0  # a deck: straight triangles at its profile, no terrain-grid clipping
		if _bridge_ribbon_active:
			for path_i in line.size() - 1:
				_bridge_ribbon_length += line[path_i].distance_to(line[path_i + 1])
		var wd: float = ws[li]
		var hw := wd * 0.5
		var line_code: float = cs[li]
		if deck_line:
			var key: String = _osm_bridge_lines[_bridge_ribbon_rec][12]
			if key != "": line_code = float(_pg.spans[key].get("paint", 1.))
			elif _pg_key(line[0], line[-1]) in I85_SPANS: line_code = 7.
		if deck_line and line[0].is_equal_approx(UNITY_TRAIL_BRIDGES.HUDSON_A):
			line_code = 1.  # keep South Hudson's centre marking across the slab
		var paint = _arterial_paint.get(kind) if cs[li] == 1.0 else null
		var u := 0.0
		var seg := 0
		while j < recs.size() and recs[j] == li:
			var i: int = recs[j + 1]
			while seg < i:
				u += line[seg].distance_to(line[seg + 1])
				seg += 1
			var a := line[i]
			var b := line[i + 1]
			var code := line_code
			if paint != null:
				code = paint.get(_paint_key(a, b), line_code)
			var L := a.distance_to(b)
			var st := _st(kind, (a + b) / 2, c)
			if not paving_cuts.is_empty(): st.set_meta("paving_cuts",paving_cuts.get(Vector3i(li,i,0)))
			elif st.has_meta("paving_cuts"): st.remove_meta("paving_cuts")
			var curb_detail := kind == "lot_curb" and _near_main_paving(a,b)
			st.set_meta("junction_clip", carriage and not deck_line and not _bridge_ribbon_active)
			st.set_meta("peace_cycleway_clip",(kind=="roads_cycleway" or carriage) and not deck_line and not _bridge_ribbon_active)
			st.set_meta("road_owner_kind",kind)
			st.set_meta("peace_cycleway_source",Vector3i(pi,li,i))
			st.set_meta("water_ribbon",kind in ["river","riverbank"])
			var inlet_water := false
			if kind == "river" and RIVER_FLAT:
				st.set_meta("river_flat", true)
				_river_seg = [a, b] + _river_cut_caps(a, b)
				inlet_water = a == UNITY_TRAIL_BRIDGES.WILLARD_BEND or b == UNITY_TRAIL_BRIDGES.WILLARD_BEND
			var ja := _join(line, i, hw)
			var jb := _join(line, i + 1, hw)
			var shared_outline := PackedVector2Array([ja[2], jb[0], jb[1], ja[3]]) if (carriage or kind == "crosswalk" or kind == "crosswalk_brick") else PackedVector2Array()
			# wide streets and the trail (its switchbacks on steep ground, the Paperclip): 4 m pieces, one terrain pixel
			var step: float = 16.0 if kind == "lot_curb" else (4.0 if wd > 7.0 or kind=="taxiway_paint" or under or deck_line else DRAPE)
			var landing_detail := under and preload("res://world/trail_landings.gd").finer(a,b)
			if landing_detail: step=.5
			if kind in ["taxiway","taxiway_paint"]: step=2.
			if kind == "trail" and trail_bridges.size() > 8:
				var bridge8: Vector2 = trail_bridges[8][4]
				if bridge8.distance_squared_to(Geometry2D.get_closest_point_to_segment(bridge8,a,b)) < 45.0*45.0:
					landing_detail = true
					step = .5  # resolve the physical bridge8 ramp and its visual taper
			if under and _near_trail_deck(a,b):
				step = .5
			if kind == "trail" and not _span_geo.is_empty() and _span_near(a, b):
				step = 0.5  # the landmark deck's approach: its lift eases 0 -> Y.trail over DECK_BLEND m (_deck_end_lift)
			elif kind == "trail" and not _trail_x.is_empty() and not _trail_x.get(_cell((a + b) * 0.5), []).is_empty():
				step = minf(step, 1.0)  # a street crossing: the lift eases over XING_BLEND m (_trail_x_lift)
			var seg_key := Vector3i(pi, li, i)
			var start_piece := resume
			resume = 0
			var pieces := []  # [t0, t1, optional full-width grid run flag]
			if start_piece > 0 and _re_pieces.has(seg_key):
				pieces = _re_pieces[seg_key]
			else:
				var n := ceili(L / step)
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
				# Cut sidewalk pieces were coalesced to save build time, but a long
				# retained run can cross several terrain cells as one skinny quad.
				# Bound its length before adaptive triangulation so the emitted
				# surface follows the physical terrain between cut decisions.
				if walkable:
					var bounded := []
					for pc in pieces:
						var count := maxi(1, ceili(L * (pc[1] - pc[0]) / 4.0))
						for section in count:
							bounded.append([lerpf(pc[0], pc[1], float(section) / count), lerpf(pc[0], pc[1], float(section + 1) / count)])
					pieces = bounded
					if carriage and not st.has_meta("paving_cuts"):
						pieces = _road_grid_runs(pieces, kind, shared_outline, code, L)
				if kind == "sidewalk" and a.distance_to(FALLS_SIDEWALK_IN) < 0.25 and b.distance_to(FALLS_SIDEWALK_OUT) < 0.25:
					# Give the park-boundary join and the 1.5 m ramp their own strip
					# cross-sections, so the final drape has the authored grade endpoints.
					var dir := (b-a)/L
					for cut_point in [FALLS_SIDEWALK_JOIN,FALLS_SIDEWALK_JOIN+dir*1.5]:
						var cut_t := clampf((cut_point-a).dot(b-a)/(L*L),0.0,1.0)
						var split_pieces := []
						for pc in pieces:
							if cut_t > pc[0]+0.00001 and cut_t < pc[1]-0.00001:
								split_pieces.append([pc[0],cut_t])
								split_pieces.append([cut_t,pc[1]])
							else:
								split_pieces.append(pc)
						pieces = split_pieces
				if kind == "trail" and not _trail_x.is_empty():
					pieces = _trail_x_split(a, b, pieces)  # b36: cut exactly at a painted crossing's ends (the crosswalk owns its core)
				if kind == "river" or kind == "riverbank":
					pieces = _river_cut_pieces(a, b, pieces, 0.0 if kind == "river" else 9.0)
			var slices := 4 if kind=="taxiway" else maxi(1, ceili(wd / (0.5 if landing_detail else 6.0)))  # match the bridge8 ramp across its full width
			if kind == "water" and LITTLE_CREEK.BOUNDS.has_point(a): slices = 3  # Uniform 1.2 m strips avoid cracks at adaptive splits.
			for pci in range(start_piece, pieces.size()):
				var pc: Array = pieces[pci]
				if pci > start_piece and Time.get_ticks_usec() - t_start > ITEM_US:
					_re_pieces[seg_key] = pieces
					return [_ribbon_emit.bind(pi, recs.slice(j), pci)]  # sliced below one segment
				var mid := a.lerp(b, (pc[0] + pc[1]) / 2)
				if clip and (_on_bridge(mid) >= 0 or _on_span(mid, 3.5, b - a)) or under and in_tunnel(mid):
					continue  # the tunnel's own floor is the trail inside it
				if kind == "trail" and not _trail_x.is_empty() and _trail_x_core(mid):
					continue  # b36: the crossing's crosswalk is the surface here (no coplanar trail under / over it)
				if kind == "shoulder" and _no_shoulder(mid):
					continue
				var u0: float = u + L * pc[0]
				var u1: float = u + L * pc[1]
				var right_start: Vector2 = shared_outline[0] if shared_outline.size() == 4 else ja[2]
				var right_end: Vector2 = shared_outline[1] if shared_outline.size() == 4 else jb[0]
				var left_start: Vector2 = shared_outline[3] if shared_outline.size() == 4 else ja[3]
				var left_end: Vector2 = shared_outline[2] if shared_outline.size() == 4 else jb[1]
				var e0: Vector2 = right_start.lerp(right_end, pc[0])  # shared outline also clips raised walks
				var e1: Vector2 = right_start.lerp(right_end, pc[1])
				var f0: Vector2 = left_start.lerp(left_end, pc[0])
				var f1: Vector2 = left_start.lerp(left_end, pc[1])
				if clip and not is_nan(_trail_deck_y(mid)):
					# Keep the last partial strip where the draped trail meets
					# the landing. At bends a midpoint cut exposes grass along
					# the outside even when both centreline ends are paved.
					if kind != "trail" or (not is_nan(_trail_deck_y(e0)) and not is_nan(_trail_deck_y(e1))
							and not is_nan(_trail_deck_y(f0)) and not is_nan(_trail_deck_y(f1))):
						continue
				if carriage and not deck_line and not _bridge_ribbon_active and _in_jhull([e0, e1, f0, f1]):
					continue  # b48: under a junction patch (the patch is the surface there)
				var depth := 1 if kind == "lot_curb" else (0 if walkable or deck_line else 2)
				# The Willard surface is flat across the cut. Keep the 4 m
				# pieces continuous instead of splitting at buried bank ridges.
				if inlet_water and _unity_water(mid): depth = 0
				var nx := 1 if carriage and pc.size() > 2 and pc[2] else slices
				for sx in nx:
					var v0 := float(sx) / nx
					var v1 := float(sx + 1) / nx
					var r0: Array = [e0.lerp(f0, v0), u0, v0, code, wd]
					var r1: Array = [e1.lerp(f1, v0), u1, v0, code, wd]
					var l0: Array = [e0.lerp(f0, v1), u0, v1, code, wd]
					var l1: Array = [e1.lerp(f1, v1), u1, v1, code, wd]
					_quad(st, r0, r1, l1, l0, up, under, depth, curb_detail or (walkable and not deck_line), raised)
			if ja[4] and (i > 0 or caps) and not (i == 0 and _butt(kind, a)) and not (cut and _cut(kind, a, 0.0)) and not (clip and (_on_bridge(a) >= 0 or _on_span(a, 3.5, b - a)) or under and in_tunnel(a)) \
					and not (kind == "trail" and not _trail_x.is_empty() and _trail_x_core(a, hw)) and not (kind == "shoulder" and _no_shoulder(a)):
				if not paving_cuts.is_empty(): st.set_meta("paving_cuts",paving_cuts.get(Vector3i(li,i,1)))
				_fan(st, a, (b - a) / L, hw, u, wd, up - (_cap_drop(kind, a) if i == 0 else 0.004), under, walkable and not deck_line, raised, _fan_arc(line, i))
			if i + 2 == line.size() and caps and not _butt(kind, b) and not (cut and _cut(kind, b, 0.0)) and not (clip and (_on_bridge(b) >= 0 or _on_span(b, 3.5, b - a)) or under and in_tunnel(b)) \
					and not (kind == "trail" and not _trail_x.is_empty() and _trail_x_core(b, hw)) and not (kind == "shoulder" and _no_shoulder(b)):
				if not paving_cuts.is_empty(): st.set_meta("paving_cuts",paving_cuts.get(Vector3i(li,i,2)))
				_fan(st, b, (b - a) / L, hw, u + L, wd, up - _cap_drop(kind, b), under, walkable and not deck_line, raised, _fan_arc(line, i + 1))
			_re_pieces.erase(seg_key)
			u += L
			seg = i + 1
			j += 2
			if j < recs.size() and Time.get_ticks_usec() - t_start > ITEM_US:
				return [_ribbon_emit.bind(pi, recs.slice(j))]
	return []

# A ribbon quad (corners r0, r1, l1, l0: [xz, u, v, code, width]) as two up-facing triangles. Walkable
# ribbons subdivide only where their actual triangle edges or centroids differ from the terrain's physical
# surface by over 4.5 cm; the coarser nonwalkable ribbons keep the old 12 cm centre criterion.
func _quad(st: SurfaceTool, r0: Array, r1: Array, l1: Array, l0: Array, up: float, under: bool, depth: int, walkable: bool, raised := false):
	if depth > 0:
		var c: Vector2 = (r0[0] + r1[0] + l1[0] + l0[0]) / 4.0
		var h0 := _surface_sample(r0[0],under)
		var h1 := _surface_sample(r1[0],under)
		var h2 := _surface_sample(l1[0],under)
		var h3 := _surface_sample(l0[0],under)
		var split := absf(_surface_sample(c,under)-(h0+h1+h2+h3)*.25) > (.045 if walkable else .12)
		if walkable and not split:
			# A terrain saddle can pass the quad-centre test while the diagonal
			# or a long outer edge floats above the physical 4 m DEM triangles.
			var corners := [r0[0],r1[0],l1[0],l0[0]]
			var heights := [h0,h1,h2,h3]
			for pair in [[0,1],[1,2],[2,3],[3,0],[0,2]]:
				var edge: Vector2 = (corners[pair[0]]+corners[pair[1]])*.5
				if absf(_surface_sample(edge,under)-(heights[pair[0]]+heights[pair[1]])*.5) > .045:
					split = true
					break
			if not split:
				for tri in [[0,2,1],[0,3,2]]:
					var centroid: Vector2 = (corners[tri[0]]+corners[tri[1]]+corners[tri[2]])/3.0
					var tri_height: float = (heights[tri[0]]+heights[tri[1]]+heights[tri[2]])/3.0
					if absf(_surface_sample(centroid,under)-tri_height) > .045:
						split = true
						break
		if split:
			var mid := func(a: Array, b: Array) -> Array: return [(a[0] + b[0]) / 2.0, (a[1] + b[1]) / 2.0, (a[2] + b[2]) / 2.0, a[3], a[4]]
			var rm: Array = mid.call(r0, r1)
			var lm: Array = mid.call(l0, l1)
			var m0: Array = mid.call(r0, l0)
			var m1: Array = mid.call(r1, l1)
			var cc: Array = mid.call(m0, m1)
			_quad(st, r0, rm, cc, m0, up, under, depth - 1, walkable, raised)
			_quad(st, rm, r1, m1, cc, up, under, depth - 1, walkable, raised)
			_quad(st, m0, cc, lm, l0, up, under, depth - 1, walkable, raised)
			_quad(st, cc, m1, l1, lm, up, under, depth - 1, walkable, raised)
			return
	if raised:
		_walk_clip_tri(st,r0,l1,r1,up,under)
		_walk_clip_tri(st,r0,l0,l1,up,under)
	elif walkable:
		_trail_clip_bench_tri(st, r0, l1, r1, up, under)
		_trail_clip_bench_tri(st, r0, l0, l1, up, under)
	else:
		_tri(st, r0, l1, r1, up, under)
		_tri(st, r0, l0, l1, up, under)

# Only the exposed arc belongs to a rounded join. A full disc underneath the
# adjoining ribbons crossed their paint on slopes and made intersections look torn.
# End caps extend outward; bends fill the outside wedge between the two arms.
static func _fan_arc(line: PackedVector2Array, i: int) -> Vector2:
	if i == 0:
		return Vector2((line[1] - line[0]).angle() + PI * 0.5, PI)
	if i == line.size() - 1:
		return Vector2((line[i] - line[i - 1]).angle() - PI * 0.5, PI)
	var incoming := (line[i] - line[i - 1]).normalized()
	var outgoing := (line[i + 1] - line[i]).normalized()
	var turn := incoming.angle_to(outgoing)
	return Vector2(incoming.angle() - signf(turn) * PI * 0.5, turn)

func _fan(st: SurfaceTool, p: Vector2, dir: Vector2, hw: float, u: float, wd: float, up: float, under: bool, walkable: bool, raised := false, arc := Vector2(0.0, TAU)):

	st.set_meta("peace_cycleway_fan",true)
	st.set_meta("peace_cycleway_center",p)
	var outline := _fan_outline(p,hw,arc)
	var ctr := [p, u, 0.5, 0.0, wd]
	var left := dir.orthogonal()
	for k in range(1,outline.size()-1):
		var q0 := outline[k]
		var q1 := outline[k+1]
		var v0 := [q0, u + (q0 - p).dot(dir), 0.5 + (q0 - p).dot(left) / (2.0 * hw), 0.0, wd]
		var v1 := [q1, u + (q1 - p).dot(dir), 0.5 + (q1 - p).dot(left) / (2.0 * hw), 0.0, wd]
		if raised:
			_walk_clip_tri(st,ctr,v0,v1,up,under)
		elif walkable:
			_trail_clip_bench_tri(st,ctr,v0,v1,up,under)
		else:
			_tri(st,ctr,v0,v1,up,under)

	st.set_meta("peace_cycleway_fan",false)

# Places where the trail has no grass shoulder: along the Paperclip deck, whose concrete kerb is the edge (b41 TRAIL3: a shoulder off it
# would hang down its wall), and at the foot of the stairs in Falls Park, whose lowest step reaches to the trail (it grew through the step).
const FALLS_STAIR_FOOT := Vector2(-29.1, 72.3)
func _no_shoulder(p: Vector2) -> bool:
	return paperclip != null and paperclip.near(p, 3.3) or p.distance_to(FALLS_STAIR_FOOT) < 2.4

# Is p on a carriageway for this kind? (sidewalks: inside a street's kerbs or under Main St's own walks; shoulders:
# within a street + 0.35 m; Main St walks: on a crossing street). `grow` widens the test (a whole piece's reach).
func _cut(kind: String, p: Vector2, grow: float) -> bool:
	if _packed:  # world-content round: the packed table directly (_cws built an Array per entry per 1.5 m piece: the
		# sidewalk emitter was ~55 % of all tile building)
		var zi := _cw_kinds.find("zone")
		var mi := _cw_kinds.find("main_st")
		var cat := _page_at(_cw_pages, _cw_ids, _gcell(p))
		for cj in _cw_ids[cat]:
			var i := _cw_ids[cat + 1 + cj]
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
	_walk_cell_memo.clear()
	if kind == "bulbout":
		for polygon: PackedVector2Array in pp:
			var bounds := _surface_bounds(polygon)
			var lo := _gcell(bounds.position)
			var hi := _gcell(bounds.end)
			var index := _bulbout_polys.size()
			_bulbout_polys.append(polygon)
			for x in range(lo.x, hi.x + 1):
				for z in range(lo.y, hi.y + 1):
					_bulbout_grid.get_or_add(Vector2i(x,z), []).append(index)
	if kind == "junction":
		for poly: PackedVector2Array in pp:
			if poly.size() < 3:
				continue
			var bounds := Rect2(poly[0],Vector2.ZERO)
			for point in poly:
				bounds = bounds.expand(point)
			var lo := _gcell(bounds.position)
			var hi := _gcell(bounds.end)
			for x in range(lo.x,hi.x+1):
				for y in range(lo.y,hi.y+1):
					_walk_junction_clips.get_or_add(Vector2i(x,y), []).append(poly)
	var per := {}
	for i in pp.size():
		var k := _tkey(_centroid(Array(pp[i])))
		if not per.has(k):
			per[k] = []
			_defer(k, _polys_emit.bind(pi, per[k]))
		per[k].append(i)

func _polys_emit(pi: int, idxs: Array, from := 0, tfrom := 0, parking_pending: Array = []) -> Array:
	_surface_memo_begin()
	var next := _polys_emit_run(pi,idxs,from,tfrom,parking_pending)
	_surface_memo_end()
	return next

func _polys_emit_run(pi: int, idxs: Array, from: int, tfrom: int, parking_pending: Array) -> Array:
	var t_start := Time.get_ticks_usec()
	var P: Array = _passes[pi]
	for n in range(from, idxs.size()):
		var i: int = idxs[n]
		var pts: PackedVector2Array = P[1][i]
		var st := _st(P[0], _centroid(Array(pts)), P[4])
		# b32: a big park / water polygon was one 24-55 ms pump item; it now yields between triangles (its triangulation kept)
		var tk := Vector2i(pi, i)
		var resuming := tfrom > 0 or not parking_pending.is_empty()
		var maxe := 3.0 if P[0] in ["junction", "bulbout", "trail"] else DRAPE  # street patches follow the terrain as closely as the ribbons
		_drape_v = 0.78 if P[0] == "trail" else -1.0  # trail junction patches: the plain asphalt between centre and edge
		var surface_clips := []
		var surface_clips_at := []
		if resuming and _poly_surface_clips.has(tk):
			surface_clips = _poly_surface_clips[tk][0]
			surface_clips_at = _poly_surface_clips[tk][1]
		elif P[0] == "junction":
			surface_clips = _junction_clips(_surface_bounds(pts), i)
		elif P[0] == "parking":
			surface_clips = _walk_clips_for(_surface_bounds(pts))
			for hole in P[6][i]: surface_clips.append_array(_surface_clip_parts(hole))
			for footprint: PackedVector2Array in _lot_blocks(_surface_bounds(pts)): surface_clips.append_array(_surface_clip_parts(footprint))
			var seen := {}
			var bounds := _surface_bounds(pts)
			for x in range(_gcell(bounds.position).x, _gcell(bounds.end).x+1):
				for z in range(_gcell(bounds.position).y, _gcell(bounds.end).y+1):
					for clip: PackedVector2Array in _main_walk_clips.get(Vector2i(x,z), []):
						if not seen.has(hash(clip)):
							seen[hash(clip)] = true
							surface_clips.append(clip)
		if surface_clips_at.is_empty(): surface_clips_at = surface_clips.map(_surface_bounds)
		var idx: PackedInt32Array
		if P[0] == "parking" and (not _poly_tris.has(tk) if resuming else _plain_grid_bounds(_surface_bounds(pts))):
			# Resume at the next terrain cell instead of a polygon triangle.
			tfrom = _parking_cells(st, pts, P[3], surface_clips, surface_clips_at, tfrom, 0 if b32_off else t_start + ITEM_US)
			if tfrom > 0:
				_poly_surface_clips[tk] = [surface_clips, surface_clips_at]
				return [_polys_emit.bind(pi, idxs, n, tfrom)]
		else:
			idx = _poly_tris.get(tk, PackedInt32Array()) if resuming else Geometry2D.triangulate_polygon(pts)
		for t in range(tfrom, idx.size(), 3):
			if P[0] == "bulbout":
				_walk_clip_tri(st, [pts[idx[t]],pts[idx[t]].x,pts[idx[t]].y,0.0,0.0], [pts[idx[t+1]],pts[idx[t+1]].x,pts[idx[t+1]].y,0.0,0.0], [pts[idx[t+2]],pts[idx[t+2]].x,pts[idx[t+2]].y,0.0,0.0], P[3], false, i)
			elif P[0] == "parking":
				parking_pending = _parking_emit(st, [[pts[idx[t]],pts[idx[t]].x,pts[idx[t]].y,0.0,0.0], [pts[idx[t+1]],pts[idx[t+1]].x,pts[idx[t+1]].y,0.0,0.0], [pts[idx[t+2]],pts[idx[t+2]].x,pts[idx[t+2]].y,0.0,0.0]], P[3], surface_clips, parking_pending, 0 if b32_off else t_start + ITEM_US, surface_clips_at)
				if not parking_pending.is_empty():
					_drape_v = -1.0
					_poly_tris[tk] = idx
					_poly_surface_clips[tk] = [surface_clips, surface_clips_at]
					return [_polys_emit.bind(pi, idxs, n, t, parking_pending)]
			elif P[0] == "junction":
				_surface_clip_tri(st, [pts[idx[t]],pts[idx[t]].x,pts[idx[t]].y,0.0,0.0], [pts[idx[t+1]],pts[idx[t+1]].x,pts[idx[t+1]].y,0.0,0.0], [pts[idx[t+2]],pts[idx[t+2]].x,pts[idx[t+2]].y,0.0,0.0], P[3], surface_clips)
			else:
				_drape(st, pts[idx[t]], pts[idx[t + 1]], pts[idx[t + 2]], P[3], 12, maxe, P[0] in STREET_KINDS)
			if not b32_off and t + 3 < idx.size() and Time.get_ticks_usec() - t_start > ITEM_US:
				_drape_v = -1.0
				_poly_tris[tk] = idx
				_poly_surface_clips[tk] = [surface_clips, surface_clips_at]
				return [_polys_emit.bind(pi, idxs, n, t + 3)]
		_poly_tris.erase(tk)
		_poly_surface_clips.erase(tk)
		tfrom = 0
		_drape_v = -1.0
		if n + 1 < idxs.size() and Time.get_ticks_usec() - t_start > ITEM_US:
			return [_polys_emit.bind(pi, idxs, n + 1)]
	return []
var _poly_surface_clips := {}  # clipping candidates reused across streaming budget yields
var _poly_tris := {}  # b32: [pass, polygon] -> its triangulation while its emit is split over items

var _drape_v := -1.0
func _drape(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, up: float, depth: int, maxe := DRAPE, grid_fit := false):
	var ab := a.distance_squared_to(b)
	var bc := b.distance_squared_to(c)
	var ca := c.distance_squared_to(a)
	var m := maxf(ab, maxf(bc, ca))
	if depth == 0 or m <= maxe * maxe:
		if _drape_v >= 0.0:  # UV (x, fixed across), UV2 (no markings, 4 m wide): trail.gdshader's plain asphalt tone
			if not _span_geo.is_empty() and _on_span((a + b + c) / 3.0, 3.0):
				return  # a junction patch under a landmark deck's end: the deck carries the trail
			# At the pavilion these patches extended over the concrete
			# path and covered the foot of the stairs. Cut them like the ribbon.
			if SURVIVORS.near_entry((a + b + c) / 3.):
				_trail_clip_bench_tri(st, [a,a.x,_drape_v,0.,4.], [b,b.x,_drape_v,0.,4.], [c,c.x,_drape_v,0.,4.], up, true)
				return
			_tri_terrain_grid(st, [a, a.x, _drape_v, 0.0, 4.0], [b, b.x, _drape_v, 0.0, 4.0], [c, c.x, _drape_v, 0.0, 4.0], up, false, true)  # b36: on the terrain triangles
		elif grid_fit:
			if absf(up-(Y.main_walk+0.004)) < 0.0001:
				_walk_clip_tri(st, [a, a.x, a.y, 0.0, 0.0], [b, b.x, b.y, 0.0, 0.0], [c, c.x, c.y, 0.0, 0.0], up, false)
			else:
				_tri_terrain_grid(st, [a, a.x, a.y, 0.0, 0.0], [b, b.x, b.y, 0.0, 0.0], [c, c.x, c.y, 0.0, 0.0], up, false)
		else:
			_tri(st, [a, a.x, a.y, 0.0, 0.0], [b, b.x, b.y, 0.0, 0.0], [c, c.x, c.y, 0.0, 0.0], up, false)
	elif m == ab:
		_drape(st, a, (a + b) / 2, c, up, depth - 1, maxe, grid_fit); _drape(st, (a + b) / 2, b, c, up, depth - 1, maxe, grid_fit)
	elif m == bc:
		_drape(st, a, b, (b + c) / 2, up, depth - 1, maxe, grid_fit); _drape(st, a, (b + c) / 2, c, up, depth - 1, maxe, grid_fit)
	else:
		_drape(st, a, b, (c + a) / 2, up, depth - 1, maxe, grid_fit); _drape(st, (c + a) / 2, b, c, up, depth - 1, maxe, grid_fit)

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

# b33: S Main's bridge over the Reedy (the same test as the ribbon's "bridge" in _roads): drawn 17 m wide, no planters.
func _main_bridge(r: Dictionary) -> bool:
	if r.get("name", "") not in MAIN:
		return false
	var pts := _clean(r.pts)
	return pts.size() >= 2 and pts[pts.size() / 2].distance_to(landmarks_xz.get("main_street", Vector2.INF)) < MAIN_CORE and _over_river(pts)

# A way crossing the Reedy (any point within 30 m of its line): S Main St's bridge by Falls Park.
var _river_lines := []
var _bridge_ribbon_length := 0.0  # current deferred road line, for tapered OSM bridge approaches
var _bridge_ribbon_active := false
var _bridge_ribbon_ramp := 25.0
var _osm_bridge_lines := []  # [points, half width, cumulative distances, total length]
var _srt_lines_for_clearance: Array = []  # SRT ways used to keep every road overpass rideable
var _osm_bridge_grid := {}  # 32 m cell -> bridge line indices
var _bridge_rail_meshes := {}  # tile -> parapets and piers: SurfaceTool, then mesh arrays or a compressed batch
var _main_bridge_rail_meshes := {}  # South Main only: batched white railings per tile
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

# OSM splits a continuous Church St viaduct into three bridge ways at shared
# nodes. Merge touching same-name bridge segments before ribbons and deck
# profiles are built, so the profile is continuous at those nodes.
func _merge_osm_bridge_roads(roads: Array) -> Array:
	var out := []
	var used := {}
	for i in roads.size():
		if used.has(i): continue
		var base: Dictionary = roads[i]
		if str(base.get("bridge","")) not in ["yes","viaduct","movable","covered"]:
			out.append(base)
			continue
		var line := PackedVector2Array(base.pts.map(_v2))
		used[i] = true
		var changed := true
		while changed:
			changed = false
			for j in roads.size():
				if used.has(j): continue
				var candidate: Dictionary = roads[j]
				if candidate.get("name","") != base.get("name","") or candidate.get("class","") != base.get("class","") or candidate.get("layer",0) != base.get("layer",0) or str(candidate.get("bridge","")) not in ["yes","viaduct","movable","covered"]:
					continue
				var cp := PackedVector2Array(candidate.pts.map(_v2))
				if cp.size() < 2: continue
				if line[-1].distance_to(cp[0]) < 0.35:
					for k in range(1,cp.size()): line.append(cp[k])
				elif line[-1].distance_to(cp[-1]) < 0.35:
					for k in range(cp.size()-2,-1,-1): line.append(cp[k])
				elif line[0].distance_to(cp[-1]) < 0.35:
					var joined := PackedVector2Array()
					for k in range(cp.size()-1): joined.append(cp[k])
					joined.append_array(line); line=joined
				elif line[0].distance_to(cp[0]) < 0.35:
					var joined := PackedVector2Array()
					for k in range(cp.size()-1,0,-1): joined.append(cp[k])
					joined.append_array(line); line=joined
				else:
					continue
				used[j]=true
				changed=true
				break
		var merged := base.duplicate(true)
		merged.pts = Array(line)
		if merged.get("name","") == "South Church Street" and line.size() >= 2:
			var length := 0.0
			for k in line.size()-1: length += line[k].distance_to(line[k+1])
			if length < 60.0: merged["bridge_ramp_m"] = 10.0
		out.append(merged)
	return out

# Keep paint out of _chain_ways' signature. A change of lane count must never
# split a ribbon or add caps. A chain can reverse any constituent OSM way, so
# record the left edge in both orientations. The build cache stores this index.
const ARTERIAL_SECTION := preload("res://world/arterial_section.gd")
var _arterial_paint := {}

static func _paint_key(a: Vector2, b: Vector2) -> Vector4i:
	return Vector4i(roundi(a.x * 10), roundi(a.y * 10), roundi(b.x * 10), roundi(b.y * 10))

func _index_arterial_paint(ways: Dictionary, kind: String, pts: PackedVector2Array, width: float):
	var profile = ways.get(kind.trim_prefix("roads_") + "|" + _pg_key(pts[0], pts[-1]))
	if profile == null: return
	var shared: bool = profile is String and profile == "shared"
	if not shared and profile is not float and profile is not int: return
	var lanes := 3 if shared else int(profile)
	if not shared and profile != lanes: return
	if lanes < 2 or lanes > 4 or width < 0.6 + 2.8 * lanes: return
	_index_lane_codes(kind, pts, 12 if shared else 4 + lanes, 12 if shared else 7 + lanes)

func _index_lane_codes(kind: String, pts: PackedVector2Array, forward: int, backward: int):
	var paint: Dictionary = _arterial_paint.get_or_add(kind, {})
	for i in pts.size() - 1:
		paint[_paint_key(pts[i], pts[i + 1])] = forward
		paint[_paint_key(pts[i + 1], pts[i])] = backward

# Start these few ribbons at the narrow end. UV.x is then the
# distance from the taper, even when the OSM way was reversed.
func _taper_paint(kind: String, line: PackedVector2Array) -> PackedVector2Array:
	var start := line[0] in ARTERIAL_SECTION.TAPER_ENDS
	if not start and line[-1] not in ARTERIAL_SECTION.TAPER_ENDS: return line
	var paint: Dictionary = _arterial_paint.get(kind, {})
	var first := _paint_key(line[0], line[1]) if start else _paint_key(line[-1], line[-2])
	if paint.get(first, 0) not in [15, 17, 25, 27, 35, 37]: return line
	if not start:
		line = line.duplicate()
		line.reverse()
	var u := 0.0
	for i in line.size() - 1:
		var key := _paint_key(line[i], line[i+1])
		paint[key] += 40
		u += line[i].distance_to(line[i+1])
		if u >= ARTERIAL_SECTION.TAPER_M: break
	return line

func _road_net(w: Dictionary):
	_arterial_paint.clear()
	_late_segs.clear()
	var paint_data := ARTERIAL_SECTION.survey()
	var paint_ways: Dictionary = paint_data.get("ways", {})
	var sections: Dictionary = paint_data.get("two_way", {})
	_cw.clear()
	_cw_pages.clear()
	_cw_ids = PackedInt32Array([0])
	_paving_cells.clear()
	_index_main_paving(ANDERSON_VARDRY,ANDERSON_VARDRY,16.0)
	_osm_bridge_lines.clear()
	_osm_bridge_grid.clear()
	_bridge_rail_meshes.clear()
	_main_bridge_rail_meshes.clear()
	_walk_road_pts = PackedVector2Array()
	_walk_road_off = PackedInt32Array([0])
	_walk_road_bounds = PackedFloat32Array()
	_walk_road_grid.clear()
	_walk_road_pages.clear()
	_walk_road_ids = PackedInt32Array([0])
	_walk_cell_memo.clear()
	_peace_road_surfaces.clear()
	_peace_road_surface_grid.clear()
	_walk_junction_clips.clear()
	_bulbout_polys.clear()
	_bulbout_grid.clear()
	_main_walk_clips.clear()
	_tdup.clear()
	road_stats = {}
	sign_stats = {}
	_sig_grid = {}
	for s in w.get("signals", []):
		var sp := _v2(s)
		_sig_grid.get_or_add(_cell(sp), []).append(sp)
	sign_stats.osm_signal_nodes = w.get("signals", []).size()
	_trail_segs = {}
	trail_index(w)
	_srt_lines_for_clearance.clear()
	for si in w.get("srt", []):
		if int(si) >= 0 and int(si) < w.trail.size():
			_srt_lines_for_clearance.append(PackedVector2Array(w.trail[int(si)].map(_v2)))
	_index_ponds(w.get("water",[]))
	_river_lines = w.river.map(func(l): return PackedVector2Array(l.map(_v2)))
	var mst: Vector2 = landmarks_xz.get("main_street", Vector2.ZERO)
	var road_records := _merge_osm_bridge_roads(w.roads)
	var spans: Dictionary = _pg.get("spans", {})
	var fitted := ROAD_SPANS.ribbons(spans)
	var routes := ROAD_SPANS.ribbons(spans, true)
	var ways := []  # [points, half width, kind, marking code, bridge, ramp length, street name]
	for r in road_records:
		if r["class"] == "pedestrian" and r.get("name", "") == "Joseph Vaughn Plaza" and not OS.has_feature("web"):
			continue  # Closed perimeter. Duke supplies the full court, stairs and ramp.
		if r["class"] == "pedestrian" and r.get("name","") == "Poinsett Plaza":
			# Closed perimeter of the courtyard and curved flower bed at 104 S Main.
			continue
		if r["class"] == "pedestrian" and r.get("name","") == "Village of West Greenville Plaza":
			# This closed way encloses the pedestrian court. PENDLETON lays
			# the full surface, with entrances at Perry and Pendleton.
			continue
		if r["class"]=="pedestrian" and r.get("name","")=="NOMA Square":
			# The polygon is now filled to meet the Hyatt and Main Street
			# walks. Its perimeter is neither a road nor a parking lane.
			road_stats.noma_perimeter_replaced=true
			continue
		if r["class"] == "pedestrian" and r.get("name", "") == SURVIVORS.LEAP_NAME:
			# The closed way is the edge of the timber platform. As a 4 m road
			# it draped over the bank. SURVIVORS.install lays the deck. Keep
			# its clearance in the index: the seeded planting reads it.
			_index_line(_clean(r.pts), 3.)
			road_stats.leap_perimeter_replaced = int(road_stats.get("leap_perimeter_replaced", 0)) + 1
			continue
		if r["class"] == "pedestrian" and r.get("name", "") == "Court Plaza":
			# This closed OSM perimeter is the plaza outline, not a 4 m road.
			# Its at-grade ribbon and fans duplicate the clipped brick polygon
			# and otherwise extend into Main Street parking at road elevation.
			road_stats.court_plaza_perimeter_replaced = int(road_stats.get("court_plaza_perimeter_replaced",0))+1
			continue
		if ways.size() % 1500 == 0:
			loading_tick()
		if not ROAD_W.has(r["class"]):
			continue
		var pts := _clean(r.pts)
		if pts.size() < 2:
			continue
		if r["class"] == "pedestrian" and r.get("name", "") == "Paul B. Ellis, III Overlook":
			var inside_falls := true
			for p: Vector2 in pts:
				if not _in_falls(p):
					inside_falls = false
					break
			if inside_falls:
				# OSM way 560583247 is an at-grade stone viewpoint on the Falls
				# core. Its DEM-height City ribbon floats several metres over the
				# authored bank; FallsDistrict supplies the terrace and approach.
				road_stats.city_overlook_replaced = int(road_stats.get("city_overlook_replaced", 0)) + 1
				continue
		if r["class"] in ["pedestrian", "cycleway"] and _trail_dup(pts, w.trail):
			road_stats.paths_on_trail = road_stats.get("paths_on_trail", 0) + 1
			continue  # the trail again (OSM double-mapping): the trail ribbon is the path
		var mh := _main_hw(r, pts)
		# the Main St bridge over the Reedy keeps the street's width and walks, as a plain two-way road (no stalls)
		var on_main: bool = r.get("name", "") in MAIN
		var bridge: bool = mh == 0.0 and on_main and pts[pts.size() / 2].distance_to(mst) < MAIN_CORE and _over_river(pts)
		# "width_m": a way whose class width is wrong for it (b33: Furman College Way, a 5 m closed-to-car lane drawn as a cycleway)
		var hw: float = mh if mh > 0.0 else (8.5 if bridge else float(r.get("width_m", ROAD_W[r["class"]])) / 2.0)
		var pg_key := _pg_key(r.pts[0], r.pts[r.pts.size() - 1]) if not _pg.is_empty() else ""
		if pg_key == ROAD_SPANS.HILLSIDE_BIKE and spans.has(ROAD_SPANS.HILLSIDE):
			continue  # the lane is painted on the bridge, never draped over I-385
		var original_pts := pts
		if fitted.has(pg_key):
			pts = _clean(fitted[pg_key])
			if pts.size() < 2: continue
		if mh == 0.0 and not bridge and _pg.get("road_hw", {}).has(pg_key):
			hw = minf(hw, float(_pg.road_hw[pg_key]))  # a dual carriageway: this way's half width, so the two abut (path_grade.py)
		var down: bool = pts[pts.size() / 2].distance_to(mst) < DOWNTOWN_R and not r["class"] in ["pedestrian", "cycleway"]
		var kind: String = "main_st" if mh > 0.0 else ("roads_primary" if bridge else "roads_" + r["class"])
		var unity_profile := UNITY_TRAIL_BRIDGES.road_profile(r.get("name",""), pts)
		var cleveland_profile := CLEVELAND_CROSSINGS.road_profile(r.get("name",""), pts)
		var reedy_road_profile := REEDY_ROAD_BRIDGES.road_profile(r.get("name",""), pts)
		if pts.size() < 2: continue
		var osm_bridge: bool = pg_key in I85_SPANS or _pg.get("spans", {}).has(pg_key) or not unity_profile.is_empty() or not cleveland_profile.is_empty() or not reedy_road_profile.is_empty() or str(r.get("bridge", "")) in ["yes", "viaduct", "movable", "covered"]
		var bridge_ramp: float = float(r.get("bridge_ramp_m",25.0))
		var marking := -1.0 if osm_bridge else (2.0 if down or mh > 0.0 else 1.0)
		if CHURCH.divided(r.get("name",""),pts):
			if not _pg.is_empty(): CHURCH.join_approaches(pts,osm_bridge)
			hw = CHURCH.HALF_WIDTH
			marking = CHURCH.DECK_MARKS if osm_bridge else CHURCH.MARKS
		var section: Array = []
		if marking == 1.0 and not on_main and kind in ["roads_motorway", "roads_trunk", "roads_primary", "roads_secondary"]:
			section = ARTERIAL_SECTION.find(sections, r, pts)
			if _pg.get("road_hw", {}).has(pg_key): section = []
			if not section.is_empty():
				hw = section[3] * 0.5
				_index_lane_codes(kind, pts, ARTERIAL_SECTION.marking(section, false), ARTERIAL_SECTION.marking(section, true))
			else:
				_index_arterial_paint(paint_ways, kind, pts, hw * 2.0)
		ways.append([pts, hw, kind, marking, bridge, bridge_ramp, r.get("name", "")])
		if not section.is_empty(): ways[-1].append(section) # temporary lane counts for wire signals
		if bridge and r.get("name", "") == "South Main Street":
			_main_bridge_rail_add(pts, hw)
		if osm_bridge:
			var bridge_deck_width: float = maxf(hw * 2.0, float(r.get("bridge_deck_width_m", 0.0)))
			var pgb = unity_profile if not unity_profile.is_empty() else (cleveland_profile if not cleveland_profile.is_empty() else (reedy_road_profile if not reedy_road_profile.is_empty() else _pg.get("bridges", {}).get(pg_key)))  # the baked deck profile, piers and half width, else the legacy deck
			if pg_key in I85_SPANS:
				pgb = _i85_profile(pts, hw)
			elif _pg.get("spans", {}).has(pg_key):
				pgb = _pg.spans[pg_key]
			if pgb is Dictionary:
				if CHURCH.matches(pts[0]):
					pgb = CHURCH.approach(pgb,pts[0],terrain)
				elif r.get("name", "") == "South Church Street" and float(pgb.get("len", 0.0)) > 300.0:
					pgb = _church_viaduct_profile(pgb)
					ways[ways.size() - 1][3] = -2.0  # profiled viaduct + four-lane paint
				hw = float(pgb.hw)
				bridge_deck_width = maxf(hw * 2.0, float(r.get("bridge_deck_width_m", 0.0)))
				ways[ways.size() - 1][1] = hw
			_osm_bridge_add(pts, hw, bridge_deck_width * 0.5, bridge_ramp, pgb, pg_key if spans.has(pg_key) else "")
			if not unity_profile.is_empty(): UNITY_TRAIL_BRIDGES.support_approaches(self,pts,unity_profile)
			if not cleveland_profile.is_empty(): CLEVELAND_CROSSINGS.support_approaches(self,pts,cleveland_profile)
			if not reedy_road_profile.is_empty(): REEDY_ROAD_BRIDGES.support_approaches(self,pts,reedy_road_profile)
			road_stats.osm_bridge_ways = int(road_stats.get("osm_bridge_ways", 0)) + 1
		road_stats.main_bridge = road_stats.get("main_bridge", 0) + int(bridge)
		_index_line(pts, maxf(3.0, hw + 1.0))
		for i in pts.size() - 1:
			_cw_add(pts[i], pts[i + 1], hw, kind)
			# Long ways can straddle the downtown boundary beyond the parking bands.
			if on_main: _index_main_paving(pts[i],pts[i+1])
			# The offline tree survey only cleared the original road.
			var moved := routes.has(pg_key) and (pts[i] not in original_pts or pts[i + 1] not in original_pts)
			if moved or not section.is_empty() or r.has("width_m"):
				_late_way_add(pts[i], pts[i + 1], hw)
	if not OS.has_feature("web"):
		LITTLE_CREEK.build(self)
		REEDY_ROAD_BRIDGES.build_srt_creek(self)
	for bridge_tile: Vector2i in _bridge_rail_meshes:
		_defer(bridge_tile, _bridge_structure_emit.bind(bridge_tile))
	for bridge_tile: Vector2i in _main_bridge_rail_meshes:
		_defer(bridge_tile, _main_bridge_rail_emit.bind(bridge_tile))
	var by := {}  # kind -> [lines, widths, codes, bridge ramps]
	var chained := _chain_ways(ways)  # b47: one ribbon per run of ways (no end caps overlapping at every OSM way joint)
	_butt_ends_find(chained)
	for id: String in spans:
		if not fitted.has(id): continue
		for p in [fitted[id][0], fitted[id][-1]]: _butt_ends[_butt_key(_v2(p))] = "*junction"
	# The level slabs meet their roads squarely. A round cap on the
	# adjoining draped road curls down the bank under each bridge.
	for end: Vector2 in [UNITY_TRAIL_BRIDGES.WILLARD_A, UNITY_TRAIL_BRIDGES.WILLARD_B,
			UNITY_TRAIL_BRIDGES.HUDSON_A, UNITY_TRAIL_BRIDGES.HUDSON_B,
			CLEVELAND_CROSSINGS.CPD_A, CLEVELAND_CROSSINGS.CPD_B,
			Vector2(3341.8, 4928.9), Vector2(3341., 4911.8)] + REEDY_ROAD_BRIDGES.butt_ends():
		_butt_ends[_butt_key(end)] = "*junction"
	# A slight change of bearing leaves an outside wedge at each joint.
	# Keep only the draped road's lowered fan on the level abutment.
	for end: Vector2 in [Vector2(3408., 4914.8), Vector2(3407.8, 4898.8)]:
		_butt_ends[_butt_key(end)] = "roads_motorway"
	for e in chained:
		var g: Array = by.get_or_add(e[2], [[], [], [], []])
		g[0].append(_taper_paint(e[2], e[0])); g[1].append(e[1] * 2.0); g[2].append(e[3]); g[3].append(e[5])
	for k in by:  # Falls Park: its glb has the paths
		# b47 (Bennett: "texture glitching on the parking spaces by NOMA Square (concrete and asphalt clipping)"): OSM
		# plaza perimeters / footways drawn as pedestrian ribbons overlapped carriageways (NOMA Square's runs 3-7 m off
		# N Main's centre, over its parking band) at the same height, in the same mesh: z-fighting. Pedestrian ribbons
		# sit PED_RIBBON_DROP under the roads, so wherever the two overlap the carriageway (stalls, lanes) wins.
		# b47 GEOMETRY: Main St's carriageway sits MAIN_ST_LIFT over the other streets, so where a side street's ribbon runs
		# into it (every junction mouth) Main's parking band / stall paint wins instead of z-fighting the side street's.
		var up: float = Y.roads - (PED_RIBBON_DROP if k == "roads_pedestrian" else 0.0) + (MAIN_ST_LIFT if k == "main_st" else 0.0)
		_ribbons(k, by[k][0], by[k][1], up, COL.road, true, 0.0, by[k][2], by[k][3])
	var mw := [[], [], [], []]  # Main St walks: lines, widths, shifts, codes (curb side)
	for e in _chain_ways(ways.filter(func(e): return e[2] == "main_st" or e[4]), true):
		var sw := 9.0 if e[1] > 7.0 else 3.5
		for sd in [1.0, -1.0]:
			mw[0].append(e[0]); mw[1].append(sw); mw[2].append(sd * (e[1] + sw / 2.0)); mw[3].append(3.0 if sd > 0.0 else 4.0)
		for i in e[0].size() - 1:
			_cw_add(e[0][i], e[0][i + 1], e[1] + sw + 0.3, "zone")
	_ribbons("main_walk", mw[0], mw[1], Y.main_walk, COL.road, true, mw[2], mw[3])
	# Every walk is 1.5 m wide. Where the county's and the city's copy of one lie closer than that, they make one broad band;
	# where they lie farther apart, deck_clean.gd has taken one of them out (data/walk_twins.json).
	var sw_lines := []
	for sl: Array in w.get("sidewalks", []):
		if nb_profile(_nb_at(_v2(sl[0]))).get("sidewalks", "one") == "none":
			continue
		if _s_main_arch_crossing_walk(sl):
			road_stats.arch_walks_dropped = int(road_stats.get("arch_walks_dropped", 0)) + 1
			continue  # b36: a park walk mapped through S Main's old fill: under the arch the Falls Park paths are the walks
		sw_lines.append(sl)
	sw_lines = ROAD_SPANS.fit_walks(sw_lines, w.roads, spans)
	var sw_w := []
	sw_w.resize(sw_lines.size())
	sw_w.fill(1.5)
	var sw_runs := _off_main_walk(_off_trail(_round_walks(sw_lines), w.trail, 3.4, sw_w))
	_ribbons("sidewalk", sw_runs, _off_trail_w, Y.sidewalk, COL.road, true)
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
# b39: _trail_segs is in BC_SKIP, so a boot from the launch cache had it empty when FallsDistrict built after the cached
# span: the bench walls and slab rails that open where a walk meets the SRT closed across the trail (ledges and walls a
# fresh / headless build never showed). FallsDistrict.configure calls this; it rebuilds the index when it is empty.
func trail_index(w = null):
	if not _trail_segs.is_empty():
		return
	if w == null:
		w = world_json if not world_json.is_empty() else JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	for l in w.trail:
		for i in l.size() - 1:
			var a := _v2(l[i])
			var b := _v2(l[i + 1])
			var lo := _cell(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * 3.0)
			var hi := _cell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * 3.0)
			for x in range(lo.x, hi.x + 1):
				for y in range(lo.y, hi.y + 1):
					_trail_segs.get_or_add(Vector2i(x, y), []).append([a, b])
var sign_stats := {}       # check_world: signal junctions by source, stop-sign junctions, props dropped off the trail
var _ways := []            # _road_net's ways, until _kerb_props has run
var _works := []           # construction footprints, until _kerb_props has run
var _jgrid := {}           # 32 m cell -> junction points (hydrant spacing)
var street_props := {}     # check_world: placements per prop id
const STREET_NAMES = preload("res://world/street_names.gd")
const WIRE_SIGNALS = preload("res://world/arterial_signals.gd")
const TR_SIGNALS = preload("res://world/tr_signals.gd")
var _wire_signals := {} # tile -> cable spans, corner supports and lane positions
var _street_blades := {} # tile -> positions and the two signed road axes
var _main_signal_specs := {} # tile -> [transform, cross street, junction]
var _main_signal_mesh: ArrayMesh

func _junction_props(p: Vector2, arms: Array, ways: Array, downtown: bool, covered := false):
	var drive := arms.filter(func(a): return not a[5] in ["roads_pedestrian", "roads_cycleway"])
	if drive.size() < 3:
		return
	_jgrid.get_or_add(_cell(p), []).append(p)
	var major := drive.filter(func(a): return a[5] in SIGNAL_KINDS).size()
	var art_arms := drive.filter(func(a): return a[5] in ARTERIAL_KINDS)
	var arterial := art_arms.size()
	# two arterials meet: 3+ arterial arms, or 2 that are not one road running straight through (a side street's T)
	var art_x: bool = arterial >= 3 or (arterial == 2 and art_arms[0][3].dot(art_arms[1][3]) > -0.7)
	var needs_blades := [not drive.any(func(a): return a[5] == "main_st")]
	var tr_main_junc: bool = not downtown and drive.any(func(a): return a[5] == "main_st")
	var place := func(id: String, a: Array, along: float, side_in: float, box: Vector3):
		var at: Array = _walk_pts(ways[a[0]][0], a[1], a[2], along)
		var q: Vector2 = at[0] + at[1].orthogonal() * (a[4] + side_in)  # right of the traffic driving in (GEO.right)
		if _in_falls(q) or _in_keep(q) or _on_street(q):
			return
		if _on_trail(q):
			sign_stats.off_trail = sign_stats.get("off_trail", 0) + 1
			return
		if id == "traffic_signal" and (a[5] == "main_st" or (tr_main_junc and a[5] in ["roads_primary", "roads_secondary", "roads_tertiary"])):
			var cross_road := STREET_NAMES.crossing(a, drive, ways)
			var road: String = ways[a[0]][6] if cross_road.is_empty() else cross_road[0]
			_main_signal_add(q, at[1], STREET_NAMES.label(road), p, "" if downtown else "tr")
		else:
			# Both imported sign faces point down local -X. Keep -Z for
			# the generated Main Street lights and the upright post collider.
			var pose := _facing_xf(q, at[1])
			_prop(id, pose, box)
			pose.basis *= Basis(Vector3.UP,-PI/2.)
			props[id][-1] = pose
			# Reuse one existing post per intersection. Anchor to the top
			# of its imported head without introducing a second obstacle.
			if needs_blades[0] and ways[a[0]][6] != "":
				var cross_road := STREET_NAMES.crossing(a, drive, ways)
				if not cross_road.is_empty():
					var cap := Vector3(-.14, 2.395, 0) if id == "stop_sign" else Vector3(-.20, 4.445, 0)
					var center: Vector3 = pose * cap + Vector3.UP * STREET_NAMES.HEIGHT * .5
					_street_blades.get_or_add(_tkey(q), []).append([center, cross_road[0], cross_road[1], ways[a[0]][6], a[3]])
					sign_stats.signed_corners = sign_stats.get("signed_corners", 0) + 1
					needs_blades[0] = false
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
		if covered: return
		if src == "osm" and not downtown and not tr_main_junc:
			var site := WIRE_SIGNALS.plan(self, p, drive, ways)
			if not site.is_empty():
				_wire_signal_add(site)
				return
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

func _wire_signal_add(site: Dictionary):
	_wire_signals.get_or_add(_tkey(site.junction), []).append(site)
	for foot: Vector3 in site.posts:
		var pole := BoxShape3D.new()
		pole.size = Vector3(.34, site.level - foot.y, .34)
		_collide(pole, Transform3D(Basis(), foot + Vector3.UP*pole.size.y*.5))
	sign_stats.cable_crossings = sign_stats.get("cable_crossings", 0) + 1

func _wire_signals_emit(k: Vector2i):
	WIRE_SIGNALS.emit(_wire_signals[k], _tile(k), minf(RANGE.props, 275.0))

func _street_blades_emit(k: Vector2i):
	var signs := STREET_NAMES.batch(_street_blades[k], minf(RANGE.props, 145.0))
	if signs: _tile(k).add_child(signs)

# Main Street approaches share a mast assembly. Only the mast blocks travel.
func _main_signal_add(q: Vector2, facing: Vector2, label: String, junction: Vector2, style := ""):
	var xf := _facing_xf(q, facing)
	var cell := _tkey(q)
	_main_signal_specs.get_or_add(cell, []).append([xf, label, junction] if style == "" else [xf, label, junction, style])
	var pole := BoxShape3D.new()
	pole.size = Vector3(0.28, 4.8, 0.28)
	_collide(pole, xf * Transform3D(Basis(), Vector3(0.0, 2.4, 0.0)))

func _main_signal_box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color):
	var h := size * 0.5
	var v := [Vector3(-h.x,-h.y,-h.z), Vector3(h.x,-h.y,-h.z), Vector3(h.x,h.y,-h.z), Vector3(-h.x,h.y,-h.z),
		Vector3(-h.x,-h.y,h.z), Vector3(h.x,-h.y,h.z), Vector3(h.x,h.y,h.z), Vector3(-h.x,h.y,h.z)]
	var faces := [[0,3,2,1], [4,5,6,7], [0,4,7,3], [1,2,6,5], [0,1,5,4], [3,7,6,2]]
	for face in faces:
		for i in [face[0], face[1], face[2], face[0], face[2], face[3]]:
			st.set_color(color)
			st.add_vertex(center + v[i])

func _main_signal_tube(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, color: Color):
	var d := (b-a).normalized()
	var u := Vector3(0,0,1)
	var v := d.cross(u).normalized()
	for i in 8:
		var n0 := u*cos(TAU*i/8.0)+v*sin(TAU*i/8.0)
		var n1 := u*cos(TAU*(i+1)/8.0)+v*sin(TAU*(i+1)/8.0)
		for q in [a+n0*radius,b+n0*radius,b+n1*radius,a+n0*radius,b+n1*radius,a+n1*radius]:
			st.set_color(color)
			st.add_vertex(q)

# Local +X is across the carriageway (_facing_xf: -Z faces the oncoming traffic, +X is the left of the traffic the head
# serves), so the arm, board and head sit at +X; before build 3 they were at -X, over the sidewalk.
func _main_signal_get_mesh() -> ArrayMesh:
	if _main_signal_mesh != null:
		return _main_signal_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color("#202629")
	var dark := Color("#151b1d")
	_main_signal_box(st, Vector3(0,3.4,0), Vector3(.20,6.8,.20), steel)
	# Greenville's rounded closed loop encloses the street board and signal.
	var outline := []
	for corner in [[Vector2(.35,4.3),PI],[Vector2(5.3,4.3),PI*1.5],[Vector2(5.3,4.8),0.0],[Vector2(.35,4.8),PI*.5]]:
		for step in 9:
			var angle: float = float(corner[1])+PI*.5*step/8.0
			outline.append(Vector3(corner[0].x+cos(angle)*.3,corner[0].y+sin(angle)*.3,0))
	for i in outline.size(): _main_signal_tube(st,outline[i],outline[(i+1)%outline.size()],.07,steel)
	# Clamp the two inset panels to the steel loop.
	for x in [.57, 3.55, 4.70]:
		_main_signal_box(st, Vector3(x,4.55,0), Vector3(.075,1.04,.08), steel)
	_main_signal_box(st,Vector3(2.05,4.55,0),Vector3(3.5,.78,.09),dark)
	# Coffee and McBee have horizontal heads. Local +X is on the viewer's
	# left. The signals are decorative, so leave just the green lens lit.
	_main_signal_box(st,Vector3(4.70,4.55,0),Vector3(1.44,.53,.32),dark)
	for lamp in [[5.16,"#742D25"],[4.70,"#725021"],[4.24,"#42F6AB"]]:
		var center := Vector3(lamp[0], 4.55, -.225)
		for i in 12:
			var a := TAU*i/12.0
			var b := TAU*(i+1)/12.0
			var u := Vector3(cos(a),sin(a),0)
			var v := Vector3(cos(b),sin(b),0)
			for pos in [u*.21+Vector3.BACK*.07,v*.21+Vector3.BACK*.07,v*.166,u*.21+Vector3.BACK*.07,v*.166,u*.166]:
				st.set_color(steel)
				st.add_vertex(center + pos)
			for pos in [Vector3.ZERO, u*.166, v*.166]:
				st.set_color(Color(lamp[1]))
				st.add_vertex(center + pos)
	st.generate_normals()
	_main_signal_mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.8
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_main_signal_mesh.surface_set_material(0, mat)
	return _main_signal_mesh

func _main_signal_emit(k: Vector2i):
	var mesh := _main_signal_get_mesh()
	var far := RANGE.props * (0.6 if density < 1.0 else 1.0)
	for spec: Array in _main_signal_specs.get(k, []):
		if spec.size() >= 4 and spec[3] == "tr":
			_tile(k).add_child(TR_SIGNALS.emit(spec, far))
			continue
		var root_node := Node3D.new()
		root_node.name = "main_st_loop_signal"
		root_node.transform = spec[0]
		var visual := MeshInstance3D.new()
		visual.mesh = mesh
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.visibility_range_end = far
		root_node.add_child(visual)
		for face: float in [-1.0, 1.0]:  # not one and its duplicate(): copying a visible node waits for the drawing thread
			var label := Label3D.new()
			label.text = spec[1]
			label.position = Vector3(2.05,4.55,.075 * face)
			label.rotation.y = PI if face < 0.0 else 0.0
			label.double_sided = false
			label.font = preload("res://world/landmark_signs.gd").font()
			label.font_size = 32
			var width := label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
			label.pixel_size = minf(0.015, 3.18 / maxf(width, 1.0))
			label.modulate = Color("f4cb7b")
			label.outline_size = 0
			label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
			label.no_depth_test = false
			label.visibility_range_end = far
			root_node.add_child(label)
		_tile(k).add_child(root_node)

# --- parked cars (build 3, vehicles and street furniture: Bennett "add parked cars to almost all of the parking spots on
# Main Street") -----------------------------------------------------------------------------------------------------------
# Main St's 60 degree angled stalls (road.gdshader mode 4: 3.12 m apart along the street, the band from 3.57 m to hw - 0.35
# off the centre line; parallel stalls 6.7 m apart on Travelers Rest's 13 m Main St) filled to ~90% (gaps at junction
# mouths and random empty stalls), plus light fill (~35%) of the surface lots in data/parking_lots.json (county parking
# polygons, tools/build_parking.py) within DOWNTOWN_R. Low-poly lofted cars (crowd/traffic.gd car_mesh), one MultiMesh per
# 64 m cell and body kind, painted by instance colour, no shadows, drawn to 220 m; each has one box collider (streamed with
# its tile like every prop). The data lives in _parked (cell -> kind -> [transforms, colours]) so the build cache holds it.
const TRAFFIC_CARS = preload("res://crowd/traffic.gd")
const PARKED_R := 220.0
const PARKED_CELL := 64.0
const STALL_ALONG := 3.12       # road.gdshader's angled stall pitch along Main St
const PARKED_JUNCTION := 14.5   # m of Main St kept clear each side of a junction (crosswalk, curb extension: reach + 3 + 5.5)
const PARKED_MAIN_FILL := 0.96
const PARKED_LOT_FILL := 0.35
const PARKED_LOT_CAP := 900
var _parked := {}          # Vector2i(tile) -> {Vector2i(64 m cell) -> {kind: [transforms, colours]}}
var parked_stats := {}     # check_world: cars on Main St, in lots
var _parked_obb := {}  # parked cars: cell -> [[xz, forward, scale xz]], for an exact footprint overlap test
var _parked_pos := {}      # 3 m cell -> [xz] of the cars placed (no two stalls of joined ways overlap)

func _hash01(a: int, b: int, c := 0) -> float:  # deterministic per-place chance (no shared rng: build order must not matter)
	return float(hash(Vector3i(a, b, c)) & 0xffffff) / float(0xffffff)

# SAT test of two parked-car footprints ([xz, forward, scale xz]; 1.9 x 4.6 m at scale 1), a little stricter than tools/check_main_signals.gd
func _car_boxes_overlap(a: Array, b: Array) -> bool:
	var d: Vector2 = b[0] - a[0]
	for c in [a, b]:
		for ax: Vector2 in [c[1], Vector2(-c[1].y, c[1].x)]:
			var r := 0.0
			for k in [a, b]:
				var rt := Vector2(-k[1].y, k[1].x)
				r += absf(ax.dot(rt)) * 0.95 * k[2].x + absf(ax.dot(k[1])) * 2.3 * k[2].y
			if absf(d.dot(ax)) >= r + 0.03:
				return false
	return true

# b40 HERO: Court Square's brick plaza (_in_court_square: no parked cars since b39) stood empty; in life it is a lunch
# spot with café tables, benches and planters. Tables down the west half, benches along the east edge, planters at the
# corners, in the plaza frame (lx across, ly along Main St). Props only; diners come from the crowd.
const COURT_SQUARE_DRESS := true
func _court_square_dress():
	if not COURT_SQUARE_DRESS or not _has("res://assets/v2/props/patio_table_set.glb"):
		return
	var c := Vector2(100.0, -350.0)
	var ax := Vector2(-0.379, 0.926)
	var ay := Vector2(0.926, 0.379)
	var at := func(lx: float, ly: float) -> Vector2: return c + ax * lx + ay * ly
	for ly in [-12.0, -4.0, 4.0, 12.0]:
		var q: Vector2 = at.call(11.2, ly)
		if absf((q - Vector2(107.5, -350.2)).dot(Vector2(0.9366, 0.3503))) < 9.5:
			continue  # b47: ly 4 / 12 stood in S Main's carriageway (its parking band, now the brick roadway)
		if _free_spot(q, false):
			_prop("bench", _facing_xf(q, -ax), Vector3(1.95, 1.13, 0.8))
	if _has("res://assets/v2/props/sidewalk_planter.glb"):
		for k in [[-12.5, -15.5], [12.5, -15.5], [-12.5, 16.5], [12.5, 16.5], [0.0, -15.5], [0.0, 16.5]]:
			var q: Vector2 = at.call(k[0], k[1])
			if _free_spot(q, false):
				_prop("sidewalk_planter", _facing_xf(q, ay), Vector3(1.1, 0.75, 0.6))

# b39: Court Square's brick plaza (road.gdshader mode 6, no stalls drawn there since b37) held parked cars on the pavers
func _in_court_square(q: Vector2) -> bool:
	var d := q - Vector2(100.0, -350.0)
	var lx := d.dot(Vector2(-0.379, 0.926))
	var ly := d.dot(Vector2(0.926, 0.379))
	if absf(lx) < 13.5 and ly > -17.0 and ly < 18.0:
		return true
	# b47: S Main's brick carriageway (road.gdshader court_road, no stalls painted): no bays along it either
	var c := q - Vector2(107.5, -350.2)
	return absf(c.dot(Vector2(-0.3503, 0.9366))) < 30.0 and absf(c.dot(Vector2(0.9366, 0.3503))) < 9.0

func _parked_add(q: Vector2, nose: Vector2, kind: String, paint: Color, sc: Vector3, min_d := 2.4) -> bool:
	if (GREEN.BOUNDS.has_point(q) and GREEN.lift(q,2.61)>0.) or _in_court_square(q) or _near_market(q,4.84) or _near_kitchen(q,5.98):
		return false
	var pc := Vector2i(floori(q.x / 3.0), floori(q.y / 3.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for o: Vector2 in _parked_pos.get(pc + Vector2i(dx, dz), []):
				if o.distance_to(q) < min_d:
					return false
	var fw := nose.normalized() if nose.length() > 0.001 else Vector2.DOWN
	var me := [q, fw, Vector2(sc.x, sc.z)]
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for o: Array in _parked_obb.get(pc + Vector2i(dx, dz), []):
				if _car_boxes_overlap(me, o):
					return false
	_parked_obb.get_or_add(pc, []).append(me)
	_parked_pos.get_or_add(pc, []).append(q)
	var xf := _facing_xf(q, nose)
	xf.basis = xf.basis.scaled(sc)
	var tk := _tkey(q)
	var cell := Vector2i(floori(q.x / PARKED_CELL), floori(q.y / PARKED_CELL))
	if not _parked.has(tk):
		_defer(tk, _parked_emit.bind(tk))
	var g: Array = _parked.get_or_add(tk, {}).get_or_add(cell, {}).get_or_add(kind, [[], []])
	g[0].append(xf)
	g[1].append(paint)
	# collider: own data (not _collide) so a street closure can disable it: [box size, transform, ...] per tile
	if not _parked_col.has(tk):
		_parked_col[tk] = []
		_defer(tk, _parked_col_emit.bind(tk))
	var bounds: Vector3 = TRAFFIC_CARS.contact_bounds({"model":PARKED_NEAR_MODEL.get(kind,"sedan")})
	# Scale the size once and keep physics orthonormal. Full model bumpers,
	# mirrors and height must agree with the near visual, including pickups.
	_parked_col[tk].append(Vector3(bounds.x*2*sc.x,bounds.y*sc.y,bounds.z*2*sc.z))
	_parked_col[tk].append(Transform3D(xf.basis.orthonormalized(),xf*Vector3(0,bounds.y*.5,0)))
	return true

# Street closure (Events.closure_changed, festivals): bays inside a closed street are empty while it lasts. The car's
# MultiMesh instance is scaled to nothing and its collider disabled (_parked_apply, on the signal, over the built tiles);
# tiles built during a closure start that way (_parked_emit, _parked_col_emit). The data is untouched, so reopening refills.
const PARKED_CLOSE_M := 11.0   # m from a closed street's centre line (bay depth: an angled stall's car ends ~8.5 m out)
var _parked_col := {}          # Vector2i(tile) -> [Vector3 box size, Transform3D, ...] parked-car colliders

func _parked_events() -> Node:
	var ml := Engine.get_main_loop()
	return (ml as SceneTree).root.get_node_or_null("Events") if ml is SceneTree else null

func _parked_shut(q: Vector2) -> bool:
	if district_hidden("cars", q) or district_hidden("roads", q): return true  # b36: the Conference District site (set_district_cleared)
	var ev := _parked_events()
	return ev != null and "closed" in ev and not ev.closed.is_empty() and ev.is_road_closed(q, PARKED_CLOSE_M)

func _parked_hook():
	var ev := _parked_events()
	if ev != null and ev.has_signal("closure_changed") and not ev.closure_changed.is_connected(_parked_apply):
		ev.closure_changed.connect(_parked_apply)

func _parked_apply(_paths := []):
	for tk: Vector2i in _parked:
		var standing = tiles.get(tk)
		if not is_instance_valid(standing):
			continue
		var tile: Node3D = standing
		for cell: Vector2i in _parked[tk]:
			for kind: String in _parked[tk][cell]:
				var mi := tile.get_node_or_null("parked_%s_%d_%d" % [kind, cell.x, cell.y]) as MultiMeshInstance3D
				if mi == null:
					continue
				var g: Array = _parked[tk][cell][kind]
				var shut := PackedInt32Array()  # meta: the emptied stalls (the headless dummy renderer cannot read a MultiMesh back)
				for i in g[0].size():
					var xf: Transform3D = g[0][i]
					var closed_bay := _parked_shut(Vector2(xf.origin.x, xf.origin.z))
					mi.multimesh.set_instance_transform(i, _parked_hidden(xf) if closed_bay else xf)
					if closed_bay: shut.append(i)
				mi.set_meta("parked_shut", shut)
				var ni := mi.get_node_or_null("near") as MultiMeshInstance3D  # b39: the near LOD1 cars follow
				if ni:
					for i in g[0].size():
						var nxf: Transform3D = g[0][i]
						ni.multimesh.set_instance_transform(i, _parked_hidden(nxf) if shut.has(i) else nxf)
		var body = tile_bodies.get(tk)
		if is_instance_valid(body):
			for cs in body.get_children():
				if cs.has_meta("parked"):
					cs.disabled = _parked_shut(Vector2(cs.transform.origin.x, cs.transform.origin.z))

# --- b36: the Conference District site (game/district/*, DISTRICT agent) ----------------------------------------------
# set_district_cleared(ring, cleared, parts): hides (cleared = true) or shows again what the world built inside a world-xz
# polygon, per part: "cars" (parked cars + their colliders, as a festival closure does), "lamps" (street lamp posts, their
# heads, colliders and pool lights), "buildings" (OSM footprint boxes, storefront / house modules, porch lights and their
# colliders: triangles / instances whose centre lies inside). The state is kept per part and re-applied to every tile
# that streams in later (_finish_tile, _parked_emit / _parked_col_emit). Call it on world ready and again on any change;
# also reachable through the group "district_site_host". district_cars_in(ring): the parked-car transforms inside.
# b36: OSM footprints that are not buildings in the game, by centroid (the shipped buildings.bin keeps no way ids):
# way 308301735 is the TD Stage's canopy in RiverPlace (drawn as a yellow "hub" box), replaced by game/world/td_stage.gd.
const OSM_REMOVED := [
	Vector2(-114.6,95.9), # 615 S Main, including the cottage's balcony
	# The bistro, its awning and rear service wing form one building.
	Vector2(-39.,52.1),Vector2(-40.622,51.011),Vector2(-44.2,48.386),
	Vector2(-52.2,47.705),Vector2(-54.2,40.3),
	Vector2(-2925.3,-8390.6), # SRB1 1286 occupies the Poinsett Highway lanes at Crestview Dr. No building in county aerials.
	Vector2(-82.1, -177.9),
	Vector2(-251.3, 850.1),  # Logan picnic roof, replaced with the whole park
	Vector2(-1899.7, -2706.5),  # Café warehouse, the imported shell bisected the patio
]
const HOME_LOT_R := 14.0  # m: the cottage's yard kept clear of trees / props (HOME, b36)
const DISTRICT_PARTS := ["cars", "lamps", "buildings", "roads", "lots"]
# "lots": the parking asphalt itself, once park and plaza lie on that ground. It is a little lower than they are, but
# divided into other triangles, so where the ground slopes its dark corners came up through grass and paving.
# "roads" (the official site plan absorbs Webster St between Falls St and Calvin St, and Calvin St south of Webster to
# ~(268, 40)): ribbons, walks + kerbs and their colliders, crosswalk paint, street-parking bays, lamps and traffic lanes of
# those stretches. Its polygons are 9 m buffers of the two streets' centre lines (world.json), trimmed DISTRICT_JUNCTION_M
# short of the Falls St and Calvin St junctions so those junctions stay whole (traffic dead-ends there).
const DISTRICT_ROAD_HW := 9.0
const DISTRICT_JUNCTION_M := 11.0
const DISTRICT_CALVIN_END := Vector2(272.0, 40.0)
var _district_rings := {}  # part -> Array[PackedVector2Array]
var _district_box := {}    # part -> Rect2 (union of its rings)

func set_district_cleared(ring: PackedVector2Array, cleared: bool, parts: Array = DISTRICT_PARTS) -> void:
	if ring.size() < 3: return
	if not is_in_group("district_site_host"): add_to_group("district_site_host")
	for part in parts:
		part = str(part)
		if part not in DISTRICT_PARTS: continue
		var list: Array = _district_rings.get(part, [])
		var mine: Array = [ring] if part != "roads" else _district_road_polys(ring)
		list = list.filter(func(r): return r not in mine)
		if cleared: list.append_array(mine)
		if list.is_empty():
			_district_rings.erase(part)
			_district_box.erase(part)
		else:
			_district_rings[part] = list
			var box := Rect2(list[0][0], Vector2.ZERO)
			for r: PackedVector2Array in list:
				for q in r: box = box.expand(q)
			_district_box[part] = box
	_district_cut.clear()
	var walls = get_node_or_null("SurveyWalls")
	if walls: walls.update_district(self)
	_parked_apply()
	for k: Vector2i in tiles.keys():
		_district_apply_tile(k)
	if is_instance_valid(dt_root):
		for n in dt_root.get_children():
			_district_dt_node(n)

# Webster St inside the ring and Calvin St from its Webster junction south to DISTRICT_CALVIN_END, as buffered quads.
func _district_road_polys(ring: PackedVector2Array) -> Array:
	var out: Array = []
	var web := PackedVector2Array()
	var cal := PackedVector2Array()
	var wjr = world_json if world_json is Dictionary and world_json.has("roads") else (get_parent().get("wj") if get_parent() else null)
	if not (wjr is Dictionary): wjr = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	for r in (wjr.get("roads", []) if wjr is Dictionary else []):
		var n := str(r.get("name", ""))
		if n != "Webster Street" and n != "Calvin Street": continue
		var pts := PackedVector2Array()
		for q in r.pts: pts.append(Vector2(float(q[0]), float(q[1])))
		if n == "Webster Street":
			for q in pts:
				if Geometry2D.is_point_in_polygon(q, ring):
					web = pts
					break
		elif pts.size() >= 2 and pts[0].distance_to(Vector2(280.0, -27.9)) < 3.0:
			cal = pts  # the way that starts at the Webster junction and runs south
	# Webster: the stretch inside the ring, junction ends trimmed
	if web.size() >= 2:
		var inside := PackedVector2Array()
		for i in web.size() - 1:
			var a := web[i]
			var b := web[i + 1]
			for t in 21:
				var q := a.lerp(b, float(t) / 20.0)
				if Geometry2D.is_point_in_polygon(q, ring) and (inside.is_empty() or inside[inside.size() - 1].distance_to(q) > 0.5): inside.append(q)
		out.append_array(_district_buffer(_district_trim(inside, DISTRICT_JUNCTION_M, DISTRICT_JUNCTION_M)))
	if cal.size() >= 2:
		var run := PackedVector2Array()
		for i in cal.size():
			run.append(cal[i])
			if cal[i].y >= DISTRICT_CALVIN_END.y: break
		if run.size() >= 2 and run[run.size() - 1].y > DISTRICT_CALVIN_END.y:
			var a := run[run.size() - 2]
			var b := run[run.size() - 1]
			run[run.size() - 1] = a.lerp(b, clampf((DISTRICT_CALVIN_END.y - a.y) / maxf(b.y - a.y, 0.001), 0.0, 1.0))
		out.append_array(_district_buffer(_district_trim(run, DISTRICT_JUNCTION_M, 0.0)))
	return out

func _district_trim(line: PackedVector2Array, head: float, tail: float) -> PackedVector2Array:
	var total := 0.0
	for i in line.size() - 1: total += line[i].distance_to(line[i + 1])
	if total <= head + tail + 1.0: return PackedVector2Array()
	var out := PackedVector2Array()
	var s := 0.0
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var l := a.distance_to(b)
		var s0 := s
		var s1 := s + l
		var lo := maxf(s0, head)
		var hi := minf(s1, total - tail)
		if hi > lo:
			var p0 := a.lerp(b, (lo - s0) / maxf(l, 0.001))
			var p1 := a.lerp(b, (hi - s0) / maxf(l, 0.001))
			if out.is_empty() or out[out.size() - 1].distance_to(p0) > 0.01: out.append(p0)
			out.append(p1)
		s = s1
	return out

func _district_buffer(line: PackedVector2Array) -> Array:
	var out: Array = []
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		if a.distance_to(b) < 0.05: continue
		var d := (b - a).normalized()
		var n := d.orthogonal() * DISTRICT_ROAD_HW
		var ext := d * 1.0  # overlap the next quad (bends)
		out.append(PackedVector2Array([a - ext + n, b + ext + n, b + ext - n, a - ext - n]))
	return out

# A sidewalk line that runs across S Main St (not along it) inside the arch opening: it would drape from the deck down
# into the valley across the trails under it.
func _s_main_arch_crossing_walk(sl: Array) -> bool:
	if terrain == null: return false
	var axis: Vector2 = (terrain.S_MAIN_NORTH - terrain.S_MAIN_SOUTH).normalized()
	for i in sl.size() - 1:
		var a := _v2(sl[i])
		var b := _v2(sl[i + 1])
		var m := (a + b) * 0.5
		if not terrain.s_main_in_arch(m, 0.0, 34.0): continue
		var d := b - a
		if d.length() < 0.2: continue
		if absf(d.normalized().dot(axis)) < 0.8 or absf(terrain.s_main_axis(m).y) > terrain.S_MAIN_ARCH_HW: return true
	return false

func _district_lamp(xz: Vector2) -> bool:
	return district_hidden("lamps", xz) or district_hidden("roads", xz)

func district_hidden(part: String, xz: Vector2) -> bool:
	var box = _district_box.get(part)
	if box == null or not (box as Rect2).has_point(xz): return false
	for r: PackedVector2Array in _district_rings[part]:
		if Geometry2D.is_point_in_polygon(xz, r): return true
	return false

func district_cars_in(ring: PackedVector2Array) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for tk: Vector2i in _parked:
		for cell: Vector2i in _parked[tk]:
			for kind: String in _parked[tk][cell]:
				for xf: Transform3D in _parked[tk][cell][kind][0]:
					if Geometry2D.is_point_in_polygon(Vector2(xf.origin.x, xf.origin.z), ring): out.append(xf)
	return out

# The city's downtown model (dt_root: near_*, detail_*, far_* nodes): a building instance whose origin is inside a
# cleared "buildings" ring is hidden and its colliders leave physics; a far tile's merged mesh loses those triangles.
func _district_dt_node(n: Node) -> void:
	if not (n is Node3D): return
	var on := _district_rings.has("buildings")
	if not on and not n.has_meta("district_dt"): return
	n.set_meta("district_dt", true)
	for c in n.get_children():
		if str(c.name).begins_with("detail_"):
			_district_dt_node(c)
			continue
		if not (c is Node3D): continue
		var inst: Node3D = c
		if inst.position != Vector3.ZERO:
			_district_dt_inst(inst)
		else:  # a far tile's merged glb (vertices relative to an identity root)
			for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
				if not on and not m.has_meta("district_orig"): continue
				var orig: Mesh = m.get_meta("district_orig") if m.has_meta("district_orig") else m.mesh
				var shown: Mesh = _district_cut_far(orig, m.global_transform if m.is_inside_tree() else Transform3D()) if on else orig
				if shown != orig: m.set_meta("district_orig", orig)
				m.mesh = shown

# A far tile's mesh without the triangles on the cleared ground. Finding them means asking the graphics card for the mesh
# and going through all of it: 15 to 33 ms on a Steam Deck, up to thirty times in 45 s of riding, because it was done for
# every far tile of downtown. Now only for the one or two that reach the cleared ground, and once each.
var _district_cut := {}  # Mesh -> the mesh shown for it
func _district_cut_far(orig: Mesh, at: Transform3D) -> Mesh:
	var reach := at * orig.get_aabb()
	if not (_district_box.buildings as Rect2).intersects(Rect2(reach.position.x, reach.position.z, reach.size.x, reach.size.z), true): return orig
	if not _district_cut.has(orig): _district_cut[orig] = _district_filter_mesh(orig, at, "buildings")
	return _district_cut[orig]

func _district_dt_inst(inst: Node3D) -> void:
	var hide := district_hidden("buildings", Vector2(inst.position.x, inst.position.z))
	if not hide and not inst.has_meta("district_hidden"): return
	inst.visible = not hide
	inst.set_meta("district_hidden", hide)
	for cb: CollisionObject3D in inst.find_children("*", "CollisionObject3D", true, false):
		cb.process_mode = Node.PROCESS_MODE_DISABLED if hide else Node.PROCESS_MODE_INHERIT

func _district_touches(part: String, k: Vector2i) -> bool:
	var box = _district_box.get(part)
	return box != null and (box as Rect2).intersects(Rect2(Vector2(k) * TILE, Vector2.ONE * TILE).grow(4.0))

# A tile's mesh of this kind reaches the cleared ground: it keeps its arrays (DISTRICT_ARRAYS), because asking the
# graphics card for them made the ride wait each time that corner of downtown came back (15 ms on a Steam Deck).
const DISTRICT_ARRAYS := &"district_arrays"
func _district_wants(kind_sub: String, k: Vector2i) -> bool:
	if _district_box.is_empty(): return false
	if kind_sub.begins_with("buildings"): return _district_touches("buildings", k)
	return kind_sub.begins_with("streets") and (_district_touches("roads", k) or _district_touches("lots", k))

# One built tile: building meshes filtered by triangle, lamp / module MultiMesh instances collapsed, colliders disabled.
func _district_apply_tile(k: Vector2i) -> void:
	var t: Node3D = tiles.get(k)
	if t == null: return
	var touch_b := _district_touches("buildings", k)
	var touch_l := _district_touches("lamps", k) or _district_touches("roads", k)
	var touch_r := _district_touches("roads", k)
	var touch_p := _district_touches("lots", k)
	if not (touch_b or touch_l or touch_p) and not t.has_meta(&"district_on"): return  # ("roads" is in touch_l)
	t.set_meta(&"district_on", true)
	var body: StaticBody3D = tile_bodies.get(k)
	for c in t.get_children():
		if c is MeshInstance3D and kind_of(str(c.name)) == "buildings":
			var before: Mesh = c.get_meta("district_shown") if c.has_meta("district_shown") else null
			if not touch_b and not c.has_meta("district_orig"): continue
			var orig: Mesh = c.get_meta("district_orig") if c.has_meta("district_orig") else c.mesh
			var walls := []
			if body:
				for cs in body.get_children():
					if cs is CollisionShape3D and cs.has_meta("trimesh") and (cs.get_meta("trimesh") == orig or cs.get_meta("trimesh") == before):
						walls.append(cs)
						if cs.get_meta("trimesh") == orig and cs.has_meta("faces"): orig.set_meta(SOLID_FACES, cs.get_meta("faces"))
			var shown: Mesh = _district_filter_mesh(orig, (t.transform * c.transform), "buildings") if touch_b else orig
			if shown != orig: c.set_meta("district_orig", orig)
			c.mesh = shown
			for cs: CollisionShape3D in walls:  # the shape of the mesh now shown
				if cs.get_meta("trimesh") == shown: continue
				cs.set_meta("trimesh", shown)
				if shown.has_meta(SOLID_FACES): cs.set_meta("faces", shown.get_meta(SOLID_FACES))
				elif cs.has_meta("faces"): cs.remove_meta("faces")
				# A fully cleared tile had no shape. Recreate it when the district reopens.
				if body.is_inside_tree(): cs.shape = _solid_of(shown, true)
			c.set_meta("district_shown", shown)
		elif c is MeshInstance3D and (kind_of(str(c.name)) == "streets" or str(c.name) == "kerb_faces"):
			if not (touch_r or touch_p) and not c.has_meta("district_orig"): continue
			if c.mesh == null: continue
			var orig_r: Mesh = c.get_meta("district_orig") if c.has_meta("district_orig") else c.mesh
			var shown_r: Mesh = _district_filter_mesh(orig_r, (t.transform * c.transform), "roads", touch_p) if touch_r or touch_p else orig_r
			if shown_r != orig_r: c.set_meta("district_orig", orig_r)
			c.mesh = shown_r
		elif c is StaticBody3D and str(c.name) == "walkable_sidewalk":
			if not touch_r and not c.has_meta("district_orig_faces"): continue
			for cs in c.get_children():
				if not (cs is CollisionShape3D) or not (cs.shape is ConcavePolygonShape3D): continue
				var key := "district_faces_%d" % cs.get_index()
				var faces: PackedVector3Array = c.get_meta(key) if c.has_meta(key) else (cs.shape as ConcavePolygonShape3D).get_faces()
				c.set_meta(key, faces)
				c.set_meta("district_orig_faces", true)
				var sh := ConcavePolygonShape3D.new()
				sh.backface_collision = true
				sh.set_faces(_district_filter_faces(faces, (t.transform * c.transform), "roads") if touch_r else faces)
				cs.shape = sh
		elif c is MultiMeshInstance3D:
			var nm := str(c.name)
			var part := "lamps" if nm.begins_with("lamp") else ("buildings" if (nm.begins_with("storefront") or nm.begins_with("sf") or nm.begins_with("house") or nm.begins_with("mill")) else "")
			if part == "" or (not c.has_meta("district_buf") and not (touch_l if part == "lamps" else touch_b)): continue
			var mm: MultiMesh = c.multimesh
			var buf: PackedFloat32Array = c.get_meta("district_buf") if c.has_meta("district_buf") else instances_of(c)
			if buf.is_empty(): continue  # headless dummy renderer: no buffer to read back
			if not c.has_meta("district_buf"): c.set_meta("district_buf", buf)
			var stride := 12 + (4 if mm.use_custom_data else 0) + (4 if mm.use_colors else 0)
			var out := buf.duplicate()
			var n := 0
			for i in mm.instance_count:
				var o := i * stride
				var at2 := Vector2(buf[o + 3], buf[o + 11])
				if (_district_lamp(at2) if part == "lamps" else district_hidden(part, at2)):
					for j in [0, 1, 2, 4, 5, 6, 8, 9, 10]: out[o + j] = 0.0
					n += 1
			mm.buffer = out
			c.set_meta(&"instances", out)
	if body:
		for cs in body.get_children():
			if not (cs is CollisionShape3D) or cs.has_meta("parked") or cs.has_meta("trimesh"): continue
			var bs := cs.shape as BoxShape3D
			if bs == null: continue
			var at := Vector2(cs.transform.origin.x, cs.transform.origin.z)
			var lamp := absf(bs.size.x - 0.3) < 0.01 and absf(bs.size.z - 0.3) < 0.01 and bs.size.y > 5.0
			var hide := _district_lamp(at) if lamp else (bs.size.y > 3.0 and district_hidden("buildings", at))
			if hide or cs.has_meta("district_off"):
				cs.disabled = hide
				cs.set_meta("district_off", hide)

func _district_filter_faces(faces: PackedVector3Array, xf: Transform3D, part: String) -> PackedVector3Array:
	return _district_without(faces, _district_gone(xf * faces, part))

# The triangles (their first corner's place in the list, three corners each) whose middle lies on the cleared ground.
func _district_gone(corners: PackedVector3Array, part: String) -> PackedInt32Array:
	var gone := PackedInt32Array()
	if not _district_box.has(part): return gone
	var box: Rect2 = _district_box[part]
	var x0 := box.position.x * 3.0 - 0.1
	var x1 := box.end.x * 3.0 + 0.1
	var z0 := box.position.y * 3.0 - 0.1
	var z1 := box.end.y * 3.0 + 0.1
	for t in range(0, corners.size() - 2, 3):
		var m := corners[t] + corners[t + 1] + corners[t + 2]
		if m.x < x0 or m.x > x1 or m.z < z0 or m.z > z1: continue
		if district_hidden(part, Vector2(m.x, m.z) / 3.0): gone.append(t)
	return gone

static func _district_without(list, gone: PackedInt32Array):  # list (three entries a triangle) but for those triangles
	if gone.is_empty(): return list
	var out = list.slice(0, 0)
	var at := 0
	for t in gone:
		if t > at: out.append_array(list.slice(at, t))
		at = t + 3
	if at < list.size(): out.append_array(list.slice(at))
	return out

# mesh without its triangles on the cleared ground (mesh itself when it has none there). Its arrays (DISTRICT_ARRAYS) and
# its collider's faces (SOLID_FACES) are used when they came with it; the new mesh then has its faces too. lots: a street
# mesh also loses its parking asphalt on the ground cleared of "lots" (the vertex colour tells the kind, _street_col).
func _district_filter_mesh(mesh: Mesh, xf: Transform3D, part := "buildings", lots := false) -> Mesh:
	var known = mesh.get_meta(DISTRICT_ARRAYS) if mesh.has_meta(DISTRICT_ARRAYS) else null
	var one := mesh.get_surface_count() == 1
	var parts := []
	var dropped := 0
	for si in mesh.get_surface_count():
		var a: Array = (known as Array).duplicate() if one and known is Array else mesh.surface_get_arrays(si)
		var corners: PackedVector3Array = mesh.get_meta(SOLID_FACES) if one and mesh.has_meta(SOLID_FACES) and mesh.get_meta(SOLID_FACES).size() == mesh.surface_get_array_index_len(0) else faces_of(a)  # (a collider without the hedges has fewer faces)
		var gone := _district_gone(xf * corners, part)
		if lots and a[Mesh.ARRAY_COLOR] is PackedColorArray:
			var kinds: PackedColorArray = a[Mesh.ARRAY_COLOR]
			var order_of = a[Mesh.ARRAY_INDEX]
			var straight: bool = not order_of is PackedInt32Array or order_of.is_empty()
			var asphalt := PackedInt32Array()
			for t in _district_gone(xf * corners, "lots"):
				var there := gone.bsearch(t)
				if there < gone.size() and gone[there] == t: continue
				if roundi(kinds[t if straight else order_of[t]].a * 255.0) == STREET_KINDS.find("parking"): asphalt.append(t)
			if not asphalt.is_empty():
				gone.append_array(asphalt)
				gone.sort()
		dropped += gone.size()
		parts.append([a, corners, gone])
	if dropped == 0: return mesh
	var out := ArrayMesh.new()
	for si in parts.size():
		var a: Array = parts[si][0]
		var order: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] is PackedInt32Array and not a[Mesh.ARRAY_INDEX].is_empty() else PackedInt32Array(range(parts[si][1].size()))
		var keep: PackedInt32Array = _district_without(order, parts[si][2])
		if one: out.set_meta(SOLID_FACES, _district_without(parts[si][1], parts[si][2]))
		if keep.is_empty(): continue
		a[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(si))
	return out

static func _solid_of(mesh: Mesh, two_sided := false, faces = null) -> ConcavePolygonShape3D:
	if faces == null:
		faces = mesh.get_meta(SOLID_FACES) if mesh.has_meta(SOLID_FACES) else mesh.get_faces()
	if faces.is_empty(): return null
	var solid := ConcavePolygonShape3D.new()
	solid.backface_collision = two_sided
	solid.set_faces(faces)
	return solid

func _parked_hidden(xf: Transform3D) -> Transform3D:
	return Transform3D(Basis().scaled(Vector3.ZERO), xf.origin)

func _parked_col_emit(k: Vector2i, from := 0) -> Array:
	var t_start := Time.get_ticks_usec()
	var c: Array = _parked_col[k]
	for i in range(from, c.size(), 2):
		var key := ["b", c[i]]
		var box: BoxShape3D = _shapes.get(key)
		if box == null:
			box = BoxShape3D.new()
			box.size = c[i]
			_shapes[key] = box
		var cs := CollisionShape3D.new()
		cs.shape = box
		cs.transform = c[i + 1]
		cs.set_meta("parked", true)
		cs.disabled = _parked_shut(Vector2(cs.transform.origin.x, cs.transform.origin.z))
		_body(c[i + 1].origin).add_child(cs)
		if i + 2 < c.size() and Time.get_ticks_usec() - t_start > ITEM_US:
			return [_parked_col_emit.bind(k, i + 2)]
	return []

func _parked_kind(h: float) -> String:
	return "sedan" if h < 0.42 else ("suv" if h < 0.72 else ("pickup" if h < 0.90 else "van"))

func _parked_emit(k: Vector2i):
	_parked_hook()
	var far := PARKED_R * (0.7 if density < 1.0 else 1.0)
	var tile := _tile(k)
	for cell: Vector2i in _parked.get(k, {}):
		var kinds: Dictionary = _parked[k][cell]
		for kind: String in kinds:
			var g: Array = kinds[kind]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = TRAFFIC_CARS.car_mesh(kind)
			mm.instance_count = g[0].size()
			var shut := PackedInt32Array()
			var proxy_box := mm.mesh.get_aabb()
			var bounds: AABB = g[0][0] * proxy_box
			for i in g[0].size():
				var pxf: Transform3D = g[0][i]
				bounds = bounds.merge(pxf * proxy_box)
				var closed_bay := _parked_shut(Vector2(pxf.origin.x, pxf.origin.z))
				mm.set_instance_transform(i, _parked_hidden(pxf) if closed_bay else pxf)
				if closed_bay: shut.append(i)
				mm.set_instance_color(i, g[1][i])
			var mi := MultiMeshInstance3D.new()
			mi.set_meta("parked_shut", shut)
			mi.set_meta("center", bounds.get_center())
			mi.name = "parked_%s_%d_%d" % [kind, cell.x, cell.y]
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = far
			tile.add_child(mi)
			var src: Array = _parked_near_src(kind)
			if not src.is_empty():  # b39: the textured LOD1 car near the camera, the box car beyond (one crossfade-free hand-over)
				var nm := MultiMesh.new()
				nm.transform_format = MultiMesh.TRANSFORM_3D
				nm.use_colors = true
				nm.mesh = src[0]
				nm.instance_count = mm.instance_count
				var model_box := nm.mesh.get_aabb()
				var combined := bounds
				for i in mm.instance_count:
					var nxf: Transform3D = g[0][i]
					combined = combined.merge(nxf * model_box)
					nm.set_instance_transform(i, _parked_hidden(nxf) if shut.has(i) else nxf)
					nm.set_instance_color(i, g[1][i])
				var ni := MultiMeshInstance3D.new()
				# Measure both ranges from the same point so the two models
				# hand over together. Keep the proxy's existing range centre
				# and enclose both meshes even when an event empties a bay.
				var centre := bounds.get_center()
				var half := (centre - combined.position).max(combined.end - centre)
				mm.custom_aabb = AABB(centre - half, 2.0 * half)
				nm.custom_aabb = mm.custom_aabb
				ni.set_meta("center", centre)
				ni.name = "near"
				ni.multimesh = nm
				ni.material_override = src[1]
				ni.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# The engine measures to the middle of the batch, the rider stands beside one of its cars: add the batch's reach.
				var box := AABB(g[0][0].origin, Vector3.ZERO)
				for xf: Transform3D in g[0]: box = box.expand(xf.origin)
				var reach := box.size.length() * .5 + 3.0
				ni.visibility_range_end = _parked_near_m() + reach
				mi.visibility_range_begin = _parked_near_m() + reach
				mi.add_child(ni)

# b39 (main: "parked cars render as untextured pastel blobs" on Main St): parked cars nearer than _parked_near_m() draw
# the Codex ambient vehicle LOD1 (~3.8k tris, bind pose, crowd/traffic.gd's moving cars use the same meshes) painted per
# instance (world/parked_car.gdshader); the procedural box car (traffic.car_mesh) only beyond. 70 m on desktop High /
# Ultra, 35 m on Low / Basic / Steam Deck / phones. Shadows off as before.
const PARKED_NEAR_MODEL := {"sedan": "sedan", "suv": "small_suv", "pickup": "pickup", "van": "delivery_van"}
var _parked_near := {}
func _parked_near_m() -> float:
	var small: bool = fx_quality in ["Low", "Basic"] or OS.has_feature("mobile") or load("res://world/env.gd").steam_deck()
	return 35.0 if small else 70.0

func _parked_near_src(kind: String) -> Array:
	if _parked_near.has(kind):
		return _parked_near[kind]
	_parked_near[kind] = []
	var model: String = PARKED_NEAR_MODEL.get(kind, "sedan")
	var path := "res://assets/v2/vehicles/%s_lod1.glb" % model
	var cat_path: String = TRAFFIC_CARS.CATALOG
	if not ResourceLoader.exists(path) or not FileAccess.file_exists(cat_path):
		return []
	var paint_default := Color8(190, 196, 202)
	var cat = JSON.parse_string(FileAccess.get_file_as_string(cat_path))
	for m in (cat.get("modules", []) if cat is Dictionary else []):
		if m.get("name", "") == model:
			var d: Array = m.get("metadata", {}).get("paint_default_srgb", [190, 196, 202])
			paint_default = Color8(d[0], d[1], d[2])
	var g: Node3D = load(path).instantiate()
	var mis := g.find_children("*", "MeshInstance3D", true, false)
	if mis.is_empty():
		g.free()
		return []
	var mi: MeshInstance3D = mis[0]
	var srcm := mi.get_active_material(0) as BaseMaterial3D
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/parked_car.gdshader")
	if srcm:
		mat.set_shader_parameter("albedo_tex", srcm.albedo_texture)
		mat.set_shader_parameter("normal_tex", srcm.normal_texture)
		mat.set_shader_parameter("orm_tex", srcm.roughness_texture)
	mat.set_shader_parameter("emission_tex", TexAlias.tex("res://assets/v2/vehicles/ambient_vehicle_emissive.png"))
	mat.set_shader_parameter("paint_mask", TexAlias.tex("res://assets/v2/vehicles/ambient_vehicle_paint_mask.png"))
	mat.set_shader_parameter("paint_default", paint_default)
	_parked_near[kind] = [mi.mesh, mat]
	g.free()
	return _parked_near[kind]

func _parked_cars(ways: Array):
	var paints: Array = TRAFFIC_CARS.PAINTS
	var mst: Vector2 = landmarks_xz.get("main_street", Vector2.ZERO)
	var near_j := func(q: Vector2, r: float) -> bool:
		var c := _cell(q)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for jp: Vector2 in _jgrid.get(c + Vector2i(dx, dz), []):
					if jp.distance_to(q) < r:
						return true
		return false
	_parked_pos.clear()
	_parked_obb.clear()
	var n_main := 0
	var n_stalls := 0
	var n_legal := 0
	var n_open := 0
	for wi in ways.size():
		var e: Array = ways[wi]
		if e[2] != "main_st" or (e.size() > 4 and e[4]):  # b35: no bays on a Main St bridge deck
			continue
		var pts: PackedVector2Array = e[0]
		var hw: float = e[1]
		var angled: bool = hw > 8.0
		var band_in := 3.57
		var band_out := hw - 0.35
		var c_off: float = (band_in + band_out) * 0.5 if angled else band_out - 1.05  # centre of the stall, off the centre line
		var pitch: float = STALL_ALONG if angled else 6.7
		var cum := PackedFloat32Array([0.0])
		for i in pts.size() - 1:
			cum.append(cum[i] + pts[i].distance_to(pts[i + 1]))
		for r: float in [1.0, -1.0]:  # right of the way's direction (ribbon UV.y = 0), left
			var u0: float = (2.88 if r > 0.0 else 0.24) if angled else 1.0
			var u := u0
			var seg := 0
			var k := 0
			while u < cum[-1] - 1.0:
				while seg < pts.size() - 2 and cum[seg + 1] < u:
					seg += 1
				var a := pts[seg]
				var b := pts[seg + 1]
				var f := (b - a).normalized()
				var pt := a + f * (u - cum[seg])
				var out := Vector2(-f.y, f.x)  # GEO.right
				var q := pt + out * r * c_off
				k += 1
				u += pitch
				n_stalls += 1
				if near_j.call(q, PARKED_JUNCTION):
					continue
				if _in_falls(q) or _on_trail(q) or _in_keep(q):
					continue
				n_legal += 1
				var h := _hash01(roundi(q.x * 10.0), roundi(q.y * 10.0))
				if k % 6 in [0, 1]:  # two adjacent open bays form a walk-through every six stalls
					n_open += 1
					continue
				if h > PARKED_MAIN_FILL:
					continue
				var nose: Vector2 = (r * (f * 0.5 + out * 0.866)) if angled else f * r
				if not _parked_bay_ok(q, nose.normalized()):
					continue
				var kind := _parked_kind(_hash01(roundi(q.x * 10.0), roundi(q.y * 10.0), 1))
				var paint: Color = paints[int(_hash01(roundi(q.x * 10.0), roundi(q.y * 10.0), 2) * paints.size()) % paints.size()]
				if _parked_add(q, nose, kind, paint, Vector3(0.94, 1.0, 0.92) if angled else Vector3.ONE, 2.9):
					n_main += 1
	parked_stats.main_stalls = n_stalls
	parked_stats.main_stalls_legal = n_legal  # not at a junction mouth, the falls or the trail
	parked_stats.main_walkthroughs = n_open
	parked_stats.main_cars = n_main
	parked_stats.bays_dropped = _parked_dropped
	street_props.parked_car = street_props.get("parked_car", 0) + n_main
	TOWER.park(self)
	VILLAGE.park(self)
	PENDLETON.park(self)
	_parked_lots()
	# The existing downtown, district, grocery and airport streams own their
	# bays first. No shared RNG draws or citywide stall search.
	if not OS.has_feature("web"):
		MOTOR_MILE.reserve(self)
		_corridor_bays.append_array(MOTOR_MILE.bays())
	if _corridor_bays.is_empty(): return
	var furniture := {}
	for group in props.values():
		for xf: Transform3D in group:
			var p := Vector2(xf.origin.x, xf.origin.z)
			furniture.get_or_add(_gcell(p), []).append(p)
	var count := 0
	for bay in _corridor_bays:
		var q := Vector2(bay[0], bay[1])
		var nose := Vector2.from_angle(bay[2])
		if not _corridor_bay_clear(q, nose, furniture): continue
		var x := roundi(q.x * 10.)
		var z := roundi(q.y * 10.)
		var paint: Color = paints[int(_hash01(x, z, 2) * paints.size()) % paints.size()]
		if _parked_add(q, nose, _parked_kind(_hash01(x, z, 1)), paint, Vector3.ONE):
			count += 1
	_corridor_bays.clear()
	parked_stats.corridor_cars = count
	street_props.parked_car += count

var _corridor_bays := []
func _corridor_bay_clear(q: Vector2, nose: Vector2, furniture: Dictionary) -> bool:
	# Offline: 3.5 m clear radius in the surveyed pavement. Recheck the
	# largest vehicle against final buildings, walks, reservations and grade.
	var lo := _gcell(q - Vector2.ONE * 4.)
	var hi := _gcell(q + Vector2.ONE * 4.)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			for p: Vector2 in furniture.get(Vector2i(x,z), []):
				if q.distance_squared_to(p) < 16.: return false
	var a := nose * 2.8
	var b := nose.orthogonal() * 1.25
	var box := PackedVector2Array([q-a-b, q-a+b, q+a+b, q+a-b])
	if preload("res://world/residential.gd")._occupied(self, box): return false
	var y: float = terrain.height(q.x, q.y)
	for p in box:
		if absf(terrain.height(p.x, p.y) - y) > .18 or not _on_parking(p): return false
	if in_carriageway(q, 3.6) or _tree_on_walk(q) or _story_clear(q): return false
	return _on_parking(q) and _free_spot(q, false)

# b35 (Bennett: "parked cars must never sit in the middle of the roadway"): a bay is kept only when the car's nose, centre
# and tail all stay out of every other carriageway (a side street's mouth, NOMA Square / Court Plaza's pedestrian ribbons,
# another road's lanes), off Main St's own driving lanes (3.2 m each side of its centre line) and off bridge decks.
var _parked_dropped := 0
func _parked_bay_ok(q: Vector2, fw: Vector2) -> bool:
	for p: Vector2 in [q, q + fw * 2.1, q - fw * 2.1]:
		if not is_nan(bridge_deck_top(p)):
			_parked_dropped += 1
			return false
		for e in _cws(_gcell(p)):
			if e[3] == "zone":
				continue
			var d: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1]))
			if (e[3] == "main_st" and d < 3.2) or (e[3] != "main_st" and d < float(e[2]) - 0.4):
				_parked_dropped += 1
				return false
	return true

# Surface lots near downtown: double-loaded rows of 2.6 x 5.4 m stalls on the polygon's longest edge, an aisle after every
# second row, the stall kept when its middle and both ends are inside the lot and clear of buildings / streets / the trail.
func _parked_lots():
	var path := "res://data/parking_lots.json"
	if not FileAccess.file_exists(path):
		return
	var lots = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not lots is Array:
		return
	var mst: Vector2 = landmarks_xz.get("main_street", Vector2.ZERO)
	var paints: Array = TRAFFIC_CARS.PAINTS
	var n := 0
	var n_stalls := 0
	var n_lots := 0
	# b36: the Falls Park Conference District's site (game/district/district_site.json "site_ring") always gets its cars, on
	# top of PARKED_LOT_CAP (the cap was used up before its lots in the file's order: nothing for DISTRICT to tow)
	var site := PackedVector2Array()
	var sj = JSON.parse_string(FileAccess.get_file_as_string("res://district/district_site.json")) if FileAccess.file_exists("res://district/district_site.json") else null
	if sj is Dictionary:
		for q in sj.get("site_ring", []): site.append(Vector2(float(q[0]), float(q[1])))
	for lot: Dictionary in lots:
		var in_site := false
		if site.size() >= 3 and n >= PARKED_LOT_CAP and lot.k != "garage":
			var cx := 0.0
			var cz := 0.0
			for q in lot.ring:
				cx += float(q[0]); cz += float(q[1])
			in_site = Geometry2D.is_point_in_polygon(Vector2(cx, cz) / maxf(1.0, float(lot.ring.size())), site)
		if lot.k != "lot" or (n >= PARKED_LOT_CAP and not in_site):
			continue
		var ring := PackedVector2Array()
		for q in lot.ring:
			ring.append(Vector2(q[0], q[1]))
		if ring.size() > 1 and ring[0] == ring[-1]:
			ring.remove_at(ring.size() - 1)
		if ring.size() < 3:
			continue
		var c := _centroid(ring)
		if c.distance_to(mst) > DOWNTOWN_R:
			continue
		var best := 0.0
		var ax := Vector2.RIGHT
		for i in ring.size():
			var d := ring[(i + 1) % ring.size()] - ring[i]
			if d.length() > best:
				best = d.length()
				ax = d / best
		var perp := Vector2(-ax.y, ax.x)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for q in ring:
			var l := Vector2((q - c).dot(ax), (q - c).dot(perp))
			lo = Vector2(minf(lo.x, l.x), minf(lo.y, l.y))
			hi = Vector2(maxf(hi.x, l.x), maxf(hi.y, l.y))
		var placed := 0
		var v := lo.y + 3.0
		var row := 0
		while v < hi.y - 2.0:
			var facing := -1.0 if row % 2 == 0 else 1.0  # a pair of rows back to back, noses toward their aisles
			var uu := lo.x + 1.5
			while uu < hi.x - 1.0:
				var q := c + ax * uu + perp * v
				uu += 2.6
				n_stalls += 1
				var e1 := q + perp * 2.6
				var e2 := q - perp * 2.6
				if not (_on_parking(q) and _on_parking(e1) and _on_parking(e2) and Geometry2D.is_point_in_polygon(q, ring) and Geometry2D.is_point_in_polygon(e1, ring) and Geometry2D.is_point_in_polygon(e2, ring)):
					continue
				if _hash01(roundi(q.x * 10.0), roundi(q.y * 10.0), 7) > PARKED_LOT_FILL:
					continue
				# b39 fixup: the district ring's keep (b37, against scatter trees; lm_keep rings are also indexed as footprints)
				# emptied its lot too. The site keeps its cars until set_district_cleared hides them (b36 contract)
				var dk := _district_keep
				if not (_free_spot(q, false, dk) and _free_spot(e1, false, dk) and _free_spot(e2, false, dk)) or _on_trail(q) or _in_keep(q, dk) or _in_falls(q):
					continue
				if _on_street(e1) or _on_street(e2) or _on_street(q + ax * 1.0) or _on_street(q - ax * 1.0):  # b35: no nose or tail in a street
					continue
				var hh := roundi(q.x * 10.0)
				var hz := roundi(q.y * 10.0)
				var paint: Color = paints[int(_hash01(hh, hz, 2) * paints.size()) % paints.size()]
				if _parked_add(q, perp * facing, _parked_kind(_hash01(hh, hz, 1)), paint, Vector3.ONE):
					placed += 1
					n += 1
			row += 1
			v += 5.4 if row % 2 == 1 else 12.0  # back-to-back pair, then the aisle
		n_lots += int(placed > 0)
	parked_stats.lot_cars = n
	parked_stats.lot_stalls = n_stalls
	parked_stats.lots = n_lots
	street_props.parked_car = street_props.get("parked_car", 0) + n
	stats.parked = parked_stats

# Hydrants every ~90 m on downtown kerbs (0.6 m in, alternating sides, clear of junctions), dumpsters behind the Main St
# storefront rows (the first free spot 22-40 m back from the walk), cones round the construction footprints' street side.
func _kerb_props():
	var mst: Vector2 = landmarks_xz.get("main_street", Vector2.ZERO)
	var has := func(id): return _has("res://assets/v2/props/%s.glb" % id)
	trail_index()  # b40 TRAIL2: a hydrant stood on the SRT at the Paperclip (1576.5, -397.5): kerb props keep off the trails
	var ok := func(q: Vector2) -> bool: return _free_spot(q, false) and not _in_keep(q) and not _on_street(q) and not _on_trail(q)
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
						if not REEDY_STAGE.REGION.has_point(dq) and ok.call(dq) and _free_spot(dq) and not landmarks_xz.keys().any(func(id): return "statue" in str(id) and landmarks_xz[id].distance_to(dq) < 30.0):  # not in the picture of a statue
							_prop("dumpster", _facing_xf(dq, -n * sd), Vector3(1.9, 1.1, 1.2))
							street_props.dumpster = street_props.get("dumpster", 0) + 1
							break)
	_parked_cars(_ways)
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
var _off_trail_w := []  # _off_trail's widths, one per returned run (the width of the line it was cut from)
func _off_trail(lines: Array, trail: Array, clear: float, widths := []) -> Array:
	var grid := {}
	for l in trail:
		for i in l.size() - 1:
			var a := _v2(l[i])
			var b := _v2(l[i + 1])
			# Let each sidewalk meet its short access path. The standard
			# 3.4 m trail exclusion here would leave a strip of lawn.
			if i == 0 and l[i] == OVERPASSES.NORTH_WALK: a = a.move_toward(b, 4.5)
			if i == l.size() - 2 and l[i+1] == OVERPASSES.SOUTH_WALK: b = b.move_toward(a, 4.5)
			if i == l.size() - 2 and (b.distance_squared_to(VERDAE.NORTH_SPUR_END) < 0.01 or b.distance_squared_to(VERDAE.MILLENNIUM_END) < 0.01):
				b = b.move_toward(a, 4.5)
			if _woodruff_overpass and WOODRUFF.above_road((a + b) * 0.5): continue
			if VERDAE.above_road((a + b) * 0.5) or VERDAE.under_i85((a + b) * 0.5): continue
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
	_off_trail_w = []
	_walk_ends.clear()
	_walk_end_grid.clear()
	var dropped := 0
	# b36: a long walk segment crossing the trail between two far vertices passed the vertex / midpoint tests and laid
	# its 16 cm raised walk (and kerb collider) right across the trail; such segments are split every 0.75 m first
	var seg_near := func(a: Vector2, b: Vector2) -> bool:
		var seen := {}
		var n := maxi(1, ceili(a.distance_to(b) / CELL))
		for k in n + 1:
			for sg in grid.get(_cell(a.lerp(b, float(k) / n)), []):
				if seen.has(sg): continue
				seen[sg] = true
				if Geometry2D.segment_intersects_segment(a, b, sg[0], sg[1]) != null: return true
				var d := minf(minf(a.distance_to(Geometry2D.get_closest_point_to_segment(a, sg[0], sg[1])), b.distance_to(Geometry2D.get_closest_point_to_segment(b, sg[0], sg[1]))),
					minf(sg[0].distance_to(Geometry2D.get_closest_point_to_segment(sg[0], a, b)), sg[1].distance_to(Geometry2D.get_closest_point_to_segment(sg[1], a, b))))
				if d < clear: return true
		return false
	for li in lines.size():
		var l0: Array = lines[li]
		var l: Array = []
		for i in l0.size():
			if i > 0:
				var a := _v2(l0[i - 1])
				var b := _v2(l0[i])
				if a.distance_to(b) > 1.5 and seg_near.call(a, b):
					var m := ceili(a.distance_to(b) / 0.75)
					for k in range(1, m):
						var q := a.lerp(b, float(k) / m)
						l.append([q.x, q.y])
			l.append(l0[i])
		var lw: float = float(widths[li]) if li < widths.size() else 1.5
		var run := []
		var cut_start := false  # the run begins where the walk was cut off the trail
		var emit := func(r: Array, cs: bool, ce: bool):
			if r.size() < 2: return
			out.append(_walk_ramp_ends(r, cs, ce))
			_off_trail_w.append(lw)
		for i in l.size():
			var q := _v2(l[i])
			var bad: bool = near.call(q)
			if bad:
				dropped += 1
				emit.call(run, cut_start, true)
				run = []
				cut_start = true
			else:
				if not run.is_empty() and i > 0 and near.call((_v2(l[i - 1]) + q) / 2.0):
					emit.call(run, cut_start, true)
					run = []
					cut_start = true
				run.append(l[i])
		emit.call(run, cut_start, false)
	road_stats.sidewalk_pts_on_trail = road_stats.get("sidewalk_pts_on_trail", 0) + dropped
	return out

# Drop OSM sidewalk segments running parallel along a Main St main_walk's outer edge (e.g. Travelers Rest S Main St in
# front of Pink Mama's), where clipping against main_walk left jagged triangular slivers and stray kerb faces. Cross-street
# sidewalks meeting main_walk at an angle stay intact.
func _off_main_walk(lines: Array) -> Array:
	var out := []
	var out_w := []
	for li in lines.size():
		var l: Array = lines[li]
		var lw: float = float(_off_trail_w[li]) if li < _off_trail_w.size() else 1.5
		if l.size() < 2:
			continue
		var run := []
		for i in l.size() - 1:
			var a := _v2(l[i])
			var b := _v2(l[i + 1])
			var dir := (b - a).normalized()
			var mid := (a + b) * 0.5
			var parallel_dup := false
			if dir.length_squared() > 0.5:
				for e in _cws(_gcell(mid)):
					if e[3] != "zone":
						continue
					var zd: Vector2 = (e[1] - e[0]).normalized()
					if absf(dir.dot(zd)) <= 0.72:
						continue
					var cp := Geometry2D.get_closest_point_to_segment(mid, e[0], e[1])
					if mid.distance_to(cp) < float(e[2]) + 1.0:
						parallel_dup = true
						break
			if parallel_dup:
				if run.size() >= 2:
					out.append(run)
					out_w.append(lw)
				run = []
			else:
				if run.is_empty():
					run.append(l[i])
				run.append(l[i + 1])
		if run.size() >= 2:
			out.append(run)
			out_w.append(lw)
	_off_trail_w = out_w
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

# b48 (N Main / N Academy St four-way, tools/audit_geometry.gd: 744 m2 main_st / trunk, 588 m2 trunk / trunk lying
# within 1.2 cm there): every street ribbon ending at a junction laid its round end cap (Main St's an 8.5 m half disc)
# over the other arms, and the arms' own pieces stacked under the patch, so the four-way was four to six coplanar
# asphalt layers (doubled surfaces; the caps poked past the patch edge as stray asphalt and stall paint). The patch is
# the junction's one surface now: a street line ending at a junction vertex ends square there (_butt, "*junction"),
# and a carriageway piece lying wholly inside a patch is not emitted (_in_jhull). Kept with the build cache.
# All surface subtraction operates on convex triangles/pieces. A polygon with a hole
# cannot be fed to triangulate_polygon: it would refill the pavement we just removed.
func _surface_bounds(poly: PackedVector2Array) -> Rect2:
	var bounds := Rect2(poly[0], Vector2.ZERO)
	for p in poly: bounds = bounds.expand(p)
	return bounds

func _junction_clips(bounds: Rect2, before := 2147483647) -> Array:
	var out := []
	var seen := {}
	var lo := _cell(bounds.position)
	var hi := _cell(bounds.end)
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			for i: int in _jhull_grid.get(Vector2i(x,z), []):
				if i < before and not seen.has(i):
					seen[i] = true
					if _surface_bounds(_jhulls[i]).intersects(bounds): out.append(_jhulls[i])
	return out

func _surface_clip_parts(poly: PackedVector2Array) -> Array:
	var out := []
	var idx := Geometry2D.triangulate_polygon(poly)
	for i in range(0,idx.size(),3): out.append(PackedVector2Array([poly[idx[i]],poly[idx[i+1]],poly[idx[i+2]]]))
	return out

# clips_at: the bounds of each clip, from a caller that cuts many triangles with the same clips
func _surface_clip_tri(st: SurfaceTool, a: Array, b: Array, c: Array, up: float, clips: Array, parking_fit := false, clips_at := []):
	var bounds := Rect2(a[0],Vector2.ZERO).expand(b[0]).expand(c[0])
	var pieces := [[PackedVector2Array([a[0],b[0],c[0]]),bounds]]
	for n in clips.size():
		var clip_bounds: Rect2 = clips_at[n] if n < clips_at.size() else _surface_bounds(clips[n])
		if not clip_bounds.intersects(bounds): continue
		var clip: PackedVector2Array = clips[n]
		var next := []
		for record: Array in pieces:
			if not clip_bounds.intersects(record[1]):
				next.append(record)
				continue
			for remaining: PackedVector2Array in _subtract_walk_quad(record[0],clip):
				next.append([remaining,_surface_bounds(remaining)])
		pieces = next
		if pieces.is_empty(): return
	for record: Array in pieces:
		var piece: PackedVector2Array=record[0]
		for i in range(1,piece.size()-1):
			_tri_terrain_grid(st,_walk_tri_at(a,b,c,piece[0]),_walk_tri_at(a,b,c,piece[i]),_walk_tri_at(a,b,c,piece[i+1]),up,false,not parking_fit,parking_fit)

# Asphalt uses world XZ for UVs. Intersect each terrain triangle with the lot
# before triangulating it, avoiding long internal diagonals and their repeated
# bisections. Keep the same cuts for roads, buildings and planted islands.
func _parking_cells(st: SurfaceTool, pts: PackedVector2Array, up: float, clips: Array, clips_at: Array, start: int, deadline_us: int) -> int:
	var bounds := _surface_bounds(pts)
	var origin: Vector2 = terrain.origin
	var cell: float = terrain.px
	var lo := Vector2i(((bounds.position - origin) / cell).floor())
	var hi := Vector2i(((bounds.end - origin) / cell).ceil())
	var width := hi.x - lo.x
	var count := width * (hi.y - lo.y)
	var row := []
	var cuts := []
	var boxes := []
	for i in range(start, count):
		var a := origin + Vector2(lo.x + i % width, lo.y + i / width) * cell
		var b := a + Vector2(cell, 0.0)
		var c := a + Vector2(cell, cell)
		var d := a + Vector2(0.0, cell)
		if i == start or i % width == 0:
			# Limit each intersection to one row of the lot and its obstacles.
			var left := origin.x + lo.x * cell
			var right := origin.x + hi.x * cell
			var strip := Rect2(left, a.y, right - left, cell)
			row.clear()
			for piece in Geometry2D.intersect_polygons(pts, PackedVector2Array([strip.position, Vector2(right,a.y), strip.end, Vector2(left,d.y)])):
				row.append([piece, _surface_bounds(piece)])
			cuts.clear()
			boxes.clear()
			for j in clips_at.size():
				if strip.intersects(clips_at[j]):
					cuts.append(clips[j])
					boxes.append(clips_at[j])
		for part in row:
			if part[1].end.x <= a.x or part[1].position.x >= b.x: continue
			for half in [PackedVector2Array([a,b,c]), PackedVector2Array([a,c,d])]:
				for poly: PackedVector2Array in Geometry2D.intersect_polygons(half, part[0]):
					# Local coordinates keep small slivers stable far from the origin.
					var idx := Geometry2D.triangulate_polygon(Transform2D(0.0, -a) * poly)
					for t in range(0, idx.size(), 3):
						var p := poly[idx[t]]
						var q := poly[idx[t+1]]
						var r := poly[idx[t+2]]
						_surface_clip_tri(st, [p,p.x,p.y,0.0,0.0], [q,q.x,q.y,0.0,0.0], [r,r.x,r.y,0.0,0.0], up, cuts, true, boxes)
		if deadline_us > 0 and i + 1 < count and Time.get_ticks_usec() >= deadline_us: return i + 1
	return 0

const PARKING_PLANAR_ERROR := 0.018
# A single county parking triangle can span hundreds of metres. Terrain-grid
# fitting of that triangle used to overrun the pump by 60-80 ms on the M1.
# Bisect before clipping/fitting and yield between small pieces. World UVs and
# the same terrain-fit error bound are retained, including around island holes.
const PARKING_PIECE_M := 16.0
func _parking_emit(st: SurfaceTool, original: Array, up: float, clips: Array, pending: Array = [], deadline_us := 0, clips_at := []) -> Array:
	if pending.is_empty(): pending = [original]
	while not pending.is_empty():
		var tri: Array = pending.pop_back()
		var edge := 0
		var longest := 0.0
		for i in 3:
			var length: float = tri[i][0].distance_squared_to(tri[(i+1)%3][0])
			if length > longest: longest = length; edge = i
		if longest > PARKING_PIECE_M * PARKING_PIECE_M:
			var a: Array = tri[edge]; var b: Array = tri[(edge+1)%3]; var c: Array = tri[(edge+2)%3]
			var mid := []
			for i in a.size(): mid.append((a[i]+b[i])*.5)
			pending.append([mid,b,c]); pending.append([a,mid,c])
		else:
			_surface_clip_tri(st,tri[0],tri[1],tri[2],up,clips,true,clips_at)
		if deadline_us > 0 and Time.get_ticks_usec() >= deadline_us: return pending
	return []
var _parking_fit_worst := 0.0
var _parking_fit_saved := 0
const PARKING_LIFT := 0.095  # above park grass (0.08), below every pedestrian slab
var _parking_holes := {}  # ring hash -> island rings, preserved from county geometry
var _parking_bounds := {}  # ring hash -> Rect2, including a small rounding margin
var _parking_grid := {}  # 64 m cells -> county surface-lot rings; cached with world state
func _on_parking(p: Vector2) -> bool:
	for ring: PackedVector2Array in _parking_grid.get(_gcell(p), []):
		if not Geometry2D.is_point_in_polygon(p,ring): continue
		# At nearly collinear vertices the float ray test can accept
		# points metres outside the lot. Confirm the surveyed bounds.
		var id := hash(ring)
		if _parking_bounds.has(id) and not _parking_bounds[id].has_point(p): continue
		if not _parking_holes.get(id, []).any(func(h): return Geometry2D.is_point_in_polygon(p,h)): return true
	return false

# Survey/crown points may drift across an island edge by decimetres. Keep a
# real tree near the edge by moving its trunk into that island/verge; reject
# points deep in asphalt instead of inventing a tree well under them.
func _parking_tree_spot(p: Vector2) -> Vector2:
	if not _on_parking(p): return p
	var best := Vector2.INF
	var distance := 1.0
	for ring: PackedVector2Array in _parking_grid.get(_gcell(p), []):
		for boundary: PackedVector2Array in [ring] + _parking_holes.get(hash(ring), []):
			for i in boundary.size():
				var edge := Geometry2D.get_closest_point_to_segment(p,boundary[i],boundary[(i+1)%boundary.size()])
				var gap := p.distance_to(edge)
				if gap>distance or gap<0.0001: continue
				var q := edge+(edge-p).normalized()*0.3
				if not _on_parking(q) and not _tree_on_road(q) and not _tree_on_walk(q):
					distance=gap
					best=q
	return best

# What stands on the ground within these bounds: the asphalt of a lot stops there. Fluor Field's footprint is a square round the
# whole park, which cut a corner out of the lot on Main Street; its real outline and stands count here.
func _lot_blocks(bounds: Rect2) -> Array:
	var out := []
	var seen := {}
	var park: Vector2 = landmarks_xz.get("fluor_field", Vector2.INF)
	for x in range(_gcell(bounds.position).x, _gcell(bounds.end).x+1):
		for z in range(_gcell(bounds.position).y, _gcell(bounds.end).y+1):
			for footprint: PackedVector2Array in bld_grid.get(Vector2i(x,z), []):
				if footprint == _district_keep or seen.has(hash(footprint)): continue
				seen[hash(footprint)] = true
				if footprint.size() == 4 and park.is_finite() and footprint[0].distance_to(footprint[1]) > 150.0 and Geometry2D.is_point_in_polygon(park, footprint):
					if seen.has("park"): continue
					seen["park"] = true
					var stands := PackedVector2Array()
					for i in 24: stands.append(park + (Vector2(0, 43) + Vector2.from_angle(TAU * i / 24.0) * 44.0).rotated(PI * .25))
					var field := PackedVector2Array()
					for q in _ballpark_outline(): field.append(park + q.rotated(PI * .25))
					out.append_array([stands, field, PackedVector2Array([Vector2(-86, -44), Vector2(-70, -44), Vector2(-70, -6), Vector2(-86, -6)].map(func(q): return park + q.rotated(PI * .25)))])
					continue
				if _surface_bounds(footprint).intersects(bounds): out.append(footprint)
	return out

func _parking_surfaces():
	_parking_fit_worst=0.0
	_parking_fit_saved=0
	_parking_grid.clear()
	_parking_holes.clear()
	_parking_bounds.clear()
	_corridor_bays.clear()
	var path := "res://data/parking_lots.json"
	if not FileAccess.file_exists(path): return
	var lots = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not lots is Array: return
	if not OS.has_feature("web"):
		var extra = JSON.parse_string(FileAccess.get_file_as_string("res://data/corridor_parking.json"))
		if extra is Array:
			MOTOR_MILE.add_forecourts(self,extra)
			lots.append_array(extra)
		lots.append(PICKWICK.forecourt())
		lots.append(SUNRIFT.forecourt())
		lots.append_array(EXPO_DRIVE.forecourts())
		lots.append_array(HAYWOOD_MALL.parking())
		lots.append_array(SPINNING_YARD.parking())
	var polys := []
	var islands := []
	lots.append_array(PENDLETON.parking())
	var bank := _berm_foot()
	for lot: Dictionary in lots:
		if lot.get("k", "") != "lot": continue  # garages/unknown parcels are not ground asphalt
		var ring := _clean(lot.get("ring", []))
		if ring.size()>1 and ring[0].distance_squared_to(ring[-1])<0.0025: ring.remove_at(ring.size()-1)
		if ring.size()<3 or Geometry2D.triangulate_polygon(ring).is_empty(): continue
		var inner := []
		for raw in lot.get("holes", []):
			var hole := _clean(raw)
			if hole.size()>1 and hole[0]==hole[-1]: hole.remove_at(hole.size()-1)
			if hole.size()>=3: inner.append(hole)
		var parts: Array = [ring]
		if not bank.is_empty() and _surface_bounds(ring).intersects(_berm_rect):  # no asphalt up the Springer St embankment
			parts = Geometry2D.clip_polygons(ring, bank).filter(func(q): return not Geometry2D.is_polygon_clockwise(q) and _area(q) > 20.0)
		for part: PackedVector2Array in parts:
			# Outer outlines are already inset and simplified around obstacles.
			ring = part if lot.has("cars") else _rounded(part, true)
			if ring.size()<3 or Geometry2D.triangulate_polygon(ring).is_empty(): ring = part
			if Geometry2D.triangulate_polygon(ring).is_empty(): continue
			if lot.has("cars"): _corridor_bays.append_array(lot.cars)
			polys.append(ring)
			var holes := inner.filter(func(h): return Geometry2D.is_point_in_polygon(h[0], ring))
			var id := hash(ring)
			_parking_holes[id] = holes
			islands.append(holes)
			var bounds := _surface_bounds(ring)
			_parking_bounds[id] = bounds.grow(.002)
			var lo := _gcell(bounds.position)
			var hi := _gcell(bounds.end)
			for x in range(lo.x,hi.x+1):
				for z in range(lo.y,hi.y+1): _parking_grid.get_or_add(Vector2i(x,z), []).append(ring)
	_polys("parking",polys,PARKING_LIFT,COL.road)
	_passes[-1].append(islands)
	# December 2026: planted islands and the bays at a lot's edge were bare green shapes on the asphalt. A pale curb runs round
	# them and along the lot's outline (left out where the outline crosses a street: CUT). With lot_curb out of `walkable`
	# (straight runs unsubdivided) and beveled corners, keeping curbs on every lot + island stays light in triangles.
	var curbs := []
	for i in polys.size():
		for ring: PackedVector2Array in [polys[i]] + islands[i]:
			var loop := ring.duplicate() if ring == polys[i] else _rounded(ring, true)
			loop.append(loop[0])
			var runs: Array = [loop]
			for block: PackedVector2Array in _lot_blocks(_surface_bounds(ring)):  # no asphalt inside a building: no curb either
				var left := []
				for run: PackedVector2Array in runs: left.append_array(Geometry2D.clip_polyline_with_polygon(run, block))
				runs = left
			curbs.append_array(runs.filter(func(run): return run.size() > 1 and run[0].distance_to(run[run.size() / 2]) + run[-1].distance_to(run[run.size() / 2]) > .8))
	_ribbons("lot_curb", curbs, .2, PARKING_LIFT + .03, COL.road)
	road_stats.parking_surfaces = polys.size()

var _jhulls := []      # junction patch hulls (PackedVector2Array)
var _jhull_grid := {}  # 32 m cell -> indices into _jhulls
func _in_jhull(q: Array) -> bool:  # every point of q inside one junction patch
	if _jhulls.is_empty():
		return false
	for hi: int in _jhull_grid.get(_cell(q[0]), []):
		var h: PackedVector2Array = _jhulls[hi]
		if q.all(func(v: Vector2) -> bool: return Geometry2D.is_point_in_polygon(v, h)):
			return true
	return false

# A straight continuation is not a crossing street. Counting the opposite
# arm in the bevel length blanked 46 m of paint at a 6 m side street.
# Keep the original approach distances for signals, including the wider
# poles' setback. Only shorten the plain asphalt on surveyed through arms.
func _through_reach(a: Array, arms: Array, ways: Array, reach: float) -> float:
	if a[4] < 6.0 or a[5] not in ["roads_primary", "roads_secondary"]: return reach
	var way: Array = ways[a[0]]
	var pts: PackedVector2Array = way[0]
	var key := _paint_key(pts[a[1]], pts[a[1] + a[2]])
	if _arterial_paint.get(a[5], {}).get(key, 0) < 14: return reach
	var crossing := 0.0
	var through := false
	for b in arms:
		if b == a: continue
		var cos_angle: float = a[3].dot(b[3])
		if cos_angle < -0.94 and way[6] == ways[b[0]][6]:
			through = true
			continue
		# Along this curb the far corner of an oblique side road lies
		# (other half width + own half width * abs(cos)) / abs(sin) away.
		var sine := absf(a[3].cross(b[3]))
		if sine < 0.5: return reach
		crossing = maxf(crossing, (b[4] + a[4] * absf(cos_angle)) / sine)
	return minf(reach, crossing + 1.5) if through and crossing > 0.0 else reach

func _junctions(ways: Array):
	_jgrid.clear()
	_jhulls.clear()
	_jhull_grid.clear()
	street_props.clear()
	_main_signal_specs.clear()
	_street_blades.clear()
	_wire_signals.clear()
	# Delay just the reviewed signals until every split arm and hull is known.
	var reviewed := {}
	if not OS.has_feature("web"):
		for layout: Dictionary in WIRE_SIGNALS.OUTER:
			for p: Vector2 in layout.nodes: reviewed[p] = []
	var inc := {}  # vertex (10 cm) -> [[way, vertex index], ...]
	for wi in ways.size():
		var pts: PackedVector2Array = ways[wi][0]
		for i in pts.size():
			inc.get_or_add(Vector2i((pts[i] * 10.0).round()), []).append([wi, i])
	var mst: Vector2 = landmarks_xz.get("main_street", Vector2.ZERO)
	var tr_mst: Vector2 = landmarks_xz.get("travelers_rest_main_st", Vector2.INF)
	var patches := []
	var cws := {"crosswalk": [[], []], "crosswalk_brick": [[], []]}
	var cw_placed: Array[Vector2] = []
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
			var bevel := _through_reach(a, arms, ways, reach)
			if bevel < reach:
				at = _walk_pts(ways[a[0]][0], a[1], a[2], bevel)
			# At Anderson and Vardry the straight-through arms push the
			# asphalt bevel into the northwest sidewalk. Shorten just the
			# patch, keeping the surveyed lanes, crossings and signal stops.
			if p.distance_squared_to(ANDERSON_VARDRY) < .01 and (a[3].x < -.9 or a[3].y < -.75):
				at = _walk_pts(ways[a[0]][0], a[1], a[2], reach - 1.2)
			hull.append(at[0] + at[1].orthogonal() * a[4])
			hull.append(at[0] - at[1].orthogonal() * a[4])
		hull = Geometry2D.convex_hull(hull)
		if hull.size() > 1 and hull[0] == hull[-1]:
			hull.remove_at(hull.size() - 1)
		if hull.size() >= 3:
			patches.append(hull)
			var hr := Rect2(hull[0], Vector2.ZERO)
			for q in hull:
				hr = hr.expand(q)
			var c0 := _cell(hr.position)
			var c1 := _cell(hr.end)
			for cx in range(c0.x, c1.x + 1):
				for cz in range(c0.y, c1.y + 1):
					_jhull_grid.get_or_add(Vector2i(cx, cz), []).append(_jhulls.size())
			_jhulls.append(hull)
			_butt_ends[_butt_key(p)] = "*junction"  # every street ending here ends square: the patch is the surface
		if reviewed.has(p):
			reviewed[p] = arms
		else:
			_junction_props(p, arms, ways, p.distance_to(mst) < DOWNTOWN_R)
		if p.distance_to(mst) > DOWNTOWN_R:
			# Travelers Rest downtown streetscape (S Poinsett Hwy, Center/McElhaney, Roe Rd):
			# brick-red crosswalks with solid white borders across full carriageway, clear of SRT.
			if p.distance_to(tr_mst) < 900.0 and _signal_near(p):
				var tr_drive := arms.filter(func(a): return not a[5] in ["roads_pedestrian", "roads_cycleway"])
				if tr_drive.size() >= 3 and tr_drive.any(func(a): return a[5] == "main_st") and not tr_drive.any(func(a): return a[5] == "roads_residential"):
					for a in tr_drive:
						if ways[a[0]][0].size() < 2:
							continue
						var along := TR_SIGNALS.crosswalk_along(a, tr_drive, CROSSWALK_W)
						var at: Array = _walk_pts(ways[a[0]][0], a[1], a[2], along)
						if at[0].distance_to(p) < 5.0:
							continue
						var nrm: Vector2 = at[1].orthogonal()
						var half: float = a[4] - 0.2
						var clear := not _on_trail(at[0])
						if clear:
							for sd in [-1.0, 1.0]:
								for td in [-1.0, 1.0]:
									if _on_trail(at[0] + nrm * (half * sd) + at[1] * (CROSSWALK_W * 0.5 * td)):
										clear = false
										break
								if not clear:
									break
						if not clear:
							continue
						var overlap := false
						for prev_cw: Vector2 in cw_placed:
							if prev_cw.distance_squared_to(at[0]) < (CROSSWALK_W * 0.95) * (CROSSWALK_W * 0.95):
								overlap = true
								break
						if overlap:
							continue
						cw_placed.append(at[0])
						cws.crosswalk_brick[0].append(PackedVector2Array([at[0] - nrm * half, at[0] + nrm * half]))
						cws.crosswalk_brick[1].append(CROSSWALK_W)
			continue
		# Only real street intersections (>= 3 drivable road arms) get downtown
		# crosswalks and curb extensions; cycleway/footpath spurs on a straight
		# street (e.g. W Broad St) otherwise emit a second overlapping crosswalk.
		var drive_arms := arms.filter(func(a): return not a[5] in ["roads_pedestrian", "roads_cycleway"])
		if drive_arms.size() < 3:
			continue
		var main := drive_arms.any(func(a): return a[5] == "main_st")
		if main:
			main_junctions.append(p)
		for a in drive_arms:
			if a[5] in ["roads_pedestrian", "roads_cycleway", "roads_unclassified"] or ways[a[0]][0].size() < 2:
				continue
			var at: Array = _walk_pts(ways[a[0]][0], a[1], a[2], a[7] + CROSSWALK_W / 2.0)
			if at[0].distance_to(p) < a[7]:
				continue  # a stub shorter than the patch
			var overlap := false
			for prev_cw: Vector2 in cw_placed:
				if prev_cw.distance_squared_to(at[0]) < (CROSSWALK_W * 0.95) * (CROSSWALK_W * 0.95):
					overlap = true
					break
			if overlap:
				continue
			cw_placed.append(at[0])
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
			var g: Array = cws["crosswalk"]  # all Main St carriageway stays asphalt; crossings are painted continental bars
			g[0].append(PackedVector2Array([at[0] - nrm * half, at[0] + nrm * half]))
			g[1].append(CROSSWALK_W)
	if not reviewed.is_empty():
		for layout: Dictionary in WIRE_SIGNALS.OUTER:
			var site := WIRE_SIGNALS.outer_plan(self, layout, reviewed, ways)
			if not site.is_empty(): _wire_signal_add(site)
			for p: Vector2 in layout.nodes:
				_junction_props(p, reviewed[p], ways, false, not site.is_empty())
	# Mid-block promenades across Heritage Green Place.
	for centre: Vector2 in GREEN.CROSSINGS:
		var span: Vector2 = GREEN.ACROSS * (GREEN.KERB + .01)
		cws.crosswalk[0].append(PackedVector2Array([centre-span, centre+span]))
		cws.crosswalk[1].append(3.06)
	_polys("junction", patches, Y.roads + JUNCTION_LIFT, COL.road)
	for k in cws:
		_ribbons(k, cws[k][0], cws[k][1], Y.roads + CROSSWALK_ROAD_LIFT, COL.road, true, 0.0, 1.0)
	_polys("bulbout", bulbs, Y.main_walk + 0.004, COL.road)
	road_stats.junctions = patches.size()
	road_stats.crosswalks = cws.crosswalk[0].size()
	road_stats.brick_crosswalks = cws.crosswalk_brick[0].size()
	road_stats.curb_extensions = n_bulb

# Trail junctions (world-content round: "trail-to-trail junction clipping at the perpendicular spur near Rusty"): where a
# trail line ends on another (a T or a Y) or three or more trail arms meet, a plain asphalt patch (trail.gdshader, no
# markings) 2 cm over the ribbons, the convex hull of each arm's edge at the reach the other arms need (as the street
# junction patches), so edge lines and centre dashes stop at the mouth instead of crossing each other.
var trail_junctions := PackedVector2Array()
var _mayberry_apron := PackedVector2Array()
func _trail_junctions(w: Dictionary):
	trail_junctions.clear()
	_mayberry_apron.clear()
	_mayberry_clear.clear()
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
			# The lawn loop and the west plaza already have continuous paving.
			if Rect2(316.,449.,44.,19.).has_point(cp) or cp.distance_squared_to(Vector2(243.9,394.2)) < .01: continue
			if cp.distance_squared_to(UNITY_TRAIL_BRIDGES.WILLARD_JOIN) < .01:
				continue  # the bridge's own landing paves this one, clear of the crossing paint
			if cp.distance_squared_to(UNITY_GROUNDS.MAYBERRY_FORK) < .01 and arms.size() == 3:
				_mayberry_apron = UNITY_GROUNDS.mayberry_apron(arms)
				patches.append(_mayberry_apron)
				_mayberry_clear = Geometry2D.offset_polygon(_mayberry_apron, .95)[0]
				continue
			var hull := PackedVector2Array()
			var hw := 2.05
			for a: Vector2 in arms:
				var reach := 0.0
				for b: Vector2 in arms:
					if b != a:
						reach = maxf(reach, hw / maxf(absf(a.cross(b)), 0.35))
				reach = minf(reach, 4.0) + 0.5  # b39: was 7 m: a narrow Y (Cleveland Park, (735, 426)) became a 15 m asphalt slab over the wedge of lawn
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
# The trail over a street: the crossing ribbon is at road level (+ 3 cm, like a downtown crosswalk) and the trail (ribbon
# and the rider's / walker's lift) eases down to it over XING_BLEND m from the road's edge, instead of a 17 cm raised table.
const XING_BLEND := 6.0
var _trail_x := {}  # 32 m cell -> [[crossing point, trail direction, half length along the trail], ...]
func _trail_x_lift(q: Vector2) -> float:  # the trail's height over the terrain within a crossing's reach, else -1
	var best := -1.0  # b36: the lowest of every crossing reaching q (two streets a few metres apart: the first one's ramp
	for e: Array in _trail_x.get(_cell(q), []):  # put a 14 cm step into the trail where the second one's core began)
		var d: Vector2 = q - e[0]
		var s := absf(d.dot(e[1]))
		if s < float(e[2]) + XING_BLEND and absf(d.dot(e[1].orthogonal())) < 3.2:
			var l := lerpf(Y.roads + CROSSWALK_ROAD_LIFT, Y.trail, smoothstep(0.0, 1.0, (s - float(e[2])) / XING_BLEND))
			best = l if best < 0.0 else minf(best, l)
	# The uphill end of the Church Street ramp overlaps the approach
	# to trail 58. Keep the paint in the crosswalk at its original level.
	if best > Y.roads + CROSSWALK_ROAD_LIFT and q.distance_squared_to(SURVIVORS.CHURCH_ENTRY) < 36.:
		best = minf(best, SURVIVORS.entry_lift(q, Y.trail))
	return best

func _trail_lift(xz: Vector2) -> float:
	if not _trail_x.is_empty():
		var xl := _trail_x_lift(xz)
		if xl >= 0.: return xl
	if SURVIVORS.near_entry(xz): return SURVIVORS.entry_lift(xz, Y.trail)
	if falls != null and FALLS_APPROACH.has_point(xz) and _falls_join_distance(xz) < FALLS_RUNOUT:
		var bed: float = terrain.height(xz.x, xz.y)
		return _falls_trail_join_y(xz, bed + Y.trail) - bed
	return Y.trail

# b36 crossings helper (Bennett: "trail and road crossings not glitchy"): one surface owns each crossing patch. A street
# crossing: the crosswalk (paint, Y.roads + 3 cm, exactly the trail's 4 m) owns |s| < reach and the trail ribbon is cut
# out there (_trail_x_split / _trail_x_core: it was drawn at the same height over the whole crosswalk, coplanar flicker).
# A pedestrian / cycleway path crossing: no paint; the trail itself (markings on) owns it, lowered to path + 3 cm.
# In every core the road, paint and trail triangles are clipped to the terrain's own triangles (_xing_exact), so the
# 3 cm layer gap is real everywhere, not 3 cm minus two drape errors. Every _cw cell along a trail segment is searched
# (the midpoint's 64 m cell alone missed long segments: those crossings kept the trail 17 cm over the road).
func _trail_crossings(w: Dictionary):
	var lines := []
	var hits := {}  # 32 m cell -> crossing points (one crossing per 3 m: doubled OSM ways / trail lines)
	_trail_x = {}
	for idx in w.get("srt", []):
		var line: Array = w.trail[idx]
		for i in line.size() - 1:
			var a := _v2(line[i])
			var b := _v2(line[i + 1])
			if a.distance_to(b) < 0.05:
				continue
			var t := (b - a).normalized()
			var lo := _gcell(Vector2(minf(a.x, b.x), minf(a.y, b.y)))
			var hi := _gcell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)))
			var seen_e := {}
			for gx in range(lo.x, hi.x + 1):
				for gz in range(lo.y, hi.y + 1):
					for e in _cws(Vector2i(gx, gz)):
						if e[3] == "zone" or seen_e.has(e):
							continue
						seen_e[e] = true
						var hit = Geometry2D.segment_intersects_segment(a, b, e[0], e[1])
						if hit == null or _in_falls(hit) or _on_bridge(hit) >= 0 or in_tunnel(hit) or hit.distance_to(Vector2(-38.4, -27.0)) < 15.0:
							continue  # under a street (the Springer St tunnel): no crossing
						if not is_nan(bridge_deck_top(hit)) and bridge_deck_top(hit) > surface_y(hit, true) + 2.0:
							continue  # the street passes over on its deck
						var sn := absf(t.cross((e[1] - e[0]).normalized()))
						if sn < 0.12:
							continue  # running along the street, not across it
						var dup := false
						for q: Vector2 in hits.get(_cell(hit), []):
							dup = dup or q.distance_to(hit) < 3.0
						if dup:
							continue
						var hc := _cell(hit)
						for cx in range(hc.x - 1, hc.x + 2):
							for cz in range(hc.y - 1, hc.y + 2):
								hits.get_or_add(Vector2i(cx, cz), []).append(hit)
						# a shallow crossing (under ~20 deg) gets no paint (a 20 m diagonal crosswalk): the trail owns it, lowered
						var paint: bool = e[3] not in ["roads_pedestrian", "roads_cycleway"] and sn >= 0.35
						var reach: float = minf(e[2] / sn + 0.3, 24.0)
						if paint:
							lines.append(PackedVector2Array([hit - t * reach, hit + t * reach]))
						for cx in range(hc.x - 1, hc.x + 2):
							for cz in range(hc.y - 1, hc.y + 2):
								_trail_x.get_or_add(Vector2i(cx, cz), []).append([hit, t, reach, paint])
	# a trail line that ends on a street (a spur, a trailhead lane): lowered onto it the same way (no paint), not
	# left 17 cm over the asphalt
	for idx in w.get("srt", []):
		var line2 := _clean(w.trail[idx])
		if line2.size() < 2:
			continue
		# Haywood's and Verdae's access paths meet the sidewalks, even within 2 m of a curb.
		if (_haywood_overpass and OVERPASSES.access(line2)) or (_verdae_overpass and VERDAE.access(line2)): continue
		for end in [[line2[0], line2[1]], [line2[line2.size() - 1], line2[line2.size() - 2]]]:
			var p: Vector2 = end[0]
			var t2: Vector2 = (p - end[1]).normalized()
			if _in_falls(p) or in_tunnel(p) or _on_bridge(p) >= 0:
				continue
			var on := false
			for e in _cws(_gcell(p)):
				if e[3] != "zone" and p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < float(e[2]) + 2.0:
					on = true
					break
			var dup := false
			for q: Vector2 in hits.get(_cell(p), []):
				dup = dup or q.distance_to(p) < 6.0
			if not on or dup:
				continue
			var hc2 := _cell(p)
			for cx in range(hc2.x - 1, hc2.x + 2):
				for cz in range(hc2.y - 1, hc2.y + 2):
					hits.get_or_add(Vector2i(cx, cz), []).append(p)
					_trail_x.get_or_add(Vector2i(cx, cz), []).append([p, t2, 2.5, false])
			road_stats.trail_end_on_street = int(road_stats.get("trail_end_on_street", 0)) + 1
	_ribbons("crosswalk", lines, 4.0, Y.roads + CROSSWALK_ROAD_LIFT, COL.road, false, 0.0, 1.0)
	road_stats.trail_crossings = lines.size()
	# Main St's raised walks (downtown, Travelers Rest) stop at the trail's edges: where the SRT crosses Main St its
	# ribbon cut through the 17 cm walk (a kerb on the trail's own line, the walk and the eased trail interleaving).
	# The trail's 4 m strip is a clip polygon for the raised walks there, like a carriageway.
	var walk_cuts := 0
	for idx in w.get("srt", []):
		var line: Array = w.trail[idx]
		for i in line.size() - 1:
			var a := _v2(line[i])
			var b := _v2(line[i + 1])
			if a.distance_to(b) < 0.05:
				continue
			var lo := _gcell(Vector2(minf(a.x, b.x), minf(a.y, b.y)))
			var hi := _gcell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)))
			var near := false
			for gx in range(lo.x, hi.x + 1):
				for gz in range(lo.y, hi.y + 1):
					for e in _cws(Vector2i(gx, gz)):
						if e[3] != "zone" or near:
							continue
						var d := minf(minf(a.distance_to(Geometry2D.get_closest_point_to_segment(a, e[0], e[1])), b.distance_to(Geometry2D.get_closest_point_to_segment(b, e[0], e[1]))),
							minf(e[0].distance_to(Geometry2D.get_closest_point_to_segment(e[0], a, b)), e[1].distance_to(Geometry2D.get_closest_point_to_segment(e[1], a, b))))
						near = d < float(e[2]) + 2.5 or Geometry2D.segment_intersects_segment(a, b, e[0], e[1]) != null
			var under_deck := false  # the trail passing beneath a street's grade / deck: the walks up there are not on its line
			for q in [a, b, (a + b) * 0.5]:
				under_deck = under_deck or in_tunnel(q) or absf(surface_y(q, false) - surface_y(q, true)) > 0.5
			if near and not under_deck and not _in_falls((a + b) * 0.5) and (a + b).distance_to(Vector2(-76.8, -54.0)) > 160.0:
				var n := (b - a).normalized().orthogonal() * 2.05
				_walk_register_road_poly(PackedVector2Array([a - n, b - n, b + n, a + n]))
				walk_cuts += 1
	road_stats.trail_walk_cuts = walk_cuts
	road_stats.trail_path_crossings = int(road_stats.get("trail_path_crossings", 0))
	for k in _trail_x:
		for e: Array in _trail_x[k]:
			if not e[3] and _cell(e[0]) == k:
				road_stats.trail_path_crossings += 1

# b40 HERO: south of Falls Park the SRT (Mayberry St to the Falls district's tier slab) rode the graded raster with a 1.9 m
# V-notch at (-53.5, 155.7) and a 1.4 m step in 3 m at (-63, 138) (b39 check_b39_world "Falls south dip": path_grade pins
# the trail to the DEM within 3 m of the Falls water). One even ramp between the two good ends (read off the edited
# raster), full within 3.5 m of the centreline, feathered out by 9 m. After path_grade / _xing_grade, before Terrain3D.
const FALLS_SRT_SOUTH := [Vector2(-50.31, 162.52), Vector2(-52.0, 158.3), Vector2(-57.3, 148.7), Vector2(-63.66, 137.36)]
func _falls_srt_south_grade():
	if terrain == null or terrain.img == null:
		return
	var img: Image = terrain.img
	var line: Array = FALLS_SRT_SOUTH
	var ss := [0.0]
	for k in range(1, line.size()):
		ss.append(ss[k - 1] + (line[k] as Vector2).distance_to(line[k - 1]))
	var total: float = ss[ss.size() - 1]
	var y0: float = terrain._base_height(line[0].x, line[0].y)
	var y1: float = terrain._base_height(line[line.size() - 1].x, line[line.size() - 1].y)
	var origin: Vector2 = terrain.origin
	var px: float = terrain.px
	var lo := Vector2i(((Vector2(-76.0, 128.0) - origin) / px).floor())
	var hi := Vector2i(((Vector2(-38.0, 172.0) - origin) / px).ceil())
	var targets := {}
	for j in range(maxi(lo.y, 0), mini(hi.y + 1, img.get_height())):
		for i in range(maxi(lo.x, 0), mini(hi.x + 1, img.get_width())):
			var p := origin + Vector2(i, j) * px
			var best := INF
			var bs := 0.0
			for k in line.size() - 1:
				var q := Geometry2D.get_closest_point_to_segment(p, line[k], line[k + 1])
				if p.distance_to(q) < best:
					best = p.distance_to(q)
					bs = ss[k] + q.distance_to(line[k])
			if best >= 9.0 or bs <= 0.0 or bs >= total:
				continue
			var wgt := (1.0 - smoothstep(3.5, 9.0, best)) * minf(1.0, minf(bs, total - bs) / 3.0)
			targets[Vector2i(i, j)] = lerpf(img.get_pixel(i, j).r, lerpf(y0, y1, bs / total), wgt)
	for at: Vector2i in targets:
		img.set_pixelv(at, Color(targets[at], 0.0, 0.0))
	stats.falls_srt_south_px = targets.size()

# b36 crossings helper: the trail's approach to a street, graded. tools/osm railbed_grade pins the bed to the raw 4 m
# DEM for 6 m either side of a street, so the trail dived through the street's ditches / kerb humps there (20-40 cm, up
# to 2 m at Cleveland Park's Woodland Way): a bike was launched off them. Before Terrain3D loads the raster (as
# _path_grade_apply), each at-grade crossing's two approaches (XING_GRADE m from the carriageway's edge, the trail's 3.5 m
# corridor, feathered to 6.5 m) ease from the street-edge height to the bed beyond with a smoothstep; carriageway pixels
# are left alone (no dent in the street). Everything (the collider, the drawn terrain, the ribbons) reads the raster.
# b40 TRAIL2: the SRT levelled across (Bennett's bar: a calm ride, not a tilted one) where tools/osm/path_grade.py leaves
# the raster alone: the Paperclip switchbacks (osm_to_world walled them into the hillside: up to 100 % across the 4 m
# ribbon), terrain.gd's runtime zones (the park42 ridge smoothing by Willard St / the Spinx west approach, and S Main St's
# dam and slot by RiverPlace), and Willard St's rail-exception stretch beside the ridge. Runs last, on the edited raster,
# before Terrain3D loads it. Along each SRT line in a zone the centreline height (the raster, a 7-sample running mean) is
# carried flat across SRT_LEVEL_FLAT m either side, feathered back to the ground by SRT_LEVEL_FEATHER; a pixel takes the
# nearest centreline sample (switchback legs side by side keep their own levels, the bank between them takes the step).
# Left alone: road crossings (a carriageway within its half width + 2 m of the centreline), the Falls Park footprint, the
# S Main St arch opening (the Falls district benches carry the trail there).
# b41 TRAIL3: the Paperclip (paperclip.gd): its constant-grade deck and the raster cut under it, before _srt_level_across
# (which then leaves the deck's samples alone) and before Terrain3D loads the raster.
func _paperclip_prepare():
	paperclip = PAPERCLIP.new()
	paperclip.prepare(world_json, terrain, ROAD_W)
	stats.paperclip = paperclip.stats
	if not paperclip.ok:
		paperclip = null

const SRT_LEVEL_ZONES := [[Vector2(1680.0, -625.0), 360.0], [Vector2(-1380.0, -976.0), 110.0], [Vector2(-22.0, -49.0), 110.0],
	[Vector2(-1445.0, -1065.0), 45.0], [Vector2(-1335.0, -2285.0), 135.0]]  # (last: Hampton Station's pad feather, _lm_pad_grade)
const SRT_LEVEL_FLAT := 7.7    # m (b41 TRAIL3: was 4.5): every corner of a 4 m cell the ribbon's edge lies in (2 + 4 * sqrt(2))
const SRT_LEVEL_FEATHER := 11.0 # m: back to the ground (was 8.5)
const SRT_LEVEL_STEP := 2.0
func _srt_level_across():
	stats.srt_level = {"samples": 0, "px": 0, "max_dy": 0.0}
	var t0 := Time.get_ticks_usec()
	if terrain == null or terrain.img == null or world_json.is_empty():
		return
	var img: Image = terrain.img
	var origin: Vector2 = terrain.origin
	var px: float = terrain.px
	var in_zone := func(p: Vector2) -> bool:
		for z in SRT_LEVEL_ZONES:
			if p.distance_to(z[0]) < z[1]: return true
		return false
	# carriageways near the zones (world.json roads; the road net is not built yet)
	var zr := Rect2(SRT_LEVEL_ZONES[0][0], Vector2.ZERO)
	for z in SRT_LEVEL_ZONES:
		zr = zr.merge(Rect2(z[0] - Vector2.ONE * z[1], Vector2.ONE * z[1] * 2.0))
	var near_zone := func(line: Array) -> bool:  # a vertex within a zone's radius + 60 m (vertices are < 120 m apart)
		for q in line:
			var v := _v2(q)
			if not zr.grow(60.0).has_point(v): continue
			for z in SRT_LEVEL_ZONES:
				if v.distance_to(z[0]) < z[1] + 60.0: return true
		return false
	var roads := []  # [a, b, half width + 2]
	var road_grid := {}  # 16 m cell -> road segment indices
	for r in world_json.get("roads", []):
		var pts: Array = r.pts
		if pts.size() < 2 or not (zr.grow(1500.0).has_point(_v2(pts[0])) or zr.grow(1500.0).has_point(_v2(pts[pts.size() - 1]))) or not near_zone.call(pts):
			continue
		var hw: float = float(ROAD_W.get(str(r.get("class", "")), 6.0)) * 0.5 + 2.0
		for i in pts.size() - 1:
			var a := _v2(pts[i])
			var b := _v2(pts[i + 1])
			var rr := Rect2(a, Vector2.ZERO).expand(b).grow(hw)
			if not rr.intersects(zr):
				continue
			for x in range(floori(rr.position.x / 16.0), floori(rr.end.x / 16.0) + 1):
				for z in range(floori(rr.position.y / 16.0), floori(rr.end.y / 16.0) + 1):
					road_grid.get_or_add(Vector2i(x, z), []).append(roads.size())
			roads.append([a, b, hw])
	var falls_inv := Basis(Vector3.UP, deg_to_rad(188.0))  # falls_park (0, 95.6), heading 188 (landmarks.json)
	var samples := []  # [p, level]
	for li in world_json.get("srt", []):
		var line: Array = world_json.trail[int(li)]
		if not near_zone.call(line):
			continue
		var pts := []
		for i in line.size() - 1:
			var a := _v2(line[i])
			var b := _v2(line[i + 1])
			var n := maxi(1, ceili(a.distance_to(b) / SRT_LEVEL_STEP))
			for k in n:
				pts.append(a.lerp(b, float(k) / n))
		if line.size() > 0: pts.append(_v2(line[line.size() - 1]))
		var hs := PackedFloat32Array()
		for p: Vector2 in pts:
			hs.append(terrain._base_height(p.x, p.y) if zr.grow(20.0).has_point(p) else 0.0)
		for k in pts.size():
			var p: Vector2 = pts[k]
			if not in_zone.call(p):
				continue
			var keep := false
			var lf: Vector3 = falls_inv * Vector3(p.x, 0.0, p.y - 95.6)
			keep = keep or absf(lf.x) < FALLS_HALF.x + 4.0 and absf(lf.z) < FALLS_HALF.y + 4.0  # the trail passes only the model's lower part
			keep = keep or paperclip != null and paperclip.near(p, 0.5)  # b41 TRAIL3: the deck carries it (its raster cut stays)
			for ri in road_grid.get(Vector2i(floori(p.x / 16.0), floori(p.y / 16.0)), []):
				if keep: break
				var e: Array = roads[ri]
				keep = p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < e[2]
			if keep:  # a marker: pixels nearest to it stay as they are
				samples.append([p, NAN])
				continue
			var s := 0.0
			var c := 0
			for j in range(maxi(0, k - 3), mini(pts.size(), k + 4)):
				s += hs[j]
				c += 1
			samples.append([p, s / c])
	if samples.is_empty():
		return
	var grid := {}  # 12 m cell -> sample indices
	for i in samples.size():
		var p: Vector2 = samples[i][0]
		grid.get_or_add(Vector2i(floori(p.x / 12.0), floori(p.y / 12.0)), []).append(i)
	var done := {}
	var reach := 1  # 12 m cells: +-1 covers the 11 m feather from anywhere in a cell
	for i in samples.size():
		var p: Vector2 = samples[i][0]
		var lo := Vector2i(((p - Vector2.ONE * SRT_LEVEL_FEATHER - origin) / px).floor())
		var hi := Vector2i(((p + Vector2.ONE * SRT_LEVEL_FEATHER - origin) / px).ceil())
		for j in range(maxi(lo.y, 0), mini(hi.y + 1, img.get_height())):
			for ii in range(maxi(lo.x, 0), mini(hi.x + 1, img.get_width())):
				var at := Vector2i(ii, j)
				if done.has(at):
					continue
				done[at] = true
				var q := origin + Vector2(ii, j) * px
				if paperclip != null and paperclip.near(q, PAPERCLIP.STRICT):
					continue  # b41 TRAIL3: the Paperclip deck's raster cut (its ends meet the levelled trail at the bed)
				var best := INF
				var lvl := 0.0
				var cq := Vector2i(floori(q.x / 12.0), floori(q.y / 12.0))
				for dx in range(-reach, reach + 1):
					for dz in range(-reach, reach + 1):
						for si in grid.get(cq + Vector2i(dx, dz), []):
							var d: float = q.distance_squared_to(samples[si][0])
							if d < best:
								best = d
								lvl = samples[si][1]
				best = sqrt(best)
				if best >= SRT_LEVEL_FEATHER or is_nan(lvl):
					continue
				var wgt := 1.0 - smoothstep(SRT_LEVEL_FLAT, SRT_LEVEL_FEATHER, best)
				var old := img.get_pixel(ii, j).r
				var nv := lerpf(old, lvl, wgt)
				img.set_pixel(ii, j, Color(nv, 0.0, 0.0))
				stats.srt_level.px += 1
				stats.srt_level.max_dy = maxf(stats.srt_level.max_dy, absf(nv - old))
	stats.srt_level.samples = samples.filter(func(e): return not is_nan(e[1])).size()
	stats.srt_level.ms = (Time.get_ticks_usec() - t0) / 1000

# b40 TRAIL2: tools/osm/osm_to_world.py bakes each landmark layout's terrain_flat_pads_godot_m into the heightmap at the
# landmark's placement then. A landmark re-placed later (Hampton Station, set on the SC aerial in b40: the SRT spur and
# Cedar Lane Court ran through its hall) gets the same flattening here, before Terrain3D loads the raster: the pads at
# the raster height under the landmark's origin, feathered to the ground over LM_PAD_FEATHER m (as the pipeline does).
const CIVIC_PADS := ["hyatt_regency","hughes_main_library","greenville_county_museum_of_art",
	"childrens_museum_upstate","upcountry_history_museum","sigal_music_museum"]
const CIVIC_PAVING := .067
const FIELD_HISTORY := Vector2(-83.5,-16.25)
const LM_RUNTIME_PADS := ["sirrine_stadium","fluor_field","hampton_station","swamp_rabbit_cafe","greenville_zoo_gate"] + CIVIC_PADS
const LM_PAD_FEATHER := 12.0
# Field, side ramps and the rounded home stand. Do not take the whole
# stadium AABB. Streets run directly along the outside of these curves.
func _ballpark_outline() -> PackedVector2Array:
	var field := PackedVector2Array()
	field.append(Vector2(-40.8,26.52))
	field.append(Vector2(-77.56,-14.93))
	for q in preload("res://world/landmark_skirts.gd").SPECS.fluor_field.poly:
		if q[1] < -23.: field.append(Vector2(q[0],q[1]))
	field.append(Vector2(77.56,-14.93))
	field.append(Vector2(40.8,26.52))
	return field

# The same ground as strips across the park (its field, stands and ticket plaza), for what only knows rectangles.
func _ballpark_bands() -> Array:
	var field := _ballpark_outline()
	var out := []
	for i in range(-12, 10):
		var z := i * 10.0
		var lo := INF
		var hi := -INF
		for x in range(-90, 91, 3):
			for dz in [0.0, 5.0, 10.0]:
				var q := Vector2(x, z + dz)
				if _ballpark_edge(q, field) > 3.0 and not Rect2(-87., -45., 18., 40.).has_point(q): continue
				lo = minf(lo, x - 1.5)
				hi = maxf(hi, x + 1.5)
		if hi > lo: out.append(Rect2(lo, z, hi - lo, 10.0))
	return out

func _ballpark_edge(q: Vector2, outline: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(q,outline): return 0.
	var d := maxf(0.,q.distance_to(Vector2(0,43))-44.)
	for i in outline.size():
		d = minf(d,q.distance_to(Geometry2D.get_closest_point_to_segment(q,outline[i-1],outline[i])))
	return d

func _lm_pad_grade():
	if terrain == null or terrain.img == null:
		return
	var img: Image = terrain.img
	var origin: Vector2 = terrain.origin
	var px: float = terrain.px
	stats.lm_pad_px = 0
	for lm in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		if not str(lm.id) in LM_RUNTIME_PADS:
			continue
		var js := "res://assets/v2/landmarks/%s_layout.json" % lm.id
		if not FileAccess.file_exists(js):
			continue
		var lay = JSON.parse_string(FileAccess.get_file_as_string(js))
		var pads = lay.get("terrain_flat_pads_godot_m", []) if lay is Dictionary else []
		var rects: Array[Rect2] = []
		var field := PackedVector2Array()
		if lm.id=="sirrine_stadium":
			# The legacy pad ends at the sidelines. The north gate, the
			# south service building and curved stands also meet the turf.
			rects.append_array([Rect2(-60.,-64.,120.,131.),Rect2(-26.,-86.,52.,22.),
				Rect2(-57.,-77.,114.,13.),Rect2(-59.,67.,118.,11.)])
		if lm.id=="fluor_field":
			field = _ballpark_outline()
			rects.append(Rect2(-86.,-44.,16.,38.)) # Main Street ticket plaza
		# The plaza and the retaining walls must end at the same edge.
		if lm.id in CIVIC_PADS:
			var dims: Array = preload("res://world/landmark_skirts.gd").SPECS[lm.id].rect
			rects.append(Rect2(dims[0],dims[1],dims[2]-dims[0],dims[3]-dims[1]))
		# Measured from the café slab, including both side aisles. The
		# racks and the trail-facing patio share the 12 cm raised deck.
		if lm.id=="swamp_rabbit_cafe": rects.append(Rect2(-12.5,-12.,25.,24.))
		if lm.id=="hyatt_regency": rects.append(CIVIC.STAGE_PAD)
		if lm.id=="greenville_zoo_gate": rects.append(Rect2(-14.45,-8.45,28.9,15.4))
		for p in (pads if pads is Array else [pads]):
			if p is Dictionary and p.has("min") and p.has("max"):
				rects.append(Rect2(Vector2(p.min[0], p.min[2]), Vector2.ZERO).expand(Vector2(p.max[0], p.max[2])))
		if rects.is_empty():
			continue
		var c := Vector2(float(lm.x), float(lm.z))
		var h0: float = terrain._base_height(c.x, c.y)
		# The forecourt fronts a higher block than the hotel's loading
		# entrance. Split the difference so both approaches stay rideable.
		if lm.id=="hyatt_regency": h0 += 1.135
		# Split the cut and fill between Briar and Cleveland, preserving
		# the entrance elevation without an 11 m bank across the archway.
		if lm.id=="sirrine_stadium": h0 = -6.5625
		if lm.id in CIVIC_PADS or not field.is_empty(): h0 -= CIVIC_PAVING
		# Every triangle under the authored pad must have flat vertices,
		# including cells straddling its rotated boundary. Flatten a cell
		# diagonal beyond the pad before beginning the outside feather.
		var flat_margin := px * sqrt(2.0)
		var feather := 19.5 if lm.id=="hyatt_regency" else LM_PAD_FEATHER
		if lm.id=="sirrine_stadium": feather=43.
		var reach := 0.0
		for r in rects:
			for k in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)]:
				reach = maxf(reach, k.length())
		reach += flat_margin + feather
		var to_local := Basis(Vector3.UP, deg_to_rad(float(lm.heading_deg)))  # world offset -> model local (the node is Basis(UP, -heading))
		var lo := Vector2i(((c - Vector2.ONE * reach - origin) / px).floor())
		var hi := Vector2i(((c + Vector2.ONE * reach - origin) / px).ceil())
		for j in range(maxi(lo.y, 0), mini(hi.y + 1, img.get_height())):
			for i in range(maxi(lo.x, 0), mini(hi.x + 1, img.get_width())):
				var d3 := Vector3(origin.x + i * px - c.x, 0.0, origin.y + j * px - c.y)
				var l := to_local * d3
				var q := Vector2(l.x, l.z)
				var d := INF if field.is_empty() else _ballpark_edge(q,field)
				for r in rects:
					var dx := maxf(maxf(r.position.x - q.x, q.x - r.end.x), 0.0)
					var dz := maxf(maxf(r.position.y - q.y, q.y - r.end.y), 0.0)
					d = minf(d, Vector2(dx, dz).length())
				d = maxf(0.0,d-flat_margin)
				if d >= feather:
					continue
				var t := smoothstep(0.0, feather, d)
				var old := img.get_pixel(i, j).r
				# Cut the rear bank below the zoo slab without raising the
				# approach under the front stairs and accessible ramp.
				if lm.id == "greenville_zoo_gate" and old < h0:
					t = maxf(t, 1. - smoothstep(-8.45, -3., q.y))
				img.set_pixel(i, j, Color(lerpf(h0, old, t), 0.0, 0.0))
				stats.lm_pad_px += 1

# The 502 m Legacy Park spur crosses Laurel Creek. County hydrography kept the
# channel open in path_grade.py, but this creek is absent from world.json.river.
# Use our 30 m truss on the survey's 29.2 m straight including both landings.
# https://greenvillejournal.com/outdoors-recreation/swamp-rabbit-trail-connector-in-verdaes-legacy-park-opens/
const LAUREL_A := Vector2(5788.9, 2054.0)
const LAUREL_B := Vector2(5807.0, 2031.1)
const LAUREL_CENTER := (LAUREL_A + LAUREL_B) * 0.5
const LAUREL_BED := 2.0

func _legacy_spur(w: Dictionary) -> PackedVector2Array:
	for id in w.get("srt", []):
		var raw: Array = w.trail[id]
		if raw.size() > 5 and _v2(raw[3]) == LAUREL_A and _v2(raw[4]) == LAUREL_B:
			return _clean(raw)
	return PackedVector2Array()

func _grade_legacy_spur(w: Dictionary):
	var line := _legacy_spur(w)
	if line.is_empty(): return
	var img: Image = terrain.img
	var origin: Vector2 = terrain.origin
	var px: float = terrain.px
	var cum := PackedFloat32Array([0.0])
	for i in line.size() - 1: cum.append(cum[-1] + line[i].distance_to(line[i + 1]))
	var start: float = terrain.height(line[0].x, line[0].y)
	var finish: float = terrain.height(line[-1].x, line[-1].y)
	# Use distance along the path, so the long climb to the pond takes
	# its rise steadily instead of doubling the grade in the last 70 m.
	var nearest := {}
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var box := Rect2(a, b - a).abs().grow(14.)
		var lo := Vector2i(((box.position - origin) / px).floor())
		var hi := Vector2i(((box.end - origin) / px).ceil())
		for j in range(maxi(0, lo.y), mini(img.get_height(), hi.y + 1)):
			for k in range(maxi(0, lo.x), mini(img.get_width(), hi.x + 1)):
				var cell := Vector2i(k, j)
				var p := origin + Vector2(cell) * px
				var q := Geometry2D.get_closest_point_to_segment(p, a, b)
				var d := p.distance_to(q)
				if d < 14. and (not nearest.has(cell) or d < nearest[cell].x):
					nearest[cell] = Vector2(d, cum[i] + a.distance_to(q))
	for cell: Vector2i in nearest:
		var sample: Vector2 = nearest[cell]
		var s := sample.y
		# Hold both abutments level over a full raster cell. The centre
		# of the span stays open over the original creek bed.
		if s > cum[3] + 6. and s < cum[4] - 6.: continue
		var y := LAUREL_BED
		if s < cum[3]:
			y = lerpf(start, y, clampf((s - 6.) / (cum[3] - 12.), 0., 1.))
		elif s > cum[4]:
			y = lerpf(y, finish, clampf((s - cum[4] - 6.) / (cum[-1] - cum[4] - 6.), 0., 1.))
		var old := img.get_pixelv(cell).r
		img.set_pixelv(cell, Color(lerpf(y, old, smoothstep(SRT_LEVEL_FLAT, 14., sample.x)), 0., 0.))

# I-85 is clipped at the focus boundary partway across the Reedy.
# The western ends are on the span, not ramps to the riverbed. Both
# carriageways also cross over Parkins Mill Road and the SRT.
const ROAD_SPANS := preload("res://world/road_spans.gd")
const BRIDGE_SECTIONS := preload("res://world/bridge_sections.gd")
const I85_SPANS := ["33418,49289|34080,49148", "34078,48988|33410,49118"]
const I85_BED := -18.0

func _grade_i85():
	# The old draped highway left its embankment across Parkins Mill Road.
	# Carry the road and path through on their valley floor, then blend the
	# paired eastern deck joints into the highway above.
	var center := Vector2(3407.9, 4906.8)
	var axis := Vector2(1., -.21).normalized()
	var corner := Vector2i(((center - terrain.origin) / terrain.px).round())
	var img: Image = terrain.img
	for j in range(-13, 14):
		for i in range(-14, 7):
			var cell := corner + Vector2i(i, j)
			if not Rect2i(Vector2i.ZERO, img.get_size()).has_point(cell): continue
			var d: Vector2 = terrain.origin + Vector2(cell) * terrain.px - center
			var along := d.dot(axis)
			var across := absf(d.cross(axis))
			var lower := maxf(absf(along + 28.) - 14., across - 22.)
			var upper := maxf(absf(along) - 7., across - 21.)
			if upper >= 6. and lower >= 12.: continue
			var old := img.get_pixelv(cell).r
			var bed := lerpf(-24.875, old, smoothstep(0., 12., lower))
			img.set_pixelv(cell, Color(lerpf(I85_BED, bed, smoothstep(0., 6., upper)), 0., 0.))

func _i85_profile(pts: PackedVector2Array, hw: float) -> Dictionary:
	# A pier bent on the narrow bank clear of both the water and the SRT.
	var axis := pts[0].direction_to(pts[1])
	var pier := pts[0].lerp(pts[1], (3358. - pts[0].x) / (pts[1].x - pts[0].x))
	var cols := []
	for side in [-1., 1.]:
		var p: Vector2 = pier + axis.orthogonal() * side * hw * .6
		cols.append([p.x, p.y, terrain.height(p.x, p.y)])
	return {"hw": hw, "y": [I85_BED, I85_BED], "walk_m": 0.,
		"piers": [{"cols": cols, "dir": [axis.x, axis.y], "top": I85_BED}]}

const XING_GRADE := 10.0
var xing_grade_stats := {}
func _xing_grade():
	xing_grade_stats = {"crossings": 0, "px": 0, "skipped": 0, "max_dev": 0.0}
	if terrain == null or terrain.img == null:
		return
	var wj: Dictionary = world_json if world_json is Dictionary and world_json.has("trail") else JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	if not wj is Dictionary or not wj.has("trail"):
		return
	var lines := []
	var cums := []
	var tgrid := {}  # 64 m cell -> [line, segment]
	for l in wj.trail:
		var c := _clean(l)
		if c.size() < 2: continue
		var cum := PackedFloat32Array([0.0])
		for i in c.size() - 1: cum.append(cum[-1] + c[i].distance_to(c[i + 1]))
		var li := lines.size()
		lines.append(c)
		cums.append(cum)
		for i in c.size() - 1:
			var lo := _gcell(Vector2(minf(c[i].x, c[i + 1].x), minf(c[i].y, c[i + 1].y)))
			var hi := _gcell(Vector2(maxf(c[i].x, c[i + 1].x), maxf(c[i].y, c[i + 1].y)))
			for x in range(lo.x, hi.x + 1):
				for z in range(lo.y, hi.y + 1):
					tgrid.get_or_add(Vector2i(x, z), []).append(Vector2i(li, i))
	var i85 := false
	var rsegs := []   # [a, b, half width] of every carriageway (the pixels kept)
	var rgrid := {}
	var xs := []      # [line, arclength, trail dir, reach, road half width, road a, road b]
	var routes := ROAD_SPANS.ribbons(_pg.get("spans", {}), true)
	for r in wj.roads:
		if not ROAD_W.has(r["class"]): continue
		var pts := _clean(r.pts)
		if pts.size() < 2: continue
		var way := _pg_key(pts[0], pts[-1])
		if routes.has(way): pts = _clean(routes[way])
		var hw: float = maxf(float(ROAD_W[r["class"]]) * 0.5, float(r.get("width_m", 0.0)) * 0.5)
		if r.get("name", "") in MAIN: hw = maxf(hw, 8.5)
		var raised: bool = str(r.get("bridge", "")) in ["yes", "viaduct", "movable", "covered"] or str(r.get("tunnel", "")) not in ["", "no"] or int(r.get("layer", 0)) != 0
		if _pg.get("spans", {}).has(way):
			raised = true
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var si := rsegs.size()
			rsegs.append([a, b, hw])
			var lo := _gcell(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * (hw + 8.0))
			var hi := _gcell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * (hw + 8.0))
			for x in range(lo.x, hi.x + 1):
				for z in range(lo.y, hi.y + 1):
					rgrid.get_or_add(Vector2i(x, z), []).append(si)
			if r["class"] == "motorway" and _pg_key(a, b) in I85_SPANS:
				i85 = true
				continue
			if raised: continue
			var seen := {}
			for x in range(_gcell(Vector2(minf(a.x, b.x), minf(a.y, b.y))).x, _gcell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y))).x + 1):
				for z in range(_gcell(Vector2(minf(a.x, b.x), minf(a.y, b.y))).y, _gcell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y))).y + 1):
					for key: Vector2i in tgrid.get(Vector2i(x, z), []):
						if seen.has(key): continue
						seen[key] = true
						var tl: PackedVector2Array = lines[key.x]
						var hit = Geometry2D.segment_intersects_segment(a, b, tl[key.y], tl[key.y + 1])
						if hit == null: continue
						var t: Vector2 = (tl[key.y + 1] - tl[key.y]).normalized()
						var sn := absf(t.cross((b - a).normalized()))
						# the Falls footprint, S Main's underpass (RiverPlace), the Springer St tunnel: their own ground
						if sn < 0.12 or hit.distance_to(Vector2(0.0, 95.6)) < 170.0 or hit.distance_to(Vector2(-38.4, -27.0)) < 90.0 or hit.distance_to(Vector2(43.1, 823.1)) < 90.0:
							continue
						if xs.any(func(e): return (e[7] as Vector2).distance_to(hit) < 3.0): continue
						xs.append([key.x, cums[key.x][key.y] + tl[key.y].distance_to(hit), t, minf(hw / sn + 0.3, 24.0), hw, a, b, hit])
	var img: Image = terrain.img
	var origin: Vector2 = terrain.origin
	var px: float = terrain.px
	var edits := {}  # Vector2i pixel -> [dev, weight]
	for x in xs:
		var line: PackedVector2Array = lines[x[0]]
		var cum: PackedFloat32Array = cums[x[0]]
		var sc: float = x[1]
		var reach: float = x[3]
		var at := func(s: float) -> Array:  # [point, dir] on the line at arclength s (clamped)
			s = clampf(s, 0.0, cum[-1])
			var i := clampi(cum.bsearch(s) - 1, 0, line.size() - 2)
			var L := cum[i + 1] - cum[i]
			return [line[i].lerp(line[i + 1], (s - cum[i]) / L if L > 1e-6 else 0.0), (line[i + 1] - line[i]).normalized()]
		# the profile per side from the untouched raster: h at the street edge and at the far end, dev = profile - bed
		var prof := {}
		var ok := true
		var worst := 0.0
		for sgn in [-1.0, 1.0]:
			var s_in: float = sc + sgn * reach
			var s_out: float = sc + sgn * (reach + XING_GRADE)
			if s_out < 0.0 or s_out > cum[-1]:
				continue  # the line ends at the street: nothing to ease toward
			var pin: Vector2 = at.call(s_in)[0]
			var pout: Vector2 = at.call(s_out)[0]
			var y0: float = terrain.height(pin.x, pin.y)
			var y1: float = terrain.height(pout.x, pout.y)
			var devs := PackedFloat32Array()
			var k := 0
			while k <= int(XING_GRADE * 2.0):
				var f := float(k) / (XING_GRADE * 2.0)
				var q: Vector2 = at.call(s_in + sgn * f * XING_GRADE)[0]
				var d: float = lerpf(y0, y1, smoothstep(0.0, 1.0, f)) - terrain.height(q.x, q.y)
				devs.append(d)
				worst = maxf(worst, absf(d))
				k += 1
			prof[sgn] = devs
		if worst > 2.5 or prof.is_empty():
			xing_grade_stats.skipped += 1  # an embankment / bridge abutment the DEM shows: not a crossing to ease
			continue
		xing_grade_stats.crossings += 1
		xing_grade_stats.max_dev = maxf(xing_grade_stats.max_dev, worst)
		var c: Vector2 = x[7]
		var span: float = reach + XING_GRADE + 7.0
		var i0 := floori((c.x - span - origin.x) / px)
		var i1 := ceili((c.x + span - origin.x) / px)
		var j0 := floori((c.y - span - origin.y) / px)
		var j1 := ceili((c.y + span - origin.y) / px)
		for j in range(maxi(j0, 0), mini(j1, img.get_height() - 1) + 1):
			for i in range(maxi(i0, 0), mini(i1, img.get_width() - 1) + 1):
				var p := origin + Vector2(i, j) * px
				# nearest point of the line near the crossing: arclength and lateral distance
				var best := [INF, 0.0]
				var lo := clampi(cum.bsearch(sc - span) - 1, 0, line.size() - 2)
				var hi := clampi(cum.bsearch(sc + span), 0, line.size() - 2)
				for si in range(lo, hi + 1):
					var cp := Geometry2D.get_closest_point_to_segment(p, line[si], line[si + 1])
					var dd := cp.distance_to(p)
					if dd < best[0]: best = [dd, cum[si] + line[si].distance_to(cp)]
				if best[0] > 6.5: continue
				var off: float = best[1] - sc
				var sgn2 := signf(off)
				if not prof.has(sgn2): continue
				var f2: float = (absf(off) - reach) / XING_GRADE
				if f2 < 0.0 or f2 > 1.0: continue
				var on_road := false
				for si: int in rgrid.get(_gcell(p), []):
					var rs: Array = rsegs[si]
					if p.distance_to(Geometry2D.get_closest_point_to_segment(p, rs[0], rs[1])) < float(rs[2]) + 0.5:
						on_road = true
						break
				if on_road: continue
				var devs2: PackedFloat32Array = prof[sgn2]
				var fi := f2 * (devs2.size() - 1)
				var ki := mini(int(fi), devs2.size() - 2)
				var dev := lerpf(devs2[ki], devs2[ki + 1], fi - ki)
				var wgt := 1.0 - smoothstep(3.5, 6.5, best[0])
				var key := Vector2i(i, j)
				if wgt > float(edits.get(key, [0.0, 0.0])[1]):
					edits[key] = [dev, wgt]
	for key: Vector2i in edits:
		var e: Array = edits[key]
		img.set_pixel(key.x, key.y, Color(img.get_pixel(key.x, key.y).r + float(e[0]) * float(e[1]), 0.0, 0.0))
	xing_grade_stats.px = edits.size()
	xing_grade_stats.max_dev = snappedf(xing_grade_stats.max_dev, 0.01)
	_grade_legacy_spur(wj)
	if i85: _grade_i85()

# The crossing core (|s| < reach, within the trail's corridor) of a painted crossing: the crosswalk owns it.
func _trail_x_core(q: Vector2, grow := 0.0) -> bool:  # grow: a join fan's radius (its disc reaching into the core)
	for e: Array in _trail_x.get(_cell(q), []):
		if e.size() > 3 and not e[3]:
			continue
		var d: Vector2 = q - e[0]
		if absf(d.dot(e[1])) < float(e[2]) + grow and absf(d.dot(e[1].orthogonal())) < 3.2 + grow:
			return true
	return false

# Within 12 m of a trail junction patch (_trail_junctions): the trail ribbon under it follows the terrain triangles exactly.
var _tj_cells := {}
var _tj_n := -1
func _tj_near(q: Vector2) -> bool:
	if trail_junctions.is_empty():
		return false
	if _tj_n != trail_junctions.size():
		_tj_n = trail_junctions.size()
		_tj_cells = {}
		for j in trail_junctions:
			_tj_cells.get_or_add(_cell(j), []).append(j)
	var c := _cell(q)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for j: Vector2 in _tj_cells.get(c + Vector2i(dx, dz), []):
				if j.distance_squared_to(q) < 144.0:
					return true
	return false

# Near a crossing core (any kind, + 0.5 m): ribbons there are clipped to the terrain triangles exactly.
func _xing_exact(q: Vector2) -> bool:
	for e: Array in _trail_x.get(_cell(q), []):
		var d: Vector2 = q - e[0]
		if absf(d.dot(e[1])) < float(e[2]) + 0.5 and absf(d.dot(e[1].orthogonal())) < 3.5:
			return true
	return false

# The trail ribbon's pieces of segment a-b ([t0, t1] lists) split where they enter / leave a painted core, so the cut
# is the crosswalk's end line exactly (no overlap, no gap).
func _trail_x_split(a: Vector2, b: Vector2, pieces: Array) -> Array:
	var cuts := []
	var seen := {}
	for c in [_cell(a), _cell(b), _cell((a + b) * 0.5)]:
		for e: Array in _trail_x.get(c, []):
			if seen.has(e) or (e.size() > 3 and not e[3]):
				continue
			seen[e] = true
			var den: float = (b - a).dot(e[1])
			if absf(den) < 1e-4:
				continue
			for sgn in [-1.0, 1.0]:
				var tc: float = ((e[0] + e[1] * float(e[2]) * sgn) - a).dot(e[1]) / den
				if tc > 1e-5 and tc < 1.0 - 1e-5:
					cuts.append(tc)
	if cuts.is_empty():
		return pieces
	var out := []
	for pc in pieces:
		var s0: float = pc[0]
		var inner := []
		for tc: float in cuts:
			if tc > s0 + 1e-5 and tc < float(pc[1]) - 1e-5:
				inner.append(tc)
		inner.sort()
		for tc: float in inner:
			out.append([s0, tc])
			s0 = tc
		out.append([s0, pc[1]])
	return out

# Painted mile codes on the SRT (game/world/srt_markers.json from tools/trail_paint.py: where each official 0.1 mi
# segment starts, "G385" = Green Line mile 38.5) snapped to the trail ribbon within 25 m, in the right-hand lane for
# riders going up the mileage, reading toward them; the physical mile signposts at every whole mile beside it.
var painted := []      # [Vector2 trail point, Vector2 direction of increasing mileage, code] (render_stills, checks)
const MARK_H := 0.9    # glyph height along the trail, m
const MARKS_NO_ZONE := Vector2(-40.0, -10.0)  # b40: Falls Park + RiverPlace + the S Main St bridge (Falls origin 0,95.6; RiverPlace -124,-135)
const MARKS_NO_R := 210.0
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
		# b40 (Bennett): none in Falls Park, RiverPlace or on the S Main St bridge, where the trail rides the district's
		# slabs / decks and the painted codes floated in mid-air over the raster's ribbon
		if q.distance_to(MARKS_NO_ZONE) < MARKS_NO_R:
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
			for n in range(1,13):
				if not in_carriageway(sp,.45): break
				sp = q+right*2.72+t*(ceilf(n*.5)*1.86*(1. if n%2 else -1.))
			if in_carriageway(sp,.45): continue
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
		if not _trail_x.is_empty() and cs.any(func(q): return _trail_x_lift(q) >= 0.0):
			continue  # b36: no mile code on a crossing's crosswalk or its ramp (it floated 15 cm over the eased trail)
		var st := _st("trailmark", _centroid(cs), COL.trail)
		var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		var v := []
		for i in 4:
			v.append([cs[i], uv[i].x, uv[i].y, e[1], e[2]])
		# b36: 3 cm over the ribbon (was 1.5) and clipped to the terrain triangles, so the ribbon's 18 mm chord never
		# reaches the paint (trail / trailmark flicker)
		_tri_terrain_grid(st, v[0], v[1], v[2], Y.trail + 0.03, true, true)
		_tri_terrain_grid(st, v[0], v[2], v[3], Y.trail + 0.03, true, true)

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
		st.add_vertex(Vector3(pts[i].x, terrain.lake_level(pts), pts[i].y))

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
const ROAD_MODE = {"main_st": 4, "crosswalk": 1, "crosswalk_brick": 2, "sidewalk": 3, "main_walk": 3, "bulbout": 3, "plaza": 5, "court_brick": 6, "lot_curb": 7,
	"roads_pedestrian": 3, "junction": 0}
func _surf(kind: String) -> Material:
	if _surfs.has(kind):
		return _surfs[kind]
	var m: Material = null
	if kind in ["trail", "shoulder", "trailmark"]:
		m = ShaderMaterial.new()
		m.shader = load("res://world/trail.gdshader")
		m.set_shader_parameter("mode", {"trail": 0, "trailmark": 1, "shoulder": 2}[kind])
		m.set_shader_parameter("atlas", SURFACE_ATLAS)  # photo grain on the asphalt (trail.gdshader mode 0)
		if kind == "trail":
			for park in parks_zones:
				if str(park.get("name", "")) in ["Falls Park", "Falls Park on the Reedy"]:
					# b47 (Bennett: "part of the trail is randomly asphalt in RiverPlace / Falls Park ... should all be
					# concrete"): the park's second ring is the RiverPlace strip up the Reedy (S Main bridge to the
					# Broad St end); only rings[0] was passed, so the SRT there showed asphalt wherever falls_district's
					# promenade overlay did not cover it. Both rings now: [0, split) the park, [split, count) RiverPlace.
					var ring := PackedVector2Array()
					for point in park.rings[0]:
						ring.append(_v2(point))
					if ring.size() > 96: ring = Geometry2D.convex_hull(ring)
					var split := ring.size()
					if park.rings.size() > 1 and park.rings[1].size() <= 128 - split:
						for point in park.rings[1]:
							ring.append(_v2(point))
					m.set_shader_parameter("falls_park_ring", ring)
					m.set_shader_parameter("falls_park_count", ring.size())
					m.set_shader_parameter("falls_park_split", split)
		if kind == "trailmark":
			m.set_shader_parameter("glyphs", load("res://world/trail_glyphs.png"))
		if kind == "shoulder":
			_edge_lawn(m)
			if season != "": m.set_shader_parameter("tint", SEASON_MULCH[season])
	elif kind == "streets":  # one material: each kind's look is in the vertex colour (_street_col)
		m = ShaderMaterial.new()
		m.shader = load("res://world/road.gdshader")
		m.set_shader_parameter("atlas", SURFACE_ATLAS)  # photo grain (textures agent, build 3)
	elif kind == "riverbank" and TexAlias.exists(RIVER_ROCK):
		m = ShaderMaterial.new()
		m.shader = preload("res://world/market/river_bank.gdshader")
		m.set_shader_parameter("rock", TexAlias.tex(RIVER_ROCK))
		_edge_lawn(m)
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
	var halls:=HALLS.sites()
	hall_sites.clear()
	for bi in list:
		var bld := _fbd(bi)
		if _fb_h.has(bi):
			bld.height = _fb_h[bi]
		nb += 1
		if nb % 1500 == 0:
			loading_tick(0.3 + 0.1 * nb / maxf(list.size(), 1.0))
		var pts := _pv(bld.pts)
		if not halls.has(bi) and bld.get("type", "") == "school" and int(bld.get("nb", -1)) >= 0 and _area(pts) > 1500.0 and _has("res://assets/v2/buildings/school_1920s.glb") and not server:
			var scc := _centroid(bld.pts)
			_placeholder("school_1920s", _facing_xf(scc, _road_dir(scc)), Vector3(28, 12, 18), Color.WHITE, "")
			schools += 1
			continue
		if not halls.has(bi) and bld.get("church") and not server:  # church_* module when Codex delivers; labeled steeple box until then
			var cc := _centroid(bld.pts)
			var cnb := int(bld.get("nb", -1))
			if cnb < 0:
				cnb = _nb_at(cc)
			var np: Dictionary = nb_polys[cnb] if cnb >= 0 else {"name": ""}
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
		if halls.has(bi) and HALLS.place(self,halls[bi],bld,st): continue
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
		var under_city := 0.0  # b47 GEOMETRY: a lot partly under a City building gets the (cut) box, not a house through its wall
		var ov := _dt_overlaps(e[1])
		for bj in ov:
			if not dt_skip.has(dt_list[bj].slug):  # City massing left out (_nb_reclaim: the house stands instead) is not a wall
				under_city += ov[bj]
		if under_city > 0.1 * _area(e[1]) or not _house(eb, e[1], fronts, e[4]):
			if e[0] == _marquette_lot or (eb.get("src", "") in [DUKE_LIBRARY.SOURCE, SUNRIFT.SOURCE] and not OS.has_feature("web")):
				self.rng.randf()  # Preserve _extrude’s window seed and all subsequent draws.
				continue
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
	if _dt_hero_replaces(pts):
		return  # all producers, including frontage remainders, defer to the exact hero host
	if not _bspecs.has(k):
		_bspecs[k] = []
		_defer(k, _boxes_emit.bind(k))
	var seed := rng.randf()  # rng: per-building window seed (windows.gdshader); one draw per call whatever the parts
	var parts := _dt_clear(pts)
	var front := preload("res://world/north_town.gd").frontage(pts)
	if not front.is_empty():
		# Low rear wings only. The scraps behind Pink Mama's and Sidewall
		# would wall off a house entrance and duplicate the next bay.
		parts = Geometry2D.clip_polygons(pts, front).filter(func(p): return _area(p) >= 45.)
		h = minf(h, 3.6)
	for part0 in parts:
		var part := _dt_close_slots(part0)
		# b47 GEOMETRY: an opening (shrink 2 cm, grow back) drops zero-width spikes a clip can leave along a shared
		# edge: as box walls they lay on a storefront module's side (box@156.9,-404.5, 10 m of z-fight on S Main)
		for shrunk in _outer_rings(Geometry2D.offset_polygon(part, -0.02, Geometry2D.JOIN_MITER)):
			for clean in _outer_rings(Geometry2D.offset_polygon(shrunk, 0.02, Geometry2D.JOIN_MITER)):
				if clean.size() >= 3 and _area(clean) >= 1.0:
					_bspecs[k].append([clean, h, _bcol.get(k, Color.WHITE), seed])

# b47 GEOMETRY (tools/audit_geometry.gd city-wide: 67 box / house-kit overlaps, 13 sheds wholly inside a house): a
# house module is wider than its county lot, so a neighbouring garage or shed outline's box stood in its walls. Every
# box is cut by the accepted house footprints round it (_kit_fit_grid); what is left under 4 m2 or 1.5 m thin goes.
func _boxes_clear_kits():
	var cut := 0
	var gone := 0
	for k in _bspecs:
		var b = _bspecs[k]
		if not b is Array:
			continue
		var out := []
		for e in b:
			var pts: PackedVector2Array = e[0]
			var r := Rect2(pts[0], Vector2.ZERO)
			for q in pts:
				r = r.expand(q)
			var c0 := _cell(r.position - Vector2.ONE * 16.0)
			var c1 := _cell(r.end + Vector2.ONE * 16.0)
			var parts := [pts]
			var touched := false
			for x in range(c0.x, c1.x + 1):
				for z in range(c0.y, c1.y + 1):
					for home in _kit_fit_grid.get(Vector2i(x, z), []):
						var hp: PackedVector2Array = home[1]
						if hp.size() < 3 or not r.intersects(Rect2(hp[0], Vector2.ZERO).expand(hp[1]).expand(hp[2]).grow(30.0)):
							continue
						var next := []
						for part: PackedVector2Array in parts:
							if Geometry2D.intersect_polygons(part, hp).is_empty():
								next.append(part)
								continue
							var res := Geometry2D.clip_polygons(part, hp)
							touched = true
							if _outer_rings(res).size() < res.size():
								next.append(part)  # a house inside the box: the box hides it (left as it was)
							else:
								next.append_array(res)
						parts = next
			if not touched:
				out.append(e)
				continue
			cut += 1
			for part: PackedVector2Array in parts:
				var per := 0.0
				for j in part.size():
					per += part[j].distance_to(part[(j + 1) % part.size()])
				if _area(part) >= 4.0 and _area(part) / maxf(per, 0.001) * 2.0 >= 1.5:
					out.append([part, e[1], e[2], e[3]])
			if parts.all(func(p): return _area(p) < 4.0):
				gone += 1
		_bspecs[k] = out
	stats.boxes_cut_by_houses = cut
	stats.boxes_gone_under_houses = gone

# The outer rings of a Clipper result (the largest ring's winding; rings wound the other way are holes).
func _outer_rings(rings: Array) -> Array:
	if rings.size() < 2:
		return rings
	var big: PackedVector2Array = rings[0]
	for r: PackedVector2Array in rings:
		if _area(r) > _area(big):
			big = r
	var cw := Geometry2D.is_polygon_clockwise(big)
	return rings.filter(func(r): return Geometry2D.is_polygon_clockwise(r) == cw)

# b47 GEOMETRY (tools/audit_geometry.gd "overlap"): a box footprint less than half under City model buildings was built
# whole, its walls through theirs (box@131.5,-506.4 into dt_p0128_m0545 on S Main, 141 m2). The box keeps only what
# lies outside the City footprints that stand there; a City building wholly inside the box (a hole: the box cannot be
# cut round it) is left out instead, and slivers under 4 m2 or 1.5 m thin are dropped.
func _dt_clear(pts: PackedVector2Array) -> Array:
	var ov := _dt_overlaps(pts)
	if ov.is_empty():
		return [pts]
	var r := Rect2(pts[0], Vector2.ZERO)
	for q in pts:
		r = r.expand(q)
	var cutters := {}
	for x in range(floori(r.position.x / DT_CELL), floori(r.end.x / DT_CELL) + 1):
		for z in range(floori(r.position.y / DT_CELL), floori(r.end.y / DT_CELL) + 1):
			for i in dt_grid.get(Vector2i(x, z), PackedInt32Array()):
				if ov.get(dt_polys[i][2], 0.0) > 0.5 and not dt_skip.has(dt_list[dt_polys[i][2]].slug):
					cutters[i] = true
	if cutters.is_empty():
		return [pts]
	var parts := [pts]
	for i in cutters:
		var cut: PackedVector2Array = dt_polys[i][0]
		var next := []
		for part: PackedVector2Array in parts:
			var res := Geometry2D.clip_polygons(part, cut)
			if _outer_rings(res).size() < res.size():
				dt_skip[dt_list[dt_polys[i][2]].slug] = "inside_box"  # wholly inside the box: hidden by it, so not drawn
				next.append(part)
				continue
			next.append_array(res)
		parts = next
	var out := []
	for part: PackedVector2Array in parts:
		var a := _area(part)
		var per := 0.0
		for j in part.size():
			per += part[j].distance_to(part[(j + 1) % part.size()])
		if a >= 4.0 and a / maxf(per, 0.001) * 2.0 >= 1.5:
			out.append(part)
	dt_stats.box_cut = dt_stats.get("box_cut", 0) + 1
	return out

# b48 (tools/audit_geometry.gd "slot": box@364.3,-972.1 and City dt_p0404_m0951 by N Main, 0.87 m apart at (385, -977)):
# a gap a rider fits into but cannot turn round in (0.7-1.3 m: the 0.72 m capsule) wedged riders (main.gd recover_stuck
# got them out). Such a gap between an OSM box and a City building is closed: the box takes the part of the gap within
# reach of both walls, inside the pair's convex hull (no lip past a shared street front) and outside the City footprint
# (no overlap), so the two stand wall to wall.
const SLOT_FILL_MIN := 0.7
const SLOT_FILL_MAX := 1.3
func _dt_close_slots(part: PackedVector2Array) -> PackedVector2Array:
	if dt_polys.is_empty() or part.size() < 3:
		return part
	var r := Rect2(part[0], Vector2.ZERO)
	for q in part:
		r = r.expand(q)
	r = r.grow(SLOT_FILL_MAX)
	var seen := {}
	var out := part
	for x in range(floori(r.position.x / DT_CELL), floori(r.end.x / DT_CELL) + 1):
		for z in range(floori(r.position.y / DT_CELL), floori(r.end.y / DT_CELL) + 1):
			for i in dt_grid.get(Vector2i(x, z), PackedInt32Array()):
				if seen.has(i) or not dt_polys[i][1].intersects(r) or dt_skip.has(dt_list[dt_polys[i][2]].slug):
					continue
				seen[i] = true
				var city: PackedVector2Array = dt_polys[i][0]
				var g := _poly_gap(out, city)
				if g < SLOT_FILL_MIN or g >= SLOT_FILL_MAX:
					continue
				var both := PackedVector2Array(out)
				both.append_array(city)
				var hull := Geometry2D.convex_hull(both)
				var grown := []
				for src in [out, city]:
					grown.append(_outer_rings(Geometry2D.offset_polygon(src, g + 0.05, Geometry2D.JOIN_MITER)))
				var merged := out
				for ga: PackedVector2Array in grown[0]:
					for gb: PackedVector2Array in grown[1]:
						for f: PackedVector2Array in Geometry2D.intersect_polygons(ga, gb):
							for fh: PackedVector2Array in Geometry2D.intersect_polygons(f, hull):
								for fc: PackedVector2Array in _outer_rings(Geometry2D.clip_polygons(fh, city)):
									if _area(fc) < 0.05:
										continue
									var m := _outer_rings(Geometry2D.merge_polygons(merged, fc))
									if m.size() == 1 and _area(m[0]) >= _area(merged):
										merged = m[0]
				if merged != out:
					out = merged
					dt_stats.slots_closed = dt_stats.get("slots_closed", 0) + 1
	return out

# Least distance between two polygons' outlines (0 when they cross).
func _poly_gap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var best := INF
	for i in a.size():
		var a0 := a[i]
		var a1 := a[(i + 1) % a.size()]
		for j in b.size():
			var b0 := b[j]
			var b1 := b[(j + 1) % b.size()]
			if Geometry2D.segment_intersects_segment(a0, a1, b0, b1) != null:
				return 0.0
			var cp := Geometry2D.get_closest_points_between_segments(a0, a1, b0, b1)
			best = minf(best, cp[0].distance_to(cp[1]))
	return best

func _boxes_emit(k: Vector2i, from := 0) -> Array:
	var st := _st("buildings", (Vector2(k) + Vector2.ONE * 0.5) * TILE, Color.WHITE, true)
	var b = _bspecs[k]
	if b is Dictionary:  # packed after the build (_pack_boxes)
		var t_start := Time.get_ticks_usec()
		var off: PackedInt32Array = b.off
		for i in range(from, off.size() - 1):
			st.set_color(b.col[i])
			_box(st, b.pts.slice(off[i], off[i + 1]), b.h[i], b.seed[i], b.col[i])
			if i + 2 < off.size() and Time.get_ticks_usec() - t_start > ITEM_US:
				return [_boxes_emit.bind(k, i + 1)]
		return [_foot_emit.bind(k)]
	for e in b:
		st.set_color(e[2])
		_box(st, e[0], e[1], e[3], e[2])
	return [_foot_emit.bind(k)]

# The plinths, beds and walks round the tile's plain blocks and mills (foot.gd), wall by wall.
var _foot_kits := {}  # Vector2i -> [outline of a mill's joined wings or of a block of the City's massing]
var _foot_bases := {} # Vector2i -> [[outline of one wing, height of its floor]]: on a slope its low side hung in the air
func _foot_st(k: Vector2i, p: Vector2) -> SurfaceTool:   # the piece of tile k's "foot" mesh for a wall at p (which may lie just over the edge)
	var i := Vector2i(((p - Vector2(k) * TILE) / (TILE * .5)).floor()).clamp(Vector2i.ZERO, Vector2i.ONE)
	var key := "foot+%d+%d|%d|%d" % [i.x, i.y, k.x, k.y]
	if not sts.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_color(Color.WHITE)
		sts[key] = [st, Color.WHITE, true, "foot+%d+%d" % [i.x, i.y], k]
	return sts[key][0]
func _foot_emit(k: Vector2i, from := 0, jobs: Array = []) -> Array:
	var t_start := Time.get_ticks_usec()
	var b = _bspecs.get(k, [])
	var own: Array = _foot_kits.get(k, [])
	var bases = _foot_bases.get(k, [])
	var packed: bool = b is Dictionary
	var blocks: int = b.off.size() - 1 if packed else b.size()
	var bases_packed: bool = bases is Dictionary
	var base_count: int = bases.y.size() if bases_packed else bases.size()
	var i := from
	while true:
		while not jobs.is_empty():
			FOOT.run(self, k, jobs.pop_back())
			if Time.get_ticks_usec() - t_start > ITEM_US: return [_foot_emit.bind(k, i, jobs)]
		if i >= blocks + own.size() + base_count: return []
		if i >= blocks + own.size():
			var bi := i - blocks - own.size()
			if bases_packed:
				jobs = FOOT.under([bases.pts.slice(bases.off[bi], bases.off[bi + 1]), bases.y[bi]])
			else:
				jobs = FOOT.under(bases[bi])
		elif i >= blocks: jobs = FOOT.plan(self, own[i - blocks], 8.0, Color.WHITE, .5, true)
		elif packed: jobs = FOOT.plan(self, b.pts.slice(b.off[i], b.off[i + 1]), b.h[i], b.col[i], b.seed[i], false)
		else: jobs = FOOT.plan(self, b[i][0], b[i][1], b[i][2], b[i][3], false)
		i += 1
		if Time.get_ticks_usec() - t_start > ITEM_US: return [_foot_emit.bind(k, i, jobs)]
	return []

func _foot_base(c: Vector2, ring: PackedVector2Array, floor_y: float):
	var k := _tkey(c)
	if _foot_bases.has(k) and _foot_bases[k] is Dictionary:
		var fb: Dictionary = _foot_bases[k]
		var unpacked := []
		for i in fb.y.size():
			unpacked.append([fb.pts.slice(fb.off[i], fb.off[i + 1]), fb.y[i]])
		_foot_bases[k] = unpacked
	_foot_bases.get_or_add(k, []).append([ring, floor_y])
	if not _bspecs.has(k):
		_bspecs[k] = []
		_defer(k, _boxes_emit.bind(k))

func _foot_kit(rects: Array):  # a mill's wings and mains, [centre, along, half size], joined where they touch
	var rings := []
	for r in rects:
		var x: Vector2 = r[1] * (r[2].x + .06)
		var y: Vector2 = r[1].orthogonal() * (r[2].y + .06)
		var ring := PackedVector2Array([r[0] - x - y, r[0] + x - y, r[0] + x + y, r[0] - x + y])
		_foot_base(r[0], ring, r[3])
		var i := 0
		while i < rings.size():
			var m := _outer_rings(Geometry2D.merge_polygons(rings[i], ring))
			if m.size() == 1:
				ring = m[0]
				rings.remove_at(i)
				i = 0
			else: i += 1
		rings.append(ring)
	for ring: PackedVector2Array in rings: _foot_ring(ring)

func _foot_ring(ring: PackedVector2Array):
	var k := _tkey(_centroid(Array(ring)))
	if not _bspecs.has(k):  # as _extrude does: one emitter per tile, whichever comes first
		_bspecs[k] = []
		_defer(k, _boxes_emit.bind(k))
	_foot_kits.get_or_add(k, []).append(ring)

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

func _pack_bases():
	for k in _foot_bases:
		var fb = _foot_bases[k]
		if fb is Dictionary:
			continue
		var pts := PackedVector2Array()
		var off := PackedInt32Array([0])
		var ys := PackedFloat64Array()
		for e in fb:
			pts.append_array(e[0])
			off.append(pts.size())
			ys.append(float(e[1]))
		_foot_bases[k] = {"pts": pts, "off": off, "y": ys}

# Ordinary UVs use absolute base/top elevations. Corridor walls keep the same skirt and roof but paint from grade.
func _box(st: SurfaceTool, pts: PackedVector2Array, h: float, seed: float, wall := Color.WHITE):
	var lo := INF
	var hi := -INF
	for q in pts:
		var y: float = terrain.height(q.x, q.y)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	lo -= 0.3
	hi += h
	# Shared corners do not imply shared normals. A smoothed parapet could
	# give the first vertex of a wall a roof normal. Its whole triangle
	# then sampled tar instead of the brick-and-glass wall in building.gdshader.
	st.set_smooth_group(-1)
	var sd := clampf(seed, 0.0, 0.999)
	var style := FOOT.door_style(hi - lo, sd, wall) if FOOT.is_corridor(wall, sd) else []
	var levels := Vector2(lo, hi)
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		if not style.is_empty():
			FOOT.corridor_wall(terrain, st, a, b, lo, hi, sd, style, wall.a8)
			continue
		var L := a.distance_to(b)
		var ux := floorf(L) + sd
		FOOT.wall_panel(st, a, b, lo, hi, Vector2(ux, 0), Vector2(ux, L), levels, levels)
	st.set_uv2(levels)
	st.set_uv(Vector2(sd, 0.0))
	for i in Geometry2D.triangulate_polygon(pts):
		st.add_vertex(Vector3(pts[i].x, hi, pts[i].y))

# Places modules along the Main St edge; returns what is left of the footprint behind them.
func _front(pts: PackedVector2Array, main, cross, suffix: String, authored := false) -> Array:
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
			if not authored: _place(cid, a + dir * (L - 4) - nrm * 4, nrm, dir)
			s1 = L - 8
			corner = 1
		elif L >= 8 and _facing(pts[(i - 1 + m) % m], a, cross) != Vector2.ZERO:
			if not authored: _place(cid, a + dir * 4 - nrm * 4, nrm, -dir)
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
			var id: String = _sf_pick(wd, false) if sf_catalog else ("2w" if wd == 8 else "1w") + suffix
			if not authored: _place(id, a + dir * (at + wd / 2.0) - nrm * depth / 2, nrm, dir)
			at += wd
		var hi := L if corner == 1 else at
		if authored or hi - lo < 1:
			return [pts]
		# b47 GEOMETRY: the strip cut for the modules runs 0.3 m past an end only where that end is the footprint's
		# corner; at an end where the box carries on along the frontage it stops 5 cm short (the box's wall hides
		# inside the module) instead of leaving a 0.3 m slit between them. Behind a corner module (8 m deep, rows 10)
		# the box steps forward to its back, so no 2 m pocket opens onto the cross street.
		var e0 := lo - 0.3 if corner == -1 or lo <= 1.0 else lo + 0.05  # under 1 m left: no box sliver (a zero-width wall on the module's side)
		var e1 := hi + 0.3 if corner == 1 or hi >= L - 1.0 else hi - 0.05
		var cd := minf(depth, float(sf_catalog[cid].footprint_m[1]) if sf_catalog.has(cid) else depth)
		var fp_at := func(u: float, v: float) -> Vector2: return a + dir * u - nrm * v
		var strip := PackedVector2Array([fp_at.call(e0, -1.0), fp_at.call(e1, -1.0), fp_at.call(e1, depth), fp_at.call(e0, depth)])
		if corner == 1 and not widths.is_empty() and L - 8.0 > e0 + 0.5:
			strip = PackedVector2Array([fp_at.call(e0, -1.0), fp_at.call(e1, -1.0), fp_at.call(e1, cd), fp_at.call(L - 8.0, cd), fp_at.call(L - 8.0, depth), fp_at.call(e0, depth)])
		elif corner == -1 and not widths.is_empty() and 8.0 < e1 - 0.5:
			strip = PackedVector2Array([fp_at.call(e0, -1.0), fp_at.call(e1, -1.0), fp_at.call(e1, depth), fp_at.call(8.0, depth), fp_at.call(8.0, cd), fp_at.call(e0, cd)])
		elif corner != 0:
			strip = PackedVector2Array([fp_at.call(e0, -1.0), fp_at.call(e1, -1.0), fp_at.call(e1, cd), fp_at.call(e0, cd)])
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
const SF_BUSINESS_CATALOG = "res://assets/v3/business_signs/business_signs.json"
var sf_catalog := {}   # module name -> catalog entry
var sf_business_assignments := {}  # origin in cm -> assignment, verified at the sign marker
var sf_business_cells := {}        # OSM source id -> page/cell/UV
var sf_business_pages := {}        # page index -> texture names
var sf_business_stats := {}        # surfaced by the focused P6 guard
var _sf_floors := 3
var _sf_last := ""
var _sf_building := 0

func _sf_load():
	sf_catalog.clear(); sf_cells.clear(); _sf_placed.clear()
	sf_business_assignments.clear(); sf_business_cells.clear(); sf_business_pages.clear(); sf_business_stats = {"matched":0,"blank":0,"stale":false}
	var f := "res://assets/v2/buildings/storefront_catalog.json"
	if not FileAccess.file_exists(f):
		return
	for md in JSON.parse_string(FileAccess.get_file_as_string(f)).modules:
		if _has(SF2 % md.name):
			sf_catalog[md.name] = md
	if not FileAccess.file_exists(SF_BUSINESS_CATALOG):
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SF_BUSINESS_CATALOG))
	if int(data.get("schema_version",0)) != 2 or data.get("source_sha256",{}).get("search_index","") != preload("res://packed_json.gd").sha256("res://data/search_index.json") or data.get("source_storefront_catalog_sha256","") != FileAccess.get_sha256(f):
		sf_business_stats.stale = true
		return  # a stale mapping must show the blank kit board, never a wrong business
	for page in data.pages:
		sf_business_pages[int(page.index)] = page
	for cell in data.cells:
		sf_business_cells[str(cell.source_id)] = cell
	for assignment in data.assignments:
		# The same facade can pick a different brick or paint module at
		# another quality level. Its origin and sign marker stay fixed.
		var parts := str(assignment.frontage_key).split("|")
		var origin := Vector2i(int(parts[1]), int(parts[2]))
		if sf_business_assignments.has(origin):
			sf_business_assignments.clear()
			sf_business_stats.stale = true
			return
		sf_business_assignments[origin] = assignment
	sf_business_stats.catalog_assignments = sf_business_assignments.size()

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
var _sf_business_mats := {}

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
	var blank_ts := []
	var blank_customs := []
	var awning_customs := []
	var page_ts := {}
	var page_customs := {}
	var picks: Array = sf_cells.get(id, [])
	for i in ts.size():
		var c: Array = picks[i]
		var so: Vector2 = sf_atlas[c[0]] - sf_atlas[int(sel.sign.default_cell)]
		var ao: Vector2 = sf_atlas[c[1]] - sf_atlas[int(sel.awning.default_cell)]
		awning_customs.append(Color(so.x, so.y, ao.x, ao.y))
		var t: Transform3D = ts[i]
		var key := Vector2i(roundi(t.origin.x * 100.0), roundi(t.origin.z * 100.0))
		var assignment: Dictionary = sf_business_assignments.get(key, {})
		if not assignment.is_empty():
			var marker: Array = md.markers_godot_m.sign
			var board := t * Vector3(marker[0], marker[1], marker[2])
			var expected: Array = assignment.frontage_xz
			if Vector2(board.x, board.z).distance_to(Vector2(expected[0], expected[1])) > 0.01:
				assignment = {}
		var cell: Dictionary = sf_business_cells.get(str(assignment.get("source_id", "")), {})
		var page := int(cell.get("page", -1))
		if cell.is_empty() or not sf_business_pages.has(page):
			blank_ts.append(t)
			blank_customs.append(Color(so.x, so.y, ao.x, ao.y))
			sf_business_stats.blank += 1
			continue
		var uv: Array = cell.uv_offset
		var off: Vector2 = Vector2(float(uv[0]), float(uv[1])) - sf_atlas[int(sel.sign.default_cell)]
		page_ts.get_or_add(page, []).append(t)
		page_customs.get_or_add(page, []).append(Color(off.x, off.y, ao.x, ao.y))
		sf_business_stats.matched += 1
	for part in ["sign", "awning"]:
		if not _sf_mats.has(part):
			var m := ShaderMaterial.new()
			m.shader = load("res://world/storefront_sign.gdshader")
			m.set_shader_parameter("atlas", TexAlias.tex("res://assets/v2/buildings/storefront_signs_atlas.png"))
			m.set_shader_parameter("emissive", TexAlias.tex("res://assets/v2/buildings/storefront_signs_atlas_emissive.png"))
			m.set_shader_parameter("is_sign", part == "sign")
			_sf_mats[part] = m
		if part == "awning":
			_multimesh("sf%s_%s" % [part, id], path, ts, "buildings", [0.0, 250.0, 0.0], null, _sf_mats[part], awning_customs, str(sel[part].node))
		elif not blank_ts.is_empty():
			_multimesh("sfsign_%s" % id, path, blank_ts, "buildings", [0.0, 250.0, 0.0], null, _sf_mats[part], blank_customs, str(sel[part].node))
	for page in page_ts:
		if not _sf_business_mats.has(page):
			var info: Dictionary = sf_business_pages[page]
			var m := ShaderMaterial.new()
			m.shader = load("res://world/storefront_sign.gdshader")
			m.set_shader_parameter("atlas", TexAlias.tex("res://assets/v3/business_signs/" + str(info.atlas)))
			m.set_shader_parameter("emissive", TexAlias.tex("res://assets/v3/business_signs/" + str(info.emissive)))
			m.set_shader_parameter("is_sign", true)
			_sf_business_mats[page] = m
		_multimesh("sfbusiness_%d_%s" % [page, id], path, page_ts[page], "buildings", [0.0, 250.0, 0.0], null, _sf_business_mats[page], page_customs[page], str(sel.sign.node))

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
			if prefix.contains("storefront_"):
				# Both kit tiers have baked window masks and bypass night_windows.
				# Multiply the glass only, so the unlit brick stays dark.
				mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				mat.emission = Color(1.0, 0.93, 0.83)
			mat.emission_energy_multiplier = float(mat.get_meta("base_e", 2.0)) * _night_level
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
	hero_plants.clear()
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
		if lm.id == "unity_park_bridge":
			_span_footings(node)
		if lm.id == "liberty_bridge":  # solid before its model streams in, and whenever it streams out
			node.add_child(LIBERTY.guards())
		var top := 8.0
		if lm.id == "springer_street_tunnel" and not _has(_model(lm)):
			_tunnel(node)
			continue  # easter egg: no label
		lm.model = _model(lm)
		if ResourceLoader.exists(lm.model):
			var skirts: GDScript = load("res://world/landmark_skirts.gd")  # b36: walls / steps / water down to sloping ground
			if skirts: skirts.add(self, lm, node)
			var signs: GDScript = load("res://world/landmark_signs.gd")  # b36: readable name lettering (Peace Center)
			if signs: signs.add(lm, node, self)
			if lm.id == "unity_park_observation_tower":  # b40: the plaza's mulch bed and spiral paths
				load("res://world/honor_plaza.gd").add(self, lm, node)
				UNITY_GROUNDS.add(self)
			if lm.id == "travelers_rest_depot": load("res://world/north_town.gd").add(self)  # the shops up the street
			if Vector2(lm.x,lm.z).distance_to(stream_focus) > RANGE.landmarks*(_lm_low() if density < 1.0 else 1.0) + tier.hyst and not lm.has("span_m") and lm.id not in ["unity_park_playground","unity_park_observation_tower"]:
				_glbs.append([node, [], _lm_load.bind(lm,node), RANGE.landmarks*(_lm_low() if density < 1.0 else 1.0)+tier.hyst, lm.model])
				node.set_meta("undressed", true)  # b36: its first stream-in dresses it fully (anchors, furniture colliders, lights)
				continue
			var inst: Node3D = load(lm.model).instantiate()
			node.add_child(inst)
			_dress(lm.id, node.transform, inst, lm.model)
			if lm.id == "falls_park":
				_falls_setup(inst)
			var far: Array = _lm_lod1(node, inst, lm.model)
			if lm.id == "liberty_bridge":
				_liberty_dress([inst] + far)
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
				_span_rails(node, lm)
			for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
				top = max(top, m.get_aabb().end.y)
			_glb_track(node, [inst] + far, _lm_load.bind(lm, node))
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
# b32: landmark scenes instantiated on a worker before they join the tree (the Hyatt / Unity Park bridge instantiate was
# 30-46 ms of one main-thread frame). PackedScene.instantiate() off the tree is thread-safe; _inst() takes the prepared
# node, or instantiates on the spot (synchronous callers, a second user of the same glb).
var _pre_inst := {}  # glb path -> [task id, out Array (the node once done)]
static func _inst_job(ps: PackedScene, out: Array):
	out.append(ps.instantiate())

# true once the glb (and its LOD1) are loaded and instantiated on a worker; starts what is missing. The worker only
# instantiates a PackedScene already loaded (never ResourceLoader.load on two threads for one path).
func _pre_inst_ready(path: String) -> bool:
	if OS.has_feature("web"):
		return true  # WebGL scene/material creation stays inside the main-thread streaming budget.
	var paths := [path]
	var l1 := path.get_basename() + "_lod1.glb"
	if path.begins_with("res://assets/v2/") and _has(l1):
		paths.append(l1)
	var ready := true
	for p: String in paths:
		if _pre_inst.has(p):
			ready = ready and WorkerThreadPool.is_task_completed(_pre_inst[p][0])
			continue
		var ps: Resource = null
		if ResourceLoader.has_cached(p):
			ps = load(p)  # a cache hit
		else:
			match LoadGate.status(p):
				ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
					LoadGate.request(p, "", false)
				ResourceLoader.THREAD_LOAD_LOADED:
					if LoadGate.room():  # else left with the loader (it holds the scene) until a slot frees
						ps = LoadGate.fetch(p)
				ResourceLoader.THREAD_LOAD_FAILED:
					continue  # _inst() loads it on the spot (and reports the error)
		if ps is PackedScene and LoadGate.room():  # b33: an instantiate builds materials too, so it takes a gate slot
			var out := []
			_pre_inst[p] = [LoadGate.track(WorkerThreadPool.add_task(_inst_job.bind(ps, out), false, "landmark instantiate")), out]
		ready = false
	return ready

func _pre_inst_drop(path: String):
	for p: String in [path, path.get_basename() + "_lod1.glb"]:
		var e = _pre_inst.get(p)
		if e == null or not WorkerThreadPool.is_task_completed(e[0]):
			continue
		LoadGate.wait(e[0])
		for n: Node in e[1]:
			n.free()
		_pre_inst.erase(p)

func _inst(path: String) -> Node:
	var e = _pre_inst.get(path)
	if e != null:
		_pre_inst.erase(path)
		LoadGate.wait(e[0])
		if not e[1].is_empty():
			return e[1][0]
	return load(path).instantiate()

func _lm_load(lm: Dictionary, node: Node3D) -> Array:
	var inst: Node3D = _inst(lm.model)
	node.add_child(inst)
	node.move_child(inst, 0)
	_dress(lm.id, node.transform, inst, lm.model)
	if lm.id == "falls_park":
		_falls_setup(inst)
	if lm.id == "rusty_the_rabbit":
		_rusty_setup(inst)
	if lm.id == "unity_park_splash_pad":
		_jets(inst)
	if lm.id == "springer_street_tunnel":
		_tunnel_glb(node, inst)
	if lm.has("span_m"):
		_span(inst, lm.span_m)
	var all: Array = [inst] + _lm_lod1(node, inst, lm.model)
	if lm.id == "liberty_bridge":
		_liberty_dress(all)
	return all

func _liberty_dress(models: Array):
	for i: Node3D in models:
		for m: MeshInstance3D in i.find_children("*", "MeshInstance3D", true, false):
			_emissive.erase(m.material_override)  # _dress's night copy: its atlas belongs to the playground now
		LIBERTY.dress(i)

const STATUES := "res://assets/v3/december/statues/"
# A v2 landmark with Codex's <id>_lod1.glb (Hyatt, Sirrine, the Lanneau house): LOD0 to FEATURE_NEAR, LOD1 beyond to
# the landmark range, colliders from LOD0 only (as the trail features).
func _lm_lod1(node: Node3D, inst: Node3D, path: String) -> Array:
	var l1 := path.get_basename() + "_lod1.glb"
	if not (path.begins_with("res://assets/v2/") or path.begins_with(STATUES)) or not _has(l1):
		return []
	var i1: Node3D = _inst(l1)
	for b in i1.find_children("*", "CollisionObject3D", true, false):
		b.get_parent().remove_child(b)
		b.free()
	node.add_child(i1)
	node.move_child(i1, 1)
	_kit_paint(i1)
	for n in _dropped.get(node.name, []):
		var d: Node = i1.find_child(n, true, false)
		if d:
			d.get_parent().remove_child(d)
			d.free()
	# The Hyatt has large lit glazing on both meshes. Register the
	# distant copy with the same night cycle and stream-out cleanup.
	if path.get_file()=="hyatt_regency.glb":
		_night_map(i1,path.get_basename()+"_emissive.png")
	if node.name == "hampton_station":
		_hampton_tower(i1, node.transform)  # b41 TRAIL3: LOD1's tower on the real spot too
	for h in inst.find_children("*", "Node3D", true, false):  # what LOD0 hides (the Springer tunnel's mural) LOD1 hides
		if not h.visible and i1.find_child(h.name, true, false):
			i1.find_child(h.name, true, false).visible = false
	var statue := path.begins_with(STATUES)  # as tall as she is: the fine one near by, nothing beyond the props' range
	var near: float = 40.0 if statue else FEATURE_NEAR
	var far: float = (RANGE.props if statue else RANGE.landmarks) * (_lm_low() if density < 1.0 else 1.0)
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_end = near
	for m: MeshInstance3D in i1.find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_begin = near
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
const DT_HERO_FACADES := "res://data/v3_hero_facades.json"
const DT_PERSISTENT_STYLES := ["mercantile", "hotel", "chamber", "neoclassical", "plaza_tower", "brown_brick", "office"]
const DT_NEAR := 150.0          # LOD0 inside, LOD1 beyond (per building)
# The simplified skyline has a single roof at the height of each mechanical
# core. Keep the surveyed stepped roofs under their corresponding street walls.
const DT_STABLE_MASSINGS := [
	"dt_p0088_m0416", "dt_p0053_m0368", "dt_p0072_m0361",
	"dt_p0132_m0339", "dt_p0072_m0447", "dt_p0056_m0320", "dt_p0154_m0374",
]
# The December buildings: complete models that stand in for a block of the City's model (tools/install_december_buildings.py,
# assets-src/downtown/december). The block keeps its place in every index, and its hull is part of the near model.
const DT_DECEMBER := "res://data/december_buildings.json"
# Those tiles from a distance: one mesh of the tile's City blocks and one of its December buildings (tools/bake_downtown_far.gd).
const DT_FAR := "res://data/downtown_far.json"
const DT_PREFETCH := 200.0      # threaded loads start this much farther out
const DT_CELL := 64.0
const DT_MATCH := 0.6           # IoU of an OSM Main St lot and a city building for the storefront modules to win
var dt_tiles := {}   # Vector2i -> {"far": tile LOD1 path, "b": [catalog entries]}
var dt_polys := []   # [PackedVector2Array, Rect2, building index] of every placed ring
var dt_list := []    # catalog entries placed (index = dt_polys[i][2])
var dt_grid := {}    # Vector2i (DT_CELL) -> PackedInt32Array into dt_polys
var dt_shown := {}   # Vector2i -> ["near" | "far", Node3D]
var dt_detail_shown := {}  # visual-only LOD0 node per near tile; collision and LOD1 remain in dt_shown
var detail_bubble_center := Vector2.ZERO
var detail_bubble_radius := INF
var detail_bubble_active := false
var dt_skip := {}    # slug -> reason: city buildings left out (Main St storefront modules win, BUILDING_OVERRIDES)
var dt_root: Node3D
var dt_stats := {}
var dt_authored_footprints := []  # reserved footprints also suppress generic OSM replacement boxes
var dt_hero_skins := {}  # City-massing slug -> authored facade entries (some City masses merge buildings)
var dt_whole := {}       # slug -> {id, near, far, colour}: this City block is a December building
var dt_far_tiles := {}   # Vector2i -> {path, city: [slugs], december: [slugs]}: the baked far mesh and what is in it
var dt_looks := {}       # slug -> [wall colour, seed]: how a building's box looks beyond the far mesh (far_field.gd)

# Tiles whose merged far mesh would still show a block that is replaced or left out: they draw one far mesh per building.
func _dt_split(k: Vector2i) -> bool:
	return dt_tiles[k].get("authored", false) or k == Vector2i(-1, -2) or dt_tiles[k].b.any(func(b):
		return dt_whole.has(b.slug) or dt_hero_skins.has(b.slug) or dt_skip.has(b.slug) or b.slug == "dt_m0113_p0098")

# Not part of a tile's baked far mesh: left out of the city, or drawn under a facade of its own.
func dt_far_apart(b: Dictionary) -> bool:
	return dt_skip.has(b.slug) or b.slug == "dt_m0113_p0098" or dt_hero_skins.has(b.slug)

# The baked far mesh of a tile, "" when there is none or the city now holds other buildings than it does.
func _dt_far_baked(k: Vector2i) -> String:
	var tile = dt_far_tiles.get(k)
	if tile == null: return ""
	if not tile.has("ok"):
		var city := []
		var december := []
		for b in dt_tiles[k].b:
			if not dt_far_apart(b): (december if dt_whole.has(b.slug) else city).append(b.slug)
		city.sort()
		december.sort()
		tile.ok = city == tile.city and december == tile.december and ResourceLoader.exists(tile.path)
		if not tile.ok: push_warning("Far downtown tile %s is out of date: tools/bake_downtown_far.gd" % k)
	return tile.path if tile.ok else ""

# The buildings of a far tile that get no node of their own.
func _dt_far_omits(k: Vector2i, b: Dictionary) -> bool:
	return dt_skip.has(b.slug) or b.slug == "dt_m0113_p0098" or not dt_hero_skins.has(b.slug) and _dt_far_baked(k) != ""

func _dt_tile_near() -> float:  # per-building nodes (and their hulls) this close; the merged tile beyond (M1 CPU: instances)
	return 160.0 if density < 1.0 else 220.0

# Main owns rider mode and easing. A caller may set this before the world enters the tree,
# so the first streamed tile already excludes fine visuals outside the bubble.
func set_detail_bubble(center_xz: Vector2, radius_m: float):
	detail_bubble_center = center_xz
	detail_bubble_radius = maxf(radius_m, 0.0)
	detail_bubble_active = true

# b48 LOCAL CO-OP: split screen riders far from player 1 get the same fine-detail bubble (main.gd passes their xz).
var detail_bubble_extra: Array = []
func set_detail_bubble_extra(points: Array):
	detail_bubble_extra = points

func detail_bubble_points() -> Array:
	return [detail_bubble_center] if detail_bubble_extra.is_empty() else [detail_bubble_center] + detail_bubble_extra

func _dt_far_range() -> float:
	return RANGE.buildings * (0.6 if density < 1.0 else 1.0)

func _dt_load():
	dt_tiles.clear(); dt_polys.clear(); dt_grid.clear(); dt_list.clear(); dt_skip.clear()
	dt_detail_shown.clear()
	dt_authored_footprints.clear()
	dt_hero_skins.clear()
	dt_whole.clear()
	dt_far_tiles.clear()
	dt_looks.clear()
	if FileAccess.file_exists(DT_FAR):
		var baked: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DT_FAR))
		for key: String in baked.tiles:
			dt_far_tiles[Vector2i(int(key.get_slice(",", 0)), int(key.get_slice(",", 1)))] = baked.tiles[key]
		for slug: String in baked.looks: dt_looks[slug] = [Color(baked.looks[slug][0]), float(baked.looks[slug][1])]
	if FileAccess.file_exists(DT_DECEMBER):
		var december: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DT_DECEMBER)).buildings
		for slug: String in december:
			if ResourceLoader.exists(december[slug].near) and ResourceLoader.exists(december[slug].far): dt_whole[slug] = december[slug]
	if FileAccess.file_exists(DT_HERO_FACADES):
		var hero_catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DT_HERO_FACADES))
		for hero in hero_catalog.get("entries", []):
			if dt_whole.has(hero.massing_slug): continue
			if hero.get("anchor_in_footprint", false) and ResourceLoader.exists(hero.get("model", "")):
				dt_hero_skins.get_or_add(hero.massing_slug, []).append(hero)
	if not FileAccess.file_exists(DT_CAT):
		return
	var cat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DT_CAT))
	var far := {}
	for t in cat.tiles:
		far[Vector2i(t.tile[0], t.tile[1])] = t.path
	dt_decks.clear()
	for b in cat.buildings:
		if dt_whole.has(b.slug):
			b.path = dt_whole[b.slug].near
			b.lod1 = dt_whole[b.slug].far
		# b33: dt_m0055_p0153 (a 2014-model brick strip, 7.9 m high from 12 m below the bank) stood across the SRT's north
		# edge and the foot of Furman College Way in Falls Park, a 3 m wall in the trail.
		if (b.slug == GREEN.BUILDING and ResourceLoader.exists(GREEN.MESH+"theatre.res")) or \
				b.slug in ["dt_p0311_p0454","dt_m0059_m0236","dt_m0119_m0297","dt_m0252_p0848","dt_m0113_p0098","dt_m0164_m0321","dt_m0053_m0095","dt_m0060_m0139","dt_m0055_p0153"] or \
				(falls != null and b.slug in ["dt_m0006_p0106","dt_p0109_p0117"]):
			# Dropping the individual entry is insufficient: the merged far tile
			# still contains the obsolete mass. Force filtered LOD1s at every range.
			var authored_key := Vector2i(b.tile[0],b.tile[1])
			dt_tiles.get_or_add(authored_key,{"far":far.get(authored_key,""),"b":[]})["authored"]=true
			for ring in ([] if b.slug == "dt_m0055_p0153" else b.footprint):  # b33: the trail strip reserves no footprint
				var reserved := PackedVector2Array()
				for point in ring: reserved.append(Vector2(point[0],point[1]))
				if reserved.size()>=3 and _area(reserved)>.01:
					dt_authored_footprints.append(reserved)
					_index_poly(reserved)
			continue
		if b.kind == "bridge" and falls != null:  # a road bridge over the falls footprint (S Main St): the deck the street needs
			var over := false
			for ring in b.footprint:
				for q in ring:
					over = over or _in_falls(Vector2(q[0], q[1]))
			if over:
				_dt_deck_add(b)
		if (b.kind != "building" and not (b.kind == "elevated" and dt_hero_skins.has(b.slug))) or b.under_landmark != null:  # validated authored elevated heroes (Chamber) are buildings; road decks remain separate
			continue
		var c := Vector2(b.position[0], b.position[2])
		var k := Vector2i(b.tile[0], b.tile[1])
		var packed_fp := []
		var in_f := _in_falls(c)
		for ring in b.footprint:
			var pv := PackedVector2Array()
			for q in ring:
				var v := Vector2(q[0], q[1])
				pv.append(v)
				in_f = in_f or _in_falls(v)
			packed_fp.append(pv)
		# Fresh compact dictionary avoids retaining the oversized JSON hash table and audit-only keys.
		var nb := {
			"slug": b.slug, "path": b.path, "lod1": b.lod1,
			"position": b.position, "tile": b.tile,
			"footprint": packed_fp, "footprint_area_m2": b.footprint_area_m2,
			"height_m": b.height_m, "grade_y": b.grade_y,
			"kind": b.kind, "under_landmark": b.under_landmark,
			"colour": b.colour, "seed": b.seed,
		}
		if b.has("terrain_under_footprint_y"):
			nb["terrain_under_footprint_y"] = b.terrain_under_footprint_y
		if b.has("landmarks") and b.landmarks is Array and not b.landmarks.is_empty():
			nb["landmarks"] = b.landmarks
		dt_tiles.get_or_add(k, {"far": far.get(k, ""), "b": []}).b.append(nb)
		if _under_landmark(c) or in_f:  # a hero glb / the falls model stands here: left out (its tile draws per-building LOD1s)
			dt_skip[nb.slug] = "landmark"
			continue
		var bi := dt_list.size()
		dt_list.append(nb)
		for pv: PackedVector2Array in packed_fp:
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
				# b47 GEOMETRY: intersect_polygons returns its outer rings counter-clockwise whatever fp's winding (holes the
				# other way), so the old "sign relative to fp" made every clockwise footprint (695 of 9302) count as no
				# overlap: its OSM box was built inside the City building ("a building inside another" on Main St).
				var signed := 0.0
				for part: PackedVector2Array in Geometry2D.intersect_polygons(fp, dt_polys[i][0]):
					for j in part.size():
						signed += part[j].cross(part[(j + 1) % part.size()]) * 0.5
				var ov := absf(signed)
				if ov > 0.01:
					out[dt_polys[i][2]] = out.get(dt_polys[i][2], 0.0) + ov
	return out

# OSM and City surveys can split the same landmark into different outlines.
# Reserve a substantial shared footprint before the Main St storefront exception:
# otherwise the OSM max-height box covers the stepped roof and rooftop sign.
func _dt_hero_replaces(fp: PackedVector2Array) -> bool:
	var a := _area(fp)
	var bounds := Rect2(fp[0],Vector2.ZERO)
	for point in fp: bounds=bounds.expand(point)
	var candidates := {}
	for x in range(floori(bounds.position.x/DT_CELL),floori(bounds.end.x/DT_CELL)+1):
		for z in range(floori(bounds.position.y/DT_CELL),floori(bounds.end.y/DT_CELL)+1):
			for pi in dt_grid.get(Vector2i(x,z),PackedInt32Array()):
				if dt_polys[pi][1].intersects(bounds): candidates[dt_polys[pi][2]]=true
	# Frontage subtraction may reverse winding: candidates must not depend on
	# _dt_overlaps' signed ring sum, or a positive shared area can be discarded.
	for bi in candidates:
		var b: Dictionary = dt_list[bi]
		if not dt_hero_skins.has(b.slug) and not dt_whole.has(b.slug): continue
		var overlap := 0.0
		var host_area := 0.0
		for ring in b.footprint:
			var host: PackedVector2Array
			if ring is PackedVector2Array:
				host = ring
			else:
				host = PackedVector2Array()
				for q in ring: host.append(Vector2(q[0],q[1]))
			host_area += _area(host)
			for part in Geometry2D.intersect_polygons(fp,host): overlap += _area(part)
		if overlap > .1*a and overlap > .25*host_area:
			return true
	return false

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

# The county splits The Commons into nine contiguous warehouses. Keep their
# real footprints in the city index but replace generic massing on both sides
# of a cache load. The new shells are instantiated once with trail features.
var _commons_lots := {}
var overrides_built := {}
func _overrides_load():
	_commons_lots.clear()
	overrides_built.clear()
	# The low building at the garden has its surveyed shell and canopy.
	dt_skip[WELBORN.GARDEN_LOT] = "unity_park"
	if not OS.has_feature("web"):
		for slug: String in [
			"dt_m0483_p0288", "dt_m0474_p0297", "dt_m0465_p0271", "dt_m0453_p0291", # Gather GVL
			"dt_m0419_p0366", # South Carolina Children's Theatre
			"dt_m0666_p0470", # Shoeless Joe Jackson Museum
			"dt_p0629_m1363", "dt_p0665_m1278", "dt_p0701_m1307", # McPherson Park
			"dt_m0637_m0522", "dt_m0621_m0584", # Kroc Tennis Center Clubhouse & court shed
		]:
			dt_skip[slug] = "landmark"
	var points := PackedVector2Array()
	for u in WELBORN.CENTERS: points.append(WELBORN.to_map(u,-14.))
	for bi in _fb_n():
		var fp := _fb_pts(bi)
		if fp.is_empty() or not WELBORN.BOUNDS.has_point(fp[0]): continue
		for point in points:
			if not Geometry2D.is_point_in_polygon(point,fp): continue
			_commons_lots[bi]=true
			var area := _dt_overlaps(fp)
			for bj in area:
				if area[bj] > .3 * float(dt_list[bj].footprint_area_m2):
					dt_skip[dt_list[bj].slug] = "the_commons"
			break
	overrides_built["the_commons"] = _commons_lots.size()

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
		var cat := _page_at(_cw_pages, _cw_ids, _gcell(p))
		for cj in _cw_ids[cat]:
			var i := _cw_ids[cat + 1 + cj]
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

var _marquette_lot := -1  # Footprint replaced by the chamfered corner market.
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

const DT_ASK_MS := 3000
var _dt_asked := {}  # tile -> when all its buildings were last found in memory
func _dt_stream(focus: Array, sync := false):  # sync: checks / budget < 0, everything in range at once
	if dt_tiles.is_empty() or server:
		return
	if dt_root == null:
		dt_root = Node3D.new()
		dt_root.name = "downtown"
		add_child(dt_root)
	var near_r := _dt_tile_near()
	var switched := false
	PerfTelemetry.span_begin(&"dt_scan")
	var ordered: Array = []
	for key: Vector2i in dt_tiles: ordered.append([_tile_dist(key, focus), key])
	ordered.sort_custom(func(a,b): return a[0] < b[0])
	for candidate in ordered:
		var k: Vector2i = candidate[1]
		var d: float = candidate[0]
		var cur: Array = dt_shown.get(k, ["", null])
		var want := ""
		if d < near_r or (cur[0] == "near" and d < near_r + 50.0):
			want = "near"
		elif d < _dt_far_range() + tier.hyst:
			want = "far"
		if d < near_r + DT_PREFETCH and not sync and _dt_threads() and Time.get_ticks_msec() - int(_dt_asked.get(k, -DT_ASK_MS)) >= DT_ASK_MS:
			PerfTelemetry.span_begin(&"dt_prefetch")
			var missing := false
			for b in dt_tiles[k].b:
				for original: String in [b.path, b.lod1]:
					var p := _dt_resource_path(original)
					if ResourceLoader.has_cached(p): continue
					missing = true
					if LoadGate.status(p) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
						LoadGate.request(p)
			if not missing: _dt_asked[k] = Time.get_ticks_msec()  # all here: ask again in a few seconds, not four times a second
			PerfTelemetry.span_end(&"dt_prefetch")
		if want == cur[0]:
			continue
		if switched and not sync and pump_budget_ms <= STREAM_BUDGET_MS * 2.0: continue
		if want == "near" and not sync and (switched or not _dt_ready(k)):
			if cur[0] == "":  # keep the far mesh until the tile's glbs are loaded
				want = "far"
				if want == cur[0]:
					continue
			else:
				continue
		if want == "far" and not sync and _dt_threads() and not b32_off and not _dt_far_ready(k):
			continue  # Includes the near-to-far fallback: never wait for a worker during activation.
		var keep: Node3D = null
		if cur[1]:
			dt_detail_shown.erase(k)  # a detail child goes away with its near parent
			var previous := _dt_cancel_fill(cur[1])
			if want != "" and not sync:
				keep = previous if is_instance_valid(previous) else cur[1]
				if keep != cur[1]: cur[1].queue_free()
			else:
				if is_instance_valid(previous): previous.queue_free()
				cur[1].queue_free()
		dt_shown.erase(k)
		if want == "":
			continue
		PerfTelemetry.span_begin(&"dt_activate")
		dt_shown[k] = [want, _dt_near(k, keep, sync) if want == "near" else _dt_far(k, sync, keep)]
		PerfTelemetry.span_end(&"dt_activate")
		switched = true  # at most one downtown transition per planner call
	PerfTelemetry.span_end(&"dt_scan")
	if sync: _dt_fill(-1.0)
	PerfTelemetry.span_begin(&"dt_detail")
	_dt_detail_update(sync)
	PerfTelemetry.span_end(&"dt_detail")

func _dt_detail_update(sync := false):
	if not detail_bubble_active:
		return
	var added := false
	for k: Vector2i in dt_shown:
		var entry: Array = dt_shown[k]
		if entry[0] != "near" or not is_instance_valid(entry[1]):
			dt_detail_shown.erase(k)
			continue
		var d := _tile_dist(k, detail_bubble_points())
		var had := dt_detail_shown.has(k)
		var want := detail_bubble_radius > 0.0 and d < detail_bubble_radius + (100.0 if had else 50.0)
		if want == had:
			continue
		if want and not sync and (added or not _dt_ready(k)):
			continue
		for m: MeshInstance3D in entry[1].find_children("*", "MeshInstance3D", true, false):
			if m.name.ends_with("_lod1") and (not want or sync):
				m.visibility_range_begin = DT_NEAR if want else 0.0
		if want:
			dt_detail_shown[k] = _dt_detail(k, entry[1], sync)
			added = true
		else:
			_dt_cancel_fill(dt_detail_shown[k])
			dt_detail_shown[k].free()
			dt_detail_shown.erase(k)

func _dt_detail(k: Vector2i, near_node: Node3D, sync := true) -> Node3D:
	var detail := Node3D.new()
	detail.name = "detail_%d_%d" % [k.x, k.y]
	detail.add_to_group("detail_bubble_visual")
	near_node.add_child(detail)
	if not sync:
		# Keep LOD1 visible while fine meshes are prepared one building per
		# maintenance turn. A whole downtown tile used to activate in one call.
		detail.visible = false
		var at := _dt_fill_q.size()
		for i in _dt_fill_q.size():
			if _dt_fill_q[i].size() > 4 and _dt_fill_q[i][4] == "far": at = i; break
		_dt_fill_q.insert(at, [k,detail,0,null,"detail"])
		return detail
	for i in dt_tiles[k].b.size(): _dt_detail_add(k, detail, i)
	_mob_node(detail)
	if _district_rings.has("buildings"): _district_dt_node(detail)
	return detail

func _dt_detail_add(k: Vector2i, detail: Node3D, index: int):
	var b: Dictionary = dt_tiles[k].b[index]
	if dt_skip.has(b.slug) or b.slug in DT_STABLE_MASSINGS: return
	var i0: Node3D = _dt_scene(b.path).instantiate()
	for body: CollisionObject3D in i0.find_children("*", "CollisionObject3D", true, false):
		body.free()  # the separate near collider host remains unchanged
	i0.position = Vector3(b.position[0], b.position[1], b.position[2])
	detail.add_child(i0)
	_dt_meshes(i0, b.slug, 0.0, DT_NEAR)
	_dt_hero_add(b, i0)

# Threaded glb loads only with a real renderer: the headless dummy renderer's mesh RIDs are not thread safe (checks
# crashed in the scene cull after a threaded downtown load), so there every load is a plain one on demand.
func _dt_threads() -> bool:
	return _resource_threads()

func _dt_ready(k: Vector2i) -> bool:
	if not _dt_threads():
		return true
	for b in dt_tiles[k].b:
		for original: String in [b.path, b.lod1]:
			var p := _dt_resource_path(original)
			if not ResourceLoader.has_cached(p) and LoadGate.status(p) != ResourceLoader.THREAD_LOAD_LOADED:
				return false
	return true

var _dt_prepared := {}
var _dt_prepared_loaded := false
func _dt_resource_path(path: String) -> String:
	if not _dt_prepared_loaded:
		_dt_prepared_loaded = true
		if FileAccess.file_exists("res://data/prepared_city.json"):
			var manifest = JSON.parse_string(FileAccess.get_file_as_string("res://data/prepared_city.json"))
			if manifest is Dictionary and manifest.get("version") == 1:
				for source: String in manifest.scenes:
					if manifest.scenes[source].get("native_only", false) and (server or OS.has_feature("web")): continue
					var prepared: String = manifest.scenes[source].path
					if ResourceLoader.exists(prepared): _dt_prepared[source] = prepared
	return _dt_prepared.get(path, path)

func _dt_scene(original: String) -> PackedScene:
	# b32: a request still in progress is waited for (load() of a path a worker is loading raced it: a crash)
	var p := _dt_resource_path(original)
	var st := LoadGate.status(p)
	return LoadGate.fetch(p) if st == ResourceLoader.THREAD_LOAD_LOADED or st == ResourceLoader.THREAD_LOAD_IN_PROGRESS else load(p)

var _december_mat: ShaderMaterial  # one material for every December building: walls, windows, signs and lamps
func _december_meshes(n: Node, name: String, begin: float, end: float):
	if _december_mat == null:
		_december_mat = ShaderMaterial.new()
		_december_mat.shader = load("res://world/court_square.gdshader")
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		m.name = "december_" + name  # not "buildings_": it lights its own windows
		m.material_override = _december_mat
		m.visibility_range_begin = begin
		m.visibility_range_end = end

# Landmarks redrawn with the downtown kit (assets-src/december24) name their material "court_square" in the glb.
func _kit_paint(n: Node):
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var own: Material = m.mesh.surface_get_material(0) if m.mesh != null and m.mesh.get_surface_count() > 0 else null
		if own == null or own.resource_name != "court_square": continue
		if _december_mat == null:
			_december_mat = ShaderMaterial.new()
			_december_mat.shader = load("res://world/court_square.gdshader")
		m.material_override = _december_mat

func _dt_meshes(n: Node, name: String, begin: float, end: float):
	var slug := name.trim_suffix("_lod1")
	if dt_whole.has(slug) or n.has_meta("wellness_arena"):
		_december_meshes(n, name, begin, end)
		return
	# Belladina's block falls 1.5 m to the rear. Start the Washington Street
	# facade at its uphill door, keeping the roof and collision hull in place.
	var mat := _bld_mat()
	if slug == "dt_p0123_m0588" and terrain != null:
		var sill: float = terrain.height(143.5, -595.9) + Y.sidewalk
		mat = mat.duplicate()
		mat.set_shader_parameter("frontage_grade", Vector3(.356, -.934, sill))
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		# Cull metadata is keyed by the original GLB node path. Streaming renames
		# meshes for visibility/night filters before applying hero source cleanup.
		if dt_hero_skins.has(slug) and not m.has_meta("hero_source_node"):
			m.set_meta("hero_source_node", str(n.get_path_to(m)))
		m.name = "buildings_dt_" + name  # _win_ok: the night windows overlay (windows.gdshader, UV.x seed)
		m.material_override = mat
		if mat != _bmat: m.set_meta("emissive", true)  # same built-in night windows as _bmat
		m.visibility_range_begin = begin
		m.visibility_range_end = end
		if night_on and _win_ok(m):
			m.material_overlay = _win_mat

# A near tile's buildings are instantiated one per frame (up to DT_FILL_MS, _dt_fill) under the tile's far mesh,
# which stays until the last one is in (no hitch of ~40 glbs in one frame, no gap while it fills); sync: all at once.
const DT_FILL_MS := 2.0
var _dt_fill_q := []  # [tile, replacement node, building index, previous proxy, optional "far"/"detail", held scenes]
func _dt_cancel_fill(node: Node3D) -> Node3D:
	for i in range(_dt_fill_q.size()-1,-1,-1):
		var entry: Array = _dt_fill_q[i]
		if entry[1] == node:
			_dt_fill_q.remove_at(i)
			return entry[3] if is_instance_valid(entry[3]) else null
	return null
func _dt_near(k: Vector2i, keep: Node3D = null, sync := true) -> Node3D:
	var n := Node3D.new()
	n.name = "near_%d_%d" % [k.x, k.y]
	dt_root.add_child(n)
	if sync:
		for i in dt_tiles[k].b.size():
			_dt_add(k, n, i)
		_mob_node(n)
		return n
	# Preserve near-job FIFO, ahead of less urgent far replacements.
	var at := _dt_fill_q.size()
	for i in _dt_fill_q.size():
		if _dt_fill_q[i].size() > 4 and _dt_fill_q[i][4] == "far":
			at = i
			break
	_dt_fill_q.insert(at, [k, n, 0, keep])
	return n

func _dt_fill(budget_ms: float):
	var t0 := Time.get_ticks_usec()
	while not _dt_fill_q.is_empty() and (budget_ms < 0.0 or Time.get_ticks_usec() - t0 < budget_ms * 1000.0):
		var e: Array = _dt_fill_q[0]
		if not is_instance_valid(e[1]):
			if is_instance_valid(e[3]): e[3].queue_free()
			_dt_fill_q.pop_front()
			continue
		var bs: Array = dt_tiles[e[0]].b
		var far: bool = e.size() > 4 and e[4] == "far"
		var detail: bool = e.size() > 4 and e[4] == "detail"
		if e[2] < bs.size():
			var skipped: bool = dt_skip.has(bs[e[2]].slug) or (far and _dt_far_omits(e[0], bs[e[2]])) or (detail and bs[e[2]].slug in DT_STABLE_MASSINGS)
			var add_t0 := Time.get_ticks_usec()
			if far: _dt_far_add(e[0],e[1],e[2],e[5])
			elif detail: _dt_detail_add(e[0], e[1], e[2])
			else: _dt_add(e[0], e[1], e[2])
			_slow("dt_far_add" if far else ("dt_detail_add" if detail else "dt_add"), Time.get_ticks_usec() - add_t0)
			e[2] += 1
			# A building instantiates two GLBs and collision; the time budget cannot
			# interrupt that work, so spread completed buildings across frames.
			if not skipped and budget_ms >= 0.0:
				break
			continue
		if far:
			_dt_far_finish(e[0],e[1])
			e[1].visible = true
		else:
			_mob_node(e[1])
			if detail:
				if _district_rings.has("buildings"): _district_dt_node(e[1])
				for mesh: MeshInstance3D in e[1].get_parent().find_children("*", "MeshInstance3D", true, false):
					if mesh.name.ends_with("_lod1"): mesh.visibility_range_begin = DT_NEAR
				e[1].visible = true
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
		if _district_rings.has("buildings"):  # b36: the Conference District site
			_district_dt_inst(i0)
			_district_dt_inst(i1)
		if b.slug in DT_STABLE_MASSINGS:
			_dt_meshes(i0, b.slug, 0.0, _dt_far_range())
			for mesh: MeshInstance3D in i1.find_children("*", "MeshInstance3D", true, false): mesh.free()
		elif detail_bubble_active:
			# Keep the exact LOD0 collision hulls at the existing near radius.
			# Fine meshes are instantiated separately only inside the visual bubble.
			for m: MeshInstance3D in i0.find_children("*", "MeshInstance3D", true, false):
				m.free()
			# while the fine meshes are still being made (_dt_detail) the plain ones show from right here: no gap after a jump
			_dt_meshes(i1, b.slug + "_lod1", DT_NEAR if dt_detail_shown.has(k) and dt_detail_shown[k].visible else 0.0, _dt_far_range())
		else:
			_dt_meshes(i0, b.slug, 0.0, DT_NEAR)
			_dt_meshes(i1, b.slug + "_lod1", DT_NEAR, _dt_far_range())
			_dt_hero_add(b, i0)
		_dt_hero_base(b, i1)
		_dt_hero_base(b, i0)
		if b.slug == "dt_p0051_m0087":  # the gardens, furniture and colliders of its roofs
			preload("res://world/falls_tower_roof.gd").build(i0)
		_dt_hero_add(b, i0, true)  # seen from across town, so it stays to the far range

var _court_masonry: ShaderMaterial
var _hero_masonry: ShaderMaterial
var _hero_base_materials: Dictionary={}
# b47 GEOMETRY (tools/audit_geometry.gd skin_zfight): the hero skins were authored on the City massing's own wall and
# roof planes, so the massing under them z-fought through the brick (983 m2 of the Westin Poinsett / main_st_block skin
# on S Main lay on dt_p0088_m0416). Under a skin the massing's meshes are drawn shrunk along their own normals by
# HERO_INSET (every wall steps back, every roof drops, whatever the footprint's shape): the skin always draws in front.
# The massing wall triangles a skin stands in front of (within 2.5 m: recessed windows, arcades) are left out as well
# (data/hero_massing_cull.json, tools/bake_hero_massing_cull.gd), so the massing never shows in front of the facade.
# One copy per source mesh; collision (the -colonly hull) is untouched.
const HERO_INSET := 0.25
const HERO_CULL := "res://data/hero_massing_cull.json"
var _hero_shrunk := {}  # source Mesh -> shrunk ArrayMesh
var _hero_cull = null   # glb path -> {"node path:surface": [triangle indices]}
func _dt_hero_inset(b: Dictionary, host: Node3D):
	if host.has_meta("hero_inset"):
		return
	host.set_meta("hero_inset", true)
	if _hero_cull == null:
		var data = JSON.parse_string(FileAccess.get_file_as_string(HERO_CULL)) if FileAccess.file_exists(HERO_CULL) else null
		_hero_cull = data.get("massings", {}) if data is Dictionary else {}
	var culls: Dictionary = _hero_cull.get(host.scene_file_path, {})
	for mi: MeshInstance3D in host.find_children("*", "MeshInstance3D", true, false):
		var up: Node = mi.get_parent()
		var authored := false
		while up != host and up != null:
			authored = authored or str(up.name).begins_with("hero_facade_")
			up = up.get_parent()
		if authored or mi.mesh == null:
			continue
		if not _hero_shrunk.has(mi.mesh):
			var out := ArrayMesh.new()
			for si in mi.mesh.get_surface_count():
				var arr: Array = mi.mesh.surface_get_arrays(si)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var ns = arr[Mesh.ARRAY_NORMAL]
				if ns is PackedVector3Array and ns.size() == vs.size():
					for i in vs.size():
						vs[i] -= ns[i] * HERO_INSET
					arr[Mesh.ARRAY_VERTEX] = vs
				var source_node: String = str(mi.get_meta("hero_source_node", str(host.get_path_to(mi))))
				var drop: Array = culls.get("%s:%d" % [source_node, si], [])
				var idx = arr[Mesh.ARRAY_INDEX]
				if not drop.is_empty() and idx is PackedInt32Array and idx.size() > 0:
					var gone := {}
					for t in drop:
						gone[int(t)] = true
					var kept := PackedInt32Array()
					for t in idx.size() / 3:
						if not gone.has(t):
							kept.append_array([idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]])
					arr[Mesh.ARRAY_INDEX] = kept
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				out.surface_set_material(si, mi.mesh.surface_get_material(si))
			_hero_shrunk[mi.mesh] = out
		mi.mesh = _hero_shrunk[mi.mesh]

func _dt_hero_base(b: Dictionary, host: Node3D):
	if not dt_hero_skins.has(b.slug): return
	_dt_hero_inset(b, host)
	if not dt_hero_skins[b.slug].any(func(h): return h.id == "westin_poinsett"): return
	if not _hero_base_materials.has(b.slug):
		var mat:=ShaderMaterial.new()
		mat.shader=load("res://world/hero_massing.gdshader")
		_hero_base_materials[b.slug]=mat
	for mesh: MeshInstance3D in host.find_children("*","MeshInstance3D",true,false):
		var parent: Node=mesh.get_parent()
		var authored:=false
		while parent != host:
			if parent.name.begins_with("hero_facade_"):
				authored=true
				break
			parent=parent.get_parent()
		if not authored: mesh.material_override=_hero_base_materials[b.slug]
func _dt_hero_add(b: Dictionary, i0: Node3D, persistent := false, scenes: Dictionary = {}):
	_dt_hero_base(b,i0)
	if not dt_hero_skins.has(b.slug):
		return
	for hero: Dictionary in dt_hero_skins[b.slug]:
		if (hero.style in DT_PERSISTENT_STYLES) != persistent:  # persistent skins (whole tile range) and near skins (DT_NEAR) are added separately
			continue
		var skin_scene: PackedScene = scenes[hero.model] if scenes.has(hero.model) else _dt_scene(hero.model)
		var skin: Node3D = skin_scene.instantiate()
		skin.name = "hero_facade_" + hero.id
		i0.add_child(skin)
		if hero.get("court_square", false):
			if _court_masonry == null:
				_court_masonry = ShaderMaterial.new()
				_court_masonry.shader = load("res://world/court_square.gdshader")
			# Gleaming letters, crest, back and sign supports are part of the
			# imported hotel. No Labels at a different position or distance.
			for m: MeshInstance3D in skin.find_children("*", "MeshInstance3D", true, false):
				m.material_override = _court_masonry
				var small_details := m.name == &"Court_Square_clock_and_pools"
				m.visibility_range_end = _dt_far_range() if persistent and not small_details else DT_NEAR
			continue
		var finish := StandardMaterial3D.new()
		finish.vertex_color_use_as_albedo = true
		finish.cull_mode = BaseMaterial3D.CULL_DISABLED  # b47 GEOMETRY: some skin walls are wound inward (skin_inverted)
		finish.roughness = 0.82
		for m: MeshInstance3D in skin.find_children("*", "MeshInstance3D", true, false):
			if hero.style in ["hotel", "brown_brick", "chamber", "neoclassical", "plaza_tower", "office"]:
				if _hero_masonry == null:
					_hero_masonry = ShaderMaterial.new()
					_hero_masonry.shader = load("res://world/hero_masonry.gdshader")
				m.material_override = _hero_masonry
			else: m.material_override = finish
			m.visibility_range_end = _dt_far_range() if persistent else DT_NEAR

func _dt_far_ready(k: Vector2i) -> bool:
	var p: String = dt_tiles[k].far
	var skipped := _dt_split(k)
	var paths: Array = _dt_far_paths(k) if skipped else ([p] if p != "" else [])
	var ok := true
	for original: String in paths:
		var q := _dt_resource_path(original)
		if q == "" or ResourceLoader.has_cached(q) or not ResourceLoader.exists(q):
			continue
		match LoadGate.status(q):
			ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				LoadGate.request(q)
				ok = false
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				ok = false
			ResourceLoader.THREAD_LOAD_LOADED:
				_dt_held[q] = LoadGate.fetch(q)  # cached now; held until the far tile is made
			_:
				pass
	return ok

# Include persistent authored facades in readiness and lifetime retention.
func _dt_far_paths(k: Vector2i) -> Array:
	var baked := _dt_far_baked(k)
	var paths := [] if baked == "" else [baked]
	for b in dt_tiles[k].b:
		if _dt_far_omits(k, b): continue
		var path: String = b.path if b.slug in DT_STABLE_MASSINGS else b.lod1
		if not paths.has(path): paths.append(path)
		for hero in dt_hero_skins.get(b.slug, []):
			if hero.style in DT_PERSISTENT_STYLES and not paths.has(hero.model):
				paths.append(hero.model)
	return paths

var _dt_held := {}  # b32: merged downtown tiles loaded on a worker, held until instantiated
func _dt_far(k: Vector2i, sync := true, keep: Node3D = null) -> Node3D:
	var n := Node3D.new()
	n.name = "far_%d_%d" % [k.x, k.y]
	var p: String = dt_tiles[k].far
	var skipped := _dt_split(k)
	if skipped:  # a city building left out here: the tile's per-building LOD1s instead of its merged mesh
		var baked := _dt_far_baked(k)
		if baked != "":
			var merged: Node3D = _dt_scene(baked).instantiate()
			n.add_child(merged)
			for part: Node3D in merged.get_children():
				if part.name == &"december": _december_meshes(part, "tile_%d_%d" % [k.x, k.y], 0.0, _dt_far_range())
				else: _dt_meshes(part, "tile_%d_%d" % [k.x, k.y], 0.0, _dt_far_range())
			sync = sync or not dt_tiles[k].b.any(func(b): return dt_hero_skins.has(b.slug) and not dt_skip.has(b.slug))  # nothing left to add
		if not sync:
			dt_root.add_child(n)
			n.visible = not is_instance_valid(keep)
			# Hold each tile's loaded scenes until completion/cancellation. Another
			# tile finishing clears _dt_held, but cannot evict this job's resources.
			var scenes := {}
			for path: String in _dt_far_paths(k): scenes[path] = _dt_scene(path)
			_dt_fill_q.append([k,n,0,keep,"far",scenes])
			return n
		for i in dt_tiles[k].b.size(): _dt_far_add(k,n,i)
	elif p != "" and ResourceLoader.exists(p):
		var i: Node3D = _dt_scene(p).instantiate()  # glb node at the tile centre, vertices relative: identity here
		n.add_child(i)
		_dt_meshes(i, "tile_%d_%d" % [k.x, k.y], 0.0, _dt_far_range())
	dt_root.add_child(n)
	_dt_far_finish(k,n)
	if is_instance_valid(keep): keep.queue_free()
	return n

func _dt_far_add(k: Vector2i, n: Node3D, index: int, scenes: Dictionary = {}):
	var b: Dictionary = dt_tiles[k].b[index]
	if _dt_far_omits(k, b):
		return
	var stable: bool = b.slug in DT_STABLE_MASSINGS
	var path: String = b.path if stable else b.lod1
	var scene: PackedScene = scenes[path] if scenes.has(path) else _dt_scene(path)
	var i1: Node3D = scene.instantiate()
	for cb in i1.find_children("*", "CollisionObject3D", true, false):
		cb.get_parent().remove_child(cb)
		cb.free()
	i1.position = Vector3(b.position[0], b.position[1], b.position[2])
	n.add_child(i1)
	_dt_meshes(i1, b.slug if stable else b.slug + "_lod1", 0.0, _dt_far_range())
	_dt_hero_add(b, i1, true, scenes)

func _dt_far_finish(k: Vector2i, n: Node3D):
	if _district_rings.has("buildings"): _district_dt_node(n)
	_dt_held.clear()
	if far_radius() > 0.0:
		# b32: every far mesh of the tile is measured from the tile's box, the box its far-field stand-in (far_field.gd) begins at,
		# so beyond _dt_far_range() the downtown blocks hand over to boxes instead of vanishing
		var box := _cell_box(k, TILE)
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			m.custom_aabb = m.global_transform.affine_inverse() * box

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

# Fixed sites keep their colliders, lamps, groups and material overrides in
# place. Stream only the GLB meshes, ahead of both the tile and draw ranges.
func _track_site_meshes(site: Node3D, path: String):
	if server or OS.has_feature("web") or density >= 1.0 or not ResourceLoader.exists(path):
		return
	var meshes := site.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty(): return
	var radius: float = tier.stream
	for m: MeshInstance3D in meshes:
		if m.visibility_range_end <= 0.0: return
		var center: Vector3 = m.global_transform * m.get_aabb().get_center()
		radius = maxf(radius, site.global_position.distance_to(center) + m.visibility_range_end + m.visibility_range_end_margin)
	_glbs.append([site, meshes, _site_meshes_load.bind(site, path), radius + tier.hyst, path])
	_stream_glbs([stream_focus], _glbs.size() - 1, 0.0)

func _site_meshes_load(site: Node3D, path: String) -> Array:
	var source: Node = load(path).instantiate()
	var meshes := []
	for m: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		var target: MeshInstance3D = site.get_node(source.get_path_to(m))
		target.mesh = m.mesh
		meshes.append(target)
	source.free()
	return meshes

# Load the tracked glbs within their radius (e[3]) of a focus point, free the instances of those beyond it + hyst
# (their emissive materials leave the night list; jets, mists and windsocks drop freed nodes). only: one entry.
# sync = false (play): a glb coming into range is first loaded on a worker thread (ResourceLoader threaded request,
# its textures included) and instantiated on a later call once loaded, so streaming it costs the main thread only
# the instantiate; at most GLB_PER_CALL instantiations per call.
const GLB_PER_CALL := 1
const GLB_PREFETCH_M := 420.0
const GLB_DEFER_MAX := 20  # frames a busy pump may hold the instantiate back
const GLB_SCAN_MAX := 15   # b39
var _glb_scan_at := Vector2.INF
var _glb_scan_skip := 0
var _glb_scan_due := true
var _glb_inst_seen := -1
var _glb_defer := 0
var glb_activation_metrics := {"calls": 0, "instantiations": 0, "max_per_call": 0, "max_inst_us": 0}
var _glb_req := {}  # path -> true while a threaded load is in flight
var _glb_ready := {}  # path -> its loaded PackedScene, held until its entry instantiates it
# b40 ROBUST: a glb whose (re)load cost the main thread KEEP_WARM_MS or more (Falls Park: its setup reads its ground and
# water meshes back and builds the concave collider; 100+ ms on re-entry) stays loaded once it has been, on desktop and
# the Deck (KEEP_WARM_MAX of them): beyond its draw range it costs no draw, only memory.
const KEEP_WARM_MS := 40.0
const KEEP_WARM_MAX := 8
const KEEP_WARM_NAMES := ["falls_park"]  # known heavy (160 ms headless re-entry) and loaded at boot (not timed there): kept from the start
var _glb_warm := {}  # tracked node instance id -> true
func _keep_warm_ok() -> bool:
	return not server and not OS.has_feature("mobile") and not OS.has_feature("web") and not b40_stream_off

func _stream_glbs(focus: Array, only := -1, hyst := -1.0, sync := true):
	glb_activation_metrics.calls += 1
	var threaded := not sync and _resource_threads()
	if hyst < 0.0:
		hyst = tier.hyst
	var dirty := false
	var inst_left := GLB_PER_CALL
	for path in _glb_req.keys():  # finished threaded loads (also of entries that went out of range meanwhile)
		var st0 := LoadGate.status(path)
		if st0 != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_glb_req.erase(path)
			if st0 == ResourceLoader.THREAD_LOAD_LOADED:
				var tget := Time.get_ticks_usec()
				_glb_ready[path] = LoadGate.fetch(path)  # held until instantiated (a cache hit)
				PerfTelemetry.note_glb(path.get_file(), path, Time.get_ticks_usec() - tget, "threaded_get")
				if _glb_ready.size() > 12:
					_glb_ready.erase(_glb_ready.keys()[0])
			_glb_scan_due = true
	# b39: the scan below (every tracked glb's distance, ~0.4 ms a frame on the M1) runs when the focus moved 2 m, something
	# in range still waits (a load, the instantiate pacing), or every GLB_SCAN_MAX frames
	if not sync and only < 0 and not focus.is_empty() and not PerfTelemetry.b39_off:
		var f0: Vector2 = focus[0]
		if not _glb_scan_due and f0.distance_squared_to(_glb_scan_at) < 4.0 and _glb_scan_skip < GLB_SCAN_MAX:
			_glb_scan_skip += 1
			return
		_glb_scan_at = f0
		_glb_scan_skip = 0
		_glb_scan_due = false
	var loaded0 := -1 if only >= 0 else int(stats.get("glbs_loaded", -1))
	var order: Array = range(_glbs.size()) if only < 0 else [only]
	if only < 0 and not stream_extra.is_empty():
		var prio := []
		var rest := []
		for i in _glbs.size():
			var e0: Array = _glbs[i]
			var c0: Vector3 = e0[0].global_position if e0[0].is_inside_tree() else e0[0].position
			var p0 := Vector2(c0.x, c0.z)
			var near := false
			for pt in stream_extra:
				if pt is Vector2:
					var ep: Vector2 = pt
					if p0.distance_to(ep) < minf(float(e0[3]), TOUR_RING_M):
						near = true
						break
			if near: prio.append(i)
			else: rest.append(i)
		order = prio + rest
	for i in order:
		var e: Array = _glbs[i]
		var c: Vector3 = e[0].global_position if e[0].is_inside_tree() else e[0].position
		var d := INF
		for p: Vector2 in focus:
			d = minf(d, p.distance_to(Vector2(c.x, c.z)))
		if e[1].is_empty() and d < e[3] + GLB_PREFETCH_M and threaded:
			var prefetch_path: String = e[4] if e.size() > 4 else ""
			if prefetch_path != "" and not ResourceLoader.has_cached(prefetch_path) and not _glb_ready.has(prefetch_path) and not _glb_req.has(prefetch_path):
				_glb_req[prefetch_path] = true
				LoadGate.request(prefetch_path, "", false)
		if e[1].is_empty() and d < e[3]:
			_glb_scan_due = true  # in range, not in yet: look again next frame
			var path: String = e[4] if e.size() > 4 else ""
			if threaded and path != "" and not ResourceLoader.has_cached(path) and not _glb_ready.has(path):
				if not _glb_req.has(path):
					_glb_req[path] = true
					LoadGate.request(path, "", false)
				continue  # loading on a worker thread; instantiated on a later call
			if threaded and path != "" and not b32_off and e[2].get_method() == &"_lm_load" and not _pre_inst_ready(path):
				continue  # b32: a landmark's scene (and its LOD1) is instantiated on a worker; added to the tree on a later call
			if not sync:
				if inst_left <= 0:
					continue
				_glb_defer = 0
				inst_left -= 1
			_reloading = not e[0].has_meta("undressed")  # b36: a landmark deferred at boot was never dressed: not a reload
			e[0].remove_meta("undressed")
			if not PerfTelemetry.deckcpu_off and e[0].physics_interpolation_mode != Node.PHYSICS_INTERPOLATION_MODE_OFF:
				e[0].physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # b40 DECKCPU: a static glb (see _tile)
			var tg := Time.get_ticks_usec()
			e[1] = e[2].call()
			var inst_us := Time.get_ticks_usec() - tg
			PerfTelemetry.note_glb(e[0].name, path, inst_us)
			glb_activation_metrics.instantiations += 1
			glb_activation_metrics.max_per_call = maxi(glb_activation_metrics.max_per_call, GLB_PER_CALL - inst_left)
			glb_activation_metrics.max_inst_us = maxi(glb_activation_metrics.max_inst_us, inst_us)
			_slow("glb " + e[0].name, inst_us)
			if inst_us >= KEEP_WARM_MS * 1000.0 and _glb_warm.size() < KEEP_WARM_MAX and _keep_warm_ok():
				_glb_warm[e[0].get_instance_id()] = true
			_reloading = false
			_glb_ready.erase(path if e.size() > 4 else "")
			for k: Node in e[1]:
				_mob_node(k)  # apply_night (every frame) sets the new emissive materials' energy
		elif e[1].is_empty() and d > e[3] + hyst and e.size() > 4 and _pre_inst.has(e[4]):
			_pre_inst_drop(e[4])
		elif not e[1].is_empty() and d > e[3] + hyst and not _glb_warm.has(e[0].get_instance_id()) \
				and not (String(e[0].name) in KEEP_WARM_NAMES and _keep_warm_ok()):
			if e[2].get_method() == &"_site_meshes_load":
				for m: MeshInstance3D in e[1]: m.mesh = null
				e[1] = []
				dirty = true
				continue
			for k: Node in e[1]:
				for g: GeometryInstance3D in k.find_children("*", "GeometryInstance3D", true, false):
					_emissive.erase(g.material_override)
				k.visible=false
				k.process_mode=Node.PROCESS_MODE_DISABLED
				_zombies.append([k,k.get_children(),0])
			e[1] = []
			dirty = true
	if dirty:
		jets = jets.filter(func(j): return is_instance_valid(j))
		mists = mists.filter(func(j): return is_instance_valid(j))
		windsocks = windsocks.filter(func(j): return is_instance_valid(j))
	if PerfTelemetry.b39_off or dirty or loaded0 < 0 or glb_activation_metrics.instantiations != _glb_inst_seen:
		_glb_inst_seen = glb_activation_metrics.instantiations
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
const LM_FAR := 0.8   # b32: desktop / Deck Basic and Low (the far-field tiers): heroes to 1.2 km instead of 675 m (they popped in
                      # inside the view at 675 m; their LOD1 carries them, instantiated on a worker)
func _lm_low() -> float:
	return LM_FAR if far_radius() > 0.0 else LM_LOW
func _dress(id: String, xf: Transform3D, inst: Node3D, path: String, em := ""):
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		# hero landmarks: 1.5 km (675 m on Low; the title vista is ~0.1 km); props placed as nodes: 250 m (150 m on Low)
		m.visibility_range_end = (RANGE.props if path.contains("/props/") else RANGE.landmarks) * (_lm_low() if density < 1.0 else 1.0)
	_kit_paint(inst)
	_night_map(inst, em if em != "" else path.get_basename() + "_emissive.png")
	if id == "swamp_rabbit_cafe":
		preload("res://world/coffee_patio.gd").furnish(inst)
	if id in ["unity_park_playground", "unity_park_splash_pad"]:
		var equipment := inst.find_child(id, true, false) as MeshInstance3D
		if equipment:
			var play := ShaderMaterial.new()
			play.shader = preload("res://world/market/unity_play.gdshader")
			play.set_shader_parameter("splash",id == "unity_park_splash_pad")
			equipment.material_override = play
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
	if id == "hampton_station":
		_hampton_tower(inst, xf)  # b41 TRAIL3: the water tower on its real spot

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
# b41 TRAIL3: the real tower (OSM man_made=water_tower way 571308723, TM frame; its four feet on the SC RFA aerial agree to
# 0.6 m) stands beside the SRT spur east of the warehouse. The glb models it 120 m off (layout "water_tower"): the tower
# node and its four -colonly feet are moved there instead of being left out (_hampton_tower), feet on the lowest ground
# under them; left out only if a foot would come within HAMPTON_TOWER_CLEAR of a trail centre line.
const HAMPTON_TOWER_REAL := Vector2(-1257.6, -2280.6)
const HAMPTON_TOWER_CLEAR := 3.2
const HAMPTON_TOWER_FEET := ["tower_foot_1_1", "tower_foot_1_-1", "tower_foot_-1_1", "tower_foot_-1_-1"]
func _drop_nodes(id: String, xf: Transform3D) -> Array:
	if id != "hampton_station":
		return []
	if not _dropped.has(id):
		_dropped[id] = []
		var lp := "res://assets/v2/landmarks/%s_layout.json" % id
		var lay: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lp)) if FileAccess.file_exists(lp) else {}
		var wt: Dictionary = lay.get("water_tower", {})
		var a: Array = wt.get("anchor_godot_m", [])
		if a.size() < 3:
			return []
		# the four feet (glb: +-4 m round the anchor) at the real spot
		var clear := INF
		for f in [Vector2(4, 4), Vector2(4, -4), Vector2(-4, 4), Vector2(-4, -4)]:
			var w3: Vector3 = xf.basis * Vector3(f.x, 0, f.y)
			var q: Vector2 = HAMPTON_TOWER_REAL + Vector2(w3.x, w3.z)
			for dx in range(-2, 3):
				for dz in range(-2, 3):
					for sg in _sg(_cell(q) + Vector2i(dx, dz)):
						if sg[3]:
							clear = minf(clear, q.distance_to(Geometry2D.get_closest_point_to_segment(q, sg[0], sg[1])))
		if clear < HAMPTON_TOWER_CLEAR:
			_dropped[id] = [str(wt.get("node", "water_tower"))] + HAMPTON_TOWER_FEET
		stats.hampton_water_tower = "%s at the real spot (%.1f, %.1f), nearest foot %.1f m from a trail centre line" % [
			"removed" if not _dropped[id].is_empty() else "placed", HAMPTON_TOWER_REAL.x, HAMPTON_TOWER_REAL.y, clear]
	return _dropped[id]

# Moves the glb's tower (and any foot that is not under it) so its anchor stands on HAMPTON_TOWER_REAL, on the ground.
func _hampton_tower(inst: Node3D, xf: Transform3D) -> void:
	var tower: Node3D = inst.find_child("water_tower", true, false)
	if tower == null or tower.has_meta("moved"):
		return
	var a := Vector3(92.64, 0.0, 88.76)  # layout anchor_godot_m (tower_base)
	var base := tower.find_child("tower_base", true, false)
	if base is Node3D:
		a = (base as Node3D).position
	var lo := INF
	for f in [Vector2(4, 4), Vector2(4, -4), Vector2(-4, 4), Vector2(-4, -4), Vector2.ZERO]:
		var w3: Vector3 = xf.basis * Vector3(f.x, 0, f.y)
		lo = minf(lo, terrain.height(HAMPTON_TOWER_REAL.x + w3.x, HAMPTON_TOWER_REAL.y + w3.z))
	var to_local := xf.affine_inverse()
	var target: Vector3 = to_local * Vector3(HAMPTON_TOWER_REAL.x, lo - 0.05, HAMPTON_TOWER_REAL.y)
	var delta := target - a
	var nodes: Array = [tower]
	for n in HAMPTON_TOWER_FEET:
		var foot := inst.find_child(n, true, false)
		if foot is Node3D and not tower.is_ancestor_of(foot):
			nodes.append(foot)
	for n: Node3D in nodes:
		n.position += _hampton_delta(n, inst, delta)
		n.set_meta("moved", true)
	stats.hampton_water_tower_y = snappedf(lo, 0.01)

func _hampton_delta(n: Node3D, inst: Node3D, delta: Vector3) -> Vector3:  # delta (inst-local) in n's parent frame
	var b := Basis()
	var p := n.get_parent()
	while p != null and p != inst:
		if p is Node3D:
			b = (p as Node3D).basis * b
		p = p.get_parent()
	return b.inverse() * delta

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
			mat.emission_energy_multiplier = float(mat.get_meta("base_e", 2.0)) * _night_level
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
			var planted := Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.9, 1.05)), _at(p))
			# Landmark plantings obey the same meeting-space clearance as
			# the forest. One of Furman's four slots sits by the story door.
			if _in_pond(p) or _on_trail(p) or _story_clear(p): continue
			nature.get_or_add(id, []).append(planted)
			tree_spots.append(p)
			tree_species.append(id)
			var trunk := CylinderShape3D.new()
			trunk.radius = 0.3
			trunk.height = 4.0
			_collide(trunk, Transform3D(Basis(), _plant_at(p, 2.0)))
			layout_trees += 1
	stats.layout_trees = layout_trees

# The minigame follows these same nine visible sculptures in family order.
var mice:=[]  # [MeshInstance3D, Vector2]
func _mice():
	mice.clear()
	if not server: preload("res://world/main_mice.gd").install(self)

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

# KGMU hangars on the OSM aeroway footprints, terminal on Tower Drive,
# a windsock beside runway 01/19, edge lights every 60 m (white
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
		var ac := _centroid(aprons[0])
		# The southern apron is still the traffic base. The historic terminal
		# is at the west end of Tower Ramp, clear of the operating taxiway.
		kgmu_counts.terminal_footprint_m2 = 38 * 26
		parts.append(["terminal",TOWER.frame()])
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
		_glb_track(node, [inst] + _lm_lod1(node, inst, path), func():
			var i2: Node3D = load(path).instantiate()
			node.add_child(i2)
			_dress(node.name, node.transform, i2, path)
			if kind == "windsock":
				windsocks.append(i2)
			return [i2] + _lm_lod1(node, i2, path))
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
		# Auro's western pad reaches 7 mm above its last two planks.
		# Give the timber a wear layer without lifting the collision slab.
		m.position.y += DECK_WEAR
	for cs: CollisionShape3D in inst.find_children("*", "CollisionShape3D", true, false):
		if cs.shape is ConcavePolygonShape3D:
			var faces: PackedVector3Array = cs.shape.get_faces()
			for i in faces.size():
				faces[i].x *= sx
			var s2 := ConcavePolygonShape3D.new()
			s2.set_faces(faces)
			cs.shape = s2

# Falls Park: the model brings painted colours, three shaders add grain, the park's lawn and running water. Its stones, walls and
# paving have one simple collider of their own (`solids`); the ground's collider is the very mesh you see, so feet follow it.
func _falls_setup(inst: Node3D):
	var finish := {"falls_park_terrain": "ground", "granite_ledges": "rock", "falls_built": "built", "water": "water", "cascade_sheets": "water"}
	for part: String in finish:
		var m := inst.find_child(part, true, false) as MeshInstance3D
		if m == null: continue
		_emissive.erase(m.material_override)
		m.material_override = _falls_mat(finish[part])
		if finish[part] == "water": m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ground := inst.find_child("falls_park_terrain", true, false) as MeshInstance3D
	if ground:
		var body := StaticBody3D.new()
		body.name = "falls_park_ground"
		var cs := CollisionShape3D.new()
		cs.shape = ConcavePolygonShape3D.new()
		# get_faces caches a TriangleMesh and its BVH. Keep it off the live visual.
		cs.shape.set_faces(ground.mesh.duplicate().get_faces())
		cs.shape.backface_collision = true
		body.add_child(cs)
		ground.add_child(body)
	# The three coping stones over the old mill drain project 45 cm beyond
	# the wall. Match falls_2026.py built() and Laid.coping(), joints included.
	var solids := inst.find_child("solids", true, false) as StaticBody3D
	if solids and falls != null:
		var along := Vector3(-1.8, 0, 2.1).normalized()
		var across := along.cross(Vector3.UP)
		var centre := Vector3(35.7, 0.66, 52.1) + along * 0.05
		var spacing := 3.7 / 3.0
		var stone := BoxShape3D.new()
		stone.size = Vector3(spacing - 0.03, 0.26, 1.5)
		for i in range(-1, 2):
			var cap := CollisionShape3D.new()
			cap.shape = stone
			cap.transform = falls.affine_inverse() * Transform3D(Basis(across, Vector3.UP, -along), centre + across * spacing * i)
			solids.add_child(cap)
	stats.falls_water_found = inst.find_child("water", true, false) != null
	stats.falls_cascade_sheets = inst.find_child("cascade_sheets", true, false) != null
	var garden_path := "res://world/market/reedy_garden.res"  # low flowers along the shore, set on this very ground
	if ground and not server and ResourceLoader.exists(garden_path):
		var garden := MeshInstance3D.new()
		garden.name = "RiverGarden"
		garden.mesh = load(garden_path)
		foliage_mats[garden_path] = garden.mesh.surface_get_material(0)  # its flowers sleep in winter (_season_key)
		if season != "": _season_key(garden_path, season)
		garden.visibility_range_end = 154.0
		garden.visibility_range_end_margin = 13.0
		garden.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ground.add_child(garden)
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

var _falls_mats := {}
func _falls_mat(kind: String) -> ShaderMaterial:
	if _falls_mats.has(kind): return _falls_mats[kind]
	var m := ShaderMaterial.new()
	m.shader = load("res://world/reedy_%s.gdshader" % ("rock" if kind == "built" else kind))
	_falls_mats[kind] = m
	if kind == "built": m.set_shader_parameter("seams", 0.0)
	if kind == "water" and season != "": m.set_shader_parameter("river_deep", SEASON_WATER[season])
	if kind == "ground" and terrain and terrain.get("t3d") and FileAccess.file_exists("res://data/terrain_tex.bin"):
		var M: Array = terrain.get_script().MATS
		m.set_shader_parameter("lawn_tex", terrain._noise_tex(M[0][0], M[0][1], M[0][2], 0)[0])
		m.set_shader_parameter("lawn_tint", terrain.lawn_light(season if season != "" else "summer", maxf(_snow_last, 0.0)))
		m.set_shader_parameter("use_lawn", true)
		FIELD.paint(m)
	return m

# Splash pad: hide Codex's static `water_jets` fallback; one small GPUParticles3D fountain per jet_NN anchor.
# Keep the authored outlet markers for sound and photo targets. A single
# instanced mesh draws all 42 water columns and their crowns of droplets.
func _jets(inst: Node3D):
	var fallback: Node3D = inst.find_child("water_jets", true, false)
	if fallback: fallback.hide()
	jets.clear()
	for a in inst.find_children("jet_*", "Node3D", true, false):
		jets.append(a)
	if jets.is_empty() or server: return
	_jet_spray = MultiMeshInstance3D.new()
	_jet_spray.name = "ReedySpray"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = load("res://world/market/unity_spout.res")
	mm.instance_count = jets.size()
	for i in jets.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY,jets[i].position))
		mm.set_instance_custom_data(i,Color(fmod(i*.61803399,1.),0.,0.,1.))
	_jet_spray.multimesh = mm
	_jet_spray.material_override = mm.mesh.surface_get_material(0).duplicate()
	_jet_spray.visibility_range_end = 150.
	_jet_spray.extra_cull_margin = 2.
	_jet_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.add_child(_jet_spray)

func fountain_running() -> bool:
	return not jets.is_empty() and _jet_t < JET_ON

# b32 far field (world/far_field.gd): stand-ins for the tiles between the stream radius and far_radius(), so the stream
# edge shows no pop-in. On where that edge is well inside the haze: desktop / Deck Basic and Low (High streams 1.2 km).
var far_field: Node3D = null
# A / B switch for every b32 change (pop-in / Deck perf pass): `-- --b32-off` runs the world as it was before it.
static var b32_off: bool = "--b32-off" in OS.get_cmdline_user_args()
func far_radius() -> float:
	if b32_off or server or trees_legacy or OS.has_feature("mobile") or OS.has_feature("web") or "--no-far-field" in OS.get_cmdline_user_args():
		return 0.0
	var r := clampf(float(tier.terrain), 900.0, 1200.0)
	# High/Ultra also need stand-ins while nearby tiles are still building.
	return r

var _far_off := false
func _far_step(dt: float):
	if _far_off:
		return
	if far_field == null:
		var r := far_radius()
		if r <= 0.0:
			_far_off = true
			return
		far_field = load("res://world/far_field.gd").new(self, r)
		if not PerfTelemetry.deckcpu_off: far_field.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # b40 DECKCPU: static (see _tile)
		add_child(far_field)
	PerfTelemetry.span_begin(&"far_field")
	far_field.step(_focus(), dt)
	PerfTelemetry.span_end(&"far_field")

var _stream_lane := 0
var stream_frame_metrics := {"frames":0,"max_us":0,"overruns":0}
func _stream_frame_budget() -> float:
	var allowance := 3.0 if Engine.max_fps <= 60 else 2.0
	if _hurry_left > 0: allowance = maxf(allowance, HURRY_MS)
	if pump_budget_ms > STREAM_BUDGET_MS * 2.0: allowance = pump_budget_ms
	elif _tour_boost(): allowance = maxf(allowance, TOUR_BUDGET_MS)
	else: allowance *= QUIET.share()  # most of it in the pictures that carry no step of the world (world/quiet.gd)
	return allowance

func _tile_pump_allowance(remaining: float) -> float:
	# Urgent frames already reserve 4 ms for all streaming. Let tiles use the
	# remainder instead of capping them at 2 ms and leaving that allowance idle.
	var requested := maxf(pump_budget_ms, HURRY_MS) if _hurry_left > 0 else pump_budget_ms
	if _tour_boost(): requested = maxf(requested, TOUR_BUDGET_MS)
	elif pump_budget_ms <= STREAM_BUDGET_MS * 2.0: requested *= QUIET.share()
	return maxf(0.0, minf(requested, remaining))

func _process(dt):
	if not _boot_complete:
		return
	if Engine.is_editor_hint():
		return
	var stream_start:=Time.get_ticks_usec()
	var frame_budget := _stream_frame_budget()
	_stream_t -= dt
	if QUIET.due(_stream_t) or (not stream_extra.is_empty() and _stream_t <= 0.0):
		_stream_t = 0.25
		PerfTelemetry.span_begin(&"stream_plan")
		stream(_focus())
		PerfTelemetry.span_end(&"stream_plan")
	# One frame allowance shared by streaming producers. Previously tile pumping,
	# walk BVHs, GLBs, far meshes and downtown each spent their own 2-8 ms in
	# the same frame. A fast rider kept the urgent 8 ms mode permanently active.
	PerfTelemetry.span_begin(&"pump")
	# Rotate maintenance first so a continuously busy tile queue cannot starve
	# collision completion, disposal or downtown replacements.
	if pump_budget_ms > STREAM_BUDGET_MS * 2.0:
		# The loading still covers larger batches. Populate scenery before handing
		# control back instead of carrying play-time pacing into loading screens.
		_walk_step(3.0)
		_free_step(1.5)
		_dt_fill(2.0)
		if not _bc_late.is_empty(): _bc_late_step(2.0)
		_stream_glbs(_focus(), -1, -1.0, false)
		_far_step(dt)
	elif float(Time.get_ticks_usec()-stream_start)/1000.0 < frame_budget-.15:
		# A downtown building must not wait six frames for each fill step.
		if not _dt_fill_q.is_empty(): _dt_fill(.5)
		var maintenance_budget := frame_budget
		_stream_lane=(_stream_lane+1)%6
		if _tour_boost() and _stream_lane % 2 == 0 and _stream_lane != 4 and maintenance_budget > .15:
			PerfTelemetry.span_begin(&"stream_glbs")
			_stream_glbs(_focus(), -1, -1.0, false)
			PerfTelemetry.span_end(&"stream_glbs")
		match _stream_lane:
			0: if maintenance_budget > .15: _walk_step(minf(1.0,maintenance_budget))
			1: if maintenance_budget > .15: _free_step(minf(.5,maintenance_budget))
			2: if maintenance_budget > .15: _dt_fill(minf(1.0,maintenance_budget))
			3:
				if maintenance_budget > .15 and not _bc_late.is_empty(): _bc_late_step(minf(.5,maintenance_budget))
			4:
				if maintenance_budget > .15:
					PerfTelemetry.span_begin(&"stream_glbs")
					_stream_glbs(_focus(), -1, -1.0, false)
					PerfTelemetry.span_end(&"stream_glbs")
			5: if maintenance_budget > .15: _far_step(dt*6.0)
	var remaining:=frame_budget-float(Time.get_ticks_usec()-stream_start)/1000.0
	if remaining>.15: _pump(_tile_pump_allowance(remaining))
	PerfTelemetry.span_end(&"pump")
	if float(Time.get_ticks_usec()-stream_start)/1000.0 < frame_budget-.15: _cache_step()
	stream_frame_metrics.frames+=1
	var spent:=Time.get_ticks_usec()-stream_start
	stream_frame_metrics.max_us=maxi(stream_frame_metrics.max_us,spent)
	if spent>int(frame_budget*1000): stream_frame_metrics.overruns+=1
	_lobby_t -= dt
	if QUIET.due(_lobby_t):
		_lobby_t = 0.3
		var cam := get_viewport().get_camera_3d()
		if cam:
			PerfTelemetry.span_begin(&"lobbies")
			_lobbies_tick(cam.global_position)
			PerfTelemetry.span_end(&"lobbies")
	# windsock (Codex re-export): the sock hangs under `wind_axis`, which swivels on its local Y toward a wind
	# direction that wanders ~0.1 rad/s; the pole stays put. Older exports without children: the whole model.
	wind_dir += sin(Time.get_ticks_msec() * 0.00007) * 0.1 * dt
	for ws in windsocks:
		if Vector2(ws.global_position.x, ws.global_position.z).distance_squared_to(stream_focus) > 640000.0: continue  # nobody sees it turn from 800 m
		if not ws.has_meta(&"axis"): ws.set_meta(&"axis", ws.find_child("wind_axis", true, false))
		var ax: Node3D = ws.get_meta(&"axis")
		var target: Node3D = ax if ax and ax.get_child_count() > 0 else ws
		var local := wind_dir - ws.global_rotation.y if target == ax else wind_dir
		target.rotation.y = lerp_angle(target.rotation.y, local, clampf(dt * 0.5, 0.0, 1.0))
	_wet(dt)
	if jets.is_empty():
		return
	_jet_t = fmod(_jet_t + dt, JET_ON + JET_OFF)
	if is_instance_valid(_jet_spray):
		_jet_spray.visible = fountain_running()
		if _jet_spray.visible:
			_jet_spray.material_override.set_shader_parameter("cycle", _jet_t)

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
	var key := Vector3(w, ex, zf)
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
		if _poly_at(q).is_empty() and not _in_falls(q) and not _wet_at(q):
			return q
	if _wet_at(p):  # water (falls pool / cascade, Reedy, lake): the nearest dry, building-free ground, trail and sidewalk first
		return _dry_near(p)
	return p

# Water a spawn must not land in at xz (interact/swim.gd is the authority: falls pool, Reedy, lakes; the swim enter test
# is depth > 1.2 m with the rider below the surface + 0.4 m). b39 fixup: also the cascade and the Reedy's reach above
# the falls (swim.still_water_at): not swimmable, but standing in them is still standing in the river. Banks, ledges
# and decks there stay dry (shallow, or the ground well above the surface).
func _wet_at(xz: Vector2) -> bool:
	if not (Engine.get_main_loop() is SceneTree):
		return false
	var ix = Engine.get_main_loop().root.get_node_or_null("Interact")
	if ix == null or ix.swim == null:
		return false
	var q: Dictionary = ix.swim.still_water_at(xz) if ix.swim.has_method("still_water_at") else ix.swim.water_at(xz)
	return q.kind != "none" and q.kind != "drop" and q.depth > 0.25 and ground_y(xz) < q.surface + 0.4  # shallows too: nobody wants to arrive with wet feet

# Nearest dry point to p (rings out to 150 m, 24 directions, 1.5 m steps): free of footprints and water, its ground
# finite and level enough to stand on; a trail point within +8 m of the nearest beats a plain lawn. Falls back to p.
func _dry_near(p: Vector2) -> Vector2:
	var best := p
	var best_score := INF
	for r in range(2, 151, 2):
		if best_score < r:
			break   # nothing further out can beat the best found
		for d in 24:
			var q := p + Vector2.from_angle(d * TAU / 24.0) * r
			if _wet_at(q) or not _poly_at(q).is_empty():
				continue
			if _wet_at(q + (q - p).normalized() * 1.5):   # keep a stride off the water's edge
				continue
			var y := ground_y(q)
			if not is_finite(y) or terrain.normal(q.x, q.y).y < 0.75:
				continue
			var score := float(r) - (8.0 if _on_trail(q) else 0.0)
			if score < best_score:
				best_score = score
				best = q
	return best

func _poly_at(p: Vector2) -> PackedVector2Array:  # a building footprint at p (not a park-sized landmark area or a statue keep-out)
	if _in_falls(p): return PackedVector2Array()  # the Liberty Bridge's frame spans the lawns and the pool: nothing is built there
	for poly in bld_grid.get(_gcell(p), []):
		if not Geometry2D.is_point_in_polygon(p, poly): continue
		if _mill_solids.has(poly) or ((_area(poly) < 6000.0 or corridor_large.has(poly)) and not lm_keep.has(poly)):
			return poly
	return PackedVector2Array()

# Weather wetness (weather/): roads, runway, sidewalks, trail and shoulders darken to 65% and turn glossy.
# Snow: the terrain's grass / forest floor / dirt tints go toward a light dusting (foliage shaders read
# the weather_snow global themselves).
var _wet_t := 0.0
var _wet_last := -1.0
var _snow_last := -1.0
var _season_grass := Color("#6E8A3A")
# Drape both edges with the same vegetation color as the surrounding land.
func _edge_lawn(m: ShaderMaterial):
	if not terrain or not terrain.get("t3d") or not terrain.t3d.assets: return
	var turf: Terrain3DTextureAsset = terrain.t3d.assets.get_texture(0)
	if turf and turf.albedo_texture:
		m.set_shader_parameter("lawn_tex", turf.albedo_texture)
		m.set_shader_parameter("lawn_uv", turf.uv_scale * 0.5)  # Terrain3D's control map halves it
		m.set_shader_parameter("use_lawn", true)
		var color: Color = terrain.tint(0, season if season != "" else "summer")
		m.set_shader_parameter("lawn_tint", Vector3(color.r, color.g, color.b))

func _terrain_snow(snow: float):
	for key in ["riverbank", "shoulder"]:
		if _surfs.get(key) is ShaderMaterial and terrain:
			var color: Color = terrain.tint(0, season if season != "" else "summer")
			_surfs[key].set_shader_parameter("lawn_tint", Vector3(color.r, color.g, color.b))
	if terrain and ((terrain.t3d and terrain.t3d.assets) or terrain._web):
		terrain.apply_season(season if season != "" else "fall", snow)
	if _berm_mat:  # the embankment's grass follows the terrain's lawn
		_berm_mat.albedo_color = terrain.tint(0, season if season != "" else "fall", snow)
	if _falls_mats.has("ground"):  # Falls Park's lawn: the same tint
		_falls_mats.ground.set_shader_parameter("lawn_tint", terrain.lawn_light(season if season != "" else "fall", snow))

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
const TUNNEL_FLOOR_TOP := 0.16  # springer_street_tunnel.glb floor slab top (entrance nodes at y 0.16)
const BERM = {"zt": 16.6, "roof": 3.76, "cover": 0.45, "xf": 12.0, "grade": 0.06, "k": 1.0, "band": 6.45, "wing": 9.0, "portal": 20.2, "zmax": 30.0, "xmax": 90.0}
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
	var over := ax - float(BERM.xf)  # the crest bends down over 8 m: at a sharp crease its grass came through the street
	var fall := maxf(0.0, over) if absf(over) >= 4.0 else (over + 4.0) * (over + 4.0) / 16.0
	var side: float = berm.top - BERM.grade * fall - BERM.k * maxf(0.0, az - BERM.zt)
	if az > BERM.portal:
		return side
	return maxf(side, berm.xf.origin.y + berm.slope * z + BERM.roof + 0.04 - BERM.k * maxf(0.0, ax - BERM.band))

# The ground the embankment covers (world outline, a little wider than its foot): parking lots end there.
func _berm_foot() -> PackedVector2Array:
	var out := PackedVector2Array()
	if berm.is_empty(): return out
	var sides := [PackedVector2Array(), PackedVector2Array()]
	for i in range(-30, 31):
		var x := i * 2.0
		for s in 2:
			var z := 0.0
			var way := 1.0 if s == 0 else -1.0
			while z < BERM.zmax:
				var w3: Vector3 = berm.xf * Vector3(x, 0, way * z)
				if _berm_s(x, way * z) < terrain.height(w3.x, w3.z) + .05: break
				z += .5
			if absf(x) <= BERM.wing + 2.0: z = maxf(z, BERM.portal + 1.0)
			if z <= 0.0: continue
			var foot: Vector3 = berm.xf * Vector3(x, 0, way * (z + .6))
			sides[s].append(Vector2(foot.x, foot.z))
	var back: PackedVector2Array = sides[1]
	back.reverse()
	out.append_array(sides[0])
	out.append_array(back)
	return out if out.size() > 3 else PackedVector2Array()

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
					var blades:=Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*rng.randf_range(.8,1.2))
					if absf(cx)<BERM.wing+1. and absf(cz)>BERM.portal-2.3: continue
					_berm_grass.append([gid, Transform3D(blades,
						Vector3(gw.x, _berm_s(cx, cz) - 0.05, gw.z))])
					stats.berm_grass = stats.get("berm_grass", 0) + 1
	# retaining walls: the berm's edge at each portal headwall (|x| < WING) and the wing walls along the approach cut
	var wall := SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var walls := 0
	var quad := func(a: Vector3, b: Vector3, ya0: float, ya1: float, yb0: float, yb1: float, n: Vector3):
		var u := a.distance_to(b)
		var tri: Array = [[a, ya0, 0.0, 0.0], [b, yb0, u, 0.0], [b, yb1, u, yb1 - yb0], [a, ya0, 0.0, 0.0], [b, yb1, u, yb1 - yb0], [a, ya1, 0.0, ya1 - ya0]]
		var g0 := Vector3(a.x, ya0, a.z)
		var g1 := Vector3(b.x, yb0, b.z)
		var g2 := Vector3(b.x, yb1, b.z)
		if (g1 - g0).cross(g2 - g0).dot(n) < 0.0:  # b36 wrap: wind the wall so its front face is the side n points to (the south mouth's wing walls rendered near-black)
			tri.reverse()
		for e in tri:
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

# The embankment's grass: the terrain's lawn look, world triplanar at the terrain's 4 m a tile (made on first use: a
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
		grass.uv1_scale = Vector3.ONE * 0.25
		grass.roughness = 0.95
		grass.cull_mode = BaseMaterial3D.CULL_DISABLED
		grass.albedo_color = terrain.tint(0, season if season != "" else "fall")
		_berm_mat = grass
	return _berm_mat

func _berm_emit(nm: String, arrays: Array, grassy: bool, o: Vector3):
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var wm: Material = _berm_grass_mat() if grassy else null
	if wm == null:  # the walls: plain concrete, both faces. b37: they used the street shader, which reads its look (mode) from the
		# vertex colour: these quads have none (white = mode 255), so the wing walls rendered flat navy
		var cm := StandardMaterial3D.new()
		cm.albedo_color = Color(0.70, 0.69, 0.65)
		cm.roughness = 0.92
		cm.cull_mode = BaseMaterial3D.CULL_DISABLED
		wm = cm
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
	# The shell streams. The lights, pickup and thresholds stay on the
	# landmark, including when the player first approaches from town.
	if _reloading: return
	preload("res://world/trail_landings.gd").thresholds(node, TUNNEL_FLOOR_TOP)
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
# --- Unity Park's own bridges (landmark glbs with span_m: Auro and Spinks) --------------------------------------------------
# The glb deck is a 4 m slab, crown at the landmark's origin and its ends 0.35 m lower (world_builder._lm_xf puts the
# origin 0.35 m over the higher bank). Terrain, trail ribbon and player visual meet it flush: path_grade.py fills the lower
# end's terrain up to the deck end's height (a cone at <= 5 %), the trail ribbon (and lift_at, the rider's visual) ease
# from the timber wear layer to the usual Y.trail over DECK_BLEND m, the ribbon under the deck is left
# out, and the trail's vertices near the deck are moved onto its axis so the ribbon and the deck edges line up.
const DECK_BLEND := 10.0
const DECK_WEAR := .046
var _span_geo := []  # [centre xz, axis xz (unit, along the span), half span, -X end top y, +X end top y] per landmark deck
# b40 BRIDGES: trail segments that pass UNDER a landmark deck (the SRT under the Auro): [a, b, deck index]. The deck does not
# carry them: their ribbon is drawn, their vertices stay put, and ground_y keeps their walkers / riders on the trail.
var _span_under := []
const SPAN_ALONG := 0.5  # |segment dir . deck axis| at least this: a path along the deck (it carries it); less: across / under

# b40 BRIDGES: the Auro now stands clear over the SRT (span_levels), so its four pylon legs (glb: x +-16, z +-2.15..3.05,
# feet at Y -2.25) would hang over the banks. A concrete footing under each, from the foot down into the lowest ground
# under it; each is solid (BoxShape3D the same size as the drawn box).
const AURO_LEGS := [Vector2(-16.0, -2.6), Vector2(-16.0, 2.6), Vector2(16.0, -2.6), Vector2(16.0, 2.6)]
func _span_footings(node: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.6, 0.56)
	mat.roughness = 0.92
	var body := StaticBody3D.new()
	body.name = "auro_footings"
	node.add_child(body)
	for leg: Vector2 in AURO_LEGS:
		var lo := INF
		for c in [Vector2(-0.6, -0.6), Vector2(0.6, -0.6), Vector2(-0.6, 0.6), Vector2(0.6, 0.6), Vector2.ZERO]:
			var w3: Vector3 = node.transform * Vector3(leg.x + c.x, -2.25, leg.y + c.y)
			lo = minf(lo, terrain.height(w3.x, w3.z) - node.transform.origin.y)  # (local Y, the deck's tilt is ~2 deg)
		var top := -2.2
		var bottom := lo - 0.5
		if top - bottom < 0.1:
			continue
		var size := Vector3(1.2, top - bottom, 1.3)
		var at := Vector3(leg.x, (top + bottom) * 0.5, leg.y)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		mi.position = at
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.position = at
		body.add_child(cs)

func _span_decks_prepare(w: Dictionary):
	_span_geo = []
	var lms = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json"))
	if not lms is Array:
		return
	for lm in lms:
		if not lm.has("span_m") or not FOCUS.contains(Vector2(lm.x, lm.z)):
			continue
		var xf := _lm_xf(lm)
		var c := Vector2(xf.origin.x, xf.origin.z)
		var ax := Vector2(xf.basis.x.x, xf.basis.x.z).normalized()
		var hs: float = float(lm.span_m) * 0.5
		var lv := span_levels(lm, xf)
		_span_geo.append([c, ax, hs, lv.x, lv.y])
	_span_under = []
	for gi in _span_geo.size():  # (before the along-the-deck vertices below are moved onto its axis)
		var g: Array = _span_geo[gi]
		for line: Array in w.trail:
			for i in line.size() - 1:
				var a := _v2(line[i])
				var b := _v2(line[i + 1])
				if a.distance_squared_to(b) < 0.0001 or absf((b - a).normalized().dot(g[1])) >= SPAN_ALONG:
					continue
				var hit = Geometry2D.segment_intersects_segment(a, b, g[0] - g[1] * g[2], g[0] + g[1] * g[2])
				if hit != null and absf((hit - g[0]).dot(g[1])) < g[2] - 1.0:
					_span_under.append([a, b, gi])
	for g: Array in _span_geo:
		var c: Vector2 = g[0]
		var ax: Vector2 = g[1]
		var hs: float = g[2]
		var az := Vector2(-ax.y, ax.x)
		for li in w.trail.size():
			var line: Array = w.trail[li]
			var moved := []
			var any := false
			for qi in line.size():
				var p := _v2(line[qi])
				var d := p - c
				var lx := d.dot(ax)
				var lz := d.dot(az)
				# (b40 BRIDGES: only a vertex of a path running along the deck; the SRT crossing under the Auro was pulled onto it)
				var along := false
				for qj in [qi - 1, qi + 1]:
					if qj >= 0 and qj < line.size() and p.distance_squared_to(_v2(line[qj])) > 0.0001:
						along = along or absf((_v2(line[qj]) - p).normalized().dot(ax)) >= SPAN_ALONG
				if along and absf(lx) < hs + 16.0 and absf(lz) < 3.5 and absf(lz) > 0.001:
					p -= az * (lz * (1.0 - smoothstep(hs + 2.0, hs + 16.0, absf(lx))))
					any = true
				moved.append(p)
			if not any:
				continue
			var out := []  # + the axis point one metre beyond each deck end where a segment runs the whole deck
			for i in moved.size():
				out.append([moved[i].x, moved[i].y])
				if i + 1 < moved.size():
					var a: Vector2 = moved[i]
					var b: Vector2 = moved[i + 1]
					if absf((a - c).dot(az)) < 3.5 and absf((b - c).dot(az)) < 3.5 and a.distance_squared_to(b) > 0.0001 and absf((b - a).normalized().dot(ax)) >= SPAN_ALONG:
						var xa := (a - c).dot(ax)
						var xb := (b - c).dot(ax)
						var ins := []
						for edge: float in [-(hs + 1.0), hs + 1.0]:
							if (xa < edge and xb > edge) or (xa > edge and xb < edge):
								var q2 := c + ax * edge
								if q2.distance_to(a) > 0.5 and q2.distance_to(b) > 0.5:
									ins.append(q2)
						ins.sort_custom(func(u: Vector2, v: Vector2): return a.distance_squared_to(u) < a.distance_squared_to(v))
						for q2: Vector2 in ins:
							out.append([q2.x, q2.y])
			w.trail[li] = out

func _deck_end_lift(q: Vector2) -> float:  # -1 off the approaches; else the trail's height over the terrain there
	var site := _overpass_at(q)
	if not site.is_empty(): return OVERPASSES.end_lift(site, q, Y.trail)
	if _verdae_overpass:
		var vl := VERDAE.end_lift(q, Y.trail)
		if vl >= 0.0: return vl
	if CLEVELAND_CROSSINGS.PARK.has_point(q) and not _cleveland_crossings.is_empty():
		var lift := CLEVELAND_CROSSINGS.end_lift(q)
		if lift >= 0.: return lift
	for g: Array in _span_geo:
		var c: Vector2 = g[0]
		var hs: float = g[2]
		var d := q - c
		if d.length_squared() > (hs + DECK_BLEND + 4.0) * (hs + DECK_BLEND + 4.0):
			continue
		var ax: Vector2 = g[1]
		var over := absf(d.dot(ax)) - hs
		var lat := absf(d.dot(Vector2(-ax.y, ax.x)))
		if over >= -4.6 and over < DECK_BLEND and lat < 5.0:
			# (over < 0: the abutment plateau under the deck end); across, the full 3.2 m (the ribbon's 2 m, its shoulders and the
			# junction patches' corners), then back to the usual lift by 5 m
			var w := 1.0 - smoothstep(3.2, 5.0, lat)
			return maxf(DECK_WEAR, lerpf(Y.trail, Y.trail * smoothstep(0.0, 1.0, maxf(over, 0.0) / DECK_BLEND), w))
	return -1.0

# The landmark deck's top under xz (its ends at their own tops, the crown 0.35 m over their line), NAN off the slab.
func _span_deck_top(xz: Vector2, lateral := -1.0) -> float:
	for g: Array in _span_geo:
		var c: Vector2 = g[0]
		var hs: float = g[2]
		var d := xz - c
		if d.length_squared() > (hs + 3.0) * (hs + 3.0):
			continue
		var ax: Vector2 = g[1]
		var lx := d.dot(ax)
		if absf(lx) <= hs and absf(d.dot(Vector2(-ax.y, ax.x))) < (lateral if lateral > 0.0 else (3.0 if hs > 20.0 else 2.1)):
			return lerpf(g[3], g[4], (lx + hs) / (2.0 * hs)) + 0.35 * (1.0 - pow(lx / hs, 2.0))
	return NAN

# b40 BRIDGES: is xz on a trail that passes UNDER a landmark deck (rather than on the deck)? near_y (the caller's own
# height, when it has one) decides by which surface is nearer; without it, trail walkers (under) within 2.5 m of a
# crossing's centreline (1.5 m) are below (a deck walker crossing right over it
# dips for those 3 m; callers with a height pass near_y). Nothing here pulls anyone up onto a deck
# that passes overhead.
func span_below(xz: Vector2, under := false, near_y := NAN, top := NAN) -> bool:
	if _span_under.is_empty():
		return false
	if is_nan(top):
		top = _span_deck_top(xz)
		if is_nan(top):
			return false
	if is_finite(near_y):
		var low := surface_y(xz, true) + lift_at(xz)
		return absf(near_y - low) < absf(near_y - top)
	if not under:
		return false
	for e: Array in _span_under:
		if xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, e[0], e[1])) < 1.5:
			return true
	return false

func _on_span(p: Vector2, lateral := 3.5, dir := Vector2.ZERO) -> bool:  # on a landmark deck (the trail ribbon is left out there)
	for g: Array in _span_geo:
		var c: Vector2 = g[0]
		var hs: float = g[2]
		var d := p - c
		if d.length_squared() > (hs + 4.0) * (hs + 4.0):
			continue
		var ax: Vector2 = g[1]
		if dir != Vector2.ZERO and absf(dir.normalized().dot(ax)) < SPAN_ALONG:
			continue  # b40 BRIDGES: a trail crossing under the deck (dir: its direction) keeps its ribbon
		if absf(d.dot(ax)) < hs and absf(d.dot(Vector2(-ax.y, ax.x))) < lateral:
			return true
	return false

func _span_near(a: Vector2, b: Vector2) -> bool:  # does segment a-b pass within a deck's approach zone?
	for g: Array in _span_geo:
		var c: Vector2 = g[0]
		var r: float = g[2] + DECK_BLEND + 6.0
		if c.distance_squared_to(Geometry2D.get_closest_point_to_segment(c, a, b)) < r * r:
			return true
	return false

func _trail_span(a: Vector2, b: Vector2, y0: float, y1: float, mid: Vector2, direction: Vector2, span: float, extra := false):
	var ax := Vector3(b.x - a.x, y1 - y0, b.y - a.y).normalized()
	var az := ax.cross(Vector3.UP).normalized()
	var ay := az.cross(ax)
	var origin := Vector3(mid.x, (y0 + y1) * .5, mid.y) - ay * .2
	trail_bridges.append([Transform3D(Basis(ax, ay, az), origin), span, y0, y1, mid, direction])
	# Keep trees and lamps clear of the broad junctions on either
	# side of the short Cleveland Park companion spans.
	var side := direction.orthogonal() * (4.2 if extra else 2.4)
	if extra:
		a -= direction * 3.
		b += direction * 3.
	_index_poly(PackedVector2Array([a - side, b - side, b + side, a + side]))

func _add_overpass(site: Dictionary):
	trail_bridges.append(OVERPASSES.record(site))
	var edge: Vector2 = site.axis.orthogonal() * 2.4
	var ab := OVERPASSES.ends(site)
	_index_poly(PackedVector2Array([ab[0] - edge, ab[1] - edge, ab[1] + edge, ab[0] + edge]))

func _find_bridges(w: Dictionary):
	_laurens_overpass = false
	_haywood_overpass = false
	_woodruff_overpass = false
	_verdae_overpass = false
	_verdae_bridge = -1
	_laurel_ext_bridge = -1
	_unity_trail_bridges.clear()
	_cleveland_crossings.clear()
	_span_decks_prepare(w)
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
						if hit == null or _in_falls(hit) or _on_span(hit, 5.0) or trail_bridges.any(func(e): return e[4].distance_to(hit) < 40.0) \
								or BRIDGE_SKIP.any(func(id): return landmarks_xz.get(id, Vector2.INF).distance_to(hit) < 90.0):
							continue
						var t := (b - a).normalized()
						var sn := absf(t.cross((rs[1] - rs[0]).normalized()))
						var span := 30.0 if 20.0 / maxf(sn, 0.2) <= 28.0 else 60.0
						if SURVIVORS.crossing(hit): span=42.0
						var e0: Vector2 = hit - t * span / 2
						var e1: Vector2 = hit + t * span / 2
						var unity_spec: Array=UNITY_TRAIL_BRIDGES.specification(hit)
						var record := {}
						if not unity_spec.is_empty():
							record = UNITY_TRAIL_BRIDGES.recipe(unity_spec,w.trail,terrain)
							_unity_trail_bridges.append(record)
						elif CLEVELAND_CROSSINGS.is_reedy_west(hit) and _cleveland_crossings.is_empty():
							_cleveland_crossings.append_array(CLEVELAND_CROSSINGS.recipes(terrain, w.trail))
							record = _cleveland_crossings[0]
						if not record.is_empty():
							e0 = record.a
							e1 = record.b
							hit = (e0 + e1) * .5
							t = e0.direction_to(e1)
							span = e0.distance_to(e1)
						var y0: float = record.ya if not record.is_empty() else terrain.height(e0.x,e0.y) + Y.trail
						var y1: float = record.yb if not record.is_empty() else terrain.height(e1.x,e1.y) + Y.trail
						_trail_span(e0,e1,y0,y1,hit,t,span)
	# Append after the river crossings to keep existing landmark IDs stable.
	if not _legacy_spur(w).is_empty():
		var t := LAUREL_A.direction_to(LAUREL_B)
		var ax := Vector3(t.x, 0., t.y)
		var top := LAUREL_BED + float(Y.trail)
		var xf := Transform3D(Basis(ax, Vector3.UP, ax.cross(Vector3.UP)), Vector3(LAUREL_CENTER.x, top - .2, LAUREL_CENTER.y))
		trail_bridges.append([xf, 30., top, top, LAUREL_CENTER, t])
		var side := t.orthogonal() * 2.4
		_index_poly(PackedVector2Array([LAUREL_A - side, LAUREL_B - side, LAUREL_B + side, LAUREL_A + side]))
	# Append Cleveland Park companion crossings (East Reedy twin + Richland Creek) after existing indices.
	for ci in range(1, _cleveland_crossings.size()):
		var rec: Dictionary = _cleveland_crossings[ci]
		var a: Vector2 = rec.a
		var b: Vector2 = rec.b
		_trail_span(a, b, rec.ya, rec.yb, (a + b) * .5, a.direction_to(b), a.distance_to(b), true)
	# Keep the existing river bridge IDs stable, including the Legacy spur.
	for idx in w.get("srt", []):
		var line := _clean(w.trail[idx])
		if OVERPASSES.surveyed(line): _laurens_overpass = true
		if OVERPASSES.haywood_line(line): _haywood_overpass = true
		if WOODRUFF.surveyed(line): _woodruff_overpass = true
		if VERDAE.surveyed(line): _verdae_overpass = true
	if _laurens_overpass: _add_overpass(OVERPASSES.LAURENS)
	if _haywood_overpass: _add_overpass(OVERPASSES.HAYWOOD)
	if _woodruff_overpass:
		trail_bridges.append(OVERPASSES.record(WOODRUFF.SITE))
		_index_poly(WOODRUFF.footprint())
	if _verdae_overpass:
		_verdae_bridge = trail_bridges.size()
		trail_bridges.append(VERDAE.verdae_record())
		_laurel_ext_bridge = trail_bridges.size()
		trail_bridges.append(VERDAE.laurel_record())
		for ring: PackedVector2Array in VERDAE.footprints():
			_index_poly(ring)
	stats.trail_bridges = trail_bridges.map(func(e): return "%dm@(%d,%d)" % [e[1], e[4].x, e[4].y])

func _authored_eugenia(bridge: Array) -> bool:
	# Keep stable bridge indices for saved landmarks; suppress both the generic
	# truss and its height override where FallsDistrict owns the crossing.
	return Rect2(Vector2(-225,-275),Vector2(255,325)).has_point(bridge[4])

func _on_bridge(p: Vector2, lateral := 3.5) -> int:  # index into trail_bridges, -1 if p is not on one
	if _verdae_bridge >= 0 and VERDAE.on_verdae(p, lateral):
		return _verdae_bridge
	if _laurel_ext_bridge >= 0 and VERDAE.on_laurel(p, lateral):
		return _laurel_ext_bridge
	for i in trail_bridges.size():
		if i == _verdae_bridge or i == _laurel_ext_bridge: continue
		var b: Array = trail_bridges[i]
		if _authored_eugenia(b): continue
		var d: Vector2 = p - b[4]
		if absf(d.dot(b[5])) < b[1] / 2 and absf(d.dot(b[5].orthogonal())) < lateral:
			return i
	return -1

# Ground-equivalent height of an SRT truss deck (a Unity Park bridge deck, the Springer St embankment) under xz (deck surface - Y.trail, like the draped trail), else -INF.
# main.ground() takes the higher of this and the terrain, so NPCs and teleports cross on the deck.
func deck_y(xz: Vector2, under := false, near_y := NAN) -> float:
	var i := _on_bridge(xz, 2.1)
	if i < 0:
		if _berm_rect.has_point(xz):  # the Springer St embankment (under: a trail walker in the tunnel below it)
			return berm_y(xz, under)
		if not _span_geo.is_empty():  # Unity Park bridges: 4 m deck (Codex deck-col), tilted between its end tops (b40)
			var st := _span_deck_top(xz, 1.9)
			if not is_nan(st) and not span_below(xz, under, near_y, st):
				return st - Y.trail
		return -INF
	if i == _verdae_bridge: return VERDAE.verdae_top(xz) - Y.trail
	if i == _laurel_ext_bridge: return VERDAE.laurel_top(xz) - Y.trail
	var b: Array = trail_bridges[i]
	var site := _overpass_at(xz)
	if not site.is_empty() and b[4] == site.center: return OVERPASSES.top(site, xz) - Y.trail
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
		if th[0]=="swamp_rabbit_cafe":
			kiosks.append([VILLAGE.kiosk(),VILLAGE.world(VILLAGE.POST),th[1]])
			continue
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
		var garden: bool = th[0] == "park:Linky Stone Park"
		if garden:
			# The automatic point blocks the arbor entrance. Use the gap
			# between timber rails below the Academy Street bridge. The
			# carriageway check includes the street overhead.
			k = Vector2(-246.72, -397.575)
			side = Vector2(.52, -.854)
		elif in_carriageway(k,1.13):
			# Never use a fallback point in the road. Scan the two
			# verges outward from the entrance, facing back to the trail.
			for j in 40:
				var offset := dir*float(j/4)*1.71*(1. if j%2 else -1.)
				var normal := side if j%4<2 else -side
				var site := at+offset+normal*4.51
				if not in_carriageway(site,1.13) and not _on_trail(site) and _free_spot(site,false):
					k = site
					side = normal
					break
			if in_carriageway(k,1.13): continue
		var xf := _facing_xf(k, -side)
		if garden: xf.origin.y = terrain.height(k.x, k.y)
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
	WELBORN.build(self,server)
	trail_index(w)
	var rails:=_authored_detail("bank_rails",func():
		_srt_bank_rails(w)
		return {"count":stats.get("srt_bank_rails",0)})
	stats.srt_bank_rails=rails.state.get("count",0)
	for i in trail_bridges.size():
		var b: Array = trail_bridges[i]
		if _authored_eugenia(b): continue
		var id := "srt_bridge_%d" % i  # "bridge" in the id: Audio's under-deck reverb
		if i == _verdae_bridge:
			var vbridge: Node3D = VERDAE.build_verdae(id, terrain)
			add_child(vbridge)
			landmarks[id] = vbridge
			continue
		if i == _laurel_ext_bridge:
			var lbridge: Node3D = VERDAE.build_laurel_creek(id, terrain, _water_mat())
			add_child(lbridge)
			landmarks[id] = lbridge
			continue
		var site := _overpass_at(b[4])
		if not site.is_empty() and b[4] == site.center:
			var overpass: Node3D = WOODRUFF.build(b, id, terrain) if site == WOODRUFF.SITE else OVERPASSES.build(site, b, id, terrain)
			add_child(overpass)
			landmarks[id] = overpass
			continue
		if SURVIVORS.crossing(b[4]):
			var park_bridge:=SURVIVORS.bridge(b,id)
			add_child(park_bridge)
			landmarks[id]=park_bridge
			continue
		var record := {}
		var builder = UNITY_TRAIL_BRIDGES
		for candidate: Dictionary in _unity_trail_bridges:
			if ((candidate.a + candidate.b) * .5).distance_to(b[4]) < .1:
				record = candidate
				break
		if record.is_empty():
			builder = CLEVELAND_CROSSINGS
			for candidate: Dictionary in _cleveland_crossings:
				if ((candidate.a + candidate.b) * .5).distance_to(b[4]) < .1:
					record = candidate
					break
		if not record.is_empty():
			if server: continue
			var crossing: Node3D = builder.build(record, id, _surf("trail"))
			if record.has("creek"):
				var stream := RICHLAND_CREEK.build(record.creek, _water_mat(), _surf("riverbank"))
				stream.position = -crossing.position
				crossing.add_child(stream)
			add_child(crossing)
			landmarks[id] = crossing
			continue
		var node := _feature(id, LANDMARK_V2 % ("srt_truss_bridge_%dm" % int(b[1])), b[0])
		if node == null:
			continue
		landmarks[id] = node
		var body := StaticBody3D.new()  # thin rails along both deck edges (the glb collides the deck only)
		body.name = "rails"
		for z in [-2.15, 2.15]:
			for step in int(b[1]):
				var local := Vector3(-float(b[1])*.5+step+.5, .75, z)
				var at: Vector3 = b[0] * local
				var point := Vector2(at.x, at.z)
				var crosses := false
				for segment in _trail_segs.get(_cell(point), []):
					if Geometry2D.get_closest_point_to_segment(point,segment[0],segment[1]).distance_to(point)<1.05:
						crosses = true
						break
				if crosses: continue  # leave entry gaps where a connecting trail meets the deck
				var cs := CollisionShape3D.new()
				cs.shape = BoxShape3D.new()
				cs.shape.size = Vector3(1.0, 1.1, 0.08)
				cs.position = local
				body.add_child(cs)
		node.add_child(body)
		if i == 8:
			_bridge8_approaches(node,b)
	_pavilion(w)

func _bridge8_approach_top(b: Array, side: float, distance: float, lateral: float) -> Vector3:
	var span_half: float = float(b[1])*0.5
	var local := Vector3(side*(span_half+distance),0.0,lateral)
	var world: Vector3 = b[0]*local
	var terminal: Vector3 = b[0]*Vector3(side*(span_half+9.0),0.0,lateral)
	# b[2]/b[3] are the imported deck's physical top at each end.
	var deck_edge_y: float = float(b[3]) if side > 0.0 else float(b[2])
	var ground: float = terrain.height(world.x,world.z)
	var y: float
	if distance <= 9.0:
		var grade := lerpf(deck_edge_y,terrain.height(terminal.x,terminal.z)+Y.trail,distance/9.0)
		y = deck_edge_y if distance == 0.0 else maxf(grade,ground+.129)
	else:
		# Meet the rendered SRT ribbon at x24, then return physical support
		# gradually to the terrain rather than leaving a 20 cm terminal step.
		y = ground+lerpf(Y.trail,.106,(distance-9.0)/4.0)
	return Vector3(world.x,y,world.z)

func _bridge8_approaches(node: Node3D, b: Array) -> void:
	# This truss deck ends over a 1.4 m side trough on its north approach.
	# Carry its full walking width onto supported ground at both ends; every
	# visible triangle is also in the top-facing collision mesh.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0,1.0]:
		for j in 26:
			var d0 := float(j)*.5
			var d1 := float(j+1)*.5
			for k in 8:
				var z0 := -2.0+float(k)*.5
				var z1 := z0+.5
				var a := node.to_local(_bridge8_approach_top(b,side,d0,z0))
				var c := node.to_local(_bridge8_approach_top(b,side,d1,z0))
				var e := node.to_local(_bridge8_approach_top(b,side,d0,z1))
				var f := node.to_local(_bridge8_approach_top(b,side,d1,z1))
				var verts := [a,c,f,a,f,e] if (c-a).cross(e-a).y < 0.0 else [a,f,c,a,e,f]
				for v in verts:
					st.set_uv(Vector2(v.x+15.,v.z*.25+.5))
					st.set_uv2(Vector2(1.,4.))
					st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	var visual := MeshInstance3D.new()
	visual.name = "bridge8_supported_approaches"
	visual.mesh = mesh
	visual.material_override = _surf("trail")
	node.add_child(visual)
	var body := StaticBody3D.new()
	body.name = "bridge8_approach_collision"
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	cs.shape.backface_collision = true
	body.add_child(cs)
	node.add_child(body)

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


# b39 (main: the q_world_srt_unity ride's S Hudson St waypoint): where the SRT runs along the top of the Reedy's bank, the
# 4 m DEM drops 0.4-1.4 m within a metre or two of the asphalt on the river side (-728..-808, -408..-456 and similar
# stretches) and path_grade cannot flatten it without lifting the channel. A low timber trail rail (posts every 2 m, two
# rails, 1 m over the trail) with a thin collider follows the shoulder wherever the ground 3 m out is > 0.8 m below the
# trail within 24 m of the river, in runs of 6 m or more, kept clear of trail junctions and road crossings.
const SRT_RAIL_OFF := 2.85
const SRT_RAIL_DROP := 0.8  # m below the trail 3.25 m out: a real drop-off, not every soft bank (main: keep it light)
func _srt_bank_rails(w: Dictionary):
	var rivers := []
	for l in w.get("river", []):
		rivers.append(PackedVector2Array(l.map(_v2)))
	var river_d := func(q: Vector2) -> float:
		var best := INF
		for l: PackedVector2Array in rivers:
			for i in l.size() - 1:
				if minf(l[i].x, l[i + 1].x) > q.x + 40.0 or maxf(l[i].x, l[i + 1].x) < q.x - 40.0: continue
				best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, l[i], l[i + 1])))
		return best
	var runs := []  # [PackedVector3Array rail-line points (x, trail y, z), side ground ys]
	for si in w.get("srt", []):
		if int(si) < 0 or int(si) >= w.trail.size(): continue
		var line := _clean(w.trail[int(si)])
		if line.size() < 2: continue
		for side: float in [-1.0, 1.0]:
			var cur := PackedVector3Array()
			var gys := PackedFloat32Array()
			for i in line.size() - 1:
				var a := line[i]
				var b := line[i + 1]
				var L := a.distance_to(b)
				var d := (b - a) / maxf(L, 0.001)
				var nrm := Vector2(-d.y, d.x) * side
				var t := 0.0
				while t < L:
					var p := a + d * t
					t += 2.0
					var flag := false
					var q := p + nrm * SRT_RAIL_OFF
					var y := surface_y(p, true)
					var gy := surface_y(p + nrm * (SRT_RAIL_OFF + 0.4), true)
					if y - gy > SRT_RAIL_DROP and not SURVIVORS.reserved(p) and not SURVIVORS.leap_near(p, 3.) and not _in_falls(p) and is_nan(deck_top(p)) \
							and is_nan(_trail_deck_y(p)) and _on_bridge(p, 4.5) < 0:
						var rd: float = river_d.call(p)
						if rd < 24.0:  # along the river (either side: the bank cut can face the trail's inland side)
							# At a hairpin the post from one leg can land on the other
							# leg of the same polyline, even far from a junction.
							flag = _road_push(q, 1.0) == Vector2.ZERO
							if flag:
								for segment in _trail_segs.get(_cell(q), []):
									if Geometry2D.get_closest_point_to_segment(q,segment[0],segment[1]).distance_squared_to(q)<2.05*2.05:
										flag = false
										break
							for j in trail_junctions:
								if j.distance_to(p) < 7.0: flag = false
					if flag:
						cur.append(Vector3(q.x, y, q.y))
						gys.append(minf(gy, surface_y(q, true)))
					elif cur.size() > 0:
						if cur.size() >= 4: runs.append([cur, gys])
						cur = PackedVector3Array()
						gys = PackedFloat32Array()
			if cur.size() >= 4: runs.append([cur, gys])
	var n := 0
	var st := SurfaceTool.new()
	var wood := Color("6f5638")
	var body := StaticBody3D.new()
	body.name = "srt_bank_rails_col"
	var box := func(c: Vector3, ax: Vector3, half: Vector3):  # an oriented box: ax = its x axis (horizontal)
		var az := ax.cross(Vector3.UP).normalized()
		var corners := []
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					corners.append(c + ax * half.x * sx + Vector3.UP * half.y * sy + az * half.z * sz)
		for f in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(wood)
				st.add_vertex(corners[f[k]])
	for r in runs:
		var pts: PackedVector3Array = r[0]
		var gys: PackedFloat32Array = r[1]
		st.begin(Mesh.PRIMITIVE_TRIANGLES)  # b39: one MeshInstance per run (visibility range is measured to its AABB centre)
		for i in pts.size():
			var p := pts[i]
			var top := p.y + 1.0
			box.call(Vector3(p.x, (top + gys[i] - 0.3) * 0.5, p.z), Vector3.RIGHT, Vector3(0.06, (top - gys[i] + 0.3) * 0.5, 0.06))
			if i + 1 < pts.size():
				var q := pts[i + 1]
				var mid := (p + q) * 0.5
				var ax := Vector3(q.x - p.x, 0.0, q.z - p.z)
				var len := ax.length()
				if len < 0.01 or len > 4.0: continue
				ax /= len
				for hy in [0.55, 0.95]:
					var c := Vector3(mid.x, mid.y + hy, mid.z)
					box.call(c, ax, Vector3(len * 0.5 + 0.05, 0.05, 0.04))
				var cs := CollisionShape3D.new()
				cs.shape = BoxShape3D.new()
				cs.shape.size = Vector3(len, 1.1, 0.12)
				cs.transform = Transform3D(Basis(ax, Vector3.UP, ax.cross(Vector3.UP).normalized()), Vector3(mid.x, mid.y + 0.55, mid.z))
				body.add_child(cs)
				n += 1
		var mi := MeshInstance3D.new()
		mi.name = "srt_bank_rails_mesh"
		mi.mesh = st.commit()
		mi.material_override = _mat(Color.WHITE, true)
		mi.visibility_range_end = RANGE.props
		add_child(mi)
	stats.srt_bank_rails = n
	if n == 0:
		body.free()
		return
	add_child(body)

# Continuous edge collision on landmark bridge decks, leaving both ends open.
func _span_rails(node: Node3D, lm: Dictionary):
	var length := float(lm.span_m)
	var body := StaticBody3D.new()
	body.name = "bridge_edge_guardrails"
	var lip := BoxMesh.new()
	lip.size = Vector3(.52, .137, 4.01)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("71544a")
	iron.roughness = .73
	lip.material = iron
	for side in [-1.0, 1.0]:
		# An expansion joint covers the narrow seam between the curved
		# timber slab and the first cut panel of the approach.
		var threshold := MeshInstance3D.new()
		threshold.mesh = lip
		threshold.name = "SouthJoint" if side < 0 else "NorthJoint"
		threshold.position = Vector3(length*.5*side,-.35 + DECK_WEAR - .029,0)
		threshold.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(threshold)
		for step in int(length):
			if lm.id == "unity_park_bridge_west" and (step < 3 or step >= int(length)-3): continue  # Bank trail joins the side at the landing.
			var x := -length*.5 + step + .5
			var rail := CollisionShape3D.new()
			rail.shape = BoxShape3D.new()
			rail.shape.size = Vector3(1.0, 1.4, .16)
			rail.position = Vector3(x, .7-.35*pow(x/(length*.5),2), side*2.08)
			body.add_child(rail)
	node.add_child(body)
