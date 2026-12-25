extends "res://content/room_to_grow/beat.gd"
# BEAT 1 · YARD RAISING. Carry the four pieces from the drop pile onto the yard grid.
# The yard answers at once: the tiles the caregivers can watch, footprints from the gate to the pickup desk and a ripple
# round the garden, each green or red, the nearest red one with a few words; the children hop or shake their heads.
# Any finished yard opens at the gate bell; three greens open it by themselves. The side toward the pile stays open until then.
const PROMPTS = preload("res://ui/input_prompts.gd")
const HANDS = preload("res://content/handwork/body.gd")
const CANOPY = preload("res://camera/canopy.gd")
const PILE := {"play": Vector2(-5.2, -5.7), "seat": Vector2(-2.9, -5.7), "pickup": Vector2(-.6, -5.7), "garden": Vector2(1.7, -5.7)}   # yard-local, a row north of the fence
const KID_SPOTS := [Vector2(-6.2, -3.4), Vector2(-6.7, -2.2), Vector2(3.9, -5.6)]   # by the open side: they run in from there
const CARER_SPOT := Vector2(.4, 5.9)
const TINA_SPOT := Vector2(-6.3, 3.6)
const AREA_M := 15.0          # Use belongs to the yard this close to its centre
const REACH_M := 2.3          # pick up a piece this close in front of you
const BELL_M := 2.6           # the gate bell
const FINISH_DELAY := 3.4     # seconds of celebration before the chapter moves on
const STEP_M := .46           # from one footprint to the next
const PATH_DOT_S := .07       # the walking path draws one footstep at a time
const BORED_EVERY := 4.5
const HINT_Y := {"play": 2.7, "seat": 1.5, "pickup": 2.5, "garden": 1.6}   # m: a red hint's height over its piece
const CAM_BACK := 5.2         # the yard view: this far behind the rider ...
const CAM_UP := 6.6           # ... this high ...
const CAM_EASE := 4.0         # ... easing in at this rate
const CAM_FOV := 62.0
const VIEWS := [Vector2(0, 1), Vector2(.35, 1), Vector2(-.35, 1), Vector2(0, .72), Vector2(.7, 1), Vector2(-.7, 1), Vector2(.35, .72), Vector2(-.35, .72),
	Vector2(.7, .72), Vector2(-.7, .72), Vector2(0, .5), Vector2(.5, .5), Vector2(-.5, .5), Vector2(1.1, .8), Vector2(-1.1, .8)]   # rad round her, share of CAM_UP
const CAM_GLIDE_S := 1.1      # from her own view and back to it
const LEAF_FREE_M := 8.0      # so wide the leaves between this view and the yard give way (big trees stand around it)
const HOLD_UP := 1.98         # m: she carries a piece over her head, both hands on it
const HOLD_WIDE := .40
const HOLD_SIZE := .42
const HELP_M := 3.2           # so near Tina the button offers her tip
const RUN := 2.6              # m/s
const SEAT := Vector2(.36, .0)     # on the bench: beside its middle
var cam: Camera3D
var _share := 0.0             # of the yard view in the picture
var _cam_at := Vector3.ZERO
var _cam_aim := Vector3.ZERO
var _hints: Array = []
const BUILD_M := 220.0        # the yard is staged when the rider comes this close
const SHOW_M := 45.0          # the yard answers this close
var built := false
var pieces := {}
var kids: Array = []
var carer: Node3D
var tina: Node3D
var cursor: Node3D
var tip_arrow: Node3D
var overlay: Node3D
var ripple: MeshInstance3D
var path_dots: Array = []
var target := -1
var _states := {}
var _finish_t := -1.0
var _dot_t := 0.0
var _bored_t := 0.0
var _idle_t := 0.0
var _tip := {}
var _hands: RefCounted
var _runs: Array = []         # [{node, way: [yard-local], look: Vector2}] children on their way to the play corner
var _carer_tween: Tween
var _said := ""

func begin():
	if not saved.get("layout") is Dictionary: saved.layout = {}
	if not saved.has("tips"): saved.tips = 0
	saved.carry = ""   # a reload puts a carried piece back on the pile

