extends Node3D
# One errand by hand: things stand on a cart or on the grass, their places wait on the other side, and she carries them
# over, one at a time and in any order. Whatever she sets down stays, and brings its visitor. No list, no clock, and
# nothing that can go wrong. What stands where is a row of the table in sites.gd; workshop.gd opens and closes this.
const CARRY = preload("res://content/handwork/carry.gd")
const VISITOR = preload("res://content/handwork/visitor.gd")
const PRINTS = preload("res://content/handwork/prints.gd")
const FX = preload("res://content/handwork/fx.gd")
const FONTS = preload("res://ui/ui_fonts.gd")
const ART := "res://content/handwork/art/"
const DECK := Vector3(0, .98, -.75)      # the crate of the cargo bike (as content/room_to_grow/kit_run_beat.gd)
const TAKE_M := 1.75
const SET_M := 2.0
const PLANT_S := 1.5
const SET_S := .95
const FULL_DAYS := 4.0       # so long until a garden has filled out
const END_S := 3.6

var shop: Node3D             # workshop.gd
var id := ""
var spec := {}
var record := {}             # {set: {thing: spot}, done, day} in the save
var working := false         # the mission's step is open
var things := {}             # name -> {node, at: "from" / "hands" / "set"}
var spots: Array = []        # [stage piece, where on it, turn, tilt, only this thing or ""]
var _stage := {}
var _loads := {}             # rider -> carry.gd
var _targets := {}           # rider -> {kind, key, spot, line, score}
var _ring: MeshInstance3D
var _end := -1.0
var _guests: Array = []

func build(owner_shop: Node3D, site: String, row: Dictionary, saved: Dictionary, open: bool):
	shop = owner_shop
	id = site
	spec = row
	record = saved
	working = open
	name = "Errand_" + id
	var fresh: bool = working or shop.today() == int(record.get("day", -1))
	for piece in spec.stage:
		if piece not in spec.get("later" if fresh else "early", []): _stage[piece] = _piece(spec.stage[piece])
	for s in spec.get("spots", []): spots.append([s[0], s[1], 0.0, 0.0, ""])
	for key in spec.things:
		var t: Dictionary = spec.things[key]
		if t.has("to"): spots.append([t.to[0], t.to[1], t.to[2] if t.to.size() > 2 else 0.0, t.to[3] if t.to.size() > 3 else 0.0, key])
		var spot := int(record.set.get(key, -1))
		if spot < 0 and not working: continue
		things[key] = {"node": _thing(key, t, spot >= 0), "at": "set" if spot >= 0 else "from"}
		add_child(things[key].node)
		if spot >= 0:
			things[key].node.global_transform = pose(spot)
			_welcome(key, spot, 2.0 + 1.6 * _guests.size())
		else: things[key].node.global_transform = _start(t)
	if not working: _put_sign(false)

# Everything in its place, counted like the spots in build().
static func told(row: Dictionary) -> Dictionary:
	var set_ := {}
	var free := 0
	var own: int = row.get("spots", []).size()
	for key in row.get("things", {}):
		if row.things[key].has("to"):
			set_[key] = own
			own += 1
		else:
			set_[key] = free
			free += 1
	return set_

func _piece(row: Array) -> Node3D:
	var n: Node3D
	if row[0] == "cargo_bike": n = preload("res://content/room_to_grow/props.gd").cargo_bike()
	else: n = _mesh(row[0])
	add_child(n)
	n.position = row[1]
	n.rotation.y = row[2]
	n.global_position.y = shop.height(Vector2(n.global_position.x, n.global_position.z)) + float(row[1].y)
	return n

