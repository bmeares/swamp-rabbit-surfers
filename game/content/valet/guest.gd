extends RefCounted
# One neighbor's day at the bike valet, from the bell upstream to the bell on the way home: the people, the bike, the dog
# and the cards over their heads. mission.gd decides when somebody sets off and which bike is brought to them; the row
# in the save (rules.gd) only knows "away", "parked" and "home", everything in between plays again after a break.
const RULES = preload("res://content/valet/rules.gd")
const LINES = preload("res://content/valet/lines.gd")
const SITE = preload("res://content/valet/site.gd")
const BIKE = preload("res://content/valet/bicycle.gd")
const NEIGHBOR = preload("res://content/valet/neighbor.gd")
const DOG = preload("res://content/valet/dog.gd")
const FX = preload("res://content/handwork/fx.gd")
enum At {AWAY, RIDING, GETTING_OFF, ASKING, CUTTING, WAVING, LEAVING, OUT, COMING, WAITING, THANKING, GETTING_ON, HOME, GONE}
const BELL_M := 13.0
const DOG_SPOT := Vector2(.95, -1.50)       # along, toward: in front of the counter, where the shade is
const DOG_POST := Vector2(.44, -2.55)       # the end of the lead, on the counter's corner
const HOP_S := .5                           # a child climbs in or out

var row := {}
var desk: Node3D             # mission.gd
var site: Node3D
var who: Node3D
var kid: Node3D
var bike: Node3D
var card: RefCounted         # overhead.gd over their head
var tag: RefCounted          # and over the saddle: only the ribbon
var dog: Node3D
var at := At.AWAY
var stop := -1               # which stop on the trail the bike stands at
var wait := -1
var t := 0.0
var misses := 0
var met := false
var _rang := false
var _words: Array = []       # [name, line]: said as soon as nobody else is talking
var _kid_from := Transform3D()

func setup(mission: Node3D, r: Dictionary, knows_her: bool):
	desk = mission
	site = mission.site
	row = r
	met = knows_her

func cast() -> Dictionary: return RULES.CAST[row.id]
func full_name(id: String) -> String: return str(desk.content.npc(id).get("name", id))
func first_name() -> String: return full_name(row.id).get_slice(" ", 0)

func to(phase: At):
	at = phase
	t = 0.0

# --- building --------------------------------------------------------------------------------------------------
func make_bike():
	bike = BIKE.new()
	desk.add_child(bike)
	bike.build(row.id, cast().bike)
	if row.at == "away":
		if row.job == "soft": bike.set_soft(1.0)
		if row.job == "wet": bike.set_wet(1.0)
	tag = desk.cards.add()

func make_people():
	who = NEIGHBOR.new()
	desk.add_child(who)
	who.build(desk.content.npc(row.id), site)
	card = desk.cards.add()
	if cast().has("with"):
		kid = NEIGHBOR.new()
		desk.add_child(kid)
		kid.build(desk.content.npc(cast()["with"]), site)

func make_dog(kind: String, spot: Vector2):
	dog = DOG.new()
	desk.add_child(dog)
	dog.build(kind, site)
	dog.put(spot, desk.heading(SITE.STAND.TOWARD))
	dog.goal = spot

func forget():
	for o in [card, tag]: if o: desk.cards.remove(o)
	for n in [who, kid, bike, dog]: if is_instance_valid(n): n.queue_free()
	who = null; kid = null; bike = null; card = null; tag = null; dog = null

func _shown(on: bool):
	if not on: _words.clear()
	card.here = on
	for n in [who, kid]: if is_instance_valid(n): n.visible = on

func _fresh():
	for n in [who, kid, bike, dog]: if is_instance_valid(n): n.reset_physics_interpolation()

# --- what happens to them ---------------------------------------------------------------------------------------
# Out of a save: the bike is in its stand, its owner somewhere in Falls Park.
func already_parked():
	make_bike()
	bike.tie(int(row.ribbon))
	tag.show_ribbon(int(row.ribbon), -1)
	if cast().has("dog"): make_dog(cast().dog, site.at(DOG_SPOT))
	to(At.OUT)

