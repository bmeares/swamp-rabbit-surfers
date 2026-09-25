# Third-person rider. Built in code so the MultiplayerSpawner can create it from a peer id.
# Loads Codex's glbs from docs/ASSET_SPEC.md paths when present, else a capsule placeholder.
extends CharacterBody3D

# speed m/s, accel m/s^2, turn deg/s, rider offset on the vehicle,
# anims [walk|pedal (throttle held), run|coast, idle]
# trishaw accel 1.8: release braking is 2x accel = 3.6 m/s^2, under the ride's 4 m/s^2 "hard event" line
const MODES = {
	"walk":    {"speed": 5.0,  "accel": 14.0, "turn": 200.0, "offset": Vector3.ZERO,             "anims": ["walk", "run", "idle"]},
	"bike":    {"speed": 9.0,  "accel": 4.0,  "turn": 110.0, "offset": Vector3.ZERO,             "anims": ["pedal", "coast", "idle"]},
	"ebike":   {"speed": 13.0, "accel": 6.0,  "turn": 100.0, "offset": Vector3.ZERO,             "anims": ["pedal", "coast", "idle"]},
	"skates":  {"speed": 7.0,  "accel": 5.0,  "turn": 150.0, "offset": Vector3(0, 0.08, 0),      "anims": ["skate", "skate", "idle"]},
	"trishaw": {"speed": 6.0,  "accel": 1.8,  "turn": 70.0,  "offset": Vector3(0, 0, 0.22),      "anims": ["pedal", "coast", "idle"]},
	"jetpack": {"speed": 7.0,  "accel": 10.0, "turn": 180.0, "offset": Vector3.ZERO,             "anims": ["walk", "run", "idle"]},
	"plane":   {"speed": 70.0, "accel": 6.0,  "turn": 0.0,   "offset": Vector3.ZERO,             "anims": ["sit", "sit", "sit"]},
}
const SPRINT = 1.8          # x walk speed while stamina lasts
const STAMINA_DRAIN = 1.0 / 6.0   # per s sprinting (6 s from full)
const STAMINA_REGEN = 0.25
const JUMP_H = 1.2          # m on foot; wheels get a bunny hop
const HOP_H = 0.35
const JET_ACCEL = 15.0      # m/s^2 up while thrusting (gravity 9.8), plus forward push
const JET_FWD = 6.0
const JET_BURN = 0.2        # fuel per s (5 s from full), refuel 0.5 / s on the ground
const JET_REFUEL = 0.5
# Arcade plane: throttle 0..1 -> airspeed up to MODES.plane.speed; lift proportional to speed reaches
# gravity at LIFT_V (no stall: slow = sink, never spin). Touchdown faster than LAND_VY down = crash.
const LIFT_V = 30.0
const LAND_VY = 3.0
const PITCH_RATE = 40.0     # deg/s
const ROLL_RATE = 80.0
const YAW_RATE = 25.0
const PLANE_MESH = "res://assets/v2/vehicles/airplane.glb"
signal crashed  # plane touchdown too hard; main respawns at KGMU
const RIDER = "res://assets/v2/rider/rider_%s.glb"      # Codex v2 outfits; v1 rider as fallback
const RIDER_V1 = "res://assets/models/rider/rider.glb"
const OUTFITS = ["casual", "cycling", "furman"]
const VEHICLE = "res://assets/v2/vehicles/%s.glb"
const VEHICLE_V1 = "res://assets/models/vehicles/%s.glb"
const CLIPS = ["idle", "walk", "run", "sprint", "jump", "pedal", "coast", "skate", "fly", "sit", "lie"]
const JETPACK_ROOT = Vector3(0, 1.12, 0.20)  # Codex: jetpack root in rider rest space, behind the torso
const WHEEL_R = {"wheel_front": 0.34, "wheel_rear": 0.34, "wheel_L": 0.30, "wheel_R": 0.30}  # radius m (Codex)
const GRAVITY = 9.8
const SEAT_HIP = 0.58       # rider sit clip: pelvis above the rider root (Codex, as the plane seat)
static var _trishaw_seat = null

