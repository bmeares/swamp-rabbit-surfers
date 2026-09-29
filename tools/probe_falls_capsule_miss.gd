# Paired known-good / failing-site CharacterBody capsule and ray controls.
extends SceneTree

const SITES := [
	{"id":"known_core","xz":Vector2(-23.7664337,91.6598434)},
	{"id":"gis_18_terrain_miss","xz":Vector2(-79.5,-104.1)},
	{"id":"gis_19_walk_miss","xz":Vector2(-34.9,-88.6)},
]

func _owner(hit: Dictionary) -> String:
	return str(hit.collider.get_path()) if hit.get("collider") is Node else "none"

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var rider := CharacterBody3D.new()
	rider.collision_layer = 2
	rider.collision_mask = 1
	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	col.shape = capsule
	rider.add_child(col)
	root.add_child(rider)
	for site: Dictionary in SITES:
		var p: Vector2 = site.xz
		var expected: float = world.ground_y(p)
		var camera := Vector3(p.x,expected+2.0,p.y)
		var tile := Vector2i(floori(p.x/world.TILE),floori(p.y/world.TILE))
		if not world._built.has(tile): world._build_tile(tile)
		world.terrain.cam.global_position = camera
		world.terrain.stream(p)
		world.update_colliders([camera])
		if world.terrain.t3d:
			world.terrain.t3d.get_collision().update(true)
		for frame in 8: await physics_frame
		var rays := []
		for back in [false,true]:
			var query := PhysicsRayQueryParameters3D.create(Vector3(p.x,expected+4.0,p.y),
				Vector3(p.x,expected-5.0,p.y))
			query.collision_mask = 1
			query.hit_back_faces = back
			var hit := root.get_world_3d().direct_space_state.intersect_ray(query)
			rays.append({"backfaces":back,"owner":_owner(hit),"y":hit.position.y if hit else null})
		var start := Vector3(p.x,expected+3.9,p.y)
		rider.global_position = start
		await physics_frame
		var long_hit := rider.move_and_collide(Vector3.DOWN*6.0)
		var long_result := {"owner":str(long_hit.get_collider().get_path()) if long_hit != null and long_hit.get_collider() is Node else "none",
			"normal":long_hit.get_normal() if long_hit != null else null,
			"foot_y":rider.global_position.y-0.9,"moved_m":start.y-rider.global_position.y}
		rider.global_position = start
		await physics_frame
		var short_result := {"owner":"none","steps":0,"foot_y":null,"normal":null}
		for step in 12:
			var short_hit := rider.move_and_collide(Vector3.DOWN*0.5)
			short_result.steps = step+1
			if short_hit != null:
				short_result.owner = str(short_hit.get_collider().get_path()) if short_hit.get_collider() is Node else "none"
				short_result.foot_y = rider.global_position.y-0.9
				short_result.normal = short_hit.get_normal()
				break
			await physics_frame
		print("FALLS_CAPSULE_CONTROL id=%s xz=%s expected_y=%.6f layer=%d mask=%d radius=%.2f height=%.2f physics_ticks=%d terrain_mode=%s rays=%s long=%s short=%s" % [
			site.id,p,expected,rider.collision_layer,rider.collision_mask,capsule.radius,capsule.height,
			Engine.physics_ticks_per_second,
			world.terrain.t3d.collision_mode if world.terrain.t3d else "none",
			rays,long_result,short_result])
	quit()
