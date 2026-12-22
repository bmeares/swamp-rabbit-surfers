extends Node3D
# One bicycle that belongs to somebody and can be anywhere: under its rider, on its kickstand, in a wheel stand, or
# rolling beside whoever holds the bars. It only knows how to look and how to turn its wheels; who moves it is decided
# elsewhere (push.gd, neighbor.gd, mission.gd). It is the city bike everybody rides here (player/touring.gd), with its
# own paint and the things that make it somebody's own.
const TOURING = preload("res://player/touring.gd")
const Kit = preload("res://content/char_kit.gd")
const ART := "res://content/valet/art/"
const FRAME = preload("res://player/art/touring.res")
const RIBBON = preload("res://content/valet/art/ribbon_tail.res")
const BOW = preload("res://content/valet/art/ribbon_bow.res")
const RULES = preload("res://content/valet/rules.gd")
const WHEEL_R := .34
const FRONT_HUB := -.655        # m ahead of the middle of the bike: where a wheel stand takes hold
const REAR_HUB := .68
const GRIP := Vector3(.265, .14, -.04)      # from the steering bone, the same contract as player/ride_contact.gd
const STAND_LEAN := .085        # rad: how far it leans on its kickstand
const SOFT_DROP := .045         # m: the front sits this much lower on a soft tire
const SEE_M := 95.0
const TIED := 1.4             # the ribbon is a little larger than life, to be read from the trail

var tilt := Node3D.new()        # everything that leans; the tires stay on the ground line
var rig: Skeleton3D
var owner_id := ""
var size := 1.0
var ribbon: MeshInstance3D
var solid: StaticBody3D
var soft := 0.0                 # 1: the front tire needs air
var wet := 0.0                  # 1: the saddle needs a cloth
var stand := 0.0                # 1: on the kickstand
var leaning := 0.0              # rad, set by whoever holds it
var spun := 0.0
var _parts := {}
var _turn := 0.0
var _bulge: MeshInstance3D
var _drops: MultiMeshInstance3D
var _ribbon_at := Vector3(0, .985, .30)

func build(id: String, look: Dictionary):
	owner_id = id
	name = "Bike_" + id
	size = float(look.get("size", 1.0))
	add_child(tilt)
	tilt.scale = Vector3.ONE * size
	var bike: Node3D = load("res://assets/v2/vehicles/bike.glb").instantiate()
	tilt.add_child(bike)
	var frame := bike.find_child("bike", true, false) as MeshInstance3D
	frame.mesh = FRAME
	frame.material_override = Kit.material()
	frame.set_instance_shader_parameter("accent_tint", Color(str(look.get("paint", "389892"))))
	frame.set_instance_shader_parameter("accent_replace", 1.0)
	match str(look.get("front", "")):
		"daisies": TOURING.attach(frame, preload("res://player/art/daisies.res"), "Daisies")
		"cups": _on_bars(bike, "front_basket")
		"peaches": TOURING.attach(frame, preload("res://player/art/peaches.res"), "MarketBasket")
	if look.get("electric", false): TOURING.attach(frame, preload("res://player/art/battery.res"), "Battery")
	for piece in look.get("carries", []): _add(piece)
	if look.has("ribbon_at"): _ribbon_at = look.ribbon_at
	_wire(bike)

# Her own bike, exactly as she rides it: paint, basket, bell, flag and all.
func build_from(p: Node3D):
	owner_id = "self" if int(p.get("coop_index")) <= 0 else "player%d" % int(p.coop_index)
	name = "Bike_" + owner_id
	add_child(tilt)
	var stand_in = load("res://player/player.gd").new()
	stand_in.appearance = p.appearance.duplicate(true)
	stand_in.mode = "bike"
	stand_in._build_visual()
	var visual: Node3D = stand_in.visual
	var rigs: Array = [stand_in.rider_skel, stand_in.veh_skel]
	stand_in.remove_child(visual)
	stand_in.visual = null
	stand_in.free()
	for part in visual.get_children():
		var is_bike: bool = is_instance_valid(rigs[1]) and part.is_ancestor_of(rigs[1])
		var is_gear: bool = part.name.begins_with("Gear_") and part.find_children("*", "Skeleton3D", true, false).is_empty()
		if not is_bike and not is_gear:
			visual.remove_child(part)
			part.free()
	for lamp in visual.find_children("*", "Light3D", true, false): lamp.hide()
	tilt.add_child(visual)
	_wire(visual)

func _wire(from: Node):
	for sk: Skeleton3D in from.find_children("*", "Skeleton3D", true, false):
		if sk.find_bone("wheel_front") >= 0: rig = sk
	for mover in from.find_children("*", "AnimationPlayer", true, false): mover.active = false
	for bone in ["wheel_front", "wheel_rear", "crank", "handlebar"]:
		var i := rig.find_bone(bone)
		if i >= 0: _parts[bone] = [i, rig.get_bone_rest(i).basis.get_rotation_quaternion()]
	for m: MeshInstance3D in tilt.find_children("*", "MeshInstance3D", true, false):
		if m.visibility_range_begin <= 0.0: m.visibility_range_end = SEE_M
	solid = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(.24, 1.0, 1.72) * size
	shape.position.y = .5 * size
	solid.add_child(shape)
	solid.process_mode = Node.PROCESS_MODE_DISABLED   # it is only in the way while it stands
	add_child(solid)

