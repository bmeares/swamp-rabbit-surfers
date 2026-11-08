extends SceneTree
# Check the real ambient policy and traffic scheduler without building a city.
class Host extends Node3D:
	var party_session := true
	var env: Node
	var coop: Node
	var local_count := 4
	func local_riders() -> Array: return range(local_count)
class Settings extends Node:
	var render_resolution := "Auto"
class Views extends Node:
	var shared := false
	func effective_shared() -> bool: return shared
class Competition extends Node:
	var active := true
	var racers: Dictionary = {}
	func engaged() -> bool: return active
	func _riders() -> Dictionary: return racers

var checks := 0
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	checks += 1
	if not ok: failures += 1
	print("B89_AMBIENT ", "PASS " if ok else "FAIL ", label)
func run():
	for child in root.get_children(): child.process_mode = Node.PROCESS_MODE_DISABLED
	var host := Host.new(); root.add_child(host)
	host.env = Settings.new(); host.add_child(host.env)
	host.coop = Views.new(); host.add_child(host.coop)
	var party := Competition.new(); party.name = "Party"; host.add_child(party)
	for id in ["local1", "local2", "local3", "local4", "bot5", "bot6"]:
		var actor := Node3D.new(); host.add_child(actor)
		actor.position = Vector3(float(party.racers.size()) * 25.0, 0, 0)
		party.racers[id] = actor
	var crowd: Node = load("res://crowd/crowd.gd").new(); crowd.enabled = false
	host.add_child(crowd); crowd.main = host
	crowd._refresh_party_ambient(1.0)
	check(crowd._party_ambient, "Auto four-view competition enables ambient scheduling")
	check(crowd.ambient_party_distance_squared(Vector2(125, 0)) == 0.0, "far CPU contestant remains inside the full-detail area")
	check(crowd.ambient_party_distance_squared(Vector2(60, 0)) == 0.0, "space between contestants remains full detail")
	check(crowd.ambient_party_distance_squared(Vector2(-12, 0)) == 0.0 and is_equal_approx(crowd.ambient_party_distance_squared(Vector2(-13, 0)), 1.0), "12m safety padding covers motion between refreshes")
	host.party_session = false; crowd._refresh_party_ambient(1.0)
	check(crowd.ambient_party_distance_squared(Vector2(500, 0)) == -1.0, "Story restores ordinary ambient scheduling")
	host.party_session = true; host.env.render_resolution = "Native"; crowd._refresh_party_ambient(1.0)
	check(not crowd._party_ambient, "explicit Native keeps ordinary ambient detail")
	host.env.render_resolution = "Auto"; host.local_count = 2; crowd._refresh_party_ambient(1.0)
	check(not crowd._party_ambient, "two local views keep ordinary ambient detail")
	host.local_count = 4; host.coop.shared = true; crowd._refresh_party_ambient(1.0)
	check(not crowd._party_ambient, "shared camera keeps ordinary ambient detail")
	host.coop.shared = false; party.active = false; crowd._refresh_party_ambient(1.0)
	check(not crowd._party_ambient, "leaving competition restores ordinary scheduling")
	party.active = true; crowd._refresh_party_ambient(1.0)
	var traffic_code := GDScript.new()
	traffic_code.source_code = """extends "res://crowd/traffic.gd"
var elapsed := 0.0
var updates := 0
func _closure_any() -> bool: return false
func _rebuild(_pos: Vector2): pass
func _audio(_dt: float, _pos: Vector2): pass
func _far_mm(_dt: float): pass
func _drive(_car: Dictionary, dt: float, _obs: Array, _scan := false):
	elapsed += dt
	updates += 1
"""
	check(traffic_code.reload() == OK, "real traffic scheduler fixture compiles")
	var traffic: Node = traffic_code.new(); traffic.crowd = crowd
	traffic._census_t = 10000.0; traffic._ev_hooked = true
	var car := {"id": 0, "dead": false, "xz": Vector2(400, 0), "node": null, "far_dt": 0.0}
	traffic.cars.append(car)
	var original_hz := Engine.physics_ticks_per_second
	for hz in [30, 60]:
		Engine.physics_ticks_per_second = hz
		traffic.elapsed = 0.0; traffic.updates = 0; traffic._frame = 0; car.far_dt = 0.0
		for frame in hz * 2: traffic.tick(1.0 / float(hz), Vector2.ZERO)
		check(traffic.updates == 10 and is_equal_approx(traffic.elapsed, 2.0), "far traffic advances all elapsed time at5Hz with%dHz physics" % hz)
		traffic.elapsed = 0.0; traffic.updates = 0; traffic._frame = 0; car.far_dt = 0.0
		car.xz = Vector2(400, 0)
		traffic.tick(1.0 / float(hz), Vector2.ZERO)
		car.xz = Vector2.ZERO # a nearby contestant must get the pending far interval too
		traffic.tick(1.0 / float(hz), Vector2.ZERO)
		check(traffic.updates == 1 and is_equal_approx(traffic.elapsed, 2.0 / float(hz)), "entering near area retains accumulated elapsed time at%dHz" % hz)
		car.xz = Vector2(400, 0)
	Engine.physics_ticks_per_second = original_hz
	check(traffic.party_ambient_rate(-1, 30.0) == 30.0 and traffic.party_ambient_rate(10000, 30.0) == 10.0 and traffic.party_ambient_rate(20000, 2.5) == 2.5, "policy keeps ordinary near rate and never increases existing distant rates")
	traffic.free(); host.free()
	print("B89_AMBIENT_RESULT checks=", checks, " failures=", failures)
	quit(int(failures > 0))
