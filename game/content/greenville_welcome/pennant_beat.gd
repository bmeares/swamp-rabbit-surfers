extends "res://content/greenville_welcome/beat.gd"
# BEAT 2 · PENNANTS IN THE WIND. A gust takes the tour pennants off the Liberty Bridge rail. Each one
# flutters down its own readable wind path over the lower lawn: run under it and jump, or climb one of
# the low festival stages to reach it while it is still high. A pennant that reaches the end of its path
# settles low on the grass (an easy pick-up, never a fail). The delegates lean on the bridge rail,
# cheering and pointing at the next one. Catches in the air and quick chains earn stars.
const POINT_EVERY_S := 2.2
var state: Dictionary
var flags: Array = []        # per pennant: {"node", "shadow", "line", "ring", "trail", "past"}
const CHEERS := ["Over there!", "Jump!", "Go, go!", "That one!", "Nearly!"]
const CAM_PULL := 1.35        # the follow camera pulls back ...
const CAM_LIFT := .12         # ... and lifts (rad) so the bridge and the lawn share the frame
var stages: Array = []
var arrow: Node3D
var _deck: Array = []        # the delegates' spots on the bridge deck (world)
var _cheer_t := 0.0
var _flutter := 0.0
var _intro := false
var _deck_ok := true

func begin():
	if not saved.get("pennants") is Dictionary: saved.pennants = RULES.new_pennants(mission.level())
	state = saved.pennants
	_find_deck()
	var c := ground(RULES.FIELD)
	take_group(_deck[0] if not _deck.is_empty() else c, Vector3(0, 0, 1))
	for i in group.size():
		if i < _deck.size(): group[i].global_position = _deck[i]
	for s in RULES.STAGES:
		var body: StaticBody3D = PROPS.stage(s.z, RULES.STAGE_SIZE)
		root.add_child(body)
		body.global_position = ground(RULES.FIELD + Vector2(s.x, s.y))
		body.rotation.y = .2 * float(stages.size() % 3 - 1)
		stages.append(body)
	for i in state.list.size():
		var node: Node3D = PROPS.pennant(i); root.add_child(node); node.scale = Vector3.ONE * 1.9
		var shadow: MeshInstance3D = PROPS.shadow_disc(); root.add_child(shadow)
		var line: MeshInstance3D = PROPS.drop_line(); root.add_child(line)
		var ring: MeshInstance3D = PROPS.landing_ring(i); root.add_child(ring)
		var path: Array = RULES.WIND[i % RULES.WIND.size()]
		var end: Vector3 = path[-1]
		ring.global_position = ground(RULES.FIELD + Vector2(end.x, end.z)) + Vector3.UP * .08
		var trail: Array = PROPS.ribbon(i)
		for q in trail: root.add_child(q)
		flags.append({"node": node, "shadow": shadow, "line": line, "ring": ring, "trail": trail, "past": []})
	rider().set_meta("cam_dist_mult", CAM_PULL); rider().set_meta("cam_pitch_add", CAM_LIFT)
	arrow = PROPS.arrow(); root.add_child(arrow); arrow.visible = false
	_place_flags()
	if not saved.get("intro", false):
		saved.intro = true
		say("Whoosh! The wind took our tour pennants!", 3.5)
		say("Catch them before they land. Jump, or climb a stage!", 4.0, "Delegate")
		mission.sound("wind_light", null, -4.0)

