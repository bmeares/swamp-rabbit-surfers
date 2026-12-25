extends "res://content/stops/stand.gd"
# The old oak in Cleveland Park. Platforms wind up round the trunk; at three of them a hook is waiting for one of the pictures
# she took for Shanna: the bird, the rabbit, the tower. Her own postcards hang there. If she slips she climbs up again.
const DECKS := 10
const ROUND := 2.6           # m from the middle of the trunk to the middle of a platform
const TURN := 50.0           # degrees from one platform to the next
const FIRST := .35           # m: the lowest one
const RISE := .60
const HOOKS := [3, 6, 9]     # platforms with a picture
const OUT := [.91, .83, .77] # m from the middle of the trunk to each frame (trunk tapers up)
const EYES := 1.32           # m above the platform
const SECS := 1.7
const PACE := .58            # so that a jump ends on the next platform and not on the one after it
const NAMES := ["the bird", "the rabbit", "the tower"]
const DRAWN := ["gar_shade", "gar_milkweed", "wet_bridge"]      # when there is no photo on this machine
var _frames := [null, null, null]
var _act := {}
var _pace_was := -1.0
var _pace_set := -1.0
var _leaves: MeshInstance3D
var _season := ""

func _dress():      # as the other trees of the park
	_season = main().env.season
	_leaves.visible = _season != "winter"
	_leaves.mesh = load(ART + ("oak_leaves_fall" if _season == "fall" else "oak_leaves") + ".res")

func deck_at(i: int) -> Vector3:      # the middle of its top, from the foot of the trunk
	var a := deg_to_rad(i * TURN)
	return Vector3(sin(a) * ROUND, FIRST + RISE * i, cos(a) * ROUND)

func build():
	piece("oak_trunk", Vector3.ZERO, null, 260.0)
	_leaves = piece("oak_leaves", Vector3.ZERO, null, 260.0)
	_dress()
	var trunk := CylinderShape3D.new()
	trunk.radius = .82
	trunk.height = 9.0
	solid(trunk, Transform3D(Basis.IDENTITY, Vector3(0, 4.3, 0)))
	var top := BoxShape3D.new()
	top.size = Vector3(2.1, .30, 2.1)
	for i in DECKS:
		var at := deck_at(i)
		var node := Node3D.new()
		add_child(node)
		node.position = at
		node.rotation.y = deg_to_rad(i * TURN)
		piece("deck", Vector3.ZERO, node)
		solid(top, Transform3D(Basis.IDENTITY, Vector3(0, -.15, 0)), node)
		if i > 0:      # two struts down to the trunk
			for s in [-.62, .62]: _strut(node, Vector3(s, -.22, .55), Vector3(s * .5, -minf(1.5, at.y + .1), -ROUND + .72))
		else: piece("stump", Vector3(0, -.55, 0), node)
	for i in got: _frame(int(i))

func _strut(on: Node3D, a: Vector3, b: Vector3):
	var m := piece("log", a, on, 90.0)
	m.basis = Basis.looking_at((b - a).normalized(), Vector3.UP) * Basis.from_scale(Vector3(.62, .62, a.distance_to(b)))

func hook(k: int) -> Transform3D:      # +Z away from the trunk
	var a := deg_to_rad(HOOKS[k] * TURN)
	var r: float = OUT[k]
	return Transform3D(Basis(Vector3.UP, a), Vector3(sin(a) * r, deck_at(HOOKS[k]).y + EYES, cos(a) * r))

func _frame(k: int) -> Node3D:
	if _frames[k]: return _frames[k]
	var f := piece("picture_frame", Vector3.ZERO, null, 90.0)
	f.transform = hook(k)
	var picture := MeshInstance3D.new()
	var quad := QuadMesh.new()
	var photo := _photo(k)
	quad.size = Vector2(.76, .57)
	if photo:
		var wide := float(photo.get_width()) / maxf(1.0, photo.get_height())
		quad.size = Vector2(.78, .78 / wide) if wide > .78 / .58 else Vector2(.58 * wide, .58)
		var paint := StandardMaterial3D.new()
		paint.albedo_texture = photo
		paint.roughness = .9
		picture.material_override = paint
	else: picture.material_override = stops.drawing_done(DRAWN[k])
	picture.mesh = quad
	picture.position.z = .034
	picture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	picture.visibility_range_end = 60.0
	f.add_child(picture)
	_frames[k] = f
	return f