# Codex trishaw.glb `seat` empty (0111): passenger pelvis centred over the cushion, trishaw-local metres.
static func trishaw_seat() -> Vector3:
	if _trishaw_seat == null:
		_trishaw_seat = Vector3(0, 0.64, -0.79)
		if ResourceLoader.exists(VEHICLE % "trishaw"):
			var v: Node3D = load(VEHICLE % "trishaw").instantiate()
			var s: Node3D = v.find_child("seat", true, false)
			if s: _trishaw_seat = s.position
			v.free()
	return _trishaw_seat

var mode := "walk":
	set(v):
		mode = v
		if is_node_ready():  # before _ready (a replicated spawn sets it on entering the tree) _ready builds it
			_build_visual()
var outfit := "casual":
	set(v):
		if v != outfit and v in OUTFITS:
			outfit = v
			if is_node_ready():
				_build_visual()
var hold_clip := ""          # activity pose (sit / lie) overriding locomotion; "" = none
var speed_mult := 1.0        # restaurant speed buff
var regen_mult := 1.0        # restaurant stamina buff
var speed := 0.0            # synced so remote riders animate
var throttle := 0.0         # synced: pedal vs coast
var allowed: Array = ["walk"]  # set by main from the save; debug builds may cycle everything
var cam: Camera3D
var visual: Node3D
var rider_anim: AnimationPlayer
var rider_skel: Skeleton3D
var veh_skel: Skeleton3D
var veh_skel1: Skeleton3D   # Codex vehicle LOD1 (beyond 40 m, remote riders): same bones, own indices (0114)
var _yaw_last := 0.0
var _bar := 0.0             # handlebar steer angle, rad
var rider_lod1: Node3D
var wheel_angle := 0.0
var stamina := 1.0
var fuel := 1.0
var sprinting := false
var thr := 0.0              # plane throttle 0..1
var sink := 0.0             # plane: m/s down from missing lift
var gear_down := true
var airborne := false       # plane left the ground since the last touchdown
var last_vy := 0.0
var landings := 0
var crashes := 0
var plane_skel: Skeleton3D

