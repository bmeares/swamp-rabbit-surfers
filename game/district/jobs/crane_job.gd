extends "res://district/jobs/job.gd"
# ACT 3 · Raise the district. Each building arrives as a load on the tower crane's hook. Move it with the movement
# keys or stick and press Use (or Jump) to lower it onto the planners' gold outline. The load sways, twists a little
# and, from Medium up, wind gusts shove it (the flags stream first). A centered, square drop is a GOLD FIT (the old
# plan-placement medal); an off drop still seats and is nudged onto the plan with fewer stars. Then the building
# stacks up floor by floor while the crew cheers. Three drops a visit, swaying more each time.
const HANG_M := 16.0           # m the load hangs above the ground
const CHECK_S := 0.2           # s between live fit readouts
var drops: Array = []
var di := 0
var spec: Dictionary
var size := 40.0
var pad := Vector2.ZERO        # site uv
var pad_rot := 0.0
var hook := Vector2.ZERO       # world xz
var t := 0.0
var load_node: Node3D
var cable: MeshInstance3D
var outline: Node3D
var crane: Node3D
var flags: Array = []
var lowering := -1.0
var rising := 0.0
var gust := Vector2.ZERO
var gust_dir := Vector2.ZERO
var gust_warn := 0.0
var gust_t := 0.0
var live_fit := 0.0
var _check := 0.0
var drop_base := 0
var shadow: MeshInstance3D    # the load's footprint projected on the ground: gold when centered and square
var _shadow_ok: StandardMaterial3D
var _shadow_off: StandardMaterial3D

func _init():
	machine = true

func begin():
	saved.merge({"medals": {}})
	drop_base = 0 if task == "raise_center" else 3
	for id in RULES.DROPS.get(task, []):
		if not state.placed.has(id): drops.append(id)
	if drops.is_empty(): return
	crane = KIT.crane(54.0, 60.0); root.add_child(crane)
	var cm := BoxMesh.new(); cm.size = Vector3(.16, 1.0, .16)
	cable = MeshInstance3D.new(); cable.mesh = cm; cable.material_override = PROPS.unshaded(Color("3b3d3f")); root.add_child(cable)
	for k in 2:
		var f: Node3D = PROPS.flag(); root.add_child(f); flags.append(f)
	_next_drop()
	say("", "Move the load onto the gold outline · %s to lower" % load("res://ui/input_prompts.gd").action("use"), 4.5)

func _next_drop():
	var id: String = drops[di]
	spec = district.spec(id)
	pad = Vector2(float(spec.pad.u), float(spec.pad.v)); pad_rot = float(spec.pad.rot)
	var fb: Rect2 = KIT.footprint_bounds(spec)
	size = maxf(fb.size.x, fb.size.y)
	var centre_uv := pad + fb.get_center()
	var start_dir := Vector2(1, 0).rotated(0.9 + 1.7 * (drop_base + di))
	hook = uv(pad) + start_dir * (size * .45 + 10.0)  # the hook carries the building's plan origin (its pad point)
	if outline: outline.queue_free()
	outline = Node3D.new(); outline.name = "plan_outline"; root.add_child(outline)
	for poly in KIT.footprints(spec):
		var pts: Array = []
		for c in poly: pts.append(uv(pad + (c as Vector2).rotated(deg_to_rad(pad_rot))))
		outline.add_child(PROPS.ribbon(pts, 1.3, PROPS.GOLD, Callable(district, "gy"), .4, true))
	var tag_at: Vector2 = uv(centre_uv)
	var label := PROPS.tag(outline, str(spec.short), 3.0)
	label.position = ground(tag_at) + Vector3.UP * 3.0
	if load_node: load_node.queue_free()
	load_node = KIT.building(spec); root.add_child(load_node)
	if shadow: shadow.queue_free()
	if _shadow_ok == null: _shadow_ok = PROPS.unshaded(PROPS.GOLD); _shadow_off = PROPS.unshaded(Color(1, 1, 1))
	shadow = PROPS.outline(KIT.footprints(spec), 1.0); root.add_child(shadow)
	var side := uv(centre_uv) + Vector2(-1, 0.4).normalized() * (size * .6 + 14.0)
	crane.global_position = ground(side)
	for k in flags.size():
		(flags[k] as Node3D).global_position = ground(uv(centre_uv) + Vector2(1, 0).rotated(k * PI + .5) * (size * .55 + 6.0))
	lowering = -1.0
	if shadow: shadow.visible = true
	gust = Vector2.ZERO; gust_t = RULES.GUST_EVERY * .6
	finale.crew_watch(side + Vector2(0, 1).rotated(.6) * 12.0, uv(centre_uv))

func _load_xz() -> Vector2:
	return hook + RULES.sway(t, level, drop_base + di) + gust

func _twist() -> float:
	return RULES.twist(t, level)

