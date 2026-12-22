# Run against an already imported game with Godot 4.8.
# godot --headless --path game -s "$PWD/tools/check_sunday_transit.gd"
# Use the real vehicle controllers on a short straight road, without starting the world.
extends SceneTree

class TestCrowd:
	extends Node
	var main = self
	var content
	var lm = {"main_street": Vector3.ZERO}
	var wj = {"roads": [{"name": "North Main Street", "pts": [
		[0., 600.], [0., 300.], [0., 0.], [0., -300.], [0., -600.]]}]}

	func ground(pos: Vector2):
		return Vector3(pos.x, 0., pos.y)

	func _ranges(node, near_m, far_m):
		load("res://crowd/crowd.gd")._ranges(node, near_m, far_m)

func _initialize():
	run.call_deferred()

func run():
	# This synchronous check must report failure even if an assertion aborts the script.
	var fail := func(): quit(1)
	process_frame.connect(fail, CONNECT_ONE_SHOT)
	var content = load("res://content/content.gd").new()
	var b = content._bus_build_route_head({"pts": [[0., 0.], [0., 500.]], "id": "505"})
	var sk: Skeleton3D = b.skel
	assert(sk != null)
	assert(b.em.size() == 2)
	assert(b.em[0].emission_texture != null and b.em[1].emission_texture != null)
	assert(b.em[0].transparency != b.em[1].transparency)
	assert(b.bones.wheels.size() == 4 and b.bones.doors.size() == 2 and b.bones.steer.size() == 2)
	content.remove_child(b.node)
	root.add_child(b.node)
	for pose in [[0., 0., 0.], [.736, .65, .610865], [4., .65, -.610865], [8.9, 0., 0.]]:
		b.s = pose[0]
		b.door_angle = pose[1]
		b.steer = pose[2]
		content._bus_pose(b)
		sk.force_update_all_bone_transforms()
		for entry in b.bones.wheels:
			var i: int = entry[0]
			var motion := sk.get_bone_global_pose(i) * sk.get_bone_global_rest(i).affine_inverse()
			var hub := sk.get_bone_global_rest(i).origin
			var front := sk.get_bone_name(i).contains("front")
			var expected := Basis(Vector3.UP, b.steer if front else 0.) * Basis(Vector3.RIGHT, -b.s / .48)
			assert((motion * hub).is_equal_approx(hub))
			assert((motion.basis * Vector3.DOWN).distance_to(expected * Vector3.DOWN) < .00005)
			assert((motion.basis * Vector3.RIGHT).distance_to(expected * Vector3.RIGHT) < .00005)
			assert(absf(hub.y - .48) < .00001)
		for entry in b.bones.doors:
			var i: int = entry[0]
			var motion := sk.get_bone_global_pose(i) * sk.get_bone_global_rest(i).affine_inverse()
			var hinge := sk.get_bone_global_rest(i).origin
			assert((motion * hinge).is_equal_approx(hinge))
			var edge := hinge + Vector3.BACK.rotated(Vector3.UP, b.door_angle)
			assert((motion * (hinge + Vector3.BACK)).distance_to(edge) < .00005)
		print("BUS pose PASS ", pose)
	var crowd := TestCrowd.new()
	root.add_child(crowd)
	var trolley = load("res://crowd/trolley.gd").new()
	crowd.add_child(trolley)
	trolley.crowd = crowd
	trolley.setup()
	for key in trolley.WHEELS + ["door_front", "bell"]:
		assert(trolley.parts[key].size() == 2)
		for i in 2:
			var part = trolley.parts[key][i]
			assert(part.visibility_range_begin == (0. if i == 0 else 150.))
			assert(part.visibility_range_end == (150. if i == 0 else 500.))
			assert(part.position.distance_to(trolley.parts[key][0].position) < .0001)
	trolley.t.s = 36.57
	trolley.t.pause = 4.
	trolley.bell_t = 0.
	trolley.tick(.08, trolley.t.xz)
	for bell in trolley.parts.bell:
		assert(bell.rotation.z > .34)
	trolley.tick(.54, trolley.t.xz)
	for part in trolley.parts.door_front:
		assert(is_equal_approx(part.rotation.y, 1.1))
		assert(part.find_child("door_front_glazing", true, false).get_parent() == part)
	for key in trolley.WHEELS:
		for wheel in trolley.parts[key]:
			assert(absf(wheel.position.y - .50) < .00001)
			var expected := Vector3.DOWN.rotated(Vector3.RIGHT, -trolley.t.s / .5)
			assert((wheel.basis * Vector3.DOWN).distance_to(expected) < .00005)
	trolley.t.pause = .5
	trolley.tick(.5, trolley.t.xz)
	for part in trolley.parts.door_front:
		assert(is_zero_approx(part.rotation.y))
	print("TROLLEY both LODs PASS spin, door, bell, ranges 0/150/500")
	b.node.free()
	crowd.free()
	# Content was never added to the tree, so its UI fields have no parent.
	for panel in [content.ui, content.talk, content.menu, content.log_panel, content.banner]:
		panel.free()
	content.free()
	process_frame.disconnect(fail)
	quit(0)
