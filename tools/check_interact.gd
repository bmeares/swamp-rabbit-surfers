# Interactivity (game/interact/): the disturbance field fills when the rider moves through grass and
# decays; entering the Reedy at a reach switches to swim (wheels parked, returned), the swimmer climbs out
# at a bank; in the pool under the Reedy Falls the swimmer can't get up the falls; a glide launched from the Honor
# Tower deck lands within 90 s under 3 m/s down after consulting the map; the Three Parks Loop
# checkpoints pay only in order; a tree shake drops a nut once per game day. Then explore (docs/CHECKPOINT-explore.md):
# photo mode eases time to 0 and saves a postcard's metadata (headless: no capture), sitting on a bench runs the day
# at 60x after 3 s idle and a key hands it back, 1.5 s looking at a mallard within 8 m stamps "first seen" (a squirrel
# behind and a slider 18 m out do not), the Honor Tower top spot is found once from the deck (not the base) with its
# title card and frame, the Springer tunnel spot from the floor (not the road above), and the pause pages show it all.
# Backs up user://save.json.
# Run: godot --headless --path game -s ../tools/check_interact.gd
extends SceneTree
const NSPECIES = 14  # the wildlife journal (wildlife.gd SPECIES)

var main: Node
var p: CharacterBody3D
var ix: Node
var bad := 0

