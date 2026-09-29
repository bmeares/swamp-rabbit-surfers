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
		"%d vertices; length %.0f m, taxi join %.0f m" % [airport.runway.size(), airport._runway_m, airport._taxi_join_m])
	ok("aircraft", airport.moving != null and airport.static_planes.size() == 8 and airport.airliners.size() == 2,
		"moving=%s ramp=%d approach=%d" % [airport.moving != null, airport.static_planes.size(), airport.airliners.size()])
	var centre: Array = airport.find_children("RunwayCentreline_*", "MeshInstance3D", true, false)
	var asphalt: MeshInstance3D = airport.get_node_or_null("RunwayAsphaltSurface")
	var edges: Array = airport.find_children("RunwayEdge*Surface", "MeshInstance3D", true, false)
	var painted_numbers: Array = airport.find_children("PaintedRunwayNumber_*", "MeshInstance3D", true, false)
	var taxi_asphalt: Array = airport.find_children("TaxiwayA_*", "MeshInstance3D", true, false)
	var taxi_centre: Array = airport.find_children("TaxiwayACentre_*", "MeshInstance3D", true, false)
	var touchdown: Array = airport.find_children("TouchdownZone_*", "MeshInstance3D", true, false)
	var threshold: Array = airport.find_children("ThresholdBar_*", "MeshInstance3D", true, false)
	var tie: Array = airport.find_children("TieDownMark_*", "MeshInstance3D", true, false)
	var papi: Array = airport.find_children("PAPI_*", "MeshInstance3D", true, false)
	var hold_bars: Array = airport.find_children("TaxiHoldShort_*", "MeshInstance3D", true, false)
	var hold_sign: Node = airport.find_child("KGMU_HoldShortSign_01_19", true, false)
	var numbers: Array = airport.find_children("RunwayNumber_*", "Label3D", true, false)
	var number_axis: Vector2 = (airport._threshold_b-airport._threshold_a).normalized()
	var numeral_facing := numbers.size() == 2
	if numeral_facing:
		numeral_facing = numbers[0].basis.y.dot(Vector3(number_axis.x,0,number_axis.y)) > 0.99 and numbers[0].basis.z.dot(Vector3.UP) > 0.99
		numeral_facing = numeral_facing and numbers[1].basis.y.dot(Vector3(-number_axis.x,0,-number_axis.y)) > 0.99 and numbers[1].basis.z.dot(Vector3.UP) > 0.99
		numeral_facing = numeral_facing and numbers[0].get_meta("painted_ref") == "19" and numbers[1].get_meta("painted_ref") == "01"
	var posts: Array = airport.find_children("RampFencePost_*", "MeshInstance3D", true, false)
	var fuel: Node = airport.find_child("KGMU_FuelTruck", true, false)
	var tug: Node = airport.find_child("KGMU_RampTug", true, false)
	var crew: Array = airport.find_children("KGMU_RampCrew_*", "Node3D", true, false)
	ok("surface marks", asphalt != null and asphalt.mesh.get_faces().size() >= 900 and edges.size() == 2 and painted_numbers.size() >= 14 and taxi_asphalt.size() > 20 and taxi_centre.size() == taxi_asphalt.size() and centre.size() > 20 and threshold.size() == 16 and touchdown.size() == 24 and tie.size() == 8 and papi.size() == 8 and hold_bars.size() == 4 and hold_sign != null,
		"draped faces=%d edges=%d painted strokes=%d taxiway A=%d centre=%d threshold=%d TDZ=%d tie-down=%d PAPI=%d hold=%d" % [asphalt.mesh.get_faces().size() if asphalt else 0,edges.size(),painted_numbers.size(),taxi_asphalt.size(),centre.size(),threshold.size(),touchdown.size(),tie.size(),papi.size(),hold_bars.size()])
	ok("ramp context", numeral_facing and posts.size() == 12 and fuel != null and tug != null and crew.size() == 4 and crew.all(func(n): return n.get_child_count() > 0),
		"runway numbers=%d fence posts=%d fuel truck=%s tug=%s crew=%d" % [numbers.size(),posts.size(),fuel != null,tug != null,crew.size()])
	var perimeter: MultiMeshInstance3D = airport.get_node_or_null("KGMU_PerimeterPosts")
	var trees: MultiMeshInstance3D = airport.get_node_or_null("KGMU_TreeCrowns")
	ok("airport edge",perimeter != null and perimeter.multimesh.instance_count >= 120 and trees != null and trees.multimesh.instance_count >= 60,
		"perimeter posts=%d tree-line crowns=%d" % [perimeter.multimesh.instance_count if perimeter else 0,trees.multimesh.instance_count if trees else 0])
	var departures := ["taxi_out", "line_up", "takeoff", "climb"]
	var valid := true
	for s in departures:
		var pose: Dictionary = airport._trajectory(s, 0.8)
		valid = valid and pose.position.is_finite() and pose.heading.length() > 0.0
	var liftoff: Dictionary = airport._trajectory("takeoff", 0.95)
	var landing: Dictionary = airport._trajectory("landing", 0.95)
	ok("flight path", valid and liftoff.position.y > 40.0 and landing.position.y < 10.0,
		"takeoff y=%.1f landing y=%.1f" % [liftoff.position.y, landing.position.y])
	var max_lateral := 0.0
	for phase in ["takeoff","landing"]:
		for step in range(1,10):
			var pose: Dictionary = airport._trajectory(phase,step/10.0)
			var q := Vector2(pose.position.x,pose.position.z)
			var lateral := INF
			for i in range(1,airport.runway.size()):
				lateral = minf(lateral,q.distance_to(Geometry2D.get_closest_point_to_segment(q,airport.runway[i-1],airport.runway[i])))
			max_lateral = maxf(max_lateral,lateral)
	var line_end: Dictionary = airport._trajectory("line_up",1.0)
	var takeoff_start: Dictionary = airport._trajectory("takeoff",0.0)
	var landing_end: Dictionary = airport._trajectory("landing",1.0)
	var taxi_in_start: Dictionary = airport._trajectory("taxi_in",0.0)
	ok("runway alignment",max_lateral < 0.1 and line_end.position.distance_to(takeoff_start.position) < 0.1 and landing_end.position.distance_to(taxi_in_start.position) < 0.1,
		"max lateral %.2f m; joins %.2f / %.2f m" % [max_lateral,line_end.position.distance_to(takeoff_start.position),landing_end.position.distance_to(taxi_in_start.position)])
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
