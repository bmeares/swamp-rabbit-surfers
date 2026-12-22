extends RefCounted
# The small things her hands do at the stand: cutting a ribbon with somebody, pumping up a soft tire, wiping a wet
# saddle, petting Biscuit. Every press is one stroke; nothing hurries her, and walking away for a while ends the job
# where it is. One job per rider at a time.
const RULES = preload("res://content/valet/rules.gd")
const BIKE = preload("res://content/valet/bicycle.gd")
const BODY = preload("res://content/handwork/body.gd")
const FX = preload("res://content/handwork/fx.gd")
const ART := "res://content/valet/art/"
const SECONDS := {"cut": 1.15, "pump": .36, "wipe": .44, "pet": 1.5}      # one cut, one stroke, one good pat
const PUMPS := 5
const WIPES := 3
const PATIENCE := 8.0        # s without a press before pump and cloth go back
const HANDS_Y := 1.16        # m: where a ribbon is held to be cut
var desk: Node3D
var works := {}              # rider -> {kind, guest, t, n, quiet, ...}
var _bodies := {}            # rig owner -> body.gd
var _pump: Node3D
var _handle: Node3D
var _cloth: Node3D
var _span: Node3D
var _snips: Array = []

func setup(mission: Node3D): desk = mission

func busy(p: Node3D) -> bool: return works.has(p)

func line(p: Node3D) -> String:
	if not works.has(p) or works[p].get("over", false): return ""
	return str({"pump": "F to pump", "wipe": "F to wipe"}.get(works[p].kind, ""))

func clear():
	for w in works.values(): _put_away(w)
	works.clear()
	for who in _bodies: _bodies[who].release()
	_bodies.clear()
	for n in [_pump, _handle, _cloth, _span] + _snips: if is_instance_valid(n): n.queue_free()
	_pump = null; _handle = null; _cloth = null; _span = null
	_snips.clear()

func _hands(who: Node3D, rig: Skeleton3D):
	if not _bodies.has(who) or not _bodies[who].attached():
		_bodies[who] = BODY.new()
		_bodies[who].attach(rig)
	return _bodies[who]

func _let_down(who: Node3D):
	if not _bodies.has(who): return
	_bodies[who].rest()
	_bodies[who].drop = 0.0
	_bodies[who].lean = 0.0

