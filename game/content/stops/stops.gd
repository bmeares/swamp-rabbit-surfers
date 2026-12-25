extends Node3D
# What stands at the stops of a World Mission route, and the one small thing she does there. Rows and places: table.gd.
# On a bike the same press gets her off, she does it, and she is back in the saddle. Nothing can go wrong and nothing runs.
const TABLE := preload("res://content/stops/table.gd")
const BODY := preload("res://content/handwork/body.gd")
const FX := preload("res://content/handwork/fx.gd")
const SOUNDS := preload("res://content/handwork/sounds.gd")
const VISITOR := preload("res://content/handwork/visitor.gd")
const FONTS := preload("res://ui/ui_fonts.gd")
const OWN := "res://content/stops/art/"
const HANDWORK := "res://content/handwork/art/"
const SHOW_M := 110.0
const REACH_M := 2.9
const BESIDE := -.50             # m: she stands at the left of the board, so that the drawing can be seen
const PAPER := Vector2(.60, .47)
const TILT := -.42               # rad: the sketching board leans back
const SHEET := Vector3(0, 1.028, .052)
var wm: Node                     # content/world_missions.gd
var _stands := {}                # "quest:step" -> what stands there (stand.gd)
var _spots := {}                 # "quest:step:index" -> {node, kind, what, done, ...}
var _act := {}                   # what she is doing right now
var _slow_t := 0.0
var _ring: MeshInstance3D
var _view := Transform3D.IDENTITY
var _seen := 0.0                 # how much of the close view she sees
var _t := 0.0

func _ready():
	name = "Stops"
	process_physics_priority = 111      # after the riders have moved
	process_priority = 111

func _exit_tree():
	_end_act(false)
	_clear_stands()

func main() -> Node: return wm.main
func rider() -> Node3D: return main().me()
func height(q: Vector2) -> float: return main().ground(q, true).y
func busy() -> bool:
	if not _act.is_empty(): return true
	for key in _stands: if _stands[key].busy(): return true
	return false

# --- which stops stand here -------------------------------------------------------------------------------------------------
func _available() -> bool:
	var m := main()
	if not (is_instance_valid(m) and m.get("content") != null and m.get("lifestyle") != null and m.content.get("_world_entities_ready") == true \
		and rider() != null and not m.travel_pending and not m.lifestyle.inside and not m.free_play()): return false
	var coop: Node = m.get_node_or_null("StoryCoop")
	return not (coop != null and coop.guest() and coop.shared())

func _choose():
	var here: Vector3 = rider().global_position
	var want := {}
	for quest in TABLE.ROUTES:
		var run: Dictionary = wm._route_state(quest)
		var over: bool = run.is_empty() and wm.completed(quest)
		if run.is_empty() and not over: continue
		for step in TABLE.ROUTES[quest]:
			var row: Dictionary = TABLE.ROUTES[quest][step]
			var now: bool = not over and int(run.get("step", -1)) == step
			var made: bool = over or int(run.get("step", -1)) > step
			if not now and not (made and row.get("stays", false)): continue
			var stops: Array = main().content.data.quests[quest].steps[step].get("checkpoints", [])
			var reached: int = int(run.get(wm.ROUTE_KEY, {}).get("index", 0)) if now else stops.size()
			for i in mini(stops.size(), row.at.size()):
				var done := i < reached
				if done and not row.get("stays", false) and not now: continue
				var at: Vector3 = wm._place(stops[i].place)
				if not at.is_finite() or Vector2(at.x - here.x, at.z - here.z).length() > SHOW_M: continue
				want["%s:%d:%d" % [quest, step, i]] = [row, i, done, at, now and i == reached]
	for key in _spots.keys():
		if want.has(key) or _act.get("key", "") == key: continue
		_spots[key].node.queue_free()
		_spots.erase(key)
	for key in want:
		if not _spots.has(key): _stand(key, want[key])
		_spots[key].next = want[key][4]

