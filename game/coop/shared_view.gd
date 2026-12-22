extends RefCounted
# One picture for everybody on the couch, for as long as they ride together. It is player 1's own view, moved back along the way
# just far enough to hold everybody: so it stays low over the path instead of backing up into the treetops, and leaves that are
# still in the way shrink aside (camera/canopy.gd). Further apart than PART, or with a house in between, each of them gets a
# picture of their own until they meet again; nobody is called back and nobody is moved.
const CANOPY := preload("res://camera/canopy.gd")
const PASSIVE := preload("res://camera/passive_cam.gd")
const PART := 17.0       # m from player 1
const MEET := 10.0
const STOREY := 7.0      # m above or below player 1: a roof, a balloon
const HOLD := 3.0        # s that one state lasts at least
const HIDDEN := 1.2      # s that somebody may be behind a house
const LOOK := .25        # s between two looks at what is in the way
const NEAR := 5.6        # m from the lens to whoever is closest to it
const ROOM := .8         # how much of the half picture they may use to the side
const EASE := 2.6        # per s
const SHORT := 2.7       # m: closer than this the lens never gets, not even with a wall behind them
const POST := .45        # m to either side: what blocks less than that is a lamp post or a trunk, and may pass by
const BARK_S := .5       # s that a trunk may stand in the picture: rolling along, it has gone by then
const LOOK_BACK := 2.0   # s until the picture comes round again after the passenger has looked about
# Two in one trishaw: from straight behind, whoever pedals hides whoever sits in front. So the lens rides a little to the left,
# over the path, sees the heads of both, and looks ahead of them.
const ASIDE := -.56      # rad
const AHEAD := 3.0       # m

var apart := false
var fresh := true        # set down somewhere new: no easing
var _overpass := preload("res://camera/bridge_clearance.gd").new()      # keeps the lens under a bridge, too
var _t := HOLD
var _hidden := 0.0
var _look_t := 0.0
var _side := 0.0
var _back := NEAR
var _deep := 0.0
var _high := 0.0
var _free := INF             # m the lens may be away: a wall behind them
var _bark := 0.0             # s that a trunk has been standing in the picture
var _ray := PhysicsRayQueryParameters3D.new()
var _gaze := Vector2.ZERO    # where the passenger of the trishaw looks, away from the usual picture (rad: to the left, up)
var _gaze_t := 0.0
var _course := 0.0           # the heading of a friend who drives player 1
var _pair := 0.0             # 0 to 1: player 1 and a friend share a trishaw

# The same for whoever sits in the seat and has a picture of their own (camera/passive_cam.gd).
static func seat_view(trishaw: Node3D) -> Dictionary:
	return {"aside": ASIDE, "base": 5.2, "toward": trishaw.to_global(Vector3(0.0, 1.1, -AHEAD))}

# Once per physics step. True when the one picture has just been divided, or has become one again.
func look(p1: Node3D, members: Array, dt: float) -> bool:
	_t += dt
	_look_t -= dt
	if _look_t > 0.0: return false
	_look_t = LOOK
	var far := 0.0
	var other := false        # somebody is on another level, or player 1 is sitting somewhere with a view of her own
	var hidden := false
	var alone: bool = p1.parked and not p1.afloat and p1.carried_by == null and not p1.has_meta("brief")      # not for a dog or a front door
	for m: Dictionary in members:
		var r: Node3D = m.rider
		if not is_instance_valid(r) or r.carried_by == p1 or p1.carried_by == r: continue
		var way := r.global_position - p1.global_position
		far = maxf(far, Vector2(way.x, way.z).length())
		if absf(way.y) > STOREY or alone or r.has_meta("own_view"): other = true      # a friend who fishes looks at the float
		if not hidden: hidden = _behind_something(p1, r)
	_hidden = _hidden + LOOK if hidden else 0.0
	var was := apart
	if _t >= HOLD:
		if not apart: apart = far > PART or other or _hidden > HIDDEN
		else: apart = far > MEET or other or hidden
	if apart == was: return false
	_t = 0.0
	_hidden = 0.0
	fresh = true
	return true

