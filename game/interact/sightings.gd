# The wildlife journal's eyes. Ten times a second: every animal world/wildlife.gd shows (wildlife.sightable()) that
# is within 8 m of the rider and inside a 25 degree cone of the view (the current camera; headless, the rider's
# facing from head height) builds up looking time; 1.5 s of it stamps the species once per save:
# journal.species[id] = {place, date, short, season, hour, clock, day}, and a quiet toast on the right names it.
# Deer and foxes let nobody come that near, herons and turtles are out on the river: they count from farther away, if
# nothing stands in between.
extends Node

const RANGE := 8.0
const FAR := {"white_tailed_deer": 36.0, "red_fox": 26.0, "great_blue_heron": 32.0, "turtle": 16.0}  # species -> metres
const LOOK_S := 1.5
const CONE := 0.906           # cos 25 deg
const STEP := 0.1

var ex: Node
var looking := {}             # species -> seconds of continuous looking
var stamped := 0
var _t := 0.0

func _process(dt: float):
	if not ex.bind():
		looking.clear()
		_t = 0.
		return
	# Keep the scan inexpensive but count the time that actually elapsed.
	# At 12 fps two frames take 167 ms. Counting them as 100 made a
	# butterfly leave before the rider could get a stamp.
	_t += minf(dt, .25)
	if _t < STEP - .00001:
		return
	var elapsed := _t
	_t = 0.
	if ex.main.content and ex.main.content.in_a_task():   # a heron can wait: no card in the middle of a mission
		looking.clear()
		return
	var p: Node3D = ex.rider()
	var wl: Node = ex.main.wildlife
	if p == null or wl == null or not wl.has_method("sightable"):
		looking.clear()
		return
	var j: Dictionary = ex.journal()
	var cam := get_viewport().get_camera_3d()
	var eye: Vector3 = cam.global_position if cam else p.global_position + Vector3.UP * 1.6
	var fwd: Vector3 = -(cam.global_basis.z if cam else p.global_basis.z)
	var now := {}
	for e in wl.sightable():
		var sp: String = e[0]
		var n: Node3D = e[1]
		if j.species.has(sp) or now.has(sp) or not is_instance_valid(n) or not n.is_visible_in_tree():
			continue
		var away := n.global_position.distance_to(p.global_position)
		if away > FAR.get(sp, RANGE):
			continue
		var to: Vector3 = n.global_position + Vector3.UP * 0.15 - eye
		if to.length() < 0.05 or fwd.dot(to.normalized()) < CONE:
			continue
		if away > RANGE and not _in_sight(p, eye, n.global_position + Vector3.UP * 0.7):
			continue
		now[sp] = n
	for sp in looking.keys():
		if not now.has(sp):
			looking.erase(sp)
	for sp in now:
		looking[sp] = looking.get(sp, 0.0) + elapsed
		if looking[sp] >= LOOK_S - 0.001:
			stamp(sp, now[sp].global_position)
			looking.erase(sp)

func _in_sight(p: Node3D, eye: Vector3, at: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(eye, at, 1, [p.get_rid()] if p is CollisionObject3D else [])
	return p.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func stamp(sp: String, at: Vector3):
	var j: Dictionary = ex.journal()
	if j.species.has(sp):
		return
	var w: Dictionary = ex.when()
	w.place = ex.place_name(at)
	j.species[sp] = w
	ex.commit()
	stamped += 1
	var info: Dictionary = ex.main.wildlife.species(sp)
	ex.show_toast("New in your journal  ·  %d / %d" % [j.species.size(), ex.main.wildlife.SPECIES.size()], info.get("name", sp), info.get("fact", ""))
