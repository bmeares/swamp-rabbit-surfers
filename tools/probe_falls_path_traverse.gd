# Rider-sized CharacterBody traversal of every authored Falls Park path.
extends SceneTree

const STEP_M := 1.0
const CLIMB_M := 0.35
const DROP_M := 6.0
const HALF_HEIGHT_M := 0.9

func _initialize() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.trim_prefix("--out=")
	if output.is_empty():
		push_error("FALLS_TRAVERSE needs --out=PATH")
		quit(2)
		return
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/falls_district.json"))
	var routes := _routes(plan, world.falls)
	if "--control-only" in OS.get_cmdline_user_args():
		routes = routes.filter(func(route):return route.kind == "control")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--route="):
			var requested: String = arg.trim_prefix("--route=")
			routes = routes.filter(func(route):return String(route.id).begins_with(requested))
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
	var built := {}
	var records := []
	var contacts := []
	var failures := []
	var max_gap := {"metres": 0.0}
	var max_up := {"metres": 0.0}
	var max_down := {"metres": 0.0}
	for route: Dictionary in routes:
		var samples := _samples(route.points,0.12 if route.kind == "pedestrian_stair" else STEP_M)
		var completed := 0
		var previous_foot := NAN
		var local_failures := []
		var resets := 0
		var reset_next := false
		for i in samples.size():
			var p: Vector2 = samples[i]
			var expected: float = world.ground_y(p)
			if not is_finite(expected):
				var failure := {"route":route.id,"index":i,"xz":[p.x,p.y],"reason":"nonfinite_ground_y",
					"surface_tag":"unknown"}
				local_failures.append(failure)
				failures.append(failure)
				reset_next = true
				previous_foot = NAN
				continue
			var k := Vector2i(floori(p.x/world.TILE),floori(p.y/world.TILE))
			if not built.has(k):
				if not world._built.has(k): world._build_tile(k)
				built[k] = true
			var camera := Vector3(p.x,expected+2.0,p.y)
			world.terrain.cam.global_position = camera
			if i == 0 or i % 16 == 0:
				world.terrain.stream(p)
				world.update_colliders([camera])
				if world.terrain.t3d:
					world.terrain.t3d.get_collision().update(true)
				for frame in 4:
					await physics_frame
			else:
				await physics_frame
			if i == 0 or reset_next:
				# Resume after a recorded discontinuity so every later segment is
				# still tested. The route itself remains FAIL and the reset is logged.
				if i > 0: resets += 1
				rider.global_position = Vector3(p.x,expected+3.0+HALF_HEIGHT_M,p.y)
				# Synchronize the new route start with PhysicsServer before moving.
				await physics_frame
				reset_next = false
			else:
				# Walk along the current floor first. A 0.35 m step sweep is only
				# needed if the slide actually stops at a riser; lifting on every
				# tick makes Godot's floor recovery look like an overhead block.
				var toward := Vector2(p.x-rider.global_position.x,p.y-rider.global_position.z)
				rider.velocity = Vector3(toward.x,0,toward.y)*float(Engine.physics_ticks_per_second)
				rider.move_and_slide()
				rider.velocity = Vector3.ZERO
				var rise: KinematicCollision3D = null
				var block: KinematicCollision3D = null
				if Vector2(rider.global_position.x,rider.global_position.z).distance_to(p) > 0.07:
					rise = rider.move_and_collide(Vector3.UP*CLIMB_M)
					var remainder := Vector2(p.x-rider.global_position.x,p.y-rider.global_position.z)
					block = rider.move_and_collide(Vector3(remainder.x,0,remainder.y))
				if Vector2(rider.global_position.x,rider.global_position.z).distance_to(p) > 0.07:
					var failure := {"route":route.id,"index":i,"xz":[p.x,p.y],"reason":"horizontal_block",
						"body_xz":[rider.global_position.x,rider.global_position.z],
						"block_owner":str(block.get_collider().get_path()) if block != null and block.get_collider() is Node else "none",
						"block_normal":block.get_normal() if block != null else null,
						"block_travel":block.get_travel() if block != null else null,
						"rise_owner":str(rise.get_collider().get_path()) if rise != null and rise.get_collider() is Node else "none",
						"rise_normal":rise.get_normal() if rise != null else null,
						"rise_travel":rise.get_travel() if rise != null else null,
						"surface_tag":_surface_tag(route,p,str(block.get_collider().get_path()) if block != null and block.get_collider() is Node else "none")}
					local_failures.append(failure)
					failures.append(failure)
					reset_next = true
					previous_foot = NAN
					continue
			# Terrain3D and concave walk shapes can be skipped by a single 6 m
			# CharacterBody sweep even when a direct ray and shorter sweeps hit.
			# Keep the same 6 m reach while advancing by at most 0.5 m per tick.
			var hit: KinematicCollision3D = null
			var settle_steps := 0
			for settle in 12:
				var candidate: KinematicCollision3D = rider.move_and_collide(Vector3.DOWN*0.5)
				settle_steps = settle+1
				if candidate != null:
					hit = candidate
					break
				await physics_frame
			var ray_query := PhysicsRayQueryParameters3D.create(Vector3(p.x,expected+3.0,p.y),
				Vector3(p.x,expected-6.0,p.y))
			ray_query.exclude = [rider.get_rid()]
			var ray := root.get_world_3d().direct_space_state.intersect_ray(ray_query)
			var ray_owner := str(ray.collider.get_path()) if ray.get("collider") is Node else "none"
			if hit == null or hit.get_normal().dot(Vector3.UP) < 0.4:
				var failure := {"route":route.id,"index":i,"xz":[p.x,p.y],"reason":"no_support_6m_incremental" if hit == null else "downward_non_support_contact",
					"expected_y":expected,"body_y":rider.global_position.y,
					"owner":str(hit.get_collider().get_path()) if hit != null and hit.get_collider() is Node else "none",
					"sweep_chunks":settle_steps,"ray_owner":ray_owner,
					"ray_y":ray.position.y if not ray.is_empty() else null,
					"surface_tag":_surface_tag(route,p,ray_owner)}
				local_failures.append(failure)
				failures.append(failure)
				reset_next = true
				previous_foot = NAN
				continue
			var foot := rider.global_position.y-HALF_HEIGHT_M
			var gap := maxf(0.0,expected-foot)
			var owner := str(hit.get_collider().get_path()) if hit.get_collider() is Node else "none"
			var tag := _surface_tag(route,p,owner)
			if gap > float(max_gap.metres):
				max_gap = {"metres":gap,"route":route.id,"index":i,"xz":[p.x,p.y],"foot_y":foot,
					"expected_y":expected,"owner":owner,"surface_tag":tag}
			if is_finite(previous_foot):
				var change := foot-previous_foot
				if change > float(max_up.metres):
					max_up = {"metres":change,"route":route.id,"index":i,
						"from_xz":[samples[i-1].x,samples[i-1].y],"to_xz":[p.x,p.y],
						"owner":owner,"surface_tag":tag}
				if -change > float(max_down.metres):
					max_down = {"metres":-change,"route":route.id,"index":i,
						"from_xz":[samples[i-1].x,samples[i-1].y],"to_xz":[p.x,p.y],
						"owner":owner,"surface_tag":tag}
			previous_foot = foot
			completed += 1
			contacts.append({"route":route.id,"index":i,"xz":[p.x,p.y],"expected_y":expected,
				"foot_y":foot,"owner":owner,"surface_tag":tag,"sweep_chunks":settle_steps,
				"ray_owner":ray_owner,"ray_y":ray.position.y if not ray.is_empty() else null})
			if gap > 0.05:
				var failure := {"route":route.id,"index":i,"xz":[p.x,p.y],"reason":"foot_below_drawn_support",
					"gap_m":gap,"foot_y":foot,"expected_y":expected,
					"owner":owner,"surface_tag":tag}
				local_failures.append(failure)
				failures.append(failure)
		var start: Vector2 = samples[0]
		var end: Vector2 = samples[-1]
		records.append({"id":route.id,"kind":route.kind,
			"rider_requires_dismount":route.kind == "pedestrian_stair",
			"start_xz":[start.x,start.y],"end_xz":[end.x,end.y],
			"samples":samples.size(),"inspected":samples.size(),"completed":completed,
			"resets_after_failure":resets,"failures":local_failures})
		print("FALLS_PATH id=%s kind=%s samples=%d completed=%d failures=%d" % [
			route.id,route.kind,samples.size(),completed,local_failures.size()])
	var authored: int = plan.paths.filter(func(p):return p.name == "Falls Park Trail").size()
	var report := {"schema":5,"method":"CharacterBody3D capsule radius .35m height 1.8m; <=1m authored path segments, <=0.12m pedestrian stair segments (rider stops/dismounts); swept 0.35m climb, swept horizontal, up to twelve 0.5m downward sweeps with physics frames; direct ray at each contact; resets only after recorded local failure",
		"authored_falls_paths":authored,"routes":records,"route_count":records.size(),
		"samples":records.reduce(func(a,r):return a+int(r.samples),0),
		"planned_route_samples":records.filter(func(r):return r.kind != "control").reduce(func(a,r):return a+int(r.samples),0),
		"completed":records.reduce(func(a,r):return a+int(r.completed),0),
		"max_downward_gap":max_gap,"max_upward_step":max_up,"max_downward_step":max_down,
		"contacts":contacts,"failures":failures}
	var file := FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify(report)+"\n")
	file.close()
	print("FALLS_PATH_SUMMARY authored=%d routes=%d samples=%d completed=%d failures=%d max_gap=%.4f max_up=%.4f max_down=%.4f" % [
		authored,report.route_count,report.samples,report.completed,failures.size(),
		float(max_gap.metres),float(max_up.metres),float(max_down.metres)])
	quit(int(not failures.is_empty()))

