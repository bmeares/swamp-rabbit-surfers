extends RefCounted
# Shared plumbing for one job of Knox's finale (b93): its runtime props, its saved progress, the machine camera
# (the wrecking ball, the dozer, the excavator and the tower crane park the rider in the cab and take the view), the
# input helpers every machine reads (movement actions, Use, Jump: keyboard, gamepad and the touch stick and buttons
# all press them) and small presentation helpers. Subclasses implement begin(), tick(), marks(), instruction(),
# readout() and end(); a machine job also sets `machine := true`.
const RULES = preload("res://district/jobs/rules.gd")
const PROPS = preload("res://district/jobs/props.gd")
const KIT = preload("res://district/district_kit.gd")
var finale: Node3D
var district: Node
var job := ""
var task := ""
var level := 0
var root: Node3D
var saved: Dictionary
var state: Dictionary            # the district state this job builds on (the save's, or a replay's scratch copy)
var machine := false
var cam: Camera3D
var work_light: OmniLight3D
var elapsed := 0.0
var finished := false
var _cam_target := Vector3.INF
var _cam_pos := Vector3.INF
var _rider_was_visible := true

func setup(owner: Node3D, job_id: String, task_id: String, progress: Dictionary, s: Dictionary):
	finale = owner; district = owner.district(); job = job_id; task = task_id
	saved = progress; state = s
	level = finale.level()
	root = Node3D.new(); root.name = "Job_" + job; finale.add_child(root)
	if not saved.has("seconds"): saved.seconds = 0.0
	if machine: _enter_machine()
	begin()

func begin(): pass
func tick(_dt: float): pass
func marks() -> Array: return []
func instruction() -> String: return ""
func readout() -> String: return ""
func on_blocked(_blocked: bool): pass
func end(): pass

func teardown():
	end()
	if machine: _leave_machine()
	if is_instance_valid(root): root.queue_free()
	root = null

func clock(dt: float):
	elapsed += dt
	saved.seconds = float(saved.seconds) + dt

# The job is finished: the coordinator keeps the result and moves on.
func done(result := {}):
	if finished: return
	finished = true
	result.seconds = snappedf(float(saved.seconds), .1)
	finale.job_done(self, result)

# --- machines: the rider in the cab, the job's camera --------------------------------------------------------------
func _enter_machine():
	var p := rider()
	if p == null: return
	p.parked = true; p.velocity = Vector3.ZERO
	_rider_was_visible = p.visible
	p.visible = false
	cam = Camera3D.new(); cam.name = "FinaleCam"; cam.fov = 52.0; cam.far = 3000.0
	root.add_child(cam); cam.make_current()
	work_light = OmniLight3D.new()
	work_light.light_color = Color("ffedcf")
	work_light.omni_attenuation = .55
	root.add_child(work_light)

func _leave_machine():
	var p := rider()
	if p == null: return
	p.parked = false
	p.visible = _rider_was_visible
	var pc = p.get("cam")
	if pc is Camera3D and is_instance_valid(pc): pc.make_current()

# Ease the machine camera toward a view of `target` from `yaw` (radians, 0 looks along -Z), `dist` m back and
# `pitch` degrees down. `snap` places it at once.
func view(target: Vector3, yaw: float, dist: float, pitch: float, dt := 0.0, snap := false):
	if cam == null: return
	var p := deg_to_rad(pitch)
	var want := target + Vector3(sin(yaw) * cos(p), sin(p), cos(yaw) * cos(p)) * dist
	var k := 1.0 if snap or not _cam_pos.is_finite() else 1.0 - exp(-dt * 4.0)
	_cam_pos = want if not _cam_pos.is_finite() else _cam_pos.lerp(want, k)
	_cam_target = target if not _cam_target.is_finite() else _cam_target.lerp(target, k)
	cam.global_position = _cam_pos
	cam.look_at(_cam_target, Vector3.UP)
	# A local work lamp keeps the task readable after dark without changing the city clock.
	var env = district.main.get("env") if district.main else null
	work_light.visible = env != null and env.night > .01
	if work_light.visible:
		work_light.light_energy = 6.0 * env.night
		work_light.omni_range = maxf(50.0, dist * .91)
		work_light.global_position = _cam_target + Vector3.UP * work_light.omni_range * .38

# Screen-relative movement for a machine (x right, y up the screen), from the movement actions.
func move_input() -> Vector2:
	return Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_back", "move_forward"))

func cam_dirs() -> Array:
	var f := -cam.global_basis.z if cam else Vector3.FORWARD
	var fwd := Vector2(f.x, f.z).normalized() if Vector2(f.x, f.z).length() > .01 else Vector2(0, -1)
	return [fwd, Vector2(-fwd.y, fwd.x)]  # forward, right on the ground

func act_pressed() -> bool:
	return Input.is_action_just_pressed("use") or Input.is_action_just_pressed("jump")

# --- helpers ----------------------------------------------------------------------------------------------------------
func rider() -> Node3D:
	return finale.rider()

func rider_xz() -> Vector2:
	var at: Vector3 = rider().global_position
	return Vector2(at.x, at.z)

func gy(xz: Vector2) -> float:
	return district.gy(xz)

func ground(xz: Vector2) -> Vector3:
	return Vector3(xz.x, district.gy(xz), xz.y)

func uv(local: Vector2) -> Vector2:
	return district.to_world_uv(local)

func add(node: Node3D, xz: Vector2, yaw := 0.0) -> Node3D:
	root.add_child(node)
	node.global_position = ground(xz)
	node.rotation.y = yaw
	return node

func mark(xz: Vector2, label: String, near_action: String) -> Dictionary:
	return {"position": ground(xz), "label": label, "near_action": near_action}

func flat_speed() -> float:
	var v: Vector3 = rider().velocity
	return Vector2(v.x, v.z).length()

func on_ground_ride() -> bool:
	return str(rider().mode) not in ["plane", "jetpack"]

func say(speaker: String, text: String, seconds := 3.6):
	finale.hud.say(speaker, text, seconds)

func sound(event: String, at = null, db := 0.0, pitch := 1.0):
	finale.sound(event, at, db, pitch)

func pop(at: Vector3, word: String, color: Color, size := 1.0):
	finale.pop(at, word, color, size)

func dust(at: Vector3, amount := 30, size := 3.0):
	var d := KIT.dust(amount, size)
	root.add_child(d); d.global_position = at; d.emitting = true
	finale.get_tree().create_timer(2.5).timeout.connect(d.queue_free)

func view_item(id: String) -> Node3D:
	var n = district.view.items.get(id) if district.view else null
	return n if n is Node3D and is_instance_valid(n) else null

func commit():
	finale.commit_district(state)
