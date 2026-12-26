extends SceneTree
# b40 MOVE checks (docs/CHECKPOINT-b40-move.md), on a bare test floor (no world):
#   1. skate speed: cruise and sprint are faster than b39, still under the bike, and reached in a real drive
#   2. skate stance + speed-skater sprint clips: picked by the player, deeper crouch and wider strides when sprinting
#   3. skates stay on the feet: both builds, every skate clip (and the air pose), the boot follows the foot bone with
#      the SKATE_FIT offset exactly (no frame lag), and the fit constants still match the kit shoe and skates.glb
#      (sole on the footbed, toe inside the boot, wheels on the ground, every outfit shares the shoe)
#   4. perks: each stamina perk is >= +30 %, every perk/upgrade/stat item has a before -> after line, vehicle perks
#      and ride kit need their vehicle
#   5. ear-hop icons: hidden on the ground, fade in on the first midair hop, spent ones dim, fade out on landing,
#      no number drawn, placed by the b39 arbiter clear of the prompt and toast at 1280x800
# tools/run_check.sh --fps game/player/tests/check_b40_move.gd
var PLAYER  # loaded in run(): a preload here compiles player.gd before the autoloads exist
var p: CharacterBody3D
var fails := 0

func check(ok: bool, label: String):
	print("B40M ", "PASS " if ok else "FAIL ", label)
	fails += int(not ok)

func frames(n: int):
	for i in n: await physics_frame

func release_all():
	for a in ["move_forward", "move_left", "move_right", "sprint", "jump"]:
		Input.action_release(a)

func _initialize(): call_deferred("run")

