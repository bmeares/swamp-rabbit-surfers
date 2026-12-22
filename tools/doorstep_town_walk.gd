extends SceneTree
# Second step of tools/doorstep_town.py: goes to every street door it has found painted on a downtown block and keeps one for
# each block, the door nearest to the middle of the front that faces the street, if she can really stand there: pavement at
# the height of the door, the wall right before her with nothing in between, out of the carriageway, and no shop or home of
# its own within reach, and nothing moves her away from there. Writes game/data/content/street_doors.json {doors: {block: [x, z, nx, nz] of the brass plate}}.
#   tools/doorstep_town.py && tools/run_check.sh --fps --timeout=600 doorstep_town_walk
const PAINTED := "res://../build/street_doors_painted.json"
const OUT := "res://data/content/street_doors.json"
const TURNED := .9           # a door on another side of the house does not count
const LEVEL := .30           # m between the pavement and the foot of the painted door
const OTHERS_M := 5.0
var main: Node

func _initialize(): call_deferred("run")

func run():
	load("res://world/env.gd").save_quality("Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()              # builds the city at once
	await process_frame
	main.menus.hide_title()
	root.disable_3d = false
	while not main.world_ready or main.me() == null: await process_frame
	for i in 30: await physics_frame
	var w: Node = main.get_node("World")
	var life: Node = main.lifestyle
	var others: Array = life.all_entries().filter(func(v): return v.kind != "visit").map(func(v): return Vector2(v.x, v.z))
	var painted: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PAINTED))
	var blocks: Array = w.dt_list.filter(func(b): return painted.has(b.slug) and not w.dt_skip.has(b.slug) and not w.dt_whole.has(b.slug) and not w.dt_hero_skins.has(b.slug))
	blocks.sort_custom(func(a, b): return [int(a.tile[0]), int(a.tile[1])] < [int(b.tile[0]), int(b.tile[1])])
	var kept := {}
	var why := {}
	for b in blocks:
		var middle := Vector2(b.position[0], b.position[2])
		var front := facade_edge(b.footprint, middle, w._road_dir(middle), w)
		if front.is_empty(): continue
		var doors: Array = painted[b.slug].filter(func(d): return Vector2(d[2], d[3]).dot(front[1]) > TURNED)
		doors.sort_custom(func(a, c): return Vector2(a[0], a[1]).distance_to(front[0]) < Vector2(c[0], c[1]).distance_to(front[0]))
		var no := "no door on the front"
		for d in doors.slice(0, 4):
			no = await blocked(w, Vector2(d[0], d[1]), Vector2(d[2], d[3]), float(d[4]), others)
			if no != "": continue
			kept[b.slug] = [snappedf(d[0], .01), snappedf(d[1], .01), snappedf(d[2], .001), snappedf(d[3], .001)]
			break
		why[no] = int(why.get(no, 0)) + 1
	var lines := PackedStringArray()
	for slug in kept: lines.append("\t\"%s\": %s" % [slug, JSON.stringify(kept[slug])])
	FileAccess.open(OUT, FileAccess.WRITE).store_string("{\n\"_doc\": \"Street doors downtown where somebody answers the bell (content/doorstep.gd): x, z of the brass plate and the way the wall faces. Made by tools/doorstep_town.py and tools/doorstep_town_walk.gd.\",\n\"doors\": {\n" + ",\n".join(lines) + "\n}\n}\n")
	print("STREET DOORS %d of %d blocks | %s" % [kept.size(), blocks.size(), why])
	quit()

# What is wrong with this door, "" when nothing is.
func blocked(w: Node, at: Vector2, out: Vector2, base: float, others: Array) -> String:
	for q: Vector2 in others:
		if q.distance_to(at) < OTHERS_M: return "a shop or a home of its own"
	if w.in_carriageway(at + out * .75) or w.in_carriageway(at + out * 1.5): return "in the road"
	var p: Node3D = main.me()
	var spot: Vector3 = main.ground(at + out * 1.2)
	if not spot.is_finite() or absf(spot.y - base) > 6.0: return "no ground"
	if Vector2(p.global_position.x, p.global_position.z).distance_to(at) > 60.0:
		p.global_position = spot + Vector3.UP * .1
		for i in 40: await physics_frame
	for i in 6: await physics_frame
	if main.content.near_restaurant(spot) != "": return "a shop or a home of its own"
	spot = main.ground(at + out * .9)
	if absf(spot.y - base) > LEVEL: return "not level"
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var wall := Vector3(at.x, spot.y, at.y)
	var n := Vector3(out.x, 0, out.y)
	for up in [.6, 1.38]:
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(wall + n * 2.6 + Vector3.UP * up, wall - n * .6 + Vector3.UP * up, 1, [p.get_rid()]))
		if hit.is_empty() or absf((hit.position - wall).dot(n)) > .22: return "something in front of the wall" if not hit.is_empty() else "no wall"
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = CapsuleShape3D.new()
	room.shape.radius = .32
	room.shape.height = 1.6
	room.transform.origin = wall + n * .8 + Vector3.UP * .95
	room.exclude = [p.get_rid()]
	if not space.intersect_shape(room, 1).is_empty(): return "no room to stand"
	p.global_position = main.ground(at + out) + Vector3.UP * .1
	p.velocity = Vector3.ZERO
	for i in 30: await physics_frame
	return "" if Vector2(p.global_position.x, p.global_position.z).distance_to(at + out) < .5 else "she cannot stay there"

# The facade edge of footprint ring set `rings` (centroid c) that faces `face` best (long enough for a door):
# [door (edge midpoint), outward normal], or [] when none.
# b40 POLISH2: with the world given, a door whose zone would reach into a carriageway (a mass fronting straight onto a lane)
# slides along its edge, or moves to the next best edge, so the zone stays on the sidewalk side.
static func facade_edge(rings: Array, c: Vector2, face: Vector2, w: Node = null) -> Array:
	var cands := []
	for ring in rings:
		for i in ring.size() - 1:
			var a := Vector2(ring[i][0], ring[i][1])
			var b := Vector2(ring[i + 1][0], ring[i + 1][1])
			var L := a.distance_to(b)
			if L < 2.4: continue
			var n := Vector2((b - a).y, -(b - a).x) / L
			var mid := (a + b) * 0.5
			if (mid - c).dot(n) < 0.0: n = -n
			cands.append([n.dot(face) * 2.0 + minf(L, 12.0) / 24.0, a, b, n, L])
	if cands.is_empty(): return []
	cands.sort_custom(func(x, y): return x[0] > y[0])
	var top: Array = cands[0]
	if w == null or not w.has_method("in_carriageway"):
		return [(top[1] + top[2]) * 0.5, top[3]]
	for e in cands:
		var L: float = e[4]
		for t in [0.5, 0.35, 0.65, 0.2, 0.8, 0.1, 0.9]:
			if L * minf(t, 1.0 - t) < 0.8 and t != 0.5: continue  # the door stays on the facade, in from a corner
			var d: Vector2 = (e[1] as Vector2).lerp(e[2], t)
			var n: Vector2 = e[3]
			if not w.in_carriageway(d + n * 0.75) and not w.in_carriageway(d + n * 1.5):
				return [d, n]
	return [(top[1] + top[2]) * 0.5, top[3]]
