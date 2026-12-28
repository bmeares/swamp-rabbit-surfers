extends Node
# Her first delivery ends at a door, not at a marker: she rings, Walt Pruitt opens, takes the pizza and hands her a tomato.
# He is one of the invented neighbors, a retired shop teacher, and just now he is fixing up this house: so 5 McHan can
# still be for sale later. From here on he knows her.
#
# The marker leads to the foot of the porch steps. Ringing works from there, from the porch, on foot or on any wheels.
# The step counts only when the scene has come to its end; if she leaves for the title in the middle, she rings again.
const QUEST := "q_mike_pizza"
const WHO := "walt_pruitt"
const FLAG := "first_door"
const FIRST_RIDE = preload("res://content/first_ride.gd")
const HELPERS = preload("res://content/story_helpers.gd")
const GEAR = preload("res://player/gear_visuals.gd")
const HANDS = preload("res://content/handwork/body.gd")
const HEARTS = preload("res://content/heart_puff.gd")
const PIZZA = preload("res://content/pizza_prop.gd")
const SHADER = preload("res://content/open_door.gdshader")
const SOUNDS := {"bell": preload("res://content/sounds/doorbell.ogg"), "door": preload("res://content/sounds/front_door.ogg")}
const LINES := ["Oh, that smells right. I'm Walt. I'm fixing up this old place. Right now the stove is in the bathtub.",
	"You must be new. When I was new in town, somebody handed me a tomato over the fence. Now it's my turn. Welcome to Greenville, neighbor."]
# 5 McHan Street, measured at the house itself: the door sill, the way out of the door, and in metres from the sill the
# foot of the steps; width and paint of the door.
const SILL := Vector3(-320.7055, 18.3186, 895.4459)
const OUT := Vector2(0.1705, 0.9854)
const FOOT := 4.0
const WIDE := 0.90
const PAINT := Color(0.49, 0.16, 0.14)
const RING_M := 3.8

var content: Node
var _bits: Array[Node] = []
var _hands: Array = []
var _ride := ""
var _giving := false
var _lens: Camera3D
var _fov := 46.
var _width := 1.
var _courier: Node3D
var _at_door := false
const HANDOFF_M := 4.0
const TOGETHER_M := 12.0

# The pizza is aboard, she has learned to switch to the bike, and the next stop is the last one.
func due() -> bool:
	var qs = content.st().get("quests", {}).get(QUEST)
	if not qs is Dictionary or int(qs.get("step", 0)) != 0 or float(qs.get("n", 0.0)) < 1.0: return false
	if content.main.free_play() or content.main.get("cutscenes") == null or FIRST_RIDE.switching(content): return false
	var together: Node = content.main.get_node_or_null("StoryCoop")
	if together and together.guest() and together.shared(): return false
	return content.deliver_target(QUEST) == content.step(QUEST).to

func foot() -> Vector3:
	var g: Vector3 = content.main.ground(Vector2(SILL.x, SILL.z) + OUT * FOOT)
	return g if g.is_finite() else SILL

func instruction() -> String:
	if _at_door: return "Your teammate brought the pizza. Ring Walt's bell."
	return "Take the warm pizza to McHan Street."

# There is only one box. The handoff is optional, so P1 can still ring on
# arrival and a disconnected courier or a reload never strands the delivery.
func carrier() -> Node3D:
	if is_instance_valid(_courier) and _courier in HELPERS.friends(content.main): return _courier
	_courier = null
	return content.main.me()

func on_porch() -> bool:
	return _at_door

func _process(_dt: float):
	if not _at_door and not is_instance_valid(_courier): return
	if not due() or content.get("_mission_resetting") or not content.main.coop.active():
		_clear_relay()

func _clear_relay():
	_at_door = false
	_courier = null

func friend_guide(p: Node3D) -> Dictionary:
	if not due(): return {}
	var courier := carrier()
	if courier == p: return {"objective": "X to deliver at Walt's door", "at": foot()}
	if _at_door or courier != content.main.me(): return {"objective": "Ring Walt's bell when P1 arrives", "at": foot()}
	return {"objective": "X by P1 to carry the pizza", "at": foot()}

