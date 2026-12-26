extends RefCounted
# Shared plumbing for one Trail Network task: its runtime props, its saved
# progress and the clock that times it. Subclasses implement tick(), marks(),
# instruction() and progress(); none of them changes static world geometry.
const RULES = preload("res://content/trail_network/rules.gd")
const ROUTES = preload("res://content/trail_network/routes.gd")
const PROPS = preload("res://content/trail_network/props.gd")
const HELPERS = preload("res://content/story_helpers.gd")
var mission: Node3D
var step: Dictionary
var root: Node3D
var saved: Dictionary
var started_ms := 0

func setup(owner: Node3D, sp: Dictionary):
	mission = owner; step = sp
	root = Node3D.new(); root.name = "Task_" + str(sp.get("task", "")); mission.add_child(root)
	saved = mission.progress_state()
	started_ms = Time.get_ticks_msec()
	if not saved.has("seconds"): saved.seconds = 0.0
	begin()

func begin(): pass
func tick(_dt: float): pass
func marks() -> Array: return []
func instruction() -> String: return str(step.get("label", ""))
func progress() -> Dictionary: return {"visible": false}

func teardown():
	end()
	if is_instance_valid(root):
		# Dashes still scheduled this frame hold a Callable to this task.
		root.process_mode = Node.PROCESS_MODE_DISABLED
		root.queue_free()
	root = null

func end(): pass

# The task is done, but whoever took part does not vanish before her eyes: this runs until it says false.
func afterglow(_dt: float) -> bool: return false

func clock(dt: float):
	saved.seconds = float(saved.seconds) + dt

func rider() -> Node3D:
	return mission.rider()

func friends() -> Array:
	return HELPERS.friends(mission.content.main)

func credit(p: Node3D, words: String):
	HELPERS.credit(mission.content.main, p, RULES.QUEST, words)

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

# The rider's heading on the ground: velocity when moving, the body's facing otherwise.
func heading() -> Vector2:
	var v: Vector3 = rider().velocity
	if Vector2(v.x, v.z).length() > .8: return Vector2(v.x, v.z).normalized()
	var f: Vector3 = -rider().global_basis.z
	return Vector2(f.x, f.z).normalized() if Vector2(f.x, f.z).length() > .01 else Vector2(0, -1)

func on_wheels() -> bool:
	return str(rider().mode) not in ["walk", "plane", "jetpack"]

func flying() -> bool:
	return str(rider().mode) in ["plane", "jetpack"]

func save_now():
	mission.content.commit("")
