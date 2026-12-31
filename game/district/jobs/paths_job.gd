extends "res://district/jobs/job.gd"
# ACT 4c · Draw the accessible paths by riding them. From the plaza, ride to each gold flag: the path is laid where
# you ride, a leg every few meters. A leg at 1:12 or gentler (the steepest a wheelchair ramp may be) turns green and
# stays; a steeper one shows red and is refused, so you swing wider or find another line. The path to the Reedy
# opens the river overlook. The finished district keeps the path you drew (save.district.drawn).
const WIDTH := 3.0
const PREVIEW_S := 0.15
const OVERLOOK_S := 3.6        # Knox's line at the overlook; when that path was the last one, the job ends after it
var paths: Array = []          # [{p, nodes: Array[Vector2] (world), end: Vector2}]
var path_i := 0
var green: MeshInstance3D
var red: MeshInstance3D
var flag: Node3D
var grade := 0.0
var steep := false
var _preview := 0.0
var _returning := true
var _start: Node3D
var max_grade := RULES.DEFAULT_MAX_GRADE
var hint: Array = []           # the planners' gentle line from the path's end to its flag (shown after two red tries)
var _hint_node: MeshInstance3D
var _path_red := 0
var _wrap := 0.0

func begin():
	saved.merge({"red": 0})
	if not saved.get("drawn") is Dictionary: saved.drawn = {}
	max_grade = float(district.data.park.get("max_grade", RULES.DEFAULT_MAX_GRADE))
	for p in district.data.park.paths:
		var k := int(state.paths.get(p.id, 0))
		if k >= p.nodes.size() - 1: continue
		var nodes: Array = []
		for q in saved.drawn.get(p.id, []): nodes.append(Vector2(float(q[0]), float(q[1])))
		if nodes.is_empty():
			for i in k + 1: nodes.append(uv(district._v2(p.nodes[i])))
		paths.append({"p": p, "nodes": nodes, "end": uv(district._v2(p.nodes[-1]))})
	if paths.is_empty(): return
	_start_path()
	say("Knox", "Keep them gentle, so strollers and wheelchairs can use them.", 4.5)

func _start_path():
	var entry: Dictionary = paths[path_i]
	if flag: flag.queue_free()
	flag = Node3D.new(); root.add_child(flag)
	flag.global_position = ground(entry.end)
	flag.add_child(PROPS.beacon(PROPS.GOLD)); flag.add_child(PROPS.ring(RULES.END_R * .7))
	var label := PROPS.tag(flag, str(entry.p.end_label), 8.4)
	label.visibility_range_end = 400.0
	_start = add(PROPS.ring(2.8, PROPS.GREEN), entry.nodes[-1])
	_start.name = "path_start"
	_returning = true
	steep = false
	_preview = 0.0
	_redraw_green()
	hint = RULES.gentle_line(entry.nodes[-1], entry.end, Callable(district, "gy"), 4.0, max_grade)
	_path_red = 0
	if _hint_node: _hint_node.queue_free()
	_hint_node = null
	finale.crew_watch(uv(Vector2(78, 104)), entry.end)

func _show_hint():
	if _hint_node or hint.size() < 2: return
	_hint_node = PROPS.dashed(hint, Color(1, 1, 1, .85), func(xz: Vector2): return ground(xz), 0.0, INF, .4, 1.2, 1.6, .24)
	root.add_child(_hint_node)
	say("Knox", "The planners found a gentle line: follow the white dashes.", 3.4)

func _redraw_green():
	if green: green.queue_free()
	green = PROPS.ribbon(paths[path_i].nodes, WIDTH, Color("d3c4a6"), district.view.park_drape(.2), 0.0)
	root.add_child(green)

