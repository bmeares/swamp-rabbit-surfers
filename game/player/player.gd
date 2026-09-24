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
}
const RIDER = "res://assets/models/rider/rider.glb"
const VEHICLE = "res://assets/models/vehicles/%s.glb"
const WHEEL_R = {"wheel_front": 0.34, "wheel_rear": 0.34, "wheel_L": 0.30, "wheel_R": 0.30}  # radius m (Codex)
const GRAVITY = 9.8

var mode := "walk":
	set(v):
		mode = v
		if is_inside_tree():
			_build_visual()
var speed := 0.0            # synced so remote riders animate
var throttle := 0.0         # synced: pedal vs coast
var allowed: Array = ["walk"]  # set by main from the save; debug builds may cycle everything
var cam: Camera3D
var visual: Node3D
var rider_anim: AnimationPlayer
var rider_skel: Skeleton3D
var veh_skel: Skeleton3D
var wheel_angle := 0.0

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
	for p in [".:position", ".:rotation", ".:mode", ".:speed", ".:throttle"]:
		cfg.add_property(p)
		cfg.property_set_replication_mode(p, SceneReplicationConfig.REPLICATION_MODE_ALWAYS if p != ".:mode" else SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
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
	var rider: Node3D
	if ResourceLoader.exists(RIDER):
		rider = load(RIDER).instantiate()
		rider_anim = rider.find_children("*", "AnimationPlayer", true, false).front() if rider.find_children("*", "AnimationPlayer", true, false) else null
		var sk := rider.find_children("*", "Skeleton3D", true, false)
		rider_skel = sk.front() if sk else null
		if rider_anim:
			for a in rider_anim.get_animation_list():
				rider_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR  # glTF has no loop flag
	else:
		rider = MeshInstance3D.new()
		rider.mesh = CapsuleMesh.new()
		rider.position.y = 0.9
	rider.position += MODES[mode].offset
	visual.add_child(rider)
	var vpath := VEHICLE % mode
	if mode != "walk" and ResourceLoader.exists(vpath):
		var veh: Node3D = load(vpath).instantiate()
		var sk := veh.find_children("*", "Skeleton3D", true, false)
		veh_skel = sk.front() if sk else null
		visual.add_child(veh)

func _physics_process(dt):
	if is_multiplayer_authority():
		_drive(dt)
	_animate(dt)

func _drive(dt):
	var m: Dictionary = MODES[mode]
	if Input.is_action_just_pressed("cycle_mode"):
		var pool: Array = MODES.keys() if OS.is_debug_build() else allowed  # ponytail: debug cycles all modes for testing
		mode = pool[(pool.find(mode) + 1) % pool.size()]
	throttle = Input.get_axis("move_back", "move_forward")
	var steer := Input.get_axis("move_right", "move_left")
	var target: float = throttle * m.speed * (1.0 if throttle >= 0 else 0.3)
	speed = move_toward(speed, target, m.accel * dt * (2.0 if absf(target) < absf(speed) else 1.0))
	rotation.y += deg_to_rad(m.turn) * steer * dt * (1.0 if mode == "walk" else clampf(absf(speed) / 2.0, 0.0, 1.0))
	velocity = -transform.basis.z * speed + Vector3.UP * (velocity.y - GRAVITY * dt)
	move_and_slide()
	if is_on_floor():
		velocity.y = 0
	if cam:
		var want := global_position + transform.basis * Vector3(0, 3.0, 7.0)
		cam.global_position = cam.global_position.lerp(want, clampf(dt * 5.0, 0, 1))
		cam.look_at(global_position + Vector3.UP * 1.2)

func _animate(dt):
	var anims: Array = MODES[mode].anims
	var slow: bool = speed < 3.5 if mode == "walk" else throttle > 0.1
	var clip: String = anims[2] if absf(speed) < 0.3 else (anims[0] if slow else anims[1])
	if rider_anim and rider_anim.has_animation(clip) and rider_anim.current_animation != clip:
		rider_anim.play(clip, 0.2)
	if veh_skel == null:
		return
	wheel_angle += speed * dt
	for b in WHEEL_R:  # axle is bone-local Y (skeleton X at rest), per Codex
		var i := veh_skel.find_bone(b)
		if i >= 0:
			veh_skel.set_bone_pose_rotation(i, veh_skel.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -wheel_angle / WHEEL_R[b]))
	var c := veh_skel.find_bone("crank")
	if c >= 0:
		var pedaling := rider_anim != null and rider_anim.current_animation == "pedal"
		var phase := TAU * rider_anim.current_animation_position if pedaling else PI / 2  # 1 s pedal clip; hold PI/2 coasting
		veh_skel.set_bone_pose_rotation(c, veh_skel.get_bone_rest(c).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -phase))
	if mode == "skates" and rider_skel:  # boots follow the rider's feet (Codex note)
		for f in ["foot.L", "foot.R"]:
			var vi := veh_skel.find_bone(f)
			var ri := rider_skel.find_bone(f)
			if vi >= 0 and ri >= 0:
				veh_skel.set_bone_global_pose(vi, veh_skel.global_transform.affine_inverse() * rider_skel.global_transform * rider_skel.get_bone_global_pose(ri))