# Where the guide leads: the stop itself, a few steps from the story place.
func spot(quest: String, step: int, i: int) -> Vector3:
	var at: Vector3 = wm._place(main().content.data.quests[quest].steps[step].checkpoints[i].place)
	var rows: Array = TABLE.row(quest, step).get("at", [])
	if not at.is_finite() or i >= rows.size(): return at
	var q: Vector2 = Vector2(at.x, at.z) + (rows[i][0] as Vector2)
	return Vector3(q.x, height(q), q.y)

func _stand(key: String, w: Array):
	var row: Dictionary = w[0]
	var r: Array = row.at[w[1]]
	var node := Node3D.new()
	node.name = "Stop"
	add_child(node)
	var q: Vector2 = Vector2(w[3].x, w[3].z) + (r[0] as Vector2)
	node.global_position = Vector3(q.x, height(q), q.y)
	node.rotation.y = deg_to_rad(r[1])
	var s := {"node": node, "kind": row.kind, "what": r[2], "line": row.get("line", ""), "done": w[2], "next": w[4], "key": key}
	_spots[key] = s
	match str(row.kind):
		"sketch":
			_mesh("sketch_board", node)
			var sheet := MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = PAPER
			sheet.mesh = quad
			sheet.material_override = _drawing("drawing", str(r[2]))
			sheet.position = SHEET
			sheet.rotation.x = TILT
			sheet.visibility_range_end = 45.0
			sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(sheet)
			s.paint = sheet.material_override
			_body(node, Vector3(.6, 1.2, .3))
		"record":
			_mesh("recorder", node)
			_body(node, Vector3(.5, 1.2, .5))
		"hand": _neighbor(s)
		"gate": _mesh("gate", node)
	if s.done: _made(s)

# --- what stands there for good: ramps, the oak, the bells ---------------------------------------------------------------------
const STAND_KEY := "world_stand"      # in the quest's own state: what she has done of it already
func _set_up():
	var here: Vector3 = rider().global_position
	var want := {}
	if not wm.arena.active():
		for quest in TABLE.STANDS:
			for step in TABLE.STANDS[quest]:
				var run: Dictionary = wm.state().quests.get(quest, {})
				var now: bool = int(run.get("step", -1)) == int(step)
				if not now and not (int(run.get("step", -1)) > step or run.is_empty() and wm.completed(quest)): continue
				var at := stand_spot(quest, step)
				if at.is_finite() and Vector2(at.x - here.x, at.z - here.z).length() < SHOW_M * 1.5: want["%s:%d" % [quest, step]] = [quest, step, now, at]
	for key in _stands.keys():
		if want.has(key) and _stands[key].working == want[key][2]: continue
		if want.has(key) and _stands[key].working:      # just finished: it stays exactly as it is
			_stands[key].working = false
			continue
		_stands[key].leave()
		_stands[key].queue_free()
		_stands.erase(key)
	for key in want:
		if _stands.has(key): continue
		var w: Array = want[key]
		var row := TABLE.stand(w[0], w[1])
		var s: Node3D = load("res://content/stops/%s.gd" % row.what).new()
		s.stops = self
		s.quest = w[0]
		s.step = w[1]
		s.row = row
		s.working = w[2]
		s.got = _kept(s) if s.working else range(s.count()) if row.what == "oak" else []
		s.name = str(row.what).capitalize()
		add_child(s)
		s.global_position = w[3]
		s.rotation.y = deg_to_rad(row.turn)
		s.build()
		_stands[key] = s

func _clear_stands():
	for key in _stands:
		_stands[key].leave()
		_stands[key].queue_free()
	_stands.clear()

func stand_spot(quest: String, step: int) -> Vector3:
	var row := TABLE.stand(quest, step)
	if row.is_empty(): return Vector3.INF
	var at: Vector3 = wm._place(row.place)
	return main().ground(Vector2(at.x, at.z) + (row.at as Vector2), true) if at.is_finite() else at

func _kept(s: Node3D) -> Array:
	var had = wm.state().quests.get(s.quest, {}).get(STAND_KEY, {})
	return (had.get("got", []) as Array).map(func(i): return int(i)) if had is Dictionary and int(had.get("step", -1)) == s.step else []

