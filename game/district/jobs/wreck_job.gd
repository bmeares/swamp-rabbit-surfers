extends "res://district/jobs/job.gd"
# ACT 2a · The wrecking ball. You run the crawler crane: the ball swings on its own; steer the boom onto the
# target (the ring under it turns green) and press Use or Jump while the ball is at the far end of its swing. The
# gold sweet spot is a PERFECT hit, the forward half still lands; a miss just whooshes past and, after two, the
# sweet spot and the aim widen. Each hit flattens a kiosk or an old low building with a comic CRASH, and the light-pole
# stands nearest it go down with it. Five or so hits clear the lot's old structures.
const MS := 1.6                # machine scale (the kit's toy-size crane reads from the job camera)
const REACH := 12.5 * MS       # m from the crane to where the ball strikes
const WORDS := ["CRASH!", "KA-BLAM!", "WHAM!", "CRUNCH!"]
var targets: Array = []
var index := 0
var crane: Node3D
var swing_node: Node3D
var aim_ring: MeshInstance3D
var t := 0.0
var slew := 0.0               # degrees off the target
var misses := 0               # on this target
var cooldown := 0.0
var moving := 0.0             # s the crane is still trundling to the next target
var kick := 0.0               # s of camera shake left after a hit
var impact: MeshInstance3D    # where the ball will meet the wall (gold when the boom is on target)
var arc: MeshInstance3D       # the ball's path, drawn on the ground under it
var _ok_mat: StandardMaterial3D
var _off_mat: StandardMaterial3D

func _init():
	machine = true

func begin():
	saved.merge({"hits": 0, "perfects": 0, "misses": 0})
	targets = RULES.wreck_targets(finale.site(), state.done)
	crane = KIT.wrecker(); crane.scale = Vector3.ONE * MS; root.add_child(crane)
	swing_node = crane.get_node("swing")
	_ok_mat = PROPS.unshaded(PROPS.GREEN, .9); _off_mat = PROPS.unshaded(Color("e99a49"), .9)
	aim_ring = MeshInstance3D.new()
	var torus := TorusMesh.new(); torus.inner_radius = 3.0; torus.outer_radius = 3.5; torus.rings = 32; torus.ring_segments = 4
	aim_ring.mesh = torus; aim_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(aim_ring)
	impact = MeshInstance3D.new()
	var sph := SphereMesh.new(); sph.radius = .9; sph.height = 1.8; sph.radial_segments = 12; sph.rings = 6
	impact.mesh = sph; impact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; root.add_child(impact)
	if targets.is_empty():
		return
	_stand(true)
	say("", "Steer the boom onto the target · %s or %s when the ball swings out" % [_key("use"), load("res://ui/input_prompts.gd").key("jump")], 5.4)

func _key(action: String) -> String:
	return load("res://ui/input_prompts.gd").action(action)

func _target() -> Dictionary:
	return targets[index] if index < targets.size() else {}

# How far the target reaches from its center (an old building is big: the crane stands off its wall).
func _radius(tg: Dictionary) -> float:
	if str(tg.kind) != "old": return 1.0
	var r := 0.0
	for o in district.olds:
		if o.id == tg.id:
			for q in o.pts: r = maxf(r, (q as Vector2).distance_to(tg.xz))
	return r * .8

func _stand_dir(tg: Dictionary) -> Vector2:
	var centre: Vector2 = district.to_world_uv(Vector2(78, 40))
	var dir := (centre - (tg.xz as Vector2)).normalized()
	return dir if dir.length() > .1 else Vector2(1, 0)

func _stand_xz(tg: Dictionary) -> Vector2:
	return (tg.xz as Vector2) + _stand_dir(tg) * (_radius(tg) + REACH)

# Where the ball meets the target (its near wall).
func _hit_xz(tg: Dictionary) -> Vector2:
	return (tg.xz as Vector2) + _stand_dir(tg) * _radius(tg)

