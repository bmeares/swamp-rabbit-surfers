extends Node3D
# One neighbor at the bike valet: rides in, gets off, talks, walks away, comes back with something in hand, gets on and
# rides home. The body is the one from town (content.gd npc_body), walking with the rider's own baked gait
# (player/locomotion.gd); on the bike the limbs are solved against bicycle.gd, so any size of person fits any size of bike.
# mission.gd decides where everybody goes. Nobody here decides anything alone.
const LOCO = preload("res://player/locomotion.gd")
const FIT = preload("res://player/ride_contact.gd")
const RULES = preload("res://content/valet/rules.gd")
const ART := "res://content/valet/art/"
const WALK := 1.75           # m/s
const JOG_FROM := 2.3
const CRUISE := 4.3          # m/s on the trail
const BRAKE := 2.6           # m/s2
const STEP_S := .55          # getting on or off
const ADULT_HIP := .98       # m: the rig the offsets below were measured on

enum Doing {STANDING, WALKING, RIDING, STEPPING_OFF, STEPPING_ON, CARRIED}

# Hands on the bars, feet on the pedals; blends out while somebody steps off.
class Seated extends SkeletonModifier3D:
	var who: Node3D
	func _process_modification_with_delta(_dt: float): who.sit_on_bike(get_skeleton())

# One arm held somewhere: up in the air with half a ribbon, or in front with a bunch of flowers.
class Arm extends SkeletonModifier3D:
	var who: Node3D
	var side := 1.0
	var at := Vector3.ZERO        # in rig space for a grown-up
	var toward := Vector3.UP
	func _process_modification_with_delta(_dt: float): who.hold_arm(get_skeleton(), side, at, toward)

var id := ""
var site: Node3D                 # content/valet/site.gd: heights and paths
var bike: Node3D
var doing := Doing.STANDING
var skeleton: Skeleton3D
var player: AnimationPlayer
var k := 1.0                     # how tall next to a grown-up
var speed := 0.0
var passenger: Node3D            # a child in the seat behind
var look_at_point := Vector3.INF
var half: MeshInstance3D         # their half of the ribbon
var thing: Node3D                # what they brought back
var sign_y := 2.0
var _i := {}
var _rest := {}
var _seated: Seated
var _up: Arm
var _hold: Arm
var _path := PackedVector2Array()
var _leg := 0
var _pos := Vector2.ZERO
var _yaw := 0.0
var _crank := PI * .5
var _planted := 0.0
var _step_t := 0.0
var _from := Transform3D()
var _side := -1.0
var _gait_v := 0.0
var _clock := 0.0
var _clip_until := 0.0
var _seat_drop := 0.0

func build(row: Dictionary, ground: Node3D):
	id = str(row.id)
	name = "Guest_" + id
	site = ground
	var body: Node3D = preload("res://content/content.gd").npc_body(row)
	if body.has_meta("lod1"):
		var low = body.get_meta("lod1")
		body.remove_meta("lod1")
		if is_instance_valid(low): low.free()
	for prop in body.find_children("prop_bike", "MeshInstance3D", true, false): prop.hide()
	for badge in body.find_children("*", "Label3D", true, false): badge.hide()
	add_child(body)
	for m: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false): m.visibility_range_end = 95.0
	player = body.get_meta("anim") if body.has_meta("anim") else null
	skeleton = body.find_children("*", "Skeleton3D", true, false).front()
	LOCO.install(player, skeleton)
	for i in skeleton.get_bone_count():
		_i[skeleton.get_bone_name(i)] = i
		_rest[skeleton.get_bone_name(i)] = skeleton.get_bone_global_rest(i)
	k = _rest.hips.origin.y / ADULT_HIP
	sign_y = _rest.head.origin.y + .62 * maxf(k, .8)
	_up = _arm(1.0, Vector3(.53, 1.50, -.16), Vector3(.75, 1, -.15))      # out to the side, clear of hats and faces
	_hold = _arm(-1.0, Vector3(-.17, 1.10, -.36), Vector3(.1, .25, -1))
	_seated = Seated.new()
	_seated.who = self
	_seated.influence = 0.0
	_seated.active = false
	skeleton.add_child(_seated)
	skeleton.skeleton_updated.connect(_carry_things)
	if player and player.has_animation("sit"):      # how low the hips come: a child seat is somewhere else for everybody
		player.play("sit")
		player.advance(0.0)
		_seat_drop = skeleton.get_bone_global_pose(_i.hips).origin.y
		player.stop()
	play("idle")

