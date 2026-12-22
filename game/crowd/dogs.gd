extends Node
# X at a dog: she gets down to it and strokes its head, the tail goes, and the wildlife page counts one more. Every dog in the
# street: on a leash with somebody, alone in a front yard (crowd.gd), or with a neighbor (world/wildlife.gd). For every rider
# on this screen; from the saddle she steps off for it.
const HANDS = preload("res://content/handwork/body.gd")
const FX = preload("res://content/handwork/fx.gd")
const JOY = preload("res://crowd/dog_joy.gd")
const STEP_OFF = preload("res://content/step_off.gd")
const PROMPT := "F to pet %s"
const REACH := 2.0           # m from her to the dog
const AWAY := 6.0            # m: player 1 has gone on a trip and taken her along
const REACH_LIST := 3.2      # m, from the list of things to do
const NEARER := 1.5          # m, with somebody there she could talk to: only if the dog is the nearer of the two
const ARM := 0.52            # m from her to its head
const PET_S := 2.4
const GLAD_S := 1.5          # s its dance goes on afterwards ("happy", for as long as it has the meta "petted": breeds.gd)
const DOWN := Vector2(.28, .55)   # s: down on her knees after, up again before the end
const AGAIN_S := 1.2
const TELL_S := 4.0          # s: so long its person waits with what they have to say, if somebody else is still talking
const NAMES := ["Waffles", "Moose", "Clementine", "Banjo", "Olive", "Huck", "Peanut", "Maple", "Rufus", "Dolly", "Hazel", "Tater", "Juniper", "Cricket", "Boomer", "Pickle"]
var crowd: Node3D
var _pets := {}              # rider -> {dog, a, body, off, away: from it to her, t, y, stroked}
var _rest := {}              # rider -> s until she may pet again
var _tell := {}              # rider -> [the dog she has just let go of, s left]

func _ready():
	name = "Dogs"

func prompt(r: Node3D) -> String:
	var found := _find(r)
	if found.is_empty(): return ""
	var id: String = found.dog.get_meta("of", "")       # a neighbor's dog, and she has met them: she knows its name
	return PROMPT % (found.dog.get_meta("called", "the dog") if id != "" and crowd.main.content.friends.has_met(id) else "the dog")

func use(r: Node3D) -> bool:
	var found := _find(r)
	if found.is_empty(): return false
	_begin(r, found.dog, found.a)
	return true

func busy(r: Node3D) -> bool: return _pets.has(r)

# "Pet a dog" in the list of things to do (content/actions.gd): the list is still open when it asks.
func near(r: Node3D) -> bool: return not _nearest(r, REACH_LIST).is_empty()

func start(r: Node3D):
	var found := _nearest(r, REACH_LIST)
	if not found.is_empty(): _begin(r, found.dog, found.a)

func clear():
	for r in _pets.keys(): _end(r)

# A trip takes her away this very moment (main.gd).
func let_go(r: Node3D):
	if _pets.has(r): _end(r)

func _physics_process(dt: float):
	for r in _rest.keys():
		_rest[r] -= dt
		if _rest[r] <= 0.0: _rest.erase(r)
	for r in _tell.keys():
		_tell[r][1] -= dt
		if _tell[r][1] <= 0.0 or not is_instance_valid(r) or not is_instance_valid(_tell[r][0].dog) or _neighbor_says(r, _tell[r][0]): _tell.erase(r)
	for r in _pets.keys(): _step(r, dt)

# --- which dog ----------------------------------------------------------------------------------------------------------------
# {dog, a: its agent, {} for a neighbor's}; {} = none for her now.
func _find(r: Node3D) -> Dictionary:
	if _rest.has(r) or Vector2(r.velocity.x, r.velocity.z).length() > (2.5 if r.mode == "walk" else 1.0) or not crowd.hello._free(r): return {}
	var best := _nearest(r, REACH)
	if best.is_empty(): return best
	var content = crowd.main.get("content")
	var who: String = content.nearby_speaker(r) if is_instance_valid(content) else ""
	var least: float = best.dog.global_position.distance_to(r.global_position)
	if who != "" and (least > NEARER or least > content.npcs[who].global_position.distance_to(r.global_position)): return {}      # people first
	return best