func keep(s: Node3D):
	if wm.state().quests.has(s.quest): wm.state().quests[s.quest][STAND_KEY] = {"step": s.step, "got": s.got.duplicate()}
	main().content.commit("")

func stand_done(s: Node3D):
	var run: Dictionary = wm.state().quests.get(s.quest, {})
	if int(run.get("step", -1)) != s.step: return
	run.erase(STAND_KEY)
	main().content.advance(s.quest)

func stands(quest: String) -> bool:
	return not TABLE.stand(quest, int(wm.state().quests.get(quest, {}).get("step", -1))).is_empty()

func _standing(quest: String) -> Node3D:
	return _stands.get("%s:%d" % [quest, int(wm.state().quests.get(quest, {}).get("step", -1))])

func goal(quest: String) -> String:
	var s := _standing(quest)
	return s.says() if s else str(TABLE.stand(quest, int(wm.state().quests[quest].step)).goal)

func marks(quest: String) -> Array:
	var step := int(wm.state().quests[quest].step)
	var s := _standing(quest)
	if s and s.busy(): return []
	var at: Vector3 = s.aim() if s else stand_spot(quest, step)
	if not at.is_finite(): return []
	return [{"xz": Vector2(at.x, at.z), "position": at, "label": TABLE.stand(quest, step).goal, "near_action": "Here"}]

func _drawing(shader: String, what: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://content/stops/%s.gdshader" % shader)
	m.set_shader_parameter("art", load(OWN + what + ".png"))
	return m

func drawing_done(what: String) -> ShaderMaterial:
	var m := _drawing("drawing", what)
	m.set_shader_parameter("done", 1.0)
	return m

func _mesh(piece: String, on: Node3D, dir := OWN) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = piece
	m.mesh = load(dir + piece + ".res")
	m.visibility_range_end = 130.0 if piece == "gate" else 90.0
	on.add_child(m)
	return m

func _body(on: Node3D, size: Vector3):
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = size
	c.position.y = size.y * .5
	b.add_child(c)
	on.add_child(b)

# As it looks once she has been here.
func _made(s: Dictionary):
	s.done = true
	match str(s.kind):
		"sketch": s.paint.set_shader_parameter("done", 1.0)
		"flag": if not s.has("thing"): s.thing = _flag(s)
		"sign": if not s.has("thing"): s.thing = _sign(s)
		"chalk":
			if not s.has("paint"): _chalk(s)
			s.paint.set_shader_parameter("done", 1.0)
		"hand": if not s.get("given", false): _give(s, _mesh(str(s.what[0]), s.node, HANDWORK))

func _flag(s: Dictionary) -> Node3D:
	var n := Node3D.new()
	s.node.add_child(n)
	_mesh(str(s.what), n).scale = Vector3.ONE * 1.22
	_mesh("tuft", s.node)
	return n

func _sign(s: Dictionary) -> Node3D:
	var n := Node3D.new()
	s.node.add_child(n)
	n.scale = Vector3.ONE * 1.35
	_mesh("stake_sign", n, HANDWORK)
	for i in 2:
		var l := Label3D.new()
		l.text = s.what[i]
		l.position = Vector3(0, [.695, .592][i], .060)
		l.font = FONTS.bold()
		l.font_size = 64
		l.pixel_size = [.088, .058][i] / 64.0
		l.modulate = Color("5a3a22")
		l.outline_size = 0
		l.double_sided = false
		l.visibility_range_end = 30.0
		n.add_child(l)
	return n

# A sheet of chalk marks that follows the ground.
func _chalk(s: Dictionary):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 8
	const WIDE := 1.9
	var on := func(i: int, j: int) -> Vector3:
		var at: Vector3 = s.node.global_transform * Vector3((i / float(N) - .5) * WIDE, 0, (j / float(N) - .5) * WIDE - .35)
		at.y = height(Vector2(at.x, at.z)) + .022
		return s.node.global_transform.affine_inverse() * at
	for j in N:
		for i in N:
			for k in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2((i + k[0]) / float(N), (j + k[1]) / float(N)))
				st.add_vertex(on.call(i + k[0], j + k[1]))
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = _drawing("chalk", str(s.what))
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = 45.0
	s.node.add_child(m)
	s.paint = m.material_override

