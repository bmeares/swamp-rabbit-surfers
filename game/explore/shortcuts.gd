extends Node3D
# b36 SEASONS: shortcuts in the spirit of A Short Hike (docs/CHECKPOINT-b36-seasons.md). Routes that open as you
# explore, so crossing Greenville gets easier over time. One node under ExploreSecrets (secrets.gd adds it), groups
# "shortcuts" and "collection_provider". Data: explore/shortcuts.json. Types:
#   zip     a zip line between two high points; rigged for good the first time you reach the top, then F rides it down
#   rope    a rope off a high rail; F at the top drops it once, then F at the bottom climbs straight up (and back down)
#   gate    a new plank footbridge whose gate is padlocked on one end; it opens from the other (far) end
#   repair  a broken footbridge a resident mends after a friendship level (SOCIAL: call_group("shortcuts", "open", id))
#   dock    a BCycle Express kiosk beside two real BCycle stations; check in at both, then ride between them
# Nothing here closes an existing route: every bridge, cable and kiosk is new geometry or a new link.
# State: save.shortcuts {open: [ids], docks: [dock names checked in]}. Group API: open(id), is_open(id),
# map_markers(), collection_sections(), entries().
const DATA := "res://explore/shortcuts.json"
const GLINT = preload("res://explore/glint.gd")
const FP = preload("res://events/festival_props.gd")
const BUILD_R := 420.0        # m from the shortcut (its segment) at which it is built
const FREE_R := 560.0
const USE_R := 2.6            # F prompt radius at an anchor / kiosk
const ZIP_HANG := 1.95        # rider origin below the cable while riding
const ZIP_POST := 3.4         # cable height over the top anchor (and over the bottom, where you let go)
const ZIP_MAX := 21.0         # m/s top speed on a zip line
const ROPE_V := 3.2           # m/s climbing (and 6 sliding down)
const DECK_W := 2.2

var sec: Node
var main: Node
var data: Dictionary = {}
var defs: Dictionary = {}     # id -> def
var order: Array = []
var built: Dictionary = {}    # id -> Node3D
var prompt := ""
var _act := Callable()
var ride: Dictionary = {}     # the zip / rope traversal in progress
var _tick := 0.0
var _pts: Dictionary = {}     # resolved anchor cache "id:key" -> Vector3
var _docks: Dictionary = {}   # BCycle station name -> Vector2
var _mat_t := 0.0             # seconds standing still on a zip launch mat
var _unpark := false

func _ready():
	name = "Shortcuts"
	add_to_group("shortcuts")
	add_to_group("collection_provider")
	if main == null and sec: main = sec.main
	data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	for d in data.shortcuts:
		defs[d.id] = d
		order.append(d.id)
	var pl = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json")) if FileAccess.file_exists("res://data/places.json") else null
	var w := main.get_node_or_null("World") if main else null
	if pl is Dictionary:
		var bs: Array = pl.get("bcycle", [])
		for i in bs.size():
			var b: Dictionary = bs[i]
			var dock: Node3D = w.get_node_or_null("bcycle_%d" % i) if w else null
			_docks[str(b.name)] = Vector2(dock.position.x, dock.position.z) if dock else Vector2(float(b.xz[0]), float(b.xz[1]))

# --- state ----------------------------------------------------------------------------------------------

func st() -> Dictionary:
	return sec.st() if sec else main.save

func state() -> Dictionary:
	var s := st()
	if not s.get("shortcuts") is Dictionary: s.shortcuts = {}
	var g: Dictionary = s.shortcuts
	for k in ["open", "docks"]:
		if not g.get(k) is Array: g[k] = []
	return g

func _commit(text := ""):
	if sec: sec.commit(st(), text)

func is_open(id: String) -> bool:
	return id in state().open

# Open a shortcut for good (idempotent). SOCIAL calls this for the repaired footbridge after a friendship level:
# get_tree().call_group("shortcuts", "open", "bridge_cleveland_park").
func open(id: String, quiet := false) -> bool:
	if not defs.has(id) or is_open(id): return false
	state().open.append(id)
	_commit("Shortcut open: %s" % defs[id].name)
	if is_instance_valid(built.get(id)):
		built[id].queue_free()
		built.erase(id)
	if not quiet:
		var d: Dictionary = defs[id]
		var line: String = {"zip": "Rigged for good. F at the top to ride it.", "rope": "It stays tied. F at the bottom to climb.",
			"gate": "Unlocked for good: a quicker way across the Reedy.", "repair": "Mended for good: a quicker way across the Reedy.",
			"dock": "Both stations checked in. F at either kiosk to ride."}.get(d.type, "")
		if sec: sec.toast("Shortcut open", d.name, line, 4.5)
		var au := get_node_or_null("/root/Audio")
		if au and au.has_method("play_event"): au.play_event("park_discovered", null, -4.0, 1.1)
	return true

func open_count() -> int:
	return state().open.filter(func(x): return defs.has(x)).size()

# --- geometry -------------------------------------------------------------------------------------------

func _space() -> PhysicsDirectSpaceState3D:
	return get_world_3d().direct_space_state

func _ray_down(from: Vector3, len_m: float, exclude := []) -> Dictionary:
	if not from.is_finite(): return {}  # main.ground() can return NaN over a deck that is still streaming
	var rq := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * len_m)
	rq.exclude = exclude
	return preload("res://world/ground_ray.gd").intersect(_space(), rq)  # b36: skips the Terrain3D body over the gorge hole (NaN normalize warnings)

