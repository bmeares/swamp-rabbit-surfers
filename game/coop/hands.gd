extends Node
# What the friends on this screen do with their own X: the bell on wheels, on foot a wave that somebody returns, and beside a
# trishaw the hop into its seat (player/carry.gd). While anybody sits in such a seat, player 1 too, coop/seat.gd has their
# buttons. The words for all of it stand on a small card in the friend's own part of the picture.
const SEAT := preload("res://coop/seat.gd")
const POSES := preload("res://coop/seat_poses.gd")
const ROADSIDE := preload("res://coop/roadside.gd")
const STRIP := preload("res://coop/hint_strip.gd")
const SNAPSHOT := preload("res://coop/snapshot.gd")
const CARRY := preload("res://player/carry.gd")
const HELLOS := preload("res://content/hellos.gd")
const TURN := preload("res://content/turn_head.gd")
const STORY := preload("res://content/story_helpers.gd")
const LOOK_S := .25
const HAIL := 9.0            # m to whoever is meant by a wave on foot
const HAIL_RIDING := 17.0
const WAVE_S := 1.8
const FIRST_S := 9.0         # s his first two buttons are shown after he has joined
const WAVES_TOLD := 2        # after so many waves he knows
const BUNCHES := 3           # a day find their way into the gift bag
const OFFER_SEAT := [["use", "Hop in"]]
const OFFER_WAVE := [["use", "Wave"]]
const OFFER_PET := [["use", "Pet the dog"]]
const FIRST := [["use", "Bell"], ["cycle_mode", "Change ride"]]
var coop: Node
var snapshot := SNAPSHOT.new()
var picked: Array = []       # the flowers in the passenger's hand
var _layer := CanvasLayer.new()
var _of := {}                # rider -> {strip, seat, wave, first, waves, offer}
var _t := 0.0
var _waving := {}            # neighbor -> until when (msec) they look at whoever waved
var _again := []             # [passenger, host]: they sat together when a trip over the map began

func _init(of: Node):
	coop = of
	name = "Hands"

func _ready():
	_layer.layer = 3
	add_child(_layer)
	add_child(snapshot)

# From coop.gd in every physics step. open: no menu, no scene, no talk is up.
func tick(dt: float, open: bool):
	_t -= dt
	var look := _t <= 0.0
	if look:
		_t = LOOK_S
		_look_away()
		_prepare()
	open = open and not get_tree().paused
	if not _again.is_empty() and not coop.main.travel_pending: _sit_again()
	var host: Node3D = coop.main.me()
	if host and (_sits(host) or _of.has(host)): _serve(host, dt, look, open)
	for m: Dictionary in coop.members:
		if is_instance_valid(m.rider): _serve(m.rider, dt, look, open)
	if look: _place_cards()

# What the seat of a trishaw needs, a small piece with every look, so that nobody has to wait for it when he hops in.
func _prepare():
	if coop.members.is_empty(): return
	for r: Node3D in [coop.main.me()] + coop.riders():
		if is_instance_valid(r) and not POSES.install(r): return
	ROADSIDE.draw(str(coop.main.env.season))

func _exit_tree():
	ROADSIDE.settle()        # a thread may still be drawing flowers

# A trip over the map takes everybody out of the seat (main.gd): whoever left together also arrives together.
func _sit_again():
	for pair: Array in _again:
		if not is_instance_valid(pair[0]) or not is_instance_valid(pair[1]): continue
		var r: Node3D = pair[0]
		var host: Node3D = pair[1]
		if r.mode == "walk" and not r.parked and host.mode == "trishaw" and not host.parked and not CARRY.taken(host) \
				and r.global_position.distance_to(host.global_position) < 15.0: CARRY.board(r, host)
	_again.clear()

# Parties have their own buttons.
func rest():
	_again.clear()
	for r in _of.keys(): forget(r)

func forget(r):
	if not _of.has(r): return
	var h: Dictionary = _of[r]
	if is_instance_valid(h.seat): h.seat.leave()
	h.strip.queue_free()
	_of.erase(r)

func _sits(r: Node3D) -> bool:
	return is_instance_valid(r.carried_by) and r.carried_by.mode == "trishaw"