func _init():
	var col := CollisionShape3D.new()
	col.shape = CapsuleShape3D.new()
	col.shape.radius = 0.35
	col.shape.height = 1.8
	col.position.y = 0.9
	add_child(col)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	var cfg := SceneReplicationConfig.new()
	for p in [".:position", ".:rotation", ".:mode", ".:speed", ".:throttle", ".:outfit", ".:hold_clip"]:
		cfg.add_property(p)
		cfg.property_set_replication_mode(p, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE if p in [".:mode", ".:outfit"] else SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	sync.replication_config = cfg
	add_child(sync)

func _enter_tree():
	set_multiplayer_authority(name.to_int())  # ponytail: client-authoritative movement (DESIGN.md)

func _ready():
	_build_visual()
	if is_multiplayer_authority() or multiplayer.is_server():
		add_to_group("collide_focus")  # world streams tile colliders around these
	if is_multiplayer_authority() and not DisplayServer.get_name() == "headless":
		cam = Camera3D.new()
		cam.top_level = true
		cam.far = 3000
		add_child(cam)

func _build_visual():
	if visual:
		visual.free()
	visual = Node3D.new()
	add_child(visual)
	rider_anim = null
	rider_skel = null
	veh_skel = null
	veh_skel1 = null
	var rider: Node3D
	if mode == "plane":  # rider hidden inside the plane until Codex's airplane.glb has a seat
		_build_plane()
		return
	var rpath: String = RIDER % outfit if ResourceLoader.exists(RIDER % outfit) else RIDER_V1
	if ResourceLoader.exists(rpath):
		rider = load(rpath).instantiate()
		rider_anim = rider.find_children("*", "AnimationPlayer", true, false).front() if rider.find_children("*", "AnimationPlayer", true, false) else null
		var sk := rider.find_children("*", "Skeleton3D", true, false)
		rider_skel = sk.front() if sk else null
		if rider_anim:
			for a in rider_anim.get_animation_list():  # glTF has no loop flag; jump plays once (Codex)
				rider_anim.get_animation(a).loop_mode = Animation.LOOP_NONE if a == "jump" else Animation.LOOP_LINEAR
	else:
		rider = MeshInstance3D.new()
		rider.mesh = CapsuleMesh.new()
		rider.position.y = 0.9
	rider.position += MODES[mode].offset
	visual.add_child(rider)
	rider_lod1 = null
	var l1: String = RIDER % (outfit + "_lod1")
	if rpath.contains("/v2/") and ResourceLoader.exists(l1):  # Codex ~7.8k-tri rider beyond 40 m
		rider_lod1 = load(l1).instantiate()
		rider_lod1.position = rider.position
		visual.add_child(rider_lod1)
		for m: MeshInstance3D in rider.find_children("*", "MeshInstance3D", true, false):
			m.visibility_range_end = 40.0
		for m: MeshInstance3D in rider_lod1.find_children("*", "MeshInstance3D", true, false):
			m.visibility_range_begin = 40.0
			m.visibility_range_end = 400.0
	var vpath: String = VEHICLE % mode if ResourceLoader.exists(VEHICLE % mode) else VEHICLE_V1 % mode
	if mode == "jetpack" and ResourceLoader.exists(vpath) and rider_skel:
		# worn on the back: BoneAttachment3D on `spine`, offset = spine rest^-1 * Codex's rest-space root
		var ba := BoneAttachment3D.new()
		ba.bone_name = "spine"
		rider_skel.add_child(ba)
		var jp: Node3D = load(vpath).instantiate()
		jp.name = "jetpack"
		# ponytail: assumes the rig and skeleton sit at the rider origin (true for Codex's v2 riders; check_rider asserts it)
		jp.transform = rider_skel.get_bone_global_rest(rider_skel.find_bone("spine")).affine_inverse() * Transform3D(Basis(), JETPACK_ROOT)
		ba.add_child(jp)
	elif mode != "walk" and ResourceLoader.exists(vpath):
		var veh: Node3D = load(vpath).instantiate()
		var sk := veh.find_children("*", "Skeleton3D", true, false)
		veh_skel = sk.front() if sk else null
		visual.add_child(veh)
		var v1: String = VEHICLE % (mode + "_lod1")
		if vpath.contains("/v2/") and ResourceLoader.exists(v1):  # Codex ~6k-tri bike / ebike beyond 40 m, like the rider
			var veh1: Node3D = load(v1).instantiate()
			visual.add_child(veh1)
			var sk1 := veh1.find_children("*", "Skeleton3D", true, false)
			veh_skel1 = sk1.front() if sk1 else null
			for m: MeshInstance3D in veh.find_children("*", "MeshInstance3D", true, false):
				m.visibility_range_end = 40.0
			for m: MeshInstance3D in veh1.find_children("*", "MeshInstance3D", true, false):
				m.visibility_range_begin = 40.0
				m.visibility_range_end = 400.0

func _build_plane():
	var pl := plane_visual()
	var sk := pl.find_children("*", "Skeleton3D", true, false)
	plane_skel = sk.front() if sk else null
	visual.add_child(pl)
	var seat: Node3D = pl.find_child("seat", true, false)
	if seat and ResourceLoader.exists(RIDER % outfit):  # Codex: seat = pilot hip target; rider root 0.58 m below
		var r: Node3D = load(RIDER % outfit).instantiate()
		r.position = seat.position + Vector3.DOWN * 0.58
		visual.add_child(r)
		rider_anim = r.find_children("*", "AnimationPlayer", true, false).front()
		rider_anim.get_animation("sit").loop_mode = Animation.LOOP_LINEAR
		rider_anim.play("sit")

# Codex's airplane.glb when present (bones per ASSET_SPEC.md), else a placeholder box plane:
# fuselage along -Z, wings on X, tail fin. Also used for the planes parked at KGMU.
static func plane_visual() -> Node3D:
	if ResourceLoader.exists(PLANE_MESH):
		return load(PLANE_MESH).instantiate()
	var root := Node3D.new()
	for part in [[Vector3(1.2, 1.2, 8), Vector3(0, 1.2, 0)], [Vector3(10, 0.15, 1.6), Vector3(0, 1.4, -0.5)],
			[Vector3(3.4, 0.12, 1.0), Vector3(0, 1.5, 3.6)], [Vector3(0.12, 1.4, 1.0), Vector3(0, 2.2, 3.6)]]:
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		m.mesh.size = part[0]
		m.position = part[1]
		root.add_child(m)
	return root

var parked := false  # hammock, bus, photo mode: no driving, animation keeps running

func _physics_process(dt):
	if is_multiplayer_authority() and not parked:
		_drive(dt)
	_animate(dt)

func _drive(dt):
	var m: Dictionary = MODES[mode]
	if mode == "plane":
		_fly(dt)
		return
	if Input.is_action_just_pressed("cycle_mode"):
		var pool: Array = (MODES.keys() if OS.is_debug_build() else allowed).filter(func(k): return k != "plane" and MODES.has(k))  # ponytail: debug cycles all modes
		mode = pool[(pool.find(mode) + 1) % pool.size()]
	throttle = Input.get_axis("move_back", "move_forward")
	var steer := Input.get_axis("move_right", "move_left")
	sprinting = mode == "walk" and Input.is_action_pressed("sprint") and throttle > 0.1 and stamina > 0.0
	stamina = clampf(stamina + (-STAMINA_DRAIN if sprinting else STAMINA_REGEN * regen_mult) * dt, 0.0, 1.0)
	var top: float = m.speed * (SPRINT if sprinting else 1.0) * speed_mult
	var target: float = throttle * top * (1.0 if throttle >= 0 else 0.3)
	speed = move_toward(speed, target, m.accel * dt * (2.0 if absf(target) < absf(speed) else 1.0))
	rotation.y += deg_to_rad(m.turn) * steer * dt * (1.0 if mode in ["walk", "jetpack"] else clampf(absf(speed) / 2.0, 0.0, 1.0))
	var vy: float = velocity.y - GRAVITY * dt
	var floor := is_on_floor()
	if floor and Input.is_action_just_pressed("jump"):
		vy = sqrt(2.0 * GRAVITY * (JUMP_H if mode in ["walk", "jetpack"] else HOP_H))
	var push := Vector3.ZERO
	if mode == "jetpack":
		if Input.is_action_pressed("jump") and fuel > 0.0 and not (floor and Input.is_action_just_pressed("jump")):
			vy += JET_ACCEL * dt
			push = -transform.basis.z * JET_FWD
			fuel = maxf(0.0, fuel - JET_BURN * dt)
		elif floor:
			fuel = minf(1.0, fuel + JET_REFUEL * dt)
	velocity = -transform.basis.z * speed + push + Vector3.UP * vy
	move_and_slide()
	if is_on_floor() and velocity.y < 0:
		velocity.y = 0
	_follow_cam(dt, Vector3(0, 3.0, 7.0))

func _follow_cam(dt: float, off: Vector3):
	if cam:
		var want := global_position + Basis(Vector3.UP, rotation.y) * off
		cam.global_position = cam.global_position.lerp(want, clampf(dt * 5.0, 0, 1))
		cam.look_at(global_position + Vector3.UP * 1.2)

# Arcade flight. Throttle W/S (RT/LT), pitch Up/Down arrows (right stick), roll A/D (left stick),
# yaw Q/E (LB/RB), gear G (B). Bank turns the plane; on the ground it taxis with roll/pitch held level.
func _fly(dt):
	var m: Dictionary = MODES.plane
	var on_ground := is_on_floor()
	thr = clampf(thr + Input.get_axis("throttle_down", "throttle_up") * 0.5 * dt, 0.0, 1.0)
	var brake := on_ground and Input.is_action_pressed("throttle_down") and thr == 0.0
	speed = move_toward(speed, thr * m.speed, (10.0 if brake else m.accel) * dt)
	var pitch_in := Input.get_axis("pitch_down", "pitch_up")
	var roll_in := Input.get_axis("move_right", "move_left")
	var yaw_in := Input.get_axis("yaw_right", "yaw_left")
	if Input.is_action_just_pressed("gear"):
		gear_down = not gear_down
	rotation.x = clampf(rotation.x + deg_to_rad(PITCH_RATE) * pitch_in * dt, deg_to_rad(-35), deg_to_rad(35))
	if on_ground:
		rotation.x = maxf(rotation.x if speed > LIFT_V * 0.8 else 0.0, 0.0)  # nose up only once fast enough to rotate
		rotation.z = move_toward(rotation.z, 0.0, dt)
		rotation.y += deg_to_rad(YAW_RATE * 1.5) * (yaw_in + roll_in) * dt * clampf(speed / 5.0, 0.0, 1.0)  # taxi steering
	else:
		rotation.z = clampf(rotation.z + deg_to_rad(ROLL_RATE) * roll_in * dt, deg_to_rad(-60), deg_to_rad(60))
		if roll_in == 0.0:
			rotation.z = move_toward(rotation.z, 0.0, 0.5 * dt)  # arcade: wings self-level
		rotation.y += (deg_to_rad(YAW_RATE) * yaw_in + sin(rotation.z) * 0.6) * dt
	var lift := clampf(speed / LIFT_V, 0.0, 1.0)
	sink = move_toward(sink, (1.0 - lift) * 15.0, GRAVITY * dt)  # no stall: slow just sinks
	var fwd := Basis.from_euler(Vector3(rotation.x, rotation.y, 0)) * Vector3.FORWARD
	velocity = fwd * speed + Vector3.DOWN * sink
	if on_ground and velocity.y < 0:
		velocity.y = -0.5  # stay glued while taxiing
	last_vy = velocity.y
	move_and_slide()
	if airborne and is_on_floor():
		airborne = false
		if last_vy < -LAND_VY or not gear_down:
			crashes += 1
			speed = 0.0
			thr = 0.0
			crashed.emit()
		else:
			landings += 1
	elif not is_on_floor() and global_position.y > floor_y + 3.0:
		airborne = true
	if is_on_floor():
		floor_y = global_position.y
	_follow_cam(dt, Vector3(0, 6.0, 18.0))

var floor_y := 0.0  # plane: height of the last ground contact, for the "airborne" test

func _animate(dt):
	var anims: Array = MODES[mode].anims
	var slow: bool = speed < 3.5 if mode in ["walk", "jetpack"] else throttle > 0.1
	var clip: String = anims[2] if absf(speed) < 0.3 else (anims[0] if slow else anims[1])
	if sprinting:
		clip = "sprint" if rider_anim and rider_anim.has_animation("sprint") else "run"
	if mode == "jetpack" and not is_on_floor():
		clip = "fly"
	elif hold_clip != "":
		clip = hold_clip
	elif not is_on_floor() and velocity.y > 0.5 and mode == "walk":
		clip = "jump"
	if mode == "plane":
		_animate_plane(dt)
		return
	if rider_anim and rider_anim.has_animation(clip) and rider_anim.current_animation != clip and not (clip == "jump" and rider_anim.assigned_animation == "jump"):
		rider_anim.play(clip, 0.2)
		var la: AnimationPlayer = rider_lod1.find_children("*", "AnimationPlayer", true, false).front() if rider_lod1 and rider_lod1.find_children("*", "AnimationPlayer", true, false) else null
		if la and la.has_animation(clip):
			la.get_animation(clip).loop_mode = rider_anim.get_animation(clip).loop_mode
			la.play(clip, 0.2)
	if veh_skel == null:
		return
	wheel_angle += speed * dt
	# handlebar: the steer angle that gives this yaw rate (1.05 m wheelbase), from the synced rotation so remote
	# riders steer too; the front wheel hangs under the handlebar bone, so it turns with it
	var yaw_rate := wrapf(rotation.y - _yaw_last, -PI, PI) / maxf(dt, 1e-4)
	_yaw_last = rotation.y
	_bar = lerpf(_bar, clampf(atan2(1.05 * yaw_rate, maxf(absf(speed), 1.0)), -0.6, 0.6), clampf(dt * 8.0, 0.0, 1.0))
	var pedaling := rider_anim != null and rider_anim.current_animation == "pedal"
	var phase := TAU * rider_anim.current_animation_position if pedaling else PI / 2  # 1 s pedal clip; hold PI/2 coasting
	for vs: Skeleton3D in [veh_skel, veh_skel1]:  # LOD0 and LOD1 bind their own bone indices
		if vs == null:
			continue
		for b in WHEEL_R:  # axle is bone-local Y (skeleton X at rest), per Codex
			var i := vs.find_bone(b)
			if i >= 0:
				vs.set_bone_pose_rotation(i, vs.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -wheel_angle / WHEEL_R[b]))
		var c := vs.find_bone("crank")
		if c >= 0:
			vs.set_bone_pose_rotation(c, vs.get_bone_rest(c).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -phase))
		var h := vs.find_bone("handlebar")
		if h >= 0 and vs.find_bone("wheel_front") >= 0 and vs.get_bone_parent(vs.find_bone("wheel_front")) == h:
			vs.set_bone_pose_rotation(h, vs.get_bone_rest(h).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, _bar))
	if mode == "skates" and rider_skel:  # boots follow the rider's feet (Codex note)
		for f in ["foot.L", "foot.R"]:
			var vi := veh_skel.find_bone(f)
			var ri := rider_skel.find_bone(f)
			if vi >= 0 and ri >= 0:
				veh_skel.set_bone_global_pose(vi, veh_skel.global_transform.affine_inverse() * rider_skel.global_transform * rider_skel.get_bone_global_pose(ri))