# [x, y|"ground"|"top", z] -> world point; "top" is the first collider from 60 m above (a bridge deck) once streamed.
func pt(id: String, key: String) -> Vector3:
	var ck := id + ":" + key
	if _pts.has(ck): return _pts[ck]
	var d: Dictionary = defs[id]
	var out := Vector3.INF
	if key == "bottom" and d.type == "rope" and not d.has("bottom"):  # straight down from the rail to the first surface under the deck
		var top := pt(id, "top")
		if not top.is_finite(): return top
		var me = main.me()
		var hit := _ray_down(top + Vector3.DOWN * 0.9, 80.0, [me.get_rid()] if me else [])
		if hit.is_empty(): return Vector3.INF
		out = hit.position
	elif key == "rail":  # the deck edge on the way from the top spot toward the bottom (where the rope is tied)
		var top := pt(id, "top")
		var bot := pt(id, "bottom")
		if not top.is_finite() or not bot.is_finite(): return Vector3.INF
		var f := Vector3(bot.x - top.x, 0, bot.z - top.z)
		var me = main.me()
		out = top
		for i in int(f.length() / 0.1):
			var q := top + f.normalized() * (i * 0.1)
			var hit := _ray_down(q + Vector3.UP * 0.5, 1.0, [me.get_rid()] if me else [])
			if hit.is_empty() or absf(hit.position.y - top.y) > 0.4: break
			out = Vector3(q.x, hit.position.y, q.z)
	elif key in ["kiosk_a", "kiosk_b"]:
		out = kiosk(id, 0 if key == "kiosk_a" else 1)
		if not out.is_finite(): return out
	else:
		var a: Array = d[key]
		var q := Vector2(float(a[0]), float(a[2]))
		if a[1] is String and a[1] == "top":
			var g: Vector3 = main.ground(q)
			if not is_finite(g.y):
				var w := main.get_node_or_null("World")
				g.y = w.terrain.height(q.x, q.y) if w and w.terrain else 0.0
			var me = main.me()
			var hit := _ray_down(Vector3(q.x, g.y + 60.0, q.y), 62.0, [me.get_rid()] if me else [])
			if hit.is_empty() or hit.position.y < g.y + 1.0: return Vector3.INF  # deck not streamed yet
			out = hit.position
		elif a[1] is String:
			out = main.ground(q)
		else:
			out = Vector3(q.x, float(a[1]), q.y)
	_pts[ck] = out
	return out

func cable(id: String) -> Array:  # [A, B, sag]: the zip cable from over the top anchor to over the bottom
	var a := pt(id, "top") + Vector3.UP * top_post(id)
	var b := pt(id, "bottom") + Vector3.UP * ZIP_POST
	return [a, b, clampf(a.distance_to(b) * 0.012, 0.4, 14.0)]

func top_post(id: String) -> float:  # a long zip off a rounded summit starts from a taller mast (you are hoisted up)
	return float(defs[id].get("top_post_m", ZIP_POST))

static func cable_at(c: Array, u: float) -> Vector3:
	return (c[0] as Vector3).lerp(c[1], u) + Vector3.DOWN * float(c[2]) * 4.0 * u * (1.0 - u)

# BCycle Express kiosk beside a real placed station: outside the station's e-bike rental radius (6 m + USE_R)
# and other F-prompt zones, on open, dry, level ground clear of carriageways, buildings, trees and tile colliders.
func kiosk(id: String, i: int) -> Vector3:
	var nm: String = defs[id].docks[i]
	if not _docks.has(nm): return Vector3.INF
	var c: Vector2 = _docks[nm]
	var w := main.get_node_or_null("World")
	var sp: Dictionary = main.content.story_places if main.get("content") and main.content else {}
	var g0: float = main.ground(c).y
	for pass_idx in 2:
		var strict: bool = pass_idx == 0
		var max_dy := 1.2 if strict else 1.8
		var radii := [8.8, 9.6, 10.8, 12.0, 14.0] if strict else [8.8, 9.6, 10.8, 12.0, 14.0, 16.0]
		for r in radii:
			for k in 16:
				var q: Vector2 = c + Vector2.from_angle(TAU * k / 16.0 + 0.4) * r
				var g: Vector3 = main.ground(q)
				if _kiosk_spot_ok(w, q, g, g0, max_dy, sp, strict):
					return g
	return main.ground(c + Vector2(8.8, 0))

