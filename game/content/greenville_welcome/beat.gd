extends RefCounted
# Shared plumbing for one Greenville Welcome beat: its runtime props, its saved progress (inside the
# active quest, so a reload resumes it), the delegates (borrowed from content/delegates.gd, which
# builds and moves them), extra people built one per tick so staging never hitches, and small helpers.
# Subclasses implement begin(), tick(), marks(), instruction(), use(), prompt() and end().
const RULES = preload("res://content/greenville_welcome/rules.gd")
const PROPS = preload("res://content/greenville_welcome/props.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
var mission: Node3D
var step: Dictionary
var root: Node3D
var saved: Dictionary
var group: Array = []      # the delegates' nodes while this beat directs them
var _pending: Array = []   # [{row, at: Vector3, yaw, done: Callable, clip}]

func setup(owner: Node3D, sp: Dictionary):
	mission = owner; step = sp
	root = Node3D.new(); root.name = "Beat_" + str(sp.get("task", "")); mission.add_child(root)
	saved = mission.progress_state()
	if not saved.has("seconds"): saved.seconds = 0.0
	begin()

func begin(): pass
func tick(_dt: float): pass
func marks() -> Array: return []
func instruction() -> String: return str(step.get("label", ""))
func use(_p: Node3D) -> bool: return false
func prompt() -> String: return ""
func on_blocked(_blocked: bool): pass
func end(): pass

func teardown():
	end()
	release_group()
	if is_instance_valid(root): root.queue_free()
	root = null

# --- the delegates ----------------------------------------------------------------------------
func take_group(at: Vector3, face: Vector3) -> Array:
	var d: Node = mission.delegates()
	if d == null: return []
	group = d.direct(self, at, face)
	return group

func release_group():
	var d: Node = mission.delegates()
	if d and d.director == self: d.undirect()
	group = []

func walk(a: Node3D, goal: Vector3, speed: float, dt: float) -> bool:
	var d: Node = mission.delegates()
	return d.walk_toward(a, goal, speed, dt) if d else true

func face(a: Node3D, toward: Vector3, dt: float):
	var d: Node = mission.delegates()
	if d: d.face_toward(a, toward, dt)

func clip(a: Node3D, name_: String):
	var d: Node = mission.delegates()
	if d: d.play(a, name_)

func footing(at: Vector3) -> Vector3:
	var d: Node = mission.delegates()
	return d.footing(at) if d else at

# --- extra people (the busker, the vendor, Shannon's stand-in) -------------------------------------
func pump_people():
	if _pending.is_empty(): return
	var entry: Dictionary = _pending.pop_front()
	var node := Node3D.new(); node.name = str(entry.row.id)
	var body: Node3D = mission.content.npc_body(entry.row)
	node.add_child(body)
	var lod = body.get_meta("lod1", null)
	if lod is Node3D: node.add_child(lod); body.remove_meta("lod1")
	root.add_child(node)
	node.global_position = entry.at
	node.rotation.y = float(entry.yaw)
	mission.content._clip(node, str(entry.get("clip", "idle")))
	if entry.has("done"): entry.done.call(node)

func person(row: Dictionary, at: Vector3, yaw: float, done := Callable(), clip_ := "idle"):
	var entry := {"row": row, "at": at, "yaw": yaw, "clip": clip_}
	if done.is_valid(): entry.done = done
	_pending.append(entry)

# --- helpers ------------------------------------------------------------------------------------
func rider() -> Node3D:
	return mission.rider()

func rider_xz() -> Vector2:
	var at: Vector3 = rider().global_position
	return Vector2(at.x, at.z)

func ground(xz: Vector2) -> Vector3:
	return mission.ground(xz)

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

func facing_yaw(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return atan2(-d.x, -d.y)

func say(text: String, seconds := 4.0, speaker := "Delegate"):
	mission.hud.say(speaker, text, seconds)

func save_now():
	mission.content.commit("")

# The camera the player sees (the follow camera, or the beat's own).
func view() -> Camera3D:
	var c: Camera3D = mission.get_viewport().get_camera_3d()
	if c == null and rider().get("cam") is Camera3D: c = rider().cam
	return c

# Where the player is looking: the view camera's position and forward, else the rider's own facing.
func look() -> Array:
	var c := view()
	if c and c.is_inside_tree(): return [c.global_position, -c.global_basis.z]
	return [rider().global_position + Vector3.UP * 1.6, -rider().global_basis.z]
