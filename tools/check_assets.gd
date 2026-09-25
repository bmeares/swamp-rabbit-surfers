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
	for f in ["landmarks/liberty_bridge", "landmarks/falls_park", "landmarks/rusty_the_rabbit", "props/hammock"]:
		ASSETS["v2/" + f] = [[], []]
	ASSETS["v2/vehicles/greenlink_bus"] = [["chassis", "wheel_front_L", "wheel_front_R", "wheel_rear_L", "wheel_rear_R", "steer_front_L", "steer_front_R", "door_front", "door_rear"], []]
	for dir in ["landmarks", "props", "nature", "buildings"]:  # everything else Codex has shipped
		for f in DirAccess.get_files_at("res://assets/models/" + dir):
			if f.ends_with(".glb"):
				ASSETS[dir + "/" + f.get_basename()] = [[], []]


func _initialize():
	var fails := 0
	for a in ASSETS:
		var path := ("res://assets/%s.glb" if a.begins_with("v2/") else "res://assets/models/%s.glb") % a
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
		if a == "v2/landmarks/falls_park":
			for e in ["water", "garden_1", "garden_6"]:
				if root.find_child(e, true, false) == null: errs.append("node " + e)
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
	quit(1 if fails else 0)
