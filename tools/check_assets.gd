# Loads every Codex glb and asserts structure per docs/ASSET_SPEC.md + Codex notes.
# Run: godot --headless --path game --import && godot --headless --path game -s res://../tools/check_assets.gd
# (or tools/check_assets.sh). Prints one line per asset, exits 1 on any failure.
extends SceneTree

const RIDER_BONES = ["hips", "spine", "head", "upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R",
	"thigh.L", "thigh.R", "shin.L", "shin.R", "foot.L", "foot.R"]
const CLIPS = ["idle", "walk", "run", "pedal", "coast", "skate"]
const BIKE = ["root", "wheel_front", "wheel_rear", "crank", "handlebar"]
var ASSETS = {
	"rider/rider": [RIDER_BONES, CLIPS],
	"vehicles/bike": [BIKE, []], "vehicles/ebike": [BIKE, []], "vehicles/skates": [BIKE + ["foot.L", "foot.R"], []],
	"vehicles/trishaw": [["root", "wheel_L", "wheel_R", "wheel_rear", "crank", "handlebar"], []],
	"landmarks/liberty_bridge": [[], []], "landmarks/rusty_the_rabbit": [[], []],
}

func _init():
	for k in ["1w", "1w_3f", "2w", "2w_3f", "corner", "corner_3f"]:
		ASSETS["buildings/storefront_" + k] = [[], []]
	# v2 (keys start with v2/): riders with the 18-bone rig + 11 clips, vehicles, the airplane's ten bones
	var rig := RIDER_BONES + ["neck", "hand.L", "hand.R", "toe.L", "toe.R"]
	for o in ["casual", "cycling", "furman"]:
		ASSETS["v2/rider/rider_" + o] = [rig, CLIPS + ["sprint", "jump", "fly", "sit", "lie"]]
	for v in ["bike", "ebike"]:
		ASSETS["v2/vehicles/" + v] = [["crank", "handlebar", "wheel_front", "wheel_rear"], []]
	ASSETS["v2/vehicles/skates"] = [["foot.L", "foot.R"], []]
	ASSETS["v2/vehicles/trishaw"] = [["crank", "handlebar", "wheel_L", "wheel_R", "wheel_rear"], []]
	ASSETS["v2/vehicles/jetpack"] = [["mount", "thruster.L", "thruster.R"], []]
	ASSETS["v2/vehicles/airplane"] = [["prop", "gear_nose", "gear_L", "gear_R", "aileron_L", "aileron_R", "elevator", "rudder", "flap_L", "flap_R"], []]
	for o in ["casual", "cycling", "furman"]:
		ASSETS["v2/rider/rider_%s_lod1" % o] = [rig, CLIPS + ["sprint", "jump", "fly", "sit", "lie"]]
	for b in ["slim", "average", "athletic", "sturdy"]:
		for sx in ["male", "female"]:
			for sfx in ["", "_lod1"]:
				ASSETS["v2/npc/%s_%s%s" % [b, sx, sfx]] = [[], ["idle", "walk", "talk", "sit", "wave"]]
	for b in ["child", "elder", "child_lod1", "elder_lod1"]:
		ASSETS["v2/npc/" + b] = [[], ["idle", "walk", "talk", "sit", "wave"]]
	for f in ["landmarks/swamp_rabbit_cafe", "landmarks/unity_park_bridge", "landmarks/unity_park_bridge_west", "landmarks/unity_park_observation_tower", "landmarks/unity_park_playground", "landmarks/unity_park_splash_pad"]:
		ASSETS["v2/" + f] = [[], []]
	for f in ["props/lamp_post_main_st", "props/lamp_post_main_st_lod1", "props/lamp_post_cobra", "props/lamp_post_cobra_lod1", "props/bench", "props/bike_rack",
			"props/trail_sign", "props/mile_marker", "props/picnic_table", "props/food_truck", "props/market_tent", "props/bcycle_station", "props/bcycle_bike",
			"props/trail_counter", "landmarks/kgmu_hangar_large", "sky/moon"]:
		ASSETS["v2/" + f] = [[], []]
	for f in DirAccess.get_files_at("res://assets/v2/buildings"):
		if f.ends_with("_lod1.glb"):
			ASSETS["v2/buildings/" + f.get_basename()] = [[], []]
	for f in ["landmarks/liberty_bridge", "landmarks/liberty_bridge_lod1", "landmarks/rusty_the_rabbit", "props/hammock"]:
		ASSETS["v2/" + f] = [[], []]
	ASSETS["v3/falls_core"] = [[], []]   # Falls Park: world_builder._model() takes this one, not the older v2/landmarks/falls_park
	# trail group 3 (codex-0110), trishaw seat + Liberty deck lines (0111), bicycle LOD1s (0114): catalog markers by name
	var wheels := ["crank", "handlebar", "wheel_front", "wheel_rear"]
	for v in ["bike_lod1", "ebike_lod1", "road_bike", "road_bike_lod1"]:
		ASSETS["v2/vehicles/" + v] = [wheels, []]
	for sfx in ["", "_lod1"]:
		ASSETS["v2/landmarks/springer_street_tunnel" + sfx] = [[], []]
		ASSETS["v2/landmarks/srt_truss_bridge_30m" + sfx] = [[], []]
		ASSETS["v2/landmarks/srt_truss_bridge_60m" + sfx] = [[], []]
		ASSETS["v2/landmarks/adaptive_sports_pavilion" + sfx] = [[], []]
		NODES["v2/landmarks/srt_truss_bridge_30m" + sfx] = ["start", "end"]
		NODES["v2/landmarks/srt_truss_bridge_60m" + sfx] = ["start", "end"]
		NODES["v2/landmarks/adaptive_sports_pavilion" + sfx] = ["trishaw_bay_0", "trishaw_bay_3", "trishaw_bay_5", "accessible_entry", "light_0", "light_1"]
		NODES["v2/landmarks/springer_street_tunnel" + sfx] = ["entrance_north", "entrance_south", "mural"] + range(0, 40, 4).map(func(i): return "light_%d" % i)
	ASSETS["v2/props/trailhead_kiosk"] = [[], []]
	NODES["v2/props/trailhead_kiosk"] = ["read_point", "map_board"]
	# (props/trail_gate_bollards stays on disk, unused: no bollard gates on the SRT, docs/CHECKPOINT-roads.md)
	# Codex's accepted heroes (polish_catalog.json; site contracts in <id>_layout.json): LOD0 + LOD1, the markers
	# world_builder reads (entrances, engine light markers, Sirrine's restroom / stand entries, Hampton's water tower)
	for sfx in ["", "_lod1"]:
		ASSETS["v2/landmarks/hyatt_regency" + sfx] = [[], []]
		NODES["v2/landmarks/hyatt_regency" + sfx] = ["entrance", "plaza", "roof", "light", "atrium_light", "canopy_light_-28", "canopy_light_-15", "canopy_light_7_5", "canopy_light_15"]
		ASSETS["v2/landmarks/sirrine_stadium" + sfx] = [[], []]
		NODES["v2/landmarks/sirrine_stadium" + sfx] = ["entrance", "field_center", "home_goal", "away_goal", "scoreboard", "restroom_entry",
			"light_56_54", "light_56_-54", "light_-56_54", "light_-56_-54", "stand_entry_1_0", "stand_entry_-1_0", "stand_entry_1_30", "stand_entry_-1_-30"]
		ASSETS["v2/landmarks/hampton_station" + sfx] = [[], []]
		NODES["v2/landmarks/hampton_station" + sfx] = ["entrance", "ramp_entry", "courtyard", "trail_connection", "light", "dock_light_11", "dock_light_-73",
			"water_tower", "tower_base", "tree_0", "tree_3"]
		ASSETS["v2/landmarks/furman_bell_tower" + sfx] = [[], []]
		NODES["v2/landmarks/furman_bell_tower" + sfx] = ["bell", "entrance", "viewpoint_lake", "lamp_0", "lamp_13"] + range(8).map(func(i): return "light_%d" % i)
		ASSETS["v2/landmarks/paris_mountain_fire_tower_ruin" + sfx] = [[], []]
		NODES["v2/landmarks/paris_mountain_fire_tower_ruin" + sfx] = ["viewpoint", "sign", "seat", "entrance", "tower_centre"]
	NODES["v2/vehicles/trishaw"] = ["seat"]
	# what world_builder looks for in the two: _falls_setup() the parts and the mist, LIBERTY.dress() liberty_*, the lamp pool deck_light_*
	NODES["v2/landmarks/liberty_bridge"] = ["liberty_bridge", "liberty_wires", "deck_line_a", "deck_line_b", "deck", "mast_east", "mast_west", "deck_light_0_-1", "deck_light_21_1"]
	NODES["v3/falls_core"] = ["falls_park_terrain", "granite_ledges", "falls_built", "water", "cascade_sheets", "solids", "mist_0", "mist_1", "mist_2"]
	for k in NODES:  # every one of these ships a -colonly collider except the bikes and the trishaw
		if not k.begins_with("v2/vehicles/"):
			COLLIDERS[k] = 1
	NODES["v2/landmarks/liberty_bridge_lod1"] = ["liberty_bridge", "liberty_wires"]   # the far one is only looked at
	ASSETS["v2/vehicles/greenlink_bus"] = [["chassis", "wheel_front_L", "wheel_front_R", "wheel_rear_L", "wheel_rear_R", "steer_front_L", "steer_front_R", "door_front", "door_rear"], []]
	for dir in ["landmarks", "props", "nature", "buildings"]:  # everything else Codex has shipped
		for f in DirAccess.get_files_at("res://assets/models/" + dir):
			if f.ends_with(".glb"):
				ASSETS[dir + "/" + f.get_basename()] = [[], []]


