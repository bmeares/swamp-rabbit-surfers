extends Node
# At home with one button: sit, lie down, play the piano, pet the cat, look at the postcards. Every rider in the room can,
# player 2 with the own controller. The places come from the pieces she has put up (survey); nothing of this is saved.
# home/home.gd asks for the words and passes her button on; the door, the catalog and the decorating stay there.
const POSES = preload("res://home/poses.gd")
const SOUNDS = preload("res://home/sounds.gd")
const FACE = preload("res://home/face.gd")
const RISING = preload("res://home/rising.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const ROOM = preload("res://home/room.gd")
const COVERS := [preload("res://home/furniture/bed_cover_left.res"), preload("res://home/furniture/bed_cover_right.res")]
const REACH := .80                       # m between her and the edge of a piece
const SIT_SECS := .45
const UP_SECS := .32
const OUT_OF_BED := .62

# The seats of each piece, in metres in the piece's own frame. Everybody looks out of the front of the piece (+Z).
const SEATS := {
	"armchair": {"places": [Vector3(.06, 0, .08)], "sound": "cushion"},
	"loveseat": {"places": [Vector3(-.45, 0, .06), Vector3(.45, 0, .06)], "sound": "cushion"},
	"sofa": {"places": [Vector3(.02, 0, .06), Vector3(-.55, 0, .06), Vector3(.58, 0, .06)], "sound": "cushion"},
	"dining_chair": {"places": [Vector3(0, 0, .02)], "sound": "chair"},
	"porch_rocker": {"places": [Vector3(0, .05, .03)], "sound": "chair"},
	"bean_bag": {"places": [Vector3(0, 0, .02)], "sound": "cushion", "clip": "lounge"},
	"egg_chair": {"places": [Vector3(0, .05, .20)], "sound": "chair"},
	"bed": {"kind": "bed", "places": [Vector3(.42, .45, -.25), Vector3(-.42, .45, -.25)], "sound": "quilt", "clip": "bed"},
	"piano": {"kind": "piano", "places": [Vector3(0, 0, .61)], "sound": "chair", "clip": "rest_keys"},
	"record_console": {"kind": "records"},
	"walt_tomato": {"kind": "tomato"},
	"trail_vase": {"kind": "vase"},
	"cat_bed": {"kind": "cat"},
}
const WORDS := {"seat": "F: Sit down", "bed": "F: Lie down", "piano": "F: Play the piano", "records": "F: Choose a record", "cat": "F: Pet the cat",
	"board": "F: Look at your postcards", "table": "F: Put the flowers in a vase", "tomato": "F: Pick a garden tomato", "vase": "F: Arrange your bouquet"}
const STAYING := {"seat": "F: Stand up", "bed": "F: Sleep until morning", "cat": "F: Let the cat sleep", "board": "F: Step back"}
# Little tunes to begin with: [note, second].
const TUNES := [
	[[0, 0.0], [2, .30], [4, .60], [3, 1.05], [2, 1.35], [4, 1.65], [5, 2.10], [0, 2.10]],
	[[5, 0.0], [4, .32], [3, .64], [2, .96], [3, 1.44], [4, 1.76], [3, 2.24], [0, 2.24]],
	[[2, 0.0], [2, .28], [3, .56], [4, .84], [6, 1.26], [5, 1.54], [4, 1.96], [2, 2.24], [0, 2.24]],
]

var home: Node
var spots: Array = []                    # what can be used: {kind, id, node, middle, into, half, places, ...}
var boxes: Array = []                    # [AABB, uid]: what may stand between her and the camera
var staying := {}                        # rider instance id -> {p, spot, place, phase, t, from, to, clip, words}
var _near := {}
var _near_at := Vector3.INF
var _near_way := 0.0
var _guest_t := 0.0
var _tune := 0

func _ready():
	name = "AtHome"
	process_priority = 1                 # after the riders have moved

# --- the room as it stands now -------------------------------------------------------------------------------------------
func invalidate_prompt():
	_near_at = Vector3.INF

func survey():
	spots.clear()
	boxes.clear()
	_near_at = Vector3.INF
	for r in home.state().placed:
		var node: Node3D = home.nodes.get(int(r.uid))
		var it: Dictionary = home.items.get(str(r.id), {})
		if node == null or it.is_empty() or int(r.get("wall", -1)) >= 0: continue
		var half := Vector2(float(it.w), float(it.d)) * ROOM.CELL * .5
		if str(it.place) == "floor" or (str(it.place) == "small" and int(r.get("on", -1)) == -1 and float(it.h) > .3):
			var foot := Vector2(home.footprint(it, int(r.rot))) * ROOM.CELL
			boxes.append([AABB(node.position - Vector3(foot.x * .5, 0, foot.y * .5), Vector3(foot.x, float(it.h), foot.y)), int(r.uid)])
		var seat: Dictionary = SEATS.get(str(r.id), {})
		if seat.is_empty(): continue
		_spot(str(seat.get("kind", "seat")), node, half, {"id": str(r.id), "uid": int(r.uid), "seat": seat})
	boxes.append([AABB(Vector3(-4.5, 0, -.95), Vector3(.62, 1.4, 1.9)), 0])
	boxes.append([AABB(ROOM.CATALOG - Vector3(.46, 0, .27), Vector3(.92, .84, .54)), 0])
	_spot("board", null, Vector2(.9, .1), {"middle": Vector3(ROOM.BOARD.x, 0, 3.4)})
	for t: Dictionary in home.vases.tables(): _spot("table", null, t.half, {"middle": t.middle, "on": t.on})
	for s in staying.values():           # the room was built again under somebody: keep to the new piece
		for now in spots:
			if now.kind == s.spot.kind and int(now.get("uid", -1)) == int(s.spot.get("uid", -2)): s.spot = now

func _spot(kind: String, node: Node3D, half: Vector2, more: Dictionary):
	var s := {"kind": kind, "node": node, "half": half, "middle": node.position if node else Vector3.ZERO, "into": Transform3D.IDENTITY}
	s.merge(more, true)
	s.into = node.transform.affine_inverse() if node else Transform3D(Basis(), -s.middle)
	spots.append(s)

func has(kind: String) -> Dictionary:
	for s in spots:
		if s.kind == kind: return s
	return {}

# What her button would do here: the closest thing, and rather the one in front of her.
func nearest(p: Node3D) -> Dictionary:
	var here: Vector3 = home.room.to_local(p.global_position)
	var ahead: Vector3 = -p.global_basis.z
	var best := {}
	var least := 9.0
	for s in spots:
		if s.kind == "table" and (p != home.main.me() or not home.vases.carrying()): continue
		var q: Vector3 = s.into * here
		var gap := Vector2(maxf(absf(q.x) - s.half.x, 0.0), maxf(absf(q.z) - s.half.y, 0.0)).length()
		if gap > REACH: continue
		var way: Vector3 = s.middle - here
		way.y = 0.0
		var facing := ahead.dot(way.normalized())
		if facing < -.35 and gap > .2: continue
		var score := gap - .5 * facing - (.25 if s.kind == "table" else 0.0)
		if score < least and _free(s, p):
			least = score
			best = s
	return best

func _free(s: Dictionary, p: Node3D) -> bool:
	if s.kind == "tomato": return p == home.main.me() and not home.state().get("tomato_picked", false)
	if s.kind == "vase": return p == home.main.me() and home.can_arrange_vase()
	if s.kind in ["records", "board", "table"]: return true
	if s.kind == "cat": return not staying.values().any(func(o): return o.spot.kind == "cat" and o.spot.uid == s.uid and o.p != p)
	return _place(s, p) >= 0

func _place(s: Dictionary, p: Node3D) -> int:
	var here: Vector3 = s.into * home.room.to_local(p.global_position)
	var best := -1
	var least := 99.0
	for i in s.seat.places.size():
		if staying.values().any(func(o): return o.spot.get("uid", -1) == s.uid and o.place == i and o.p != p): continue
		var at: Vector3 = s.seat.places[i]
		var d := Vector2(at.x - here.x, at.z - here.z).length()
		if d < least:
			least = d
			best = i
	return best

# --- words and the button ------------------------------------------------------------------------------------------------
func busy(p: Node) -> bool:
	return p != null and staying.has(p.get_instance_id())

# Under the quilt and still awake.
func in_bed(p: Node) -> bool:
	var s: Dictionary = staying.get(p.get_instance_id(), {})
	return not s.is_empty() and s.phase == "on" and s.spot.kind == "bed" and s.words == STAYING.bed

func words(p: Node3D) -> String:
	var s: Dictionary = staying.get(p.get_instance_id(), {})
	if not s.is_empty(): return str(s.words) if s.phase == "on" else ""
	var way := p.global_rotation.y
	if p.global_position.distance_squared_to(_near_at) > .0016 or absf(angle_difference(way, _near_way)) > .06:
		_near_at = p.global_position
		_near_way = way
		_near = nearest(p)
	return WORDS.get(str(_near.get("kind", "")), "")

func use(p: Node3D) -> bool:
	var s: Dictionary = staying.get(p.get_instance_id(), {})
	if s.is_empty(): return begin(p, nearest(p))
	if s.phase != "on": return true
	if s.spot.kind == "bed" and s.words == STAYING.bed: home.nights.sleep()
	else: stop(p)
	return true

func begin(p: Node3D, spot: Dictionary, at_once := false) -> bool:
	if spot.is_empty() or p.parked: return false
	if spot.kind == "tomato": return p == home.main.me() and home.pick_tomato(spot)
	if spot.kind == "vase": return p == home.main.me() and home.arrange_vase(spot)
	if spot.kind == "records":
		home.open_records()
		return true
	if spot.kind == "table":
		home.vases.put(spot)
		return true
	POSES.install(p)
	var s := {"p": p, "spot": spot, "place": 0, "phase": "in", "t": 0.0, "on_t": 0.0, "clip": "", "from": p.global_transform, "to": p.global_transform,
		"words": str(STAYING.get(spot.kind, "")), "secs": SIT_SECS, "hop": .05, "let_go": false, "guest": p != home.main.me()}
	match spot.kind:
		"cat": s.to = _beside_cat(p, spot)
		"board": s.to = Transform3D(Basis(Vector3.UP, PI), p.global_position)
		_:
			s.place = _place(spot, p)
			if s.place < 0: return false
			s.to = home.room.global_transform * spot.node.transform * Transform3D(Basis(Vector3.UP, 0.0 if spot.kind == "piano" else PI), spot.seat.places[s.place])
			s.clip = str(spot.seat.get("clip", "sit"))
	if spot.kind == "cat": s.clip = "pet"
	if spot.kind == "bed":
		s.secs = .75
		s.hop = .34
		s.cover = _cover(spot, s.place)
	if s.guest and spot.kind == "bed": s.words = "F: Get up"
	staying[p.get_instance_id()] = s
	p.parked = true
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	p.hold_clip = "home/" + s.clip if s.clip != "" else ""
	if not s.guest and home.view: _lean(s)
	if at_once or spot.kind == "board": s.t = 1.0
	else: _rustle(spot, -9.0)
	_step(s, 0.0)
	return true

func _rustle(spot: Dictionary, db: float, pitch := 1.0):
	var sound := str(spot.get("seat", {}).get("sound", ""))
	if sound != "": SOUNDS.play(self, sound, db, pitch)

# On her knees a little away from the cat, on the side she comes from (or the first free one).
func _beside_cat(p: Node3D, spot: Dictionary) -> Transform3D:
	var cat: Vector3 = spot.middle
	var from: Vector3 = home.room.to_local(p.global_position) - cat
	var way := atan2(from.x, from.z)
	for turn: float in [0.0, .5, -.5, 1.0, -1.0, 1.6, -1.6, 2.4, -2.4, PI]:
		var at := cat + Vector3(sin(way + turn), 0, cos(way + turn)) * .64
		if not standing_room(at): continue
		return home.room.global_transform * Transform3D(Basis.looking_at(cat - at, Vector3.UP), at)
	return p.global_transform

func standing_room(at: Vector3, wide := .30) -> bool:
	if absf(at.x) > ROOM.RW * .5 - wide or absf(at.z) > ROOM.RD * .5 - wide: return false
	for b in boxes:
		if b[0].grow(wide - .06).has_point(at + Vector3.UP * .05): return false
	return true

# Keep the other riders' feet clear when someone arrives or furniture moves.
func set_down(p: Node3D, at: Vector3):
	var taken := []
	for other in home.main.local_riders():
		if other != p: taken.append(home.room.to_local(other.global_position))
	p.global_position = home.room.to_global(beside(at, taken))
	p.reset_indoor_motion()

func beside(at: Vector3, taken := []) -> Vector3:
	var best := ROOM.SPAWN
	var least := 99.0
	for i in ROOM.GX:
		for j in ROOM.GZ:
			var c := ROOM.cell_center(Vector2i(i, j))
			var d := Vector2(c.x - at.x, c.z - at.z).length()
			if d < least and standing_room(c, .36):
				if taken.any(func(other): return Vector2(other.x - c.x, other.z - c.z).length_squared() < .81): continue
				least = d
				best = c + Vector3.UP * .05
	return best

func stop(p: Node3D):
	var s: Dictionary = staying.get(p.get_instance_id(), {})
	if s.is_empty() or s.phase == "out": return
	_leave_kind(s)
	s.phase = "out"
	s.t = 0.0
	p.hold_clip = ""
	if s.spot.kind != "piano": _rustle(s.spot, -15.0, 1.12)
	if not s.guest and home.view: home.view.lean_back()

# Everybody up at once: she leaves, decorates or a story scene begins.
func clear():
	for s in staying.values():
		if not is_instance_valid(s.p): continue
		_leave_kind(s)
		if home._life_inside_mine(): s.p.global_transform = s.from
		_release(s)
	staying.clear()
	_near_at = Vector3.INF
	if home.view and is_instance_valid(home.view): home.view.lean_back()

func _release(s: Dictionary):
	var p: Node3D = s.p
	if is_instance_valid(s.get("cover")): s.cover.queue_free()
	p.hold_clip = ""
	p.parked = false
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()

# --- staying ------------------------------------------------------------------------------------------------------------
func _process(dt: float):
	if not home.inside or not is_instance_valid(home.room) or home.placing: return
	_guests(dt)
	for id in staying.keys():
		var s: Dictionary = staying[id]
		if not is_instance_valid(s.p): staying.erase(id)
		else: _step(s, dt)

func _step(s: Dictionary, dt: float):
	var p: Node3D = s.p
	p.parked = true
	p.velocity = Vector3.ZERO
	match s.phase:
		"in":
			s.t += dt / float(s.secs)
			var k := smoothstep(0.0, 1.0, minf(1.0, s.t))
			p.global_transform = s.from.interpolate_with(s.to, k).translated(Vector3.UP * sin(k * PI) * float(s.hop))
			if is_instance_valid(s.get("cover")): s.cover.scale.y = maxf(.02, smoothstep(.55, 1.0, k))
			if s.t < 1.0: return
			p.global_transform = s.to
			p.reset_physics_interpolation()
			s.phase = "on"
			_arrive(s)
		"on":
			s.on_t += dt
			_stay(s, dt)
			if s.on_t > .35 and _wants_up(s): stop(p)
		"out":
			s.t += dt / (OUT_OF_BED if s.spot.kind == "bed" else UP_SECS)
			var k := smoothstep(0.0, 1.0, minf(1.0, s.t))
			p.global_transform = s.to.interpolate_with(s.from, k).translated(Vector3.UP * sin(k * PI) * float(s.hop))
			if is_instance_valid(s.get("cover")): s.cover.scale.y = maxf(.02, 1.0 - k * 1.6)
			if s.t < 1.0: return
			staying.erase(p.get_instance_id())
			_release(s)
			_near_at = Vector3.INF

# The stick, A or B gets her up again. The stick has to rest once first: she may still be walking toward the chair.
func _wants_up(s: Dictionary) -> bool:
	if ControllerUI.blocks_gameplay() or get_tree().paused or home.nights.asleep: return false
	var p: Node3D = s.p
	var push := Vector2(p._iax("move_left", "move_right"), p._iax("move_forward", "move_back")).length()
	if push < .25: s.let_go = true
	return (s.let_go and push > .55) or p._ijp("gear") or p._ijp("jump")

func _arrive(s: Dictionary):
	match s.spot.kind:
		"board": s.p.visual.visible = home.view == null or home.view.company()   # she is not in her own way
		"cat":
			FACE.wear(s.p, "happy")
			var cat := _cat(s)
			if cat: cat.petted = true
			s.purr = SOUNDS.play(self, "purr", -26.0)
			if s.purr:
				s.purr.stream.loop = true
				create_tween().tween_property(s.purr, "volume_db", -8.0, 1.2)
		"piano":
			s.tune = TUNES[_tune % TUNES.size()]
			_tune += 1
			s.played = 0
			home.state().played = true   # the neighbors hear it (home/letters.gd)
			if not s.guest: _open_keys(s)

func _stay(s: Dictionary, dt: float):
	match s.spot.kind:
		"cat":
			s.heart = float(s.get("heart", .5)) - dt
			if s.heart > 0.0: return
			s.heart = .75 if s.on_t < 3.0 else 2.6
			RISING.rise(home.room, s.spot.middle + Vector3(randf_range(-.12, .12), .42, randf_range(-.06, .06)), "heart", Color("e8645a"))
		"bed":
			if is_instance_valid(s.get("cover")): s.cover.scale.y = 1.0 + .012 * sin(s.on_t * 1.35)
		"piano":
			while s.played < s.tune.size() and s.on_t - .25 >= float(s.tune[s.played][1]):
				note(s, int(s.tune[s.played][0]))
				s.played += 1
			s.ringing = float(s.get("ringing", 0.0)) - dt
			var clip := "home/play_keys" if s.ringing > 0.0 else "home/rest_keys"
			if s.p.hold_clip != clip: s.p.hold_clip = clip
			if s.guest and s.p._ijp("use") and s.on_t > .5 and s.played >= s.tune.size():
				s.tune = TUNES[_tune % TUNES.size()]
				_tune += 1
				s.played = 0
				s.on_t = .25
			elif not s.guest and not is_instance_valid(s.get("keys")): stop(s.p)

func _leave_kind(s: Dictionary):
	match s.spot.kind:
		"board": s.p.visual.visible = true
		"cat":
			FACE.wear(s.p, "")
			var cat := _cat(s)
			if cat: cat.petted = false
			var purr = s.get("purr")
			if is_instance_valid(purr):
				var quiet := create_tween()
				quiet.tween_property(purr, "volume_db", -40.0, .9)
				quiet.tween_callback(purr.queue_free)
		"piano":
			if is_instance_valid(s.get("keys")): home.main.lifestyle.close_panel()
			s.keys = null
		"bed": FACE.wear(s.p, "")

# She sits down next to the cat, wherever in the room she was (the Actions book asks for that).
func to_cat(p: Node3D):
	var spot := has("cat")
	if spot.is_empty() or busy(p) or home.view == null: return
	if home.room.to_local(p.global_position).distance_to(spot.middle) > 1.7:
		await home._fade_to(1.0, .22)
		if not home.inside or not is_instance_valid(home.room): return
		p.global_position = home.room.to_global(beside(spot.middle + Vector3(0, 0, .5)))
		begin(p, spot, true)
		await home._fade_to(0.0, .3)
	else: begin(p, spot)

func _cat(s: Dictionary) -> Node:
	return s.spot.node.get_node_or_null("Cat") if is_instance_valid(s.spot.node) else null

# --- the piano --------------------------------------------------------------------------------------------------------------
func _open_keys(s: Dictionary):
	var keys: Control = preload("res://home/piano_keys.gd").new()
	keys.player = self
	keys.stay = s
	s.keys = keys
	var life = home.main.lifestyle
	life.panel = keys
	life.layer.add_child(keys)

func note(s: Dictionary, index: int):
	SOUNDS.note(self, index)
	s.ringing = .75
	if is_instance_valid(s.get("keys")): s.keys.light(index)
	var at: Vector3 = s.spot.node.transform * Vector3(-.36 + index * .12, 1.34, .1)
	RISING.rise(home.room, at, "note", Color.from_hsv(.02 + index * .085, .62, .93))

# --- the bed ------------------------------------------------------------------------------------------------------------------
# The quilt over whoever lies there (tools/bake_bed_cover.gd made it from the bed's own quilt).
func _cover(spot: Dictionary, place: int) -> MeshInstance3D:
	var side := 1 if spot.seat.places[place].x > 0.0 else 0
	var cover := MeshInstance3D.new()
	cover.mesh = COVERS[side]
	cover.position = Vector3(.42 if side == 1 else -.42, .60, 0)
	cover.scale.y = .02
	spot.node.add_child(cover)
	return cover

# Into bed without walking there: a new morning begins.
func tuck_in(p: Node3D) -> bool:
	var bed := has("bed")
	if bed.is_empty() or busy(p): return false
	p.global_position = home.room.to_global(beside(bed.middle))   # the side with room to stand is the side she sleeps on
	if not begin(p, bed, true): return false
	var s: Dictionary = staying[p.get_instance_id()]
	s.from.basis = Basis(Vector3.UP, s.to.basis.get_euler().y)   # she gets up beside it
	return true

# --- the camera leans in -------------------------------------------------------------------------------------------------
# Angles away from where she looks, the best first. The first free sight that does not turn the room more than it must.
const SIGHTS := {
	"seat": {"up": .75, "turns": [.45, -.45, .9, -.9, 0.0, 1.4, -1.4, 2.0, -2.0], "pitch": .30, "far": 3.1},
	"bed": {"up": .30, "turns": [-.5, .5, 0.0, -.9, .9], "pitch": .58, "far": 3.3},
	"piano": {"up": .85, "turns": [2.14, -2.14, 1.75, -1.75, 2.6, -2.6], "pitch": .30, "far": 2.7},
	"cat": {"up": .42, "turns": [1.25, -1.25, .9, -.9, 1.7, -1.7, 2.3, -2.3], "pitch": .42, "far": 2.2},
}

func _lean(s: Dictionary):
	if s.spot.kind == "board":
		home.view.lean(ROOM.BOARD, PI, 0.0, 1.5, true)
		return
	var sight: Dictionary = SIGHTS[s.spot.kind]
	var pose: Transform3D = home.room.global_transform.affine_inverse() * s.to
	var at: Vector3 = pose.origin + Vector3.UP * float(sight.up)
	if s.spot.kind == "cat": at = at.lerp(s.spot.middle + Vector3.UP * .3, .5)
	var ahead := -pose.basis.z
	var facing := atan2(ahead.x, ahead.z)
	var pitch := float(sight.pitch)
	var best := [clampf(wrapf(facing, -PI, PI), -.6, .6), .62, float(sight.far)]
	var least := 99.0
	for i in sight.turns.size():
		var yaw := wrapf(facing + float(sight.turns[i]), -PI, PI)
		for near: float in [1.0, .84, .7]:
			var far := float(sight.far) * near
			var eye := at + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * far
			var cost: float = i * .11 + absf(yaw) * .42 + (1.0 - near) * 1.3
			if cost >= least or absf(eye.x) > 4.2 or eye.z < -3.2 or _hidden(at, eye, int(s.spot.get("uid", -1))): continue
			least = cost
			best = [yaw, pitch, far]
	home.view.lean(at, best[0], best[1], best[2])

func _hidden(at: Vector3, eye: Vector3, own: int) -> bool:
	for b in boxes:
		if b[1] != own and b[0].grow(.05).intersects_segment(at, eye): return true
	return false

# --- the second player ---------------------------------------------------------------------------------------------------
func _guests(dt: float):
	var coop = home.main.get("coop")
	if coop == null or coop.members.is_empty() or home._busy or home.nights.asleep or ControllerUI.blocks_gameplay(): return
	_guest_t -= dt
	var look := _guest_t <= 0.0
	if look: _guest_t = .25
	for m in coop.members:
		var r: Node3D = m.rider
		if not is_instance_valid(r) or not r.indoors or m.get("disconnected", false): continue
		var id := r.get_instance_id()
		var s: Dictionary = staying.get(id, {})
		var pressed: bool = r._ijp("use")
		if not look and not pressed: continue
		var say := ""
		if s.is_empty():
			if r.parked: continue
			# Outside recovery is suspended here. Keep a late join or a regroup in the room.
			var at: Vector3 = home.room.to_local(r.global_position)
			if absf(at.x) > ROOM.RW * .5 or absf(at.z) > ROOM.RD * .5 or absf(at.y) > 1.0:
				set_down(r, ROOM.SPAWN)
				continue
			if home.near_exit(r):
				say = "F: Step outside together"
				if pressed:
					home.leave_home()
					return
			elif home.near_catalog(r):
				say = "F: Browse the Cottage Catalog"
				if pressed:
					home.open_catalog()
					return
			else:
				var spot := nearest(r)
				if spot.is_empty() or spot.kind == "board": continue
				say = WORDS.get(spot.kind, "")
				if pressed:
					begin(r, spot)
					if spot.kind == "records": return
		elif s.phase == "on":
			if s.on_t < 3.0: say = "F: Play another tune" if s.spot.kind == "piano" else str(s.words)
			if pressed and s.spot.kind != "piano" and s.on_t > .35: stop(r)
		if say != "": coop.say_to(r, say.replace("F: ", "X: "), .5)
