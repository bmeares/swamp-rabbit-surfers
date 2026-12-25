extends Node
# The hello in passing. One at a time: the nearest neighbor ahead of her says something, in a card over their head that can be
# read before she is there and stays for at least STAY seconds. Everybody else within a few steps turns, waves once and goes on
# with what they were doing (attend(), asked by content.gd _wander). After a talk they call one more thing after her.
# Four looks a second; between them only the card that is up follows its head. Every rider on this screen has a card.
# A view: {rider, card, id: who speaks, left: seconds to read, quiet: seconds until the next hello, last: where the rider was,
# busy: looks in a row with a menu or a scene up}.
# It is the smallest voice on the screen (ui/ui_layout.gd): nobody calls out while something else is being said, and a card
# goes when its speaker is out of the picture.
const CARD = preload("res://ui/speech_card.gd")
const LAYOUT = preload("res://ui/ui_layout.gd")
const LOOK_S := 0.25
const AHEAD_S := 2.5        # they speak this long before she reaches them
const NEAR := 7.0           # m on foot or standing still
const FAR := 42.0
const STAY := 2.8           # s a card stays, longer for long words
const PAUSE := 1.6          # s of quiet between two hellos
const AGAIN_MS := 300000    # one neighbor does not call out again for five minutes
const WAVE_MS := 2300
const BESIDE := 4.6         # m: here they keep looking at her, she may want to talk
var friends: Node
var _layer: CanvasLayer
var _views: Array = []
var _next := {}             # npc id -> when they may call out again (msec)
var _t := 0.0

func _ready():
	name = "Hellos"
	_layer = CanvasLayer.new()
	_layer.name = "HelloCards"
	_layer.layer = 1        # over the split screens, under the HUD
	add_child(_layer)

func _process(dt: float):
	var m: Node = friends.main()
	if m == null: return
	_t -= dt
	if _t <= 0.0:
		_t = LOOK_S
		_look_around(m)
	for v in _views:
		if v.left > 0.0 or v.card.modulate.a > 0.0: _follow(v, dt)

# --- who speaks -----------------------------------------------------------------------------------------------------------
func _look_around(m: Node):
	var riders: Array = [m.me()] if m.me() else []
	if m.get("coop"): riders += m.coop.riders()
	for v in _views.duplicate():
		if not is_instance_valid(v.rider) or v.rider not in riders:
			_end(v)
			v.card.queue_free()
			_views.erase(v)
	for r in riders:
		if not _views.any(func(v): return v.rider == r):
			var card := CARD.new()
			_layer.add_child(card)
			_views.append({"rider": r, "card": card, "id": "", "left": 0.0, "quiet": 1.0, "last": r.global_position, "busy": 0})
	var busy := _busy(m)
	for v in _views:
		var at: Vector3 = v.rider.global_position
		var way: Vector3 = (at - v.last) / LOOK_S
		v.last = at
		v.busy = v.busy + 1 if busy else 0
		if v.left > 0.0:
			if v.busy > 1: v.left = 0.0   # not at the first look: a talk is still closing when they call after her
			continue
		v.quiet -= LOOK_S
		if v.quiet <= 0.0 and not busy and (LAYOUT.silent() or v.rider != m.me()): _greet(v, Vector3(way.x, 0.0, way.z))
	for id in friends.content.npcs:
		var n: Node3D = friends.content.npcs[id]
		if n.has_meta("waved") and not _views.any(func(v): return v.rider.global_position.distance_squared_to(n.global_position) < 625.0): n.remove_meta("waved")

func _busy(m: Node) -> bool:
	var c: Node = friends.content
	return get_tree().paused or get_node("/root/ControllerUI").blocks_gameplay() or c.sitting or c.photo_cam != null \
		or m.begin_pending or m.travel_pending or (m.cutscenes and m.cutscenes.active()) or (m.lifestyle and m.lifestyle.get("inside")) \
		or preload("res://ui/input_guard.gd").competition_active(m) or _story_speaks(m)

# A chapter has the word (content/voices.gd keeps the notes back as long as somebody speaks): two cards lay on each other.
func _story_speaks(m: Node) -> bool:
	var guide = m.lifestyle.get("guide") if m.get("lifestyle") else null
	var notes = guide.get("lore_notes") if guide else null
	return notes != null and Time.get_ticks_msec() < notes._wait_until