func friend_action(p: Node3D, press: bool) -> String:
	if not due() or content.main.cutscenes.active(): return ""
	var host: Node3D = content.main.me()
	if near(p) and host.global_position.distance_to(SILL) < TOGETHER_M and absf(host.global_position.y - SILL.y) < 2.5:
		if press:
			HELPERS.credit(content.main, p, QUEST, "Rang Walt's bell")
			use(p)
		return "Ring Walt's bell"
	if _at_door: return ""
	if p == carrier():
		if not near(p): return ""
		if press:
			_at_door = true
			_courier = null
			HELPERS.credit(content.main, p, QUEST, "Pizza delivered · Wait for P1")
			content.main.msg = "P%d brought the pizza to Walt's porch." % p.coop_index
		return "Leave pizza at the door"
	if _courier != null or host.global_position.distance_to(p.global_position) > HANDOFF_M: return ""
	if press:
		_courier = p
		content.main.coop.say_to(p, "Pizza aboard · Take it to McHan Street")
		content.main.msg = "P%d has the pizza. Meet at Walt's bell." % p.coop_index
	return "Carry the pizza"

func near(p: Node3D) -> bool:
	if p == null or p.mode in ["plane", "jetpack"] or not due(): return false
	var way := Vector2(p.global_position.x - SILL.x, p.global_position.z - SILL.z)
	return absf(p.global_position.y - SILL.y) < 2.5 and (way.length() < RING_M or (way - OUT * FOOT).length() < RING_M)

func prompt(p: Node3D) -> String:
	return "F: Ring the bell" if near(p) else ""

func use(p: Node3D) -> bool:
	if not near(p): return false
	if not content.main.cutscenes.active(): content.main.cutscenes.stage("door:" + QUEST, _scene, _done)
	return true

# --- the scene ---------------------------------------------------------------------------------------------------------
# Keep both ends of the handoff in frame on narrow phones, including when
# the screen rotates while a neighbor is speaking. The camera stays on the
# porch, in front of the posts.
static func lens_angle(fov: float, width: float, aspect: float) -> float:
	var height := tan(deg_to_rad(fov) * .5)
	return rad_to_deg(2. * atan(height * maxf(1., width / maxf(.33, aspect))))

func _fit_lens():
	if is_instance_valid(_lens) and is_inside_tree():
		_lens.fov = lens_angle(_fov, _width, get_viewport().get_visible_rect().size.aspect())

# Coordinates are (right, away from the door, above the sill). Keeping the
# camera under the porch roof on her right leaves Walt on screen right.
func _scene():
	_clear_relay()
	var main: Node = content.main
	var cs: Node = main.cutscenes
	var p: Node3D = main.me()
	var n := Vector3(OUT.x, 0.0, OUT.y).normalized()         # out of the door
	var side := Vector3.UP.cross(n)                          # her right hand
	var up := Vector3.UP
	var porch := Transform3D(Basis(side, up, n), SILL)
	_lens = cs.cam
	get_viewport().size_changed.connect(_fit_lens)
	var shot := func(from: Vector3, to: Vector3, fov: float, width: float):
		_fov = fov
		_width = width
		cs.look(porch * Vector3(from.x, from.z, from.y), porch * Vector3(to.x, to.z, to.y), fov)
		_fit_lens()
	_ride = p.mode
	if p.mode != "walk": p.mode = "walk"
	main._apply_play(p)
	p.global_position = porch * Vector3(0.30, 0.02, 0.68)    # close enough to reach the bell
	p.rotation.y = atan2(n.x, n.z)
	p.reset_physics_interpolation()
	_boxes(false)
	for i in 30:                                             # off the bike: her walking body is built in the next frames
		await get_tree().process_frame
		if i > 1 and is_instance_valid(p.rider_skel): break
	var hers := _hold(p.rider_skel)
	var pizza: Node3D = _add(PIZZA.pizza_box(false))
	var bell := _bell(porch * Vector3(WIDE * 0.5 + 0.17, 1.18, 0.10), n)
	_take(pizza, p.global_position - n * 0.38 + up * 1.03, n, hers, side)
	# she rings
	shot.call(Vector3(1.45, 3.7, 1.72), Vector3(0.12, 0.65, 1.18), 40., .82)
	await cs.pause(0.8)
	hers.reach("L", bell.global_position + n * 0.03, -n)
	await cs.pause(0.42)
	_sound("bell", bell.global_position)
	var press := create_tween()
	press.tween_property(bell, "position", bell.position - n * 0.012, 0.08)
	press.tween_property(bell, "position", bell.position, 0.16)
	await cs.pause(1.3)
	# she waits; the latch, and warm light falls on her face
	p.global_position = porch * Vector3(-0.05, 0.02, 1.40)
	p.reset_physics_interpolation()
	var carry := p.global_position - n * 0.40 + up * 1.03
	_take(pizza, carry, n, hers, side)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.80, 0.52)
	lamp.light_energy = 0.0
	lamp.omni_range = 5.0
	_add(lamp)
	lamp.global_position = porch * Vector3(0.0, 1.75, 0.35)
	shot.call(Vector3(1.04, 0.36, 1.61), Vector3(-0.05, 1.28, 1.43), 45., .96)
	await cs.pause(0.6)
	_sound("door", SILL + up)
	create_tween().tween_property(lamp, "light_energy", 1.5, 0.8).set_delay(0.15)
	await cs.pause(1.2)
	# Walt
	_doorway(n)
	var walt: Node3D = cs.bring(WHO, porch * Vector3(0.06, 0.01, 0.30), n)
	var his := _hold(walt.find_children("*", "Skeleton3D", true, false).front())
	shot.call(Vector3(1.15, 2.35, 1.62), Vector3(-0.08, 0.57, 1.45), 44., 1.05)
	if not cs.skipping(): cs._clip(walt, "wave")
	await cs.pause(0.6)
	await cs.say(WHO, LINES[0])
	# from the side: the pizza changes hands, and a tomato comes back
	shot.call(Vector3(2.0, 0.80, 1.42), Vector3(0.0, 0.88, 1.29), 50., 1.06)
	await cs.pause(0.35)
	await _pass(pizza, walt.global_position + n * .34 + up * .98 + side * .13, n, hers, his, side)
	# Tuck the box into his right arm so his left hand can offer the gift.
	his.reach("R", pizza.global_position + side * .038 - up * .066, n)
	var palm := walt.global_position + n * .32 - side * .19 + up * 1.24
	his.reach("L", palm - up * .116, n)
	await cs.pause(0.3)
	var tomato := _add(tomato_model())
	tomato.global_position = palm
	tomato.reset_physics_interpolation()
	var treasure := p.global_position - n * .33 + up * 1.21
	if not cs.skipping(): _give(tomato, palm, treasure, hers, his, n)
	await cs.say(WHO, LINES[1])
	_giving = false
	# her face once more, with her first friend's tomato in both hands
	his.reach("L", pizza.global_position - side * .19, n)
	tomato.global_position = treasure
	tomato.reset_physics_interpolation()
	hers.reach("L", treasure + side * .078 - up * .090, -n)
	hers.reach("R", treasure - side * .078 - up * .090, -n)
	hers.pose_at_cut()
	shot.call(Vector3(1.04, 0.36, 1.56), Vector3(-0.05, 1.23, 1.40), 46., .96)
	if not cs.skipping(): HEARTS.rise(p, Vector3(0.0, 1.62, 0.0), cs.cam)
	await cs.pause(2.2)