func _arm(side: float, at: Vector3, toward: Vector3) -> Arm:
	var a := Arm.new()
	a.who = self; a.side = side; a.at = at; a.toward = toward
	a.influence = 0.0
	a.active = false
	skeleton.add_child(a)
	return a

# --- where they are --------------------------------------------------------------------------------------
func flat() -> Vector2:
	return Vector2(global_position.x, global_position.z)

func put(at: Vector2, yaw: float):
	_pos = at
	_yaw = yaw
	global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, site.height(at), at.y))

func walk(path: PackedVector2Array, fast := 1.0):
	_path = path
	_leg = 0
	_pos = flat()
	_walk_v = WALK * fast * lerpf(.8, 1.0, k)
	doing = Doing.WALKING if not path.is_empty() else Doing.STANDING
var _walk_v := WALK

func mount(with: Node3D):
	bike = with

# In the saddle from the start: riding in from upstream.
func ride_in(with: Node3D, path: PackedVector2Array):
	mount(with)
	_path = path
	_leg = 1
	_pos = path[0]
	var d := path[0].direction_to(path[1])
	_yaw = atan2(-d.x, -d.y)
	speed = CRUISE
	_seated.active = true
	_seated.influence = 1.0
	doing = Doing.RIDING
	_roll(0.0, 0.0)

func ride_away(path: PackedVector2Array):
	_path = path
	_leg = 1
	_pos = Vector2(bike.global_position.x, bike.global_position.z)
	_yaw = bike.global_rotation.y
	speed = 0.0
	doing = Doing.RIDING

func step_off(side: float):
	doing = Doing.STEPPING_OFF
	_step_t = 0.0
	_side = side
	_from = global_transform
	bike.stand = 1.0
	bike.leaning = 0.0

func step_on(with: Node3D):
	mount(with)
	doing = Doing.STEPPING_ON
	_step_t = 0.0
	_from = global_transform
	_seated.active = true
	_crank = PI * .5
	_planted = 1.0
	bike.stand = 0.0

func carried_by(who: Node3D):
	who.passenger = self
	doing = Doing.CARRIED
	play("sit")

# A child climbs into the seat behind, or down beside the bike.
func seat_on(with: Node3D) -> Transform3D:
	return with.tilt.global_transform.orthonormalized() * Transform3D(Basis(), Vector3(0, .955 + .075 * k - _seat_drop, .60))

func climb(from: Transform3D, to: Transform3D, u: float):
	var at := from.interpolate_with(to, smoothstep(0.0, 1.0, u))
	at.origin.y += sin(u * PI) * .22
	global_transform = at

func stand_here():
	_pos = flat()
	_yaw = global_rotation.y
	doing = Doing.STANDING
	play("idle")

func is_riding() -> bool:
	return doing in [Doing.RIDING, Doing.STEPPING_ON, Doing.STEPPING_OFF]

func arrived() -> bool:
	return doing == Doing.STANDING

# --- every frame ------------------------------------------------------------------------------------------
func tick(dt: float):
	_clock += dt
	match doing:
		Doing.WALKING: _walk_tick(dt)
		Doing.RIDING: _ride_tick(dt)
		Doing.STEPPING_OFF, Doing.STEPPING_ON: _step_tick(dt)
		Doing.STANDING: _stand_tick(dt)
	_ease(_up, 1.0 if is_instance_valid(half) else 0.0, dt)
	_ease(_hold, 1.0 if is_instance_valid(thing) and not is_riding() else 0.0, dt)

func _ease(arm: Arm, to: float, dt: float):
	arm.influence = move_toward(arm.influence, to, dt * 3.4)
	arm.active = arm.influence > .001

func _stand_tick(dt: float):
	if look_at_point.is_finite():
		var to := look_at_point - global_position
		if Vector2(to.x, to.z).length() > .2: _yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), 1.0 - exp(-6.0 * dt))
	global_rotation = Vector3(0, _yaw, 0)
	if _clock > _clip_until: play("idle")

func _walk_tick(dt: float):
	var goal := _path[_leg]
	var to := goal - _pos
	if to.length() < maxf(.12, _walk_v * dt * 1.5):
		_leg += 1
		if _leg >= _path.size():
			doing = Doing.STANDING
			speed = 0.0
			return
		return
	speed = move_toward(speed, _walk_v, dt * 5.0)
	var want := atan2(-to.x, -to.y)
	_yaw = lerp_angle(_yaw, want, 1.0 - exp(-7.0 * dt))
	_pos += Vector2(-sin(_yaw), -cos(_yaw)).lerp(to.normalized(), .6).normalized() * minf(speed * dt, to.length())
	global_transform = Transform3D(Basis(Vector3.UP, _yaw), Vector3(_pos.x, site.height(_pos), _pos.y))
	_gait(speed, dt)

