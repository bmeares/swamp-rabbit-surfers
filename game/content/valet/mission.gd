extends Node3D
# Bike valet by hand, at Mary's stand under the South Main bridge. Neighbors ride in, a ribbon is cut in two, and she
# rolls the bike to whichever wheel stand she likes. When the light turns gold they come back with something from their
# afternoon and hold up their half. No board, no clock, nobody leaves, nothing to lose.
#
# This node runs the day: who comes next, who has which bike in hand, and what Use does right now. One neighbor's part
# is guest.gd, a bike in somebody's hands push.gd, the small jobs jobs.gd, the light evening.gd, her view of it all
# stage.gd; cast, ribbons and saves are rules.gd, every line anybody says is in lines.gd. The stand itself belongs to
# the world (world/valet_stand.gd).
#
# In the story it is Mary's chapter (quest step "valet", the same key as ever). Afterwards the stand opens again on
# Saturdays and festival days, as often as she likes. Everybody on this couch can roll bikes.
const RULES = preload("res://content/valet/rules.gd")
const SITE = preload("res://content/valet/site.gd")
const BIKE = preload("res://content/valet/bicycle.gd")
const GUEST = preload("res://content/valet/guest.gd")
const PUSH = preload("res://content/valet/push.gd")
const JOBS = preload("res://content/valet/jobs.gd")
const EVENING = preload("res://content/valet/evening.gd")
const STAGE = preload("res://content/valet/stage.gd")
const CARDS = preload("res://content/valet/cards.gd")
const FX = preload("res://content/handwork/fx.gd")
const SOUNDS = preload("res://content/handwork/sounds.gd")
const HELPERS = preload("res://content/story_helpers.gd")
const At = GUEST.At
const MARY := "mary_mcgowan"
const START_M := 6.5         # near enough to Mary to begin
const UNFOLD_M := 70.0       # a day under way is set up again when she comes this close
const LEASH_M := 40.0        # a bike does not go farther than this from the stand
const TAKE_M := 1.9
const PARK_M := 2.1
const OWNER_M := 2.7
const DOG_M := 1.55
const STORY_HOUR := 15.0
const FRIENDSHIP := 8        # as much as a first chat (data/content/friends.json)
const TIP := 80              # Rabbit Bucks on an open day
const LOOK_S := .12

var life: Node               # content/lifestyle.gd, which owns this node
var content: Node:
	get: return life.main.get("content") if is_instance_valid(life) and is_instance_valid(life.main) else null
var site: Node3D
var jobs: RefCounted
var evening: CanvasLayer
var stage: RefCounted
var cards: CanvasLayer
var day := {}
var act := ""                # "" nobody here, "come", "gold", "back", "done"
var guests := {}             # id -> guest.gd
var own: Node3D              # her own bike
var hands := {}              # rider -> push.gd
var _targets := {}           # rider -> {kind, line, guest, slot, score}
var _stops := ["", ""]
var _waits := ["", "", ""]
var _rolling: Array = []     # bikes on their way into a stand or over to their owner
var _ring: MeshInstance3D
var _look_t := 0.0
var _next_t := 0.0
var _slow_t := 0.0
var _room_t := 0.0
var _clicks := {}
var _pressed := {}

func _ready():
	name = "BikeValetDay"
	process_physics_priority = 110      # after the riders have moved
	process_priority = 110
	jobs = JOBS.new()
	jobs.setup(self)
	stage = STAGE.new()
	stage.setup(self)
	cards = CARDS.new()
	cards.stage = stage
	add_child(cards)
	evening = EVENING.new()
	evening.desk = self
	add_child(evening)

func _exit_tree():
	_fold()

# --- when ----------------------------------------------------------------------------------------------------------
func _available() -> bool:
	if content == null or not is_instance_valid(content.main) or content.get("_world_entities_ready") != true: return false
	if content.main.me() == null or wheel_stands() == null: return false
	if preload("res://ui/input_guard.gd").competition_active(content.main): return false
	if act == "" and content.npcs.has(MARY) and content.npcs[MARY].has_meta("on_river_ride"): return false      # she is out on the trail
	var coop: Node = content.main.get_node_or_null("StoryCoop")
	return not (coop and coop.guest())