func run():
	PLAYER = load("res://player/player.gd")
	var FEEL = load("res://player/feel_prefs.gd")
	FEEL.set_sprint_toggle(false)
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(2000, 1, 2000)
	b.add_child(cs)
	b.position = Vector3(0, -0.5, 0)
	root.add_child(b)
	p = PLAYER.new()
	p.name = "1"
	root.add_child(p)
	await frames(10)
	await speeds()
	await clips()
	await feet()
	perks()
	await hop_icons()
	print("B40M ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)

# ------------------------------------------------------------------------------------------------- 1. speed
func drive_top(mode: String, sprint: bool, secs := 4.0) -> float:
	release_all()
	p.mode = mode
	p.speed = 0.0
	p.stamina = 1.0
	p.velocity = Vector3.ZERO
	p.rotation = Vector3.ZERO
	p.global_position = Vector3(0, 0.1, 0)
	await frames(5)
	Input.action_press("move_forward")
	if sprint: Input.action_press("sprint")
	var top := 0.0
	for i in int(secs * 60):
		await physics_frame
		top = maxf(top, absf(p.speed))
	release_all()
	return top

func speeds():
	var sk: float = PLAYER.MODES.skates.speed
	var bike: float = PLAYER.MODES.bike.speed
	check(sk >= 9.5 and sk < PLAYER.MODES.cargo_bike.speed, "skate cruise %.1f m/s (b39 7.0), under the cargo bike %.1f" % [sk, PLAYER.MODES.cargo_bike.speed])
	check(sk * PLAYER.sprint_mult("skates") >= 13.0 and sk * PLAYER.sprint_mult("skates") < bike * PLAYER.sprint_mult("bike"), "skate sprint %.1f m/s (b39 9.45), under the bike sprint %.1f" % [sk * PLAYER.sprint_mult("skates"), bike * PLAYER.sprint_mult("bike")])
	var cruise: float = await drive_top("skates", false)
	var sprint: float = await drive_top("skates", true)
	check(absf(cruise - sk) < 0.3, "a real drive cruises at %.1f m/s" % cruise)
	check(absf(sprint - sk * PLAYER.sprint_mult("skates")) < 0.4, "a real drive sprints at %.1f m/s" % sprint)
	check(PLAYER.MODES.skates.turn >= 140.0 and PLAYER.MODES.skates.accel >= 6.0, "still controllable: turn %d deg/s, accel %.1f m/s²" % [PLAYER.MODES.skates.turn, PLAYER.MODES.skates.accel])

# ------------------------------------------------------------------------------------------------- 2. clips
func sample(clip: String, n := 16) -> Dictionary:  # hips height and the widest foot spread over one loop
	var sk: Skeleton3D = p.rider_skel
	var a: Animation = p.rider_anim.get_animation(clip)
	var hips := 9.0
	var spread := 0.0
	var back := 0.0
	for i in n:
		p.rider_anim.play(clip, 0.0)
		p.rider_anim.seek(a.length * i / n, true)
		var l := sk.get_bone_global_pose(sk.find_bone("foot.L")).origin
		var r := sk.get_bone_global_pose(sk.find_bone("foot.R")).origin
		hips = minf(hips, sk.get_bone_global_pose(sk.find_bone("hips")).origin.y)
		spread = maxf(spread, absf(l.x - r.x))
		back = maxf(back, maxf(l.z, r.z))
	return {"hips": hips, "spread": spread, "back": back}

func clips():
	for c in ["motion/skate", "motion/skate_sprint", "motion/skate_stand"]:
		check(p.rider_anim != null and p.rider_anim.has_animation(c), "clip %s baked on the rider rig" % c)
	release_all()
	p.mode = "skates"
	p.global_position = Vector3(0, 0.1, 0)
	p.rotation = Vector3.ZERO
	await frames(10)
	Input.action_press("move_forward")
	await frames(150)
	var cruise_clip: String = p.rider_anim.current_animation
	Input.action_press("sprint")
	await frames(150)
	var sprint_clip: String = p.rider_anim.current_animation
	release_all()
	await frames(150)
	var stand_clip: String = p.rider_anim.current_animation
	check(cruise_clip == "motion/skate" and sprint_clip == "motion/skate_sprint" and stand_clip == "motion/skate_stand", "the player picks cruise / sprint / stand (%s, %s, %s)" % [cruise_clip, sprint_clip, stand_clip])
	var rest_hips: float = p.rider_skel.get_bone_global_rest(p.rider_skel.find_bone("hips")).origin.y
	var c := sample("motion/skate")
	var s := sample("motion/skate_sprint")
	var st := sample("motion/skate_stand")
	check(st.hips < rest_hips - 0.05 and c.hips < st.hips + 0.01, "skating stance: knees bent (hips %.2f / %.2f, rest %.2f)" % [st.hips, c.hips, rest_hips])
	check(s.hips < c.hips - 0.1, "sprint: a deep crouch (hips %.2f vs cruise %.2f)" % [s.hips, c.hips])
	check(s.spread > c.spread + 0.15 and s.spread > 0.6, "sprint: long side strides (feet %.2f m apart vs cruise %.2f)" % [s.spread, c.spread])
	check(s.back > c.back + 0.05, "sprint: pushes reach back (%.2f vs %.2f)" % [s.back, c.back])
	var sk: Skeleton3D = p.rider_skel
	p.rider_anim.play("motion/skate_sprint", 0.0)
	var swing := 0.0
	var a: Animation = p.rider_anim.get_animation("motion/skate_sprint")
	var zs: Array = []
	for i in 8:
		p.rider_anim.seek(a.length * i / 8.0, true)
		zs.append(sk.get_bone_global_pose(sk.find_bone("hand.L")).origin.z)
	swing = zs.max() - zs.min()
	check(swing > 0.35, "sprint: arms swing (hand travel %.2f m)" % swing)

# ------------------------------------------------------------------------------------------------- 3. skates on the feet
func shoe_box(path: String) -> Array:  # [outfit name -> [lo, hi]] of the left shoe (y < 0.2, x > 0.02) in rest space
	var out := []
	var r: Node3D = load(path).instantiate()
	for m: MeshInstance3D in r.find_children("outfit_*", "MeshInstance3D", true, false):
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for si in m.mesh.get_surface_count():
			for v: Vector3 in m.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				if v.x > 0.02 and v.y < 0.2:
					lo = lo.min(v)
					hi = hi.max(v)
		out.append([m.name, lo, hi])
	r.free()
	return out

func feet():
	# the constants against the assets
	var skate: Node3D = load("res://assets/v2/vehicles/skates.glb").instantiate()
	var slo := Vector3.INF
	var shi := -Vector3.INF
	var toe_bed := INF   # the boot's toe at the footbed height
	for m: MeshInstance3D in skate.find_children("*", "MeshInstance3D", true, false):
		for si in m.mesh.get_surface_count():
			for v: Vector3 in m.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				if v.x <= 0.0: continue
				slo = slo.min(v)
				shi = shi.max(v)
				if absf(v.y - PLAYER.SKATE_BED.y) < 0.03: toe_bed = minf(toe_bed, v.z)
	skate.free()
	var fit: Transform3D = PLAYER.skate_fit(1.0)
	for build in ["male", "female"]:
		var boxes := shoe_box("res://assets/characters/rider/rider_wardrobe_%s.glb" % build)
		var lo: Vector3 = boxes[0][1]
		var hi: Vector3 = boxes[0][2]
		var same := boxes.all(func(e): return e[1].distance_to(lo) < 0.005 and e[2].distance_to(hi) < 0.005)
		check(same and boxes.size() >= 10, "%s: all %d outfits share one shoe (so one fit covers every outfit)" % [build, boxes.size()])
		var sole := Vector3((lo.x + hi.x) * 0.5, lo.y, (lo.z + hi.z) * 0.5)
		check(sole.distance_to(PLAYER.SKATE_SOLE) < 0.012, "%s: SKATE_SOLE matches the kit shoe (%s vs %s)" % [build, sole.snappedf(0.001), PLAYER.SKATE_SOLE])
		var bed: Vector3 = fit * PLAYER.SKATE_BED
		check(absf(bed.y - lo.y) < 0.01, "%s: shoe sole on the footbed (gap %.1f mm)" % [build, (lo.y - bed.y) * 1000.0])
		var toe: float = (fit * Vector3(0, PLAYER.SKATE_BED.y, toe_bed)).z
		check(toe <= lo.z + 0.012, "%s: the shoe toe stays inside the boot (boot %.3f, shoe %.3f)" % [build, toe, lo.z])
		var heel: float = (fit * Vector3(0, PLAYER.SKATE_BED.y, shi.z)).z
		check(heel >= hi.z - 0.012, "%s: the heel stays inside the boot (boot %.3f, shoe %.3f)" % [build, heel, hi.z])
	var wheels: float = (fit * slo).y + float(PLAYER.MODES.skates.offset.y)
	check(absf(wheels) < 0.015, "wheels on the ground (%.1f mm)" % (wheels * 1000.0))
	# live: both builds, every skate clip; the boot bone must equal foot * fit after each frame (no lag)
	for build in ["male", "female"]:
		release_all()
		var look: Dictionary = PLAYER.normalize({"build": build, "outfit": "skater" if build == "female" else "casual"})
		p.appearance = look
		p.mode = "walk"
		await frames(3)
		p.mode = "skates"
		p._build_visual()
		await frames(5)
		check(p.rider_skel != null and p.rider_skel.has_meta("kit_head_fit") and p.veh_skel != null, "%s: kit rider on skates" % build)
		if p.veh_skel == null: continue
		var worst := 0.0
		var n := 0
		for clip in ["motion/skate_stand", "motion/skate", "motion/skate_sprint", "jump"]:
			if not p.rider_anim.has_animation(clip): continue
			p.rider_anim.play(clip, 0.0)
			p.rider_anim.speed_scale = 1.35
			for i in 24:
				await process_frame
				var e := foot_error()
				worst = maxf(worst, e)
				n += 1
		check(n > 60 and worst < 0.002, "%s: boots follow the feet in every clip (%d frames, worst %.2f mm)" % [build, n, worst * 1000.0])

func foot_error() -> float:
	var rs: Skeleton3D = p.rider_skel
	var vs: Skeleton3D = p.veh_skel
	var worst := 0.0
	for f in ["foot.L", "foot.R"]:
		var ri := rs.find_bone(f)
		var vi := vs.find_bone(f)
		var want: Transform3D = rs.global_transform * rs.get_bone_global_pose(ri) * rs.get_bone_global_rest(ri).affine_inverse() * PLAYER.skate_fit(1.0 if f == "foot.L" else -1.0) * vs.get_bone_global_rest(vi)
		var got: Transform3D = vs.global_transform * vs.get_bone_global_pose(vi)
		for probe in [Vector3.ZERO, Vector3(0, 0.1, 0), Vector3(0, 0, 0.1)]:
			worst = maxf(worst, (want * probe).distance_to(got * probe))
	return worst

# ------------------------------------------------------------------------------------------------- 4. perks
func perks():
	var PG = load("res://content/progression.gd")
	var pg: Node = PG.new()
	pg.life = load("res://content/lifestyle.gd").new()
	pg.life.main = root
	var life: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/lifestyle.json"))
	var all: Array = life.store + life.progression.items
	var by := {}
	for it in all: by[it.id] = it
	var L: Dictionary = PG.LEGACY
	check(1.0 / L.perk_bwg_bearings[1] >= 1.3 and L.perk_trail_flask[1] >= 1.3 and 1.0 / L.perk_swamp_tank[1] >= 1.3, "classic perks >= +30%% (wheel sprint x%.2f, refill x%.2f, flight x%.2f)" % [1.0 / L.perk_bwg_bearings[1], L.perk_trail_flask[1], 1.0 / L.perk_swamp_tank[1]])
	check(1.0 / (1.0 - by.upg_paris_lungs.effect.walk_endurance) >= 1.3 and by.upg_second_wind.effect.regen >= 0.3 and 1.0 / (1.0 - by.upg_swim_fins.effect.swim) >= 1.3, "stamina upgrades >= +30% (lungs, second wind, fins)")
	var missing := []
	for it in all:
		if it.kind in ["perk", "upgrade"] or (it.kind == "accessory" and not (it.get("effect", {}) as Dictionary).is_empty()):
			var lines: Array = pg.effect_lines(it)
			if lines.is_empty() or not lines.all(func(l): return "→" in l or (it.get("fuel_tier", 0) > 1 and l.begins_with("Level flight: unchanged"))): missing.append(it.id)
	check(missing.is_empty(), "every perk, upgrade and stat item has before → after numbers (missing: %s)" % str(missing))
	print("   ", by.perk_bwg_bearings.name, ": ", pg.effect_lines(by.perk_bwg_bearings))
	print("   ", by.wheels_glow.name, ": ", pg.effect_lines(by.wheels_glow))
	var fresh := {"owned": [], "quests": {}}
	check(pg.vehicle_lock(by.perk_swamp_tank, fresh) == "Unlock the jetpack first.", "jetpack perk needs the jetpack")
	check(pg.vehicle_lock(by.wheels_glow, fresh) == "Unlock skates first.", "skate wheels need skates")
	check(pg.vehicle_lock(by.perk_trail_flask, fresh) == "" and pg.vehicle_lock(by.hat_ranger, fresh) == "", "on-foot perks need no vehicle")
	check(pg.vehicle_lock(by.perk_swamp_tank, {"owned": ["jetpack"]}) == "" and pg.vehicle_lock(by.wheels_glow, {"free_play": true}) == "", "owned vehicle or Free play unlocks them")
	check(pg.vehicle_lock(by.paint_peach, {"owned": [], "quests": {"q_mike_pizza": {}}}) == "", "Mike's bike counts as a bike")
	var caps: Dictionary = life.progression.caps
	check(caps.speed <= 0.3 and caps.endurance <= 0.6 and caps.walk_endurance <= 0.6, "caps keep the stacks sane (speed %.2f, endurance %.2f)" % [caps.speed, caps.endurance])
	pg.life.free()
	pg.free()

# ------------------------------------------------------------------------------------------------- 5. hop icons
func hop_icons():
	var HUD = load("res://ui/hud.gd")
	root.size = Vector2i(1280, 800)
	var hud: CanvasLayer = HUD.new(null)
	root.add_child(hud)
	await process_frame
	await process_frame
	var src: String = FileAccess.get_file_as_string("res://ui/hud.gd")
	var body := src.substr(src.find("func _draw_hops"), src.find("# --- drawn glyphs") - src.find("func _draw_hops"))
	check(not body.contains("draw_string") and not body.contains("str("), "the hop row draws icons only, never a number")
	p.air_hops_max = 5
	p.air_hops_used = 0
	p.mode = "walk"
	p.global_position = Vector3(0, 0.1, 0)
	await frames(20)
	for i in 10:
		hud._tick_hops(1.0 / 60.0, p)
	check(hud.hop_state().alpha == 0.0, "hidden on the ground")
	p.global_position = Vector3(0, 30, 0)  # falling: airborne
	await frames(3)
	p.air_hops_used = 2
	for i in 20:
		hud._tick_hops(1.0 / 60.0, p)
	var hs: Dictionary = hud.hop_state()
	check(hs.alpha > 0.95 and hs.total == 5 and hs.lit == 3, "airborne after a hop: 5 icons, 3 lit (alpha %.2f, %d / %d)" % [hs.alpha, hs.lit, hs.total])
	# the arbiter: prompt + toast + hops at 1280x800, nothing overlapping
	hud.prompt.visible = true
	hud.prompt_l.text = "Talk to Mike"
	hud.toast.visible = true
	hud.toast.modulate.a = 1.0
	hud.toast_l.text = "Added to your Greenville collection."
	var lay = hud.get_node("UILayout")
	lay.arrange()
	await process_frame
	lay.arrange()
	var rects := {}
	for pr in lay.placed: rects[pr[0].name] = pr[1]
	var hr: Rect2 = rects.get("EarHops", Rect2())
	var ok := hr.size.x > 0 and hr.end.y <= 800 and hr.position.y > 400
	for k in rects:
		if k != "EarHops" and hr.intersects(rects[k].grow(-1)): ok = false
	check(ok, "placed bottom centre clear of the prompt and toast at 1280x800 (%s)" % str(hr))
	p.global_position = Vector3(0, 0.1, 0)
	await frames(30)
	for i in 60:
		hud._tick_hops(1.0 / 60.0, p)
	check(hud.hop_state().alpha == 0.0, "faded out on landing")
	hud.free()
	# touch, phone portrait: the stick and touch buttons are arbiter obstacles
	root.size = Vector2i(720, 1560)
	var th: CanvasLayer = HUD.new(null, true)
	root.add_child(th)
	await process_frame
	await process_frame
	p.global_position = Vector3(0, 30, 0)
	await frames(3)
	p.air_hops_max = 14
	p.air_hops_used = 3
	for i in 20:
		th._tick_hops(1.0 / 60.0, p)
	var tl = th.get_node("UILayout")
	tl.arrange()
	await process_frame
	tl.arrange()
	var tr := Rect2()
	for pr in tl.placed:
		if pr[0].name == "EarHops": tr = pr[1]
	var vr: Rect2 = th.get_viewport().get_visible_rect()  # project stretch: the canvas may be larger than the window
	var clear := tr.size.x > 0 and vr.encloses(tr)
	for o in tl.obstacles:
		if tr.intersects(o.grow(-1)): clear = false
	check(th.touch != null and clear, "touch phone portrait: 14 icons placed clear of the stick and buttons (%s in %s, %d obstacles)" % [str(tr), str(vr), tl.obstacles.size()])
	th.free()
	root.size = Vector2i(1280, 800)
	p.global_position = Vector3(0, 0.1, 0)
	await frames(30)