# Their hands meet halfway. One palm carries the fruit at all times, with
# both supporting it for a moment before she draws it close.
func _give(tomato: Node3D, from: Vector3, to: Vector3, hers: RefCounted, his: RefCounted, n: Vector3):
	_giving = true
	var side := Vector3.UP.cross(n)
	var midpoint := from.lerp(to, .5) - side * .052 + Vector3.UP * .043
	var t := -1.05
	while _giving and t < 1.0:
		t = minf(t + get_process_delta_time() / 1.45, 1.)
		var offer := smoothstep(0., .45, t)
		var accept := smoothstep(.54, 1., t)
		var fruit := from.lerp(midpoint, offer).lerp(to, accept)
		tomato.global_position = fruit
		var extension := offer - accept
		var hand := from.lerp(midpoint - n * .076, extension)
		his.reach("L", hand - Vector3.UP * lerpf(.116, .086, extension), n)
		if t > .18:
			var catch := (midpoint + n * .076).lerp(to - side * .078, accept)
			hers.reach("R", catch - Vector3.UP * .090, -n)
		if t > .74: hers.reach("L", to + side * .078 - Vector3.UP * .090, -n)
		await get_tree().process_frame
		if not is_instance_valid(tomato) or not _giving: return
	_giving = false

func _done(ok: bool):
	if is_inside_tree() and get_viewport().size_changed.is_connected(_fit_lens):
		get_viewport().size_changed.disconnect(_fit_lens)
	_lens = null
	_giving = false
	var main: Node = content.main
	var p: Node3D = main.me()
	for h in _hands: h.release()
	_hands.clear()
	for b in _bits: if is_instance_valid(b): b.queue_free()
	_bits.clear()
	_boxes(true)
	if p == null: return
	if _ride != "" and p.mode != _ride: p.mode = _ride
	main._apply_play(p)
	# on the lawn, already looking along the street in the direction of the next stop
	var at: Vector3 = main.ground(Vector2(SILL.x, SILL.z) + OUT * (FOOT + 2.6))
	if at.is_finite(): p.global_position = at + Vector3.UP * 0.05
	var along := Vector2(OUT.y, -OUT.x)
	var mike: Vector3 = content.place("story:mikes_pizza")
	if along.dot(Vector2(mike.x - SILL.x, mike.z - SILL.z)) < 0.0: along = -along
	p.rotation.y = atan2(-along.x, -along.y)
	p.velocity = Vector3.ZERO
	p._cam_fresh = true
	p.reset_physics_interpolation()
	if not ok or not content.st().quests.has(QUEST): return
	var flags: Array = content.st().get_or_add("flags", [])
	if FLAG not in flags: flags.append(FLAG)
	if content.friends:
		content.friends.on_talk(WHO)
		content.friends.small_talk.end()
	content.st()["tomato"] = true
	content.st().quests[QUEST].cargo = 0
	content.advance(QUEST)
	main.msg = "Your first friend in Greenville. Now back to Mike."