func ok(name: String, pass_: bool, info: String):
	print("%-8s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func frames(n: int):
	for i in n:
		await physics_frame

func press(a: String):
	Input.action_press(a)
	await physics_frame
	await physics_frame
	Input.action_release(a)
	await physics_frame

func face(d: Vector2):
	p.rotation = Vector3(0, atan2(-d.x, -d.y), 0)

func put(v: Vector3):
	p.global_position = v
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	await frames(8)

# Colliders over the deep pool under the falls: any hit 0.2-5 m above its water that is not the falls' own model (its
# boulders stand in there). The pack round found Terrain3D's dynamic collision kept the uncut heightmap over the falls hole
# (2-4.5 m over the water) until the camera crossed a shape cell. Returns [count, first few, places looked at].
const POOL := [Vector2(20, 74), Vector2(14, 68), Vector2(3, 120.5)]   # the middle, the west bay, and the river under the Liberty Bridge
func pool_blockers(w: Node3D, s: Node) -> Array:
	var space := w.get_world_3d().direct_space_state
	var fp: Node = w.get_node_or_null("falls_park")
	var out := []
	var n := 0
	for zi in range(58, 90):
		for xi in range(6, 40):
			var at := Vector2(xi, zi)
			var q: Dictionary = s.water_at(at)
			if q.kind != "pool" or q.depth < s.SWIM_DEPTH: continue
			n += 1
			var rq := PhysicsRayQueryParameters3D.create(Vector3(at.x, q.surface + 5.0, at.y), Vector3(at.x, q.surface + 0.2, at.y))
			if p:
				rq.exclude = [p.get_rid()]
			var hit: Dictionary = space.intersect_ray(rq)
			if hit.is_empty() or (fp and fp.is_ancestor_of(hit.collider)):
				continue
			out.append("%s %.1f m %s" % [at, hit.position.y - q.surface, hit.collider.name])
	return [out.size(), out.slice(0, 4), n]

func bucks() -> int:
	return int(main.econ[main.multiplayer.get_unique_id()].bucks)

func _initialize():
	var backup := FileAccess.get_file_as_string("user://save.json") if FileAccess.file_exists("user://save.json") else ""
	DirAccess.remove_absolute("user://save.json")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	# b36: title-first start-up: the title shows over a still and the world only builds on New Game / Continue (here
	# _offline(), which builds synchronously); the falls pool blockers are measured right after that build.
	var nt := 0
	while (main.menus == null or main.menus.title_ui == null) and nt < 600:
		await process_frame
		nt += 1
	if main.menus and main.menus.title_ui:
		main.menus.hide_title()  # photo mode (and the pause pages) refuse to open over the title
	main._offline()
	await process_frame
	assert(main.world_ready, "world did not finish loading")
	for i in 10:
		await physics_frame
	var pb0 := pool_blockers(main.get_node("World"), root.get_node("Interact").swim) if main.get_node("World").falls != null else [-1, ["no falls"], 0]
	ix = root.get_node("Interact")
	ix.enabled = true
	p = main.me()
	main.env.frozen = true
	main.env.set_hour(12.0)
	await frames(5)
	var w: Node3D = main.get_node("World")
	# Billboard trees keep their atlas shader. The hand-painted bank by
	# the falls has its own vertex colors, wind, wheel response and winter.
	var wind_keys: Array = w.foliage_mats.keys().filter(func(k): return not String(k).begins_with("impostor:"))
	var garden := "res://world/market/reedy_garden.res"
	if garden in wind_keys:
		var shade: Shader = w.foliage_mats[garden].shader
		ok("garden", shade != null and shade != ix.field.shader and "COLOR.rgb" in shade.code
			and "interact_wind" in shade.code and "interact_disturb" in shade.code and "dormant" in shade.code,
			"Reedy garden keeps its painted flowers and responds to wheels, wind and winter")
		wind_keys.erase(garden)
	var sh: int = wind_keys.filter(func(k): return w.foliage_mats[k].shader == ix.field.shader).size()
	var imp_ok: bool = w.foliage_mats.keys().all(func(k): return not String(k).begins_with("impostor:") or w.foliage_mats[k].shader.resource_path == "res://world/impostor.gdshader")
	ok("shader", sh == wind_keys.size() and sh > 0 and imp_ok, "%d/%d foliage materials on foliage_wind_disturb, impostors on impostor.gdshader %s (groundcover flatten=1: %d)" % [sh, wind_keys.size(), imp_ok,
		w.foliage_mats.values().filter(func(m): return m.get_shader_parameter("flatten") == 1.0).size()])
	# 1. field: sprint from one trail-edge grass cluster to a neighbour 4-10 m away
	var gs: Array = w.nature.get("grass_cluster_1", [])
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	for i in range(0, gs.size(), 7):
		a = Vector2(gs[i].origin.x, gs[i].origin.z)
		for j in range(i + 1, mini(i + 40, gs.size())):
			var q := Vector2(gs[j].origin.x, gs[j].origin.z)
			if q.distance_to(a) > 4.0 and q.distance_to(a) < 10.0 and ix.swim.water_at(a).depth == 0.0 and ix.swim.water_at(q).depth == 0.0:
				b = q
		if b != Vector2.ZERO:
			break
	await put(main.ground(a) + Vector3.UP * 0.3)
	face(b - a)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await frames(50)
	var pk: float = ix.field.peak()
	var here: Vector2 = ix.field.at(ix.xz(p.global_position) - Vector2(-p.global_transform.basis.z.x, -p.global_transform.basis.z.z) * 0.8)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await frames(130)
	ok("field", pk > 0.3 and here.length() > 0.1 and ix.field.peak() < 0.02 and ix.field.rustles > 0,
		"peak %.2f while sprinting (behind rider %.2f), %.3f after 2.2 s still; wind %s; rustle events %d%s" % [pk, here.length(), ix.field.peak(), ix.field.wind, ix.field.rustles,
		" (Audio has no \"rustle\" stream)" if ix.field.rustle_missing else ""])
	# 2. swim: a Reedy reach well away from the falls, arriving on the bike
	var s: Node = ix.swim
	var reach := Vector2.ZERO
	var bank := Vector2.ZERO
	for line in main.wj.river:
		for k in range(0, line.size() - 1):
			var c := Vector2(line[k][0], line[k][1])
			var c2 := Vector2(line[k + 1][0], line[k + 1][1])
			if c.length() < 600.0 or c.distance_to(c2) < 8.0 or s.water_at(c).kind != "river" or s.water_at(c).depth < 1.9:
				continue
			var side := (c2 - c).normalized().orthogonal()
			if s.water_at(c + side * 10.0).depth == 0.0 and w.terrain.height(c.x + side.x * 10.0, c.y + side.y * 10.0) - s.water_at(c).surface < 0.8:
				reach = c
				bank = side
				break
		if reach != Vector2.ZERO:
			break
	p.mode = "bike"
	await put(main.ground(reach - bank * 0.5) + Vector3.UP * 0.15)
	var in_swim: bool = s.swimming
	await frames(3)   # her swimming body and her wheels at the bank come in the steps after going in
	var parked_ok: bool = is_instance_valid(s.mine.marker) and p.mode == "walk"
	face(bank)
	Input.action_press("move_forward")
	var n := 0
	while (s.swimming or s.mine.clip_t > 0.0) and n < 60 * 25:
		await physics_frame
		n += 1
	Input.action_release("move_forward")
	await frames(5)
	ok("swim", in_swim and parked_ok and not s.swimming and s.mine.exits >= 1 and p.mode == "bike" and s.water_at(ix.xz(p.global_position)).depth < 1.2,
		"reach at %s: swim=%s bike parked=%s clip=%s; climbed out after %.1f s at %s, mode %s, drips %s%s" % [reach.round(), in_swim, parked_ok, ix.clip("swim", "walk"), n / 60.0,
		ix.xz(p.global_position).round(), p.mode, p.has_node("interact_drip"), " (Audio has no \"splash\" stream)" if s.splash_missing else ""])
	# world-content round (Bennett: "leave the water quickly and easily"): swimming 4 m from the channel's edge, Jump climbs
	# out at the nearest dry spot within a couple of seconds
	p.mode = "walk"
	await put(main.ground(reach + bank * 4.2) + Vector3.UP * 0.15)
	var jin: bool = s.swimming
	Input.action_press("jump")
	await frames(2)
	Input.action_release("jump")
	var nj := 0
	while (s.swimming or s.mine.clip_t > 0.0) and nj < 60 * 4:
		await physics_frame
		nj += 1
	ok("swim_jump", jin and not s.swimming and s.water_at(ix.xz(p.global_position)).depth < 1.2, "swimming at %s: Jump -> out in %.2f s at %s (water depth there %.2f)" % [
		(reach + bank * 4.2).round(), nj / 60.0, ix.xz(p.global_position).round(), s.water_at(ix.xz(p.global_position)).depth])
	# 3. the pool under the falls: sprint against the falls for 12 s; nobody gets up there
	var dry := Vector3(-50, main.ground(Vector2(-50, 115)).y + 0.3, 115)   # the lawn west of the trail
	var pool := func(at: Vector2, up: float) -> Vector3: return Vector3(at.x, s.water_at(at).surface + up, at.y)
	p.mode = "walk"
	await put(dry)
	await put(pool.call(POOL[0], 0.1))
	var pool_in: bool = s.swimming
	face(Vector2(17, 50) - POOL[0])
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var top := -INF
	var near := INF
	for i in 60 * 12:
		await physics_frame
		top = maxf(top, p.global_position.y)
		near = minf(near, p.global_position.z)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	ok("lip", pool_in and s.swimming and near < 71.0 and near > 52.0 and top < -7.0, "the pool under the falls: swim=%s; 12 s sprinting against the falls reached z %.1f (their brink is at 50) and height %.1f (brink -2.6, pool %.1f), still swimming=%s" % [
		pool_in, near, top, s.water_at(POOL[0]).surface, s.swimming])
	# dropped in from 3 m, under the Liberty Bridge too, the rider must fall into the water and swim; nothing may hold it up
	var drops := []
	for at: Vector2 in POOL:
		await put(dry)
		await frames(20)
		p.global_position = pool.call(at, 3.0)
		p.velocity = Vector3.ZERO
		var t := 0
		while not s.swimming and t < 120:
			await physics_frame
			t += 1
		drops.append("%s %s after %.1f s" % [at, "swim" if s.swimming else "NO SWIM", t / 60.0])
	var pb1 := pool_blockers(w, s)
	ok("falls_pool", drops.all(func(d): return "NO SWIM" not in d) and pb0[0] == 0 and pb1[0] == 0 and pb1[2] > 200,
		"dropped in 3 m over the water: %s; colliders 0.2-5 m over the pool (not the falls' own stones) in %d places: %d at the title (before a rider), %d at the pool %s" % [
		", ".join(drops), pb1[2], pb0[0], pb1[0], pb0[1] + pb1[1]])
	await put(dry)  # out of the water (teleport exit)
	# 4. glide from the Honor Tower deck
	var g: Node = ix.glide
	var vp: Vector3 = w.elevators[0][1] if w.elevators else Vector3.ZERO
	var base: Vector3 = w.elevators[0][0] if w.elevators else Vector3.ZERO
	await put(vp + Vector3.UP * 0.2)
	await frames(20)
	face(Vector2(vp.x - base.x, vp.z - base.z).normalized())
	await press("jump")
	var launched: bool = g.active
	if main.map:
		main.map.visible = true
	await process_frame
	await process_frame
	# A glide permits the travel map. Close it to resume the simulation.
	var consulted: bool = main.map != null and main.map.visible and g.active
	if main.map: main.map.visible = false
	await frames(2)
	var t0 := Time.get_ticks_msec()
	while g.active and Time.get_ticks_msec() - t0 < 90000:
		await physics_frame
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	ok("glide", w.elevators.size() > 0 and launched and consulted and not g.active and g.landings == 1 and -g.last_vy < 3.0 and g.hard == 0,
		"Honor Tower deck y %.1f: launched=%s map opened=%s; landed after %.1f s, %.0f m out, touchdown %.2f m/s down, clip %s, wing %s" % [vp.y, launched, consulted, secs,
		Vector2(p.global_position.x - vp.x, p.global_position.z - vp.z).length(), -g.last_vy, ix.clip("glide", "fly"), "glb" if g.WINGS.any(func(pth): return ResourceLoader.exists(pth)) else "placeholder arc"])
	# 5. Three Parks Loop: out of order pays nothing, in order pays each
	var lp: Node = ix.loop
	var order := []
	var gains := []
	if lp.route.size() > 0:
		await put(lp.route[lp.cp_idx[1]] + Vector3.UP * 0.5)
		order.append(lp.paid.size())
		for k in 3:
			var b0 := bucks()
			await put(lp.route[lp.cp_idx[k]] + Vector3.UP * 0.5)
			gains.append(bucks() - b0)
	ok("loop", order == [0] and lp.paid.map(func(e): return e[0]) == [0, 1, 2] and gains.all(func(x): return x >= lp.BUCKS),
		"route %.1f mi, %d points, %d wayfinding signs (first: %s); Falls first paid %s; in order paid %s, bucks +%s" % [lp.length_m() / lp.MI, lp.route.size(), lp.signs.size(),
		lp.signs[0][1].replace("\n", " / ") if lp.signs else "-", order, lp.paid.map(func(e): return e[0]), gains])
	# 6. tree shake: once per game day per tree
	var t: Node = ix.touch
	var ti := -1
	for i in w.tree_spots.size():
		if w.tree_spots[i].distance_to(ix.xz(main.lm.unity_park)) < 300.0 and s.water_at(w.tree_spots[i]).depth == 0.0:
			ti = i
			break
	await put(main.ground(w.tree_spots[ti] + Vector2(1.2, 0)) + Vector3.UP * 0.3)
	var d0: int = t.drops
	await press("use")
	var first: int = t.drops - d0
	await press("use")
	var again: int = t.drops - d0
	main.env.day += 1
	await press("use")
	var next_day: int = t.drops - d0
	ok("shake", t.shakes >= 3 and first == 1 and again == 1 and next_day == 2, "tree %d (%s): shakes %d, nut drops day1 %d, repeat %d, next day %d" % [ti, w.tree_species[ti], t.shakes, first, again, next_day])
	# 7-11: explore (interact/explore.gd): photo mode, sit and watch, the wildlife journal, hidden spots, the pause pages
	await _explore(w)
	print("clips: swim->%s tread->%s climb_out->%s dive->%s glide->%s" % [ix.clip("swim", "walk"), ix.clip("tread", "idle"), ix.clip("climb_out", "-"), ix.clip("dive", "swim/walk"), ix.clip("glide", "fly")])
	if backup != "":
		var f := FileAccess.open("user://save.json", FileAccess.WRITE)
		f.store_string(backup)
	else:
		DirAccess.remove_absolute("user://save.json")
	print("FAIL %d" % bad if bad else "PASS")
	quit(1 if bad else 0)

# Sitting, sightings and discovery cards use engine time. At --fixed-fps,
# a second of process deltas can take much more or less than a wall second.
func game_seconds(secs: float) -> float:
	if Engine.is_in_physics_frame():
		await process_frame
	var elapsed := 0.0
	while elapsed + 0.000001 < secs:
		# process_frame fires before nodes consume this frame's delta.
		elapsed += main.get_process_delta_time()
		await process_frame
	return elapsed

func real(secs: float):  # photo mode uses wall time while Engine.time_scale is zero
	var t := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < t:
		await process_frame

func eased(ph: Node, to: float):  # photo mode's time-scale ease has landed on `to` (its signal; 10 s real cap)
	var done := [not ph.easing() and Engine.time_scale == to]
	var cb := func(v: float): done[0] = done[0] or v == to
	ph.eased.connect(cb)
	var t := Time.get_ticks_msec() + 10000
	while not done[0] and Time.get_ticks_msec() < t:
		await process_frame
	ph.eased.disconnect(cb)

func tap(a: String):  # an action for two process frames (works with Engine.time_scale 0)
	Input.action_press(a)
	await process_frame
	await process_frame
	Input.action_release(a)
	await process_frame

func disk_journal() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
	return d.get("journal", {}) if d is Dictionary else {}

func resident_poses(c: Node) -> Dictionary:
	var poses := {}
	for npc in c.npcs.values():
		poses[npc.get_instance_id()] = npc.global_transform
	return poses

func _explore(w: Node3D):
	var ex: Node = ix.explore
	var c: Node = main.content
	var ev: Node = root.get_node("Events")
	var ph: Node = ex.photo
	var j: Dictionary = ex.journal()
	# 7. photo mode on the Liberty Bridge deck: HUD off, time eased to 0 (clock, NPCs), zoom + grade, a postcard saved
	await put(main.lm.liberty_bridge + Vector3.UP * 0.3)
	main.env.frozen = false
	main.env.set_hour(17.5)
	await frames(3)  # begin the hourly respawn, which spans multiple physics frames
	var residents: Dictionary = c.npcs.duplicate()
	var entered: bool = ph.enter()
	if not entered:
		var blocking = root.get_node("ControllerUI").screen()
		print("CAMERA BLOCKED by ", blocking.get_path() if blocking else null, " title=",main.menus.title_ui, " pause=",main.menus.pause_ui," map=",main.map.visible," talk=",c.talk.visible," choice=",c.menu.visible," player=",p.mode," msg=",main.msg," paused=",paused, " ph_active=",ph.active, " saving=",ph._saving)
		ok("photo",false,"Could not open the camera on Liberty Bridge")
		return
	await process_frame
	var hud_off: bool = not main.hud.get_parent().visible and ph.layer.visible and root.get_camera_3d() == ph.cam and c.photo_cam == ph.cam
	# b36: "hide player" moves the rider's meshes to a photo-only render layer now (photo_mode._apply_photo_visibility)
	ph._set_hide_player(true)
	var player_hidden: bool = not ph._photo_layers.is_empty() and ph._photo_layers.keys().all(func(m): return not is_instance_valid(m) or m.layers == ph.PHOTO_ONLY_LAYER)
	ph._set_hide_player(false)
	var player_restored: bool = ph._photo_layers.is_empty()
	ph._set_hide_player(true)
	var h0: float = main.env.hour
	await eased(ph, 0.0)  # the 0.7 s ease down: waited on (a real-time tween; a fixed 0.9 s read 0.74 under box load)
	var ts := Engine.time_scale
	# The camera may catch a schedule change in progress. Keep the same
	# residents through the ease, then hold every pose and both clocks.
	var poses := resident_poses(c)
	var clock0: float = main.clock
	await real(0.6)
	var same_cast: bool = not residents.is_empty() and c.npcs == residents
	var held: bool = resident_poses(c) == poses
	var still: bool = main.env.hour == h0 and main.env.frozen and same_cast and held and main.clock == clock0 and p.parked
	if not still:
		print("Photo hold: ", [main.env.hour, h0, main.env.frozen, same_cast, held, main.clock, clock0, p.parked])
	var initial_mm: float = ph.focal
	var initial_fov: float = ph.cam.fov if ph.cam else 0.0  # not entered: a FAIL line below, not a script error
	Input.action_press("photo_zoom_in")
	await real(0.5)
	Input.action_release("photo_zoom_in")
	await tap("photo_grade")
	await tap("photo_grid")
	var zoomed: bool = ph.focal > initial_mm + 1.0 and ph.focal <= ph.max_focal() and ph.cam != null and absf(ph.cam.fov - ph.fov_for(ph.focal)) < 0.01 and absf(initial_fov - ph.fov_for(initial_mm)) < .05 and ph.cam.fov < initial_fov
	var n0: int = j.postcards.size()
	var photos0: int = c.photos
	var meta: Dictionary = await ph.save_postcard()
	var dj := disk_journal()
	var want_date: String = "%s, %s %d" % [ex.DAYS[ev.date().weekday], ex.MONTHS[ev.date().month - 1], ev.date().day]
	var meta_ok: bool = j.postcards.size() == n0 + 1 and meta.place == "Liberty Bridge" and meta.file == "" and meta.date == want_date \
		and meta.short == ev.date_text() and meta.season == main.env.season and meta.clock == ex.clock_text(h0) and meta.grade == "Warm film" \
		and meta.frame == "postcard_cream" and meta.focal_mm == int(round(ph.focal)) and c.photos == photos0 + 1 \
		and dj.get("postcards", []).size() == n0 + 1 and dj.postcards[-1].place == "Liberty Bridge" and not DirAccess.dir_exists_absolute("user://postcards")
	ph.exit()
	await eased(ph, 1.0)
	await process_frame
	var back: bool = Engine.time_scale == 1.0 and main.hud.get_parent().visible and not main.env.frozen and not p.parked and not ph.layer.visible and c.photo_cam == null
	print("photo conditions: entered %s hud_off %s ts %s still %s zoomed %s grade %s grid %s meta %s back %s" % [entered, hud_off, ts, still, zoomed, ph.grade, ph.grid, meta_ok, back])
	ok("photo", entered and hud_off and player_hidden and player_restored and p.visible and ts == 0.0 and still and zoomed and ph.grade == 1 and ph.grid and meta_ok and back,
		"entered=%s HUD off=%s; eased: time_scale %.2f, clock %.2f h held=%s (npc still, parked); initial fov %.2f -> %d mm fov %.2f, grade %s, grid %s; postcard %s; out: time_scale %.2f, HUD %s, clock running %s" % [
		entered, hud_off, ts, h0, still, initial_fov, int(round(ph.focal)), ph.cam.fov if ph.cam else ph.fov_for(ph.focal), ph.GRADES[ph.grade], ph.grid,
		{"place": meta.get("place"), "date": meta.get("date"), "season": meta.get("season"), "clock": meta.get("clock"), "file": meta.get("file"), "saved": dj.get("postcards", []).size()},
		Engine.time_scale, main.hud.get_parent().visible, not main.env.frozen])
	# 8. sit and watch: a park bench at 11:00; 3 s idle -> 60x (the day band), audio ducked, caption; a key stands up
	var sit: Node = ex.sit
	var seat: Array = []
	for st in c.seats():
		if st[2] == "bench" and ix.swim.water_at(ix.xz(st[0])).depth == 0.0 and Vector2(st[0].x, st[0].z).distance_to(ix.xz(main.lm.unity_park)) < 900.0:
			seat = st
			break
	if seat.is_empty():
		seat = c.seats()[0]
	main.env.set_hour(11.0)
	await put(seat[0] + Vector3(0.3, -0.5, 0.3))
	await press("use")
	for _k in 10:  # perf round: the sit lands a frame or two after the press depending on streaming (was exactly 2 frames)
		await process_frame
		if sit.seated:
			break
	var sat: bool = c.seat_kind == "bench" and sit.seated and p.parked and p.hold_clip == "sit" and root.get_camera_3d() == sit.cam
	var mi := AudioServer.get_bus_index("Music")
	var b0: float = AudioServer.get_bus_volume_db(mi) if mi >= 0 else 0.0
	await game_seconds(2.0)
	var early: bool = not sit.watching and not main.env.frozen
	await game_seconds(1.6)
	var hw0: float = main.env.hour
	var gs := await game_seconds(1.5)
	var hw1: float = main.env.hour
	var rate: float = (hw1 - hw0) * main.env.secs_per_hour(hw0) / gs
	var ducked: float = (AudioServer.get_bus_volume_db(mi) - b0) if mi >= 0 else sit.DUCK_DB
	var cap: String = sit.caption.text
	var watch_ok: bool = sit.watching and main.env.frozen and sit.rate == 60.0 and rate > 50.0 and rate < 70.0 and absf(ducked - sit.DUCK_DB) < 0.3 \
		and cap.begins_with("SITTING AT ") and cap.ends_with(ex.clock_text(main.env.hour).to_upper()) and sit.caption.modulate.a > 0.9
	await press("move_forward")
	await process_frame
	var hs0: float = main.env.hour
	var gs1 := await game_seconds(1.2)
	var rate1: float = (main.env.hour - hs0) * main.env.secs_per_hour(hs0) / gs1
	var up: bool = c.seat_kind == "" and not c.sitting and not sit.seated and not sit.watching and not p.parked and p.hold_clip == "" and not main.env.frozen \
		and sit.stands == 1 and rate1 > 0.5 and rate1 < 1.5 and (mi < 0 or absf(AudioServer.get_bus_volume_db(mi) - b0) < 0.3)
	# the hammock counts too: "Resting at"
	var hx: Vector2 = ix.xz(p.global_position) + Vector2(3, 0)
	c.hang(p, hx - Vector2(2.2, 0), hx + Vector2(2.2, 0), "")
	await process_frame
	await process_frame
	var hammock_ok: bool = sit.seated and c.seat_kind == "hammock"
	await game_seconds(0.8)
	var hcap: String = sit.caption.text
	await press("jump")
	await process_frame
	hammock_ok = hammock_ok and hcap.begins_with("RESTING AT ") and c.hammock.is_empty() and not sit.seated and not p.parked
	ok("sit", sat and early and watch_ok and up and hammock_ok,
		"bench at %s (%d seats incl. %d landmark seat empties): seated=%s, no rush for 3 s=%s; watching: clock x%.1f (sit.rate %.0f), music %+.1f dB, \"%s\"; key -> up=%s, clock x%.2f; hammock \"%s\" ok=%s" % [
		Vector2(seat[0].x, seat[0].z).round(), c.seats().size(), c.seats().filter(func(x): return x[2] != "bench").size(), sat, early, rate, sit.rate if sit.watching else 60.0,
		ducked, cap, up, rate1, hcap, hammock_ok])
	# 9. wildlife journal: a mallard 6 m ahead on the Reedy for 1.6 s is stamped; a squirrel 7.5 m behind and a slider 18 m ahead are not
	var wl: Node = main.wildlife
	var rp: Array = []
	for q in wl.river_pts:
		if q[0].distance_to(ix.xz(main.lm.unity_park)) < 500.0:
			rp = q
			break
	var bank: Vector2 = rp[0] + rp[1].orthogonal() * 10.0
	await put(main.ground(bank) + Vector3.UP * 0.2)
	face(rp[0] - bank)
	await frames(3)
	var fw := Vector2(-p.global_basis.z.x, -p.global_basis.z.z).normalized()
	var here: Vector2 = ix.xz(p.global_position)
	var duck: Dictionary = wl.ducks[0]
	# Reset the pooled mallard's drift from its previous stretch of water.
	duck.merge({"state": "on", "pos": here + fw * 6.0, "dir": Vector2.ZERO, "y": w.terrain.height(rp[0].x, rp[0].y) + 0.185,
		"offset": Vector2.ZERO, "target": Vector2.ZERO, "follow": null, "rest": 0.0, "check": 0.0, "t": 0.0}, true)
	duck.node.global_position = Vector3(duck.pos.x, duck.y, duck.pos.y)
	duck.node.visible = true
	var sq: Dictionary = wl.squirrels[0]
	sq.merge({"state": "sit", "pos": here - fw * 7.5}, true)
	sq.node.global_position = main.ground(sq.pos)
	sq.node.visible = true
	var tu: Dictionary = wl.turtles[0]
	tu.state = "on"
	tu.node.global_position = Vector3(here.x + fw.x * 18.0, w.terrain.height(rp[0].x, rp[0].y) + 0.1, here.y + fw.y * 18.0)
	tu.node.visible = true
	var cam := Camera3D.new()  # the player's view from the rider's eyes, on the duck
	main.add_child(cam)
	cam.global_position = p.global_position + Vector3.UP * 1.6
	cam.look_at(Vector3(duck.pos.x, duck.y, duck.pos.y))
	cam.make_current()
	var s0: int = j.species.size()
	var looked := await game_seconds(1.0)
	var early_j: bool = not j.species.has("mallard")
	await game_seconds(1.9 - looked)
	dj = disk_journal()
	var m: Dictionary = j.species.get("mallard", {})
	cam.queue_free()
	var jr_ok: bool = early_j and not m.is_empty() and m.place != "" and m.short == ev.date_text() and m.season == main.env.season and not j.species.has("grey_squirrel") \
		and not j.species.has("turtle") and dj.get("species", {}).has("mallard") and ex.toast.visible and ex.toast.get_node("Title").text == "Mallard" \
		and wl.SPECIES.size() == NSPECIES and wl.sightable().any(func(e): return e[0] == "mallard") and wl.rabbits.size() == wl.RABBIT_POOL \
		and (wl.rabbits[0].anim != null or wl.rabbits[0].node.get_child(0).get_child_count() >= 9)  # the rigged glb, or the primitive one
	ok("journal", jr_ok, "mallard 6 m ahead: not yet at 1.0 s=%s, stamped by 1.9 s: %s; squirrel behind %s, slider 18 m %s; species %d -> %d of %d; toast \"%s\"; %d swamp rabbits (%d parts, -1 = the rigged glb)" % [
		early_j, m, j.species.has("grey_squirrel"), j.species.has("turtle"), s0, j.species.size(), wl.SPECIES.size(), ex.toast.get_node("Title").text,
		wl.rabbits.size(), -1 if wl.rabbits[0].anim != null else wl.rabbits[0].node.get_child(0).get_child_count()])
	# 10. hidden spots: Honor Tower top from the deck (not at its base), the Springer tunnel from its floor (not the road)
	var sp: Node = ex.spots
	var tower: Dictionary = sp.list.filter(func(x): return x.id == "honor_tower_top")[0]
	var by_glide: bool = j.spots.has("honor_tower_top")  # step 4 stood on the deck before launching
	j.spots.clear()  # a fresh look at it from here
	j.frames.clear()
	sp.shown = 0
	var tun: Dictionary = sp.list.filter(func(x): return x.id == "springer_tunnel")[0]
	await put(main.ground(Vector2(tower.x + 3.0, tower.z)) + Vector3.UP * 0.2)
	await game_seconds(0.6)
	var base_no: bool = not j.spots.has("honor_tower_top")
	await put(w.elevators[0][1] + Vector3.UP * 0.2)
	var deck_time := await game_seconds(0.8)
	var card_up: bool = sp.card.visible and sp.card.get_node("Box/Title").text == "Top of Honor Tower" and sp.card.get_node("Box/Kicker").text == "HIDDEN SPOT  ·  1 OF 9" \
		and sp.card.get_node("Box/Lore").text == tower.lore and sp.card.get_node("Box/Reward").text == "POSTCARD FRAME UNLOCKED  ·  UNITY MEADOW" \
		and sp.card.get_node("Box/Title").get_theme_font("font").base_font.resource_path == main.menus.FRAUNCES
	await game_seconds(4.0 - deck_time)
	var card_gone: bool = not sp.card.visible
	await put(main.ground(Vector2(tower.x + 40.0, tower.z)) + Vector3.UP * 0.2)
	await put(w.elevators[0][1] + Vector3.UP * 0.2)
	await game_seconds(0.6)
	var once: bool = sp.shown == 1 and j.spots.size() == 1
	# Cross town via the travel flow so the embankment is collidable before
	# gravity resumes. Setting a transform directly can drop through an unloaded tile.
	var road: Vector3 = main.ground(Vector2(tun.x,tun.z))
	await main.teleport(road + Vector3.UP*.2,true)
	await game_seconds(.6)
	var road_no: bool = not j.spots.has("springer_tunnel") and absf(p.global_position.y-road.y)<.65
	print("TUNNEL road ",road," after travel ",p.global_position," floor ",main.ground(Vector2(tun.x,tun.z),true))
	await put(main.ground(Vector2(tun.x, tun.z), true) + Vector3.UP * 0.2)  # the tunnel floor
	await game_seconds(0.6)
	dj = disk_journal()
	var sp_ok: bool = base_no and card_up and card_gone and once and road_no and j.spots.has("springer_tunnel") and j.frames == ["unity_meadow", "tunnel_lamp"] \
		and dj.get("spots", {}).has("honor_tower_top") and dj.get("frames", []) == ["unity_meadow", "tunnel_lamp"] and ph.frames().size() == 3 \
		and j.spots.honor_tower_top.short == ev.date_text() and sp.card.get_node("Box/Kicker").text == "HIDDEN SPOT  ·  2 OF 9" \
		and not main.save.get("found", []).any(func(f): return str(f).begins_with("spot"))
	ok("spots", sp_ok and by_glide, "found on the glide deck earlier=%s; tower base found=%s; deck: card \"%s\" / \"%s\" in Fraunces=%s, gone after 4 s=%s; again -> shown %d; tunnel road found=%s, floor found=%s; frames %s, on disk %s" % [
		by_glide, not base_no, sp.card.get_node("Box/Kicker").text, sp.card.get_node("Box/Title").text, card_up, card_gone, sp.shown, not road_no, j.spots.has("springer_tunnel"), j.frames, dj.get("frames")])
	# 11. the pause pages: Journal / Postcards Buttons in the pause column (menus.gd) open the pages
	main.menus.open_pause()
	await process_frame
	await process_frame
	var pu: Control = main.menus.pause_ui
	var entry: Control = pu.find_child("ScrapbookButton", true, false)
	var book = main.menus.open_scrapbook()
	book.show_tab("Journal")
	await frames(3)
	var links: bool = entry != null and book.current.name == "Journal" and book.buttons.has("Postcards")
	book.close_book()
	await frames(3)
	var jp: Control = ex.open_page("Journal")
	await process_frame
	var jprog: String = jp.progress.text
	var mcard: Node = jp.find_child("mallard", true, false)
	var stamp: String = mcard.get_node("VBoxContainer/Stamp").text if mcard and mcard.has_node("VBoxContainer/Stamp") else (mcard.find_child("Stamp", true, false).text if mcard and mcard.find_child("Stamp", true, false) else "")
	var other: String = wl.SPECIES.filter(func(x): return not j.species.has(x.id))[0].id
	var unseen: String = jp.find_child(other, true, false).find_child("Fact", true, false).text
	var sprog: String = jp.spots_progress.text
	var pp: Control = ex.open_page("Postcards")
	await process_frame
	var cards: int = pp.grid.get_child_count()
	var painted: bool = pp.grid.get_child(0).find_child("Painted", true, false) != null
	var pplace: String = pp.grid.get_child(0).find_child("Place", true, false).text
	var jp_gone: bool = not is_instance_valid(jp) or jp.is_queued_for_deletion()
	main.menus.close_pause()
	await process_frame
	var nsp: int = j.species.size()  # the mallard, plus anything the rider happened to watch on the way
	ok("pages", links and jprog == "%d / %d" % [nsp, NSPECIES] and stamp == "First seen at %s, %s" % [m.get("place", ""), m.get("short", m.get("date",""))]
		and unseen == "Not seen yet." and sprog == "Found 2 / 9" and cards == 1 and painted and pplace == "Liberty Bridge" and jp_gone,
		"links %s; Journal \"%s\", mallard \"%s\", unseen \"%s\", spots \"%s\"; Postcards %d card(s), painted (no capture headless)=%s \"%s\"" % [links, jprog, stamp, unseen, sprog, cards, painted, pplace])
