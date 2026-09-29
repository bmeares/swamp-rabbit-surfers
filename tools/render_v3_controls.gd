# Optional v3 review poses for render_stills.gd. Parent calls:
#   await load("res://../tools/render_v3_controls.gd").run(self)
# after the standard pose loop, before quit(). All names are v3_* and obey --only.
extends RefCounted
const FOCUS = preload("res://world/focus.gd")

static func _frame(h, at: Vector3, look: Vector3, fov := 62.0):
	h.cam.fov = fov
	h.cam.global_transform = Transform3D(Basis.looking_at(look-at, Vector3.UP), at)
	h.cam.make_current()

static func _rider(h, mode: String, anchor: Vector2):
	h.p.mode = mode
	h.p.global_position = h.g(anchor) + Vector3.UP * 0.12
	h.p.rotation = Vector3(0,0.4,0)
	h.p.speed = 0.0
	h.p.velocity = Vector3.ZERO
	h.p.parked = false
	h.p.visual.visible = true
	await h.frames(50)  # let the body find the terrain before freezing its pose
	# GodotPhysics can miss a streamed Terrain3D face; pose evidence uses the sampled surface.
	h.p.global_position = h.g(anchor) + Vector3.UP * 0.06
	h.p.parked = true
	h.p.speed = 3.0 if mode != "jetpack" else 0.0
	h.p.throttle = 1.0 if mode != "jetpack" else 0.0
	await h.frames(12)
	var look: Vector3 = h.p.global_position + Vector3.UP * 1.35
	_frame(h, look + Vector3(-2.3,0.9,-2.6), look, 62.0)