func ride_in(at_stop: int, behind: int):
	make_bike()
	make_people()
	stop = at_stop
	var spot: Vector2 = SITE.STOPS[stop]
	var path: PackedVector2Array = site.along_way(-SITE.RIDE_IN - behind * 3.4, -spot.x - 5.0, .3)
	path.append(site.at(spot + Vector2(2.4, .25)))
	path.append(site.at(spot))
	if kid: kid.carried_by(who)
	who.ride_in(bike, path)
	if cast().has("dog"): make_dog(cast().dog, path[0] + Vector2(.6, .6))
	_fresh()
	to(At.RIDING)

func cut():
	bike.tie(int(row.ribbon))
	card.show_ribbon(int(row.ribbon), 1)
	who.give_half(int(row.ribbon))
	tag.show_ribbon(int(row.ribbon), -1)
	tag.ribbon_on = true
	who.play("wave", 1.5)
	to(At.WAVING)

func come_back(at_wait: int, behind: int):
	if who == null: make_people()
	_shown(true)
	card.hush()
	wait = at_wait
	var spot: Vector2 = SITE.WAITS[wait]
	var from := minf(SITE.WALK_OUT - 8.0, site.reach(true) - 1.0) + behind * 1.7
	var path: PackedVector2Array = site.along_way(from, -spot.x + 1.6, .4)
	path.append(site.at(spot))
	who.put(path[0], desk.heading(path[0].direction_to(path[1])))
	who.give_half(int(row.ribbon))
	var gift: String = RULES.brings(row.id, str(desk.content.main.env.season))
	(kid if kid else who).bring(gift)
	who.walk(path, 1.3)
	if kid: _walk_beside(path, 1.62)
	if cast().has("dog_later"): make_dog(cast().dog_later, path[0])
	_fresh()
	to(At.COMING)

func _walk_beside(path: PackedVector2Array, fast: float):
	var beside := PackedVector2Array()
	for q in path: beside.append(q + SITE.STAND.TOWARD * .8)
	if at != At.WAVING: kid.put(beside[0], who.global_rotation.y)
	kid.walk(beside, fast)

# One voice at a time, so that every line can be read. An answer to what she just did comes at once.
func say(id: String, line: String, at_once := false):
	if line == "": return
	if at_once:
		_words.clear()
		desk.hush()
		card.say(full_name(id), line)
	else: _words.append([full_name(id), line])

func talking() -> bool:
	return card != null and card.talking()

func wrong_bike():
	misses += 1
	say(row.id, LINES.NOT_MINE, true)
	who.play("talk", 1.6)
	if misses >= 2 and tag: tag.ribbon_on = true      # by now the ribbon may show itself from afar

func right_bike():
	row.at = "home"
	row.slot = -1
	row.job = ""
	bike.untie()
	tag.drop_ribbon()
	who.drop_half()
	card.show_ribbon(int(row.ribbon), 0)      # two halves are one ribbon again
	say(row.id, LINES.of(row.id, "thanks", met), true)
	who.play("wave", 2.0)
	to(At.THANKING)

# --- every tick -------------------------------------------------------------------------------------------------
func tick(dt: float):
	t += dt
	if not _words.is_empty() and desk.quiet():
		var next: Array = _words.pop_front()
		card.say(next[0], next[1])
	if who and who.visible: who.tick(dt)
	if kid and kid.visible and kid.doing != NEIGHBOR.Doing.CARRIED: kid.tick(dt)
	if dog: _dog_tick(dt)
	match at:
		At.RIDING:
			if not _rang and who.flat().distance_to(site.at(SITE.STOPS[stop])) < BELL_M: _ring()
			if who.parked_up():
				who.step_off(-1.0)      # to the river side; the wheel stands are on the other
				if kid: _kid_from = kid.global_transform
				to(At.GETTING_OFF)
		At.GETTING_OFF:
			if kid: kid.climb(_kid_from, _beside_who(), minf(1.0, t / HOP_S))
			if not who.arrived() or t < HOP_S: return
			bike.block_way(true)
			if kid: kid.stand_here()
			card.show_ribbon(int(row.ribbon), 0)
			say(row.id, LINES.of(row.id, "come", met))
			to(At.ASKING)
		At.ASKING, At.WAITING, At.THANKING: _look_at_her()
		At.WAVING:
			if t > 1.5:
				card.drop_ribbon()
				var path: PackedVector2Array = site.along_way(-site.local(who.global_position).x + 1.4, minf(SITE.WALK_OUT, site.reach(true) - 1.0), .9)
				who.walk(path)
				if kid: _walk_beside(path, 1.28)
				to(At.LEAVING)
		At.LEAVING:
			if t > 6.0: who.drop_half()
			if who.arrived():
				_shown(false)
				to(At.OUT)
		At.COMING:
			if not who.arrived(): return
			card.show_ribbon(int(row.ribbon), 1)
			say(row.id, LINES.of(row.id, "back", met))
			if kid: say(cast()["with"], LINES.of(cast()["with"], "back", false))
			if dog and cast().has("dog_later"):
				dog.shake()
				FX.drops(desk, dog.global_position + Vector3.UP * .5, 22)
			to(At.WAITING)
	if at == At.THANKING and t > 2.6 and not desk.moving(bike):
		card.drop_ribbon()
		who.bring("")
		bike.block_way(false)
		who.step_on(bike)
		if kid:
			kid.bring("")
			_kid_from = kid.global_transform
		to(At.GETTING_ON)
	elif at == At.GETTING_ON:
		if kid: kid.climb(_kid_from, kid.seat_on(bike), minf(1.0, t / HOP_S))
		if who.doing == NEIGHBOR.Doing.RIDING and t > HOP_S:
			if kid: kid.carried_by(who)
			var path := PackedVector2Array([who.flat()])
			path.append_array(site.along_way(-site.local(bike.global_position).x - 3.0, -site.reach(false) + 1.0, 1.1))
			who.ride_away(path)
			_rang = false
			desk.left_the_stand(self)
			to(At.HOME)
	elif at == At.HOME:
		if not _rang and t > 1.0: _ring()
		if site.local(bike.global_position).x > SITE.RIDE_IN - 3.0 or who.parked_up():
			forget()
			to(At.GONE)