# airplane.glb bones (ASSET_SPEC.md): prop spins with throttle, control surfaces follow the stick,
# gear retracts. Rotation axes are bone-local X (hinges) and Y (prop), to confirm with Codex.
func _animate_plane(dt):
	if plane_skel == null:
		return
	wheel_angle += thr * 60.0 * dt
	var pose := func(b: String, q: Quaternion):
		var i := plane_skel.find_bone(b)
		if i >= 0:
			plane_skel.set_bone_pose_rotation(i, plane_skel.get_bone_rest(i).basis.get_rotation_quaternion() * q)
	pose.call("prop", Quaternion(Vector3.UP, wheel_angle))
	var roll_in := Input.get_axis("move_right", "move_left")
	pose.call("aileron_L", Quaternion(Vector3.RIGHT, 0.35 * roll_in))
	pose.call("aileron_R", Quaternion(Vector3.RIGHT, -0.35 * roll_in))
	pose.call("elevator", Quaternion(Vector3.RIGHT, 0.35 * Input.get_axis("pitch_down", "pitch_up")))
	pose.call("rudder", Quaternion(Vector3.UP, 0.35 * Input.get_axis("yaw_right", "yaw_left")))
	var flap := 0.35 if gear_down and speed < LIFT_V * 1.3 else 0.0  # flaps out for take-off / landing
	pose.call("flap_L", Quaternion(Vector3.RIGHT, flap))
	pose.call("flap_R", Quaternion(Vector3.RIGHT, flap))
	for g in ["gear_nose", "gear_L", "gear_R"]:
		pose.call(g, Quaternion(Vector3.RIGHT, 0.0 if gear_down else PI / 2))
