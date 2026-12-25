# b37 STORY: one place that decides where a cutscene / conversation camera stands, and the check that proves it.
# Bennett: no dialogue shot under the Main St bridge, inside or behind geometry, or with the subject's head cut off.
# A shot passes when: the camera is at least MIN_DIST from the head, a ray from the camera to the head hits nothing,
# the camera is not inside a collider and not under a roof / bridge deck (unless the subject is too), and the head
# lands inside the frame with a margin. best() tries the preferred over-the-shoulder spot first, then other angles in front
# of the face at every distance, then the sides, and returns the first that passes (else the best scoring one).
extends RefCounted

const CANOPY = preload("res://camera/canopy.gd")  # b37 MOVE: crowns have no colliders
const MIN_DIST := 1.9        # m camera to head: never closer, or the head is cut off
const MAX_DIST := 8.0
const FRAME_MARGIN := 0.12   # the head must sit inside [m, 1-m] of the frame, both axes
const ROOF_UP := 12.0        # m: a camera with a solid this close overhead is under a bridge / roof
const ROOF_MIN_FREE := 7.0
const CLEAR_R := 0.3         # m of free space round the lens
# Degrees round the speaker, 0 = the listener's side, in the order they are tried, each from close to far: rather a closer
# look at the face than one from the side, and the back of a head only when nothing else is left.
const SIDES := [[[0.0, 25.0, -25.0, 50.0, -50.0], 0.0], [[80.0, -80.0], 4.0], [[120.0, -120.0, 160.0], 14.0]]

static func covered(space: PhysicsDirectSpaceState3D, at: Vector3, exclude: Array) -> bool:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.UP * ROOF_UP)
	q.exclude = exclude
	var hit := space.intersect_ray(q)
	return not hit.is_empty() and (hit.position as Vector3).distance_to(at) < ROOF_MIN_FREE