func _gait(v: float, dt: float):
	_gait_v = lerpf(_gait_v, v, 1.0 - exp(-8.0 * dt))
	var jog := _gait_v > JOG_FROM * lerpf(.6, 1.0, k)
	var clip := "motion/run" if jog else "motion/walk"
	if player.current_animation != clip: player.play(clip, .22)
	player.speed_scale = clampf(LOCO.cadence(skeleton, clip.trim_prefix("motion/"), _gait_v), .5, 2.3)

# A gentle rider: looks a little way ahead along the path, slows for bends and rolls to a stop at its end.
func _ride_tick(dt: float):
	var left := 0.0
	if _leg < _path.size():
		left = _pos.distance_to(_path[_leg])
		for i in range(_leg, _path.size() - 1): left += _path[i].distance_to(_path[i + 1])
	while _leg < _path.size() - 1 and _pos.distance_to(_path[_leg]) < 1.1 + speed * .28: _leg += 1
	var ahead := _pos.direction_to(_path[mini(_leg, _path.size() - 1)])
	var off := wrapf(atan2(-ahead.x, -ahead.y) - _yaw, -PI, PI) if left > .5 else 0.0
	var bend := clampf(1.0 - absf(off) * .75, .3, 1.0)
	speed = move_toward(speed, minf(CRUISE * bend, sqrt(2.0 * BRAKE * maxf(0.0, left - .05))), dt * 4.0)
	var rate := clampf(off * 3.0, -1.9, 1.9) * clampf(speed / 1.6, .0, 1.0)
	_yaw = wrapf(_yaw + rate * dt, -PI, PI)
	var moved := speed * dt
	_pos += Vector2(-sin(_yaw), -cos(_yaw)) * moved
	bike.leaning = lerpf(bike.leaning, clampf(rate * speed * .035, -.2, .2), 1.0 - exp(-6.0 * dt))
	_planted = move_toward(_planted, 1.0 if speed < .35 and left < .6 else 0.0, dt * 3.6)
	_roll(moved, clampf(rate * .42, -.5, .5))
	bike.settle(dt)
	if left < .12 or (speed < .06 and left < .4): 
		speed = 0.0
		doing = Doing.STANDING if _seated.influence < .5 else Doing.RIDING
		_done_riding = true
var _done_riding := false

func parked_up() -> bool:        # the ride is over and a foot is down
	return _done_riding and _planted > .9

func _roll(moved: float, turn: float):
	_crank = fposmod(_crank + minf(.14, moved * .79 / bike.size), TAU)
	bike.place(_pos, _yaw, site)
	bike.roll(moved, turn, _crank)
	global_transform = Transform3D(bike.global_basis.orthonormalized(), bike.global_position)
	if is_instance_valid(passenger): passenger.sit_behind(bike)

func sit_behind(with: Node3D):      # hips on the cushion of child_seat.res
	global_transform = seat_on(with)

func _step_tick(dt: float):
	_step_t = minf(1.0, _step_t + dt / STEP_S)
	var u := smoothstep(0.0, 1.0, _step_t)
	var on := doing == Doing.STEPPING_ON
	_seated.influence = u if on else 1.0 - u
	bike.settle(dt)
	var saddle: Transform3D = Transform3D(bike.global_basis.orthonormalized(), bike.global_position)
	var beside := _beside()
	var a := _from if on else saddle
	var b := saddle if on else beside
	var at := a.interpolate_with(b, u)
	at.origin.y += sin(u * PI) * .12
	global_transform = at
	if _step_t < 1.0: return
	if on:
		doing = Doing.RIDING
		_done_riding = false
	else:
		_seated.active = false
		_done_riding = false
		_pos = flat()
		_yaw = global_rotation.y
		doing = Doing.STANDING
		play("idle")

func _beside() -> Transform3D:
	var at: Vector3 = bike.global_position + bike.global_basis.x * _side * .74 * maxf(bike.size, .8) + bike.global_basis.z * .12
	return Transform3D(Basis(Vector3.UP, bike.global_rotation.y), Vector3(at.x, site.height(Vector2(at.x, at.z)), at.z))