func _ring():
	_rang = true
	desk.sound("bicycle_bell", bike.global_position)

func _beside_who() -> Transform3D:
	var spot: Vector3 = bike.global_position + bike.global_basis.x * -.62 + bike.global_basis.z * 1.05
	return Transform3D(Basis(Vector3.UP, bike.global_rotation.y), site.point(Vector2(spot.x, spot.z)))

func _look_at_her():
	var her: Vector3 = desk.nearest_rider(who.global_position).global_position
	who.look_at_point = her
	if kid: kid.look_at_point = her

# Biscuit waits at the counter while Nan is out, and again until Nan has her bike. Other dogs stay with their people.
func _dog_tick(dt: float):
	var away: bool = at in [At.WAVING, At.LEAVING, At.OUT, At.COMING, At.WAITING] and cast().has("dog")
	dog.toward = Vector3.INF if at in [At.RIDING, At.HOME] else desk.nearest_rider(dog.global_position).global_position
	if away:
		dog.goal = site.at(DOG_SPOT)
		dog.tied = site.point(site.at(DOG_POST)) + Vector3.UP * .80
		dog.toward = dog.global_position + Vector3(SITE.STAND.TOWARD.x, 0, SITE.STAND.TOWARD.y)
	elif at in [At.GETTING_OFF, At.ASKING, At.CUTTING]:      # out of the way of her feet, and not through the wheel
		var beside: Vector3 = bike.global_transform * Vector3(-.86, 0, -.78)
		dog.goal = Vector2(beside.x, beside.z)
		dog.tied = who.global_transform * Vector3(-.24, .84 * who.k, -.12)
	elif at in [At.RIDING, At.HOME]:
		var beside: Vector3 = bike.global_transform * Vector3(-.85, 0, .55)
		dog.goal = Vector2(beside.x, beside.z)
		dog.tied = bike.grip(-1.0)
	else:
		var beside: Vector3 = who.global_transform * Vector3(-.72, 0, -.12)
		dog.goal = Vector2(beside.x, beside.z)
		dog.tied = who.global_transform * Vector3(-.24, .84 * who.k, -.12)
	dog.tick(dt)

# Drawn frames: the cards follow their heads.
func late():
	if card and card.here: card.at = who.get_global_transform_interpolated().origin + Vector3.UP * who.sign_y
	if tag: tag.at = bike.get_global_transform_interpolated() * Vector3(0, 1.24 * bike.size, .30)

# Its bike stands on the trail and may be rolled away.
func bike_waits() -> bool:
	return stop >= 0 and at in [At.WAVING, At.LEAVING, At.OUT]

func dog_waits() -> bool:
	return dog != null and dog.speed < .1 and at in [At.WAVING, At.LEAVING, At.OUT, At.COMING, At.WAITING] and dog.flat().distance_to(dog.goal) < 1.0