var NODES := {}      # asset -> required empties / nodes (Codex catalog markers)
var COLLIDERS := {}  # asset -> minimum CollisionShape3D count (-colonly meshes)
const TEXTURES = ["landmarks/trail_atlas_albedo", "landmarks/trail_atlas_normal", "landmarks/trail_atlas_orm", "landmarks/trail_atlas_emissive",
	"landmarks/neighborhood_murals_atlas", "props/trail_atlas_albedo", "props/trail_atlas_normal", "props/trail_atlas_orm", "props/trail_atlas_emissive",
	"props/trailhead_map"]

# The heroes' site contracts: terrain pads (terrain / OSM pipeline) and Hampton's relocated tower anchor.
const LAYOUTS = {"hyatt_regency": [], "sirrine_stadium": ["terrain_flat_pad_godot_m"], "hampton_station": ["terrain_flat_pads_godot_m", "water_tower", "trees"],
	"furman_bell_tower": ["terrain_flat_pad_godot_m", "peninsula_footprint_godot_m", "water", "markers", "light_aim_target_godot_m"],
	"paris_mountain_fire_tower_ruin": ["terrain_flat_pad_godot_m", "viewpoint", "placement", "markers"]}

func _initialize():
	var fails := 0
	for id in LAYOUTS:
		var lp := "res://assets/v2/landmarks/%s_layout.json" % id
		var lay = JSON.parse_string(FileAccess.get_file_as_string(lp)) if FileAccess.file_exists(lp) else null
		var miss: Array = LAYOUTS[id].filter(func(k): return lay == null or not lay.has(k))
		print("%s v2/landmarks/%s_layout.json %s" % ["OK  " if lay is Dictionary and miss.is_empty() else "FAIL", id, "keys %s" % [lay.keys()] if lay is Dictionary else "not loadable"])
		fails += int(not lay is Dictionary or not miss.is_empty())
	var pc = JSON.parse_string(FileAccess.get_file_as_string("res://assets/v2/landmarks/polish_catalog.json")) if FileAccess.file_exists("res://assets/v2/landmarks/polish_catalog.json") else null
	var pn: Array = pc.modules.map(func(m): return m.name) if pc is Dictionary else []
	print("%s v2/landmarks/polish_catalog.json modules %s" % ["OK  " if pn.has("hyatt_regency") and pn.has("sirrine_stadium") and pn.has("hampton_station") else "FAIL", pn])
	fails += int(not (pn.has("hyatt_regency") and pn.has("sirrine_stadium") and pn.has("hampton_station")))
	for t in TEXTURES:
		var tex: Texture2D = TexAlias.tex("res://assets/v2/%s.png" % t) if TexAlias.exists("res://assets/v2/%s.png" % t) else null
		print("%s v2/%s.png %s" % ["OK  " if tex else "FAIL", t, tex.get_size() if tex else "not loadable"])
		fails += int(tex == null)
	for a in ASSETS:
		var path := ("res://assets/%s.glb" if a.begins_with("v2/") or a.begins_with("v3/") else "res://assets/models/%s.glb") % a
		var errs: Array[String] = []
		var ps: PackedScene = load(path) if ResourceLoader.exists(path) else null
		if ps == null:
			print("FAIL %s: not loadable" % path); fails += 1; continue
		var root := ps.instantiate()
		var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false).front() if root.find_children("*", "Skeleton3D", true, false) else null
		for b in ASSETS[a][0]:
			if skel == null or skel.find_bone(b) < 0: errs.append("bone " + b)
		if a == "v2/vehicles/greenlink_bus":
			for e in ["board_point", "driver_seat"]:
				if root.find_child(e, true, false) == null: errs.append("socket " + e)
		if a == "v2/props/hammock":
			for e in ["attach_a", "attach_b", "lie_target"]:
				if root.find_child(e, true, false) == null: errs.append("empty " + e)
		for e in NODES.get(a, []):
			if root.find_child(e, true, false) == null: errs.append("node " + e)
		if root.find_children("*", "CollisionShape3D", true, false).size() < COLLIDERS.get(a, 0): errs.append("collider")
		var ap: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false).front() if root.find_children("*", "AnimationPlayer", true, false) else null
		for c in ASSETS[a][1]:
			if ap == null or not ap.has_animation(c): errs.append("anim " + c)
		var aabb := AABB()
		var tris := 0
		for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			aabb = aabb.merge(m.get_aabb()) if aabb.size != Vector3.ZERO else m.get_aabb()
			for s in m.mesh.get_surface_count():
				var arr = m.mesh.surface_get_arrays(s)
				tris += (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] else arr[Mesh.ARRAY_VERTEX].size()) / 3
		print("%s %s meshes=%d tris=%d aabb_pos=%s size=%s bones=%s anims=%s%s" % ["OK  " if errs.is_empty() else "FAIL", a,
			root.find_children("*", "MeshInstance3D", true, false).size(), tris,
			aabb.position.snappedf(0.01), aabb.size.snappedf(0.01), skel.get_bone_count() if skel else 0,
			ap.get_animation_list() if ap else [], "" if errs.is_empty() else " missing: " + ", ".join(errs)])
		fails += int(not errs.is_empty())
		root.free()
	# downtown (docs/CHECKPOINT-downtown.md): every catalog building loads with LOD0 (one mesh, COLOR + UV2, the
	# -colonly hull) and LOD1, triangle counts as catalogued, the tile LOD1s load, totals within the budgets
	var dcp := "res://assets/v2/downtown/downtown_catalog.json"
	var dc = JSON.parse_string(FileAccess.get_file_as_string(dcp)) if FileAccess.file_exists(dcp) else null
	if not dc is Dictionary or dc.get("buildings", []).is_empty():
		print("FAIL v2/downtown/downtown_catalog.json: not loadable"); fails += 1
	else:
		var dbad := 0
		var t0 := 0
		var t1 := 0
		for b in dc.buildings:
			var errs: Array[String] = []
			for lod in [0, 1]:
				var p: String = b.path if lod == 0 else b.lod1
				var ps: PackedScene = load(p) if ResourceLoader.exists(p) else null
				if ps == null:
					errs.append(p.get_file() + " not loadable"); continue
				var r := ps.instantiate()
				var ms := r.find_children("*", "MeshInstance3D", true, false)
				var tris := 0
				for m: MeshInstance3D in ms:
					var arr := m.mesh.surface_get_arrays(0)
					tris += arr[Mesh.ARRAY_INDEX].size() / 3
					if arr[Mesh.ARRAY_COLOR] == null or arr[Mesh.ARRAY_TEX_UV2] == null: errs.append(p.get_file() + " no COLOR/UV2")
				if ms.size() != 1: errs.append("%s %d meshes" % [p.get_file(), ms.size()])
				if tris != int(b.tris_lod0 if lod == 0 else b.tris_lod1): errs.append("%s tris %d != catalog" % [p.get_file(), tris])
				if lod == 0 and r.find_children("*", "CollisionShape3D", true, false).is_empty(): errs.append("no -colonly hull")
				if lod == 0: t0 += tris
				else: t1 += tris
				r.free()
			if not errs.is_empty():
				print("FAIL v2/downtown/%s: %s" % [b.slug, ", ".join(errs)]); dbad += 1
		for t in dc.tiles:
			if not ResourceLoader.exists(t.path) or load(t.path) == null:
				print("FAIL %s: not loadable" % t.path); dbad += 1
		var ok := dbad == 0 and t0 < 1500000 and t1 < 300000
		print("%s v2/downtown: %d buildings (LOD0 %d tris, LOD1 %d tris), %d tile LOD1s" % ["OK  " if ok else "FAIL", dc.buildings.size(), t0, t1, dc.tiles.size()])
		fails += int(not ok)
	quit(1 if fails else 0)