func tick(dt: float):
	if path_i >= paths.size():
		_wrap -= dt
		if _wrap > 0.0: return
		done({"red": int(saved.red), "stars": RULES.paths_stars(int(saved.red))})
		return
	clock(dt)
	var entry: Dictionary = paths[path_i]
	var last: Vector2 = entry.nodes[-1]
	var here := rider_xz()
	if not on_ground_ride(): return
	var d := here.distance_to(last)
	# Starting the next path, resuming a save or missing a turn must never
	# paint a long shortcut back across the park from wherever the rider is.
	if d > RULES.NODE_MAX:
		_returning = true
		_clear_red()
		steep = false
	if _returning:
		if d > RULES.NODE_STEP: return
		_returning = false
		return
	var near_end := here.distance_to(entry.end) < RULES.END_R
	if near_end and last.distance_to(entry.end) <= RULES.END_R:  # the overlook's own landing meets the path
		entry.nodes.append(entry.end)
		_connect(entry)
		return
	var target: Vector2 = entry.end if near_end and last.distance_to(entry.end) <= RULES.NODE_MAX else here
	grade = _leg(last, target)
	if target != here and not RULES.leg_ok(grade, max_grade):  # the flag itself is up a bank: keep laying toward the rider
		target = here
		grade = _leg(last, target)
	# Preserve a planned bend when the bike is already within the width
	# of the walk. Cutting that corner can put the next leg over the limit.
	var on_bend := false
	if target == here and d >= 2.5:
		for point: Vector2 in hint:
			if here.distance_to(point) > WIDTH*.5 or last.distance_to(point) > RULES.NODE_MAX: continue
			if point.distance_to(entry.end) >= last.distance_to(entry.end): continue
			var slope := _leg(last, point)
			if RULES.leg_ok(slope,max_grade):
				target = point
				grade = slope
				on_bend = true
				break
	var run: float = target.distance_to(last)
	steep = not RULES.leg_ok(grade, max_grade)
	if on_bend or run >= RULES.NODE_STEP or near_end:
		if not steep and run > 0.5:
			entry.nodes.append(target)
			_start.global_position = ground(target)
			saved.drawn[entry.p.id] = entry.nodes.map(func(q): return [snappedf(q.x, .01), snappedf(q.y, .01)])
			_redraw_green()
			_clear_red()
			if target == entry.end: _connect(entry)
			return
	_preview -= dt
	if steep and run >= 3.0 and _preview <= 0.0:
		_preview = PREVIEW_S
		_show_red(last, here)
	elif not steep:
		_clear_red()

# Rise over run of a leg, the steeper of its two halves (so a dip in the middle still counts).
func _leg(a: Vector2, b: Vector2) -> float:
	var m := a.lerp(b, .5)
	var run := a.distance_to(b) * .5
	return maxf(RULES.leg_grade(gy(a), gy(m), run), RULES.leg_grade(gy(m), gy(b), run))

func _show_red(a: Vector2, b: Vector2):
	var fresh := red == null
	if red: red.queue_free()
	red = PROPS.ribbon([a, b], 2.4, PROPS.RED, district.view.park_drape(.26), 0.0)
	root.add_child(red)
	if fresh:
		saved.red = int(saved.red) + 1
		_path_red += 1
		if _path_red >= 2: _show_hint()
		pop(ground(b) + Vector3.UP * 3.0, "TOO STEEP", PROPS.RED, .8)
		sound("ui_back")
		if _path_red == 1: say("", "Swing wider and follow the slope down gently.", 4.0)

func _clear_red():
	if red: red.queue_free()
	red = null

func _connect(entry: Dictionary):
	var p: Dictionary = entry.p
	state.paths[p.id] = p.nodes.size() - 1
	if not state.get("drawn") is Dictionary: state.drawn = {}
	saved.drawn[p.id] = entry.nodes.map(func(q): return [snappedf(q.x, .01), snappedf(q.y, .01)])
	state.drawn[p.id] = saved.drawn[p.id]
	pop(ground(entry.end) + Vector3.UP * 5.0, "CONNECTED!", PROPS.GREEN, 1.2)
	sound("quest_complete", null, -6.0)
	finale.hud.pulse(PROPS.GREEN)
	finale.cheer()
	if str(p.id) == "to_reedy" and not state.done.has("overlook"):
		state.done.overlook = true
		var n: Node3D = district.view.overlook_node()
		district.view.add_child(n); district.view.items["overlook"] = n
		n.scale = Vector3.ONE * .05
		n.create_tween().tween_property(n, "scale", Vector3.ONE, .9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		finale.hud.clear_captions()   # hints for the ride are over
		say("Knox", "The Reedy River overlook is open. Everyone can get down here now.", OVERLOOK_S)
		if path_i == paths.size() - 1: _wrap = OVERLOOK_S
	commit()
	_clear_red()
	if _hint_node: _hint_node.queue_free()
	_hint_node = null
	flag.queue_free()
	flag = null
	var keep := green
	green = null
	if keep: keep.reparent(district.view)  # the drawn path stays until the view is rebuilt from the save
	_start.queue_free()
	path_i += 1
	if path_i < paths.size(): _start_path()

func marks() -> Array:
	if path_i >= paths.size(): return []
	if _returning: return [mark(paths[path_i].nodes[-1], "Start here", "Ride to the green ring")]
	return [mark(paths[path_i].end, str(paths[path_i].p.end_label), "Ride there; the path follows you")]

func instruction() -> String:
	if path_i >= paths.size(): return "Paths connected"
	return "Ride a gentle path to the flag"

func readout() -> String:
	if path_i >= paths.size(): return ""
	if _returning: return "Ride to the green ring to lay the path"
	if steep: return "Too steep · turn across the slope"
	return "Path %d of %d" % [district.data.park.paths.size() - paths.size() + path_i + 1, district.data.park.paths.size()]
