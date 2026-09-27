# Focused KGMU traffic check; no full world build or GPU capture required.
# Run: XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s ../tools/check_airport.gd
extends SceneTree

class FlatWorld:
	extends Node3D
	func ground(p: Vector2) -> Vector3:
		return Vector3(p.x, 2.0, p.y)

var bad := 0

func ok(label: String, condition: bool, detail: String):
	print("%-15s %s %s" % [label, "ok" if condition else "FAIL", detail])
	bad += int(not condition)

func _initialize():
	var main := FlatWorld.new()
	root.add_child(main)
	var airport: Node3D = load("res://world/airport.gd").new()
	main.add_child(airport)
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var ap := Transform3D(Basis.IDENTITY, Vector3(4518.0, 2.0, -37.0))
	airport.setup(main, main, data, ap)
	await process_frame
	ok("runway 01/19", airport.runway.size() >= 8 and airport._threshold_a.distance_to(airport._threshold_b) > 1000.0,
		"%d vertices; length %.0f m" % [airport.runway.size(), airport._threshold_a.distance_to(airport._threshold_b)])
	ok("aircraft", airport.moving != null and airport.static_planes.size() == 8 and airport.airliners.size() == 2,
		"moving=%s ramp=%d approach=%d" % [airport.moving != null, airport.static_planes.size(), airport.airliners.size()])
	var centre: Array = airport.find_children("RunwayCentreline_*", "MeshInstance3D", true, false)
	var threshold: Array = airport.find_children("ThresholdBar_*", "MeshInstance3D", true, false)
	var tie: Array = airport.find_children("TieDownMark_*", "MeshInstance3D", true, false)
	var papi: Array = airport.find_children("PAPI_*", "MeshInstance3D", true, false)
	ok("surface marks", centre.size() > 20 and threshold.size() == 16 and tie.size() == 8 and papi.size() == 8,
		"centre=%d threshold=%d tie-down=%d PAPI=%d" % [centre.size(),threshold.size(),tie.size(),papi.size()])
	var departures := ["taxi_out", "line_up", "takeoff", "climb"]
	var valid := true
	for s in departures:
		var pose: Dictionary = airport._trajectory(s, 0.8)
		valid = valid and pose.position.is_finite() and pose.heading.length() > 0.0
	var liftoff: Dictionary = airport._trajectory("takeoff", 0.95)
	var landing: Dictionary = airport._trajectory("landing", 0.95)
	ok("flight path", valid and liftoff.position.y > 40.0 and landing.position.y < 10.0,
		"takeoff y=%.1f landing y=%.1f" % [liftoff.position.y, landing.position.y])
	var starts_at_apron: bool = airport._trajectory("taxi_out", 0.0).position.distance_to(airport._at_ground(airport._taxi_start)) < 1.0
	var ends_near_runway: bool = airport._taxi_end.distance_to(airport._threshold_a) < 1000.0
	var supported: bool = airport.taxi_route.size() > 12
	var route_m := 0.0
	for i in range(1, airport.taxi_route.size()):
		var q: Vector2 = airport.taxi_route[i]
		route_m += q.distance_to(airport.taxi_route[i-1])
		var best := INF
		for line in data.taxiways:
			for j in range(1, line.size()):
				var a := Vector2(line[j-1][0],line[j-1][1])
				var b := Vector2(line[j][0],line[j][1])
				best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q,a,b)))
		supported = supported and best < 3.1
	var taxi_end: Dictionary = airport._trajectory("taxi_out", 1.0)
	var line_start: Dictionary = airport._trajectory("line_up", 0.0)
	ok("taxi route", starts_at_apron and ends_near_runway and supported and route_m < 600.0 and taxi_end.position.distance_to(line_start.position) < 0.1,
		"%d waypoints on OSM taxiways, %.0f m apron-to-01/19" % [airport.taxi_route.size(), route_m])
	airport.state = "taxi_out"
	airport.state_clock = airport.STATE_TIMES["taxi_out"] - 0.01
	airport._process(0.02)
	ok("schedule", airport.state == "line_up" and airport.state_clock < 0.1, "taxi_out -> %s" % airport.state)
	var lights_off: bool = airport.runway_lights.size() == 12 and airport.runway_lights.all(func(x): return not x.visible)
	# Night is read from main.env in the live scene; the test exercises the
	# visibility threshold through the dedicated API used by that process path.
	airport.set_night(1.0)
	var lights_on: bool = airport.runway_lights.all(func(x): return x.visible)
	airport.set_night(0.0)
	ok("night lights", lights_off and lights_on and airport.runway_lights.all(func(x): return not x.visible),
		"%d approach threshold lights toggle" % airport.runway_lights.size())
	print("AIRPORT %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(bad)