func wheel_stands() -> Node3D:
	var places = content.get("_meeting_places") if content else null
	return places.stand if is_instance_valid(places) and is_instance_valid(places.stand) else null

func blocked() -> bool:
	if get_tree().paused or evening.veiled() or ControllerUI.blocks_gameplay(): return true
	var main: Node = content.main
	if main.get("begin_pending") == true or main.get("travel_pending") == true: return true
	if main.get("cutscenes") and main.cutscenes.active(): return true
	if main.get("menus") and (main.menus.title_ui != null or main.menus.get("pause_ui") != null): return true
	if content.talk.visible or content.get("photo_cam") != null: return true
	if is_instance_valid(main.get("map")) and main.map.visible: return true
	if is_instance_valid(content.get("mission_complete")) and content.mission_complete.active(): return true
	return main.get("lifestyle") != null and is_instance_valid(main.lifestyle.get("panel"))

func rider() -> Node3D: return content.main.me()
func riders() -> Array: return content.main.local_riders()
func active() -> bool: return act != "" and act != "done"
func gap(p: Node3D) -> float: return Vector2(p.global_position.x, p.global_position.z).distance_to(SITE.STAND.MARY)
func heading(d: Vector2) -> float: return atan2(-d.x, -d.y)

func nearest_rider(at: Vector3) -> Node3D:
	var best: Node3D = rider()
	for q in riders(): if q.global_position.distance_squared_to(at) < best.global_position.distance_squared_to(at): best = q
	return best

func story_step() -> bool:
	if content.main.free_play() or not content.st().get("quests", {}).has(RULES.QUEST): return false
	return str(content.step(RULES.QUEST).get("type", "")) == "valet"

# Saturdays and the big street festivals; in the story once her chapter is over.
func open_today() -> bool:
	if not _available() or active() or not record().get("day", {}).is_empty(): return false
	if not content.main.free_play() and not content.quest_completed(RULES.QUEST): return false
	var events := get_node_or_null("/root/Events")
	if events == null: return false
	var date: Dictionary = events.date()
	return RULES.open_today(date, events.FESTIVALS.any(func(id): return events.defs.has(id) and events.day_match(events.defs[id].get("when", {}), events.now_day())))

func record() -> Dictionary:
	var s: Dictionary = content.st()
	if not s.get(RULES.RECORD) is Dictionary: s[RULES.RECORD] = {"days": 0, "bow": -1}
	return s[RULES.RECORD]

# The day that waits in the save: the story's sits in the quest, an open day in the record.
func _kept() -> Dictionary:
	if story_step():
		var qs: Dictionary = content.st().quests[RULES.QUEST]
		if not qs.has(RULES.KEY): return {}
		qs[RULES.KEY] = RULES.restore(qs[RULES.KEY])
		return qs[RULES.KEY]
	if not content.st().get(RULES.RECORD) is Dictionary or not record().has("day"): return {}
	record().day = RULES.restore(record().day)
	return record().day

func _save():
	content.commit("")

# --- a day begins, folds away and comes back ----------------------------------------------------------------------------
# From Mary's scene (lifestyle.gd choose_bike_valet), or with Use beside her in a save from the middle of the step.
func begin():
	if not _available() or active() or evening.covering() or not story_step(): return
	if not _kept().is_empty():
		_unfold(_kept())
		return
	var fresh := RULES.story_day()
	content.st().quests[RULES.QUEST][RULES.KEY] = fresh
	_first_look(fresh, STORY_HOUR)

func begin_open():
	if not open_today() or evening.covering(): return
	content.close_talk()
	record().day = RULES.open_day(int(record().get("days", 0)) + 1)
	_first_look(record().day, -1.0)

# The story's afternoon starts at three, and Mary goes to her place at the counter: the picture goes dark for that moment.
func _first_look(d: Dictionary, hour: float):
	var env: Node = content.main.env
	var ready := func():
		if hour >= 0.0 and (env.hour < hour - 2.0 or env.hour > hour + 1.2): env.set_hour(hour)
		_unfold(d)
		for p in riders():
			p.mode = "walk"
			p.speed = 0.0
		stage.call_mary()
		stage.set_up()
	evening.veil(ready)
	_save()

