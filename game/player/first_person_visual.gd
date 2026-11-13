extends RefCounted
# Cull the complete local rig only from its own first-person camera.
# Other players and split-screen cameras retain the intact animated rider.
# Layers 8–19 belong to twelve local riders; Photo Mode uses layer 20.
const FIRST_HEAD_BIT := 7
const HEAD_LAYERS := ((1 << preload("res://coop/seat_limits.gd").MAX_PLAYERS)-1) << FIRST_HEAD_BIT
const PARTY_LABEL_OWNERS := &"party_label_owners"
const KIT := preload("res://content/char_kit.gd")
const MOUNTED := ["bike", "ebike", "cargo_bike", "bmx", "trishaw", "scooter"]

static func head_layer(player: Node) -> int:
	if not player.is_inside_tree() or not player.is_multiplayer_authority() or player.get_meta("party_bot",false): return 0
	var index: int = maxi(1,int(player.coop_index))
	return 1 << (FIRST_HEAD_BIT+clampi(index-1,0,preload("res://coop/seat_limits.gd").MAX_PLAYERS-1))

static func prepare(player: Node3D):
	if not is_instance_valid(player.visual): return
	var heads := []
	for mesh: MeshInstance3D in player.visual.find_children("*","MeshInstance3D",true,false):
		heads.append([mesh,mesh.layers])
	player.visual.set_meta("first_person_heads",heads)
	var sk: Skeleton3D = player.rider_skel
	if sk == null: return
	var head := sk.find_bone("head")
	if head < 0: return
	var center := Vector3(0,1.642,-0.015)
	var radius := 0.114
	var ancestor := sk.get_parent()
	while ancestor != null and ancestor != player.visual:
		if ancestor.has_meta("kit"):
			var side := KIT.sidecar(str(ancestor.get_meta("kit")))
			if side.has("head_centre_godot"):
				var point: Array=side.head_centre_godot
				center=Vector3(point[0],point[1],point[2])
				radius=float(side.get("head_radius",radius))
			break
		ancestor=ancestor.get_parent()
	# Keep the mounted eye anchor aligned with the animated rig.
	# Its meshes are culled separately from the owner camera.
	var eye_rest := center+Vector3(0,0.025,-radius*0.65)
	player.visual.set_meta("first_person_eye",sk.get_bone_global_rest(head).affine_inverse()*eye_rest)

static func camera_mask(player: Node, base: int) -> int:
	# Guest cameras inherit display settings from player 1, whose mask may
	# already exclude a different rider. Restore all twelve before excluding own.
	var mask := base | HEAD_LAYERS
	var owner_layer := head_layer(player)
	var label_owners: Dictionary = player.get_meta(PARTY_LABEL_OWNERS,{})
	# Party names use the owner's reserved layer even in third person. Only
	# the label moves there; the third-person body keeps its ordinary layers.
	if (is_instance_valid(player.visual) and player.visual.get_meta("first_person_active",false)) or owner_layer in label_owners.values():
		mask &= ~owner_layer
	return mask

static func apply(player: Node3D, first_person: bool):
	if not is_instance_valid(player.visual): return
	if not player.visual.has_meta("first_person_heads"): prepare(player)
	var active := first_person and head_layer(player) != 0
	# A shared group view overrides the rider camera with a third-person
	# composition. Its participants must remain complete in that view.
	var main := player.get_parent().get_parent() if player.get_parent() else null
	var coop = main.get("coop") if main else null
	if coop != null and not coop.members.is_empty() and coop.effective_shared(): active=false
	if player.visual.get_meta("first_person_active",false) != active:
		for record: Array in player.visual.get_meta("first_person_heads",[]):
			if is_instance_valid(record[0]): record[0].layers=head_layer(player) if active and int(record[1])!=0 else int(record[1])
		player.visual.set_meta("first_person_active",active)
		player.visual.remove_meta("first_person_eye_smooth")
	if is_instance_valid(player.cam): player.cam.cull_mask=camera_mask(player,player.cam.cull_mask)

static func eye(player: Node3D, dt: float) -> Vector3:
	if player.mode in ["walk","jetpack"]: return player.to_global(Vector3(0,1.62,0))
	var sk: Skeleton3D=player.rider_skel
	if sk == null or not is_instance_valid(player.visual): return player.global_position+Vector3.UP*1.62
	var head := sk.find_bone("head")
	if head < 0 or not player.visual.has_meta("first_person_eye"): return player.global_position+Vector3.UP*1.62
	var target := player.to_local(sk.global_transform*(sk.get_bone_global_pose(head)*player.visual.get_meta("first_person_eye")))
	# Give the seated rider a little room behind the eyes. At the old lens
	# position the grips were almost directly below the camera, out of view.
	if player.mode in MOUNTED: target += Vector3(0.0, -.06, .36)
	# Filter the relative pose, never world movement: turns and translation
	# stay immediate, and the skating/pedaling cadence does not shake the view.
	var smooth: Vector3=player.visual.get_meta("first_person_eye_smooth",target)
	smooth=smooth.lerp(target,1.0-exp(-10.0*maxf(dt,0.0)))
	player.visual.set_meta("first_person_eye_smooth",smooth)
	return player.to_global(smooth)
