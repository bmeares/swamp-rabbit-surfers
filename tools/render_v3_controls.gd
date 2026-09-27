# Optional v3 review poses for render_stills.gd. Parent calls:
#   await load("res://../tools/render_v3_controls.gd").run(self)
# after the standard pose loop, before quit(). All names are v3_* and obey --only.
extends RefCounted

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
	var look: Vector3 = h.p.global_position + Vector3.UP * 1.35
	_frame(h, look + Vector3(1.7,0.65,-1.85), look, 57.0)

static func _event_pose(h, ev: Node, id: String) -> bool:
	ev.festival_override = id
	ev.refresh()
	var props: Array = ev.props.get(id, [])
	if id not in ev.active or props.is_empty():
		push_error("v3 render: %s did not activate or create props" % id)
		return false
	var pick: Node3D = null
	for kind in ["stage", "food_tent", "booth_tent", "ice_rink", "parade_float", "marcher", "string_lights", "stadium_lights", "barrier", "fireworks"]:
		for n in props:
			if n.get_meta("kind") == kind:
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
		# Keep both lens and target over the open Main Street corridor.
		var eye := q - dir * 31.0
		at = h.g(eye) + Vector3.UP * 6.0
		look = h.g(q + dir * 32.0) + Vector3.UP * 2.5
	elif id == "drive_game_night":
		at = center + Vector3(48, 34, 48)
		look = center + Vector3.UP * 7.0
	else:
		# Point events sit beside tall buildings/trees; a steep view clears roofs.
		at = center + Vector3(16, 44, 18)
		look = center + Vector3.UP * 1.5
	var space: PhysicsDirectSpaceState3D = h.main.get_world_3d().direct_space_state
	for offset in [Vector3.ZERO, Vector3(-25,12,0), Vector3(25,12,-20), Vector3(0,25,0)]:
		var candidate: Vector3 = at + offset
		var ray := PhysicsRayQueryParameters3D.create(candidate, look)
		var hit: Dictionary = space.intersect_ray(ray)
		if hit.is_empty() or hit.position.distance_to(look) < 3.0:
			at = candidate
			break
	h.pose(at, look, 62.0)
	# The generic pose parks a hidden rider near the lens, preserving streaming.
	return true

static func run(h):
	var modes := ["bike", "ebike", "skates", "trishaw", "jetpack"]
	var event_ids := ["fall_for_greenville", "artisphere", "jazz_fest", "drive_game_night", "ice_on_main", "christmas_parade", "holiday_lights", "new_year_fireworks", "saturday_market"]
	var names := ["v3_selector", "v3_bike_lights_front", "v3_bike_lights_rear", "v3_ebike_lights_front", "v3_ebike_lights_rear",
		"v3_storm_main", "v3_storm_falls", "v3_snow_main", "v3_snow_falls", "v3_airport_ramp", "v3_airport_landing"]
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
			if weather_name == "snow" and float(RenderingServer.global_shader_parameter_get("weather_snow")) <= 0.5:
				push_error("v3 render: snow shader cover did not reach target")
				continue
			h.shot(name)
	if h.want("v3_airport_ramp"):
		h.state("summer",17.0)
		var center: Vector3 = h.main.airport.fbo
		h.pose(center + Vector3(-44,14,30), h.main.airport.static_planes[3].global_position + Vector3.UP * 2.0, 62.0)
		await h.settle(3.0)
		h.shot("v3_airport_ramp")
	if h.want("v3_airport_landing"):
		h.state("fall",18.5)
		var airport: Node3D = h.main.airport
		var old_process := airport.process_mode
		airport.process_mode = Node.PROCESS_MODE_DISABLED
		var flight: Dictionary = airport._trajectory("landing",0.55)
		airport._place_moving(flight.position,flight.heading,flight.bank)
		airport.moving.visible = true
		h.pose(flight.position+Vector3(26,9,45),flight.position+Vector3.UP*3.0,52.0)
		await h.settle(2.0)
		h.shot("v3_airport_landing")
		airport.process_mode = old_process
	if ev:
		for id in event_ids:
			var name: String = "v3_event_"+id
			if not h.want(name): continue
			var hour := 22.0 if id in ["drive_game_night","new_year_fireworks"] else (19.0 if id in ["holiday_lights","ice_on_main","christmas_parade"] else 13.0)
			h.state("winter" if id in ["holiday_lights","ice_on_main","christmas_parade","new_year_fireworks"] else "fall",hour)
			if not _event_pose(h,ev,id): continue
			h.hide_ui = true
			await h.settle(3.0)
			if id == "new_year_fireworks":
				ev._burst(h.main.lm.falls_park + Vector3(0,120,130), id)
				await h.frames(30)
			h.shot(name)
			if id == "fall_for_greenville": await h.measure(name)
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
