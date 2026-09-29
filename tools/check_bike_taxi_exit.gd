# Focused P18 live check: a rider can leave an active Bike Taxi ride by using it
# again and lands on open, collider-backed ground beside the vehicle.
# Run from game/: godot --headless --path . -s ../tools/check_bike_taxi_exit.gd
extends SceneTree

const GROUND_RAY = preload("res://world/ground_ray.gd")

func _initialize() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	for i in 3: await physics_frame
	var crowd: Node = root.get_node("Crowd")
	var taxi: Node3D = crowd.pedicab
	var p: CharacterBody3D = main.me()
	var world: Node3D = main.get_node("World")
	if taxi.cabs.is_empty():
		print("BIKE_TAXI_EXIT FAIL no cabs")
		quit(1)
		return
	var cab: Dictionary = taxi.cabs[0]
	var before_bucks: int = maxi(100, int(main.econ.get(1, {}).get("bucks", 0)))
	main.econ[1].bucks = before_bucks
	p.parked = true
	p.mode = "walk"
	p.global_position = main.ground(cab.xz) + Vector3.UP
	world.terrain.stream(cab.xz)
	world.stream([cab.xz], -1.0)
	for i in 16: await physics_frame
	cab.state = "wait"
	cab.v = 0.0
	taxi.job = {"cab": cab, "dest": "falls_park", "dest_name": "Falls Park", "state": "wait", "t": 0.0}
	p.parked = false
	var boarded: bool = taxi.use(p)
	for i in 12: await physics_frame
	var aboard: bool = boarded and taxi.job.get("state") == "ride" and p.parked and p.hold_clip == "sit"
	var exit_input: bool = taxi.use(p)
	for i in 16: await physics_frame
	var q := Vector2(p.global_position.x, p.global_position.z)
	var ground: Vector3 = main.ground(q)
	var ray := PhysicsRayQueryParameters3D.create(ground + Vector3.UP * 8.0, ground + Vector3.DOWN * 6.0)
	ray.exclude = [p.get_rid()]
	var hit: Dictionary = GROUND_RAY.intersect(main.get_world_3d().direct_space_state, ray)
	var support: bool = not hit.is_empty() and absf(hit.position.y - ground.y) < 1.0 and hit.normal.y > 0.65
	var clearance: float = q.distance_to(cab.xz)
	var open: bool = world._poly_at(q).is_empty() and not world._under_landmark(q) and not world._on_street(q)
	var finished: bool = taxi.job.is_empty() and not p.parked and p.hold_clip == "" and cab.state == "return"
	var fare_ok: bool = taxi.last_fare == 20 and int(main.econ[1].bucks) == before_bucks - 20
	var pass_: bool = aboard and exit_input and finished and open and support and clearance >= 2.0 and fare_ok
	print("BIKE_TAXI_EXIT %s boarded=%s aboard=%s exit_input=%s finished=%s open=%s support=%s clearance=%.2f fare=%d bucks=%d->%d exit=%s cab=%s" % [
		"PASS" if pass_ else "FAIL", boarded, aboard, exit_input, finished, open, support,
		clearance, taxi.last_fare, before_bucks, int(main.econ[1].bucks), p.global_position.snappedf(0.1), cab.xz.snappedf(0.1)])
	quit(0 if pass_ else 1)