# The delegates' spots on the Liberty Bridge deck: the first solid, level surface well above the lawn.
func _find_deck():
	var space: PhysicsDirectSpaceState3D = mission.get_world_3d().direct_space_state
	_deck.clear()
	_deck_ok = true
	for xz in RULES.RAIL:
		var g := ground(xz)
		if not g.is_finite():   # not streamed yet: stand them on the lawn for now and look again next tick
			_deck_ok = false
			g = Vector3(xz.x, rider().global_position.y, xz.y)
			_deck.append(g); continue
		var q := PhysicsRayQueryParameters3D.create(Vector3(xz.x, g.y + 30.0, xz.y), Vector3(xz.x, g.y - 2.0, xz.y))
		q.exclude = [rider().get_rid()]
		var hit := space.intersect_ray(q)
		var at: Vector3 = hit.position if hit and hit.normal.y > .6 else g
		if hit:   # step to the lawn-side railing, as long as the deck is still underfoot
			var toward: Vector2 = (RULES.FIELD - xz).normalized()
			for k in [1.3, .9, .5]:
				var e: Vector2 = xz + toward * k
				var q2 := PhysicsRayQueryParameters3D.create(Vector3(e.x, at.y + 3.0, e.y), Vector3(e.x, at.y - 1.0, e.y))
				q2.exclude = [rider().get_rid()]
				var h2 := space.intersect_ray(q2)
				if h2 and h2.normal.y > .6 and absf(h2.position.y - at.y) < .4:
					at = h2.position; break
		_deck.append(at)

func tick(dt: float):
	if group.is_empty() and state.list.is_empty(): return
	_flutter += dt
	if not _deck_ok: _find_deck()
	var events: Array = RULES.pennants_tick(state, dt, mission.level())
	saved.seconds = float(saved.seconds) + dt
	for e in events:
		if str(e).begins_with("released:"):
			mission.sound("wind_light", null, -10.0, 1.1)
			if not _intro:
				_intro = true
				mission.hud.popup("Catch the pennants!")
		elif str(e).begins_with("settled:"):
			var i := int(str(e).get_slice(":", 1))
			PROPS.pop_text(root, _flag_at(i) + Vector3.UP * .8, "It landed! Grab it", PROPS.CREAM, 48)
			state.combo = 0
	_place_flags()
	_catches()
	_cheer(dt)
	_update_hud()
	if RULES.pennants_done(state): _finish()

func _flag_at(i: int) -> Vector3:
	var p: Dictionary = state.list[i]
	var path: Array = RULES.WIND[i % RULES.WIND.size()]
	var u: float = 0.0 if p.state == "wait" else clampf(float(p.t) / RULES.flight_s(mission.level()), 0.0, 1.0)
	var local: Vector3 = RULES.drift(path, u, _flutter + i * 1.7)
	var xz := RULES.FIELD + Vector2(local.x, local.z)
	return ground(xz) + Vector3.UP * local.y

func _place_flags():
	for i in flags.size():
		var f: Dictionary = flags[i]
		var p: Dictionary = state.list[i]
		var showing: bool = p.state != "caught"
		f.node.visible = showing
		f.shadow.visible = showing and p.state != "wait"
		f.line.visible = showing and p.state == "fly"
		if not showing:
			f.ring.visible = false
			for q in f.trail: q.visible = false
			continue
		var at := _flag_at(i)
		if p.state == "wait": at = _deck[i % _deck.size()] + Vector3.UP * 1.2 if not _deck.is_empty() else at
		f.node.global_position = at
		f.node.rotation.y = _flutter * (1.5 if p.state == "fly" else .4) + i
		f.ring.visible = p.state == "fly" or p.state == "wait"
		var past: Array = f.past
		past.push_front(at)
		if past.size() > 24: past.pop_back()
		for k in f.trail.size():
			var q: MeshInstance3D = f.trail[k]
			q.visible = p.state == "fly" and past.size() > (k + 1) * 4
			if q.visible: q.global_position = past[(k + 1) * 4 - 1]
		var g := ground(Vector2(at.x, at.z))
		f.shadow.global_position = g + Vector3.UP * .05
		var h := maxf(.05, at.y - g.y - .3)
		f.line.scale = Vector3(1, h, 1)
		f.line.global_position = g + Vector3.UP * (h * .5)

func _catches():
	var feet: Vector3 = rider().global_position
	for i in state.list.size():
		var p: Dictionary = state.list[i]
		if p.state != "fly" and p.state != "settled": continue
		var at := _flag_at(i)
		if not RULES.reach(feet, at): continue
		var got := RULES.catch(state, i)
		var words := "Caught!" if not got.air else "Air catch!"
		if int(got.combo) >= 2: words += "  Combo ×%d" % int(got.combo)
		mission.hud.popup(words, PROPS.GREEN if got.air else PROPS.GOLD)
		mission.sound("coin_pickup", null, -3.0, 1.0 + .1 * int(got.combo))
		PROPS.confetti(root, at, 26 if got.air else 14)
		PROPS.pop_text(root, at + Vector3.UP * .6, "Hooray!", PROPS.GOLD, 56)
		for a in group: PROPS.hop(a)
		save_now()

