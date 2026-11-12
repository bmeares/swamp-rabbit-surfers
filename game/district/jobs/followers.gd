extends RefCounted
# A parade behind the rider (b93): the leader's breadcrumb trail, and each friend riding a fixed distance back
# along it, ground-following and facing the way the trail goes. Kinematic and cheap: no physics bodies, no
# pathfinding, so a dozen friends cost a few transforms a frame. Used by the victory lap (the rally has no followers).
const RULES = preload("res://district/jobs/rules.gd")
const PROPS = preload("res://district/jobs/props.gd")
const SPACING := 0.6           # m between breadcrumbs
const KEEP := 160.0            # m of trail kept
var trail := PackedVector2Array()
var riders: Array = []         # [{node, id, t (merge progress), from: Vector3}]
var ground: Callable

func _init(ground_fn: Callable):
	ground = ground_fn

func record(xz: Vector2):
	if trail.is_empty() or trail[trail.size() - 1].distance_to(xz) >= SPACING:
		trail.append(xz)
		var total := 0.0
		var cut := 0
		for i in range(trail.size() - 1, 0, -1):
			total += trail[i].distance_to(trail[i - 1])
			if total > KEEP: cut = i - 1; break
		if cut > 0: trail = trail.slice(cut)

# The trail point `back` meters behind the newest breadcrumb (and the heading there).
func behind(back: float) -> Array:
	if trail.size() < 2: return [trail[0] if not trail.is_empty() else Vector2.ZERO, Vector2(0, -1)]
	var left := back
	for i in range(trail.size() - 1, 0, -1):
		var seg := trail[i].distance_to(trail[i - 1])
		if left <= seg:
			var p := trail[i].lerp(trail[i - 1], left / maxf(seg, .001))
			return [p, (trail[i] - trail[i - 1]).normalized()]
		left -= seg
	return [trail[0], (trail[1] - trail[0]).normalized()]

const ALONGSIDE_S := 3.0        # a friend who just joined rides beside you this long

func add(node: Node3D, id: String, from: Vector3, alongside := false):
	riders.append({"node": node, "id": id, "t": 0.0, "from": from, "side": ALONGSIDE_S if alongside else 0.0})
	PROPS.play(node, "sit")

func slot(i: int) -> float:
	return RULES.FOLLOW_FIRST + RULES.FOLLOW_GAP * i

func step(dt: float):
	for i in riders.size():
		var r: Dictionary = riders[i]
		var node: Node3D = r.node
		if not is_instance_valid(node): continue
		var spot: Array = behind(slot(i))
		var to: Vector3 = ground.call(spot[0])
		var dir: Vector2 = spot[1]
		if float(r.get("side", 0.0)) > 0.0 and trail.size() >= 2:  # alongside the leader, on their right, then easing back
			r.side = float(r.side) - dt
			var lead: Array = behind(0.0)
			var k := clampf(float(r.side) / 1.0, 0.0, 1.0)
			var beside: Vector2 = (lead[0] as Vector2) + (lead[1] as Vector2).orthogonal() * -2.2 - (lead[1] as Vector2) * 1.2
			to = (ground.call(beside) as Vector3).lerp(to, 1.0 - k)
		if float(r.t) < 1.0:
			r.t = minf(1.0, float(r.t) + dt / RULES.MERGE_S)
			var k := ease(float(r.t), -1.8)
			to = (r.from as Vector3).lerp(to, k)
		var was := node.global_position
		node.global_position = to
		var moved := Vector2(to.x - was.x, to.z - was.z)
		var face := moved.normalized() if moved.length() > .02 else dir
		if face.length() > .01:
			node.rotation.y = lerp_angle(node.rotation.y, atan2(-face.x, -face.y), 1.0 - exp(-10.0 * dt))  # models face -Z

func ids() -> Array:
	return riders.map(func(r): return r.id)

func clear():
	for r in riders:
		if is_instance_valid(r.node): r.node.queue_free()
	riders.clear()