func play(clip: String, seconds := 0.0):
	if player == null or not player.has_animation(clip): return
	if seconds > 0.0: _clip_until = _clock + seconds
	if player.current_animation == clip: return
	player.play(clip, .25)
	player.speed_scale = 1.0

# --- the limbs --------------------------------------------------------------------------------------------
func sit_on_bike(sk: Skeleton3D):
	if not is_instance_valid(bike): return
	var local := sk.global_transform.affine_inverse()
	var mount: Transform3D = local * bike.tilt.global_transform
	var effort := smoothstep(.5, 4.0, speed)
	var pitch := -.60 + .20 * _planted - .07 * effort + sin(_clock * 2.0) * .009
	sk.set_bone_pose_rotation(_i.hips, sk.get_bone_rest(_i.hips).basis.get_rotation_quaternion())
	sk.set_bone_pose_position(_i.hips, mount * Vector3(0.0, 1.025 - .047 * _planted, .157 - .10 * _planted))
	sk.set_bone_pose_rotation(_i.spine, Quaternion(Vector3.RIGHT, pitch))
	sk.set_bone_pose_rotation(_i.neck, Quaternion(Vector3.RIGHT, -pitch * .5))
	sk.set_bone_pose_rotation(_i.head, Quaternion(Vector3.RIGHT, -pitch * .4))
	for side in ["L", "R"]:
		var s := 1.0 if side == "L" else -1.0
		var palm: Vector3 = local * bike.grip(s)
		var direction := mount.basis * FIT.PALM_DIRECTION.normalized()
		FIT.chain(sk, _i, _rest, ["upper_arm." + side, "forearm." + side, "hand." + side], palm - direction * FIT.PALM_LENGTH,
			Vector3.BACK + Vector3.RIGHT * s * .34, direction)
		var ankle: Vector3 = local * bike.pedal_at(s) - mount.basis * FIT.SOLE
		if s == _foot_side() and _planted > 0.0:
			ankle = ankle.lerp(mount * Vector3(.326 * s, .162, .1), _planted)
			ankle.y += sin(_planted * PI) * .065
		FIT.chain(sk, _i, _rest, ["thigh." + side, "shin." + side, "foot." + side], ankle, Vector3.FORWARD, Vector3.ZERO)

func _foot_side() -> float:
	return -1.0 if _side > 0.0 else 1.0     # the foot goes down on the side they get off

func hold_arm(sk: Skeleton3D, s: float, at: Vector3, toward: Vector3):
	var side := "L" if s > 0.0 else "R"
	var sway := Vector3(sin(_clock * 1.9) * .025, sin(_clock * 3.1) * .014, 0) if s > 0.0 else Vector3.ZERO
	FIT.chain(sk, _i, _rest, ["upper_arm." + side, "forearm." + side, "hand." + side], (at + sway) * k, Vector3(s * .8, -.35, .3), toward)

# --- what they hold -----------------------------------------------------------------------------------------
func give_half(which: int):
	drop_half()
	half = MeshInstance3D.new()
	half.mesh = preload("res://content/valet/art/ribbon_strip.res")
	half.top_level = true
	half.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(half)
	RULES.dye(half, which)

func drop_half():
	if is_instance_valid(half): half.queue_free()
	half = null

func bring(piece: String):
	if is_instance_valid(thing): thing.queue_free()
	thing = null
	if piece == "": return
	var m := MeshInstance3D.new()
	m.name = "Brought"
	m.mesh = load(ART + piece + ".res")
	m.top_level = true
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(m)
	thing = m

func _hand(sk: Skeleton3D, side: String) -> Vector3:
	var h := sk.get_bone_global_pose(_i["hand." + side])
	return sk.get_global_transform_interpolated() * (h.origin + h.basis.y.normalized() * .07 * k)

# After the arms are solved: the ribbon hangs from one hand, the balloon stands on the other, both upright.
func _carry_things():
	if not is_instance_valid(half) and not is_instance_valid(thing): return
	var upright := Basis(Vector3.UP, get_global_transform_interpolated().basis.get_euler().y)
	if is_instance_valid(half): half.global_transform = Transform3D(upright.scaled(Vector3.ONE * lerpf(1.0, 1.3, k)), _hand(skeleton, "L"))
	if is_instance_valid(thing): thing.global_transform = Transform3D(upright.scaled(Vector3.ONE * lerpf(.8, 1.0, k)), _hand(skeleton, "R"))