func _routes(plan: Dictionary, falls: Transform3D) -> Array:
	var routes := []
	var control_a: Vector3 = falls*Vector3(24,0,0)
	var control_b: Vector3 = falls*Vector3(24,0,2)
	routes.append({"id":"control_falls_core_24","kind":"control",
		"points":[[control_a.x,control_a.z],[control_b.x,control_b.z]]})
	for path: Dictionary in plan.paths:
		if path.name == "Falls Park Trail":
			routes.append({"id":path.id,"kind":path.kind,"points":path.pts})
	for feature: Dictionary in plan.features:
		if feature.id == "paul_b_ellis_overlook":
			routes.append({"id":"paul_b_ellis_pedestrian_approach","kind":"pedestrian_stair",
				"points":feature.approach_xz})
			var reverse_points: Array = feature.approach_xz.duplicate(true)
			reverse_points.reverse()
			routes.append({"id":"paul_b_ellis_pedestrian_return","kind":"pedestrian_stair",
				"points":reverse_points})
	var arc := []
	for i in 55:
		var t := -53.0/90.0 + (106.0/90.0)*float(i)/54.0
		var local := Vector3(90.0*sin(t),0.0,90.0*(1.0-cos(t)))
		var p: Vector3 = falls*local
		arc.append([p.x,p.z])
	var first := Vector2(float(arc[0][0]),float(arc[0][1]))
	var second := Vector2(float(arc[1][0]),float(arc[1][1]))
	var before := first+(first-second).normalized()*10.0
	var penultimate := Vector2(float(arc[-2][0]),float(arc[-2][1]))
	var last := Vector2(float(arc[-1][0]),float(arc[-1][1]))
	var after := last+(last-penultimate).normalized()*10.0
	routes.append({"id":"liberty_east_approach","kind":"bridge_approach","points":[[before.x,before.y],arc[0]]})
	routes.append({"id":"liberty_bridge_deck","kind":"bridge","points":arc})
	routes.append({"id":"liberty_west_approach","kind":"bridge_approach","points":[arc[-1],[after.x,after.y]]})
	routes.append({"id":"west_overlook_to_great_lawn","kind":"landmark",
		"points":[[-54.0,78.8],[-60.0,85.0],[-68.0,94.0],[-76.8,101.0]]})
	routes.append({"id":"lower_lawn_to_falls","kind":"landmark",
		"points":[[58.0,62.0],[52.0,67.0],[44.0,72.0],[35.0,75.0]]})
	return routes

