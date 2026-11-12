extends SceneTree
# b93 root-cause regression: a player who fast-travels to the far places (the ones the first world tour photographed
# with no ground: KGMU, Swamp Rabbit Cafe, the Cultural Corridor, the Zoo, Cleveland Park, the Springer tunnel, a
# neighbourhood) arrives on drawn, solid ground once the game's own gate (main.travel_pending) opens.
# The tour's void was its driver: it moved the rider by hand and, from the Paris Mountain summit on, the rider (the
# world's only streaming focus) was not where the camera was. This check travels as the map does (main.teleport).
#   tools/run_check.sh --timeout=600 check_b93_far_travel
var checks := 0
var failures := 0
var host: Node
func check(ok: bool, text: String, detail: Variant = ""):
	checks += 1; failures += int(not ok)
	print("B93_TRAVEL ", "PASS " if ok else "FAIL ", text, " ", detail)
func _initialize(): call_deferred("run")
func frames(n := 3):
	for i in n: await process_frame
func run():
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-far-travel.json"; root.add_child(host); await frames(2)
	host.save.free_play = true; host.save.new_slot = false; host.save.done = ["q_mike_pizza"]; host.save.story_completed = ["q_mike_pizza"]; host.save.owned = ["bike"]
	await host.begin(false)
	var deadline := Time.get_ticks_msec() + 400000
	while not (host.world_ready and host.me() != null and host.content != null) and Time.get_ticks_msec() < deadline: await process_frame
	check(host.world_ready and host.me() != null, "Story world boots")
	if not host.world_ready or host.me() == null: quit(1); return
	if host.menus.title_ui: host.menus.hide_title()
	var world: Node = host.get_node("World")
	var terrain: Node = world.terrain
	var rider: Node3D = host.me()
	var S: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
	var L: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json"))
	var lm := {}
	for x: Dictionary in L: lm[x.id] = Vector2(float(x.x), float(x.z))
	var sp := func(k: String) -> Vector2: return Vector2(float(S[k].xz[0]), float(S[k].xz[1]))
	# The tour's own order: the far north first (the summit the old driver never left), then the places it showed bare.
	var places := [["paris-summit", lm.paris_mountain_fire_tower_ruin + Vector2(10, 10)], ["kgmu", lm.kgmu_downtown_airport], ["springer-tunnel", sp.call("springer_west_mouth")],
		["swamp-rabbit-cafe", lm.swamp_rabbit_cafe + Vector2(15, 15)], ["cultural-corridor", lm.cultural_corridor], ["zoo-gate", lm.greenville_zoo_gate + Vector2(0, 20)],
		["cleveland-park", sp.call("world_cleveland_meadow")], ["hood-west-greenville", sp.call("daycare_west_greenville")]]
	for p: Array in places:
		var xz: Vector2 = p[1]
		var began := Time.get_ticks_msec()
		host.teleport(Vector3(xz.x, 0, xz.y))
		await frames(2)
		var started: bool = host.travel_pending
		while host.travel_pending and Time.get_ticks_msec() - began < 60000: await process_frame
		var gate_ms := Time.get_ticks_msec() - began
		var at: Vector3 = rider.global_position
		check(started and not host.travel_pending and gate_ms < host.TRAVEL_HARD_TIMEOUT_MS, p[0] + ": the travel gate opens by itself (no watchdog)", [gate_ms, "ms"])
		check(Vector2(at.x, at.z).distance_to(xz) < 3.0, p[0] + ": the rider is at the destination", [snappedf(at.x, .1), snappedf(at.z, .1)])
		check(world.ring_progress(xz, host.LANDING_RADIUS, false) >= 1.0, p[0] + ": the landing ring's tiles are built when the gate opens")
		var model: float = terrain.height(at.x, at.z)
		if terrain.t3d:
			var loc := Vector2i((Vector2(at.x, at.z) / terrain._reg_m).floor())
			var drawn := float(terrain.t3d.data.get_height(at))
			check(terrain._is_on(loc) and is_finite(drawn) and absf(drawn - model) < 0.3, p[0] + ": Terrain3D has the region under the rider and draws the ground there", [loc, snappedf(drawn, .01), snappedf(model, .01)])
			var focus: Array = get_nodes_in_group("collide_focus")
			check(not focus.is_empty() and focus[0] == rider and Vector2(terrain.cam.global_position.x, terrain.cam.global_position.z).distance_to(xz) < 70.0, p[0] + ": terrain streams round the rider (the streaming focus travelled too)")
		for i in 45: await physics_frame
		var after: Vector3 = rider.global_position
		var query := PhysicsRayQueryParameters3D.create(after + Vector3.UP * 30.0, after + Vector3.DOWN * 60.0)
		if rider is CollisionObject3D: query.exclude = [rider.get_rid()]
		var hit := rider.get_world_3d().direct_space_state.intersect_ray(query)
		check(not hit.is_empty() and after.y > float(hit.position.y) - 0.3 and after.y < float(hit.position.y) + 3.0 and after.y > terrain.height(after.x, after.z) - 1.0, p[0] + ": solid ground under the rider after 1.5 s of play (no fall)", [snappedf(after.y, .01), snappedf(float(hit.position.y), .01) if hit else "no hit"])
	print("B93_TRAVEL RESULT checks=", checks, " failures=", failures)
	host.free(); await frames()
	quit(int(failures > 0))