func _greet(v: Dictionary, way: Vector3):
	var speed := way.length()
	if speed > 40.0 or str(v.rider.mode) in ["plane", "jetpack"]: return
	var view := _view(v.rider)
	if view.is_empty(): return
	var at: Vector3 = v.rider.global_position
	var reach := clampf(NEAR + speed * AHEAD_S, NEAR, FAR)
	var c: Node = friends.content
	var near: Array = []
	for id in c.npcs:
		var n: Node3D = c.npcs[id]
		var to := n.global_position - at
		var d := to.length()
		if d > reach or absf(to.y) > 5.0 or not n.visible or n.get_meta("talking", false) or n.has_meta("on_river_ride") or c.gathering_crew(id): continue
		if speed > 3.0 and way.dot(to) < 0.55 * speed * d: continue      # beside or behind her already
		if Time.get_ticks_msec() < int(_next.get(id, 0)) or not view.cam.is_position_in_frustum(n.global_position + Vector3.UP * 1.5): continue
		near.append([d, id])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for who in near.slice(0, 3):
		if not _in_sight(view.cam, c.npcs[who[1]], v.rider): continue
		var words: String = friends.small_talk.passing(who[1])
		if words == "": continue        # somebody who only waves
		_next[who[1]] = Time.get_ticks_msec() + AGAIN_MS
		_speak(v, who[1], words)
		return

func _in_sight(cam: Camera3D, n: Node3D, rider: Node3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, n.global_position + Vector3.UP * 1.5)
	if rider is CollisionObject3D: q.exclude = [rider.get_rid()]
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.position.distance_to(q.to) < 1.0

func _speak(v: Dictionary, id: String, words: String):
	_end(v)
	v.id = id
	v.left = _reading(words)
	v.told = false
	if v.rider == friends.main().me(): LAYOUT.hello(v.left)
	v.card.put(friends.npc_name(id), words)
	friends.content.npcs[id].set_meta("hailing", v.rider)

func _reading(words: String) -> float:
	return maxf(STAY, 1.4 + words.length() * 0.05)

func speaking(id: String) -> bool:
	return _views.any(func(v): return v.id == id and v.left > 0.0)

# Her bell has reached this neighbor (crowd/hello.gd): they call back, unless they have called out to somebody lately.
func call_out(rider: Node3D, id: String) -> bool:
	for v in _views:
		if v.rider != rider or v.left > 0.0 or Time.get_ticks_msec() < int(_next.get(id, 0)): continue
		var words: String = friends.small_talk.passing(id)
		if words == "": return false
		_next[id] = Time.get_ticks_msec() + AGAIN_MS
		_speak(v, id, words)
		return true
	return false

# Somebody without a name (crowd/hello.gd) says something to this rider: the same card, when nobody else has it and she sees who
# it is. tall: how high above the node their head is. who: the name, when it is a neighbor after all (crowd/dogs.gd).
func stranger(rider: Node3D, node: Node3D, words: String, tall := 2.0, who := "") -> bool:
	for v in _views:
		if v.rider != rider: continue
		var view := _view(rider)
		if v.left > 0.0 or view.is_empty() or not view.cam.is_position_in_frustum(node.global_position + Vector3.UP * 1.5) or not _in_sight(view.cam, node, rider): return false
		_end(v)
		v.id = ""
		v.merge({"node": node, "tall": tall, "left": _reading(words), "told": false}, true)
		if rider == friends.main().me(): LAYOUT.hello(v.left)
		v.card.put(who, words)
		return true
	return false

func _end(v: Dictionary):
	var n = friends.content.npcs.get(v.id)
	if is_instance_valid(n) and n.has_meta("hailing"): n.remove_meta("hailing")
	if v.left > 0.0 and v.rider == friends.main().me(): LAYOUT.hello(0.0)
	v.left = 0.0
	v.quiet = PAUSE

# After a talk: a last word while the camera goes back. Whoever she talked with does not greet her again when she turns round.
func call_after(id: String, words: String):
	_next[id] = Time.get_ticks_msec() + AGAIN_MS
	var n = friends.content.npcs.get(id)
	if not is_instance_valid(n) or not n.visible: return
	n.set_meta("waved", Time.get_ticks_msec() + WAVE_MS)
	if words == "" or _views.is_empty() or n.global_position.distance_to(_views[0].rider.global_position) > 12.0: return
	_speak(_views[0], id, words)