static func _event_pose(h, ev: Node, id: String) -> bool:
	ev.festival_override = id
	ev.refresh()
	var props: Array = ev.props.get(id, [])
	if id not in ev.active or props.is_empty():
		push_error("v3 render: %s did not activate or create props" % id)
		return false
	var pick: Node3D = null
	var preferred := "food_tent" if id == "fall_for_greenville" else ("art_pedestal" if id == "artisphere" else ("booth_tent" if id == "saturday_market" else ("parade_float" if id == "christmas_parade" else "")))
	var order := [preferred, "stage", "food_tent", "booth_tent", "ice_rink", "parade_float", "marcher", "string_lights", "stadium_lights", "barrier", "fireworks"]
	for kind in order:
		var matching := props.filter(func(n): return n.get_meta("kind") == kind)
		if not matching.is_empty():
			pick = matching[int(matching.size()/2)]
			if kind in ["food_tent","booth_tent"]:
				for n in matching.slice(int(matching.size()*0.30),int(matching.size()*0.65)):
					if n.find_child("EventSign",true,false):
						pick = n
						break
		if pick: break
	if pick == null:
		push_error("v3 render: %s has no staged prop" % id)
		return false
	var center: Vector3 = pick.global_position
	var at: Vector3
	var look := center + Vector3.UP * 1.8
	var place: Dictionary = ev.defs[id].get("place", {})
	if place.has("main_st"):
		var path: PackedVector2Array = ev.main_st_path(place.main_st)
		var along: Array = ev.path_at(path, ev.path_len(path) * 0.48)
		var q: Vector2 = along[0]
		var dir: Vector2 = along[1]
		if id == "christmas_parade":
			var nearest := INF
			for i in range(1,path.size()):
				var projected := Geometry2D.get_closest_point_to_segment(Vector2(center.x, center.z), path[i-1], path[i])
				if projected.distance_squared_to(Vector2(center.x,center.z)) < nearest:
					nearest = projected.distance_squared_to(Vector2(center.x,center.z))
					q = projected
					dir = (path[i]-path[i-1]).normalized()
			at = h.g(q + dir * 12.0 + dir.orthogonal() * 3.2) + Vector3.UP * 2.4
			look = center + Vector3.UP * 1.9
		elif id == "fall_for_greenville":
			# The counter and valance face local -Z. Stand among the customers so
			# food, signing and the next stalls read at pedestrian scale.
			at = pick.global_transform * Vector3(2.5,2.0,-6.0)
			look = center + Vector3.UP * 1.5
		else:
			# Look diagonally into a near signed stall; the centerline bus gantries
			# otherwise hide the market and Artisphere in the evidence frame.
			var nearest := INF
			for i in range(1,path.size()):
				var projected := Geometry2D.get_closest_point_to_segment(Vector2(center.x,center.z),path[i-1],path[i])
				if projected.distance_squared_to(Vector2(center.x,center.z)) < nearest:
					nearest = projected.distance_squared_to(Vector2(center.x,center.z))
					q = projected
					dir = (path[i]-path[i-1]).normalized()
			var side := 1.0 if (Vector2(center.x,center.z)-q).dot(dir.orthogonal()) >= 0.0 else -1.0
			at = h.g(q - dir * 7.0 + dir.orthogonal() * side * 0.8) + Vector3.UP * 2.2
			look = center + Vector3(dir.x,0,dir.y) * 2.0 + Vector3.UP * 1.6
	elif id == "drive_game_night":
		var stadium: Node3D = h.main.get_node("World").landmarks.get("fluor_field")
		if stadium:
			at = stadium.global_transform * Vector3(16,5,66)
			look = stadium.global_transform * Vector3(0,1,11)
		else:
			center = h.main.lm.fluor_field
			at = center + Vector3(16,5,66)
			look = center + Vector3(0,1,11)
	elif id == "ice_on_main":
		at = center + Vector3(-18,7,-19)
		look = center + Vector3.UP * 1.0
	elif id == "jazz_fest":
		# Stage and front-row audience use its local -Z, irrespective of the
		# plaza's world rotation. Keep the eye outside the nearby terrace roof.
		at = pick.global_transform * Vector3(11.0,3.2,-12.0)
		look = center + Vector3.UP * 2.1
	elif id == "holiday_lights":
		var bridge: Vector3 = h.main.lm.liberty_bridge
		at = bridge + Vector3(-35,4,-18)
		look = bridge + Vector3(12,2,0)
	else:
		at = center + Vector3(19, 13, 21)
		look = center + Vector3.UP * 1.5
	var space: PhysicsDirectSpaceState3D = h.main.get_world_3d().direct_space_state
	if not place.has("main_st") and id not in ["drive_game_night", "ice_on_main", "jazz_fest", "holiday_lights", "new_year_fireworks"]:
		var best_score := INF
		for offset in [Vector3(24,14,0), Vector3(-24,14,0), Vector3(0,14,24), Vector3(0,14,-24),
				Vector3(32,22,0), Vector3(-32,22,0), Vector3(0,22,32), Vector3(0,22,-32)]:
			var candidate: Vector3 = center + offset
			var ray := PhysicsRayQueryParameters3D.create(candidate, look)
			var hit: Dictionary = space.intersect_ray(ray)
			var score := 1000.0 if not hit.is_empty() and hit.position.distance_to(look) >= 3.0 else 0.0
			for step in range(1,10):
				var sample_: Vector3 = candidate.lerp(look, step / 10.0)
				score += h.main.get_node("World").trees_near(Vector2(sample_.x,sample_.z),6.0).size()
			if score < best_score:
				best_score = score
				at = candidate
	h.pose(at, look, 49.0 if id in ["ice_on_main","jazz_fest"] else 62.0)
	# The generic pose parks a hidden rider near the lens, preserving streaming.
	return true