func _unfold(d: Dictionary):
	_fold()
	day = d
	if site == null:
		site = SITE.new()
		site.setup(content.main, wheel_stands())
		add_child(site)
	own = BIKE.new()
	add_child(own)
	own.build_from(rider())
	if int(day.own) >= 0: _set_in(own, int(day.own))
	else:
		_stops[0] = "self"
		_on_trail(own, 0)
	for row in day.rows:
		var g = GUEST.new()
		g.setup(self, row, content.friends != null and content.friends.has_met(row.id))
		guests[row.id] = g
		if row.at == "home": g.to(At.GONE)
		elif row.at == "parked":
			g.already_parked()
			_set_in(g.bike, int(row.slot))
	act = "back" if RULES.all_in(day) and int(day.own) >= 0 else "come"
	_next_t = 1.0

func _fold():
	for p in hands: hands[p].let_go()
	hands.clear()
	if jobs: jobs.clear()
	if stage: stage.put_back()
	if is_instance_valid(evening): evening.stop()
	for g in guests.values(): g.forget()
	guests.clear()
	_targets.clear(); _rolling.clear(); _clicks.clear()
	for n in [own, _ring]: if is_instance_valid(n): n.queue_free()
	own = null
	_ring = null
	_stops = ["", ""]
	_waits = ["", "", ""]
	_let_doubles_go()
	act = ""
	day = {}

# --- every tick -----------------------------------------------------------------------------------------------------------
func _physics_process(dt: float):
	if not _available():
		if act != "": _fold()
		return
	_slow_t -= dt
	var slow := _slow_t <= 0.0
	if slow:
		_slow_t = .4
		_bow_on_her_bike()
		if gap(rider()) < SITE.FAR: wheel_stands().set_open(open_today() or active() and not day.get("story", false))
	if act == "":
		if slow and gap(rider()) < UNFOLD_M and not evening.covering() and not blocked():
			var kept := _kept()
			if not kept.is_empty(): _unfold(kept)
		return
	if not _still_mine() or gap(rider()) > SITE.FAR:      # another save, a reset chapter, or she rode away: it waits
		_fold()
		return
	if act == "done":
		if gap(rider()) > 30.0 and slow: _fold()
		return
	stage.call_mary()
	if blocked(): return
	stage.tick(dt)
	if slow:
		_hide_doubles()
		own.visible = str(rider().mode) in ["walk", "skates", "longboard"]      # she has only one bike
	for q in hands.keys():
		if not hands[q].valid(): _put_back(q)
		elif gap(q) > LEASH_M or q.global_position.y < site.center().y - 3.5:
			_put_back(q)
			content.main.msg = "The bike is back at the stand."
		else:
			hands[q].tick(dt)
			_freewheel(q)
	jobs.tick(dt)
	_roll_on(dt)
	for g in guests.values(): g.tick(dt)
	match act:
		"come": _let_them_come(dt)
		"gold":
			if evening.tick(dt):
				act = "back"
				_next_t = .5
		"back": _let_them_return(dt)
	if act == "": return
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = LOOK_S
		for q in riders(): _look(q)
		_light_up()
	_other_players()

func _still_mine() -> bool:
	if act == "done": return true
	if day.get("story", false): return story_step() and is_same(content.st().quests[RULES.QUEST].get(RULES.KEY), day)
	return is_same(content.st().get(RULES.RECORD, {}).get("day"), day)

func _process(dt: float):
	if act == "" or not is_instance_valid(rider()): return
	_room_t -= dt
	if _room_t <= 0.0:
		_room_t = .2
		stage.look_for_room()
	for g in guests.values(): g.late()
	cards.draw(_lenses(), dt)