# The yard, its pieces and its people appear once the rider is on the way in (BUILD_M).
func _build():
	built = true
	mission.build_yard(root, {}, false)
	keep_clear(true, mission.yard_xz(Vector2.ZERO))
	for x in [-4.05, .55]: add(PROPS.pallet(), mission.yard_xz(Vector2(x, -5.7)))
	for id in RULES.PIECES:
		var node: Node3D = PROPS.piece(id); root.add_child(node); pieces[id] = node
	cursor = PROPS.cursor(mission.yard_ground); root.add_child(cursor)
	tip_arrow = PROPS.tip_arrow(); root.add_child(tip_arrow); tip_arrow.visible = false
	overlay = Node3D.new(); overlay.name = "Signals"; root.add_child(overlay)
	var center := Vector2.ZERO
	for i in KID_SPOTS.size():
		var at: Vector2 = KID_SPOTS[i]
		person(PROPS.KID_ROWS[i], mission.yard_ground(at), facing_yaw(mission.yard_xz(at), mission.yard_xz(center)), _got_kid)
	person(PROPS.CARER_ROW, mission.yard_ground(CARER_SPOT), facing_yaw(mission.yard_xz(CARER_SPOT), mission.yard_xz(center)), _got_carer)
	person(mission.tina_row(), mission.yard_ground(TINA_SPOT), facing_yaw(mission.yard_xz(TINA_SPOT), mission.yard_xz(center)), _got_tina, "wave")
	_refresh(false)

func _got_kid(n: Node3D):
	kids.append(n)
	playful.append(n)
func _got_carer(n: Node3D):
	carer = n
	_seat_carer()
func _got_tina(n: Node3D):
	tina = n
	mission.tina = n
	if saved.get("intro", false): return
	saved.intro = true
	say("Here's the yard! Carry each piece in from the pile.", 4.0)

# --- per frame -------------------------------------------------------------------------------
func tick(dt: float):
	var p := rider()
	var dist := _local(p.global_position).length()
	if not built:
		if dist < BUILD_M: _build()
		return
	if dist > SHOW_M and _finish_t < 0.0:
		if _share > 0.0:   # the map carried her off out of the middle of the yard: her own view again
			_share = 0.0
			_update_camera(p, 0.0, false)
		return
	saved.seconds = float(saved.seconds) + dt
	var near := dist < AREA_M
	if near and str(p.mode) != "walk":
		p.mode = "walk"
	target = _target_cell(p) if near else -1
	_update_camera(p, dt, near and (_finish_t < 0.0 or _finish_t > CAM_GLIDE_S))
	_show_nearest_hint(p)
	_update_cursor()
	_update_carry(p)
	_animate(dt)
	_nudge(dt)
	_run_children(dt)
	if instruction() != _said:
		if _said != "": mission.tell()
		_said = instruction()
	if _finish_t >= 0.0:
		_finish_t -= dt
		if _finish_t < FINISH_DELAY - 1.8: romp(dt)
		if _finish_t < 0.0: _finish()

func _local(at: Vector3) -> Vector2:
	var c: Vector3 = mission.yard_center()
	return Vector2(at.x - c.x, at.z - c.z)

func _forward_local(p: Node3D) -> Vector2:
	var f: Vector3 = -p.global_basis.z
	return Vector2(f.x, f.z).normalized() if Vector2(f.x, f.z).length() > .01 else Vector2(0, -1)

func _target_cell(p: Node3D) -> int:
	var ahead := _local(p.global_position) + _forward_local(p) * RULES.CELL_M * .8
	return RULES.local_cell(ahead)

func _update_cursor():
	var carrying := str(saved.carry) != ""
	cursor.visible = target >= 0 and _finish_t < 0.0 and (carrying or RULES.occupant(saved.layout, target) != "")
	if not cursor.visible: return
	PROPS.aim_cursor(cursor, target, RULES.facing(_forward_local(rider())) if carrying else -1)