func reset():
	apart = false
	fresh = true
	_t = HOLD
	_hidden = 0.0

# Nobody looks through this lens at the moment: the leaves belong to player 1's own again.
func rest():
	fresh = true
	CANOPY.wide = Vector2.ZERO

# A house or a wall, not a lamp post: seen neither at the shoulders nor over the head.
func _behind_something(p1: Node3D, r: Node3D) -> bool:
	var cam: Camera3D = p1.cam
	if not is_instance_valid(cam) or apart: return _wall(p1.global_position, r.global_position, p1, r, 1.4) and _wall(p1.global_position, r.global_position, p1, r, 2.6)
	return _wall(cam.global_position, r.global_position, p1, r, 0.0) and _wall(cam.global_position, r.global_position + Vector3.UP * .8, p1, r, 0.0)

func _wall(from: Vector3, to: Vector3, p1: CollisionObject3D, r: CollisionObject3D, up: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * up, to + Vector3.UP * (up if up > 0.0 else 1.1), 1, [p1.get_rid(), r.get_rid()])
	return not p1.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

# Whoever sits in the seat of the trishaw may look about with the right stick, and everybody looks along.
func gaze(stick: Vector2, dt: float):
	if stick.length() < .15: return
	_gaze = Vector2(clampf(_gaze.x - stick.x * 1.5 * dt, -1.2, 1.2), clampf(_gaze.y + stick.y * .9 * dt, -.16, .5))
	_gaze_t = LOOK_BACK

# How far back the lens can go before it is in a wall. Three rays side by side: only what stops all of them is one.
func _room_behind(p1: Node3D, members: Array, terrain, from: Vector3, way: Vector3, right: Vector3, length: float) -> float:
	var space := p1.get_world_3d().direct_space_state
	var bodies: Array[RID] = [p1.get_rid()]
	for m: Dictionary in members:
		if is_instance_valid(m.rider): bodies.append(m.rider.get_rid())
	var gorge := PASSIVE.hole_terrain_rid(terrain, from, from + way * length)      # at the falls the ground has a hole in it
	if gorge.is_valid(): bodies.append(gorge)
	_ray.exclude = bodies
	_ray.collision_mask = 1
	var free := 0.0
	for aside: float in [0.0, -POST, POST]:
		_ray.from = from + right * aside
		_ray.to = _ray.from + way * (length + .5)
		var hit := space.intersect_ray(_ray)
		if hit.is_empty(): return length
		free = maxf(free, _ray.from.distance_to(hit.position) - .5)
	return maxf(SHORT, free)

# The lens is never in the wood. If a trunk stays in front of it, it comes round to this side, as player 1's own picture does
# (player/player.gd _trunk_arm). Not when that brings it nearer than least: somebody would fall out of the picture.
func _before_trunks(from: Vector3, way: Vector3, length: float, least: float, dt: float) -> float:
	var clear := CANOPY.trunk_arm(from, way, length)
	if clear > length - .05 or clear < least:
		_bark = 0.0
		return length
	_bark += dt
	return clear if CANOPY.lens_in_bark or _bark > BARK_S else length