# Every view on this screen: {cam, rect}.
func _lenses() -> Array:
	var coop = content.main.get("coop")
	if coop and coop.split_active():
		var out: Array = [coop.p1_view()]
		for m in coop.members:
			if not is_instance_valid(m.get("cam")): continue
			var box: Control = m.cam.get_viewport().get_parent().get_parent()
			out.append({"cam": m.cam, "rect": Rect2(box.position, box.size)})
		return out.filter(func(v): return not v.is_empty())
	var lens := get_viewport().get_camera_3d()
	return [{"cam": lens, "rect": Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)}] if lens else []

func look_again():
	_look_t = 0.0

func quiet() -> bool:
	return not guests.values().any(func(g): return g.talking())

func hush():
	for g in guests.values(): if g.talking(): g.card.hush()

# --- who comes, who returns --------------------------------------------------------------------------------------------------
# The next ones set off while she still has the last bike in hand: no waiting, and never a crowd.
func _let_them_come(dt: float):
	if int(day.own) >= 0 and RULES.all_in(day) and _rolling.is_empty() and hands.is_empty() and jobs.works.is_empty():
		act = "gold"
		_targets.clear()
		_light_up()
		evening.start()
		return
	_next_t -= dt
	if _next_t > 0.0 or int(day.own) < 0 and not hands.has(rider()): return
	if guests.values().any(func(g): return g.at in [At.RIDING, At.GETTING_OFF, At.ASKING, At.CUTTING, At.WAVING] or g.stop >= 0): return
	for wave in day.come:
		var next: Array = wave.filter(func(id): return guests[id].at == At.AWAY)
		if next.is_empty(): continue
		if next.size() > _stops.count(""): return
		for i in next.size():
			var free: int = _stops.find("")
			_stops[free] = next[i]
			guests[next[i]].ride_in(free, i)
		_next_t = 1.0
		return

func _let_them_return(dt: float):
	if RULES.all_home(day):
		if guests.values().all(func(g): return g.at == At.GONE or g.at == At.HOME and g.t > 3.0): _finish()
		return
	_next_t -= dt
	if _next_t > 0.0: return
	var here := 0
	for g in guests.values(): if g.at in [At.COMING, At.WAITING]: here += 1
	if here > (1 if _right_bike_in_hand() else 0): return
	for wave in day.back:
		var next: Array = wave.filter(func(id): return guests[id].at == At.OUT and guests[id].row.at == "parked")
		if next.is_empty(): continue
		if next.size() > _waits.count(""): return
		for i in next.size():
			var free: int = _waits.find("")
			_waits[free] = next[i]
			guests[next[i]].come_back(free, i)
		_next_t = 1.5
		return

func _right_bike_in_hand() -> bool:
	return hands.values().any(func(h): return guests.has(h.bike.owner_id) and guests[h.bike.owner_id].at == At.WAITING)

func left_the_stand(g: RefCounted):
	if g.wait >= 0: _waits[g.wait] = ""
	g.wait = -1

# --- the end ------------------------------------------------------------------------------------------------------------------
# Only one bike is left in the row, and somebody has tied a ribbon on it.
func _finish():
	act = "done"
	stage.let_go()
	var story: bool = day.get("story", false)
	var today: Dictionary = day
	var rec := record()
	rec.days = int(rec.get("days", 0)) + 1
	rec.bow = RULES.HERS if story else int(day.rows[day.rows.size() - 1].ribbon)
	if str(day.picture) != "": rec.picture = day.picture
	if is_instance_valid(own):
		_tie_bow(own.tilt, int(rec.bow))
		FX.stars(self, own.saddle())
		FX.hearts(self, own.saddle() + Vector3.UP * .25, 6)
		sound("victory_chime", own.global_position, -5.0)
	content.main.msg = "The last bike in the rack is yours. Somebody tied a ribbon on it."
	var tricks: bool = "bwg_tricks" not in content.st().flags
	if tricks: content.st().flags.append("bwg_tricks")      # Mary's chapter has always brought the riding tricks
	if not story:
		rec.erase("day")
		content.main.save.bucks = int(content.main.save.get("bucks", 0)) + TIP
	_save()
	var shown: bool = evening.show_picture(str(today.picture))
	await get_tree().create_timer(5.0 if shown or story else .4, false).timeout      # the photo lies where the notices come in
	if not is_inside_tree() or not _available(): return
	if not story:
		content.main.lifestyle.progression.toast("Everybody rode home", "A ribbon for your bike and %d Rabbit Bucks from the tip jar." % TIP)
		return
	if story_step() and is_same(content.st().quests[RULES.QUEST].get(RULES.KEY), today):
		content.st().quests[RULES.QUEST].erase(RULES.KEY)
		content.advance(RULES.QUEST)
		if tricks: content.main.lifestyle.progression.toast("New: riding tricks", "Open Actions and choose Tricks while you ride.")

