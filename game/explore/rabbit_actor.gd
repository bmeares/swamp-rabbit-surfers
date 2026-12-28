extends Node3D
# The swamp rabbit of the trail (explore/first_rabbit.gd, explore/race.gd): the animal of the wildlife book, larger than life so
# that she can see its ears from the saddle. Its owner says where it is and how fast it goes. The rabbit finds the ground,
# picks the gait, and turns its head to whatever it is curious about.
const MODEL = preload("res://assets/v2/wildlife/swamp_rabbit.glb")
const FX = preload("res://content/handwork/fx.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const SIZE := 2.7
const GRASS := ["7f9a4a", "a3b563", "5f7d3a", "c9b982"]
const STEPS := {"sit": 1.0, "nibble": 1.0, "hop": 1.15, "run": 1.0}

var main: Node
var pace := 0.0                   # m/s, sets the gait
var curious := Vector3.INF        # what it looks at
var hungry := false               # sitting: nibbles instead of looking about
var _anim: AnimationPlayer
var _bones: Skeleton3D
var _head := -1
var _clip := ""
var _gaze := 0.0
var _y := NAN
var _body: Node3D
var _reply := INF
var _toward := Vector3.INF
var _leap := false
const READY := .10
const FLIGHT := .375    # nine frames at 24 fps in the rig's hop cycle

func _ready():
	name = "SwampRabbit"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF    # it moves with the pictures, not with the physics
	_body = MODEL.instantiate()
	_body.scale = Vector3.ONE * SIZE
	add_child(_body)
	_anim = _body.find_children("*", "AnimationPlayer", true, false)[0]
	_bones = _body.find_children("*", "Skeleton3D", true, false)[0]
	_head = _bones.find_bone("head")
	for clip in STEPS: _anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for m: GeometryInstance3D in _body.find_children("*", "GeometryInstance3D", true, false): m.visibility_range_end = 150.0
	_soft_shadow()
	add_to_group("trail_rabbits")
	visibility_changed.connect(_settle)
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.bell_rung.connect(_bell)

# Either the trail guide or the rabbit at its starting line can answer.
# Never move the route marker or interrupt a running animal or countdown.
func _bell(rider: Node):
	if not rider is Node3D or not is_visible_in_tree() or _reply < 2. or pace > .4: return
	if get_parent().get("phase") not in ["wait","sit","idle"]: return
	if global_position.distance_squared_to(rider.global_position) > 100.: return
	_toward = rider.global_position + Vector3.UP * 1.2
	_leap = not FEEL.reduce_motion()
	_reply = 0.

func _settle():
	_reply = INF
	_toward = Vector3.INF
	_body.position.y = 0.

# There at once: out of nowhere, or on its starting line.
func put(at: Vector2, way: Vector2):
	_y = NAN
	step(at, way, 0.0, 10.0)

# One picture further: where it is now, where it is heading.
func step(at: Vector2, way: Vector2, speed: float, dt: float):
	pace = speed
	global_position = Vector3(at.x, _floor(at, dt), at.y)
	if way.length_squared() > .001: rotation.y = lerp_angle(rotation.y, atan2(-way.x, -way.y), 1.0 - exp(-11.0 * dt))

func _floor(at: Vector2, dt: float) -> float:
	var world: Node = main.get_node("World")
	var y: float = world.ground_y(at, true)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, y + 1.2, at.y), Vector3(at.x, y - 1.6, at.y))
	var rider: Node = main.me()
	if rider is CollisionObject3D: ray.exclude = [rider.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty(): y = hit.position.y
	_y = y if is_nan(_y) or absf(y - _y) > 1.5 else lerpf(_y, y, 1.0 - exp(-22.0 * dt))
	return _y

func _process(dt: float):
	if not is_visible_in_tree() or _anim == null: return
	var advance := dt
	var look := curious
	if _reply < 2.:
		if pace > .4 or get_parent().get("phase") not in ["wait","sit","idle"]: _settle()
		else:
			_reply += dt
			if _reply < 1.4: look = _toward
			var t := _reply - READY
			if _leap and t >= 0. and t < FLIGHT:
				# The animated root already supplies three centimeters of
				# lift before scaling. Add just the rest of a ballistic arc.
				_body.position.y = maxf(0.,4.905*t*(FLIGHT-t) - .03*SIZE*sin(PI*t/FLIGHT))
				if _clip != "hop":
					_anim.play("hop",.06)
					_clip = "hop"
				_anim.advance(minf(dt,t))
				return
			if _leap and _clip == "hop" and t >= FLIGHT:
				# Don't blend the next takeoff into the landing. The same
				# clip normally loops while the rabbit runs down the trail.
				_anim.play("sit",0.)
				_clip = "sit"
				advance = minf(dt,t-FLIGHT)
			_body.position.y = 0.
	var want := "run" if pace > 5.2 else "hop" if pace > .4 else "nibble" if hungry else "sit"
	if want != _clip:
		_anim.play(want, .10 if want in ["run", "hop"] else .22)
		_clip = want
	_anim.advance(advance * (clampf(pace / 6.2, .85, 2.5) if want == "run" else clampf(pace / 2.6, .7, 1.8) if want == "hop" else STEPS[want]))
	var turn := 0.0
	if look.is_finite():
		var to := to_local(look)
		turn = clampf(atan2(-to.x, -to.z), -1.9, 1.9)
	_gaze = lerp_angle(_gaze, turn, 1.0 - exp(-7.0 * dt))
	if absf(_gaze) > .01:
		var neck := _bones.get_bone_parent(_head)
		var up := (_bones.get_bone_global_pose(neck).basis.inverse() * Vector3.UP).normalized()
		_bones.set_bone_pose_rotation(_head, Quaternion(up, _gaze) * _bones.get_bone_pose_rotation(_head))

# In or out of the grass.
func rustle():
	FX.burst(get_parent(), global_position + Vector3.UP * .25, FX.DOT, GRASS, 14, 2.3, .085, -6.0, .65)
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event("leaves_rustle_fall", global_position, 1.0, 1.15)

# A soft dark spot under it, also where the light casts no shadows.
func _soft_shadow() -> MeshInstance3D:
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var round_spot := GradientTexture2D.new()
	round_spot.gradient = fade
	round_spot.fill = GradientTexture2D.FILL_RADIAL
	round_spot.fill_from = Vector2(.5, .5)
	round_spot.fill_to = Vector2(.5, 0)
	round_spot.width = 64
	round_spot.height = 64
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = Color(.05, .04, .03, .42)
	paint.albedo_texture = round_spot
	var m := MeshInstance3D.new()
	m.name = "SoftShadow"
	m.mesh = PlaneMesh.new()
	m.mesh.size = Vector2(.88, 1.35)
	m.position.y = .03
	m.material_override = paint
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m
