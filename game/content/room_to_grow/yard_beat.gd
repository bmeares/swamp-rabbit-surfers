extends "res://content/room_to_grow/beat.gd"
# BEAT 1 · YARD RAISING. Carry the four pieces from the drop pile onto the yard grid.
# The yard answers at once: a sight-line fan from the caregiver seats, a walking path drawn
# from the IN gate to the pickup desk and a ripple round the garden, each green or red
# with a few words; the children and their caregiver cheer, point or shuffle as it changes.
# Any finished yard opens at the gate bell; three greens open it by themselves.
const PROMPTS = preload("res://ui/input_prompts.gd")
const HANDS = preload("res://content/handwork/body.gd")
const CANOPY = preload("res://camera/canopy.gd")
const PILE := {"play": Vector2(-5.2, -5.7), "seat": Vector2(-2.9, -5.7), "pickup": Vector2(-.6, -5.7), "garden": Vector2(1.7, -5.7)}   # yard-local, a row north of the fence
const KID_SPOTS := [Vector2(5.7, -2.6), Vector2(5.8, .9), Vector2(3.0, 5.8)]
const CARER_SPOT := Vector2(.4, 5.9)
const TINA_SPOT := Vector2(-6.3, 3.6)
const AREA_M := 15.0          # Use belongs to the yard this close to its centre
const REACH_M := 2.3          # pick up a piece this close in front of you
const BELL_M := 2.6           # the gate bell
const FINISH_DELAY := 3.4     # seconds of celebration before the chapter moves on
const PATH_DOT_S := .09       # the walking path draws one footstep at a time
const BORED_EVERY := 4.5
const HINT_Y := 2.6           # m: a red hint's height over its piece
const CAM_BACK := 5.2         # the yard view: this far behind the rider ...
const CAM_UP := 6.6           # ... this high ...
const CAM_EASE := 4.0         # ... easing in at this rate
const CAM_FOV := 62.0
const CAM_GLIDE_S := 1.1      # from her own view and back to it
const LEAF_FREE_M := 8.0      # so wide the leaves between this view and the yard give way (big trees stand around it)
const HOLD_UP := 1.98         # m: she carries a piece over her head, both hands on it
const HOLD_WIDE := .40
var cam: Camera3D
var _share := 0.0             # of the yard view in the picture
var _cam_at := Vector3.ZERO
var _cam_aim := Vector3.ZERO
var _hints: Array = []
const BUILD_M := 220.0        # the yard is staged when the rider comes this close
const BANNER_M := 45.0        # the yard's banner and signals show this close
var built := false
var pieces := {}
var name_tags := {}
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

func begin():
	if not saved.get("layout") is Dictionary: saved.layout = {}
	if not saved.has("tips"): saved.tips = 0
	saved.carry = ""   # a reload puts a carried piece back on the pile

# The yard, its pieces and its people appear once the rider is on the way in (BUILD_M).
func _build():
	built = true
	mission.build_yard(root, {}, false)
	for x in [-4.05, -.6]: add(PROPS.pallet(), mission.yard_xz(Vector2(x, -5.7)))
	for id in RULES.PIECES:
		var node: Node3D = PROPS.piece(id); root.add_child(node); pieces[id] = node
		var tag: Label3D = PROPS.hint(RULES.NAMES[id], PROPS.CREAM); tag.font_size = 34
		node.add_child(tag); tag.position = Vector3(0, 2.0, 0); name_tags[id] = tag
	cursor = PROPS.cursor(PROPS.GOLD); root.add_child(cursor)
	tip_arrow = PROPS.tip_arrow(); root.add_child(tip_arrow); tip_arrow.visible = false
	overlay = Node3D.new(); overlay.name = "Signals"; root.add_child(overlay)
	var center := Vector2.ZERO
	for i in KID_SPOTS.size():
		var at: Vector2 = KID_SPOTS[i]
		person(PROPS.KID_ROWS[i], mission.yard_ground(at), facing_yaw(mission.yard_xz(at), mission.yard_xz(center)), _got_kid)
	person(PROPS.CARER_ROW, mission.yard_ground(CARER_SPOT), facing_yaw(mission.yard_xz(CARER_SPOT), mission.yard_xz(center)), _got_carer)
	person(mission.tina_row(), mission.yard_ground(TINA_SPOT), facing_yaw(mission.yard_xz(TINA_SPOT), mission.yard_xz(center)), _got_tina, "wave")
	_refresh(false)
	if not saved.get("intro", false):
		saved.intro = true
		say("Here's the yard! Carry each piece in from the pile.", 4.0)
		say("Watch the kids: they'll show you what's working.", 3.5)