func _tie_bow(parent: Node3D, which: int):
	var bow := MeshInstance3D.new()
	bow.name = "ValetBow"
	bow.mesh = BIKE.BOW
	bow.position = Vector3(0, .985, .345)
	bow.visibility_range_end = 60.0
	parent.add_child(bow)
	RULES.dye(bow, which)

# player.gd builds her bike anew with every change of wheels, so the bow is looked after from here.
func _bow_on_her_bike():
	var rec = content.st().get(RULES.RECORD)
	if not rec is Dictionary or int(rec.get("bow", -1)) < 0: return
	var p := rider()
	if is_instance_valid(p.visual) and str(p.mode) in ["bike", "ebike", "cargo_bike"] and not p.visual.has_node("ValetBow"): _tie_bow(p.visual, int(rec.bow))

# --- bikes ----------------------------------------------------------------------------------------------------------------------
func _set_in(bike: Node3D, slot: int):
	bike.global_transform = site.stand.slots[slot]
	bike.stand = 0.0
	bike.leaning = 0.0
	bike.tilt.rotation.z = 0.0
	bike.block_way(true)
	bike.reset_physics_interpolation()

func _on_trail(bike: Node3D, stop: int):
	bike.place(site.at(SITE.STOPS[stop]), heading(-SITE.STAND.ALONG), site)
	bike.stand = 1.0
	bike.tilt.rotation.z = -BIKE.STAND_LEAN
	bike.block_way(true)
	bike.reset_physics_interpolation()

func _take(p: Node3D, bike: Node3D):
	var push = PUSH.new()
	push.stop = _stops.find(bike.owner_id)
	push.take(p, bike, site)
	hands[p] = push
	if push.stop >= 0: _stops[push.stop] = ""
	if guests.has(bike.owner_id): guests[bike.owner_id].stop = -1
	sound("take", bike.global_position)

func _park(p: Node3D, slot: int):
	var push = hands[p]
	hands.erase(p)
	push.let_go()
	_roll_to(push.bike, site.stand.slots[slot], .85, slot)
	if day.get("story", false) and push.bike != own and guests[push.bike.owner_id].row.at != "parked":
		HELPERS.credit(content.main, p, RULES.QUEST, "Parked a guest's bike")

# Whoever held it is gone, or went too far: it stands where it stood before.
func _put_back(p):
	var push = hands[p]
	hands.erase(p)
	push.let_go()
	var bike: Node3D = push.bike
	if not is_instance_valid(bike): return
	var g = guests.get(bike.owner_id)
	if g != null and g.row.at == "parked": _set_in(bike, int(g.row.slot))
	else:
		var stop: int = push.stop if push.stop >= 0 and _stops[push.stop] == "" else maxi(0, _stops.find(""))
		_stops[stop] = bike.owner_id
		if g: g.stop = stop
		_on_trail(bike, stop)

func moving(bike: Node3D) -> bool:
	return _rolling.any(func(m): return m.bike == bike)

func _held(bike: Node3D) -> bool:
	return moving(bike) or hands.values().any(func(h): return h.bike == bike)

# From wherever it is onto the line of a pose and then straight along it, wheels turning. slot -1: over to its owner.
func _roll_to(bike: Node3D, to: Transform3D, secs: float, slot: int):
	var line: Vector3 = to.basis.z.normalized() * (1.5 if slot >= 0 else .5)
	_rolling.append({"bike": bike, "from": bike.global_transform, "by": to.origin + line, "to": to, "t": 0.0, "secs": secs, "slot": slot})