# Somebody has something to say this very moment (content/mateo_race.gd), and everybody who plays on this screen sees it.
func say(id: String, words: String):
	for v in _views:
		_speak(v, id, words)
		v.told = true      # part of the story: the words wait at the edge until they have been read

# --- the card -------------------------------------------------------------------------------------------------------------------
func _follow(v: Dictionary, dt: float):
	if not is_instance_valid(v.rider):
		v.left = 0.0
		if is_instance_valid(v.card): v.card.modulate.a = 0.0
		return
	if v.left > 0.4 and not v.get("told", false) and v.rider == friends.main().me() and LAYOUT.busy(): v.left = 0.4
	if v.left > 0.0:
		v.left -= dt
		if v.left <= 0.0: _end(v)
	var card: Control = v.card
	card.modulate.a = move_toward(card.modulate.a, 1.0 if v.left > 0.0 else 0.0, dt * 6.0)
	var n = friends.content.npcs.get(v.id) if v.id != "" else v.get("node")
	var view := _view(v.rider)
	if not is_instance_valid(n) or not n.is_inside_tree() or view.is_empty():
		v.left = 0.0
		card.modulate.a = 0.0
		return
	var cam: Camera3D = view.cam
	var rect: Rect2 = view.rect
	var head: Vector3 = n.global_position + Vector3.UP * (v.tall if v.id == "" else 1.45 if n.get_meta("sit", false) else 2.0)
	# in half a picture a card is as wide as the line of news (ui/hud.gd) and goes below it
	var room := rect.grow_individual(-18, -86 if rect.size.x > get_viewport().get_visible_rect().size.x * .8 else -140, -18, -150)
	var seen: Vector2 = cam.get_viewport().get_visible_rect().size
	var behind := cam.is_position_behind(head)
	if not v.get("told", false) and (behind or not rect.grow(30.0).has_point(rect.position + cam.unproject_position(head) * rect.size / seen)):
		if v.left > 0.4: v.left = 0.4
		if card.modulate.a < 0.5: return
	if behind:       # she has passed: the words wait at the edge until they have been read
		card.place(Vector2(room.position.x if card.position.x + card.size.x * 0.5 < rect.get_center().x else room.end.x, card.position.y + card.size.y), room, true)
		return
	var tip := rect.position + cam.unproject_position(head) * rect.size / seen
	card.place(tip, room, not rect.has_point(tip))

# Enough said: something else wants to be read in the same place.
func hush(rider: Node3D):
	for v in _views:
		if v.rider == rider and v.left > 0.0: _end(v)

# {cam, rect}: the camera and the part of the screen that belong to this rider.
func _view(rider: Node3D) -> Dictionary:
	var m: Node = friends.main()
	var full := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var coop: Node = m.get("coop")
	if coop and coop.split_active():
		if rider == m.me(): return coop.p1_view()
		var own = rider.get("cam")
		if not is_instance_valid(own): return {}
		var box: Control = own.get_viewport().get_parent().get_parent()
		return {"cam": own, "rect": Rect2(box.position, box.size)}
	var cam := get_viewport().get_camera_3d()
	return {"cam": cam, "rect": full} if cam else {}

# --- turning and waving (content.gd _wander, for everybody within six metres and for whoever speaks) ------------------------------
# True while this neighbor is busy with her; false: they go on with their own day.
func attend(node: Node3D, her: Vector3, dt: float) -> bool:
	var now := Time.get_ticks_msec()
	if not node.has_meta("waved"): node.set_meta("waved", now + WAVE_MS)
	var waving := now < int(node.get_meta("waved"))
	if node.has_meta("hailing") and is_instance_valid(node.get_meta("hailing")): her = node.get_meta("hailing").global_position   # the second rider, perhaps
	var to := her - node.position
	if not waving and not node.has_meta("hailing") and to.length_squared() > BESIDE * BESIDE: return false
	node.rotation.y = rotate_toward(node.rotation.y, atan2(-to.x, -to.z), 7.0 * dt)
	friends.content._clip(node, "wave" if waving else "idle")
	return true