func _surface_tag(route: Dictionary, p: Vector2, owner: String) -> String:
	# The physical owner wins; use authored route and landmark positions when
	# Terrain3D supports a drawn path. Both values are retained per contact.
	var label := owner.to_lower()
	if route.kind == "pedestrian_stair":
		return "authored_stair_rider_dismount"
	if "steps" in label or "stair" in label:
		return "authored_stair"
	if "terrace" in label or "garden_stone_edge" in label:
		return "terrace_edge"
	if route.kind == "bridge":
		return "bridge_deck"
	if route.kind == "bridge_approach":
		return "bridge_approach_ramp"
	if p.distance_to(Vector2(-110.7,-132.0)) < 7.0:
		return "authored_stair_vicinity"
	if p.distance_to(Vector2(-49.4,81.0)) < 9.0:
		return "terrace_vicinity"
	if route.kind == "landmark":
		return "lawn_or_overlook_path"
	if "walk_collision" in label or "trail" in label:
		return "authored_path"
	return "path_on_terrain"

func _samples(points: Array, spacing := STEP_M) -> Array:
	var out := []
	for i in points.size():
		var p := Vector2(float(points[i][0]),float(points[i][1]))
		if i == 0:
			out.append(p)
			continue
		var previous: Vector2 = out[-1]
		var count := maxi(1,ceili(previous.distance_to(p)/spacing))
		for j in range(1,count+1):
			out.append(previous.lerp(p,float(j)/float(count)))
	return out