# Somebody from the crew waits for the parcel.
func _neighbor(s: Dictionary):
	var body: Node3D = main().content.single_body(main().content.npc(str(s.what[1])))
	s.node.add_child(body)
	body.rotation.y = PI      # people face -Z, she comes from +Z
	s.neighbor = body
	s.anim = body.get_meta("anim") if body.has_meta("anim") else null
	if s.anim and s.anim.has_animation("wave") and not s.done: s.anim.play("wave")
	var rigs := body.find_children("*", "Skeleton3D", true, false)
	s.hands = BODY.new()
	if not rigs.is_empty(): s.hands.attach(rigs[0])
	_body(s.node, Vector3(.5, 1.6, .4))

func _give(s: Dictionary, thing: Node3D):
	s.given = true
	if s.anim: s.anim.play("idle")
	if thing.get_parent() != s.node: thing.reparent(s.node)
	thing.position = Vector3(0, .80, .34)
	thing.rotation = Vector3.ZERO
	_hold(s.hands, thing, s.node.global_basis)

func _hold(hands: RefCounted, thing: Node3D, facing: Basis):      # facing: +Z the way this person looks
	var side := facing.x.normalized()
	var fwd := facing.z.normalized()
	var at := thing.global_position + Vector3.UP * .09
	hands.reach("L", at + side * .19, (fwd - side * .5).normalized())
	hands.reach("R", at - side * .19, (fwd + side * .5).normalized())

# --- every tick ---------------------------------------------------------------------------------------------------------------
func _physics_process(dt: float):
	if not _available():
		if busy(): _end_act(false)
		for key in _spots.keys(): _spots[key].node.queue_free()
		_spots.clear()
		_clear_stands()
		return
	_slow_t -= dt
	if _slow_t <= 0.0:
		_slow_t = .4
		_choose()
		_set_up()
	if not _act.is_empty(): _tick(dt)
	if not wm.hands.blocked(): for key in _stands: _stands[key].tick(dt)

func _process(dt: float):
	_t += dt
	for key in _spots:
		var s: Dictionary = _spots[key]
		if s.kind == "flag" and s.has("thing") and _act.get("key", "") != key: s.thing.rotation = Vector3(sin(_t * 1.1) * .012, sin(_t * .8 + s.node.position.x) * .10, sin(_t * 1.7) * .010)
	for key in _stands: _stands[key].see(dt)
	_light_up()
	_look(dt)

func _near() -> Dictionary:
	var p := rider()
	if p == null or busy() or absf(float(p.speed)) > 5.5: return {}
	for key in _spots:
		var s: Dictionary = _spots[key]
		if s.next and not s.done and s.kind != "gate" and Vector2(p.global_position.x - s.node.global_position.x, p.global_position.z - s.node.global_position.z).length() < REACH_M \
			and absf(p.global_position.y - s.node.global_position.y) < 3.0: return s
	return {}

func prompt() -> String:
	if not _available() or wm.hands.blocked(): return ""
	for key in _stands:
		var words: String = _stands[key].line()
		if words != "" or _stands[key].busy(): return words
	var s := _near()
	return "" if s.is_empty() else str(s.line)

func use(p: Node3D) -> bool:
	if not _act.is_empty(): return true
	if p != rider() or not _available() or wm.hands.blocked(): return false
	for key in _stands: if _stands[key].press(p): return true
	var s := _near()
	if s.is_empty(): return false
	_begin(p, s)
	return true

# Right beside a stop nothing else asks for the button.
func here() -> bool:
	var p := rider()
	if p != null: for key in _stands: if _stands[key].working and _stands[key].away(p) < 16.0: return true
	return busy() or not _near().is_empty()