func _serve(r: Node3D, dt: float, look: bool, open: bool):
	if not _of.has(r):
		var strip := STRIP.new()
		_layer.add_child(strip)
		_of[r] = {"strip": strip, "seat": null, "wave": 0.0, "first": FIRST_S, "waves": 0, "offer": []}
	var h: Dictionary = _of[r]
	var guest: bool = r.coop_index > 0
	if _sits(r):
		if not is_instance_valid(h.seat):
			h.seat = SEAT.new(self, r)
			add_child(h.seat)
		h.seat.tick(dt, open)
		h.strip.put(h.seat.words, guest)
		return
	if is_instance_valid(h.seat):
		if coop.main.travel_pending: _again.append([r, h.seat.host])
		h.seat.leave()
		h.seat = null
	if not guest:
		h.strip.put([])
		return
	if h.wave > 0.0: _keep_waving(r, h, dt)
	if not open or r.parked or r.afloat or r.indoors or r.house_view:
		h.strip.put([])
		return
	if h.first > 0.0 and r.mode != "walk": h.first -= dt
	if r._ijp("use"): _use(r, h)
	if look: h.offer = _offer(r, h)
	h.strip.put([] if coop.split_active() and r.selector and r.selector.visible else h.offer, guest)

func _offer(r: Node3D, h: Dictionary) -> Array:
	if offers_seat(r): return OFFER_SEAT
	if not _line(r).is_empty(): return _line(r)
	var job := STORY.action(coop.main, r, false)
	if job != "": return [["use", job]]
	var home: Node = coop.main.get_node_or_null("Home")
	if home and home.guest_door(r) and get_node("/root/Events").christmas.prompt(r) == "": return [["use", "Go inside together"]]
	var door: Array = _doors().friend_offer(r) if _doors() else []
	if not door.is_empty(): return door
	if get_node("/root/Crowd").dogs.prompt(r) != "": return OFFER_PET
	if r.mode == "walk": return OFFER_WAVE if h.waves < WAVES_TOLD and h.wave <= 0.0 and _whom(r, HAIL * .7) != "" else []
	return FIRST if h.first > 0.0 else []

# A line in the water, or Frank's rod, where he stands (interact/fishing/).
func _line(r: Node3D) -> Array:
	var fishing: Node = coop.main.get_node_or_null("Fishing")
	return fishing.friend_offer(r) if fishing else []

# The front doors of the town, if there are any (content/doorstep.gd).
func _doors() -> Node:
	return coop.main.lifestyle.doorstep if coop.main.lifestyle else null

# True beside a free trishaw of somebody else on this screen, on foot.
func offers_seat(r: Node3D) -> bool:
	if r.mode != "walk" or r.parked or r.carried_by != null: return false
	for other: Node3D in [coop.main.me()] + coop.riders():
		if other and other != r and other.mode == "trishaw" and not CARRY.taken(other) and other.carried_by == null \
				and other.global_position.distance_to(r.global_position) <= CARRY.RANGE: return true
	return false

# Player 1's X belongs to the seat while she sits in it, and at the moment she hops in (main.gd asks before anything else).
func has_her(p: Node3D) -> bool:
	return _sits(p) or (Input.is_action_just_pressed("use") and offers_seat(p))

# Her line at the bottom: in the seat the card with the buttons stands there instead.
func her_line(p: Node3D, usual: String) -> String:
	return "" if _sits(p) else "\nF: Hop in" if offers_seat(p) else usual

func _use(r: Node3D, h: Dictionary):
	if offers_seat(r) or not _line(r).is_empty() or get_node("/root/Events").christmas.prompt(r) != "": return    # the seat; a line in the water; a present on the porch
	h.first = 0.0
	if STORY.action(coop.main, r, true) != "":
		h.offer = _offer(r, h)
		return
	var home: Node = coop.main.get_node_or_null("Home")
	if home and home.guest_door(r):
		home.enter_home()
		return
	var street := get_node("/root/Crowd")
	if (_doors() and _doors().use(r)) or street.dogs.use(r): return
	if r.mode != "walk":
		var audio := get_node_or_null("/root/Audio")
		if audio and audio.ring_bell(r):
			r.rumble.give("bell")
			answer(r, HAIL_RIDING)
		return
	h.wave = WAVE_S
	h.waves += 1
	var who := answer(r, HAIL)
	if who == null: street.hello.heard(r)      # somebody in the street waves back
	if who and absf(r.speed) < .6: r._face(atan2(r.global_position.x - who.global_position.x, r.global_position.z - who.global_position.z))

# The arm goes up as soon as he stands, and comes down when he walks on.
func _keep_waving(r: Node3D, h: Dictionary, dt: float):
	h.wave -= dt
	var stands: bool = r.mode == "walk" and not r.parked and not r.afloat and Vector2(r.velocity.x, r.velocity.z).length_squared() < .4
	if stands and h.wave > 0.0:
		if r.hold_clip == "": r.hold_clip = "wave"
	elif r.hold_clip == "wave": r.hold_clip = ""

# --- the neighbors ----------------------------------------------------------------------------------------------------------------
func _friends() -> Node:
	return get_tree().get_first_node_in_group("friends")