# --- props -------------------------------------------------------------------------------------------------------------
# The box that rides along with her (content/pizza_prop.gd) makes room for the one in the scene.
func _boxes(on: bool):
	for n in content.get_children():
		if n.get_script() == PIZZA:
			n.set_process(on)
			if not on: n._drop()

func _add(node: Node3D) -> Node3D:
	content.main.add_child(node)
	_bits.append(node)
	return node

func _hold(skeleton: Skeleton3D) -> RefCounted:
	var h := HANDS.new()
	h.attach(skeleton)
	_hands.append(h)
	return h

# The box in front of somebody's chest, a hand on each side of it. n: out of the door.
func _take(pizza: Node3D, at: Vector3, n: Vector3, hands: RefCounted, side: Vector3):
	pizza.global_transform = Transform3D(Basis(side, Vector3.UP, n), at)
	pizza.reset_physics_interpolation()
	hands.reach("L", at + side * 0.20 + Vector3.UP * 0.02, -n)
	hands.reach("R", at - side * 0.20 + Vector3.UP * 0.02, -n)
	hands.pose_at_cut()

func _pass(pizza: Node3D, to: Vector3, n: Vector3, hers: RefCounted, his: RefCounted, side: Vector3):
	var from := pizza.global_position
	var cs: Node = content.main.cutscenes
	var t := 0.0
	while t < 1.0 and not cs.skipping():
		t = minf(t + get_process_delta_time() / 1.15, 1.0)
		var at := from.lerp(to, smoothstep(0.0, 1.0, t)) + Vector3.UP * 0.05 * sin(PI * t)
		pizza.global_position = at
		his.reach("L", at - side * 0.20 + Vector3.UP * 0.02, n)      # he faces her: his L is on her other side
		his.reach("R", at + side * 0.20 + Vector3.UP * 0.02, n)
		if t < 0.62:
			hers.reach("L", at + side * 0.20 + Vector3.UP * 0.02, -n)
			hers.reach("R", at - side * 0.20 + Vector3.UP * 0.02, -n)
		elif not hers.idle(): hers.rest()
		await get_tree().process_frame
	pizza.global_position = to

func _doorway(n: Vector3):
	var hall := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(WIDE, 2.1)
	hall.mesh = quad
	var look := ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter("opening", quad.size)
	look.set_shader_parameter("leaf", PAINT)
	hall.material_override = look
	hall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(hall)
	hall.global_transform = Transform3D(Basis(Vector3.UP.cross(n), Vector3.UP, n), SILL + n * 0.17 + Vector3.UP * 1.05)

func _bell(at: Vector3, n: Vector3) -> Node3D:
	var plate := Node3D.new()
	_add(plate)
	plate.global_transform = Transform3D(Basis(Vector3.UP.cross(n), Vector3.UP, n), at)
	GEAR.box(plate, Vector3(0.055, 0.10, 0.016), Vector3.ZERO, Color("c9a24b"))
	GEAR.ball(plate, 0.017, Vector3(0.0, 0.004, 0.010), Color("fff3d6"), Vector3(1, 1, 0.6), 0.5)
	return plate

# A big ripe tomato with its green star. It rides on her rack back to Mike's (content/first_hour.gd).
static func tomato_model() -> Node3D:
	var t := Node3D.new()
	t.name = "Tomato"
	t.add_child(preload("res://home/tomato_plant.gd").fruit())
	return t

func _sound(which: String, at: Vector3):
	if content.main.cutscenes.skipping(): return
	var player := AudioStreamPlayer3D.new()
	player.stream = SOUNDS[which]
	player.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	player.unit_size = 6.0
	_add(player)
	player.global_position = at
	player.play()