func _stand(snap := false):
	var tg := _target()
	if tg.is_empty(): return
	var at := _stand_xz(tg)
	slew = RULES.AIM_START_DEG * (1.0 if index % 2 == 0 else -1.0)
	misses = 0
	if snap:
		crane.global_position = ground(at)
	else:
		moving = 1.3
		var tw := crane.create_tween()
		tw.tween_property(crane, "global_position", ground(at), 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		sound("demo_dump_truck_dump", ground(at), -6.0)
	aim_ring.global_position = ground(_hit_xz(tg)) + Vector3.UP * .2
	finale.crew_watch((tg.xz as Vector2) + ((tg.xz as Vector2) - at).normalized().orthogonal() * 26.0, tg.xz)

func _facing() -> float:
	var tg := _target()
	var c := Vector2(crane.global_position.x, crane.global_position.z)
	var to: Vector2 = _hit_xz(tg) - c
	return atan2(to.x, to.y)  # the kit's machines face +Z

func tick(dt: float):
	if targets.is_empty() or index >= targets.size():
		done(_result())
		return
	clock(dt)
	t += dt
	cooldown = maxf(0.0, cooldown - dt)
	moving = maxf(0.0, moving - dt)
	var period: float = RULES.lv(level, RULES.SWING_PERIOD)
	var sw := RULES.swing(t, period)
	swing_node.rotation.x = lerpf(0.75, -0.38, sw * .5 + .5)
	slew = clampf(slew - move_input().x * RULES.SLEW_DEG_S * dt, -60.0, 60.0)  # +yaw turns the +Z-facing boom to its left
	crane.rotation.y = _facing() + deg_to_rad(slew)
	var tg := _target()
	var tol: float = float(RULES.lv(level, RULES.AIM_TOL_DEG)) + (RULES.ASSIST_AIM_DEG if misses >= RULES.ASSIST_AFTER else 0.0)
	aim_ring.material_override = _ok_mat if absf(slew) <= tol else _off_mat
	var on_target := absf(slew) <= tol
	var c := crane.global_position
	var to3: Vector3 = ground(_hit_xz(tg))
	var reach_xz := Vector2(c.x, c.z) + Vector2(sin(crane.rotation.y), cos(crane.rotation.y)) * REACH  # where the ball lands at full swing
	impact.global_position = ground(reach_xz) + Vector3.UP * 3.0
	impact.material_override = _ok_mat if on_target else _off_mat
	impact.scale = Vector3.ONE * (1.0 + .25 * maxf(0.0, sw))
	_draw_arc(Vector2(c.x, c.z), reach_xz)
	var back := (c - to3); back.y = 0
	var yaw := atan2(back.x, back.z) + 1.15  # from the side, close in, so the ball's arc reads
	view(to3.lerp(c, .3) + Vector3.UP * 5.0, yaw, 44.0, 20.0, dt)
	if kick > 0.0:
		kick = maxf(0.0, kick - dt)
		cam.global_position += Vector3(randf_range(-1, 1), randf_range(-.5, .5), randf_range(-1, 1)) * kick * 2.4
	var sweet: float = float(RULES.lv(level, RULES.SWEET)) + (RULES.ASSIST_SWEET if misses >= RULES.ASSIST_AFTER else 0.0)
	finale.hud.set_gauge("swing" if cooldown <= 0.0 and moving <= 0.0 else "", sw, (1.0 - cos(PI * sweet)) * .5)
	if moving <= 0.0 and cooldown <= 0.0 and act_pressed():
		_strike(RULES.strike(t, period, slew, level, misses))

func _strike(q: String):
	cooldown = RULES.STRIKE_COOLDOWN
	var tg := _target()
	var at: Vector3 = ground(_hit_xz(tg)) + Vector3.UP * 3.0
	match q:
		"perfect", "good":
			saved.hits = int(saved.hits) + 1
			if q == "perfect": saved.perfects = int(saved.perfects) + 1
			finale.hud.flash_gauge(PROPS.GOLD if q == "perfect" else PROPS.GREEN)
			_smash(tg, q == "perfect")
			kick = .3
			cooldown = RULES.REWIND_SWINGS * float(RULES.lv(level, RULES.SWING_PERIOD))  # the ball winds back for the next swing
			index += 1
			if index < targets.size(): _stand()
		"wide":
			misses += 1; saved.misses = int(saved.misses) + 1
			pop(at, "WIDE!", Color("e99a49"), .7)
			finale.hud.flash_gauge(Color("e99a49"))
			sound("party_swing", crane.global_position, -4.0)
			if misses == RULES.ASSIST_AFTER: say("", "Line the boom up: the ring turns green when it's on target.", 3.0)
		_:
			misses += 1; saved.misses = int(saved.misses) + 1
			pop(at, "WHOOSH", Color("b8c4c8"), .6)
			finale.hud.flash_gauge(Color("b8c4c8"))
			sound("party_swing", crane.global_position, -6.0)
			if misses == RULES.ASSIST_AFTER: say("", "Wait for the ball to swing all the way out, then press.", 3.0)

func _smash(tg: Dictionary, perfect: bool):
	var at: Vector3 = ground(_hit_xz(tg))
	var word: String = WORDS[int(saved.hits) % WORDS.size()]
	pop(at + Vector3.UP * 4.5, word if not perfect else "PERFECT! " + word, PROPS.GOLD if perfect else Color("ec5a46"), 1.5 if perfect else 1.2)
	finale.explode(at + Vector3.UP * 2.0, 5.0 if perfect else 3.5, Color("e99a49"))
	sound("demo_wrecking_ball", at)
	sound("demo_debris_crash", at, -2.0)
	dust(at + Vector3.UP * 2.0, 46, 5.0)
	var node := view_item(str(tg.id))
	_chunks(at + Vector3.UP * 3.0, Color("b9a58c") if str(tg.kind) == "old" else Color("8a8f94"), 9 if str(tg.kind) == "old" else 5)
	match str(tg.kind):
		"old": _squash(node, at)
		"kiosk": _fling(node, at)
	state.done[tg.id] = true
	district.view.items.erase(str(tg.id))
	for gid in tg.poles:
		state.done[gid] = true
		for g in district.pole_groups:
			if g.id != gid: continue
			for m in g.members:
				state.done[m] = true
				_topple(view_item(str(m)), at)
				district.view.items.erase(str(m))
	finale.cheer("Woo!" if not perfect else "YEAH!")
	commit()

# The ball's swing drawn as dashes on the ground from the crane to the strike point.
func _draw_arc(from: Vector2, to: Vector2):
	if arc and arc.has_meta("to") and (arc.get_meta("to") as Vector2).distance_to(to) < .5: return
	if arc: arc.queue_free()
	arc = PROPS.dashed([from.lerp(to, .3), to], Color(1, 1, 1), func(xz: Vector2): return ground(xz), 0.0, INF, .35, 1.2, 1.0, .2)
	arc.set_meta("to", to)
	root.add_child(arc)

# Chunks of the wall break away and tumble (pooled per hit, kinematic tweens, gone in a second and a half).
func _chunks(at: Vector3, color: Color, n := 7):
	for i in n:
		var box := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(randf_range(.8, 1.8), randf_range(.6, 1.4), randf_range(.8, 1.6))
		box.mesh = bm; box.material_override = PROPS.unshaded(color.darkened(randf() * .3)); box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(box); box.global_position = at + Vector3(randf_range(-1, 1), randf_range(0, 2), randf_range(-1, 1))
		var out := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * randf_range(4.0, 8.0)
		var tw := box.create_tween().set_parallel()
		tw.tween_property(box, "global_position", box.global_position + out + Vector3.UP * randf_range(2, 5), .45).set_ease(Tween.EASE_OUT)
		tw.tween_property(box, "rotation", Vector3(randf() * 6, randf() * 6, randf() * 6), 1.1)
		tw.chain().tween_property(box, "global_position:y", at.y - 2.5, .6).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(box.queue_free)

func _squash(node: Node3D, at: Vector3):
	var heap := KIT.rubble(5.0, int(absf(at.x)), Color("8a8579"))
	root.add_child(heap); heap.global_position = at
	heap.scale = Vector3.ONE * .1
	heap.create_tween().tween_property(heap, "scale", Vector3.ONE, .6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if node == null: return
	var cs = node.get_meta("collider") if node.has_meta("collider") else null
	if cs is CollisionShape3D and is_instance_valid(cs): cs.disabled = true
	var tw := node.create_tween()
	tw.tween_property(node, "scale:y", 0.02, .7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(node.hide)

func _fling(node: Node3D, at: Vector3):
	if node == null: return
	var away := (node.global_position - crane.global_position); away.y = 0; away = away.normalized()
	var tw := node.create_tween()
	tw.tween_property(node, "global_position", node.global_position + away * 6.0 + Vector3.UP * 2.5, .35).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(node, "rotation:x", 1.4, .35)
	tw.tween_property(node, "global_position:y", at.y + .3, .25).set_ease(Tween.EASE_IN)
	tw.tween_interval(.8)
	tw.tween_callback(node.hide)

func _topple(node: Node3D, from: Vector3):
	if node == null: return
	var dir := node.global_position - from; dir.y = 0
	node.rotation.y = atan2(dir.x, dir.z)
	var tw := node.create_tween()
	tw.tween_interval(randf_range(.1, .5))
	tw.tween_property(node, "rotation:x", deg_to_rad(84.0), .55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_interval(.6)
	tw.tween_callback(node.hide)

func _result() -> Dictionary:
	return {"hits": int(saved.hits), "perfects": int(saved.perfects), "misses": int(saved.misses), "stars": RULES.wreck_stars(int(saved.perfects), int(saved.hits), int(saved.misses))}

func marks() -> Array:
	return [mark(_hit_xz(_target()), "Wrecking ball", "Swing at the target")] if index < targets.size() else []

func instruction() -> String:
	return "Swing the wrecking ball"  # one line per job: the card stays down

func readout() -> String:
	return "Smash %d/%d · perfect %d" % [index, targets.size(), int(saved.perfects)]