func pose(world: Node, p1: Node3D, members: Array, dt: float) -> Transform3D:
	_gaze_t -= dt
	if _gaze_t < 0.0 and _gaze != Vector2.ZERO: _gaze = _gaze.lerp(Vector2.ZERO, 1.0 - exp(-1.5 * dt)) if _gaze.length_squared() > .00001 else Vector2.ZERO
	var driver = p1.carried_by      # somebody else has the bars: the picture follows their trishaw
	var driven := is_instance_valid(driver)
	if driven: _course = driver.rotation.y if fresh else lerp_angle(_course, driver.rotation.y, 1.0 - exp(-4.0 * dt))
	var two: bool = driven or (p1.mode == "trishaw" and is_instance_valid(p1.carrying) and p1.carrying.get("carried_by") == p1)      # Miss Lottie brings a view of her own (content/trishaw_ride.gd)
	_pair = move_toward(_pair, 1.0 if two else 0.0, 1.0 if fresh else dt * .8)
	var pair := smoothstep(0.0, 1.0, _pair)
	var heading: float = (_course if driven else p1._cam_heading) + _gaze.x + ASIDE * pair
	var right := Vector3(cos(heading), 0.0, -sin(heading))
	var back := Vector3(sin(heading), 0.0, cos(heading))
	var left_x := 0.0
	var right_x := 0.0
	var first := 0.0
	var last := 0.0
	for m: Dictionary in members:
		if not is_instance_valid(m.rider): continue
		var way: Vector3 = m.rider.global_position - p1.global_position
		var x := way.dot(right)
		var z := way.dot(back)
		left_x = minf(left_x, x)
		right_x = maxf(right_x, x)
		first = minf(first, z)
		last = maxf(last, z)
	var side := (left_x + right_x) * .5
	var size: Vector2 = p1.get_viewport().get_visible_rect().size
	var wide: float = tan(deg_to_rad(p1.cam_fov) * .5) * size.x / maxf(1.0, size.y) * ROOM
	var near: float = maxf(NEAR, p1._cam_dist)
	var want := near + maxf(0.0, -side) / wide       # how far behind player 1 the lens has to be, for her ...
	want = maxf(want, near + maxf(0.0, side) / wide * .5)
	for m: Dictionary in members:                    # ... and for everybody else
		if not is_instance_valid(m.rider): continue
		var way: Vector3 = m.rider.global_position - p1.global_position
		want = maxf(want, way.dot(back) + maxf(near, absf(way.dot(right) - side) / wide))
	want = maxf(want, absf(side) / wide)
	var high: float = near * tan(clampf((.21 if driven else p1.cam_pitch) + _gaze.y, .05, 1.1)) + .13 * maxf(0.0, want - near)
	var k := 1.0 if fresh else 1.0 - exp(-EASE * dt)
	_side = lerpf(_side, side, k)
	_back = lerpf(_back, want, k)
	_deep = lerpf(_deep, (first + last) * .5, k)
	_high = lerpf(_high, high, k)
	var pivot: Vector3 = p1.global_position + Vector3.UP * (1.9 if driven else 1.5) if fresh or driven else p1.cam_pivot
	var target := pivot + right * _side + back * _deep - Vector3.UP * .2
	var eye := pivot + right * _side + back * _back + Vector3.UP * _high
	var arm := eye - target
	var length := arm.length()
	if fresh: _overpass.reset()
	var pitch := _overpass.pitch(world, target, heading, length, asin(clampf(arm.y / length, -1.0, 1.0)), dt)
	var terrain = world.get("terrain") if world else null
	var out := back * cos(pitch) + Vector3.UP * sin(pitch)
	var wall := _room_behind(p1, members, terrain, target, out, right, length)
	var least := maxf(SHORT * .7, (right_x - left_x) * .5 / wide + (last - first) * .5)
	var free := minf(wall, _before_trunks(target, out, length, least, dt))
	_free = minf(_free, length)
	var pull := 26.0 if wall < _free or CANOPY.lens_in_bark else 6.0      # at once before a wall, gently round a trunk
	_free = free if fresh else move_toward(_free, free, dt * (pull if free < _free else 5.0))
	length = _free
	eye = target + out * length
	if terrain and terrain.has_method("height"):
		var floor_y: float = terrain.height(eye.x, eye.z) + .6
		if floor_y > eye.y and not (terrain.has_method("opened") and terrain.opened(eye.x, eye.z)): eye.y = floor_y
	fresh = false
	CANOPY.wide = Vector2(length, minf(5.0, (right_x - left_x) * .5))
	if two: target -= (driver if driven else p1).global_basis.z * AHEAD * pair * maxf(0.0, 1.0 - _gaze.length() * 2.0)
	return Transform3D(Basis.looking_at(target - eye, Vector3.UP), eye)