# Who is meant: the nearest neighbor, rather one in front of him than one behind his back.
func _whom(r: Node3D, reach: float) -> String:
	var content: Node = coop.main.content
	if content == null: return ""
	var ahead := -r.global_basis.z
	var best := ""
	var least := reach
	for id: String in content.npcs:
		var n: Node3D = content.npcs[id]
		var way := n.global_position - r.global_position
		if absf(way.y) > 5.0 or absf(way.x) > reach or absf(way.z) > reach or not n.visible or n.get_meta("talking", false) or n.has_meta("on_river_ride"): continue
		var d := way.length() * (1.0 if way.dot(ahead) > 0.0 else 1.6)
		if d >= least: continue
		least = d
		best = id
	return best

# Whoever is meant turns round and waves back, with a word if they have not called out to anybody lately (content/hellos.gd).
func answer(r: Node3D, reach: float) -> Node3D:
	var id := _whom(r, reach)
	var friends := _friends()
	if id == "" or friends == null or friends.hellos == null: return null
	var n: Node3D = friends.content.npcs[id]
	var now := Time.get_ticks_msec()
	n.set_meta("waved", now + HELLOS.WAVE_MS)
	n.set_meta("hailing", r)
	_waving[id] = now + HELLOS.WAVE_MS
	if now < int(friends.hellos._next.get(id, 0)): return n
	for v: Dictionary in friends.hellos._views:
		if v.rider != r or v.left > 0.0: continue
		var words: String = friends.small_talk.passing(id)
		if words == "": break          # somebody who only waves
		friends.hellos._next[id] = now + HELLOS.AGAIN_MS
		friends.hellos._speak(v, id, words)
		_waving.erase(id)              # the card sees to the rest
		break
	return n

func _look_away():
	if _waving.is_empty(): return
	var friends := _friends()
	for id: String in _waving.keys():
		if Time.get_ticks_msec() < _waving[id]: continue
		_waving.erase(id)
		var n = friends.content.npcs.get(id) if friends and friends.content else null
		if is_instance_valid(n) and n.has_meta("hailing") and not friends.hellos._views.any(func(v): return v.id == id and v.left > 0.0): n.remove_meta("hailing")

# --- for the two in the trishaw --------------------------------------------------------------------------------------------------
# Both look into the lens at the end of the passenger's arm, and it clicks once they do.
func picture(r: Node3D, host: Node3D):
	var heads := []
	for who: Node3D in [r, host]:
		TURN.look(who, host.to_global(SNAPSHOT.FROM))
		heads.append_array(who.find_children("TurnHead", "SkeletonModifier3D", true, false))
	var t := 0.0
	var taken := false
	while t < 1.6 and is_instance_valid(host) and is_instance_valid(r) and r.carried_by == host:
		for head: SkeletonModifier3D in heads: head.at = host.to_global(SNAPSHOT.FROM)
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if t < .7 or taken: continue
		taken = true
		snapshot.take(host, _layer, coop.room_of.bind(r))
	for head in heads:
		if is_instance_valid(head): head.at = Vector3.INF

func _posies() -> Dictionary:
	var save: Dictionary = coop.main.save
	var day: int = coop.main.env.day
	var row = save.get("trishaw_flowers")
	if not row is Dictionary or int(row.get("day", -1)) != day:
		row = {"day": day, "n": 0}
		save.trishaw_flowers = row
	return row

func room_for_flowers() -> bool:
	return int(_posies().n) < BUNCHES

# A whole bunch: it goes into her gift bag, for a neighbor or for the vase on her table (home/vases.gd).
func keep_bunch():
	picked.clear()
	var friends := _friends()
	if friends == null or not room_for_flowers(): return
	var row := _posies()
	row.n = int(row.n) + 1
	friends.add_gift("wildflowers")
	var home: Node = coop.main.get_node_or_null("Home")
	if home: home.state().bunch = "mixed"       # a bit of everything
	friends._toast("On the way · Friendship gift", friends.gift_name("wildflowers"))
	friends.content.commit("")

# --- where the cards stand --------------------------------------------------------------------------------------------------------
func _place_cards():
	var row := 0
	for r: Node3D in _of:
		if not is_instance_valid(r): continue
		var strip: Control = _of[r].strip
		var corner := Vector2.INF
		if r.coop_index > 0 and not coop.split_active():     # everybody in one picture: over the friends' lines, lower left
			corner = Vector2(20.0, coop.lines_top() - (row + 1) * (strip.TALL + 8.0))
			if strip.visible: row += 1
		strip.place(coop.room_of(r), corner)
