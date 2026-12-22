# Traffic (game/crowd/traffic.gd): 120 simulated seconds of downtown cars at 18:00 with the player parked off the
# road. After a 20 s warm-up asserts: no two cars' oriented footprints overlap (OBB/SAT, sampled every 0.1 s), no car
# stationary > 20 s (cars a pedestrian or the player hold up do not count), mean speed above a floor, and prints the
# per-frame cost of the traffic span (crowd.stats.sect_us.traffic).
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_traffic.gd   (-- --hz=30: Low tier; --dump: debug prints;
# -- --orig=res://path.gd: the same check against another traffic script; --low: the Low tier budget; --at=<landmark id>)
extends SceneTree

const GEO = preload("res://crowd/geo.gd")

class Stub extends Node3D:
	var wj := {}
	var lm := {}
	var econ := {1: {"bucks": 500}}
	var save := {}
	var msg := ""
	var env = null
	var content = null
	var dedicated := false
	var detail_radius_m := 150.0
	var terrain: Node3D
	var p: Node3D
	func me(): return p
	func ground(xz: Vector2, _under := false, _lift := true, _near_y := NAN) -> Vector3: return Vector3(xz.x, terrain.height(xz.x, xz.y), xz.y)  # main.gd: under = through the Springer tunnel
	func anchor(_id: String, _n: String, fb: Vector3) -> Vector3: return fb
	@rpc("any_peer", "call_local", "reliable")
	func set_save(s: Dictionary, text: String):
		save = s
		msg = text

class StubContent extends Node:  # content.gd's Greenlink boarding surface
	var riding = null
	var talk = null
	var menu = null
	var photo_cam = null
	func board(_p: Node3D, b: Dictionary): riding = b

var bad := 0
var main: Stub
var crowd: Node
var p: Node3D

func ok(name: String, pass_: bool, info: String):
	print("%-10s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func at(id: String) -> Vector3:
	return main.ground(Vector2(main.lm[id].x, main.lm[id].z)) + Vector3.UP * 0.2

# SAT overlap of two car footprints (half extents CAR_HALF; forward from the yaw, GEO.yaw(f) = atan2(-f.x, -f.y)).
func obb_overlap(a: Dictionary, b: Dictionary, half: Vector2) -> bool:
	var axes := []
	for c in [a, b]:
		var fw := Vector2(-sin(c.yaw), -cos(c.yaw))
		axes.append(fw)
		axes.append(Vector2(-fw.y, fw.x))
	var d: Vector2 = b.xz - a.xz
	for ax: Vector2 in axes:
		var r := 0.0
		for c in [a, b]:
			var fw := Vector2(-sin(c.yaw), -cos(c.yaw))
			var rt := Vector2(-fw.y, fw.x)
			r += absf(ax.dot(rt)) * half.x + absf(ax.dot(fw)) * half.y
		if absf(d.dot(ax)) >= r:
			return false
	return true

func _initialize():
	var where := "main_street"  # --at=<landmark id>: another neighbourhood
	var hz := 60  # --hz=30 checks the Low tier's physics rate
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hz="): hz = int(a.substr(5))
		if a.begins_with("--at="): where = a.substr(5)
	Engine.physics_ticks_per_second = hz
	Engine.max_physics_steps_per_frame = 8
	await process_frame
	crowd = root.get_node_or_null("Crowd")
	if crowd == null:
		print("FAIL autoload")
		quit(1)
		return
	for c in root.get_children():
		if c != crowd and c.name != "Audio": c.process_mode = Node.PROCESS_MODE_DISABLED
	main = Stub.new()
	main.name = "Main"
	main.wj = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(main.wj)  # b38: main.gd does this after its parse
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		main.lm[l.id] = Vector3(l.x, 0, l.z)
	main.terrain = load("res://world/terrain.gd").new()
	main.terrain.server = true
	main.add_child(main.terrain)
	main.content = StubContent.new()
	main.add_child(main.content)
	p = load("res://player/player.gd").new()
	p.name = "1"
	p.parked = true
	main.p = p
	main.add_child(p)
	root.add_child(main)
	crowd.fixed = {"hour": 18.0, "day": 2, "season": "spring"}
	p.global_position = at(where)
	await crowd.ensure_ready(main)
	for _i in 3: await physics_frame
	var orig := ""  # --orig=res://crowd/traffic_orig_tmp.gd: run the same check against another traffic script (before/after)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--orig="): orig = a.substr(7)
	if orig != "":
		var old: Node = crowd.traffic
		crowd.remove_child(old)
		old.free()
		var nt: Node = load(orig).new()
		nt.crowd = crowd
		crowd.add_child(nt)
		nt.setup()
		crowd.traffic = nt
	var tr: Node = crowd.traffic
	var dbg := "--dump" in OS.get_cmdline_user_args()
	if "debug" in tr: tr.debug = dbg
	# park the player 20 m or more off every road near Main St (a standing player legitimately holds cars up)
	var ms := Vector2(main.lm[where].x, main.lm[where].z)
	for a2 in OS.get_cmdline_user_args():
		if a2.begins_with("--xz="):  # -- --xz=x,z: search round any world point (e.g. I-385)
			ms = Vector2(float(a2.substr(5).split(",")[0]), float(a2.substr(5).split(",")[1]))
	var spot := Vector2.INF
	for rad in range(30, 200, 10):
		for k in 16:
			var q := ms + Vector2.from_angle(k * TAU / 16.0) * rad
			var dmin := INF
			for r in tr.roads:
				dmin = minf(dmin, GEO.dist(r.line, q))
			if dmin > 20.0:
				spot = q
				break
		if spot != Vector2.INF: break
	p.global_position = main.ground(spot) + Vector3.UP * 0.2
	for _i in 3: await physics_frame
	if "--low" in OS.get_cmdline_user_args():
		crowd.quality = "Low"  # -- --low: the Low tier budget (with --hz=30)
	crowd.census(true)
	tr.census(true, crowd.player_xz())
	var half: Vector2 = tr.CAR_HALF
	var bridge := []
	var names := []  # road index -> name (traffic.gd keeps the drivable classes of world.json in order)
	for r in main.wj.roads:
		if tr.V.has(r["class"]):
			names.append("%s %s%s" % [r.get("name", "?"), r["class"], " bridge" if str(r.get("bridge", "")) not in ["", "false", "no"] else ""])
			bridge.append(str(r.get("bridge", "")) not in ["", "false", "no"])
	var sc0: Dictionary = crowd.stats.get("sect_us", {})
	var us0: int = int(sc0.get("traffic", 0))
	var fr0: int = int(sc0.get("frames", 0))
	var us_warm := -1.0
	var t := 0.0
	var dt := 1.0 / float(hz)
	var frame := 0
	var overlaps := 0
	var TG = load("res://world/terrain.gd")
	var deck_off := 0  # b38: car samples inside the S Main arch deck footprint that are not on South Main Street
	var deck_on := 0
	var deck_info := ""
	var overlap_pairs := {}
	var worst_pen := 0.0
	var still := {}      # car id -> seconds continuously below 0.2 m/s
	var max_still := 0.0
	var max_still_info := ""
	var speed_sum := 0.0
	var speed_n := 0
	var car_seen := 0
	var min_cars := 999
	var max_cars := 0
	while t < 120.0:
		await physics_frame
		t += dt
		frame += 1
		if us_warm < 0.0 and t >= 20.0:
			var scw: Dictionary = crowd.stats.get("sect_us", {})
			us_warm = float(int(scw.get("traffic", 0)) - us0) / maxf(1.0, float(int(scw.get("frames", 0)) - fr0))
		if frame % maxi(1, hz / 10) != 0:
			continue
		var cars: Array = tr.cars
		if "--dump" in OS.get_cmdline_user_args() and frame % (hz * 5) == 0:
			print("t=%.0f tick=%d cars=%d" % [t, crowd._tick, cars.size()])
			for a in cars.slice(0, 6):
				print("   id %d ri %d s %.1f/%.1f dir %d v %.2f v0 %.1f tgt %.2f pause %.1f blocked %.1f" % [a.id % 1000, a.ri, a.s, tr.roads[a.ri].line.len, a.dir, a.v, a.v0, a.target, a.pause, a.blocked])
		min_cars = mini(min_cars, cars.size()) if t > 20.0 else min_cars
		max_cars = maxi(max_cars, cars.size())
		var seen := {}
		for i in cars.size():
			var a: Dictionary = cars[i]
			seen[a.id] = true
			var dax: Vector2 = TG.s_main_axis(a.xz)
			if dax.x > TG.S_MAIN_ARCH.x and dax.x < TG.S_MAIN_ARCH.y and absf(dax.y) < TG.S_MAIN_ARCH_HW:
				if names[a.ri].begins_with("South Main Street"):
					deck_on += 1
				else:
					deck_off += 1
					if deck_info == "": deck_info = "%s at (%.0f,%.0f) t=%.0f" % [names[a.ri], a.xz.x, a.xz.y, t]
			if a.v < 0.2 and not (a.get("blocked", 0.0) > 0.0):
				still[a.id] = still.get(a.id, 0.0) + dt * float(maxi(1, hz / 10))
				if still[a.id] > max_still:
					max_still = still[a.id]
					max_still_info = "car %d on %s at (%.0f,%.0f) t=%.0f" % [a.id % 1000, tr.roads[a.ri].get("cls", "?"), a.xz.x, a.xz.y, t]
			else:
				still.erase(a.id)
			if t > 20.0:
				speed_sum += a.v
				speed_n += 1
			if t > 20.0:
				for j in range(i + 1, cars.size()):
					var b: Dictionary = cars[j]
					if a.xz.distance_squared_to(b.xz) < 27.0 and bridge[a.ri] == bridge[b.ri] and obb_overlap(a, b, half):  # a bridge crosses over the street below
						overlaps += 1
						var key := "%d-%d" % [mini(a.id, b.id), maxi(a.id, b.id)]
						if not overlap_pairs.has(key):
							overlap_pairs[key] = "%s/%s at (%.0f,%.0f) t=%.0f" % [tr.roads[a.ri].cls, tr.roads[b.ri].cls, a.xz.x, a.xz.y, t]
							if dbg:
								for c in [a, b]:
									print("   ov at (%.0f,%.0f) %s   car %d ri %d s %.1f/%.1f dir %d v %.1f holds %s ji %d pause %.1f" % [a.xz.x, a.xz.y, names[c.ri], c.id % 1000, c.ri, c.s, tr.roads[c.ri].line.len, c.dir, c.v, c.get("holds", []).map(func(h): return h.k), c.get("ji", 0), c.pause])
		for id in still.keys():
			if not seen.has(id): still.erase(id)
	var sc1: Dictionary = crowd.stats.get("sect_us", {})
	var per_frame_us := float(int(sc1.get("traffic", 0)) - us0) / maxf(1.0, float(int(sc1.get("frames", 0)) - fr0))
	var mean_v := speed_sum / maxf(1.0, float(speed_n))
	var art_n := 0
	var mot_n := 0
	for c in tr.cars:
		art_n += int(tr.roads[c.ri].art)
		mot_n += int(tr.roads[c.ri].cls == "motorway")
	print("CARS %d total, %d on arterials/trunk/motorway (%d on motorway), %d drawn as far instances, %s tier" % [tr.cars.size(), art_n, mot_n, tr.get("far_drawn") if tr.get("far_drawn") != null else 0, crowd.quality])
	print("COST traffic span: %.0f us/frame over the first 20 s, %.0f us/frame over all 120 s (%d cars)" % [us_warm, per_frame_us, max_cars])
	print("TRAFFIC cars %d..%d, overlap samples %d over %d distinct pairs, max stationary %.1f s (%s), mean speed %.2f m/s, traffic span %.0f us/frame, drops %s" % [
		min_cars, max_cars, overlaps, overlap_pairs.size(), max_still, max_still_info, mean_v, per_frame_us, str(tr.get("stats"))])
	for k in overlap_pairs.keys().slice(0, 8):
		print("  overlap ", k, " ", overlap_pairs[k])
	ok("overlap", overlaps == 0, "%d overlapping footprint samples (%d pairs) after 20 s warm-up" % [overlaps, overlap_pairs.size()])
	ok("deck", deck_off == 0, "%d car samples on the S Main arch deck, %d on any other road %s" % [deck_on, deck_off, deck_info])
	ok("stationary", max_still <= 20.0, "longest stand-still %.1f s (limit 20)" % max_still)
	ok("speed", mean_v >= 2.0 and min_cars >= 5, "mean speed %.2f m/s (floor 2.0), %d..%d cars" % [mean_v, min_cars, max_cars])
	print("CHECK ", "FAIL" if bad > 0 else "PASS")
	quit(1 if bad > 0 else 0)
