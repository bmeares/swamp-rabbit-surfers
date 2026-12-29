# godot --headless --path game --script ../tools/check_ambient_vehicles.gd
# Test the actual imported meshes, parked MultiMesh source and pool, including
# the rotation of a point on each tire across the moving LOD hand-off.
extends SceneTree


class Street extends Node3D:
	func ground(p: Vector2, _under: bool, _lift: bool) -> Vector3:
		return Vector3(p.x, 0, p.y)

class Observer extends Node:
	var main := Street.new()
	var at := Vector2.ZERO
	func player_xz() -> Vector2:
		return at

var failures := 0

func check(ok: bool, message: String):
	if not ok:
		failures += 1
		push_error(message)

func _initialize():
	run.call_deferred()

func run():
	var traffic: Node = load("res://crowd/traffic.gd").new()
	var world: Node = load("res://world/world_builder.gd").new()
	# The fixture has no World child. Traffic's standalone fallback must
	# put the tires on the same ribbons that a real world would draw.
	var street_y: float = world.Y.roads
	var main_y: float = street_y + world.MAIN_ST_LIFT
	var observer := Observer.new()
	root.add_child(observer)
	observer.add_child(observer.main)
	observer.add_child(traffic)
	traffic.crowd = observer
	traffic.models = traffic.build_road_graph([], Vector3.ZERO, func(_a): return {}).models
	traffic.roads = [{"main": false}, {"main": true}]
	for kind in world.PARKED_NEAR_MODEL:
		var model: String = world.PARKED_NEAR_MODEL[kind]
		var car := {"model": model, "node": null, "xz": Vector2.ZERO, "ri": 0,
					"paint": traffic.PAINTS[1], "wheel": 0., "yaw": 0.}
		var bounds: Vector3 = traffic.contact_bounds(car)
		var radius: float = traffic.models[model][2]
		var src: Array = world._parked_near_src(kind)
		check(src.size() == 2 and src[1].get_shader_parameter("albedo_tex") != null, model + " parked material")
		var far: ArrayMesh = traffic.car_mesh(kind)
		var count := int(far.surface_get_array_index_len(0) / 3.0)
		check(far.get_surface_count() == 1 and count <= 106 and far == traffic.car_mesh(kind), model + " far mesh")
		check(absf(far.get_aabb().position.y) < .001, model + " distant tire contact")
		observer.at = Vector2.ZERO
		traffic._visual(car, 0.)
		var meshes: Array = car.node.find_children("*", "MeshInstance3D", true, false)
		var rigs: Array = car.node.get_meta("skels")
		check(meshes.size() == 2 and rigs.size() == 2 and meshes[1].mesh == src[0], model + " parked and moving LOD1")
		check(absf(car.node.position.y - street_y) < .001, model + " street contact")
		for i in 2:
			var mesh: ArrayMesh = meshes[i].mesh
			var box := mesh.get_aabb()
			check(mesh.get_surface_count() == 1, model + " one opaque surface")
			var triangles := int(mesh.surface_get_array_index_len(0) / 3.0)
			check(triangles <= (3824 if i else 14000), model + " triangle budget")
			check(absf(box.position.y) < .001 and (box.end - bounds).abs().length() < .045 and
					absf(box.position.z + bounds.z) < .025, model + " tire and contact extents")
			observer.at = Vector2(65 * i, 0)
			traffic._visual(car, radius * .1)
			var angle := (i + 1) * .1
			check(absf(car.wheel - radius * angle) < .0001, model + " accumulated travel")
			var skeleton: Skeleton3D = rigs[i]
			for name in ["wheel_front_L", "wheel_front_R", "wheel_rear_L", "wheel_rear_R"]:
				var joint := skeleton.find_bone(name)
				var rest := skeleton.get_bone_global_rest(joint)
				var posed := skeleton.get_bone_global_pose(joint)
				var offset := posed * rest.affine_inverse() * (rest.origin - Vector3.UP * radius) - rest.origin
				var expected := Quaternion(Vector3.RIGHT, -angle) * (Vector3.DOWN * radius)
				check(absf(rest.origin.y - radius) < .001 and offset.distance_to(expected) < .001,
						"%s LOD%d %s rolls along -Z" % [model, i, name])
			print(model, " LOD", i, " triangles=", triangles, " far=", count, " bounds=", box)
		var stopped: float = car.wheel
		traffic._visual(car, 0.)
		check(car.wheel == stopped, model + " stationary wheels")
		var reused: Node = car.node
		traffic._unnode(car)
		car.xz = Vector2(3, 4)
		car.ri = 1
		car.paint = traffic.PAINTS[3]
		traffic._visual(car, 0.)
		check(car.node == reused and absf(car.node.position.y - main_y) < .001, model + " pooled Main Street placement")
		for mat in car.node.get_meta("mats"):
			check(mat.get_shader_parameter("paint") == car.paint, model + " pooled repaint")
	observer.free()
	world.free()
	print("AMBIENT_VEHICLES ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
