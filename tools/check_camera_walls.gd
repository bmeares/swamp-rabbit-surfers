extends SceneTree
## Exercise the rider's real spring arm against a building's triangle faces.
## Run with a fresh XDG_DATA_HOME, --headless --path game --fixed-fps 60 -s ../tools/check_camera_walls.gd
const DT := 1.0 / 60.0
var failures := 0

func _initialize():
	call_deferred("run")

func check(ok: bool, label: String):
	print("CAMERA_WALLS ", "PASS " if ok else "FAIL ", label)
	failures += int(not ok)

func run():
	for child in root.get_children(): child.process_mode = Node.PROCESS_MODE_DISABLED
	var fixture = load("res://../tools/rider_fixture.gd")
	var main = fixture.World.new()
	main.name = "Main"
	root.add_child(main)
	var building := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(30, 12, 10)
	shape.shape = mesh.create_trimesh_shape()
	building.add_child(shape)
	building.position = Vector3(0, 3, 5)  # front at z = 0
	main.add_child(building)
	var rider = fixture.Human.new()
	rider.name = "1"
	rider.mode = "ebike"
	main.players.add_child(rider)
	rider.visual = Node3D.new()
	rider.add_child(rider.visual)
	await physics_frame

	# The rider capsule has radius 0.35. With a free orbit looking back at a wall,
	# even the first frame must keep the lens on the street side.
	rider.position.z = -.36
	rider._follow_cam(DT)
	check(rider.cam_xf.origin.z < -.05, "at rest, lens z = %.3f" % rider.cam_xf.origin.z)
	rider.velocity = Vector3.BACK * 14.
	rider._cam_fresh = true
	rider._follow_cam(DT)
	check(rider.cam_pivot.z < -.05 and rider.cam_xf.origin.z < -.05,
		"moving set-down, pivot z = %.3f, lens z = %.3f" % [rider.cam_pivot.z, rider.cam_xf.origin.z])
	check(rider.visual.get_meta("first_person_active", false), "close lens hides the local rig on the same frame")

	# Ride toward the lens, then brake at the facade. Let the pivot and arm
	# continue to settle for half a second after the rider has stopped.
	rider._cam_fresh = true
	var worst := -INF
	for tick in range(-60, 31):
		rider.position.z = -.36 + 14. * mini(tick, 0) * DT
		if tick == 0: rider.velocity = Vector3.ZERO
		rider._follow_cam(DT)
		worst = maxf(worst, rider.cam_xf.origin.z)
	check(worst < -.05, "14 m/s approach and stop, nearest lens z = %.3f" % worst)

	# Look almost parallel to the wall. The centre ray alone can leave the
	# right or left edge of the near plane behind the bricks.
	rider._cam_fresh = true
	rider.rotation.y = deg_to_rad(85.)
	var edge := -INF
	var half_width := .05 * tan(deg_to_rad(rider.cam_fov * .5)) * 16. / 9.
	for tick in range(-30, 31):
		rider.position.z = -.36 + 8. * mini(tick, 0) * DT
		rider.velocity = Vector3.BACK * 8. if tick < 0 else Vector3.ZERO
		rider._follow_cam(DT)
		var xf: Transform3D = rider.cam_xf
		edge = maxf(edge, (xf.origin - xf.basis.z * .05).z + absf(xf.basis.x.z) * half_width)
	check(edge < 0., "glancing near-plane edge z = %.3f" % edge)

	var most := 0.
	for i in 150:
		rider.position.z -= 8. * DT
		var before: float = rider._cam_arm
		rider._follow_cam(DT)
		most = maxf(most, rider._cam_arm - before)
	check(most <= 6. * DT + .0001 and absf(rider._cam_arm - 6.) < .001,
		"eases clear, maximum extension %.3f m/tick, final arm %.3f m" % [most, rider._cam_arm])
	check(not rider.visual.get_meta("first_person_active", false), "rider visible again in the open")

	# At an outside corner, probes parallel to the view can both miss a
	# broad wall. It must never be treated as a lamp post.
	rider.position = Vector3(14.95, 0., -.36)
	rider.rotation.y = deg_to_rad(-32.)
	rider._cam_fresh = true
	rider._follow_cam(DT)
	check(rider.cam_xf.origin.z < -.05, "oblique corner, lens z = %.3f" % rider.cam_xf.origin.z)
	main.free()
	print("CAMERA_WALLS failures=", failures)
	quit(int(failures > 0))