func _nearest(r: Node3D, least: float) -> Dictionary:
	if _pets.has(r) or r.parked or r.get("afloat") or r.mode in ["plane", "jetpack"]: return {}
	var here := r.global_position
	var best := {}
	for a: Dictionary in crowd.near_list:
		if a.type not in ["dog", "yarddog"] or a.node == null or a.dead or a.hidden or a.shop != null: continue
		var dog: Node3D = crowd.hello.dog_of(a)
		if dog == null or dog.global_position.distance_to(here) >= least: continue
		least = dog.global_position.distance_to(here)
		best = {"dog": dog, "a": a}
	var wild = crowd.main.get("wildlife")
	if is_instance_valid(wild):
		for id in wild.dogs:
			var e: Dictionary = wild.dogs[id]
			if not e.node.visible or e.node.global_position.distance_to(here) >= least: continue
			least = e.node.global_position.distance_to(here)
			best = {"dog": e.node, "a": {}}
	for dog: Node3D in get_tree().get_nodes_in_group("dogs"):       # somebody's guest (content/handwork/visitor.gd)
		if not dog.is_visible_in_tree() or dog.global_position.distance_to(here) >= least: continue
		least = dog.global_position.distance_to(here)
		best = {"dog": dog, "a": {}}
	return best

# --- down to it ---------------------------------------------------------------------------------------------------------------
func _begin(r: Node3D, dog: Node3D, a: Dictionary):
	var off := STEP_OFF.new()
	off.off(r)
	var away := r.global_position - dog.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > .05 else -dog.global_basis.z
	var person := _person(dog, a)
	if person:       # not through them: to the other side of the leash
		var owner_at: Vector3 = person.global_position - dog.global_position
		owner_at.y = 0.0
		var between := owner_at.normalized().signed_angle_to(away, Vector3.UP)
		if absf(between) < .9: away = owner_at.normalized().rotated(Vector3.UP, .9 * (1.0 if between >= 0.0 else -1.0))
	_pets[r] = {"dog": dog, "a": a, "person": person, "body": HANDS.new(), "off": off, "away": away, "t": 0.0, "stroked": false, "said": person == null or not a.is_empty(), "how": stoop(dog)}
	dog.set_meta("petted", true)
	r.parked = true
	r.set_meta("brief", true)       # one picture for two riders is not divided for this (coop/shared_view.gd)
	var joy := JOY.of(dog)
	if joy: joy.please(PET_S + 1.5)

func _step(r, dt: float):
	var w: Dictionary = _pets[r]
	if not is_instance_valid(r) or not is_instance_valid(w.dog) or not w.dog.is_inside_tree() or w.dog.global_position.distance_to(r.global_position) > AWAY or w.t > .2 and not crowd.hello._free(r):
		_end(r)
		return
	w.t += dt
	_stay(w, .5)
	r.velocity = Vector3.ZERO
	r.speed = 0.0
	var ease_ := 1.0 - exp(-10.0 * dt)
	var to_her := atan2(-w.away.x, -w.away.z)       # it turns to her
	if w.a.is_empty() or w.a.node != w.dog: w.dog.global_rotation.y = lerp_angle(w.dog.global_rotation.y, to_her, ease_ * .7)
	else: w.a.yaw = lerp_angle(w.a.yaw, to_her, ease_ * .7)
	var spot: Vector3 = w.dog.global_position + w.away * w.how[0]         # its person may take one more step
	if not w.has("y") and w.t > .3:
		var floor_: Vector3 = crowd.main.ground(Vector2(spot.x, spot.z), false, true, r.global_position.y)
		w.y = floor_.y if floor_.is_finite() else r.global_position.y
	r.global_position = r.global_position.lerp(Vector3(spot.x, w.get("y", r.global_position.y), spot.z), ease_)
	var to: Vector3 = w.dog.global_position - r.global_position
	if Vector2(to.x, to.z).length() > .15: r._face(lerp_angle(r.rotation.y, atan2(-to.x, -to.z), ease_))
	var body: RefCounted = w.body
	if not body.attached() and w.t < PET_S:
		if is_instance_valid(r.rider_skel): body.attach(r.rider_skel)       # her walking body is there a step later
		return
	var down: bool = w.t > DOWN.x and w.t < PET_S - DOWN.y
	body.drop = w.how[1] if down else 0.0
	body.lean = w.how[2] if down else 0.0
	if down: body.reach("L", _head(w.dog) + r.global_basis.x * .05 * sin(w.t * 13.0) + Vector3.UP * .03, (Vector3.DOWN * .8 - r.global_basis.z).normalized())
	else: body.rest()
	if not w.stroked and w.t > .75:
		w.stroked = true
		_stroke(r, w)
	if w.stroked and not w.said: w.said = _neighbor_says(r, w)
	if w.t >= PET_S and (body.idle() or w.t > PET_S + .6): _end(r)