func _kiosk_spot_ok(w: Node, q: Vector2, g: Vector3, g0: float, max_dy: float, sp: Dictionary, strict: bool) -> bool:
	if not g.is_finite() or absf(g.y - g0) > max_dy: return false
	if w and w.has_method("in_carriageway") and w.in_carriageway(q, 1.0): return false
	var ix := _ix()
	if ix and ix.get("swim") and ix.swim:
		var wt: Dictionary = ix.swim.water_at(q)
		if wt.kind != "none" and float(wt.get("depth", 0.0)) >= 0.3: return false
	for d_xz: Vector2 in _docks.values():
		if q.distance_to(d_xz) < 6.0 + USE_R: return false  # keep Express USE_R disjoint from BCycle e-bike rental (content.USE_R = 6.0)
	for row in sp.values():
		if row is Dictionary and row.get("xz") is Array and row.xz.size() >= 2 and q.distance_to(Vector2(float(row.xz[0]), float(row.xz[1]))) < 7.2:
			return false
	if main.get("content") and main.content and main.content.get("places") is Dictionary:
		for rxy in main.content.places.get("restaurants", {}).values():
			if rxy is Array and rxy.size() >= 2 and q.distance_to(Vector2(float(rxy[0]), float(rxy[1]))) < 6.0 + USE_R:
				return false
		for hxy in main.content.places.get("hammock_spots", {}).values():
			if hxy is Array and hxy.size() >= 2 and q.distance_to(Vector2(float(hxy[0]), float(hxy[1]))) < 6.5:
				return false
	var tr: float = float(main.TRAVEL_RADIUS) + USE_R if main.get("TRAVEL_RADIUS") != null else 7.6
	if main.get("lm") is Dictionary:
		for lp in main.lm.values():
			if lp is Vector3 and q.distance_to(Vector2(lp.x, lp.z)) < tr: return false
	if w and w.get("props") is Dictionary:
		for ts in w.props.get("trail_sign", []):
			if ts is Transform3D and q.distance_to(Vector2(ts.origin.x, ts.origin.z)) < tr: return false
	if w and w.get("kiosks") is Array:
		for e in w.kiosks:
			if e is Array and e.size() > 0 and e[0] is Vector3 and q.distance_to(Vector2(e[0].x, e[0].z)) < 2.5 + USE_R:
				return false
	if w and w.get("seats") is Array:
		for e in w.seats:
			if e is Array and e.size() > 0 and e[0] is Vector3 and q.distance_to(Vector2(e[0].x, e[0].z)) < 4.2:
				return false
	if main.get("content") and main.content and main.content.get("stands") is Dictionary:
		for list in main.content.stands.values():
			if not (list is Array): continue
			for s in list:
				if s is Dictionary and s.get("at") is Array and s.at.size() >= 3 and q.distance_to(Vector2(float(s.at[0]), float(s.at[2]))) < 7.2:
					return false
	if w:
		if strict and w.has_method("_free_spot") and not w._free_spot(q, false): return false
		if w.has_method("_poly_at") and w.has_method("_under_landmark"):
			for j in 8:
				var edge := q + Vector2.from_angle(TAU * j / 8.0) * 0.55
				if not w._poly_at(edge).is_empty() or (strict and w._under_landmark(edge)): return false
		if w.has_method("trees_near") and not w.trees_near(q, 1.2).is_empty(): return false
		if not _cols_clear(w, g, 0.5): return false
	return _clear(g)

# Check deferred tile colliders (world_builder._cols) so kiosks resolved before a tile streams still clear props/walls.
func _cols_clear(w: Node, at: Vector3, r := 0.5) -> bool:
	if not (w.get("_cols") is Dictionary) or not (w.get("_cols_shapes") is Array) or not w.has_method("_tkey"):
		return true
	var center := at + Vector3.UP * 1.05
	var q := Vector2(at.x, at.z)
	var lo: Vector2i = w._tkey(q - Vector2.ONE * 16.0)
	var hi: Vector2i = w._tkey(q + Vector2.ONE * 16.0)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var cols = w._cols.get(Vector2i(x, z))
			if cols == null: continue
			for i in cols.shapes.size():
				var shape = w._cols_shapes[cols.shapes[i]]
				var xf: Transform3D = w._col_transform(cols.columns, i)
				if xf.origin.distance_squared_to(center) > 400.0: continue
				var local := xf.affine_inverse() * center
				var sc := xf.basis.get_scale().abs()
				if shape is BoxShape3D:
					var box: BoxShape3D = shape
					var gap: Vector3 = (local.abs() - box.size * 0.5) * sc
					gap.y -= 0.40
					if gap.max(Vector3.ZERO).length_squared() < r * r: return false
				elif shape is CylinderShape3D:
					var cyl: CylinderShape3D = shape
					var hr: float = Vector2(local.x * sc.x, local.z * sc.z).length() - cyl.radius * maxf(sc.x, sc.z)
					var vy: float = maxf(0.0, absf(local.y) * sc.y - cyl.height * 0.5 * sc.y - 0.40)
					if maxf(0.0, hr) * maxf(0.0, hr) + vy * vy < r * r: return false
	return true