# Held overhead, facing where she faces: the way it will face when she sets it down.
func _update_carry(p: Node3D):
	var id := str(saved.carry)
	if id == "":      # the piece itself was set down (_refresh placed it)
		if _hands: _hands.rest()
		return
	var node: Node3D = pieces[id]
	node.global_position = p.global_position + Vector3.UP * HOLD_UP
	var f := _forward_local(p)
	var d: Vector2i = RULES.DIRS[RULES.facing(f)]
	node.rotation.y = atan2(-float(d.x), -float(d.y))
	node.scale = Vector3.ONE * HOLD_SIZE
	if (_hands == null or _hands.rig() != p.rider_skel) and is_instance_valid(p.rider_skel):
		if _hands: _hands.release()
		_hands = HANDS.new()
		_hands.attach(p.rider_skel)
	if _hands == null: return
	for side in ["L", "R"]:
		_hands.reach(side, node.global_position + p.global_basis.x.normalized() * (HOLD_WIDE if side == "L" else -HOLD_WIDE), Vector3.UP)

func _animate(dt: float):
	if is_instance_valid(ripple):
		var k := fmod(saved.seconds * .6, 1.0)
		ripple.scale = Vector3(1.0 + k * .9, .2, 1.0 + k * .9)
		(ripple.material_override as StandardMaterial3D).albedo_color.a = .85 * (1.0 - k)
	if not path_dots.is_empty():
		_dot_t += dt
		var shown := int(_dot_t / PATH_DOT_S)
		for i in path_dots.size(): path_dots[i].visible = i <= shown
	if tip_arrow.visible:
		var base: Vector3 = mission.yard_ground(RULES.cell_local(int(_tip.get("cell", 0))))
		tip_arrow.global_position = base + Vector3.UP * (2.4 + sin(saved.seconds * 5.0) * .2)
		tip_arrow.rotation.y += dt * 2.0

# Children get bored when nothing works; Tina offers her tip when a yard stalls.
func _nudge(dt: float):
	var greens := RULES.greens(saved.layout)
	_bored_t += dt
	if greens == 0 and _bored_t > BORED_EVERY and not kids.is_empty():
		_bored_t = 0.0
		var kid: Node3D = kids[randi() % kids.size()]
		PROPS.hop(kid, false)
	_idle_t += dt
	if not saved.get("tip_hint", false) and float(saved.seconds) > RULES.TIP_AFTER_S and greens < 3:
		saved.tip_hint = true
		say("Stuck? With empty hands, press %s and I'll point." % PROMPTS.key("use"), 4.0)

# --- Use: pick up, set down, the gate bell, Tina's tip ----------------------------------------
func use(p: Node3D) -> bool:
	var here := _local(p.global_position)
	if not built or here.length() > AREA_M or _finish_t >= 0.0: return false
	if str(p.mode) != "walk": p.mode = "walk"
	var carry := str(saved.carry)
	if carry == "" and RULES.complete(saved.layout) and here.distance_to(PROPS.gate_spot()) < BELL_M:
		_open_yard()
		return true
	if carry != "":
		if target >= 0:
			_set_down(carry, target, RULES.facing(_forward_local(p)))
		elif here.distance_to(PILE[carry]) < 3.5:
			saved.carry = ""; _refresh(true)
			mission.sound("ui_back")
		else:
			mission.content.main.msg = "Face a tile in the yard to set it down."
		return true
	var pick := _pickable(p)
	if pick != "":
		saved.carry = pick
		if saved.layout.has(pick): saved.layout.erase(pick)
		mission.sound("party_pickup", null, -4.0)
		_refresh(true)
		return true
	_give_tip()
	return true

func _pickable(p: Node3D) -> String:
	var here := _local(p.global_position)
	var f := _forward_local(p)
	if target >= 0:
		var occ := RULES.occupant(saved.layout, target)
		if occ != "": return occ
	var best := ""; var best_d := REACH_M
	for id in RULES.PIECES:
		if saved.layout.has(id): continue
		var at: Vector2 = PILE[id]
		var d := here.distance_to(at) - .6 * (at - here).normalized().dot(f)   # the piece you face wins a tie
		if d < best_d and (at - here).dot(f) > -0.5:
			best = id; best_d = d
	return best

func _set_down(piece: String, cell: int, f: int):
	var before := _states.duplicate()
	saved.carry = RULES.place(saved.layout, piece, cell, f)
	mission.sound("party_pop", null, -3.0)
	if not _tip.is_empty() and str(_tip.piece) == piece: _hide_tip()
	_refresh(true)
	_react(before)
	if RULES.complete(saved.layout) and RULES.greens(saved.layout) == 3 and str(saved.carry) == "":
		_celebrate()
	elif RULES.complete(saved.layout) and str(saved.carry) == "" and not saved.get("bell_hint", false):
		saved.bell_hint = true
		say("All four in! Tweak it, or ring the gate bell to open.", 4.0)

