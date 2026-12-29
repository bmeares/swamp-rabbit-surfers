# Run with godot --headless --path game -s ../tools/check_sunday_zoo.gd.
# Load the delivered GLBs and the zoo script against a known one-metre drop.
extends SceneTree

const DIR := "res://assets/v2/landmarks/"
const GATE := "greenville_zoo_gate"
const RABBIT := "rusty_the_rabbit"

class Fixture extends Node3D:
	var players: Node3D
	func ground(p: Vector2, _under: bool, _lift: bool) -> Vector3:
		return Vector3(p.x, -1.0, p.y)

var failures := 0

func check(ok: bool, description: String):
	if not ok:
		failures += 1
		push_error(description)

# The courtyard road is behind Rusty. Check the GLB's front marker against
# the actual Reedy centerline, including after a new map import.
func check_rusty(asset: Node3D, landmarks: Array) -> void:
	var marker: Node3D = asset.find_child("front_reference",true,false)
	check(marker != null, "Rusty front marker")
	if marker == null: return
	var lm: Dictionary = landmarks.filter(func(row): return row.id == RABBIT).front()
	var base := Vector2(lm.x,lm.z)
	var point := Vector2.INF
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	for line in world.river:
		for i in range(1, line.size()):
			var a := Vector2(line[i-1][0],line[i-1][1])
			var b := Vector2(line[i][0],line[i][1])
			var q := Geometry2D.get_closest_point_to_segment(base,a,b)
			if q.distance_squared_to(base) < point.distance_squared_to(base):
				point = q
	var front := Vector2(marker.position.x,marker.position.z).rotated(deg_to_rad(lm.heading_deg))
	var alignment := front.normalized().dot(base.direction_to(point))
	print("Rusty toward Reedy ",point," alignment ",alignment)
	check(not lm.get("heading_auto",false) and alignment > .99, "Rusty should face the river")

func _initialize():
	run.call_deferred()

func run():
	var host := Fixture.new()
	root.add_child(host)
	var world := Node3D.new()
	world.name = "World"
	host.add_child(world)
	var gate := Node3D.new()
	gate.name = GATE
	world.add_child(gate)
	var landmarks: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json"))
	for lm in landmarks:
		if lm.id == GATE:
			gate.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(-lm.heading_deg)), Vector3(lm.x,0,lm.z))
	for id in [GATE, GATE + "_lod1", RABBIT]:
		var asset: Node3D = load(DIR + id + ".glb").instantiate()
		var collisions := asset.find_children("*","CollisionShape3D",true,false)
		check(collisions.size() == (1 if id == RABBIT else 15), id + " collision count")
		if id == RABBIT:
			check_rusty(asset, landmarks)
		else:
			for marker in ["sign", "bench_0", "ticket_window", "entrance", "uplight_5", "lamp_5"]:
				check(asset.find_child(marker,true,false) != null, id + " " + marker)
		if id == GATE:
			gate.add_child(asset)
		else:
			asset.free()
	var zoo: Node3D = load("res://world/zoo.gd").new()
	zoo.main = host
	host.add_child(zoo)
	zoo.set_process(false)
	zoo.build()
	await physics_frame
	await physics_frame
	for duplicate in ["TicketBooth","TicketGlass","TicketRoof","EntryTurnstile","EntryTurnstileArm"]:
		check(zoo.find_child(duplicate+"*",true,false) == null,"duplicate " + duplicate)
	var ramp := zoo.get_node_or_null("ZooEntranceApproach")
	check(ramp is StaticBody3D,"missing approach ramp")
	if ramp is StaticBody3D:
		var space := gate.get_world_3d().direct_space_state
		var foot := Vector3(1189.84,-0.89,-25.84)
		var top := gate.transform * Vector3(0,0.088,-9.05)
		for x in [-1.9,0,1.9]:
			for i in 24:
				var p: Vector3 = foot.lerp(top,(i+.5)/24.0) + gate.basis.x * x
				var ray := PhysicsRayQueryParameters3D.create(p+Vector3.UP,p-Vector3.UP)
				var hit := space.intersect_ray(ray)
				check(hit.get("collider") == ramp and absf(hit.position.y-p.y)<0.01,"ramp gap at %s"%p)
	for person in zoo.get_children():
		check(not person.has_meta("lod1"), "unowned visitor rig on %s" % person.name)
	zoo.clear()
	await process_frame
	check(zoo.get_node_or_null("ZooEntranceApproach") == null,"ramp did not unload")
	host.queue_free()
	await process_frame
	print("SUNDAY_ZOO ", "PASS" if failures == 0 else "FAIL %d" % failures)
	quit(int(failures != 0))