# The delegates lean on the rail, face the next pennant and wave at it; the gold arrow hangs over it.
func _cheer(dt: float):
	_cheer_t -= dt
	var next := _next_flag()
	arrow.visible = next >= 0
	if next >= 0:
		var at := _flag_at(next)
		arrow.global_position = at + Vector3.UP * (1.3 + sin(_flutter * 4.0) * .12)
	for i in group.size():
		var a: Node3D = group[i]
		if i < _deck.size(): walk(a, _deck[i], 1.6, dt)
		if next >= 0: face(a, _flag_at(next), dt)
	if _cheer_t <= 0.0 and not group.is_empty():
		_cheer_t = POINT_EVERY_S
		for i in group.size():
			clip(group[i], "wave")
			PROPS.hop(group[i])
		if next >= 0:   # one delegate calls out, big enough to read from the lawn
			var who: Node3D = group[int(_flutter) % group.size()]
			var cheer := PROPS.pop_text(root, who.global_position + Vector3.UP * 2.4, CHEERS[int(_flutter) % CHEERS.size()], PROPS.GOLD, 64)
			cheer.fixed_size = true; cheer.pixel_size = .0011
	_offscreen(next)

# An arrow at the screen's edge toward the next pennant when it is out of view.
func _offscreen(next: int):
	var cam := view()
	if next < 0 or cam == null or not cam.is_inside_tree():
		mission.hud.set_offscreen(Vector2.INF); return
	var at := _flag_at(next)
	var vp := mission.get_viewport().get_visible_rect().size
	if not cam.is_position_behind(at):
		var s := cam.unproject_position(at)
		if s.x > 40 and s.x < vp.x - 40 and s.y > 40 and s.y < vp.y - 40:
			mission.hud.set_offscreen(Vector2.INF); return
	var local := cam.global_transform.affine_inverse() * at
	mission.hud.set_offscreen(Vector2(local.x, -local.y).normalized())

func _next_flag() -> int:
	var best := -1
	var best_u := -1.0
	for i in state.list.size():
		var p: Dictionary = state.list[i]
		if p.state == "settled" and best < 0: best = i
		if p.state == "fly" and float(p.t) > best_u: best_u = float(p.t); best = i
	return best

func _update_hud():
	var n: int = state.list.size()
	var text := "Caught %d/%d  ·  In the air %d" % [int(state.caught), n, int(state.air)]
	if int(state.combo) >= 2: text += "  ·  Combo ×%d" % int(state.combo)
	mission.hud.show_banner(true, "PENNANTS IN THE WIND", text, RULES.pennant_stars(state))
	mission.hud.show_meter(false)

func _finish():
	var result := {"stars": RULES.pennant_stars(state), "caught": int(state.caught), "air": int(state.air), "best_combo": int(state.best_combo),
		"seconds": snappedf(float(saved.seconds), .1)}
	mission.hud.popup("All pennants back! " + RULES.star_text(int(result.stars)))
	mission.sound("party_cup")
	say("Our pennants! You're a natural guide.", 3.0)
	mission.complete(result)

func instruction() -> String:
	return "Catch the pennants in the wind"

# The lawn until you are on it; there the gold arrow over the next pennant and the delegates' pointing
# are the hints (the guide's beacon column would hide the flag it marks).
func marks() -> Array:
	if rider_xz().distance_to(RULES.FIELD) > 45.0: return [mark(RULES.FIELD, "Below the Liberty Bridge", "Catch the pennants")]
	return []

func end():
	if is_instance_valid(arrow): arrow.visible = false
	mission.hud.set_offscreen(Vector2.INF)
	var p := rider()
	if is_instance_valid(p):
		p.remove_meta("cam_dist_mult"); p.remove_meta("cam_pitch_add")