func _mesh(piece: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = piece
	m.mesh = load(ART + piece + ".res")
	m.visibility_range_end = 80.0
	return m

# A thing as she carries it: a plant in its pot, a print on its board, a sign with its words.
func _thing(key: String, t: Dictionary, in_place: bool) -> Node3D:
	var n := Node3D.new()
	n.name = key
	var body := _mesh(str(t.get("becomes", t.piece)) if in_place else str(t.piece))
	body.name = "body"
	n.add_child(body)
	if t.has("pot"):
		if in_place: body.scale = Vector3.ONE * _grown()
		else:
			var pot := _mesh(t.pot)
			pot.name = "pot"
			n.add_child(pot)
			body.position.y = .235 if t.pot == "pot" else .20
			body.scale = Vector3.ONE * float(t.get("small", 1.0))
	if t.has("print"):
		var sheet: Node3D = PRINTS.sheet(str(t.print), shop.print_of(str(t.print)), .56)
		sheet.position = Vector3(0, .42, .008)
		n.add_child(sheet)
	for w in t.get("words", []): _words(n, w)
	return n

func _words(on: Node3D, w: Array):
	var l := Label3D.new()
	l.text = w[0]
	l.position = w[1]
	l.rotation.x = float(w[3]) if w.size() > 3 else 0.0
	l.font = FONTS.bold()
	l.font_size = 64
	l.pixel_size = float(w[2]) / 64.0
	l.modulate = Color("5a3a22") if w.size() > 3 or on.name.begins_with("stake") else Color("fff3d8")
	l.outline_size = 0
	l.double_sided = false
	l.visibility_range_end = 26.0
	on.add_child(l)

# Plants settle in over the next days.
func _grown() -> float:
	return 1.0 if working else lerpf(1.0, 1.28, clampf((shop.today() - int(record.get("day", 0))) / FULL_DAYS, 0.0, 1.0))

func pose(spot: int) -> Transform3D:
	var s: Array = spots[spot]
	var on: Node3D = _stage[s[0]]
	var at: Vector3 = (DECK if s[0] == "bike" else Vector3.ZERO) + s[1]
	return on.global_transform.orthonormalized() * Transform3D(Basis(Vector3.UP, s[2]) * Basis(Vector3.RIGHT, s[3]), at)

func _start(t: Dictionary) -> Transform3D:
	var f: Array = t.from
	var turned := Basis(Vector3.UP, float(f[2]) if f.size() > 2 else 0.0) * Basis(Vector3.RIGHT, float(f[3]) if f.size() > 3 else 0.0)
	if f[0] != "ground": return (_stage[f[0]] as Node3D).global_transform.orthonormalized() * Transform3D(turned, f[1])
	var at: Vector3 = to_global(f[1])
	at.y = shop.height(Vector2(at.x, at.z)) + float(f[1].y)
	return Transform3D(global_basis * turned, at)

# --- what the hands do --------------------------------------------------------------------------------------------------
func tick(dt: float):
	for p in _loads.keys():
		var load = _loads[p]
		if not load.valid():
			_put_back(p)
			continue
		if shop.gap(p) > shop.LEASH_M or load.p.global_position.y < global_position.y - 4.0:
			_put_back(p)
			continue
		match load.tick(dt):
			"down": _landed(load)
			"over":
				load.let_go()
				_loads.erase(p)
				if _all_set() and _loads.is_empty(): _end = 0.0
	if _end >= 0.0 and working: _ending(dt)

func _all_set() -> bool:
	return things.values().all(func(t): return t.at == "set")

func _ending(dt: float):
	var was := _end
	_end += dt
	if was < .5 and _end >= .5: _put_sign(true)
	if was < 1.3 and _end >= 1.3:
		FX.hearts(self, global_position + Vector3.UP * 1.0, 8)
		shop.sound("match", global_position)
	if _end < END_S: return
	working = false
	_end = -1.0
	shop.finish(id)

func _put_sign(fresh: bool):
	if not spec.has("sign"): return
	var s: Array = spec.sign
	var n := _piece([s[0], s[1], s[2]])
	for w in s[3]: _words(n, w)
	if not fresh: return
	var foot := n.position.y
	n.position.y = foot + .7
	var drop := n.create_tween()
	drop.tween_property(n, "position:y", foot, .38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	drop.tween_callback(func():
		FX.soil(self, n.global_position)
		shop.sound("plant", n.global_position))

func _landed(load: RefCounted):
	var key: String = load.key
	var t: Dictionary = spec.things[key]
	var n: Node3D = things[key].node
	var spot := int(record.set[key])
	things[key].at = "set"
	n.reset_physics_interpolation()
	var at := n.global_position
	var body: MeshInstance3D = n.get_node("body")
	if t.has("pot"):
		var pot: Node3D = n.get_node("pot")
		pot.queue_free()
		body.position.y = 0.0
		var grow := body.create_tween()
		grow.tween_property(body, "scale", Vector3.ONE, .5).from(Vector3.ONE * .5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		FX.soil(self, at + Vector3.UP * .05)
	elif t.has("becomes"):      # the sunshade opens
		body.mesh = load(ART + str(t.becomes) + ".res")
		var open := body.create_tween()
		open.tween_property(body, "scale", Vector3.ONE, .55).from(Vector3(.12, 1.0, .12)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		var settle := body.create_tween()
		settle.tween_property(body, "scale", Vector3.ONE, .34).from(Vector3(1.08, .84, 1.08)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if str(t.get("sound", "")) == "splash": FX.drops(self, at + Vector3.UP * .15)
	FX.stars(self, at + Vector3.UP * .45)
	shop.sound(str(t.get("sound", "plant" if spec.how == "plant" else "pot")), at)
	_welcome(key, spot, .5)
	shop.save()

# Somebody comes for it, from behind the bed, where the trees are.
func _welcome(key: String, spot: int, wait: float):
	var g: Array = spec.things[key].get("guest", [])
	if g.is_empty(): return
	var v := VISITOR.new()
	v.shop = shop
	add_child(v)
	var where := pose(spot).origin
	var turned := global_basis
	var at: Vector3 = where + turned * (g[1] as Vector3)
	if g[0] in ["swamp_rabbit", "grey_squirrel", "dog_corgi"] or g[1].y < .2 and g[0] == "mockingbird": at.y = shop.height(Vector2(at.x, at.z))
	var side := turned * Vector3(1.0 if _guests.size() % 2 == 0 else -1.0, 0, .5 if g[0] in ["swamp_rabbit", "dog_corgi"] else -.8)
	v.come(g[0], at, where + turned * (g[2] as Vector3) if g[2].is_finite() else Vector3.INF, side, wait)
	_guests.append(v)

func look(p: Node3D):
	_targets.erase(p)
	if not working or _end >= 0.0: return
	if str(p.mode) != "walk":
		if not _loads.has(p) and absf(p.speed) < 4.0 and shop.gap(p) < 8.0: _targets[p] = {"kind": "walk", "line": "F to get off and help"}
		return
	if _loads.has(p):
		if not _loads[p].ready(): return
		var key: String = _loads[p].key
		var t: Dictionary = spec.things[key]
		for i in spots.size():
			if _fits(i, key): _offer(p, "set", key, i, str(t.get("line", spec.line)), pose(i).origin, SET_M)
		return
	for key in things: if things[key].at == "from": _offer(p, "take", key, -1, "F to pick up " + str(spec.things[key].name), things[key].node.global_position, TAKE_M)

func _fits(spot: int, key: String) -> bool:
	var only: String = spots[spot][4]
	if only != "" or spec.things[key].has("to"): return only == key
	return not record.set.values().any(func(s): return int(s) == spot)

func _offer(p: Node3D, kind: String, key: String, spot: int, line_: String, at: Vector3, reach: float):
	var to := (at - p.global_position).slide(Vector3.UP)
	var d := to.length()
	if d > reach: return
	var score := d - .7 * (to.normalized().dot(-p.global_basis.z) if d > .1 else 1.0)
	if _targets.has(p) and float(_targets[p].score) <= score: return
	_targets[p] = {"kind": kind, "key": key, "spot": spot, "line": line_, "score": score}

func press(p: Node3D) -> bool:
	var t: Dictionary = _targets.get(p, {})
	if t.is_empty(): return _loads.has(p)      # with full hands nothing else answers
	_targets.erase(p)
	match t.kind:
		"walk": p.mode = "walk"
		"take":
			var load := CARRY.new()
			load.take(p, things[t.key].node, t.key, spec.things[t.key])
			things[t.key].at = "hands"
			_loads[p] = load
			shop.sound("take", things[t.key].node.global_position)
		"set":
			var to := pose(t.spot)
			record.set[t.key] = t.spot      # nobody else takes this spot meanwhile
			_loads[p].put(to, PLANT_S if spec.how == "plant" else SET_S, to.origin.y < global_position.y + .35)
	return true

# Whoever carried it has gone too far or is gone: it stands where it stood before.
func _put_back(p):
	var load = _loads[p]
	_loads.erase(p)
	load.let_go()
	record.set.erase(load.key)
	var n: Node3D = things[load.key].node
	if not is_instance_valid(n): return
	things[load.key].at = "from"
	n.global_transform = _start(spec.things[load.key])
	n.reset_physics_interpolation()

func line(p: Node3D) -> String:
	if _targets.has(p): return str(_targets[p].line)
	return "Carry %s %s" % [spec.things[_loads[p].key].name, spec.over] if _loads.has(p) and _loads[p].ready() else ""      # with full hands nobody is asked to talk

func instruction() -> String:
	if not working or _end >= 0.0: return str(spec.begin)
	return str(spec.carry) if _loads.has(shop.rider()) else str(spec.begin)

# The soft light on the ground: at the thing or the spot she is about to use, else at the nearest one that is left.
func light() -> Array:
	if not working or _end >= 0.0: return []
	var p: Node3D = shop.rider()
	if _loads.has(p) and not _loads[p].ready(): return []
	var t: Dictionary = _targets.get(p, {})
	if t.get("kind", "") == "set": return _lit(pose(t.spot))
	if t.get("kind", "") == "take": return _lit(things[t.key].node.global_transform)
	var best: Array = []
	var near := INF
	if _loads.has(p):
		for i in spots.size(): if _fits(i, _loads[p].key):
			var at := pose(i)
			if at.origin.distance_to(p.global_position) < near:
				near = at.origin.distance_to(p.global_position)
				best = _lit(at)
	else:
		for key in things: if things[key].at == "from":
			var at: Transform3D = things[key].node.global_transform
			if at.origin.distance_to(p.global_position) < near:
				near = at.origin.distance_to(p.global_position)
				best = _lit(at)
	return best

func _lit(at: Transform3D) -> Array:
	return [at.origin + Vector3.UP * .03, .62]

func close():
	for p in _loads.keys(): _put_back(p)
	_targets.clear()
