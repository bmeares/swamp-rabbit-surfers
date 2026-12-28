extends Node3D
# Small finds along the Swamp Rabbit Trail. Rows of trail coins lead off the middle and back again, and flowers stand at the
# edge: she rides through, and they hop into the basket on her rack (explore/flower_basket.gd). Five bunches are a bouquet for a
# neighbor, or for the vase at home. Where they are is new every real day, what grows depends on the season, in winter it is
# camellias and holly. Nothing counts them, and whatever she leaves is still there on her way back. The meshes come out of
# tools/bake_outings.gd. save.trail_finds: {day, got, rows, stems, first}
const WAY = preload("res://explore/trail_way.gd")
const BASKET = preload("res://explore/flower_basket.gd")
const RIDE := "trail_flowers"
const GLINT = preload("res://explore/glint.gd")
const PARTY = preload("res://explore/party_pickup.gd")
const FX = preload("res://content/handwork/fx.gd")
const SOUNDS = preload("res://content/handwork/sounds.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const APART := 170.0           # m from one find to the next
const CELL := 160.0
const SEE := 128.0
const EDGE := 3.0              # m from the middle of the trail to the middle of the flowers
const COIN := 5                # Rabbit Bucks
const ROW := [0.0, 1.6, 2.35, 1.6, 0.0]      # a row of coins: m off the middle
const STEP := 4.2
const TUNE := [1.0, 1.122, 1.26, 1.498, 1.682]
const GROWS := {"spring": ["daffodil", "tulip", "pansy"], "summer": ["susan", "coneflower", "zinnia", "sunflower"],
	"fall": ["cosmos", "zinnia", "susan"], "winter": ["camellia", "holly", "camellia"]}
const PETALS := {"camellia": ["df5f86", "ecdcd6", "c42f45"], "holly": ["c8242c", "3f7a3c", "2f5a35"]}
# Her very first ride out of Unity Park (main.FREE_START): metres along it, what, on which hand, and which of the season's
# flowers. After that it is all chance.
const FIRST := [[132.0, "coins", 1, 0], [262.0, "flowers", 1, 0], [432.0, "coins", -1, 0], [655.0, "flowers", -1, 1], [775.0, "coins", 1, 0], [905.0, "flowers", 1, 2]]

var sec: Node
var main: Node
var spots: Array = []          # {id, at, way, first}
var _cells := {}
var _live := {}                # spot id -> {spot, kind, side, node, ...}
var _flying: Array = []        # blossoms on their way into the basket
var _look := 0.0
var _day := ""
var _season := ""
var _first := false            # her first day on the trail
var _unsaved := 0.0
var _coin_paint: ShaderMaterial
var _box := BoxShape3D.new()
var _spare: Node3D             # one of each, so that the first ones draw without a wait (world/pipeline_warmup.gd)

func _ready():
	name = "TrailFinds"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_box.size = Vector3(2.5, .9, 1.1)
	_coin_paint = ShaderMaterial.new()
	_coin_paint.shader = preload("res://explore/coin.gdshader")
	_spare = Node3D.new()
	_spare.visible = false
	add_child(_spare)
	_spare.add_child(_coin())
	_spare.add_child(BASKET.build(["camellia"]))
	for season in GROWS:
		for kind in GROWS[season]: _spare.add_child(_patch(kind))

func state() -> Dictionary:
	var s: Dictionary = sec.st()
	if not s.get("trail_finds") is Dictionary: s.trail_finds = {}
	var f: Dictionary = s.trail_finds
	var today: String = sec.daily_key()
	if str(f.get("day", "")) != today:
		f.day = today
		f.got = []
		f.rows = {}
	if not f.get("got") is Array: f.got = []
	if not f.get("rows") is Dictionary: f.rows = {}
	if not f.get("stems") is Array: f.stems = []
	if not f.get("first") is String: f.first = today
	return f

# --- where they are ---------------------------------------------------------------------------------------------------------
func _plan():
	var start := WAY.new()
	if start.lay(main, main.FREE_START, (main.FREE_FACING - main.FREE_START).normalized(), 960.0):
		for i in FIRST.size(): _add("start_%d" % i, start.at(FIRST[i][0]), start.heading(FIRST[i][0]), FIRST[i])
	var left := APART * .5
	var n := 0
	for li in main.wj.get("srt", []):
		var line: Array = main.wj.trail[int(li)]
		for i in range(1, line.size()):
			var a := Vector2(line[i - 1][0], line[i - 1][1])
			var b := Vector2(line[i][0], line[i][1])
			var long := a.distance_to(b)
			while left < long:
				_add("trail_%d" % n, a.lerp(b, left / long), a.direction_to(b), [])
				n += 1
				left += APART
			left -= long

func _add(id: String, at: Vector2, way: Vector2, first: Array):
	var cell := Vector2i((at / CELL).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for other: Dictionary in _cells.get(cell + Vector2i(x, y), []):
				if other.at.distance_to(at) < APART * .62: return
	var spot := {"id": id, "at": at, "way": way, "first": first}
	spots.append(spot)
	_cells.get_or_add(cell, []).append(spot)

# What is at a spot today: [kind, hand, flower].
func today(spot: Dictionary) -> Array:
	var h: int = rand_from_seed(hash(str(spot.id) + _day))[0]
	var grows: Array = GROWS.get(_season, GROWS.summer)
	if _first and not spot.first.is_empty(): return [spot.first[1], spot.first[2], grows[spot.first[3] % grows.size()]]
	var flower: String = grows[(h / 1000) % grows.size()]
	var r := h % 100
	return ["flowers" if r < 45 else "coins" if r < 80 else "", 1 if (h / 100) % 2 else -1, flower]

# Those still to come along a way (explore/trail_way.gd), nearest first: [{d, hand, id, kind}] with the hand as she rides.
func ahead(way: RefCounted, from: float, to: float) -> Array:
	var out: Array = []
	var got: Array = state().got
	for spot in spots:
		if spot.id in got or not _cells_near(way, spot.at): continue
		var d: float = way.where(spot.at, true)
		if way.away > 3.0 or d < from or d > to: continue
		var what := today(spot)
		if what[0] == "": continue
		var live: Dictionary = _live.get(spot.id, {})
		out.append({"d": d, "hand": int(live.get("side", what[1])) * (1 if way.heading(d).dot(spot.way) > 0.0 else -1), "id": spot.id, "kind": str(live.get("kind", what[0]))})
	out.sort_custom(func(a, b): return a.d < b.d)
	return out

# She has it already, or it is not there today.
func taken(id: String) -> bool:
	return id in state().got or (_live.has(id) and _live[id].done)

func _cells_near(way: RefCounted, at: Vector2) -> bool:
	return at.distance_to(way.points[0]) < way.length + 20.0

# --- putting them there ---------------------------------------------------------------------------------------------------------
func _coin() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = BASKET.art("coin")
	m.scale = Vector3.ONE * 1.35
	m.material_override = _coin_paint
	m.visibility_range_end = SEE + 12.0
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.custom_aabb = AABB(Vector3(-.35, -.4, -.35), Vector3(.7, .8, .7))
	return m

func _patch(kind: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = BASKET.art("patch_" + kind)
	m.material_override = ShaderMaterial.new()      # its own: the blossoms of one patch go, the others stay
	m.material_override.shader = BASKET.BLOSSOMS
	m.visibility_range_end = SEE + 12.0
	m.extra_cull_margin = .5
	return m

func _put(spot: Dictionary) -> Dictionary:
	var what := today(spot)
	var live := {"spot": spot, "kind": what[0], "side": int(what[1]), "flower": what[2], "node": null, "done": what[0] == ""}
	# A patch can become a coin row when the verge is blocked. Keep the
	# same row until tomorrow even if the obstruction has moved.
	var spent := int(state().rows.get(spot.id, 0))
	if spent:
		# A failed flower planting tried the opposite verge last. Its
		# coins curved that way too, even if the soil is clear now.
		if live.kind == "flowers": live.side = -live.side
		live.kind = "coins"
	if live.done: return live
	if live.kind == "flowers":
		var ground := _soil(spot, int(what[1]))
		if ground.is_empty():
			live.side = -int(what[1])
			ground = _soil(spot, live.side)
		if ground.is_empty(): live.kind = "coins"      # a road, a wall or the river on both sides
		else:
			live.node = _patch(what[2])
			live.node.transform = ground.xf
			live.at = ground.at
			add_child(live.node)
	if live.kind == "coins":
		var world: Node = main.get_node("World")
		live.done = range(ROW.size()).any(func(i): return world.in_carriageway(_coin_at(live, i), 1.2))
		if live.done: return live      # nobody should weave about on a street crossing
		live.node = Node3D.new()
		live.coins = []
		live.places = []
		live.count = 0
		add_child(live.node)
		for i in ROW.size():
			var q := _coin_at(live, i)
			live.places.append(q)
			if spent & (1 << i):
				live.coins.append(null)
				live.count += 1
				continue
			var coin := _coin()
			coin.position = Vector3(q.x, world.ground_y(q, true) + .82, q.y)
			live.node.add_child(coin)
			live.coins.append(coin)
		for i in [2,1,3,0,4]:
			if live.coins[i]:
				GLINT.star(live.coins[i], Vector3.UP * .42, Color(1.0, .86, .45), SEE + 12.0, .42)
				break
	return live

func _coin_at(live: Dictionary, i: int) -> Vector2:
	var way: Vector2 = live.spot.way
	return live.spot.at + way * (i - 2) * STEP + Vector2(-way.y, way.x) * int(live.side) * ROW[i]

# Open ground beside the trail for a patch: {xf, at}, or {} where a street, water, a wall or a tree is.
func _soil(spot: Dictionary, side: int) -> Dictionary:
	var world: Node = main.get_node("World")
	var way: Vector2 = spot.way
	var across := Vector2(-way.y, way.x) * side
	var at: Vector2 = spot.at + across * EDGE
	var trail_y: float = world.ground_y(spot.at, true)
	var y: float = world.terrain.height(at.x, at.y)
	if not is_finite(y) or not is_finite(trail_y) or absf(y - trail_y) > .55: return {}
	for q: Vector2 in [at - way * 1.3, at + way * 1.3, at + across * .7]:
		if world.in_carriageway(q, .8) or absf(world.terrain.height(q.x, q.y) - y) > .5: return {}
	var swim: Node = get_node("/root/Interact").get("swim") if has_node("/root/Interact") else null
	if swim and swim.water_at(at).depth > 0.0: return {}
	var x := Vector3(way.x * 2.4, world.terrain.height(at.x + way.x * 1.2, at.y + way.y * 1.2) - world.terrain.height(at.x - way.x * 1.2, at.y - way.y * 1.2), way.y * 2.4).normalized()
	var z := Vector3(across.x, world.terrain.height(at.x + across.x * .5, at.y + across.y * .5) - world.terrain.height(at.x - across.x * .5, at.y - across.y * .5), across.y).normalized() * side
	var up := z.cross(x).normalized()
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = _box
	ask.transform = Transform3D(Basis(x, up, x.cross(up)), Vector3(at.x, y + .85, at.y))
	ask.exclude = PARTY.riders(main).map(func(r): return r.get_rid())
	for hit in get_world_3d().direct_space_state.intersect_shape(ask, 4):
		if not (hit.collider is Node and str(hit.collider.name).begins_with("Terrain")): return {}
	return {"xf": Transform3D(Basis(x, up, x.cross(up)), Vector3(at.x, y - .02, at.y)), "at": at}

# Follow the actual flowers growing today. There is no second list of
# goals in the save. A bunch found on the way counts just as much.
func guiding_flowers() -> bool:
	return main.lifestyle and main.lifestyle.guide and main.lifestyle.guide.outing.get("id") == RIDE

func start_flower_ride() -> bool:
	if not main.free_play() or not main.me() or not main.lifestyle or not main.lifestyle.guide: return false
	if main.bakery or main.map_block_reason() != "": return false
	var stop := _next_flower()
	if stop.is_empty() or not main.content.guide_visit(""): return false
	main.lifestyle.guide.set_outing(stop)
	return true

func _next_flower() -> Dictionary:
	var progress := state()
	var rider: Node3D = main.me()
	var here := Vector2(rider.global_position.x, rider.global_position.z)
	var forward := Vector2(-rider.global_basis.z.x, -rider.global_basis.z.z).normalized()
	var options := []
	for spot in spots:
		if spot.id in progress.got or spot.id in progress.rows: continue
		var what := today(spot)
		if what[0] != "flowers": continue
		# Give a patch up ahead a couple of stops' head start. On a bend or
		# at the end of the trail we can still turn back for a closer one.
		var cost := here.distance_to(spot.at)
		if forward.dot(here.direction_to(spot.at)) < -0.1: cost += 2.0 * APART
		options.append({"spot": spot, "side": what[1], "cost": cost})
	options.sort_custom(func(a, b): return a.cost < b.cost)
	for option in options:
		var spot: Dictionary = option.spot
		var pos: Vector3
		if spot.id in _live:
			var patch: Dictionary = _live[spot.id]
			if patch.done or patch.kind != "flowers": continue
			pos = patch.node.global_position
		else:
			# Use the same two verges as _put(). This deliberately doesn't
			# grow meshes out of sight or pick a spot on a road or in water.
			var side: int = option.side
			var soil := _soil(spot, side)
			if soil.is_empty(): soil = _soil(spot, -side)
			if soil.is_empty(): continue
			pos = soil.xf.origin
		var count: int = progress.stems.size() % BASKET.FULL
		return {"id": RIDE, "title": "Flower ride  ·  %d / 5" % count,
			"label": "Ride through the flowers beside the trail.", "action": "Pick the flowers",
			"step": count, "position": pos, "patch": spot.id, "day": _day, "season": _season,
			"prefer_trail": true}
	return {}

func _follow_flowers():
	if not guiding_flowers(): return
	var guide: Node = main.lifestyle.guide
	var stop: Dictionary = guide.outing
	# A location can change when its buildings and paths stream in. Drop
	# the pin or point to the actual live patch, never to a row of coins.
	var patch: Dictionary = _live.get(stop.patch, {})
	if stop.day != _day or stop.season != _season or (patch and (
			patch.done or patch.kind != "flowers" or not patch.node.global_position.is_equal_approx(stop.position))):
		guide.set_outing(_next_flower())

func _look_around():
	if sec.daily_key() != _day or main.env.season != _season:
		_day = sec.daily_key()
		_season = main.env.season
		_first = str(state().first) == _day
		for id in _live: _away(_live[id])
		_live.clear()
	var got: Array = state().got
	for rider in PARTY.riders(main): _dress(rider)
	for id in _live.keys():
		if PARTY.nearest_xz(main, _live[id].spot.at) > SEE + 25.0:
			_away(_live[id])
			_live.erase(id)
	for r in PARTY.riders(main):
		var here := Vector2(r.global_position.x, r.global_position.z)
		var cell := Vector2i((here / CELL).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				for spot: Dictionary in _cells.get(cell + Vector2i(x, y), []):
					if spot.id in got or _live.has(spot.id) or spot.at.distance_to(here) > SEE: continue
					_live[spot.id] = _put(spot)
					return      # one at a time

func _away(live: Dictionary):
	if live.node: live.node.queue_free()

func _dress(p: Node3D):
	var bag = main.save.get("gift_bag")
	var tomato: bool = bag is Dictionary and main.me() == p and int(bag.get("tomato", 0)) > 0
	BASKET.dress(p, _in_basket(), main.content == null or main.content.free_roam_block() != "chapter running", tomato)
	if not BASKET.on(p): return
	var weather := get_node_or_null("/root/Weather")
	var sunny: bool = main.env.sun_elevation() > 5. and (not weather or weather.state in ["clear","hazy","overcast"])
	BASKET.invite(p, main.env.season, sunny and not (main.lifestyle and main.lifestyle.inside))

# A full basket stays full until she has given the bouquet away, or picks the next bunch.
func _in_basket() -> Array:
	var stems: Array = state().stems
	if stems.is_empty(): return []
	if stems.size() % BASKET.FULL == 0:
		var friends := get_tree().get_first_node_in_group("friends")
		return stems.slice(-BASKET.FULL) if friends and int(friends.bag().get("wildflowers", 0)) > 0 else []
	return stems.slice(-(stems.size() % BASKET.FULL))

# --- riding by ---------------------------------------------------------------------------------------------------------------------
func _process(dt: float):
	var p: Node3D = main.me()
	var on: bool = p != null and not PARTY.suspended(main) and main.get_node_or_null("World") != null and main.world_ready
	visible = on
	if not on: return
	if spots.is_empty(): _plan()
	_look -= dt
	if _look <= 0.0:
		_look = .25
		_look_around()
		_follow_flowers()
	_fly(p, dt)
	if _unsaved > 0.0:
		_unsaved -= dt
		if _unsaved <= 0.0: sec.commit(sec.st())
	if _live.is_empty(): return
	for r in PARTY.riders(main):
		if r.get("parked") or r.mode == "plane" or (r == p and not sec.can_collect(p)): continue
		var here := Vector2(r.global_position.x, r.global_position.z)
		for id in _live:
			var live: Dictionary = _live[id]
			if live.done or live.spot.at.distance_squared_to(here) > 170.0: continue
			if live.kind == "flowers":
				var off: Vector2 = here - live.at
				if absf(off.dot(live.spot.way)) < 1.75 and absf(off.dot(live.spot.way.orthogonal())) < 1.55 and absf(r.global_position.y - live.node.position.y) < 1.8: _pick(live, r)
			else:
				for i in ROW.size():
					if live.coins[i] and live.places[i].distance_squared_to(here) < 1.5 and absf(r.global_position.y + .8 - live.coins[i].global_position.y) < 1.7: _take(live, i)

func _take(live: Dictionary, i: int):
	var coin: MeshInstance3D = live.coins[i]
	live.coins[i] = null
	if not FEEL.reduce_motion():
		FX.burst(self, coin.global_position, FX.STAR, ["ffd15c", "fff4d6"], 6, 1.7, .09, -2.0, .5)
	coin.queue_free()
	var s: Dictionary = sec.st()
	s.bucks = int(s.get("bucks", 0)) + COIN
	var audio := get_node_or_null("/root/Audio")
	if audio:
		if audio.get("_last") is Dictionary: audio._last.bucks = int(s.bucks)    # it rings by itself when money comes in; these have their own tune
		audio.play_event("coin_pickup", null, -5.0, TUNE[mini(live.count, TUNE.size() - 1)])
	live.count += 1
	if live.count == ROW.size() and not FEEL.reduce_motion(): FX.stars(self, coin.global_position)
	if live.count == ROW.size() or not live.coins.any(func(c): return c != null): live.done = true
	var f := state()
	if live.done:
		f.rows.erase(live.spot.id)
		f.got.append(live.spot.id)
	else:
		f.rows[live.spot.id] = int(f.rows.get(live.spot.id, 0)) | (1 << i)
	_unsaved = 1.5

func _pick(live: Dictionary, r: Node3D):
	live.done = true
	var f := state()
	f.got.append(live.spot.id)
	f.stems.append(live.flower)
	if f.stems.size() > 40: f.stems = f.stems.slice(20)      # whole bouquets only: what is in the basket stays the same
	# Award and save at contact. A second rider can pick another bunch or
	# leave the game before the petals arrive at the first rider's rack.
	var full: bool = f.stems.size() % BASKET.FULL == 0
	if full:
		var friends := get_tree().get_first_node_in_group("friends")
		if friends: friends.add_gift("wildflowers")
		var home := get_tree().get_first_node_in_group("home")
		if home:
			home.state().bunch = "trail " + " ".join(f.stems.slice(-BASKET.FULL))
			if home.has_method("offer_vase"): home.offer_vase(true)
		var ex: Node = sec.explore()
		if ex:
			ex.journal()
			if f.stems.size() == BASKET.FULL: ex.spots.suggested_frame = BASKET.FRAME.id
		sec.commit(sec.st())
		_unsaved = 0.
	else:
		_unsaved = 1.5
	if guiding_flowers():
		main.lifestyle.guide.set_outing({} if full else _next_flower())
	var paint: ShaderMaterial = live.node.material_override
	var way := Vector2(-r.global_basis.z.x, -r.global_basis.z.z)
	paint.set_shader_parameter("from_behind", way.dot(live.spot.way) < 0.0)
	SOUNDS.play(self, "snip", live.node.position, 2.0, 1.05)
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event("leaves_rustle_fall", live.node.position, -3.0, 1.25)
	if r.get("rumble"): r.rumble.give("find")
	if FEEL.reduce_motion():
		paint.set_shader_parameter("picked", 1.0)
		_landed(r, f.stems.size())
		return
	live.node.create_tween().tween_method(func(v: float): paint.set_shader_parameter("picked", v), .001, 1.0, .34)
	var tints: Array = PETALS.get(live.flower, preload("res://home/flowers.gd").TINTS.get(live.flower, ["e7699a"]))
	FX.burst(self, live.node.position + Vector3.UP * .45, FX.DOT, tints, 18, 2.4, .10, -1.7, 1.1)
	for i in 3:
		var one := BASKET.bunch(live.flower)
		one.position = live.node.position + Vector3((i - 1) * .4 * live.spot.way.x, .35, (i - 1) * .4 * live.spot.way.y)
		one.scale = Vector3.ONE * 1.35
		add_child(one)
		_flying.append({"node": one, "from": one.position, "t": -.06 * i, "rider": r, "count": f.stems.size() if i == 2 else 0})

# In a high arc into the basket.
func _fly(p: Node3D, dt: float):
	if _flying.is_empty(): return
	for one in _flying.duplicate():
		var rider: Node3D = one.rider if is_instance_valid(one.rider) and one.rider.is_inside_tree() else p
		var basket := BASKET.on(rider)
		var into: Vector3 = basket.global_position + Vector3.UP * .16 if basket else rider.global_position + Vector3.UP * 1.05
		one.t += dt
		var u := clampf(one.t / .46, 0.0, 1.0)
		var node: MeshInstance3D = one.node
		node.position = one.from.lerp(into, u * u * (3.0 - 2.0 * u)) + Vector3.UP * sin(u * PI) * .75
		node.rotation = Vector3(u * 1.4, u * 5.0, 0)
		node.scale = Vector3.ONE * lerpf(1.35, .8, u)
		if u < 1.0: continue
		_flying.erase(one)
		node.queue_free()
		if one.count: _landed(rider, one.count)

func _landed(p: Node3D, count: int):
	for rider in PARTY.riders(main):
		_dress(rider)
		BASKET.fill(rider, _in_basket(), FEEL.reduce_motion())
	SOUNDS.play(self, "take", null, -2.0, 1.1)
	if count == 1: main.msg = "One bunch in the basket. Four more make a bouquet."
	if count % BASKET.FULL: return
	SOUNDS.play(self, "match", null, 0.0)
	if not FEEL.reduce_motion(): FX.stars(self, p.global_position + Vector3.UP * 1.2)
	if count == BASKET.FULL:
		sec.toast("Your first bouquet", "Pressed flowers", "Your five flowers made a new postcard frame. Try it in the camera.", 5.5)
	else:
		sec.toast("From the trail", "A bouquet", "For somebody you like, or for the vase at home.", 4.5)
