extends SceneTree
## XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s "$PWD/tools/party/check_ducks.gd"
## Exercise the real rig and waterfall simulation without waiting for a full race.
class Host extends Node:
	var cues := []
	func cue(event): cues.append(event[0])

var failures := 0

func check(ok: bool, what: String):
	if not ok:
		failures += 1
		print("DUCKS FAIL ", what)

func _initialize(): run.call_deferred()

func check_surface(stage):
	# The host and guest both call frame(), only the host calls tick().
	stage.remote = true
	stage._slow = .4
	stage._sim_t = 95.
	stage.frame(.025)
	for material in [stage.course.water_mat, stage.course.foam_mat]:
		check(is_equal_approx(material.get_shader_parameter("river_time"), 95.01), "water and foam must use the slowed visual clock")
	stage._slow = 1.
	stage.remote = false
	var d: Dictionary = stage.ducks[0]
	for at in [Vector2(6., -3.), Vector2(140., 1.), Vector2(192., -6.), Vector2(282., 2.)]:
		d.s = at.x
		d.u = at.y
		d.vu = 6.
		stage.frame(.016)
		var surface: Vector3 = stage.course.to_world(at.x, at.y, stage.course.wave_height(at.x, at.y, stage._sim_t))
		check(d.node.position.is_equal_approx(surface), "duck left the surface at %s" % at)
		check(d.ring.global_basis.y.normalized().dot(Vector3.UP) > .99, "ring follows the rider's bank")
	d.vu = 0.
	d.u = 0.
	for mesh in [stage.course._make_lily_pad_mesh(), stage.course._make_whirlpool_mesh()]:
		var v: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		check((v[1] - v[0]).cross(v[2] - v[0]).y < 0., "surface hazard facing down")

	# Check vertices along both banks and the middle, including the cascade.
	# Their flow coordinates must reconstruct the same surface the racers use.
	var checked := 0
	for child in stage.get_children():
		if not child is MeshInstance3D or child.material_override != stage.course.water_mat: continue
		var arrays: Array = child.mesh.surface_get_arrays(0)
		var xyz: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for i in range(0, xyz.size(), 13):
			if uv[i].y > stage.COURSE.S_MAX: continue
			var point: Vector3 = stage.course.to_world(uv[i].y, uv[i].x)
			if xyz[i].distance_to(point) > .01:
				check(false, "water mesh leaves the course at %s" % uv[i])
				break
			checked += 1
	check(checked > 0, "no water course vertices checked")

func run():
	var stage = load("res://games/play/ducks.gd").new()
	var course = stage.COURSE
	root.add_child(stage)
	stage.host = Host.new()
	stage.add_child(stage.host)
	var rider = stage.SEAT.new()
	rider.look = load("res://games/crew.gd").chance(123)
	stage.seats.append(rider)
	stage.build()
	var d: Dictionary = stage.ducks[rider.id]
	var a = stage.av[rider.id]
	for i in 5: await process_frame
	check_surface(stage)
	for amount in [-.24, 0., .24]:
		d.squash = amount
		stage._sync_visuals(0)
		var hips: Vector3 = a.skeleton.global_transform * a.skeleton.get_bone_global_pose(a.skeleton.find_bone("hips")).origin
		var gap: float = d.node.to_local(hips).y - .725 * (1. + amount)
		check(gap > .025 and gap < .2, "rider hips %.3f m above the saddle under squash %.2f" % [gap, amount])

	# Normal hop lands with one splash, even when the last frame starts just above the water.
	d.s = 5.
	stage.host.cues.clear()
	rider.put(Vector2.ZERO, ["a"])
	stage.steer(rider, a, 1./60.)
	for i in 60: stage._step_duck(rider, d, 1./60., d.s)
	check(d.h == 0.0 and stage.host.cues.count("splash") == 2, "hop needs both takeoff and landing splashes")

	var lip: Dictionary = stage.course.sample(course.FALLS_S)
	for entry in [[2., 0., 0., -5.], [5., .15, -8., 0.], [9., 1., 5., 5.]]:
		d.s = course.FALLS_S - .01
		d.u = entry[3]
		d.vs = entry[0]
		d.h = entry[1]
		d.vy = entry[2]
		d.finished = false
		d.splashed = false
		stage._falls_t = -1.
		stage._slow = 1.
		stage._finish_order.clear()
		stage._update_camera(0., true)
		stage.tick(1./60.)
		var at_s := d.s as float
		var clearance := INF
		var in_frame := true
		for i in 210:
			stage.tick(1./60.)
			stage.frame(1./60.)
			var screen: Vector2 = stage.cam.unproject_position(d.node.position + Vector3.UP)
			in_frame = in_frame and root.get_visible_rect().has_point(screen)
			at_s = course.FALLS_S + (d.plunge_pos - lip.pos).dot(lip.tang)
			clearance = minf(clearance, d.plunge_pos.y - stage.course.sample(at_s).y)
			if d.splashed: break
		check(in_frame, "winner disappeared during plunge %s" % [entry])
		check(d.splashed and at_s > course.POOL_S + 1.5 and clearance > -.01,
			"entry %s landed at %.1f m with %.2f m clearance" % [entry, at_s, clearance])
	print("DUCKS ", "ok" if failures == 0 else "%d failures" % failures)
	quit(1 if failures else 0)
