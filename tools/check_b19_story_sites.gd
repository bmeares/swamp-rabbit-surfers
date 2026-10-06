# Run with fresh XDG_DATA_HOME, --headless --path game --script ../tools/check_b19_story_sites.gd -- --quality=Low.
# Actual contact and interaction checks; never run against a player's userdata.
extends SceneTree
const GROUND_RAY = preload("res://world/ground_ray.gd")
var failures: Array[String] = []
var host: Node
var world: Node
var player: Node

func check(ok: bool, message: String):
	if not ok:
		failures.append(message)
		push_error(message)

func _initialize(): call_deferred("run")

func inspect_site(id: String, at: Vector3, bridge := false):
	check(at.is_finite(), id + ": finite destination")
	if not at.is_finite(): return
	player.position = at + Vector3.UP * .15
	world.terrain.cam.global_position = at + Vector3.UP
	for frame in 60: await physics_frame
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * .5, at - Vector3.UP * 1.0, 1)
	ray.exclude = [player.get_rid()]
	var hit := GROUND_RAY.intersect(space, ray)
	check(not hit.is_empty(), id + ": collider supports destination")
	if hit.is_empty(): return
	check(absf(hit.position.y-at.y) < .3 and hit.normal.y > .65, id + ": walkable footing matches destination " + str(hit.position))
	var capsule := CapsuleShape3D.new()
	capsule.radius = .36
	capsule.height = 1.8
	var shape := PhysicsShapeQueryParameters3D.new()
	shape.shape = capsule
	shape.collision_mask = 1
	shape.exclude = [player.get_rid()]
	shape.transform.origin = hit.position + Vector3.UP * 1.0
	check(space.intersect_shape(shape, 1).is_empty(), id + ": standing capsule has clearance")
	check(host.content._dry(at), id + ": destination is dry")
	if not bridge:
		check(world._poly_at(Vector2(at.x,at.z)).is_empty(), id + ": outside building footprint")
	print("STORY_SITE ", id, " destination=", at, " support=", hit.position)

func run():
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	world = host.get_node("World")
	player = host.me()
	player.set_physics_process(false)
	host.content.set_physics_process(false)
	host.content.set_process(false)
	host.content.zones_enabled = false
	host.save.quests = {}
	host.save.done = []
	host.save.story_completed = ["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_tima_daycare", "q_mary_parade"]
	host.econ[1] = host.save
	for id in host.content.story_places:
		var at: Vector3 = host.content.place("story:" + id)
		await inspect_site(id, at, id == "tour_bridge")
	for q in host.content.data.quests.values():
		if not q.get("story", false): continue
		for index in q.steps.size():
			var sp: Dictionary = q.steps[index]
			if sp.type not in ["service", "concert"]: continue
			host.save.quests = {q.id: {"step":index,"n":0.0}}
			var at: Vector3 = host.content.place(sp.place)
			player.position = at + Vector3.UP * .15
			check(host.lifestyle.civic_target(player) == q.id, q.id + ": interact at physical destination")
			var marks: Array = host.content.story_marks()
			var guided := at
			if sp.type == "concert" and host.content.npcs.has(q.giver): guided = host.content.npcs[q.giver].global_position
			check(not marks.is_empty() and marks[0].xz.distance_to(Vector2(guided.x,guided.z)) < .1, q.id + ": guidance matches interaction site")
	host.save.quests = {}
	host.content.spawn_npcs()
	for frame in 3: await physics_frame
	host.content._settle_npcs()
	for id in host.content.npcs:
		var npc: Node3D = host.content.npcs[id]
		if npc.get_meta("story", false):
			await inspect_site("npc:" + id, npc.global_position)
			var doorway: Dictionary = host.lifestyle.entry(player)
			print("STORY_NPC_ENTRY ", id, " competing_doorway=", doorway.get("id", "none"))
	print("B19_STORY_SITES ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures)
	quit(int(not failures.is_empty()))
