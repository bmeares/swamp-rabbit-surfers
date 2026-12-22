# After import, run godot --headless --path game --script "$PWD/tools/check_sunday_stops.gd"
extends SceneTree

const MODELS := "res://assets/v2/"
const PAVILION := "adaptive_sports_pavilion"
const LANTERN := MODELS + "vehicles/trolley_emissive.png"

func _initialize():
	var world = load("res://world/world_builder.gd").new()
	var passed = check_stops(world)
	world.free()
	quit(0 if passed else 1)

func material(instance):
	var meshes = instance.find_children("*", "MeshInstance3D", true, false)
	assert(meshes.size() == 1 and meshes[0].mesh.get_surface_count() == 1)
	var paint = meshes[0].get_active_material(0)
	assert(paint.vertex_color_use_as_albedo and paint.emission_enabled)
	return paint

func check_stops(world):
	# Exercise the same import, marker and light paths as the world builder.
	var xf := Transform3D(Basis(Vector3.UP, 0.8), Vector3(7, 2, 9))
	var station = world._prop_node("bcycle_station", xf, "bcycle_0")
	var kiosk = material(station)
	assert(kiosk.emission_texture.resource_path.ends_with("street_prop_atlas_emissive.png"))
	var anchors = world.anchors.bcycle_0
	assert(anchors.display.is_equal_approx(xf * Vector3(-3.17, 1.34, -0.337)))
	var bike = load(MODELS + "props/bcycle_bike.glb").instantiate()
	world.add_child(bike)
	assert(material(bike).albedo_texture.resource_path.ends_with("street_prop_atlas_albedo.png"))
	assert(bike.find_child("saddle", true, false).position.is_equal_approx(Vector3(0, 1.04, 0.31)))
	for i in 5:
		var dock = anchors["dock_%d" % i]
		assert(dock.is_equal_approx(xf * Vector3(i - 2, 0, 0.72)))
		var parked = Transform3D(xf.basis, dock).translated_local(Vector3(0, 0, 0.72))
		var mount = bike.find_child("dock_mount", true, false).position
		assert((parked * mount).is_equal_approx(dock + 0.34 * Vector3.UP))

	var shelter = world._feature(PAVILION, MODELS + "landmarks/" + PAVILION + ".glb", xf)
	var bays = world.anchors[PAVILION]
	assert(bays.accessible_entry.is_equal_approx(xf * Vector3(0, 0.2, -3.3)))
	for i in 3:
		var bay = bays["trishaw_bay_%d" % [0, 3, 5][i]]
		assert(bay.is_equal_approx(xf * Vector3((i - 1) * 2.5, 0.2, 0)))
	assert(shelter.find_children("*", "CollisionShape3D", true, false).size() == 1)
	for lod in shelter.get_children():
		assert(material(lod).emission_texture.resource_path.ends_with("trail_atlas_emissive.png"))

	var controlled = [kiosk]
	for suffix in ["", "_lod1"]:
		var path = world.TROLLEY_STOP % suffix
		var sign = load(path).instantiate()
		world.add_child(sign)
		if suffix.is_empty():
			world._dress("stop", xf, sign, path, LANTERN)
			assert(world.anchors.stop.board_point.is_equal_approx(xf * Vector3(0, 0, -1.2)))
			assert(world.anchors.stop.light.is_equal_approx(xf * Vector3(0, 2.76, 0)))
		else:
			world._night_map(sign, LANTERN)
		var paint = material(sign)
		assert(paint.albedo_texture.resource_path.ends_with("/trolley_albedo.png"))
		assert(paint.emission_texture.resource_path == LANTERN)
		controlled.append(paint)
	assert(world.pooled_marks == 3)
	for level in [0.0, 1.0, 0.0]:
		world._apply_emissive_level(level)
		for paint in controlled:
			assert(is_equal_approx(paint.emission_energy_multiplier, level * paint.get_meta("base_e")))
	print("Sunday stops passed. Six imported surfaces, five docks, three trishaw bays, light maps and night transitions.")
	return true