static func _clear_round(space: PhysicsDirectSpaceState3D, at: Vector3, exclude: Array) -> bool:
	for d in [Vector3.UP, Vector3.DOWN * 0.6, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var q := PhysicsRayQueryParameters3D.create(at, at + d * CLEAR_R)
		q.exclude = exclude
		if not space.intersect_ray(q).is_empty(): return false
	return true

static func _district() -> Node:
	var ml := Engine.get_main_loop()
	var tree := ml as SceneTree
	return tree.get_first_node_in_group("district") if tree != null and tree.root != null else null

# b40 UX (Bennett: the opening's camera sat at the rider's feet, on top of Cameron): the rider is excluded from the ray
# tests, so its own body is checked here: the lens never sits inside the rider (a 0.75 m column from the feet to just
# over the head) and the rider never stands between the lens and the speaker's head (closest approach < 0.35 m).
const RIDER_R := 0.75
static func _rider() -> Node3D:
	var tree := Engine.get_main_loop() as SceneTree
	var m: Node = tree.root.get_node_or_null("Main") if tree and tree.root else null
	var r = m.me() if m and m.has_method("me") else null
	return r if r is Node3D else null

static func _rider_why(cam: Vector3, head: Vector3) -> String:
	var r := _rider()
	if r == null or r.global_position.distance_to(head) < 0.5: return ""  # the rider is the subject
	var feet := r.global_position
	if Vector2(cam.x - feet.x, cam.z - feet.z).length() < RIDER_R and cam.y > feet.y - 0.3 and cam.y < feet.y + 2.1:
		return "camera inside the rider"
	var a := cam
	var b := head
	for k in 9:  # sample the sight line against the rider's body column (0.2 .. 1.8 m)
		var p := a.lerp(b, (k + 0.5) / 9.0)
		if p.y > feet.y + 0.2 and p.y < feet.y + 1.8 and Vector2(p.x - feet.x, p.z - feet.z).length() < 0.35:
			return "the rider blocks the speaker"
	return ""

# Where the head falls on screen, 0..1 each axis (outside = cut off), for a camera transform and vertical fov.
static func screen_of(xf: Transform3D, fov: float, aspect: float, head: Vector3) -> Vector2:
	var local := xf.affine_inverse() * head
	if local.z >= -0.01: return Vector2(-1, -1)
	var ty := tan(deg_to_rad(fov) * 0.5)
	var nx := local.x / (-local.z * ty * aspect)
	var ny := local.y / (-local.z * ty)
	return Vector2(nx * 0.5 + 0.5, 0.5 - ny * 0.5)

# The automated framing check. Returns {"ok": bool, "why": [reasons]}.
static func check(space: PhysicsDirectSpaceState3D, xf: Transform3D, fov: float, aspect: float, head: Vector3, exclude: Array = [], subject_covered := false) -> Dictionary:
	var why: Array[String] = []
	var d := xf.origin.distance_to(head)
	if d < MIN_DIST: why.append("too close (%.2f m)" % d)
	if d > MAX_DIST + 4.0: why.append("too far (%.1f m)" % d)
	var q := PhysicsRayQueryParameters3D.create(xf.origin, head)
	q.exclude = exclude
	var hit := space.intersect_ray(q)
	if not hit.is_empty(): why.append("geometry between camera and head")
	else:  # b38: the chest too, so a wall or hoarding the lens looks over is still caught at body height
		var qc := PhysicsRayQueryParameters3D.create(xf.origin, head - Vector3.UP * 0.7)
		qc.exclude = exclude
		if not space.intersect_ray(qc).is_empty(): why.append("geometry between camera and chest")
	var dn := _district()
	if dn != null:  # b38 (Bennett: the fence was between Tina and the player): the district's hoarding, by its own geometry
		if dn.sight_blocked(xf.origin, head) or dn.sight_blocked(xf.origin, head - Vector3.UP * 0.7): why.append("district fence between camera and head")
		var rider = dn.main.me() if dn.get("main") != null else null
		if rider is Node3D and rider.global_position.distance_to(head) < 40.0:
			var eye: Vector3 = rider.global_position + Vector3.UP * 1.4
			if dn.sight_blocked(eye, head): why.append("district fence between the rider and the speaker")
	var rw := _rider_why(xf.origin, head)
	if rw != "": why.append(rw)
	if not _clear_round(space, xf.origin, exclude): why.append("camera inside or against geometry")
	if CANOPY.is_in_canopy(xf.origin): why.append("camera inside tree foliage")
	elif CANOPY.occluded_by_canopy(xf.origin, head): why.append("foliage between camera and head")
	if not subject_covered and covered(space, xf.origin, exclude): why.append("camera under a bridge or roof")
	var s := screen_of(xf, fov, aspect, head)
	if s.x < FRAME_MARGIN or s.x > 1.0 - FRAME_MARGIN or s.y < FRAME_MARGIN or s.y > 1.0 - FRAME_MARGIN: why.append("head outside the frame")
	return {"ok": why.is_empty(), "why": why}

# Nothing hangs into the picture: no leaves close to the lens across its upper part, and the rider's back leaves the
# speaker's face and waving hand free.
const LEAVES_M := 3.4
const ARMS_M := 0.5
static func open(xf: Transform3D, fov: float, aspect: float, head: Vector3) -> bool:
	var ty := tan(deg_to_rad(fov) * 0.5)
	for x in [-0.7, 0.0, 0.7]:
		for y in [0.5, 0.9]:
			var ray := (xf.basis * Vector3(x * ty * aspect, y * ty, -1.0)).normalized()
			if CANOPY.occluded_by_canopy(xf.origin, xf.origin + ray * LEAVES_M): return false
	var r := _rider()
	if r == null or r.global_position.distance_to(head) < 0.5 or absf(r.global_position.y + 1.65 - head.y) > 2.0: return true
	var them := xf.affine_inverse() * head
	var her := xf.affine_inverse() * (r.global_position + Vector3.UP * 1.65)
	if her.z > -0.3 or her.z < them.z: return true         # behind the lens, or behind the speaker
	return absf(her.x / her.z - them.x / them.z) * -them.z > ARMS_M + 0.33 * them.z / her.z

# The shot: `head` is the subject's head, `toward` the horizontal direction from the subject toward where the camera
# prefers to stand (the rider's side). `pref` is the preferred camera position (from the old rule); it is tried first.
# The look target sits a little below the head so the head lands in the upper third with the shoulders visible.
static func best(space: PhysicsDirectSpaceState3D, head: Vector3, pref: Vector3, toward: Vector3, exclude: Array, fov: float, aspect: float, dist := 3.2) -> Transform3D:
	var subject_cov := covered(space, head - Vector3.UP * 1.3, exclude)
	var look := head + Vector3.DOWN * 0.22
	var cands: Array = [[pref, 0.0]]     # [where, how much worse this side is]
	toward.y = 0.0
	toward = toward.normalized() if toward.length() > 0.1 else Vector3.BACK
	for side in SIDES:
		for dd in [dist, dist - 0.7, dist + 1.2, dist + 2.4, dist + 3.6]:
			for ang in side[0]:
				for h in [0.25, 0.9, 1.6]:
					cands.append([head + toward.rotated(Vector3.UP, deg_to_rad(ang)) * maxf(dd, MIN_DIST + 0.05) + Vector3.UP * h, side[1]])
	var best_xf := Transform3D(Basis(), pref).looking_at(look, Vector3.UP)
	var best_score := -1000.0
	var plain = null                     # the first that passes; one that is also open is better, if it is not from behind
	for c in cands:
		if plain != null and float(c[1]) > 0.0: break
		var xf := Transform3D(Basis(), c[0]).looking_at(look, Vector3.UP)
		var r := check(space, xf, fov, aspect, head, exclude, subject_cov)
		if r.ok:
			if open(xf, fov, aspect, head): return xf
			if plain == null: plain = xf
		if plain != null: continue
		var score := -float((r.why as Array).size()) * 10.0 - (c[0] as Vector3).distance_to(pref) * 0.1 - float(c[1])
		if score > best_score:
			best_score = score
			best_xf = xf
	return plain if plain != null else best_xf