func tick(dt: float):
	if di >= drops.size():
		done({"medals": saved.medals, "stars": _stars()})
		return
	clock(dt)
	t += dt
	if rising > 0.0:
		rising -= dt
		_frame(dt)
		if rising <= 0.0:
			di += 1
			if di < drops.size(): _next_drop()
		return
	_wind(dt)
	if lowering < 0.0:
		var dirs := cam_dirs()
		var inp := move_input()
		var speed := maxf(RULES.HOOK_SPEED_MIN, size * RULES.HOOK_SPEED)
		hook += ((dirs[0] as Vector2) * inp.y + (dirs[1] as Vector2) * inp.x) * speed * dt
		var c: Vector2 = uv(pad)
		if hook.distance_to(c) > size * 1.2 + 20.0: hook = c + (hook - c).normalized() * (size * 1.2 + 20.0)
		if act_pressed():
			lowering = RULES.LOWER_S
			sound("demo_dump_truck_dump", ground(_load_xz()), -6.0)
	var lift := HANG_M
	if lowering >= 0.0:
		lowering -= dt
		lift = HANG_M * clampf(lowering / RULES.LOWER_S, 0.0, 1.0)
	_place_load(lift)
	_check -= dt
	if _check <= 0.0:
		_check = CHECK_S
		var at: Vector2 = district.to_local_uv(_load_xz())
		live_fit = RULES.fit_iou(spec, at.x, at.y, pad_rot + _twist())
	_frame(dt)
	if lowering > -1.0 and lowering <= 0.0: _touchdown()

func _wind(dt: float):
	gust = gust.lerp(Vector2.ZERO, 1.0 - exp(-dt / 1.6))
	var amp: float = RULES.lv(level, RULES.GUST_M)
	for f in flags:
		var cloth: Node3D = (f as Node3D).get_node("cloth")
		var strong := gust_warn > 0.0 or gust.length() > .3
		cloth.scale.x = lerpf(cloth.scale.x, 1.0 if strong else .35, 1.0 - exp(-dt * 6.0))
		var wd := gust_dir if gust_dir.length() > .1 else Vector2(1, 0)
		cloth.global_rotation.y = atan2(-wd.y, wd.x) + sin(t * 9.0) * (.25 if strong else .08)
	if amp <= 0.0 or lowering >= 0.0: return
	if gust_warn > 0.0:
		gust_warn -= dt
		if gust_warn <= 0.0:
			gust += gust_dir * amp
			pop(ground(_load_xz()) + Vector3.UP * (HANG_M + 6.0), "GUST!", Color("62a9de"), .8)
		return
	gust_t -= dt
	if gust_t <= 0.0:
		gust_t = RULES.GUST_EVERY
		gust_dir = Vector2(1, 0).rotated(randf() * TAU)
		gust_warn = RULES.GUST_WARN

func _place_load(lift: float):
	var at: Vector2 = district.to_local_uv(_load_xz())
	var xf: Transform3D = district.view.building_xf(spec, at.x, at.y, pad_rot + _twist())
	load_node.global_transform = xf
	load_node.scale = Vector3(1.0, 1.0 / float(RULES.storeys(float(spec.height))), 1.0)
	load_node.global_position.y = xf.origin.y + lift
	var fc: Vector2 = KIT.footprint_bounds(spec).get_center()
	var centre: Vector3 = xf * Vector3(fc.x, 0, fc.y)
	var top := Vector3(centre.x, load_node.global_position.y + float(spec.height) / RULES.storeys(float(spec.height)) + .5, centre.z)
	# the cable runs up to the hook, so it leans the way the load swings
	var lean: Vector2 = Vector2(centre.x, centre.z) - _load_xz() + hook
	var hook_at := Vector3(lean.x, top.y + 16.0, lean.y)
	cable.global_position = (top + hook_at) * .5
	cable.look_at(hook_at, Vector3.RIGHT if absf((hook_at - top).normalized().y) < .99 else Vector3.FORWARD)
	cable.rotate_object_local(Vector3.RIGHT, PI * .5)
	cable.scale = Vector3(1, top.distance_to(hook_at), 1)
	cable.visible = lift > .2
	shadow.global_transform = Transform3D(xf.basis, Vector3(xf.origin.x, gy(Vector2(centre.x, centre.z)) + .35, xf.origin.z))
	var squared: bool = district.to_local_uv(_load_xz()).distance_to(pad) <= RULES.MAGNET_M and absf(_twist()) <= RULES.SQUARE_DEG
	shadow.material_override = _shadow_ok if squared else _shadow_off
	var slew: Node3D = crane.get_node("slew")
	var d := Vector2(top.x, top.z) - Vector2(crane.global_position.x, crane.global_position.z)
	slew.rotation.y = atan2(-d.y, d.x)

func _frame(dt: float):
	var c: Vector3 = ground(uv(pad + KIT.footprint_bounds(spec).get_center()))
	view(c.lerp(crane.global_position, .2), 0.35, size * 1.35 + 70.0, 36.0, dt)  # the whole outline, the load and the tower