# The postcard she took for this step, or the last one from beside the tower.
func _photo(k: int) -> Texture2D:
	var album := get_node_or_null("/root/Interact")
	var ex = album.get("explore") if album else null
	if ex == null or not ex.has_method("journal"): return null
	var cards: Array = ex.journal().get("postcards", [])
	var tower: Vector3 = stops.wm._place("story:world_unity_tower_view")
	for i in range(cards.size() - 1, -1, -1):
		var m = cards[i]
		if not m is Dictionary: continue
		var target: Dictionary = m.get("photo_target", {}) if m.get("photo_target") is Dictionary else {}
		var hers: bool = target.get("quest", "") == quest and int(target.get("step", -1)) == k + 1
		if k == 2: hers = target.is_empty() and Vector2(float(m.get("x", 0)) - tower.x, float(m.get("z", 0)) - tower.z).length() < 70.0
		if not hers: continue
		var t: Texture2D = load("res://ui/postcards.gd")._texture(m)
		if t: return t
	return null

func says() -> String: return "%s · %d of 3" % [row.goal, got.size()]
func busy() -> bool: return not _act.is_empty()

func _next() -> int:
	for k in 3: if k not in got: return k
	return -1

func aim() -> Vector3:
	var k := _next()
	return to_global(deck_at(HOOKS[k])) if k >= 0 else global_position

func _here() -> int:
	if not working or busy() or rider().mode != "walk": return -1
	for k in 3:
		if k in got: continue
		var d := to_local(rider().global_position) - deck_at(HOOKS[k])
		if Vector2(d.x, d.z).length() < 1.35 and absf(d.y) < .5: return k
	return -1

func line() -> String:
	var k := _here()
	return "" if k < 0 else "F to hang up " + NAMES[k]

func press(p: Node3D) -> bool:
	if busy(): return true
	var k := _here()
	if k < 0: return false
	var hands := BODY.new()
	hands.pace = 6.0
	hands.attach(p.rider_skel)
	_act = {"k": k, "p": p, "t": 0.0, "from": p.global_position, "hands": hands, "parked": p.parked}
	p.parked = true
	p.speed = 0.0
	p.velocity = Vector3.ZERO
	SOUNDS.play(self, "take", p.global_position)
	_frame(k)
	return true

func leave():
	if busy():
		_act.hands.release()
		if is_instance_valid(_act.p): _act.p.parked = _act.parked
		if _act.k not in got and _frames[_act.k]:
			_frames[_act.k].queue_free()
			_frames[_act.k] = null
		_act = {}
	_pace(rider(), false)

func see(_dt: float):
	if main().env.season != _season: _dress()

func tick(dt: float):
	var p := rider()
	var at := to_local(p.global_position)
	_pace(p, p.mode == "walk" and Vector2(at.x, at.z).length() < ROUND + 1.6 and at.y > .15 and at.y < 9.0)
	if not busy(): return
	var was: float = _act.t
	_act.t += dt
	var u := clampf(_act.t / SECS, 0.0, 1.0)
	var end := global_transform * hook(_act.k)
	var stand := end.origin + end.basis.z * .74
	stand.y = to_global(deck_at(HOOKS[_act.k])).y + .02
	p.global_position = (_act.from as Vector3).lerp(stand, smoothstep(0.0, .3, _act.t))
	p._face(lerp_angle(p.rotation.y, end.basis.get_euler().y, 1.0 - exp(-11.0 * dt)))
	var f: Node3D = _frames[_act.k]
	var lift := smoothstep(.12, .55, u)
	f.global_transform = Transform3D(end.basis, end.origin + end.basis.z * lerpf(.36, 0.0, lift) + Vector3.UP * (lerpf(-.42, 0.0, lift) + .05 * sin(PI * lift)))
	if u < .72:
		for s in [1.0, -1.0]: _act.hands.reach("L" if s < 0.0 else "R", f.global_transform * Vector3(s * .40, -.12, .05), (-end.basis.z + Vector3.UP * .4).normalized())
	else: _act.hands.rest()
	if was / SECS < .56 and u >= .56:
		SOUNDS.play(self, "click", end.origin)
		FX.stars(self, end.origin + end.basis.z * .2 + Vector3.UP * .3)
	if u < 1.0: return
	var k: int = _act.k
	got.append(k)      # hung: nothing takes it down again
	leave()
	got.erase(k)
	did(k)

func _pace(p: Node3D, on: bool):
	if p == null: return
	if on:
		if _pace_was < 0.0 or not is_equal_approx(p.speed_mult, _pace_set):
			_pace_was = p.speed_mult
		var want := minf(_pace_was, PACE)
		p.speed_mult = want
		_pace_set = want
	elif _pace_was >= 0.0:
		if is_equal_approx(p.speed_mult, _pace_set):
			p.speed_mult = _pace_was
		_pace_was = -1.0
		_pace_set = -1.0
