extends Node3D
# A dog on a lead: trots beside its person, sits down with whoever it is left with, and likes to be petted.
const GLB := {"shiba": "res://assets/v2/wildlife/dog_shiba.glb", "husky": "res://assets/v2/wildlife/dog_husky.glb"}
const COLLAR := Vector3(0, .40, -.20)
const ROOM := .9             # m from its person before it gets up and follows
var site: Node3D
var player: AnimationPlayer
var skeleton: Skeleton3D
var lead: MeshInstance3D
var tied := Vector3.INF      # the other end of the lead
var goal := Vector2.INF
var speed := 0.0
var wet := false
var happy := 0.0             # s left of being very pleased
var _look := Vector3.INF     # turns to whoever is petting
var _pos := Vector2.ZERO
var _yaw := 0.0
var _tails: Array = []
var _t := 0.0
var _shake := 0.0
var _body: Node3D

func build(kind: String, ground: Node3D):
	site = ground
	name = "Dog"
	_body = load(GLB[kind]).instantiate()
	add_child(_body)
	var movers := _body.find_children("*", "AnimationPlayer", true, false)
	player = movers.front() if not movers.is_empty() else null
	if player:
		for clip in player.get_animation_list(): player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var rigs := _body.find_children("*", "Skeleton3D", true, false)
	skeleton = rigs.front() if not rigs.is_empty() else null
	if skeleton:
		for i in skeleton.get_bone_count():
			if skeleton.get_bone_name(i).begins_with("Tail"): _tails.append([i, skeleton.get_bone_rest(i).basis.get_rotation_quaternion()])
	for m: MeshInstance3D in _body.find_children("*", "MeshInstance3D", true, false): m.visibility_range_end = 80.0
	lead = MeshInstance3D.new()
	var rope := CylinderMesh.new()
	rope.top_radius = .011; rope.bottom_radius = .011; rope.height = 1.0; rope.radial_segments = 5; rope.rings = 1
	lead.mesh = rope
	lead.material_override = StandardMaterial3D.new()
	lead.material_override.albedo_color = Color("c8402f")
	lead.top_level = true
	lead.visible = false
	add_child(lead)
	play("sit")

func put(at: Vector2, yaw: float):
	_pos = at
	_yaw = yaw
	global_transform = Transform3D(Basis(Vector3.UP, yaw), site.point(at))

func flat() -> Vector2: return _pos

func play(clip: String):
	if player and player.has_animation(clip) and player.current_animation != clip: player.play(clip, .25)

func pet():
	happy = 2.6
	goal = _pos

func face(at: Vector3):
	_look = at

func head() -> Vector3:
	return global_transform * Vector3(0, .60, -.17)

func shake():
	_shake = 1.1

func tick(dt: float):
	_t += dt
	happy = maxf(0.0, happy - dt)
	_shake = maxf(0.0, _shake - dt)
	var gap := _pos.distance_to(goal) if goal.is_finite() else 0.0
	var want := 0.0
	if gap > ROOM or (speed > .1 and gap > .25): want = clampf(gap * 2.2, .8, 5.0)
	speed = move_toward(speed, want, dt * 9.0)
	if speed > .1 and gap > .05:
		var d := _pos.direction_to(goal)
		_yaw = lerp_angle(_yaw, atan2(-d.x, -d.y), 1.0 - exp(-8.0 * dt))
		_pos += d * minf(speed * dt, gap)
		play("trot" if speed > 1.5 else "walk")
		if player: player.speed_scale = clampf(speed / (2.4 if speed > 1.5 else 1.0), .6, 2.2)
	else:
		if happy > 0.0 and _look.is_finite(): _yaw = lerp_angle(_yaw, atan2(global_position.x - _look.x, global_position.z - _look.z), 1.0 - exp(-7.0 * dt))
		play("idle" if happy > 0.0 else "sit")
		if player: player.speed_scale = 1.0
	var wiggle := sin(_t * 34.0) * .22 * minf(1.0, _shake * 3.0)
	global_transform = Transform3D(Basis(Vector3.UP, _yaw + sin(_t * 17.0) * .05 * minf(1.0, happy)) * Basis(Vector3.BACK, wiggle), site.point(_pos))
	_rope()

func _rope():
	lead.visible = tied.is_finite()
	if not lead.visible: return
	var a := global_transform * COLLAR
	var along := tied - a
	var long := along.length()
	if long < .05: return
	var up := along / long
	var x := up.cross(Vector3.FORWARD if absf(up.z) < .9 else Vector3.RIGHT).normalized()
	lead.global_transform = Transform3D(Basis(x, up * long, x.cross(up)), (a + tied) * .5)

# Every drawn frame, on top of the clip: the tail tells how things are.
func wag():
	if skeleton == null: return
	var amount := .16 + .26 * minf(1.0, happy)
	for n in mini(_tails.size(), 3):
		skeleton.set_bone_pose_rotation(_tails[n][0], _tails[n][1] * Quaternion(Vector3.UP, sin(_t * (8.0 + 9.0 * minf(1.0, happy)) - n * .6) * amount))
