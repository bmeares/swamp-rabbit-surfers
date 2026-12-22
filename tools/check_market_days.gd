# Run after importing the game. From the repo root use
# godot --headless --path game --script "$PWD/tools/check_market_days.gd"
extends SceneTree

class Host extends Node:
	var env := {"day": 0}
	var hour := 12.0

func _initialize():
	# Keep the world off-tree, so the real prop builder and counter logic can
	# run without booting the city, UI or save slots.
	var host := Host.new()
	var world = load("res://world/world_builder.gd").new()
	world.name = "World"
	host.add_child(world)
	var content = load("res://content/content.gd").new()
	content.main = host
	content.places = {"restaurants": {}}
	var passed = check_props(host, world, content)
	for ui in [content.ui, content.talk, content.menu, content.log_panel, content.banner]:
		ui.free()
	content.free()
	host.free()
	if passed:
		print("Market Days passed. Anchors, meshes, collision, hours, service and night materials.")
	else:
		push_error("Market Days failed. Check the preceding assertion.")
	quit(0 if passed else 1)

func check_props(host, world, content):
	var fixtures := [
		["market_tent", Vector3(0, .88, .45), Vector3(0, 0, -2.05),
			AABB(Vector3(-1.55, 0, -1.558), Vector3(3.1, 3.18, 3.108)), 124],
		["food_truck", Vector3(1.65, 1.4, .55), Vector3(2.3, 0, .55),
			AABB(Vector3(-1.43, 0, -3.125), Vector3(3.45, 3.265, 6.18)), 12],
	]
	var customers := {}
	var materials := []
	for i in fixtures.size():
		var f: Array = fixtures[i]
		var id: String = f[0] + "_0"
		var xf := Transform3D(Basis(Vector3.UP, .92), Vector3(30 * i, 2, 1))
		var prop = world._prop_node(f[0], xf, id)
		assert(prop != null, id)
		var anchors: Dictionary = world.anchors[id]
		assert(anchors.counter.is_equal_approx(xf * f[1]), id)
		assert(anchors.service.is_equal_approx(xf * f[2]), id)
		customers[id] = anchors.service
		var counter := Vector2(anchors.counter.x, anchors.counter.z)
		if i == 0:
			world.market_tents.append(prop)
			content.market[id] = [counter.x, counter.y]
		else:
			assert(anchors.light.is_equal_approx(xf * Vector3(1.8, 2.35, .55)), id)
			world.food_trucks.append(["Reedy Tacos", xf, xf * Vector3(1.65, 0, .55)])
			content.places.restaurants[id] = [counter.x, counter.y]
		var meshes = prop.find_children("*", "MeshInstance3D", true, false)
		assert(meshes.size() == 1 and meshes[0].mesh.get_surface_count() == 1, id)
		assert(meshes[0].get_aabb().is_equal_approx(f[3]), id)
		var paint = meshes[0].get_active_material(0)
		assert(paint.vertex_color_use_as_albedo and paint.emission_enabled, id)
		materials.append(paint)
		var shapes = prop.find_children("*", "CollisionShape3D", true, false)
		assert(shapes.size() == 1, id)
		assert(shapes[0].shape is ConcavePolygonShape3D, id)
		assert(shapes[0].shape.get_faces().size() == 3 * f[4], id)
	content._index_counters()
	for hour in [12.0, 17.0, 21.5, 18.0]:
		host.hour = hour
		world.set_market(hour == 12.0)
		content._sync_food_trucks()
		for id in customers:
			var open: bool = hour == 12.0 if id == "market_tent_0" else hour >= 17.0 and hour < 21.5
			var prop = world.get_node(id)
			assert(prop.visible == open, id)
			for body in prop.find_children("*", "StaticBody3D", true, false):
				assert(body.collision_layer == int(open), id)
			assert(content.near_restaurant(customers[id]) == (id if open else ""), id)
	for level in [1.0, 0.0]:
		world._apply_emissive_level(level)
		for paint in materials:
			assert((paint.emission_energy_multiplier > 0) == (level > 0))
	return true
