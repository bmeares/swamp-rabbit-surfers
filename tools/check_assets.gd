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
	for dir in ["landmarks", "props", "nature", "buildings"]:  # everything else Codex has shipped
		for f in DirAccess.get_files_at("res://assets/models/" + dir):
			if f.ends_with(".glb"):
				ASSETS[dir + "/" + f.get_basename()] = [[], []]


func _initialize():
	var fails := 0
	for a in ASSETS:
		var path := "res://assets/models/%s.glb" % a
		var errs: Array[String] = []
		var ps: PackedScene = load(path) if ResourceLoader.exists(path) else null
		if ps == null:
			print("FAIL %s: not loadable" % path); fails += 1; continue
		var root := ps.instantiate()
		var skel: Skeleton3D = root.find_children("*", "Skeleton3D", true, false).front() if root.find_children("*", "Skeleton3D", true, false) else null
		for b in ASSETS[a][0]:
			if skel == null or skel.find_bone(b) < 0: errs.append("bone " + b)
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