func _give_tip():
	_tip = RULES.tip(saved.layout)
	if _tip.is_empty():
		say("It's lovely already. Ring the gate bell when you're happy.", 3.5)
		return
	saved.tips = int(saved.tips) + 1
	tip_arrow.visible = true
	var piece: String = _tip.piece
	var dir: String = ["north", "east", "south", "west"][int(_tip.facing)]
	var line := "Try the %s on the arrow" % RULES.NAMES[piece].to_lower()
	if piece == "seat": line += ", facing %s toward the play corner" % dir if saved.layout.has("play") else ", facing %s" % dir
	say(line + ".", 4.5)
	mission.sound("party_tick")
	if is_instance_valid(tina): mission.clip(tina, "talk")

func _hide_tip():
	_tip = {}
	tip_arrow.visible = false

# --- the yard's live answer --------------------------------------------------------------------
func _refresh(animate: bool):
	for id in RULES.PIECES:
		var node: Node3D = pieces[id]
		if str(saved.carry) == id: continue
		node.scale = Vector3.ONE
		if saved.layout.has(id):
			mission.place_piece(node, int(saved.layout[id][0]), int(saved.layout[id][1]))
			if animate:
				node.scale = Vector3(1.15, .7, 1.15)
				node.create_tween().tween_property(node, "scale", Vector3.ONE, .22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			node.global_position = mission.yard_ground(PILE[id]) + Vector3.UP * .16
			node.rotation.y = PI      # its front to the yard
	_draw_signals()
	_seat_carer()

# The caregiver sits down on the bench wherever it stands, and gets up when it is carried off.
var _seated := []
func _seat_carer():
	if not is_instance_valid(carer): return
	var seat: Array = saved.layout.get("seat", [])
	if seat == _seated: return
	_seated = seat.duplicate()
	if _carer_tween: _carer_tween.kill()
	var to := CARER_SPOT; var yaw := facing_yaw(CARER_SPOT, Vector2.ZERO)
	if not seat.is_empty():
		var d := Vector2(RULES.DIRS[int(seat[1])])
		to = RULES.cell_local(int(seat[0])) + d * SEAT.y + d.orthogonal() * SEAT.x
		yaw = atan2(-d.x, -d.y)
	var from := _local(carer.global_position)
	if seat.is_empty() and from.distance_to(to) < .1: return
	carer.rotation.y = facing_yaw(from, to)
	mission.clip(carer, "walk")
	_carer_tween = carer.create_tween()
	_carer_tween.tween_method(func(k: float): carer.global_position = mission.yard_ground(from.lerp(to, k)), 0.0, 1.0, clampf(from.distance_to(to) / RUN, .3, 2.2))
	_carer_tween.tween_callback(func():
		carer.rotation.y = yaw
		mission.clip(carer, "idle" if seat.is_empty() else "sit"))

func _draw_signals():
	for c in overlay.get_children(): c.queue_free()
	path_dots.clear(); ripple = null; _dot_t = 0.0; _hints.clear()
	var sigs := RULES.signals(saved.layout)
	var layout: Dictionary = saved.layout
	if layout.has("seat"):
		var seat: Array = layout.seat
		var color: Color = PROPS.GREEN if sigs.sight.state == "green" else (PROPS.RED if sigs.sight.state == "red" else PROPS.GREY)
		var watched: Array = RULES.fan_cells(seat)
		if not watched.is_empty(): overlay.add_child(PROPS.cell_tint(mission.yard_ground, watched, color))
		if sigs.sight.state == "red": _hint_at("seat", sigs.sight.hint)
	if layout.has("pickup"):
		var color: Color = PROPS.GREEN if sigs.path.state == "green" else PROPS.RED
		var pts: Array = [RULES.gate_local()]
		for c in sigs.path.get("cells", []): pts.append(RULES.cell_local(int(c)))
		var foot := 0
		for i in pts.size() - 1:
			var way: Vector2 = pts[i + 1] - pts[i]
			var n := int(way.length() / STEP_M)
			for k in n:
				if i == pts.size() - 2 and k > n - 3: break      # up to the desk, not under it
				var print: MeshInstance3D = PROPS.footprint(color)
				overlay.add_child(print)
				foot += 1
				var at: Vector2 = pts[i] + way * (float(k) + .5) / n + way.normalized().orthogonal() * (.13 if foot % 2 == 0 else -.13)
				print.global_position = mission.yard_ground(at) + Vector3.UP * .11
				print.rotation.y = atan2(-way.x, -way.y)
				print.visible = false
				path_dots.append(print)
		if sigs.path.state == "red": _hint_at("pickup", sigs.path.hint)
	if layout.has("garden"):
		var color: Color = PROPS.GREEN if sigs.quiet.state == "green" else (PROPS.RED if sigs.quiet.state == "red" else PROPS.GREY)
		ripple = PROPS.ripple(color); overlay.add_child(ripple)
		ripple.global_position = mission.yard_ground(RULES.cell_local(int(layout.garden[0]))) + Vector3.UP * .15
		if sigs.quiet.state == "red": _hint_at("garden", sigs.quiet.hint)
	_states = {}
	for id in sigs: _states[id] = sigs[id].state

# What a red signal asks for, over its piece: only the one nearest to her, so that words never pile up.
func _hint_at(piece: String, text: String):
	var at := RULES.cell_local(int(saved.layout[piece][0]))
	var words: Label3D = PROPS.hint(text, PROPS.RED)
	overlay.add_child(words); words.global_position = mission.yard_ground(at) + Vector3.UP * HINT_Y[piece]; words.visible = false
	_hints.append({"local": at, "words": words})

func _show_nearest_hint(p: Node3D):
	var here := _local(p.global_position)
	var best := -1; var best_d := INF
	for i in _hints.size():
		var d: float = here.distance_to(_hints[i].local)
		if d < best_d: best = i; best_d = d
	for i in _hints.size():
		if is_instance_valid(_hints[i].words): _hints[i].words.visible = i == best and str(saved.carry) == "" and _finish_t < 0.0

# A higher, closer view while she builds, so that the yard fills the picture (controls stay rider-relative). It glides out
# of her own view and back into it.
var _view := 0                 # which of VIEWS it has
var _views: Array = []         # how much stands in the way of each
var _looked := [Vector3.INF, Vector3.ZERO]
func _update_camera(p: Node3D, dt: float, near: bool):
	var own = p.get("cam")
	if not own is Camera3D: return
	_share = move_toward(_share, 1.0 if near else 0.0, dt / CAM_GLIDE_S)
	if _share <= 0.0:
		if is_instance_valid(cam) and cam.current: own.current = true
		CANOPY.stage = Vector2.ZERO
		return
	var fwd := Vector3(-p.global_basis.z.x, 0, -p.global_basis.z.z).normalized()
	var c: Vector3 = mission.yard_center()
	_look_round(p.global_position, fwd)
	var pos: Vector3 = _seat_of(_view, p.global_position, fwd)
	var aim: Vector3 = p.global_position.lerp(c, .35) + fwd * 1.5 + Vector3.UP * .4
	var head: Vector3 = p.global_position + Vector3.UP * 1.5
	var arm := head.distance_to(pos)
	pos = head + (pos - head) / arm * CANOPY.trunk_arm(head, (pos - head) / arm, arm)   # in front of a trunk, not behind it
	if not is_instance_valid(cam):
		cam = Camera3D.new(); cam.name = "YardCam"; root.add_child(cam)
	if not cam.current:
		_cam_at = pos; _cam_aim = aim
	var k := 1.0 - exp(-CAM_EASE * dt)
	_cam_at = _cam_at.lerp(pos, k)
	_cam_aim = _cam_aim.lerp(aim, k)
	var share := smoothstep(0.0, 1.0, _share)
	cam.global_transform = own.global_transform.interpolate_with(Transform3D(Basis.IDENTITY, _cam_at).looking_at(_cam_aim, Vector3.UP), share)
	cam.fov = lerpf(own.fov, CAM_FOV, share)
	cam.current = true
	CANOPY.stage = Vector2(cam.global_position.distance_to(c), LEAF_FREE_M * share)

func _seat_of(view: int, at: Vector3, fwd: Vector3) -> Vector3:
	return at - fwd.rotated(Vector3.UP, VIEWS[view].x) * CAM_BACK * (1.5 - .5 * VIEWS[view].y) + Vector3.UP * CAM_UP * VIEWS[view].y   # lower: farther back

# Big trees stand around the yard: the lens takes the first of its places without a crown or its bare boughs before it. One place
# is looked at every tick, once she has moved on or turned, and it keeps the one it has while that is clear.
func _look_round(at: Vector3, fwd: Vector3):
	if _views.size() >= VIEWS.size():
		if _looked[0].distance_to(at) < .8 and _looked[1].dot(fwd) > .95: return
		_views.clear()
	if _views.is_empty(): _looked = [at, fwd]
	var k := _views.size()
	var lens := _seat_of(k, _looked[0], _looked[1])
	var bad: float = absf(VIEWS[k].x) * .5 + (1.0 - VIEWS[k].y) * 1.2 - (.35 if k == _view else 0.0)
	if CANOPY.is_in_canopy(lens): bad += 3.0
	for to: Vector3 in [_looked[0] + Vector3.UP * 1.2, _looked[0] + _looked[1] * 4.0 + Vector3.UP * .8]:
		if CANOPY.occluded_by_canopy(lens, to): bad += 2.0
	_views.append(bad)
	if _views.size() == VIEWS.size(): _view = _views.find(_views.min())

# Kids cheer a signal turning green and frown at one turning red.
func _react(before: Dictionary):
	var i := 0
	for id in RULES.SIGNALS:
		var was := str(before.get(id, "wait")); var now := str(_states.get(id, "wait"))
		if was == now or kids.is_empty(): continue
		var kid: Node3D = kids[i % kids.size()]; i += 1
		if now == "green":
			PROPS.hop(kid, true); mission.clip(kid, "wave")
			mission.sound("coin_pickup", null, -6.0, 1.0 + .1 * i)
		elif now == "red":
			PROPS.hop(kid, false); mission.clip(kid, "idle")
			mission.sound("party_bump", null, -10.0)

func _celebrate():
	_open_up("party_cup", 0.0)
	PROPS.confetti(root, mission.yard_ground(Vector2.ZERO) + Vector3.UP * 2.0, 70)
	say("Grown-ups can see play, pickup is quick and the garden stays calm.", 3.2)

func _open_yard():
	mission.sound("bicycle_bell")
	PROPS.swing(root.get_node_or_null("Gate"))
	_open_up("party_cup", -4.0)
	say(["It works. Families will make it their own.", "That's a good yard. The kids think so too.", "Grown-ups can see play, pickup is quick and the garden stays calm."][RULES.yard_stars(saved.layout) - 1], 3.2)

# The children run in, the last side of the fence goes up behind them.
func _open_up(tune: String, db: float):
	_finish_t = FINISH_DELAY
	mission.voices.hush()
	mission.told()
	mission.hud.popup("The yard is open!", 2.0)
	mission.sound(tune, null, db)
	_hide_tip()
	for c in overlay.get_children(): c.queue_free()
	path_dots.clear(); ripple = null; _hints.clear()
	mission.raise_side(root)
	if not saved.layout.has("play"): return
	var play := int(saved.layout.play[0])
	var sides: Array = []
	for d: Vector2i in RULES.DIRS:
		var cr: Vector2i = RULES.col_row(play) + d
		var c := RULES.cell(cr.x, cr.y)
		if c < 0 or RULES.occupant(saved.layout, c) == "": sides.append([c, Vector2(d)])
	for i in kids.size():
		if not is_instance_valid(kids[i]) or sides.is_empty(): continue
		var side: Array = sides[i % sides.size()]
		var stand: Vector2 = RULES.cell_local(play) + side[1] * (1.35 if side[0] >= 0 else 1.0) + side[1].orthogonal() * (.35 if i >= sides.size() else -.2)
		var way := _way(_local(kids[i].global_position), int(side[0]) if side[0] >= 0 else play)
		if way.is_empty(): continue      # walled in: this one watches from outside
		way[-1] = stand
		mission.clip(kids[i], "walk")
		_runs.append({"node": kids[i], "way": way, "look": RULES.cell_local(play)})

# From the open side over free tiles to `goal`; [] when everything is taken.
func _way(from: Vector2, goal: int) -> Array:
	var came := {}; var queue: Array = []
	var doors: Array = range(RULES.GRID).filter(func(c): return c == goal or RULES.occupant(saved.layout, c) == "")
	doors.sort_custom(func(a, b): return RULES.cell_local(a).distance_to(from) < RULES.cell_local(b).distance_to(from))
	for c in doors: came[c] = -1; queue.append(c)
	while not queue.is_empty():
		var at: int = queue.pop_front()
		if at == goal:
			var out: Array = []
			while at != -1: out.push_front(RULES.cell_local(at)); at = came[at]
			out.push_front(Vector2(out[0].x, -PROPS.FENCE_M - .5))
			return out
		for d: Vector2i in RULES.DIRS:
			var cr: Vector2i = RULES.col_row(at) + d
			var c := RULES.cell(cr.x, cr.y)
			if c < 0 or came.has(c) or (c != goal and RULES.occupant(saved.layout, c) != ""): continue
			came[c] = at; queue.append(c)
	return []

func _run_children(dt: float):
	for run in _runs.duplicate():
		var node: Node3D = run.node
		if not is_instance_valid(node) or run.way.is_empty(): _runs.erase(run); continue
		var at := _local(node.global_position)
		var to: Vector2 = run.way[0]
		if at.distance_to(to) > .05:
			node.global_position = mission.yard_ground(at.move_toward(to, RUN * 1.5 * dt))
			node.rotation.y = lerp_angle(node.rotation.y, facing_yaw(at, to), 1.0 - exp(-12.0 * dt))
			continue
		run.way.pop_front()
		if not run.way.is_empty(): continue
		node.rotation.y = facing_yaw(at, run.look)
		mission.clip(node, "wave")
		_runs.erase(run)

func _finish():
	var result := {"stars": RULES.yard_stars(saved.layout), "greens": RULES.greens(saved.layout), "layout": saved.layout.duplicate(true),
		"tips": int(saved.tips), "seconds": snappedf(float(saved.seconds), .1)}
	mission.complete(result)

# --- guidance ------------------------------------------------------------------------------------
func instruction() -> String:
	if RULES.complete(saved.layout) and str(saved.carry) == "": return "Ring the gate bell"
	return "Carry the pieces into the yard"

func marks() -> Array:
	if _finish_t >= 0.0: return []
	var p := rider()
	if built and p and _local(p.global_position).length() < AREA_M and not RULES.complete(saved.layout): return []   # in the yard: no card-holding marker
	if RULES.complete(saved.layout) and str(saved.carry) == "": return [mark(mission.yard_xz(RULES.gate_local()), "Gate bell", "Right here")]
	return [mark(mission.yard_xz(Vector2.ZERO), "Play yard", "Right here")]

func prompt() -> String:
	var p := rider()
	if not built or p == null or _local(p.global_position).length() > AREA_M or _finish_t >= 0.0: return ""
	var carry := str(saved.carry)
	if carry != "":
		if target < 0: return ""      # the golden tile appears in front of her once she is on the yard
		var occ := RULES.occupant(saved.layout, target)
		return "F: " + (("swap for the " + RULES.NAMES[occ].to_lower()) if occ != "" else "set down the " + RULES.NAMES[carry].to_lower())
	if RULES.complete(saved.layout) and _local(p.global_position).distance_to(PROPS.gate_spot()) < BELL_M: return "F: ring the gate bell"
	var pick := _pickable(p)
	if pick != "": return "F: pick up the " + RULES.NAMES[pick].to_lower()
	var stuck: bool = saved.get("tip_hint", false) and RULES.greens(saved.layout) < 3 and not tip_arrow.visible
	return "F: ask Tina for a tip" if stuck or (is_instance_valid(tina) and tina.global_position.distance_to(p.global_position) < HELP_M) else ""

func end():
	var p := rider()
	if _hands: _hands.release()
	_hands = null
	if is_instance_valid(cam) and cam.current and is_instance_valid(p) and p.get("cam") is Camera3D: p.cam.current = true
	CANOPY.stage = Vector2.ZERO
	keep_clear(false)
	for id in pieces:
		if is_instance_valid(pieces[id]): pieces[id].scale = Vector3.ONE
	saved.carry = ""