static func run(h):
	var modes := ["bike", "ebike", "skates", "trishaw", "jetpack"]
	var event_ids := ["fall_for_greenville", "artisphere", "jazz_fest", "drive_game_night", "ice_on_main", "christmas_parade", "holiday_lights", "new_year_fireworks", "saturday_market"]
	var names := ["v3_selector", "v3_bike_lights_front", "v3_bike_lights_rear", "v3_ebike_lights_front", "v3_ebike_lights_rear",
		"v3_storm_main", "v3_storm_falls", "v3_snow_main", "v3_snow_falls", "v3_airport_ramp", "v3_airport_landing", "v3_airport_short_final",
		"v3_airport_runway_01", "v3_airport_night", "v3_airport_taxi", "v3_airport_fbo", "v3_airport_road_sign", "v3_airport_airliner",
		"v3_airport_lena", "v3_plane_free_spawn", "v3_boundary_bike", "v3_zoo_entry", "v3_zoo_giraffe",
		"v3_zoo_giraffe_west", "v3_zoo_giraffe_close", "v3_zoo_giraffe_candidate", "v3_zoo_giraffe_east",
		"v3_zoo_deck", "v3_zoo_asia", "v3_zoo_asia_candidate", "v3_zoo_asia_leopard",
		"v3_zoo_asia_panda", "v3_zoo_asia_orangutan", "v3_zoo_overview", "v3_zoo_lagoon", "v3_zoo_ektopia"]
	for mode in modes: names.append("v3_helmet_" + mode)
	for id in event_ids: names.append("v3_event_" + id)
	if not names.any(func(n): return h.want(n)): return
	var p: Node3D = h.p
	var ev: Node = h.root.get_node_or_null("Events")
	var weather: Node = h.root.get_node_or_null("Weather")
	var old := {"mode": p.mode, "position": p.global_position, "rotation": p.rotation, "visible": p.visual.visible,
		"parked": p.parked, "free": p.free_play, "allowed": p.allowed.duplicate(), "cam": h.cam.global_transform, "fov": h.cam.fov,
		"season": h.main.env.season, "hour": h.main.env.hour, "hide_ui": h.hide_ui,
		"override": ev.festival_override if ev else "", "weather": weather.forced if weather else null,
		"save_free": h.main.save.get("free_play", false), "had_free": h.main.save.has("free_play")}
	h.main.save.free_play = true  # temporary scene state; never write the Mac's save/settings
	p.free_play = true
	p.allowed = ["walk", "bike", "ebike", "skates", "trishaw", "jetpack", "plane"]
	var cafe: Vector3 = h.main.lm.swamp_rabbit_cafe
	var stage := Vector2(cafe.x+25.0,cafe.z+18.0)
	if h.want("v3_selector"):
		h.state("fall",17.5)
		await _rider(h,"bike",stage)
		p.parked = false
		h.hide_ui = false
		Input.action_press("cycle_mode")
		await h.settle(1.5)
		h.shot("v3_selector")
		Input.action_release("cycle_mode")
		p.selector.hide_selector()
		p.parked = true
		h.hide_ui = true
	if h.want("v3_boundary_bike"):
		h.state("fall",16.0)
		var furman: Vector3 = h.main.lm.furman_lake
		var far := Vector2(furman.x-2000.0,furman.z-2000.0)
		var edge: Vector2 = FOCUS.nearest(far,12.0)
		var outside := Vector2.INF
		for radius in [16.0,24.0,32.0]:
			for k in 16:
				var candidate: Vector2 = edge+Vector2.from_angle(TAU*float(k)/16.0)*radius
				if not FOCUS.contains(candidate):
					outside = candidate
					break
			if outside.is_finite(): break
		if outside.is_finite():
			var outward: Vector2 = (outside-edge).normalized()
			await _rider(h,"bike",edge)
			p.global_position = h.g(outside)+Vector3.UP*0.6
			p.rotation.y = atan2(-outward.x,-outward.y)
			p.speed = 0.0
			p.velocity = Vector3.ZERO
			p.parked = false
			p.visual.visible = true
			# Offset toward the open lawn: the prior straight-behind view put a
			# near vista trunk across the minimap on the right edge of the shot.
			_frame(h,h.g(outside+outward*6.5+outward.orthogonal()*14.0)+Vector3.UP*3.0,
				p.global_position+Vector3.UP*1.4,60.0)
			h.hide_ui = false
			# The startup Rabbit Bucks greeting is unrelated to this boundary
			# proof and otherwise sits under the warning throughout the shot.
			h.main.msg = ""
			await h.frames(50)
			h.shot("v3_boundary_bike")
			p.parked = true
			h.hide_ui = true
	if ["v3_zoo_entry","v3_zoo_giraffe","v3_zoo_giraffe_west","v3_zoo_giraffe_close","v3_zoo_giraffe_candidate","v3_zoo_giraffe_east","v3_zoo_deck","v3_zoo_asia","v3_zoo_asia_candidate","v3_zoo_asia_leopard","v3_zoo_asia_panda","v3_zoo_asia_orangutan","v3_zoo_overview","v3_zoo_lagoon","v3_zoo_ektopia"].any(func(n): return h.want(n)):
		h.state("spring",12.0)
		var gate := Vector2(1177.4,-20.6)
		p.global_position = h.g(gate)+Vector3.UP
		p.parked = true
		h.hide_ui = true
		await h.frames(90)
		var zoo: Node3D = h.main.zoo
		if not zoo._built: zoo.build()
		for frame in [
			["v3_zoo_entry",Vector2(1187.0,0.0),Vector2(1184.0,-19.0),54.0,2.3,2.4],
			["v3_zoo_giraffe",Vector2(1318.0,-193.0),Vector2(1310.0,-199.0),40.0,3.6,2.6],
			["v3_zoo_giraffe_west",Vector2(1288.0,-188.0),Vector2(1311.0,-199.0),43.0,6.7,3.4],
			["v3_zoo_giraffe_close",Vector2(1317.0,-197.0),Vector2(1311.0,-200.0),49.0,4.2,2.8],
			["v3_zoo_giraffe_candidate",Vector2(1303.0,-186.0),Vector2(1311.0,-198.0),37.0,4.1,2.5],
			["v3_zoo_giraffe_east",Vector2(1318.0,-193.0),Vector2(1310.0,-199.0),40.0,3.6,2.6],
			["v3_zoo_deck",Vector2(1309.0,-193.0),Vector2(1311.0,-197.0),47.0,6.0,5.0],
			["v3_zoo_asia",Vector2(1368.0,-227.0),Vector2(1369.0,-241.0),43.0,6.0,1.5],
			["v3_zoo_asia_candidate",Vector2(1370.0,-231.0),Vector2(1369.0,-241.0),35.0,6.0,1.5],
			["v3_zoo_asia_leopard",Vector2(1358.0,-228.0),Vector2(1359.0,-244.0),36.0,5.2,1.5],
			["v3_zoo_asia_panda",Vector2(1369.0,-229.0),Vector2(1369.0,-244.0),35.0,4.8,1.0],
			["v3_zoo_asia_orangutan",Vector2(1380.0,-229.0),Vector2(1379.0,-250.0),37.0,5.5,2.4],
			["v3_zoo_lagoon",Vector2(1187.0,-201.0),Vector2(1190.0,-210.0),54.0,3.4,0.8],
			["v3_zoo_ektopia",Vector2(1148.0,-151.0),Vector2(1148.0,-177.0),48.0,2.6,2.1]]:
			if not h.want(frame[0]): continue
			var at: Vector3 = h.g(frame[1])+Vector3.UP*float(frame[4])
			var look: Vector3 = h.g(frame[2])+Vector3.UP*float(frame[5])
			h.pose(at,look,frame[3])
			await h.settle(1.2)
			h.shot(frame[0])
		if h.want("v3_zoo_overview"):
			var overview_at: Vector3 = h.g(Vector2(1200,-45))+Vector3.UP*220.0
			var overview_look: Vector3 = h.g(Vector2(1250,-156))+Vector3.UP*2.0
			h.pose(overview_at,overview_look,70.0)
			await h.settle(1.2)
			h.shot("v3_zoo_overview")
	for mode in modes:
		var name: String = "v3_helmet_" + mode
		if not h.want(name): continue
		h.state("fall",15.0)
		await _rider(h,mode,stage)
		h.hide_ui = true
		await h.settle(1.5)
		h.shot(name)
	for mode in ["bike", "ebike"]:
		for view in ["front", "rear"]:
			var name := "v3_%s_lights_%s" % [mode, view]
			if not h.want(name): continue
			h.state("fall",20.0)
			await _rider(h,mode,stage)
			var look: Vector3 = p.global_position + Vector3.UP * 1.2
			_frame(h, look + (Vector3(2.4,0.65,-3.5) if view == "front" else Vector3(2.4,0.65,3.5)), look, 63.0)
			await h.settle(2.0)
			h.shot(name)
	for weather_name in ["thunderstorm", "snow"]:
		for place in ["main", "falls"]:
			var name := "v3_%s_%s" % ["storm" if weather_name == "thunderstorm" else "snow", place]
			if not h.want(name): continue
			h.state("winter" if weather_name == "snow" else "summer", 14.0 if weather_name == "snow" else 17.0, weather_name)
			if weather_name == "snow":
				weather.snow_cover = 0.65
				weather.cur = weather.TARGET.snow.duplicate()
				weather._derive()
			var center: Vector3 = h.main.lm.main_street if place == "main" else h.main.lm.falls_park
			h.pose(h.g(Vector2(center.x+22,center.z+18))+Vector3.UP*5.0, h.g(Vector2(center.x,center.z))+Vector3.UP*1.5, 62.0)
			h.hide_ui = true
			await h.settle(8.0 if weather_name == "snow" else 4.0)
			# Weather._derive writes weather_snow to the renderer. The runtime
			# global_shader_parameter_get API is editor-only on Metal.
			if weather_name == "snow" and weather.snow <= 0.5:
				push_error("v3 render: snow shader cover did not reach target")
				continue
			h.shot(name)
	if h.want("v3_airport_ramp"):
		h.state("summer",17.0)
		var air: Node3D = h.main.airport
		var ramp_eye: Vector3 = air._at_ground(Vector2(4623,-81)) + Vector3.UP * 3.4
		var ramp_look: Vector3 = air._at_ground(Vector2(4594,-83)) + Vector3.UP * 1.4
		h.pose(ramp_eye, ramp_look, 55.0)
		await h.settle(3.0)
		h.shot("v3_airport_ramp")
	var airport_extra: Node3D = h.main.airport
	if h.want("v3_airport_runway_01"):
		h.state("summer",13.0)
		var axis01: Vector2 = (airport_extra._threshold_a-airport_extra._threshold_b).normalized()
		var threshold01: Vector2 = airport_extra._threshold_b
		h.pose(airport_extra._at_ground(threshold01-axis01*31.0)+Vector3.UP*8.5,
			airport_extra._at_ground(airport_extra._runway_at(airport_extra._runway_m-170.0))+Vector3.UP*1.0,50.0)
		await h.settle(2.5)
		h.shot("v3_airport_runway_01")
	if h.want("v3_airport_night"):
		h.state("fall",21.0)
		var night_axis: Vector2 = (airport_extra._threshold_b-airport_extra._threshold_a).normalized()
		var night_at: Vector2 = airport_extra._threshold_a-night_axis*42.0+night_axis.orthogonal()*24.0
		h.pose(airport_extra._at_ground(night_at)+Vector3.UP*4.5,
			airport_extra._at_ground(airport_extra._runway_at(135.0))+Vector3.UP*1.0,58.0)
		await h.settle(2.5)
		h.shot("v3_airport_night")
	if h.want("v3_airport_taxi"):
		h.state("summer",16.0)
		var taxi_pose: Dictionary = airport_extra._trajectory("taxi_out",0.62)
		var old_taxi_process := airport_extra.process_mode
		airport_extra.process_mode = Node.PROCESS_MODE_DISABLED
		airport_extra._place_moving(taxi_pose.position,taxi_pose.heading,taxi_pose.bank)
		airport_extra.moving.visible = true
		var taxi_at: Vector3 = taxi_pose.position+Vector3(-17,2.5,20)
		h.pose(taxi_at,taxi_pose.position+Vector3.UP,55.0)
		await h.settle(2.0)
		h.shot("v3_airport_taxi")
		airport_extra.process_mode = old_taxi_process
	if h.want("v3_airport_fbo"):
		h.state("summer",15.0)
		var terminal: Node3D = h.main.get_node("World").find_child("kgmu_terminal_*",true,false)
		if terminal:
			var entrance: Vector3 = terminal.global_transform*Vector3(0,2.4,-10.5)
			h.pose(terminal.global_transform*Vector3(7,2.8,-18),entrance,57.0)
			await h.settle(2.0)
			h.shot("v3_airport_fbo")
	if h.want("v3_airport_lena"):
		h.state("summer",15.0)
		# Content respawns scheduled residents on the next frame after an hour change.
		await h.settle(0.5)
		var lena: Node3D = h.main.content.npcs.get("lena_sorensen")
		if lena:
			var lena_at: Vector3 = lena.global_position
			var lena_eye := lena_at+Vector3(-1.6,1.6,3.1)
			var fbo_marker: Node3D = airport_extra.find_child("FBOFlightLessons",true,false)
			var story_look: Vector3 = lena_at.lerp(fbo_marker.global_position,0.18)+Vector3.UP*1.4 if fbo_marker else lena_at+Vector3.UP*1.4
			h.pose(lena_eye,story_look,57.0)
			await h.settle(2.0)
			# Pose changes the hidden rider's focus and can make Content wander
			# face that rider. Freeze after settle, then face Lena to the lens.
			lena = h.main.content.npcs.get("lena_sorensen")
			if lena:
				var old_content_mode: int = h.main.content.process_mode
				var lena_rotation := lena.rotation
				var lena_talking: bool = lena.get_meta("talking",false)
				h.main.content.process_mode = Node.PROCESS_MODE_DISABLED
				lena.set_meta("talking",true)
				lena.look_at(Vector3(lena_eye.x,lena.global_position.y,lena_eye.z),Vector3.UP)
				await h.frames(2)
				h.shot("v3_airport_lena")
				lena.rotation = lena_rotation
				lena.set_meta("talking",lena_talking)
				h.main.content.process_mode = old_content_mode
	if h.want("v3_airport_road_sign"):
		h.state("summer",15.0)
		var sign: Node3D = airport_extra.find_child("AirportRoadFlightLessonsSign",true,false)
		if sign:
			h.pose(sign.global_transform*Vector3(4,2.6,-9),sign.global_position+Vector3.UP*2.2,51.0)
			await h.settle(2.0)
			h.shot("v3_airport_road_sign")
	if h.want("v3_airport_airliner"):
		h.state("summer",16.0)
		var plane: Node3D = airport_extra.airliners[0]
		var old_air_process := airport_extra.process_mode
		airport_extra.process_mode = Node.PROCESS_MODE_DISABLED
		plane.position = Vector3(4550,210,-62)
		plane.rotation.y = deg_to_rad(-54.0)
		var air_eye: Vector3 = airport_extra._at_ground(Vector2(4630,-270))+Vector3.UP*2.3
		h.pose(air_eye,plane.global_position-Vector3.UP*28.0,54.0)
		await h.settle(2.0)
		h.shot("v3_airport_airliner")
		airport_extra.process_mode = old_air_process
	if h.want("v3_plane_free_spawn"):
		h.state("summer",15.0)
		var hyatt: Vector3 = h.main.lm.hyatt_regency
		p.mode = "walk"
		p.parked = false
		p.global_position = h.g(Vector2(hyatt.x,hyatt.z))+Vector3.UP*0.2
		p.speed = 0.0
		p.velocity = Vector3.ZERO
		await h.frames(12)
		if not p.select_vehicle("plane") or p.mode != "plane":
			push_error("v3 render: free-play downtown plane request failed")
		else:
			p.parked = true
			p.visual.visible = true
			var planepos: Vector3 = p.global_position
			_frame(h,planepos+p.global_basis*Vector3(3.0,2.9,10.0),planepos+p.global_basis*Vector3(0,1.2,-48.0),62.0)
			h.hide_ui = true
			await h.settle(2.0)
			h.shot("v3_plane_free_spawn")
	if h.want("v3_airport_landing") or h.want("v3_airport_short_final"):
		h.state("fall",18.5)
		var airport: Node3D = h.main.airport
		var old_process := airport.process_mode
		airport.process_mode = Node.PROCESS_MODE_DISABLED
		var axis: Vector2 = (airport._threshold_b-airport._threshold_a).normalized()
		var flight: Dictionary = airport._trajectory("landing",0.10)
		airport._place_moving(flight.position,flight.heading,flight.bank)
		airport.moving.visible = true
		if h.want("v3_airport_landing"):
			var camera_at: Vector2 = airport._runway_at(35.0) + axis.orthogonal() * 20.0
			h.pose(airport._at_ground(camera_at)+Vector3.UP*7.0,flight.position+Vector3.UP*1.0,58.0)
			await h.settle(2.0)
			h.shot("v3_airport_landing")
		if h.want("v3_airport_short_final"):
			var close_at: Vector2 = airport._runway_at(72.0) + axis.orthogonal() * 13.0
			h.pose(airport._at_ground(close_at)+Vector3.UP*5.0,flight.position+Vector3.UP*1.0,52.0)
			await h.settle(1.5)
			h.shot("v3_airport_short_final")
		airport.process_mode = old_process
	if ev:
		for id in event_ids:
			var name: String = "v3_event_"+id
			if not h.want(name): continue
			var hour := 22.0 if id in ["drive_game_night","new_year_fireworks"] else (18.5 if id == "christmas_parade" else (19.0 if id in ["holiday_lights","ice_on_main"] else 13.0))
			h.state("winter" if id in ["holiday_lights","ice_on_main","christmas_parade","new_year_fireworks"] else "fall",hour)
			if not _event_pose(h,ev,id): continue
			h.hide_ui = true
			await h.settle(3.0)
			if id == "new_year_fireworks":
				var burst_at: Vector3 = ev.props[id].filter(func(n): return n.get_meta("kind") == "fireworks")[0].global_position
				var bridge_xf: Transform3D = ev._lm_xf("liberty_bridge")
				h.pose(bridge_xf*Vector3(0,3.3,35),burst_at-Vector3.UP*55.0,55.0)
				for offset in [Vector3(-16,3,0),Vector3.ZERO,Vector3(15,-6,8)]: ev._burst(burst_at+offset,id)
				await h.frames(20)
			var old_ev_mode: int = ev.process_mode
			if id == "christmas_parade":
				var floats: Array = ev.props[id].filter(func(n): return n.get_meta("kind") == "parade_float" and n.visible)
				if not floats.is_empty():
					var moving_float: Node3D = floats[0]
					ev.process_mode = Node.PROCESS_MODE_DISABLED
					h.pose(moving_float.global_position + moving_float.global_basis * Vector3(1.8,2.6,-14),moving_float.global_position+Vector3.UP*2.3,58.0)
					await h.settle(1.0)
				else: push_error("v3 render: Christmas parade has no visible float")
			h.shot(name)
			if id == "christmas_parade": ev.process_mode = old_ev_mode
			if id == "jazz_fest":
				var stage_node: Node3D = ev.props[id].filter(func(n): return n.get_meta("kind") == "stage").front()
				for trial in [Vector3(8,3.1,-9),Vector3(-10,4.5,-9)]:
					h.pose(stage_node.global_transform*trial,stage_node.global_position+Vector3.UP*2.1,51.0)
					await h.settle(1.0)
					h.shot(name+"_angle%d" % (1 if trial.x > 0.0 else 2))
			if id == "fall_for_greenville":
				var signed_tents: Array = ev.props[id].filter(func(n): return n.get_meta("kind") == "food_tent" and n.find_child("EventSign",true,false) != null)
				var tent: Node3D = signed_tents[int(signed_tents.size()*0.30)]
				h.pose(tent.global_transform*Vector3(-2.5,2.1,-10.0),tent.global_position+Vector3.UP*1.5,58.0)
				await h.settle(1.0)
				h.shot(name+"_aisle")
			if id == "fall_for_greenville" and OS.get_environment("SRS_SKIP_EVENT_MEASURE") != "1":
				await h.measure(name)
				if OS.get_environment("SRS_PROFILE_EVENT_ABLATION") == "1":
					# Same world, camera, season, hour and Low settings: isolate
					# event rendering cost while keeping its calendar state active.
					ev.root3d.visible = false
					await h.settle(2.0)
					await h.measure(name + "_no_event_dressing")
					ev.root3d.visible = true
	if old.had_free: h.main.save.free_play = old.save_free
	else: h.main.save.erase("free_play")
	if ev:
		ev.festival_override = old.override
		ev.refresh()
	if weather: weather.force(old.weather)
	h.main.env.load_state({"season": old.season, "hour": old.hour, "frozen": true})
	p.mode = old.mode
	p.global_position = old.position
	p.rotation = old.rotation
	p.parked = old.parked
	p.free_play = old.free
	p.allowed = old.allowed
	p.visual.visible = old.visible
	h.cam.global_transform = old.cam
	h.cam.fov = old.fov
	h.hide_ui = old.hide_ui