# The relay: three notes to start with, and every gate she rides through throws some paper.
func go():
	for i in 3: get_tree().create_timer(i * .14).timeout.connect(func(): if is_instance_valid(self) and is_inside_tree() and is_instance_valid(wm): wm._play_tone([523.25, 659.25, 783.99][i]))

func through(quest: String, step: int, i: int):
	var at := spot(quest, step, i)
	if not at.is_finite(): return
	for side in [-1.2, 1.2]: FX.burst(self, at + Vector3(side, 2.6, 0), FX.DOT, ["f28aa0", "ffd15c", "fff4d6", "6cb6d9"], 14, 2.4, .11, -2.6, 1.1)
	SOUNDS.play(self, "flutter", at + Vector3.UP * 2.0, 3.0)

func _light_up():
	var s := {} if not is_inside_tree() or busy() or rider() == null else _waiting()
	if s.is_empty():
		if is_instance_valid(_ring): _ring.hide()
		return
	if not is_instance_valid(_ring):
		_ring = MeshInstance3D.new()
		_ring.mesh = PlaneMesh.new()
		_ring.mesh.size = Vector2.ONE
		_ring.material_override = ShaderMaterial.new()
		_ring.material_override.shader = preload("res://content/valet/spot.gdshader")
		_ring.set_instance_shader_parameter("size", Vector2(1.0, 1.0))
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ring)
	_ring.show()
	_ring.global_position = s.node.global_position + s.node.global_basis.z * (0.0 if s.kind in ["flag", "sign", "chalk", "gate"] else float(TABLE.STAND[s.kind])) + Vector3.UP * .05
	_ring.scale = Vector3.ONE * ({"chalk": 1.5, "gate": 3.6}.get(s.kind, .9))

func _waiting() -> Dictionary:
	for key in _spots:
		var s: Dictionary = _spots[key]
		if s.next and not s.done and rider().global_position.distance_to(s.node.global_position) < 45.0: return s
	return {}

# --- what she does --------------------------------------------------------------------------------------------------------------
func _begin(p: Node3D, s: Dictionary):
	_act = {"p": p, "s": s, "key": s.key, "t": 0.0, "secs": float(TABLE.SECS[s.kind]), "mode": str(p.mode), "from": p.global_position, "hands": BODY.new(), "parked": p.parked}
	p.mode = "walk"
	p.parked = true
	p.speed = 0.0
	p.velocity = Vector3.ZERO
	_act.hands.pace = 6.0
	_act.hands.attach(p.rider_skel)
	match str(s.kind):
		"sketch":
			_act.pencil = _mesh("pencil", s.node)
			SOUNDS.play(self, "take", s.node.global_position)
		"flag", "sign":
			s.thing = _flag(s) if s.kind == "flag" else _sign(s)
			s.thing.position.y = .62
			_act.hands.drop = .10
		"chalk":
			_chalk(s)
			_act.hands.drop = .44
			_act.hands.lean = .40
		"hand":
			_act.thing = _mesh(str(s.what[0]), self, HANDWORK)
			SOUNDS.play(self, "take", s.node.global_position)

func _tick(dt: float):
	var p: Node3D = _act.p
	var s: Dictionary = _act.s
	if not is_instance_valid(p) or not is_instance_valid(s.node):
		_end_act(false)
		return
	var was: float = _act.t
	_act.t = was + dt
	var u := clampf(_act.t / _act.secs, 0.0, 1.0)
	var on: Transform3D = s.node.global_transform
	# She steps up to it.
	var stand := on * Vector3({"sketch": BESIDE, "flag": -.44, "sign": -.56, "record": -.42, "hand": -.40}.get(s.kind, 0.0), 0, float(TABLE.STAND[s.kind]))
	stand.y = height(Vector2(stand.x, stand.z)) + .02
	p.global_position = (_act.from as Vector3).lerp(stand, smoothstep(0.0, .35, _act.t))
	p._face(lerp_angle(p.rotation.y, s.node.global_rotation.y - {"sketch": .62, "flag": .5, "sign": .5, "record": .6, "hand": .40}.get(s.kind, 0.0), 1.0 - exp(-11.0 * dt)))
	call("_do_" + str(s.kind), p, s, u, was / float(_act.secs), on)
	if _act.is_empty() or _act.t < _act.secs: return
	_end_act(true)