func _roll_on(dt: float):
	for m in _rolling.duplicate():
		var b: Node3D = m.bike
		m.t = minf(1.0, m.t + dt / m.secs)
		var u: float = 1.0 - pow(1.0 - m.t, 1.7) if m.slot >= 0 else smoothstep(0.0, 1.0, m.t)
		var last := Vector2(b.global_position.x, b.global_position.z)
		var by: Vector3 = m.by
		var spot: Vector3 = (m.from.origin as Vector3).lerp(by, u).lerp(by.lerp(m.to.origin, u), u)
		var yaw := lerp_angle(m.from.basis.get_euler().y, m.to.basis.get_euler().y, smoothstep(0.0, .62, m.t))
		var here := Vector2(spot.x, spot.z)
		b.place(here, yaw, site)
		b.roll((here - last).dot(Vector2(-sin(yaw), -cos(yaw))))
		b.leaning = lerpf(b.leaning, 0.0, 1.0 - exp(-8.0 * dt))
		b.settle(dt)
		if m.t < 1.0: continue
		_rolling.erase(m)
		if m.slot >= 0: _clicked(b, m.slot)
		else: b.stand = 1.0

func _clicked(bike: Node3D, slot: int):
	_set_in(bike, slot)
	var hub: Vector3 = bike.global_transform * Vector3(0, .5, BIKE.FRONT_HUB)
	sound("click", hub)
	FX.stars(self, hub + Vector3.UP * .1)
	var rock := bike.create_tween()      # it rocks once in the stand and holds
	rock.tween_property(bike.tilt, "rotation:x", -.045, .07).set_ease(Tween.EASE_OUT)
	rock.tween_property(bike.tilt, "rotation:x", 0.0, .26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if bike == own: day.own = slot
	else:
		var g = guests[bike.owner_id]
		g.row.at = "parked"
		g.row.slot = slot
		g.tag.ribbon_on = false
	_save()

func _free_slots() -> Array:
	var used := RULES.taken(day)
	for h in hands.values():      # the place of a bike she has just taken out is free again
		if guests.has(h.bike.owner_id): used.erase(int(guests[h.bike.owner_id].row.slot))
	for m in _rolling: used.append(int(m.slot))
	return range(site.stand.slots.size()).filter(func(i): return i not in used)

func _bring(p: Node3D, g: RefCounted):
	var push = hands[p]
	if push.bike != g.bike:
		g.wrong_bike()
		sound("not_mine", g.who.global_position)
		return
	hands.erase(p)
	push.let_go()
	var at: Vector3 = g.who.global_position
	var spot: Vector2 = g.who.flat() - SITE.STAND.TOWARD * .74      # between them and the stands
	_roll_to(g.bike, Transform3D(Basis(Vector3.UP, heading(SITE.STAND.ALONG)), site.point(spot)), .8, -1)
	g.right_bike()
	if day.get("story", false): HELPERS.credit(content.main, p, RULES.QUEST, "Returned %s's bike" % g.first_name())
	sound("match", at)
	FX.hearts(self, at + Vector3.UP * (g.who.sign_y - .15), 5)
	FX.stars(self, g.bike.saddle())
	if content.friends: content.friends.add(g.row.id, FRIENDSHIP, "valet")
	_save()

# --- what Use does ----------------------------------------------------------------------------------------------------------------
func _look(p: Node3D):
	_targets.erase(p)
	if act not in ["come", "back"] or not is_instance_valid(p) or gap(p) > SITE.NEAR or jobs.busy(p): return
	if str(p.mode) != "walk":
		if absf(p.speed) < 4.0 and gap(p) < 9.0: _targets[p] = {"kind": "walk", "line": "F to get off and help"}
		return
	if hands.has(p):
		var push = hands[p]
		if push.held < 1.0: return
		for g in guests.values():
			if g.at == At.WAITING: _offer(p, "give", "F to give %s this bike" % g.first_name(), g.who.global_position, OWNER_M, g)
		if _targets.has(p): return
		for i in _free_slots(): _offer(p, "park", "F to park it here", site.stand.slots[i] * Vector3(0, 0, 1.25), PARK_M, null, i)
		return
	for g in guests.values():
		if g.at == At.ASKING: _offer(p, "cut", "F to cut the ribbon", (g.who.global_position + g.bike.global_position) * .5, OWNER_M, g)
		elif g.bike_waits():
			if g.row.job == "soft": _offer(p, "pump", "F to pump up the tire", g.bike.global_transform * Vector3(0, 0, -.45), TAKE_M, g)
			elif g.row.job == "wet": _offer(p, "wipe", "F to wipe the saddle", g.bike.saddle(), TAKE_M, g)
			else: _offer(p, "take", "F to take the handlebars", g.bike.global_position, TAKE_M, g)
		elif act == "back" and g.row.at == "parked" and not _held(g.bike):
			_offer(p, "take", "F to take the handlebars", g.bike.global_transform * Vector3(0, 0, .95 * g.bike.size), 1.55, g)
		if g.dog_waits(): _offer(p, "pet", "F to pet Biscuit" if g.cast().has("dog") else "F to pet the wet dog", g.dog.global_position, DOG_M, g)
	if act == "come" and int(day.own) < 0 and not _held(own): _offer(p, "take", "F to take the handlebars", own.global_position, TAKE_M)

# The nearest thing wins, and what she faces counts as nearer.
func _offer(p: Node3D, kind: String, line: String, spot: Vector3, reach: float, g = null, slot := -1):
	var to := (spot - p.global_position).slide(Vector3.UP)
	var d := to.length()
	if d > reach: return
	var score := d - .7 * (to.normalized().dot(-p.global_basis.z) if d > .1 else 1.0)
	if _targets.has(p) and float(_targets[p].score) <= score: return
	_targets[p] = {"kind": kind, "line": line, "guest": g, "slot": slot, "score": score}

func _press(p: Node3D) -> bool:
	var frame := Engine.get_process_frames()
	if _pressed.get(p, -1) == frame: return true
	_pressed[p] = frame
	if jobs.busy(p):
		jobs.press(p)
		return true
	var t: Dictionary = _targets.get(p, {})
	if t.is_empty(): return hands.has(p)      # with full hands nothing else answers
	_targets.erase(p)
	look_again()
	match t.kind:
		"walk": p.mode = "walk"
		"take": _take(p, t.guest.bike if t.guest else own)
		"park": _park(p, t.slot)
		"give": _bring(p, t.guest)
		"cut": jobs.cut(p, t.guest)
		"pump": jobs.pump(p, t.guest)
		"wipe": jobs.wipe(p, t.guest)
		"pet": jobs.pet(p, t.guest)
	return true

# Main asks for player 1. In a save from the middle of the chapter this is also how the day begins.
func use(p: Node3D) -> bool:
	if not _available() or blocked(): return false
	if act == "":
		if not story_step() or gap(p) > START_M: return false
		begin()
		return true
	if act == "gold":
		evening.skip()
		return true
	return active() and _press(p)

func prompt() -> String:
	if not _available() or blocked(): return ""
	if act == "": return "F to help Mary at the stand" if story_step() and gap(rider()) < START_M and not evening.covering() else ""
	return _line(rider()) if active() else ""

func _line(p: Node3D) -> String:
	if act == "gold": return ""
	if jobs.busy(p): return jobs.line(p)
	return str(_targets[p].line) if _targets.has(p) else ""

# Players 2 and up press their own Use and read their own line at the bottom of their view.
func _other_players():
	var coop = content.main.get("coop")
	if coop == null: return
	for m in coop.members:
		var q: Node3D = m.rider
		if not is_instance_valid(q) or gap(q) > SITE.NEAR + 4.0: continue
		if q._ijp("use"): _press(q)
		var line := _line(q)
		if line != "":
			m.note = line.replace("F to ", "X to ")
			m.note_t = .3

# --- helping the eye -----------------------------------------------------------------------------------------------------------------
# A soft patch of light: round the bike that waits to be rolled away, or at the free stand she is about to use. Walking
# along the row, the ribbon on the nearest saddles shows itself.
func _light_up():
	if not is_instance_valid(_ring):
		_ring = MeshInstance3D.new()
		var sheet := PlaneMesh.new()
		sheet.size = Vector2(1.0, 2.3)
		_ring.mesh = sheet
		_ring.material_override = ShaderMaterial.new()
		_ring.material_override.shader = preload("res://content/valet/spot.gdshader")
		_ring.set_instance_shader_parameter("size", sheet.size)
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_ring)
	var pose = null
	var p := rider()
	var t: Dictionary = _targets.get(p, {})
	if t.get("kind", "") == "park": pose = site.stand.slots[t.slot]
	elif t.get("kind", "") == "take" and act == "back": pose = t.guest.bike.global_transform      # this one, not its neighbor
	elif act == "come" and not hands.has(p) and not jobs.busy(p):
		if int(day.own) < 0 and not _held(own): pose = own.global_transform
		else:
			for g in guests.values(): if g.bike_waits(): pose = g.bike.global_transform
	_ring.visible = pose != null
	if pose != null: _ring.global_transform = Transform3D((pose.basis as Basis).orthonormalized(), pose.origin + Vector3.UP * .04)
	if act != "back": return
	for g in guests.values():
		if g.row.at != "parked" or g.tag == null: continue
		var behind: Vector3 = g.bike.global_transform * Vector3(0, 0, .8)
		g.tag.ribbon_on = g.misses >= 2 or riders().any(func(q): return q.global_position.distance_squared_to(behind) < 6.8)

