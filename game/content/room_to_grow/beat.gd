extends RefCounted
# Shared plumbing for one Room to Grow beat: its runtime props, its saved progress
# (inside the active quest, so a reload resumes it), people built one per tick so
# staging never hitches, and small helpers. Subclasses implement begin(), tick(),
# marks(), instruction(), progress(), use(), prompt() and end(); what is still to be seen once it is over: afterglow().
const RULES = preload("res://content/room_to_grow/rules.gd")
const PROPS = preload("res://content/room_to_grow/props.gd")
var mission: Node3D
var step: Dictionary
var root: Node3D
const GONE_M := 70.0
const ROMP_EVERY := [.5, 1.6]   # s
var saved: Dictionary
var folk: Array = []       # everybody who has come
var playful: Array = []    # the children among them: one or another cannot keep still (romp)
var _pending: Array = []   # [{row, at: Vector3, yaw, done: Callable}]
var _over := false
var _romp_t := 0.0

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
func progress() -> Dictionary: return {"visible": false}
func use(_p: Node3D) -> bool: return false
func prompt() -> String: return ""
func on_blocked(_blocked: bool): pass
func keeps_quiet() -> bool: return false   # the whole picture belongs to it: every notice waits
func end(): pass

# Passers-by keep out of the middle of it (crowd.gd takes them away 2 m before the edge; small enough that no street closes).
func keep_clear(on: bool, at := Vector2.ZERO, room := 4.6):
	var crowd := mission.get_node_or_null("/root/Crowd")
	if crowd and crowd.has_method("set_exclusion_zone"): crowd.set_exclusion_zone("room_to_grow", at, room, on)

func teardown():
	if not _over: end()
	if is_instance_valid(root): root.queue_free()
	root = null

# The part is over. The things go, the people stay where they are.
func bow_out():
	end()
	_over = true
	_pending.clear()
	for c in root.get_children():
		if c not in folk: c.queue_free()

# Until she has gone. False: nobody is left.
func afterglow(dt: float) -> bool:
	romp(dt)
	for i in range(folk.size() - 1, -1, -1):
		var node = folk[i]
		if is_instance_valid(node) and not _far(node.global_position): continue
		if is_instance_valid(node): node.queue_free()
		folk.remove_at(i)
	return not folk.is_empty()

func romp(dt: float):
	_romp_t -= dt
	if _romp_t > 0.0 or playful.is_empty(): return
	_romp_t = randf_range(ROMP_EVERY[0], ROMP_EVERY[1])
	var child = playful.pick_random()
	if is_instance_valid(child): PROPS.hop(child)

func _far(at: Vector3) -> bool:
	for p: Node3D in mission.content.main.local_riders():
		if p.global_position.distance_to(at) < GONE_M: return false
	return true

func pump_people():
	if _pending.is_empty(): return
	var entry: Dictionary = _pending.pop_front()
	var node := Node3D.new(); node.name = str(entry.row.id)
	var body: Node3D = mission.content.npc_body(entry.row)
	node.add_child(body)
	var lod = body.get_meta("lod1") if body.has_meta("lod1") else null
	if lod is Node3D: node.add_child(lod); body.remove_meta("lod1")
	root.add_child(node)
	folk.append(node)
	node.global_position = entry.at
	node.rotation.y = float(entry.yaw)
	mission.clip(node, str(entry.get("clip", "idle")))
	if entry.has("done"): entry.done.call(node)

# A person appears at `at` facing `yaw`; `done` gets the node once built.
func person(row: Dictionary, at: Vector3, yaw: float, done := Callable(), clip := "idle"):
	var entry := {"row": row, "at": at, "yaw": yaw, "clip": clip}
	if done.is_valid(): entry.done = done
	_pending.append(entry)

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

func heading() -> Vector2:
	var v: Vector3 = rider().velocity
	if Vector2(v.x, v.z).length() > .8: return Vector2(v.x, v.z).normalized()
	var f: Vector3 = -rider().global_basis.z
	return Vector2(f.x, f.z).normalized() if Vector2(f.x, f.z).length() > .01 else Vector2(0, -1)

func facing_yaw(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return atan2(-d.x, -d.y)

func say(text: String, seconds := 4.0, speaker := "Tina"):
	mission.say(speaker, text, seconds)

func save_now():
	mission.content.commit("")