func _prop(piece: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = load(ART + piece + ".res")
	m.visibility_range_end = 40.0
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	desk.add_child(m)
	return m

func _begin(p: Node3D, kind: String, guest: RefCounted, spot: Vector3, look: Vector3) -> Dictionary:
	var w := {"kind": kind, "guest": guest, "t": 0.0, "n": 0, "quiet": 0.0, "spot": spot, "look": look}
	works[p] = w
	_hands(p, p.rider_skel)
	return w

# --- cutting a ribbon: both hold an end, with the bike between them ------------------------------------------------
func cut(p: Node3D, guest: RefCounted):
	var owner_at: Vector3 = guest.who.global_position
	var spot: Vector3 = guest.bike.global_transform * Vector3(.60, 0, .30)
	if _side(guest.bike, p) < 0.0:      # she is on the river side too: face to face with them
		var away: Vector3 = p.global_position - owner_at
		away.y = 0.0
		spot = owner_at + (away.normalized() if away.length() > .1 else guest.bike.global_basis.z) * 1.02
	var w := _begin(p, "cut", guest, spot, owner_at)
	guest.to(guest.At.CUTTING)
	_hands(guest.who, guest.who.skeleton)
	if not is_instance_valid(_span):
		_span = _prop("ribbon_span")
		for i in 2: _snips.append(_prop("scissor"))
	RULES.dye(_span, int(guest.row.ribbon))
	w["cloth"] = _span

func _cut_tick(p: Node3D, w: Dictionary):
	var guest: RefCounted = w.guest
	guest.who.look_at_point = p.global_position
	var a: Vector3 = p.global_position + Vector3.UP * HANDS_Y
	var b: Vector3 = guest.who.global_position + Vector3.UP * HANDS_Y * lerpf(.86, 1.0, guest.who.k)
	var way := a.direction_to(b)
	var middle := (a + b) * .5
	var side := way.cross(Vector3.UP).normalized()
	var hers := middle - way * .22
	var theirs := middle + way * .22
	var mine = _hands(p, p.rider_skel)
	var other = _hands(guest.who, guest.who.skeleton)
	mine.lean = .10
	mine.reach("L", hers, (way - side * .3).normalized())
	other.reach("L", theirs, (-way + side * .3).normalized())
	var u: float = w.t
	var near := smoothstep(.22, .55, u) * (1.0 - smoothstep(.72, 1.0, u))
	var tip := middle - way * .02 - side * lerpf(.20, .055, near)
	mine.reach("R", tip - side * .10 - way * .02, (side + way * .35).normalized())
	_span.visible = u > .16 and u < .62
	_span.global_transform = Transform3D(Basis(way, Vector3.UP, way.cross(Vector3.UP)).orthonormalized().scaled_local(Vector3(.88 * smoothstep(.12, .34, u), 1, 1)), middle)
	var open := .42 * (1.0 - smoothstep(.55, .62, u)) + .05
	for i in 2:
		_snips[i].visible = u > .10 and u < .92
		var facing := Basis.looking_at(side, Vector3.UP)
		var turned := facing * Basis(Vector3.UP, open * (1.0 if i == 0 else -1.0)) * (Basis() if i == 0 else Basis(Vector3.BACK, PI))
		_snips[i].global_transform = Transform3D(turned, tip)
	if w.n == 0 and u > .60:
		w.n = 1
		desk.sound("snip", middle)
		var ribbon: Dictionary = RULES.RIBBONS[int(guest.row.ribbon)]
		FX.burst(desk, middle, FX.STAR, [ribbon.ground, ribbon.mark], 9, 1.3, .09)
		_let_down(guest.who)
		guest.cut()
	if u >= 1.0: _done(p)

# --- pump ------------------------------------------------------------------------------------------------------------
func pump(p: Node3D, guest: RefCounted):
	var side := _side(guest.bike, p)
	var out: Vector3 = guest.bike.global_basis.x.normalized() * side
	var at: Vector3 = guest.bike.global_transform * Vector3(side * .43, 0, BIKE.FRONT_HUB)
	at.y = desk.site.height(Vector2(at.x, at.z))
	if not is_instance_valid(_pump):
		_pump = _prop("pump")
		_handle = _prop("pump_handle")
	_pump.global_transform = Transform3D(Basis(Vector3.UP, atan2(out.z, -out.x) + PI), at)
	_pump.show()
	_handle.show()
	var w := _begin(p, "pump", guest, at + out * .42, at)
	w["at"] = at
	w.t = 1.0
	press(p)

func _pump_tick(p: Node3D, w: Dictionary):
	var down := sin(clampf(w.t, 0.0, 1.0) * PI)
	var h := lerpf(.94, .64, down)
	_handle.global_transform = Transform3D(_pump.global_basis, w.at + Vector3.UP * (h - .02))
	var body = _hands(p, p.rider_skel)
	body.drop = .10 + .10 * down
	body.lean = .28 + .16 * down
	var fwd: Vector3 = -p.global_basis.z
	for s in [1.0, -1.0]:
		body.reach("L" if s > 0.0 else "R", w.at + Vector3.UP * h + p.global_basis.x * s * .10, (Vector3.DOWN + fwd * .6).normalized())
	w.guest.bike.settle(1.0 / 60.0)

# --- cloth -----------------------------------------------------------------------------------------------------------
func wipe(p: Node3D, guest: RefCounted):
	if not is_instance_valid(_cloth): _cloth = _prop("cloth")
	_cloth.show()
	var w := _begin(p, "wipe", guest, guest.bike.global_transform * Vector3(_side(guest.bike, p) * .54, 0, .28), guest.bike.saddle())
	w.t = 1.0
	press(p)

func _wipe_tick(p: Node3D, w: Dictionary):
	var bike: Node3D = w.guest.bike
	var on: Vector3 = bike.saddle() + bike.global_basis.z * sin(clampf(w.t, 0.0, 1.0) * TAU) * .10 + Vector3.UP * .022
	_cloth.global_transform = Transform3D(bike.global_basis.orthonormalized(), on)
	var body = _hands(p, p.rider_skel)
	body.lean = .20
	body.reach("R", on + Vector3.UP * .035, (Vector3.DOWN * .7 - p.global_basis.z).normalized())

# --- dog -------------------------------------------------------------------------------------------------------------
func pet(p: Node3D, guest: RefCounted):
	var dog: Node3D = guest.dog
	var from: Vector3 = p.global_position - dog.global_position
	from.y = 0.0
	_begin(p, "pet", guest, dog.global_position + from.normalized() * dog.stoop()[0], dog.global_position)
	dog.pet()
	dog.face(p.global_position)
	FX.hearts(desk, dog.global_position + Vector3.UP * .78, 6)
	desk.sound("dog_bark", dog.global_position, -10.0, 1.12)

func _pet_tick(p: Node3D, w: Dictionary):
	var dog: Node3D = w.guest.dog
	var head: Vector3 = dog.head()
	var body = _hands(p, p.rider_skel)
	body.drop = dog.stoop()[1]
	body.lean = dog.stoop()[2]
	var stroke := sin(w.t * 22.0)
	body.reach("L", head + p.global_basis.x * .05 * stroke + Vector3.UP * .03, (Vector3.DOWN * .8 - p.global_basis.z).normalized())
	if w.t >= 1.0: _done(p)

# --- all of them -----------------------------------------------------------------------------------------------------
func _side(bike: Node3D, p: Node3D) -> float:
	return 1.0 if (bike.global_transform.affine_inverse() * p.global_position).x >= 0.0 else -1.0

func press(p: Node3D):
	var w: Dictionary = works[p]
	if w.kind not in ["pump", "wipe"] or w.t < .6 or w.get("over", false): return
	w.t = 0.0
	w.n += 1
	w.quiet = 0.0
	var bike: Node3D = w.guest.bike
	if w.kind == "pump":
		desk.sound("pump", w.at, 0.0, .94 + w.n * .035)
		bike.set_soft(1.0 - float(w.n) / PUMPS)
		w["over"] = w.n >= PUMPS
	else:
		desk.sound("wipe", bike.saddle(), 0.0, 1.0 + .06 * (w.n % 2))
		FX.drops(desk, bike.saddle(), 7)
		bike.set_wet(1.0 - float(w.n) / WIPES)
		w["over"] = w.n >= WIPES

func tick(dt: float):
	for p in works.keys():
		var w: Dictionary = works[p]
		if not is_instance_valid(p) or not is_instance_valid(w.guest.bike):
			_put_away(w)
			works.erase(p)
			continue
		w.t += dt / float(SECONDS[w.kind])
		w.quiet += dt
		# she stands where the work is, and looks at it
		p.speed = 0.0
		p.velocity = Vector3(0, minf(p.velocity.y, 0.0), 0)
		p.set("_mode_armed", false)
		var ease_ := 1.0 - exp(-10.0 * dt)
		p.global_position = p.global_position.lerp(Vector3(w.spot.x, p.global_position.y, w.spot.z), ease_)
		var to: Vector3 = w.look - p.global_position
		if Vector2(to.x, to.z).length() > .15: p._face(lerp_angle(p.rotation.y, atan2(-to.x, -to.z), ease_))
		match w.kind:
			"cut": _cut_tick(p, w)
			"pump": _pump_tick(p, w)
			"wipe": _wipe_tick(p, w)
			"pet": _pet_tick(p, w)
		if w.kind in ["pump", "wipe"]:
			if w.get("over", false) and w.t >= 1.15:
				w.guest.row.job = ""
				FX.stars(desk, w.look + Vector3.UP * (.35 if w.kind == "pump" else .12))
				desk.sound("ready", w.look)
				_done(p)
			elif w.quiet > PATIENCE: _done(p)
	for who in _bodies.keys():
		if not is_instance_valid(who):
			_bodies.erase(who)
		elif not works.has(who) and _bodies[who].idle():
			_bodies[who].release()
			_bodies.erase(who)

func _put_away(w: Dictionary):
	match w.kind:
		"pump": for n in [_pump, _handle]: if is_instance_valid(n): n.hide()
		"wipe": if is_instance_valid(_cloth): _cloth.hide()
		"cut": for n in [_span] + _snips: if is_instance_valid(n): n.hide()

func _done(p: Node3D):
	_put_away(works[p])
	works.erase(p)
	_let_down(p)
	desk.look_again()