func _stroke(r: Node3D, w: Dictionary):
	var at: Vector3 = w.dog.global_position + Vector3.UP * .78
	FX.hearts(crowd, at, 6)
	crowd.hello._audio("play_event", ["dog_bark", at, -10.0, 1.12])
	if r.rumble: r.rumble.give("find")
	_count(at)
	if w.a.is_empty(): return
	var called: String = NAMES[int(w.a.id) % NAMES.size()]
	crowd.hello.owner_says(w.a, r, called)

# A neighbor knows what their dog thinks of it (street_hellos.json). True: said, or there is nothing left to say; false: the
# hello from a moment ago can still be read.
func _neighbor_says(r: Node3D, w: Dictionary) -> bool:
	var id: String = w.dog.get_meta("of", "")
	var h: Node = crowd.hello._hellos()
	var words: String = crowd.hello._words({}, "petted:" + id)
	if words == "" or h == null or not is_instance_valid(w.person): return true
	if not h.stranger(r, w.person, words, 2.0, h.friends.npc_name(id)): return false
	crowd.hello._said.append(words)
	return true

# Who holds the leash; null: nobody.
func _person(dog: Node3D, a: Dictionary) -> Node3D:
	if not a.is_empty(): return a.node if a.node != dog else null
	var content = crowd.main.get("content")
	return content.npcs.get(dog.get_meta("of", "")) if is_instance_valid(content) else null

# Whoever is out with it waits.
func _stay(w: Dictionary, secs: float):
	if not w.a.is_empty(): w.a.pause = maxf(w.a.pause, secs)
	elif is_instance_valid(w.person): w.person.set_meta("wait", maxf(w.person.get_meta("wait", 0.0), secs))

func _settle(dog):
	if is_instance_valid(dog) and not _pets.values().any(func(w): return is_same(w.dog, dog)): dog.remove_meta("petted")

func _end(r):
	var w: Dictionary = _pets[r]
	_pets.erase(r)
	w.body.release()
	w.off.on()
	_stay(w, GLAD_S)
	if is_inside_tree(): get_tree().create_timer(GLAD_S).timeout.connect(_settle.bind(w.dog))
	else: _settle(w.dog)
	if is_instance_valid(r):
		if w.stroked and not w.said: _tell[r] = [w, TELL_S]
		r.parked = false
		r.remove_meta("brief")
		_rest[r] = AGAIN_S

# How she gets down to a dog of this size: [m from her to the middle of it, how far down, how far forward (handwork/body.gd)].
static func stoop(dog: Node3D) -> Array:
	var top := dog.global_transform.affine_inverse() * _head(dog, true)
	var low := clampf((.66 - top.y) / .2, 0.0, 1.0)
	return [absf(top.z) + ARM - .04 * low, .42 + .13 * low, .46 + .30 * low]

# The top of its head, between the ears, wherever the clip has it, or where it is when it just stands there.
static func _head(dog: Node3D, stands := false) -> Vector3:
	for sk: Skeleton3D in dog.find_children("*", "Skeleton3D", true, false):
		var head := maxi(sk.find_bone("head"), sk.find_bone("Head"))
		var ears := [maxi(sk.find_bone("ear.L"), sk.find_bone("Ear1.L")), maxi(sk.find_bone("ear.R"), sk.find_bone("Ear1.R"))]
		if head < 0 or ears.min() < 0: continue
		var top := (sk.get_bone_global_rest(ears[0]).origin + sk.get_bone_global_rest(ears[1]).origin) * .5
		return sk.global_transform * (top if stands else sk.get_bone_global_pose(head) * (sk.get_bone_global_rest(head).affine_inverse() * top))
	return dog.global_transform * Vector3(0, .6, -.17)

# The wildlife page: "Dogs petted" (ui/journal.gd). The first one is a sighting as well.
func _count(at: Vector3):
	var ix := get_node_or_null("/root/Interact")
	if ix == null or ix.explore == null or not ix.explore.bind(): return
	ix.explore.sightings.stamp("dog", at)
	var page: Dictionary = ix.explore.journal().species.get("dog", {})
	page.petted = int(page.get("petted", 0)) + 1