func _passed(was: float, now: float, mark: float) -> bool: return was < mark and now >= mark

func _do_sketch(_p: Node3D, s: Dictionary, u: float, was: float, on: Transform3D):
	var d := clampf((u - .08) / .66, 0.0, 1.0)
	s.paint.set_shader_parameter("done", d)
	var sheet := on * Transform3D(Basis(Vector3.RIGHT, TILT), SHEET)
	var w := fmod(d * 2.0, 1.0)      # once across with the pencil, once with the brush
	var tip := sheet * Vector3((w - .5) * PAPER.x * .86, sin(d * 47.0) * PAPER.y * .30, .012)
	var lean := (on.basis * Vector3(-.42, .75, .62)).normalized()
	_act.pencil.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, lean)), tip)
	if u < .75: _act.hands.reach("R", tip + lean * .10, (on.basis * Vector3(.35, -.55, -.75)).normalized())
	if u < .75: _act.hands.reach("L", sheet * Vector3(-PAPER.x * .5 - .05, -.16, .02), (on.basis * Vector3(.3, .2, -.9)).normalized())
	for k in 6: if _passed(was, u, .08 + k * .11): SOUNDS.play(self, "wipe", tip, -9.0, 1.7 + .13 * (k % 3))
	if _passed(was, u, .75):
		_act.hands.rest()
		_act.pencil.hide()
		FX.stars(self, sheet * Vector3(0, .1, .1))
		SOUNDS.play(self, "match", s.node.global_position)

func _plant(s: Dictionary, u: float, was: float, on: Transform3D, high: float):
	var n: Node3D = s.thing
	n.position.y = lerpf(.62, .72, smoothstep(.1, .42, u)) if u < .45 else .72 * (1.0 - ease(clampf((u - .45) / .13, 0.0, 1.0), 2.4))
	if u >= .42: _act.hands.drop = .24
	if u < .80:
		var grip: Vector3 = n.global_position + Vector3.UP * high
		_act.hands.reach("R", grip + on.basis * Vector3(-.03, .16, .03), (on.basis * Vector3(.5, 0, -.8)).normalized())
		_act.hands.reach("L", grip + on.basis * Vector3(.03, -.06, .03), (on.basis * Vector3(-.5, 0, -.8)).normalized())
	else:
		_act.hands.rest()
		_act.hands.drop = 0.0
	if _passed(was, u, .58):
		FX.soil(self, on.origin + Vector3.UP * .05)
		FX.stars(self, on.origin + Vector3.UP * (high + .9))
		SOUNDS.play(self, "plant", on.origin)
		if s.kind == "flag": SOUNDS.play(self, "flutter", on.origin + Vector3.UP * 1.5)

func _do_flag(_p: Node3D, s: Dictionary, u: float, was: float, on: Transform3D): _plant(s, u, was, on, .62)
func _do_sign(_p: Node3D, s: Dictionary, u: float, was: float, on: Transform3D): _plant(s, u, was, on, .34)

func _do_record(_p: Node3D, s: Dictionary, u: float, was: float, on: Transform3D):
	if u < .28: _act.hands.reach("R", on * Vector3(-.10, .845, .13), (on.basis * Vector3(0, -.2, -1)).normalized())
	else: _act.hands.rest()
	if _passed(was, u, .18): SOUNDS.play(self, "click", on.origin + Vector3.UP)
	if _passed(was, u, .10):
		var v := VISITOR.new()
		v.shop = self
		s.node.add_child(v)
		var top := on * (Vector3(0, 1.365, 0) if s.what != "bee" else Vector3(.12, 1.42, .1))
		v.come(str(s.what), top, on * Vector3(0, 1.3, 3.0), on.basis * Vector3(1, 0, -.8), 0.0)
	for k in 3:
		if _passed(was, u, .34 + k * .18):
			FX.burst(self, on * Vector3(0, 1.42, .05), FX.DOT, ["ffd15c", "fff4d6", "9fd0d8"], 5, .9, .06, .4, 1.1)
			wm._play_tone([523.25, 659.25, 783.99][k])