func _freewheel(p: Node3D):      # one click every half turn of the wheel
	var n := int(hands[p].rolled / .55)
	if int(_clicks.get(p, 0)) == n: return
	_clicks[p] = n
	sound("freehub_click", hands[p].bike.global_position, -9.0)

# The same people live in town. While they are here, they are only here.
func _hide_doubles():
	for id in guests:
		for one in [id, RULES.CAST[id].get("with", "")]:
			var twin = content.npcs.get(one)
			if is_instance_valid(twin) and twin.visible:
				twin.hide()
				twin.set_meta("at_valet", true)
				twin.set_meta("on_river_ride", true)      # nobody talks to somebody who is not there

func _let_doubles_go():
	if content == null: return
	for twin in content.npcs.values():
		if is_instance_valid(twin) and twin.has_meta("at_valet"):
			twin.remove_meta("at_valet")
			twin.remove_meta("on_river_ride")
			twin.show()

# --- hooks ------------------------------------------------------------------------------------------------------------------------------
func instruction() -> String:
	if act == "gold": return "The rack is full"
	if act == "come":
		if int(day.own) < 0: return "Roll your own bike into the rack"
		for g in guests.values(): if g.at in [At.ASKING, At.CUTTING]: return "Cut a ribbon for %s" % g.first_name()
		for g in guests.values():
			if g.bike_waits() or hands.values().any(func(h): return h.bike == g.bike and g.row.at == "away"): return "Park %s's bike where you like" % g.first_name()
		return "Somebody is riding this way"
	if act == "back":
		for g in guests.values(): if g.at == At.WAITING: return "Find the bike with %s's ribbon" % g.first_name()
		return "They are on their way back"
	return "Everybody rode home" if act == "done" else "Help Mary at the bike valet"

func marks() -> Array:
	if active() and gap(rider()) < 30.0: return []      # she can see it from here
	var at = content.place("story:bike_valet")
	return [{"position": at, "xz": Vector2(at.x, at.z), "label": "Bike Valet"}] if at is Vector3 else []

# One more answer in Mary's talk on the days when the stand is open (content.gd show_node).
func choices(id: String) -> Array:
	return [["Help at the stand", begin_open]] if id == MARY and open_today() else []

func guidance_progress() -> Dictionary:
	return {"visible": false}

func sound(event: String, at = null, db := 0.0, pitch := 1.0):
	if SOUNDS.has(event): SOUNDS.play(self, event, at, db, pitch)
	elif has_node("/root/Audio"): get_node("/root/Audio").play_event(event, at, db, pitch)
