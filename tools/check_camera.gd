# Third-person rider camera + on-screen joystick, headless (player.gd computes cam_xf even without a Camera3D):
# the real touch controls (ui/touch_controls.gd) drive the rider through the InputMap: stick UP must give forward
# velocity (along the rider's -Z), stick DOWN turns her round and walks her towards the camera, which stays where it is
# (with "Walk where I point" off it pushes her backwards); after 2 s of driving the camera sits behind the rider,
# more than 1.2 m above the ground, at the mode's distance (4.5 m on foot, 6 m on the bike) with the default
# pitch (+12 deg, looking slightly down); touch look drags clamp the pitch to -25..+55 deg and never put the
# camera under the terrain; the spring arm pulls the camera in front of a wall behind the rider.
# `-- --cam` makes player.gd create its Camera3D headless: it must be the viewport's current camera, never the
# terrain's streaming proxy (world/terrain.gd, at the rider's feet: the old "glued to the feet" view).
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_camera.gd -- --cam
extends SceneTree

var TOUCH: GDScript  # b36: loaded at run time (a preload compiles ui/ before the autoload globals exist under -s)
var bad := 0

func ok(name: String, pass_: bool, info: String):
	print("%-9s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func frames(n: int):
	for i in n:
		await physics_frame

func _initialize():
	TOUCH = load("res://ui/touch_controls.gd")
	var backup := FileAccess.get_file_as_string("user://save.json") if FileAccess.file_exists("user://save.json") else ""
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()  # b36: the title screen otherwise owns input (title-first start-up)
	var p: CharacterBody3D = main.me()
	var terrain: Node = main.get_node("World").terrain
	# an open lawn in Unity Park, facing north
	var start: Vector3 = main.ground(Vector2(main.lm.unity_park.x, main.lm.unity_park.z) + Vector2(-60, 40))
	p.global_position = start + Vector3.UP * 0.2
	p.rotation = Vector3.ZERO
	p.velocity = Vector3.ZERO
	await frames(30)
	var cur: Camera3D = root.get_viewport().get_camera_3d()
	ok("current", p.cam != null and cur == p.cam, "current camera %s (rider's %s)" % [cur.get_path() if cur else "none", p.cam.get_path() if p.cam else "none"])
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var tc: Control = TOUCH.new()
	layer.add_child(tc)
	await process_frame
	# stick up: forward
	tc.set_stick(Vector2(0, -1))
	await frames(120)
	var fwd := -p.global_transform.basis.z
	var v_fwd: float = p.velocity.dot(fwd)
	var gy: float = terrain.height(p.cam_xf.origin.x, p.cam_xf.origin.z)
	var cam_h: float = p.cam_xf.origin.y - gy
	var behind: float = (p.cam_xf.origin - p.global_position).dot(fwd)
	var dist: float = p.cam_xf.origin.distance_to(p.cam_pivot)
	var looks_at_rider: float = (-p.cam_xf.basis.z).dot((p.cam_pivot - p.cam_xf.origin).normalized())
	ok("stick_up", v_fwd > 3.0 and p.speed > 3.0, "stick up 2 s: speed %.1f m/s, velocity along the rider's forward %.1f m/s" % [p.speed, v_fwd])
	ok("camera", cam_h > 1.2 and behind < -3.0 and absf(dist - 4.5) < 0.6 and absf(rad_to_deg(p.cam_pitch) - 12.0) < 3.0 and looks_at_rider > 0.99 and absf(p.cam_fov - 65.0) < 0.1,
		"after 2 s driving: %.2f m above the ground, %.1f m behind, %.2f m from the pivot (%.2f m over the hips), pitch %.1f deg, FOV %.0f" % [
		cam_h, -behind, dist, p.cam_pivot.y - p.global_position.y, rad_to_deg(p.cam_pitch), p.cam_fov])
	# stick down: towards the camera
	var looked: float = p.rotation.y + p.cam_yaw
	tc.set_stick(Vector2(0, 1))
	await frames(90)
	var v_back: float = p.velocity.dot(fwd)
	var swung: float = absf(rad_to_deg(wrapf(p.rotation.y + p.cam_yaw - looked, -PI, PI)))
	ok("stick_dn", p.speed > 3.0 and v_back < -3.0 and swung < 3.0, "stick down: %.1f m/s towards the camera, which turned by %.1f deg" % [-v_back, swung])
	tc.set_stick(Vector2.ZERO)
	await frames(30)
	var comfort: GDScript = load("res://ui/comfort_prefs.gd")
	comfort.set_on("walk_point", false)
	var faced: float = p.rotation.y
	tc.set_stick(Vector2(0, 1))
	await frames(60)
	v_back = p.velocity.dot(-p.global_transform.basis.z)
	ok("stick_old", p.speed < -0.5 and v_back < -0.5 and absf(wrapf(p.rotation.y - faced, -PI, PI)) < 0.02, "\"Walk where I point\" off, stick down: speed %.1f m/s, velocity along forward %.1f m/s" % [p.speed, v_back])
	comfort.set_on("walk_point", true)
	tc.set_stick(Vector2.ZERO)
	await frames(60)
	# touch look: a long drag up (look up) and down; the pitch clamps, the camera stays above the ground
	TOUCH.look += Vector2(0, -6000)
	await frames(20)
	var lo: float = rad_to_deg(p.cam_pitch)
	var lo_h: float = p.cam_xf.origin.y - terrain.height(p.cam_xf.origin.x, p.cam_xf.origin.z)
	TOUCH.look += Vector2(0, 12000)
	await frames(20)
	var hi: float = rad_to_deg(p.cam_pitch)
	TOUCH.look += Vector2(900, 0)
	await frames(5)
	var yawed: float = rad_to_deg(p.cam_yaw)
	ok("pitch", lo >= -25.01 and lo <= -24.0 and hi <= 55.01 and hi >= 54.0 and lo_h > 0.25 and absf(yawed) > 20.0,
		"drag up -> pitch %.1f (camera %.2f m above ground), drag down -> %.1f (clamp -25..55); drag sideways -> yaw offset %.0f deg" % [lo, lo_h, hi, yawed])
	# comes round behind the rider, gently, when she walks on
	tc.set_stick(Vector2(0, -1))
	await frames(300)
	tc.set_stick(Vector2.ZERO)
	ok("recentre", absf(rad_to_deg(p.cam_yaw)) < 5.0 and absf(rad_to_deg(p.cam_pitch) - 12.0) < 4.0,
		"after driving: yaw offset %.1f deg, pitch %.1f deg" % [rad_to_deg(p.cam_yaw), rad_to_deg(p.cam_pitch)])
	# bike: 6 m
	p.mode = "bike"
	tc.set_stick(Vector2(0, -1))
	await frames(150)
	tc.set_stick(Vector2.ZERO)
	var bd: float = p.cam_xf.origin.distance_to(p.cam_pivot)
	ok("bike", absf(bd - 6.0) < 0.8, "bike: camera %.2f m from the pivot" % bd)
	# spring arm: a wall 2 m behind the rider pulls the camera in front of it
	p.mode = "walk"
	await frames(10)
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(20, 20, 0.5)
	wall.add_child(cs)
	root.add_child(wall)
	wall.global_transform = Transform3D(p.global_transform.basis, p.global_position + p.global_transform.basis.z * 2.2)
	await frames(30)
	var wd: float = p.cam_xf.origin.distance_to(p.cam_pivot)
	var in_front: float = (p.cam_xf.origin - wall.global_position).dot(-p.global_transform.basis.z)
	ok("spring", wd < 2.6 and in_front > 0.0, "wall 2.2 m behind: camera %.2f m from the pivot, %.2f m in front of the wall" % [wd, in_front])
	wall.queue_free()
	if backup: FileAccess.open("user://save.json", FileAccess.WRITE).store_string(backup)
	else: DirAccess.remove_absolute("user://save.json")
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