func _got_kid(n: Node3D):
	kids.append(n)
	playful.append(n)
func _got_carer(n: Node3D): carer = n
func _got_tina(n: Node3D):
	tina = n
	mission.tina = n

# --- per frame -------------------------------------------------------------------------------
func tick(dt: float):
	var p := rider()
	var dist := _local(p.global_position).length()
	if not built:
		if dist < BUILD_M: _build()
		return
	mission.hud.show_banner(dist < BANNER_M)
	if dist > BANNER_M and _finish_t < 0.0:
		if _share > 0.0:   # the map carried her off out of the middle of the yard: her own view again
			_share = 0.0
			_update_camera(p, 0.0, false)
		return
	saved.seconds = float(saved.seconds) + dt
	var near := dist < AREA_M
	if near and str(p.mode) != "walk":
		p.mode = "walk"
		mission.content.main.msg = "On foot for the yard: you carry the pieces."
	target = _target_cell(p) if near else -1
	_update_camera(p, dt, near and (_finish_t < 0.0 or _finish_t > CAM_GLIDE_S))
	_show_nearest_hint(p)
	_update_cursor()
	_update_carry(p)
	_animate(dt)
	_nudge(dt)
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
	cursor.global_position = mission.yard_ground(RULES.cell_local(target)) + Vector3.UP * .02
	var plate: MeshInstance3D = cursor.get_child(0)
	(plate.material_override as StandardMaterial3D).albedo_color = Color(PROPS.GOLD, .5)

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
	node.scale = Vector3.ONE * .55
	if _hands == null:
		_hands = HANDS.new()
		_hands.attach(p.rider_skel)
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
		say("Stuck? With empty hands, press %s and I'll point." % PROMPTS.key("use"), 5.0)