func _touchdown():
	lowering = -1.0
	if shadow: shadow.visible = false
	var at: Vector2 = district.to_local_uv(_load_xz())
	var res := RULES.drop_result(spec, at, pad_rot + _twist(), district.data.meter.medals.fit)
	var id := str(spec.id)
	saved.medals[id] = res.medal
	live_fit = float(res.iou)
	state.placed[id] = {"u": pad.x, "v": pad.y, "rot": pad_rot, "fit": res.medal == "gold", "iou": res.iou, "medal": res.medal, "drop": [snappedf(at.x, .01), snappedf(at.y, .01)]}
	district.recompute_stars(state)
	commit()
	var words := {"gold": "GOLD FIT!", "silver": "SILVER FIT", "bronze": "BRONZE FIT"}
	var col: Color = {"gold": PROPS.GOLD, "silver": Color("cfd6da"), "bronze": Color("d39a62")}.get(res.medal, PROPS.CREAM)
	finale.hud.show_card("%s\n%s" % [words.get(res.medal, "SEATED"), spec.short], 2.4, col)
	sound("coin_pickup" if res.medal == "gold" else "ui_confirm")
	dust(load_node.global_position + Vector3.UP, 40, size * .12)
	_raise(id, res)

# The load seats (nudged onto the plan if it was off), then stacks up floor by floor.
func _raise(id: String, res: Dictionary):
	load_node.queue_free(); load_node = null
	var v: Node3D = district.view
	var old := view_item("bld_" + id)
	if old: old.queue_free()
	var n: Node3D = v.building_node(id, state.placed[id])
	v.add_child(n); v.items["bld_" + id] = n
	var final_xf := n.global_transform
	var floors := RULES.storeys(float(spec.height))
	var k0 := 1.0 / floors
	var drop_uv: Vector2 = Vector2(state.placed[id].drop[0], state.placed[id].drop[1])
	n.global_transform = v.building_xf(spec, drop_uv.x, drop_uv.y, pad_rot + _twist())
	n.scale = Vector3(1, k0, 1)
	var tw := n.create_tween()
	if not res.magnet:
		tw.tween_callback(func(): pop(n.global_position + Vector3.UP * 8.0, "NUDGE", PROPS.CREAM, .8))
		tw.tween_method(func(f: float): n.global_transform = n.global_transform.interpolate_with(final_xf, f); n.scale = Vector3(1, k0, 1), 0.0, 1.0, .5)
	tw.tween_callback(func(): n.global_transform = final_xf; n.scale = Vector3(1, k0, 1))
	for f in range(2, floors + 1):
		tw.tween_property(n, "scale:y", float(f) / floors, RULES.FLOOR_S).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func(): sound("party_tick", n.global_position, -10.0, 1.0 + f * .03))
	var sp := spec; var fin := finale; var st := state  # the callback may outlive this job
	tw.tween_callback(func():
		if not is_instance_valid(v) or not is_instance_valid(n): return
		v.add_colliders(n)
		if sp.has("skybridge") and not v.items.has("skybridge"):
			v.skybridge_for(id, st)
			var sb: Node3D = v.items.get("skybridge")
			if sb:
				sb.scale = Vector3(0.05, 1, 1)
				sb.create_tween().tween_property(sb, "scale", Vector3.ONE, .8)
				if is_instance_valid(fin): fin.hud.say("", "The glass sky bridge reaches the hotel across Falls Street.", 3.0)
		if is_instance_valid(fin):
			fin.pop(n.global_position + Vector3.UP * (float(sp.height) + 6.0), "TOPPED OUT!", PROPS.GOLD, 1.2)
			fin.cheer("Woo!"))
	rising = (.5 if not res.magnet else 0.0) + floors * RULES.FLOOR_S + 1.4
	say("", _fact(id), 3.4)

func _fact(id: String) -> String:
	match id:
		"grand_ballroom": return "The Grand Ballroom: the big central hall, wrapped in curved glass."
		"junior_ballroom": return "The Junior Ballroom fronts Falls Street."
		"hotel_annex": return "The Hotel Annex: a sky bridge crosses Falls Street to the hotel."
		"office_1", "office_2": return "Class A offices either side of the garage entrance."
		"multifamily": return "About 250 homes along the north edge, around two courtyards."
	return str(spec.get("fact", ""))

func _stars() -> int:
	var n := 0
	for id in saved.medals: n += {"gold": 3, "silver": 2, "bronze": 1}.get(str(saved.medals[id]), 1)
	return clampi(roundi(float(n) / maxf(1.0, float(saved.medals.size()))), 1, 3)

func instruction() -> String:
	return "Lower each load onto its gold outline"  # one line per job: the card stays down

func marks() -> Array:
	return [mark(uv(pad), "The plan", "Lower the load here")] if di < drops.size() else []

func readout() -> String:
	if di >= drops.size(): return ""
	var wind := " · wind!" if gust_warn > 0.0 or gust.length() > .5 else ""
	var count: int = RULES.DROPS[task].size()
	return "Drop %d/%d · fit %d%%%s" % [count - drops.size() + di + 1, count, roundi(live_fit * 100.0), wind]