func _do_hand(p: Node3D, s: Dictionary, u: float, was: float, on: Transform3D):
	var mine: Vector3 = p.global_position - p.global_basis.z.normalized() * .36 + Vector3.UP * .80
	var theirs := on * Vector3(0, .80, .34)
	if s.get("given", false):
		if _passed(was, u, .66):
			FX.hearts(self, on.origin + Vector3.UP * 1.75, 5)
			if s.anim and s.anim.has_animation("cheer"): s.anim.play("cheer", .2)
		return
	var thing: Node3D = _act.thing
	thing.global_transform = Transform3D(on.basis, mine.lerp(theirs, smoothstep(.24, .56, u)) + Vector3.UP * .05 * sin(PI * smoothstep(.24, .56, u)))
	_hold(_act.hands, thing, p.global_basis.rotated(Vector3.UP, PI))
	if u > .34: _hold(s.hands, thing, on.basis)
	if u >= .58:
		_act.hands.rest()
		_give(s, thing)
		_act.erase("thing")
		SOUNDS.play(self, "match", on.origin)

func _do_chalk(_p: Node3D, s: Dictionary, u: float, was: float, on: Transform3D):
	var d := clampf((u - .14) / .70, 0.0, 1.0)
	s.paint.set_shader_parameter("done", d)
	if u < .86:
		var at := on * Vector3(lerpf(-.42, .42, d) + sin(d * 40.0) * .10, 0, -.02 + cos(d * 31.0) * .14)
		at.y = height(Vector2(at.x, at.z)) + .05
		_act.hands.reach("R", at, (on.basis * Vector3(.1, -.75, -.6)).normalized())
	else:
		_act.hands.rest()
		_act.hands.drop = 0.0
		_act.hands.lean = 0.0
	for k in 6: if _passed(was, u, .14 + k * .115): SOUNDS.play(self, "wipe", on.origin, -5.0, 1.25 + .16 * (k % 3))
	if _passed(was, u, .86):
		FX.dust(self, on.origin + Vector3.UP * .1)
		FX.stars(self, on.origin + Vector3.UP * .4)
		SOUNDS.play(self, "match", on.origin)

func _end_act(well: bool):
	if _act.is_empty(): return
	var a := _act
	_act = {}
	if a.has("pencil") and is_instance_valid(a.pencil): a.pencil.queue_free()
	if a.has("thing") and is_instance_valid(a.thing): a.thing.queue_free()
	a.hands.release()
	if is_instance_valid(a.p):
		a.p.parked = a.parked
		if a.mode != "walk" and a.mode in a.p.allowed: a.p.mode = a.mode
	if not is_instance_valid(a.s.node): return
	if not well:      # the picture or flag of a moment that was broken off: a fresh start next time
		a.s.node.queue_free()
		_spots.erase(a.key)
		return
	_made(a.s)
	var id: String = a.key.get_slice(":", 0)
	wm.stop_reached(id)
	_slow_t = 0.0

# --- the view over her shoulder ----------------------------------------------------------------------------------------------------
# Laid over the rider's own camera, like the one at the print table.
func _look(dt: float):
	var on: bool = not _act.is_empty() and _act.s.kind == "sketch" and _act.t < float(_act.secs) - .25
	if on: _view = _act.s.node.global_transform
	_seen = move_toward(_seen, 1.0 if on else 0.0, dt / .55)
	if _seen <= 0.0 or rider() == null: return
	var lens: Camera3D = wm.hands.lens_of(rider())
	if lens == null: return
	var e := smoothstep(0.0, 1.0, _seen)
	lens.global_transform = lens.global_transform.interpolate_with(Transform3D(Basis.IDENTITY, _view * Vector3(.42, 1.66, 1.12)).looking_at(_view * Vector3(-.04, 1.06, -.10)), e)
	lens.fov = lerpf(lens.fov, 48.0, e)