func _add(piece: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = piece.to_pascal_case()
	m.mesh = load(ART + piece + ".res")
	tilt.add_child(m)
	return m

# A thing on the handlebar turns with it.
func _on_bars(bike: Node3D, piece: String):
	var sk: Skeleton3D = bike.find_children("*", "Skeleton3D", true, false).front()
	var hold := BoneAttachment3D.new()
	hold.bone_name = "handlebar"
	sk.add_child(hold)
	var m := MeshInstance3D.new()
	m.name = piece.to_pascal_case()
	m.mesh = load(ART + piece + ".res")
	m.transform = sk.get_bone_global_rest(sk.find_bone("handlebar")).affine_inverse()
	hold.add_child(m)

# --- ribbon --------------------------------------------------------------------------------------
func tie(which: int):
	untie()
	ribbon = MeshInstance3D.new()
	ribbon.name = "Ribbon"
	ribbon.mesh = RIBBON
	ribbon.position = _ribbon_at
	ribbon.visibility_range_end = 70.0
	tilt.add_child(ribbon)
	RULES.dye(ribbon, which)
	ribbon.scale = Vector3.ONE * .1
	if is_inside_tree(): ribbon.create_tween().tween_property(ribbon, "scale", Vector3.ONE * TIED, .35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else: ribbon.scale = Vector3.ONE * TIED

func untie():
	if is_instance_valid(ribbon): ribbon.queue_free()
	ribbon = null

# --- rolling --------------------------------------------------------------------------------------
func roll(metres: float, turn := 0.0, pedal := 0.0):
	spun = fposmod(spun + metres / (WHEEL_R * size), TAU)
	_spin("wheel_front", -spun)
	_spin("wheel_rear", -spun)
	if pedal != 0.0: _spin("crank", -pedal)
	_turn = turn
	_spin("handlebar", turn)

func _spin(bone: String, angle: float):
	if not _parts.has(bone): return
	var part: Array = _parts[bone]
	rig.set_bone_pose_rotation(part[0], part[1] * Quaternion(Vector3.UP, angle))

# The lean, the soft tire and the kickstand; call it once a frame while the bike is in somebody's hands.
func settle(dt: float):
	var target := leaning - STAND_LEAN * stand
	tilt.rotation.z = lerp_angle(tilt.rotation.z, target, 1.0 - exp(-9.0 * dt))
	tilt.rotation.x = lerpf(tilt.rotation.x, -soft * .034, 1.0 - exp(-8.0 * dt))
	tilt.position.y = lerpf(tilt.position.y, -soft * SOFT_DROP * .5, 1.0 - exp(-8.0 * dt))

func grip(side: float) -> Vector3:
	var i := rig.find_bone("handlebar")
	var rest := rig.get_bone_global_rest(i)
	return rig.global_transform * rig.get_bone_global_pose(i) * rest.affine_inverse() * (rest.origin + GRIP * Vector3(side, 1, 1))

func pedal_at(side: float) -> Vector3:
	var i := rig.find_bone("crank")
	var rest := rig.get_bone_global_rest(i)
	return rig.global_transform * rig.get_bone_global_pose(i) * rest.affine_inverse() * (rest.origin + Vector3(.06 + side * .145, side * .165, 0)) + global_basis.y * .01

func saddle() -> Vector3:
	return tilt.global_transform * Vector3(0, 1.0, .2)

func block_way(on: bool):
	solid.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED

# --- small troubles --------------------------------------------------------------------------------
func set_soft(value: float):
	soft = clampf(value, 0.0, 1.0)
	if soft <= 0.0:
		if is_instance_valid(_bulge): _bulge.queue_free()
		_bulge = null
		return
	if not is_instance_valid(_bulge):
		_bulge = MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = .5; ball.height = 1.0; ball.radial_segments = 14; ball.rings = 7
		_bulge.mesh = ball
		_bulge.material_override = StandardMaterial3D.new()
		_bulge.material_override.albedo_color = Color("212d2e")
		_bulge.material_override.roughness = .9
		add_child(_bulge)
	_bulge.position = Vector3(0, .03, FRONT_HUB) * size
	_bulge.scale = Vector3(.075 + .05 * soft, .055 + .02 * soft, .16 + .16 * soft) * size

func set_wet(value: float):
	wet = clampf(value, 0.0, 1.0)
	if wet <= 0.0:
		if is_instance_valid(_drops): _drops.queue_free()
		_drops = null
		return
	if not is_instance_valid(_drops):
		_drops = MultiMeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = .011; ball.height = .016; ball.radial_segments = 8; ball.rings = 4
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = ball
		many.instance_count = 26
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in many.instance_count:
			var z := rng.randf_range(-.10, .13)
			var x := rng.randf_range(-1.0, 1.0) * lerpf(.03, .09, (z + .10) / .23)
			many.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(.7, 1.7)), Vector3(x, .012 - x * x * 2.2, z)))
		_drops.multimesh = many
		var water := StandardMaterial3D.new()
		water.albedo_color = Color("bfe6f2")
		water.roughness = .08
		water.emission_enabled = true
		water.emission = Color("6fb6cf")
		water.emission_energy_multiplier = .35
		_drops.material_override = water
		_drops.position = Vector3(0, 1.012, .21)
		tilt.add_child(_drops)
	_drops.multimesh.visible_instance_count = ceili(26 * wet)

# Both tires on the ground: `at` is the middle of the bike, `yaw` where it points.
func place(at: Vector2, yaw: float, site: Node3D):
	var f := Vector2(-sin(yaw), -cos(yaw))
	var front: float = site.height(at + f * -FRONT_HUB * size)
	var rear: float = site.height(at - f * REAR_HUB * size)
	var base := (REAR_HUB - FRONT_HUB) * size
	global_transform = Transform3D(Basis.looking_at(Vector3(f.x, (front - rear) / base, f.y), Vector3.UP),
		Vector3(at.x, lerpf(rear, front, REAR_HUB / (REAR_HUB - FRONT_HUB)), at.y))