# --- Use: pick up, set down, the gate bell, Tina's tip ----------------------------------------
func use(p: Node3D) -> bool:
	var here := _local(p.global_position)
	if not built or here.length() > AREA_M or _finish_t >= 0.0: return false
	if str(p.mode) != "walk": p.mode = "walk"
	var carry := str(saved.carry)
	if carry == "" and RULES.complete(saved.layout) and here.distance_to(RULES.gate_local()) < BELL_M:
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
	PROPS.pop_text(root, mission.yard_ground(RULES.cell_local(cell)) + Vector3.UP * 1.6, RULES.NAMES[piece], PROPS.CREAM, 44)
	if not _tip.is_empty() and str(_tip.piece) == piece: _hide_tip()
	_refresh(true)
	_react(before)
	if RULES.complete(saved.layout) and RULES.greens(saved.layout) == 3 and str(saved.carry) == "":
		_celebrate()
	elif RULES.complete(saved.layout) and str(saved.carry) == "" and not saved.get("bell_hint", false):
		saved.bell_hint = true
		say("All four in! Tweak it, or ring the gate bell to open.", 4.5)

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
		if str(saved.carry) == id:
			name_tags[id].visible = false
			continue
		node.scale = Vector3.ONE
		if saved.layout.has(id):
			mission.place_piece(node, int(saved.layout[id][0]), int(saved.layout[id][1]))
			name_tags[id].visible = false
			if animate:
				node.scale = Vector3(1.15, .7, 1.15)
				node.create_tween().tween_property(node, "scale", Vector3.ONE, .22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			node.global_position = mission.yard_ground(PILE[id]) + Vector3.UP * .2
			node.rotation.y = 0.0
			name_tags[id].visible = true
	_draw_signals()
	_update_hud()
	if is_instance_valid(carer) and saved.layout.has("seat"):
		var seat: Array = saved.layout.seat
		var at := RULES.cell_local(int(seat[0])) + Vector2(RULES.DIRS[int(seat[1])]) * -.35
		carer.global_position = mission.yard_ground(at)
		carer.rotation.y = atan2(-float(RULES.DIRS[int(seat[1])].x), -float(RULES.DIRS[int(seat[1])].y))
		mission.clip(carer, "sit")
	elif is_instance_valid(carer):
		carer.global_position = mission.yard_ground(CARER_SPOT)
		mission.clip(carer, "idle")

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
		if sigs.sight.state == "red": _hint_at(RULES.cell_local(int(seat[0])), sigs.sight.hint, PROPS.RED)
	if layout.has("pickup"):
		var color: Color = PROPS.GREEN if sigs.path.state == "green" else PROPS.RED
		var pts: Array = [RULES.gate_local()]
		for c in sigs.path.get("cells", []): pts.append(RULES.cell_local(int(c)))
		for i in pts.size() - 1:
			for k in 3:
				var dot: MeshInstance3D = PROPS.step_dot(color)
				overlay.add_child(dot)
				dot.global_position = mission.yard_ground(pts[i].lerp(pts[i + 1], float(k) / 3.0)) + Vector3.UP * .14
				dot.visible = false
				path_dots.append(dot)
		if sigs.path.state == "red": _hint_at(RULES.cell_local(int(layout.pickup[0])), sigs.path.hint, PROPS.RED)
	if layout.has("garden"):
		var color: Color = PROPS.GREEN if sigs.quiet.state == "green" else (PROPS.RED if sigs.quiet.state == "red" else PROPS.GREY)
		ripple = PROPS.ripple(color); overlay.add_child(ripple)
		ripple.global_position = mission.yard_ground(RULES.cell_local(int(layout.garden[0]))) + Vector3.UP * .15
		if sigs.quiet.state == "red": _hint_at(RULES.cell_local(int(layout.garden[0])), sigs.quiet.hint, PROPS.RED)
	_states = {}
	for id in sigs: _states[id] = sigs[id].state

# A red signal's hint stands over its own piece on a short leader. Only the hint nearest the rider spells out its
# few words; the others show a "!" so labels never pile up over the fence.
func _hint_at(local: Vector2, text: String, color: Color):
	var base: Vector3 = mission.yard_ground(local)
	var leader := MeshInstance3D.new()
	var stick := BoxMesh.new(); stick.size = Vector3(.06, HINT_Y - 1.2, .06)
	leader.mesh = stick; leader.material_override = PROPS.unshaded(color, false); leader.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	overlay.add_child(leader); leader.global_position = base + Vector3.UP * (1.2 + (HINT_Y - 1.2) * .5)
	var bang: Label3D = PROPS.hint("!", color); bang.font_size = 72
	overlay.add_child(bang); bang.global_position = base + Vector3.UP * (HINT_Y + .25)
	var words: Label3D = PROPS.hint(text, color)
	overlay.add_child(words); words.global_position = base + Vector3.UP * (HINT_Y + .25); words.visible = false
	_hints.append({"local": local, "bang": bang, "words": words})

func _show_nearest_hint(p: Node3D):
	var here := _local(p.global_position)
	var best := -1; var best_d := INF
	for i in _hints.size():
		var d: float = here.distance_to(_hints[i].local)
		if d < best_d: best = i; best_d = d
	for i in _hints.size():
		if not is_instance_valid(_hints[i].words): continue
		_hints[i].words.visible = i == best
		_hints[i].bang.visible = i != best

# A higher, closer view while she builds, so that the yard fills the picture (controls stay rider-relative). It glides out
# of her own view and back into it.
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
	var pos: Vector3 = p.global_position - fwd * CAM_BACK + Vector3.UP * CAM_UP
	var aim: Vector3 = p.global_position.lerp(c, .35) + fwd * 1.5 + Vector3.UP * .4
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

func _update_hud():
	var stars := RULES.yard_stars(saved.layout) if RULES.greens(saved.layout) > 0 else 0
	var carry := str(saved.carry)
	mission.hud.show_banner(true, "YARD RAISING", ("Carrying the " + RULES.NAMES[carry].to_lower()) if carry != "" else "", stars)
	mission.hud.set_signals(RULES.signals(saved.layout))
	mission.hud.show_meter(false)

# Kids cheer a signal turning green and frown at one turning red.
func _react(before: Dictionary):
	var i := 0
	for id in RULES.SIGNALS:
		var was := str(before.get(id, "wait")); var now := str(_states.get(id, "wait"))
		if was == now or kids.is_empty(): continue
		var kid: Node3D = kids[i % kids.size()]; i += 1
		if now == "green":
			PROPS.hop(kid, true); mission.clip(kid, "wave")
			PROPS.pop_text(root, kid.global_position + Vector3.UP * 1.6, "Yay!", PROPS.GREEN)
			mission.sound("coin_pickup", null, -6.0, 1.0 + .1 * i)
		elif now == "red":
			PROPS.hop(kid, false); mission.clip(kid, "idle")
			PROPS.pop_text(root, kid.global_position + Vector3.UP * 1.6, "Hmm…", PROPS.RED, 50)
			mission.sound("party_bump", null, -10.0)

func _celebrate():
	_finish_t = FINISH_DELAY
	mission.hud.popup("Perfect yard! 3 stars", PROPS.GOLD, FINISH_DELAY - 1.0)
	mission.sound("party_cup")
	PROPS.confetti(root, mission.yard_ground(Vector2.ZERO) + Vector3.UP * 2.0, 70)
	for kid in kids: _run_to_play(kid)
	say("Grown-ups can see play, pickup is quick and the garden stays calm.", 4.5)

func _open_yard():
	var stars := RULES.yard_stars(saved.layout)
	_finish_t = FINISH_DELAY
	mission.hud.popup("Yard open! " + RULES.star_text(stars), PROPS.GOLD, FINISH_DELAY - 1.0)
	mission.sound("bicycle_bell"); mission.sound("party_cup", null, -4.0)
	for kid in kids: _run_to_play(kid)
	say(["It works. Families will make it their own.", "That's a good yard. The kids think so too.", "Grown-ups can see play, pickup is quick and the garden stays calm."][stars - 1], 4.5)

func _run_to_play(kid: Node3D):
	if not is_instance_valid(kid) or not saved.layout.has("play"): return
	var to: Vector3 = mission.yard_ground(RULES.cell_local(int(saved.layout.play[0])) + Vector2(randf_range(-.8, .8), randf_range(-.8, .8)))
	mission.clip(kid, "walk")
	kid.look_at(Vector3(to.x, kid.global_position.y, to.z), Vector3.UP, true)
	var tween := kid.create_tween()
	tween.tween_property(kid, "global_position", to, 1.4)
	tween.tween_callback(func(): mission.clip(kid, "wave"))

func _finish():
	var result := {"stars": RULES.yard_stars(saved.layout), "greens": RULES.greens(saved.layout), "layout": saved.layout.duplicate(true),
		"tips": int(saved.tips), "seconds": snappedf(float(saved.seconds), .1)}
	mission.complete(result)

# --- guidance ------------------------------------------------------------------------------------
func instruction() -> String:   # one line for the whole beat: the prompt line says what Use does right now
	return "Raise the play yard"

func marks() -> Array:
	if _finish_t >= 0.0: return []
	var p := rider()
	if built and p and _local(p.global_position).length() < AREA_M and not RULES.complete(saved.layout): return []   # in the yard: no card-holding marker
	if RULES.complete(saved.layout) and str(saved.carry) == "": return [mark(mission.yard_xz(RULES.gate_local()), "Gate bell", "Ring the bell to open")]
	return [mark(mission.yard_xz(Vector2.ZERO), "Play yard", "Build the yard")]

func prompt() -> String:
	var p := rider()
	if not built or p == null or _local(p.global_position).length() > AREA_M or _finish_t >= 0.0: return ""
	var k := PROMPTS.key("use")
	var carry := str(saved.carry)
	if carry != "":
		if target < 0: return "Face a yard tile to set down the %s" % RULES.NAMES[carry].to_lower()
		var occ := RULES.occupant(saved.layout, target)
		return "%s: %s" % [k, ("swap for the " + RULES.NAMES[occ].to_lower()) if occ != "" else "set down the " + RULES.NAMES[carry].to_lower()]
	if RULES.complete(saved.layout) and _local(p.global_position).distance_to(RULES.gate_local()) < BELL_M: return "%s: ring the gate bell to open the yard" % k
	var pick := _pickable(p)
	if pick != "": return "%s: pick up the %s" % [k, RULES.NAMES[pick].to_lower()]
	return "%s: ask Tina for a tip" % k

func progress() -> Dictionary:
	return {"visible": false}   # the banner's three signal chips carry it

func end():
	var p := rider()
	if _hands: _hands.release()
	_hands = null
	if is_instance_valid(cam) and cam.current and is_instance_valid(p) and p.get("cam") is Camera3D: p.cam.current = true
	CANOPY.stage = Vector2.ZERO
	for id in pieces:
		if is_instance_valid(pieces[id]): pieces[id].scale = Vector3.ONE
	saved.carry = ""
