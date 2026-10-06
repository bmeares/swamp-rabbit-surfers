extends SceneTree
# Finds flat, dry, obstacle-free ground near each b30 game anchor.
# godot --headless --path game --script ../tools/probe_b30_sites.gd
var host: Node
# quest, district index (-1 story), step, footprint radius, max relief, clear height, min distance
const SITES := [
	["q_shannon_tour", -1, 1, 7.5, 2.0, 14.0, 8.0],
	["q_tima_daycare", -1, 0, 7.0, 0.9, 4.0, 6.0],
	["q_knox_district", -1, 0, 7.0, 0.9, 4.0, 0.0],
	["q_knox_district", 0, 0, 13.0, 1.2, 5.0, 0.0],
	["q_world_unity_welcome", -1, 4, 13.0, 1.2, 5.0, 20.0],
	["q_world_reedy_field_notes", -1, 4, 7.0, 2.0, 12.0, 0.0],
	["q_world_reedy_field_notes", 0, 0, 8.0, 2.0, 14.0, 0.0],
	["q_knox_district", 0, 0, 13.0, 1.2, 5.0, 0.0, "story:conference_plan"],
	["q_knox_district", 0, 0, 13.0, 1.4, 5.0, 0.0, "story:tour_bridge"],
	["q_knox_district", 0, 0, 13.0, 1.4, 5.0, 0.0, "story:tour_falls"],
]

func _pos2(v) -> Vector2:
	if v is Transform3D: return Vector2(v.origin.x, v.origin.z)
	if v is Vector3: return Vector2(v.x, v.z)
	if v is Vector2: return v
	return Vector2.INF

func _trees(world, c: Vector2, r: float) -> int:
	var n: int = world.trees_near(c, r).size()
	var forest: Dictionary = world.forest_data(c, r)
	for id in forest:
		for v in forest[id]:
			if _pos2(v).distance_to(c) < r: n += 1
	return n

func _initialize(): call_deferred("run")

func run():
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	var player = host.me()
	var swim = root.get_node("Interact").swim
	for site in SITES:
		var q: Dictionary = host.content.data.quests[site[0]]
		var sp: Dictionary = q.steps[site[2]] if int(site[1]) < 0 else q.district_practice.activities[int(site[1])]
		var anchor: Vector3 = host.world_missions._place(site[7] if site.size() > 7 else sp.place)
		for i in 600:
			player.global_position = anchor + Vector3.UP
			player.velocity = Vector3.ZERO
			await physics_frame
			if i > 240: break
		var space = player.get_world_3d().direct_space_state
		var best := []
		var r: float = site[3]
		var step := 4.0
		var world = host.get_node("World")
		if site == SITES[0]:
			var sample: Dictionary = world.forest_data(Vector2(anchor.x, anchor.z), 60.0)
			for id in sample:
				print("B30_FOREST sample ", id, " ", typeof(sample[id][0]) if not sample[id].is_empty() else -1, " ", sample[id].slice(0, 1))
				break
		for ring in range(0, 22):
			for k in maxi(1, ring * 6):
				var a := TAU * float(k) / float(maxi(1, ring * 6))
				var off := Vector2(cos(a), sin(a)) * ring * step
				if off.length() < float(site[6]): continue
				var ok := _trees(world, Vector2(anchor.x + off.x, anchor.z + off.y), r + 2.5) == 0
				var lo := INF
				var hi := -INF
				var blocked := 0
				var x := -r
				while x <= r and ok:
					var z := -r
					while z <= r and ok:
						if Vector2(x, z).length() <= r + 0.01:
							var xz := Vector2(anchor.x + off.x + x, anchor.z + off.y + z)
							var g: float = host.ground(xz).y
							lo = minf(lo, g)
							hi = maxf(hi, g)
							if float(swim.water_at(xz).get("depth", 0.0)) > 0.05: ok = false
							var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(xz.x, g + float(site[5]), xz.y), Vector3(xz.x, g - 1.0, xz.y), 1, [player.get_rid()]))
							if not hit.is_empty() and hit.position.y > g + 0.35: blocked += 1
						z += 2.0
					x += 2.0
				if ok and hi - lo <= float(site[4]) and blocked == 0:
					best = [off, hi - lo]
					break
			if not best.is_empty(): break
		print("B30_SITE %s %s %s %s offset %s relief %s" % [site[0], str(site[1]), sp.activity, site[7] if site.size() > 7 else "", str(best[0].round()) if not best.is_empty() else "NONE", str(best[1]) if not best.is_empty() else "-"])
	quit()