func _clear(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.7
	q.shape = cap
	q.transform = Transform3D(Basis(), at + Vector3.UP * 1.05)
	var me = main.me()
	if me: q.exclude = [me.get_rid()]
	return _space().intersect_shape(q, 1).is_empty()

func anchors(id: String) -> Array:  # world points the shortcut is used / seen from
	var d: Dictionary = defs[id]
	match d.type:
		"zip", "rope": return [pt(id, "top"), pt(id, "bottom")]
		"gate", "repair": return [pt(id, "a"), pt(id, "b")]
		"dock": return [pt(id, "kiosk_a"), pt(id, "kiosk_b")]
	return []

func _raw_xz(id: String) -> Array:  # the anchors' xz from data alone (no streaming needed): distance tests
	var d: Dictionary = defs[id]
	var out := []
	for k in ["top", "bottom", "a", "b"]:
		if d.has(k): out.append(Vector2(float(d[k][0]), float(d[k][2])))
	if d.type == "rope" and out.size() < 2: out.append(out[0])
	if d.type == "dock":
		for nm in d.docks:
			if _docks.has(nm): out.append(_docks[nm])
	return out

func _dist(id: String, here: Vector2) -> float:
	var xs := _raw_xz(id)
	if xs.size() < 2: return INF
	return here.distance_to(Geometry2D.get_closest_point_to_segment(here, xs[0], xs[1])) if defs[id].type != "dock" else minf(here.distance_to(xs[0]), here.distance_to(xs[1]))

# --- per frame ------------------------------------------------------------------------------------------

func _process(dt: float):
	prompt = ""
	_act = Callable()
	var p: Node3D = main.me() if main else null
	if p == null or main.get_node_or_null("World") == null: return
	if _unpark and not main.travel_pending:  # a map trip cut a ride short: teleport() restored "parked" from before it
		_unpark = false
		p.parked = false
	if not ride.is_empty(): return
	_tick -= dt
	var here := Vector2(p.global_position.x, p.global_position.z)
	if not main.travel_pending and _tick <= 0.0:
		_tick = 0.5
		_stream(here)
	if preload("res://ui/input_guard.gd").competition_active(main): return
	if sec == null or not sec.can_collect(p) or p.parked: return
	for id in order:
		if not is_instance_valid(built.get(id)): continue
		if _dist(id, here) > 40.0: continue
		_prompt_for(id, p)
		if prompt != "": break
	if prompt != "" and not (main.cutscenes and main.cutscenes.active()):
		var hp: String = main.hud_prompt
		if not preload("res://ui/hud.gd").is_prompt(hp) or not _act.is_valid():
			main.hud_prompt = hp + "\n" + prompt
			if _act.is_valid() and Input.is_action_just_pressed("use"):
				_act.call()

func offer(line: String, action := Callable()):
	if prompt != "": return
	prompt = line
	_act = action

func _stream(here: Vector2):
	for id in order:
		var d := _dist(id, here)
		if d < BUILD_R and not is_instance_valid(built.get(id)):
			var n := _build(id)
			if n:
				built[id] = n
				add_child(n)
		elif d > FREE_R and is_instance_valid(built.get(id)):
			built[id].queue_free()
			built.erase(id)
			for k in _pts.keys():
				if str(k).begins_with(id + ":"): _pts.erase(k)

func _near(p: Node3D, at: Vector3, r := USE_R, dy := 2.6) -> bool:
	return at.is_finite() and Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length() < r and absf(p.global_position.y - at.y) < dy

func _prompt_for(id: String, p: Node3D):
	var d: Dictionary = defs[id]
	var op := is_open(id)
	match d.type:
		"zip":
			var top := pt(id, "top")
			if _near(p, top, 6.0, 3.5) and not op:
				open(id)  # reaching the top once rigs it
				op = true
			if op and _near(p, top, 0.95, 1.4):
				_mat_t += get_process_delta_time() if Vector2(p.velocity.x, p.velocity.z).length() < 0.6 else -_mat_t
				offer("Stand on the zip mat to clip in · F: ride the zip line down to %s" % d.bottom_name, start_zip.bind(id))
				if _mat_t > 0.9:
					_mat_t = 0.0
					start_zip(id)
			elif op and _near(p, top, 4.0, 2.5):
				_mat_t = 0.0
				offer("Zip line to %s: step onto the mat" % d.bottom_name)
			elif not op and _near(p, pt(id, "bottom"), 4.0):
				offer("A zip line could run down here from %s." % d.top_name)
		"rope":
			var top := pt(id, "top")
			var bot := pt(id, "bottom")
			if _near(p, top):
				if op: offer("F: slide down the rope", start_rope.bind(id, false))
				else: offer("F: tie off the rope and drop it down", func(): open(id))
			elif op and _near(p, bot, USE_R, 3.0):
				offer("F: climb the rope up to %s" % d.top_name, start_rope.bind(id, true))
		"gate":
			if op: return
			var a := pt(id, "a")
			var b := pt(id, "b")
			var gate := a.lerp(b, 0.12)  # the gate leaf, near end a
			if _near(p, gate, 4.5, 3.0):  # the leaf stands 3 m onto the deck: reach it from the bank end too
				var from_far := (Vector2(p.global_position.x, p.global_position.z) - Vector2(gate.x, gate.z)).dot(Vector2(b.x - a.x, b.z - a.z)) > 0.0
				if from_far: offer("F: lift the latch and open the gate", func(): open(id))
				else: offer("Padlocked from %s. It opens from the far bank." % d.b_name)
		"repair":
			if op: return
			for k in ["a", "b"]:
				if _near(p, pt(id, k), 5.0, 3.0):
					offer("Footbridge closed for repairs. %s" % d.hint)
					return
		"dock":
			for i in 2:
				var k := pt(id, "kiosk_a" if i == 0 else "kiosk_b")
				if not _near(p, k): continue
				var nm: String = d.docks[i]
				var other: String = d.docks[1 - i]
				if op:
					offer("F: BCycle Express to %s" % other, dock_ride.bind(id, 1 - i))
				elif not nm in state().docks:
					offer("F: check in at the %s BCycle station" % nm, check_in.bind(id, i))
				else:
					offer("Checked in here. Now check in at %s." % other)
				return

func near_kiosk_action(p: Node3D) -> bool:
	if p == null or not ride.is_empty(): return false
	for id in order:
		if defs[id].type != "dock" or not is_instance_valid(built.get(id)): continue
		for i in 2:
			if _near(p, pt(id, "kiosk_a" if i == 0 else "kiosk_b")):
				return is_open(id) or not (str(defs[id].docks[i]) in state().docks)
	return false

# --- the BCycle Express ---------------------------------------------------------------------------------

func check_in(id: String, i: int):
	var d: Dictionary = defs[id]
	var g := state()
	var nm: String = d.docks[i]
	if not nm in g.docks: g.docks.append(nm)
	if d.docks.all(func(x): return x in g.docks):
		open(id)
	else:
		_commit("Checked in at %s" % nm)
		if sec: sec.toast("BCycle Express", "Checked in: %s" % nm, "Check in at %s to open the express ride." % d.docks[1 - i], 4.0)

func dock_ride(id: String, to_i: int):
	var to := pt(id, "kiosk_b" if to_i == 1 else "kiosk_a")
	if not to.is_finite(): return
	var au := get_node_or_null("/root/Audio")
	if au and au.has_method("play_event"): au.play_event("bicycle_bell", null, -6.0, 1.0)
	main.msg = "BCycle Express to %s" % defs[id].docks[to_i]
	main.teleport(to + Vector3.UP * 0.3, true)

# --- zip lines and ropes --------------------------------------------------------------------------------

func _ix() -> Node:
	return get_node_or_null("/root/Interact")

func start_zip(id: String) -> bool:
	var p: CharacterBody3D = main.me()
	if p == null or not is_open(id): return false
	var c := cable(id)
	if not (c[0] as Vector3).is_finite() or not (c[1] as Vector3).is_finite(): return false
	p.parked = true
	p.velocity = Vector3.ZERO
	ride = {"kind": "zip", "id": id, "c": c, "u": 0.0, "v": 2.0, "len": (c[0] as Vector3).distance_to(c[1]), "t": 0.0,
		"from": p.global_position, "hoist": maxf(0.5, (top_post(id) - ZIP_HANG) * 0.35)}
	main.msg = "Wheee! Jump lets go early."
	return true

func start_rope(id: String, up: bool) -> bool:
	var p: CharacterBody3D = main.me()
	if p == null or not is_open(id): return false
	var top := pt(id, "top")
	var bot := pt(id, "bottom")
	if not top.is_finite() or not bot.is_finite(): return false
	p.parked = true
	p.velocity = Vector3.ZERO
	ride = {"kind": "rope", "id": id, "a": bot if up else top, "b": top if up else bot, "u": 0.0, "up": up, "t": 0.0}
	return true

func _physics_process(dt: float):
	if ride.is_empty(): return
	var p: CharacterBody3D = main.me()
	if p == null:
		ride = {}
		return
	if preload("res://ui/input_guard.gd").competition_active(main) or main.travel_pending or main.cutscenes and main.cutscenes.active():  # map travel or a scene takes over
		ride = {}
		p.hold_clip = ""
		p.parked = false
		_unpark = true
		return
	ride.t = float(ride.t) + dt
	var ix := _ix()
	if ride.kind == "zip" and float(ride.t) < float(ride.hoist):  # clip in: the pulley hoists you up to the cable
		var c0: Array = ride.c
		var k := smoothstep(0.0, 1.0, float(ride.t) / float(ride.hoist))
		p.global_position = (ride.from as Vector3).lerp(cable_at(c0, 0.0) + Vector3.DOWN * ZIP_HANG, k)
		p.velocity = Vector3.ZERO
		if ix: p.hold_clip = ix.clip("glide", "fly")
		p._follow_cam(dt, Vector3(0, 4.5, 11.0))
	elif ride.kind == "zip":
		var c: Array = ride.c
		var L: float = ride.len
		var a: Vector3 = cable_at(c, float(ride.u))
		var b: Vector3 = cable_at(c, minf(float(ride.u) + 0.01, 1.0))
		var slope := clampf((a.y - b.y) / maxf(Vector2(b.x - a.x, b.z - a.z).length(), 0.01), -1.0, 1.5)
		var left := (1.0 - float(ride.u)) * L
		var top_v := clampf(L / 70.0, ZIP_MAX, 36.0)  # a long mountain cable runs faster
		var vmax := minf(top_v, 4.0 + left * 0.9)  # brake into the landing
		ride.v = clampf(float(ride.v) + (9.8 * slope * 0.9 + 1.2) * dt, minf(7.0, vmax), vmax)
		ride.u = minf(1.0, float(ride.u) + float(ride.v) * dt / maxf(L, 1.0))
		var at := cable_at(c, float(ride.u))
		var dir := ((c[1] as Vector3) - (c[0] as Vector3))
		dir.y = 0.0
		dir = dir.normalized()
		p.global_position = at + Vector3.DOWN * ZIP_HANG
		p.rotation.y = atan2(-dir.x, -dir.z)
		p.velocity = dir * float(ride.v)
		p.speed = float(ride.v)
		if ix: p.hold_clip = ix.clip("glide", "fly")
		p._follow_cam(dt, Vector3(0, 4.5, 11.0))
		var early: bool = ride.t > 0.8 and Input.is_action_just_pressed("jump")
		if float(ride.u) >= 1.0 or early:
			_end_ride(p, pt(ride.id, "bottom") if not early else Vector3.INF)
	else:
		var a: Vector3 = ride.a
		var b: Vector3 = ride.b
		var path := rope_path(ride.id, ride.up)
		var L := maxf(path[0].distance_to(path[1]) + path[1].distance_to(path[2]), 0.5)
		ride.u = minf(1.0, float(ride.u) + (ROPE_V if ride.up else ROPE_V * 1.9) * dt / L)
		var s := float(ride.u) * L
		var l0: float = path[0].distance_to(path[1])
		p.global_position = path[0].lerp(path[1], s / maxf(l0, 0.01)) if s < l0 else path[1].lerp(path[2], (s - l0) / maxf(L - l0, 0.01))
		p.velocity = Vector3.ZERO
		p.speed = 0.0
		if ix: p.hold_clip = ix.clip("climb", ix.clip("climb_out", "idle"))
		p._follow_cam(dt, Vector3(0, 2.5, 7.0))
		if float(ride.u) >= 1.0:
			_end_ride(p, b)

# bottom -> straight up beside the rail (over the bottom spot, to deck height) -> over onto the deck; reversed going down
func rope_path(id: String, up: bool) -> Array:
	var top := pt(id, "top")
	var bot := pt(id, "bottom")
	var mid := pt(id, "rail") + Vector3.UP * 0.35
	return [bot, mid, top] if up else [top, mid, bot]

func _end_ride(p: CharacterBody3D, at: Vector3):
	var kind: String = ride.get("kind", "")
	ride = {}
	if kind == "zip" and at.is_finite():  # land on the ground streamed in now (the anchor may have resolved before it was)
		var g: Vector3 = main.ground(Vector2(at.x, at.z))
		if is_finite(g.y): at = g
	if at.is_finite(): p.global_position = at + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO if at.is_finite() else Vector3.DOWN
	p.speed = 0.0
	p.hold_clip = ""
	p.parked = false
	if kind == "zip": main.msg = "Nice landing!"

func riding() -> bool:
	return not ride.is_empty()

# --- the look: cheap vertex-coloured meshes, a few box colliders ------------------------------------------

static var _mat: StandardMaterial3D
static func mat() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.85
	return _mat

func _mesh_node(st: SurfaceTool, nm: String, range_end := 700.0) -> MeshInstance3D:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = st.commit()
	mi.material_override = mat()
	mi.visibility_range_end = range_end
	return mi

static func _seg(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color, facets := 6):
	FP._cylinder(st, (a + b) * 0.5, r, a.distance_to(b), b - a, col, facets)

func _sign(parent: Node3D, text: String, at: Vector3, col := Color("f4e7c4"), size := 34):
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.006
	l.outline_size = 8
	l.outline_modulate = Color("2d3a33")
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = at
	l.visibility_range_end = 45.0
	parent.add_child(l)

func _box_body(parent: Node3D, nm: String, xf: Transform3D, size: Vector3):
	var body := StaticBody3D.new()
	body.name = nm
	body.transform = xf
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	parent.add_child(body)

func _build(id: String) -> Node3D:
	var d: Dictionary = defs[id]
	for a in anchors(id):
		if not (a as Vector3).is_finite(): return null  # not streamed yet: try again next tick
	var n := Node3D.new()
	n.name = "Shortcut_" + id
	match d.type:
		"zip": _build_zip(n, id)
		"rope": _build_rope(n, id)
		"gate", "repair": _build_bridge(n, id)
		"dock": _build_dock(n, id)
	return n

const WOOD := Color("7a5a3c")
const WOOD_D := Color("5b4330")
const STEEL := Color("9aa3a6")
const ROPE := Color("c9b48a")
const GREEN := Color("3f6b4a")

func _post(st: SurfaceTool, base: Vector3, h: float, toward: Vector3):
	_seg(st, base, base + Vector3.UP * (h + 0.3), 0.14, WOOD_D, 8)
	var f := toward - base
	f.y = 0.0
	f = f.normalized()
	var side := f.cross(Vector3.UP).normalized()
	_seg(st, base + Vector3.UP * h - side * 0.5, base + Vector3.UP * h + side * 0.5, 0.06, WOOD, 6)  # crossbar
	_seg(st, base + Vector3.UP * h, base + Vector3.UP * h + f * 0.5, 0.05, STEEL, 6)  # cable clamp
	FP._box(st, base + Vector3.UP * 0.06, Vector3(0.7, 0.12, 0.7), Color("8b8f86"))  # footing

func _build_zip(n: Node3D, id: String):
	var top := pt(id, "top")
	var bot := pt(id, "bottom")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_post(st, top - (bot - top).normalized() * 0.9 * Vector3(1, 0, 1), top_post(id), bot)
	var mat_c := Color("d9a441")  # the launch mat
	FP._box(st, top + Vector3(0, 0.03, 0), Vector3(1.5, 0.06, 1.5), Color("3e5a46"))
	FP._box(st, top + Vector3(0, 0.065, 0), Vector3(1.2, 0.02, 1.2), mat_c)
	_post(st, bot + (bot - top).normalized() * 0.9 * Vector3(1, 0, 1), ZIP_POST, top)
	if is_open(id):
		var c := cable(id)
		var segs := clampi(int((c[0] as Vector3).distance_to(c[1]) / 12.0), 8, 160)
		for i in segs:
			_seg(st, cable_at(c, float(i) / segs), cable_at(c, float(i + 1) / segs), 0.035, Color("4a4f52"), 4)
		# the trolley (pulley + bar) parked at the top
		var a := cable_at(c, 0.02)
		FP._box(st, a + Vector3.DOWN * 0.18, Vector3(0.22, 0.26, 0.4), Color("c0472f"))
		_seg(st, a + Vector3.DOWN * 0.3, a + Vector3.DOWN * 1.1, 0.025, STEEL, 4)
	else:
		for k in 3:  # a coil of cable waiting at the top post
			var y := 0.4 + k * 0.09
			for i in 10:
				var u0 := TAU * i / 10.0
				var u1 := TAU * (i + 1) / 10.0
				_seg(st, top + Vector3(cos(u0) * 0.45, y, sin(u0) * 0.45), top + Vector3(cos(u1) * 0.45, y, sin(u1) * 0.45), 0.035, Color("4a4f52"), 4)
	n.add_child(_mesh_node(st, "ZipMesh", 2500.0 if is_open(id) else 400.0))
	_sign(n, "ZIP LINE\n%s" % ("to " + defs[id].bottom_name if is_open(id) else "rig it from the top"), top + Vector3.UP * 2.6)
	if not is_open(id): _sign(n, "ZIP LINE\nstarts at %s" % defs[id].top_name, bot + Vector3.UP * 2.6)

func _build_rope(n: Node3D, id: String):
	var top := pt(id, "top")
	var bot := pt(id, "bottom")
	var rail := pt(id, "rail")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	FP._box(st, rail + Vector3(0, 0.55, 0), Vector3(0.16, 1.1, 0.16), WOOD_D)  # a tie-off post on the rail
	if is_open(id):
		var hang := rail + Vector3.UP * 0.95
		_seg(st, hang, bot + Vector3.UP * 0.05, 0.05, ROPE, 6)
		var knots := int(hang.distance_to(bot) / 0.9)
		for k in knots:  # a knot every 90 cm
			var at := hang.lerp(bot, float(k + 1) / (knots + 1))
			FP._box(st, at, Vector3(0.13, 0.1, 0.13), ROPE.darkened(0.15))
		FP._box(st, bot + Vector3.UP * 0.04, Vector3(0.5, 0.08, 0.5), ROPE.darkened(0.3))  # the slack coil
	else:
		var toward := (top - rail)
		toward.y = 0.0
		var c := rail + toward.normalized() * 0.6
		for k in 3:
			for i in 10:
				var u0 := TAU * i / 10.0
				var u1 := TAU * (i + 1) / 10.0
				var y := 0.08 + k * 0.08
				_seg(st, c + Vector3(cos(u0) * 0.35, y, sin(u0) * 0.35), c + Vector3(cos(u1) * 0.35, y, sin(u1) * 0.35), 0.04, ROPE, 4)
	n.add_child(_mesh_node(st, "RopeMesh", 500.0))
	if is_open(id): _sign(n, "ROPE\nup to %s" % defs[id].top_name, bot + Vector3.UP * 2.4)

# A plank footbridge from a to b: one sloped box collider for the deck, two low rail colliders, and for a locked gate
# one leaf collider across the deck near end a. A broken (repair) bridge keeps only the two end stubs.
func _build_bridge(n: Node3D, id: String):
	var d: Dictionary = defs[id]
	var a := pt(id, "a")
	var b := pt(id, "b")
	var op := is_open(id)
	var broken: bool = d.type == "repair" and not op
	var locked: bool = d.type == "gate" and not op
	var L := a.distance_to(b)
	var f := (b - a).normalized()
	var side := f.cross(Vector3.UP).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arch := clampf(L * 0.04, 0.3, 1.2)
	# The Cleveland Park shortcut joins pavement on both banks. Meet the
	# riding surface with the top of the plank and leave room to turn off
	# the trail without clipping a post. The gate in the meadow sits higher.
	var flush: bool = d.get("flush_ends", false)
	var base := -0.04 if flush else 0.12
	var inset := 0.8 / L if flush else 0.0
	var deck_at := func(u: float) -> Vector3: return a.lerp(b, u) + Vector3.UP * (base + arch * 4.0 * u * (1.0 - u))
	var planks := int(L / 0.32)
	for i in planks:
		var u := (i + 0.5) / planks
		if broken and u > 0.22 and u < 0.78 and i % 3 != 0: continue
		if broken and u > 0.3 and u < 0.7: continue
		var c: Vector3 = deck_at.call(u)
		var xf := Transform3D(Basis(side, Vector3.UP, -f).orthonormalized(), c)
		var col := WOOD if i % 2 == 0 else WOOD.lightened(0.06)
		var pts := [Vector3(-DECK_W * 0.5, -0.05, -0.14), Vector3(DECK_W * 0.5, -0.05, -0.14), Vector3(DECK_W * 0.5, -0.05, 0.14), Vector3(-DECK_W * 0.5, -0.05, 0.14),
			Vector3(-DECK_W * 0.5, 0.05, -0.14), Vector3(DECK_W * 0.5, 0.05, -0.14), Vector3(DECK_W * 0.5, 0.05, 0.14), Vector3(-DECK_W * 0.5, 0.05, 0.14)]
		for k in pts.size(): pts[k] = xf * pts[k]
		for face in [[0,1,5,4], [1,2,6,5], [2,3,7,6], [3,0,4,7], [4,5,6,7], [3,2,1,0]]:
			FP._quad(st, pts[face[0]], pts[face[1]], pts[face[2]], pts[face[3]], col)
	# stringers, posts and rails
	var segs := 10
	for s in [-1.0, 1.0]:
		for i in segs:
			var u0 := float(i) / segs
			var u1 := float(i + 1) / segs
			if broken and u1 > 0.3 and u0 < 0.7: continue
			var p0: Vector3 = deck_at.call(u0) + side * s * (DECK_W * 0.5)
			var p1: Vector3 = deck_at.call(u1) + side * s * (DECK_W * 0.5)
			_seg(st, p0 + Vector3.DOWN * 0.12, p1 + Vector3.DOWN * 0.12, 0.09, WOOD_D, 4)
			if i == 0: p0 = deck_at.call(inset) + side * s * (DECK_W * 0.5)
			if i == segs - 1: p1 = deck_at.call(1.0 - inset) + side * s * (DECK_W * 0.5)
			_seg(st, p0 + Vector3.UP * 1.0, p1 + Vector3.UP * 1.0, 0.045, WOOD, 4)
			_seg(st, p0, p0 + Vector3.UP * 1.05, 0.05, WOOD_D, 4)
		var pe: Vector3 = deck_at.call(1.0 - inset) + side * s * (DECK_W * 0.5)
		if not broken: _seg(st, pe, pe + Vector3.UP * 1.05, 0.05, WOOD_D, 4)
	if locked:  # the gate leaf, padlocked, near end a
		var g: Vector3 = deck_at.call(0.12)
		for k in 7:
			var x := -DECK_W * 0.5 + (k + 0.5) * DECK_W / 7.0
			_seg(st, g + side * x, g + side * x + Vector3.UP * 1.35, 0.04, GREEN, 4)
		_seg(st, g - side * DECK_W * 0.5 + Vector3.UP * 0.3, g + side * DECK_W * 0.5 + Vector3.UP * 0.3, 0.035, GREEN, 4)
		_seg(st, g - side * DECK_W * 0.5 + Vector3.UP * 1.2, g + side * DECK_W * 0.5 + Vector3.UP * 1.2, 0.035, GREEN, 4)
		FP._box(st, g + Vector3.UP * 0.75 + f * 0.05, Vector3(0.14, 0.18, 0.08), Color("c9a24a"))  # padlock
	if broken:
		_sign(n, "FOOTBRIDGE CLOSED\nfor repairs", a.lerp(b, 0.2) + Vector3.UP * 2.2)
		_sign(n, "FOOTBRIDGE CLOSED\nfor repairs", a.lerp(b, 0.8) + Vector3.UP * 2.2)
	n.add_child(_mesh_node(st, "BridgeMesh", 500.0))
	# colliders: the deck as short sloped boxes along the arch (walkable), rails, the gate
	var cn := 8
	for i in cn:
		var u0 := float(i) / cn
		var u1 := float(i + 1) / cn
		if broken and u1 > 0.3 and u0 < 0.7: continue
		var p0: Vector3 = deck_at.call(u0)
		var p1: Vector3 = deck_at.call(u1)
		var ff := (p1 - p0).normalized()
		var up := ff.cross(side).normalized() * -1.0
		if up.y < 0.0: up = -up
		var xf := Transform3D(Basis(side, up, -ff).orthonormalized(), (p0 + p1) * 0.5 + up * -0.04)
		_box_body(n, "deck_%d" % i, xf, Vector3(DECK_W, 0.16, p0.distance_to(p1) + 0.06))
		if i == 0: p0 = deck_at.call(inset)
		if i == cn - 1: p1 = deck_at.call(1.0 - inset)
		var rail_center := (p0 + p1) * 0.5 + up * 0.51
		for s in [-1.0, 1.0]:
			_box_body(n, "rail_%d" % i, Transform3D(xf.basis, rail_center + side * s * (DECK_W * 0.5 + 0.05)), Vector3(0.1, 1.05, p0.distance_to(p1)))
	if locked:
		var g: Vector3 = deck_at.call(0.12)
		_box_body(n, "gate_leaf", Transform3D(Basis(side, Vector3.UP, -f).orthonormalized(), g + Vector3.UP * 0.75), Vector3(DECK_W + 0.2, 1.5, 0.12))

func _build_dock(n: Node3D, id: String):
	var d: Dictionary = defs[id]
	for i in 2:
		var k := pt(id, "kiosk_a" if i == 0 else "kiosk_b")
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		FP._box(st, k + Vector3(0, 1.1, 0), Vector3(0.18, 2.2, 0.18), Color("39434a"))
		FP._box(st, k + Vector3(0, 1.75, 0), Vector3(0.9, 0.9, 0.12), Color("2e86c1"))
		FP._box(st, k + Vector3(0, 1.75, 0.07), Vector3(0.7, 0.7, 0.02), Color("e9f2f8"))
		FP._box(st, k + Vector3(0, 0.05, 0), Vector3(0.6, 0.1, 0.6), Color("8b8f86"))
		n.add_child(_mesh_node(st, "Kiosk_%d" % i, 300.0))
		var nm: String = d.docks[i]
		var other: String = d.docks[1 - i]
		_sign(n, "BCYCLE EXPRESS\n%s" % ("to " + other if is_open(id) else "check in here"), k + Vector3.UP * 2.7, Color("d9ecf7"))
		if not nm in _docks: continue

# --- map + collection -----------------------------------------------------------------------------------

# secrets-style markers (explore/secrets.gd merges these into its map_markers(), so the map overlay draws them):
# open shortcuts, and the locked ones you have seen (built near you once).
func map_markers() -> Array:
	var out := []
	for id in order:
		var d: Dictionary = defs[id]
		var xs := _raw_xz(id)
		if xs.is_empty(): continue
		var at := Vector3(xs[0].x, main.ground(xs[0]).y if main else 0.0, xs[0].y)
		var op := is_open(id)
		out.append({"pos": at, "kind": "shortcut_" + str(d.type), "label": ("Shortcut: " if op else "Shortcut (locked): ") + str(d.name), "id": id,
			"open": op, "glyph": ">" if op else "?"})
	return out

# FIXES hook: the ground track of every zip cable, for a tree-free corridor ([a, b, half width] in world xz). A real
# zip line runs down a cleared lane; without it the rider passes through canopies (Paris Mountain, Honor Tower).
func tree_clearings() -> Array:
	var out := []
	for id in order:
		var d: Dictionary = defs[id]
		if d.type != "zip": continue
		out.append([Vector2(float(d.top[0]), float(d.top[2])), Vector2(float(d.bottom[0]), float(d.bottom[2])), 5.0])
	return out

func entries() -> Array:
	var out := []
	for id in order:
		var d: Dictionary = defs[id]
		out.append({"id": id, "type": d.type, "name": d.name, "place": d.place, "hint": d.hint, "open": is_open(id)})
	return out

# FIXES renders every "collection_provider" as a tab / section: [{title, rows: [{label, value, done}]}]
func collection_sections() -> Array:
	var rows := []
	for e in entries():
		rows.append({"label": e.name, "value": ("Open: " + str(defs[e.id].line)) if e.open else str(e.hint), "done": e.open})
	return [{"title": "Shortcuts  %d / %d" % [open_count(), order.size()], "rows": rows}]
