extends Node3D
# A coffee to go. Bought over any counter (interact/minigames.gd hears of it), the cup comes along: in her hand on foot, between
# the grips on a bike. On a bench she holds it in both hands and takes a sip now and then while the day runs by
# (interact/sit.gd), and after a moment RB takes a postcard of her: the picture is held up and goes into her journal. When she
# gets up again the cup is empty. Nothing of it is saved: whoever quits has finished it on the way home.
const CUP = preload("res://explore/art/coffee.res")
const KIT = preload("res://home/decor_kit.gd")
const POSES = preload("res://home/poses.gd")
const CONTACT = preload("res://player/ride_contact.gd")
const PICTURE = preload("res://explore/bench_picture.gd")
const STRIP = preload("res://coop/hint_strip.gd")
const CLIP := "home/cup"
const OFFER := [["photo", "Take a postcard"]]
const OFFER_S := 6.5          # s on the bench
const SIP_S := 7.0            # by then she has had some of it
const WARM_S := 900.0         # s: nobody carries it about for longer
const HINT_S := 5.0
const SIZE := 1.35
const ON_FOOT := ["walk", "skates", "longboard"]
const WITH_THE := [" Center", " Museum", " Library", " Pad", " Children's Theatre", " Art", " Upstate", " House", " Tunnel", " Cottage", " Complex",
	" Bridge", " Cafe", " Café", " Grocery", " Patio", " Zoo", "West End", "Village of West Greenville"]
const STREETS := [" Road", " Avenue", " Street", "North Main"]
# Where the picture is taken from (to her side, up, in front of her), the first one with nothing in between.
const EYES := [Vector3(1.15, 1.30, 2.15), Vector3(-1.15, 1.30, 2.15), Vector3(1.95, 1.35, 1.35), Vector3(-1.95, 1.35, 1.35), Vector3(1.5, 1.6, -2.3), Vector3(-1.5, 1.6, -2.3)]

var sec: Node
var main: Node
var warm := 0.0               # s the cup in her hands lasts, 0: there is none
var _cup: MeshInstance3D
var _steam: CPUParticles3D
var _held := ""               # hand | bar | bench
var _sat := 0.0
var _hint := 0.0
var _taken := false
var _offered := false
var _pressed := -9
var _strip: Control           # the button and its words
var _picture: Node
var _look := 0.0

func _ready():
	name = "CoffeeBreak"
	add_to_group("coffee")
	_picture = PICTURE.new()
	add_child(_picture)
	_pour()

# In the scene from the start, so that it is drawn once under the loading picture.
func _pour():
	_cup = MeshInstance3D.new()
	_cup.mesh = CUP
	_cup.material_override = KIT.materials()[0]
	_cup.visibility_range_end = 45.0
	_cup.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_steam = CPUParticles3D.new()
	_steam.amount = 8
	_steam.lifetime = 1.4
	_steam.mesh = QuadMesh.new()
	_steam.mesh.size = Vector2(.05, .05)
	_steam.mesh.material = get_node("/root/Events").christmas.steam()
	_steam.direction = Vector3.UP
	_steam.spread = 12.0
	_steam.initial_velocity_min = .08
	_steam.initial_velocity_max = .16
	_steam.gravity = Vector3(0, .10, 0)
	_steam.scale_amount_min = .6
	_steam.scale_amount_max = 1.5
	_steam.position.y = .125
	_steam.emitting = false
	_cup.add_child(_steam)
	_put_away()

# She has just bought one. The counter has its say first.
func take(_what: String):
	if warm <= 0.0: _hint = HINT_S
	warm = WARM_S

func _put_away():
	if _cup.get_parent() != self:
		if _cup.get_parent(): _cup.get_parent().remove_child(_cup)
		add_child(_cup)
	_cup.visible = false
	_steam.emitting = false
	_held = ""

func _sits(p: Node3D) -> bool:
	return p.parked and main.content != null and main.content.sitting and main.content.seat_kind in ["bench", "porch"]

func _process(dt: float):
	if warm <= 0.0: return
	if not is_instance_valid(_cup):      # it was in her hand when her body was built anew
		_pour()
	warm -= dt
	if _hint > 0.0 and not ControllerUI.blocks_gameplay():
		_hint -= dt
		if _hint <= 0.0 and _sat <= 0.0: main.msg = "It tastes best on a bench with a view."
	var p: Node3D = main.me()
	if p == null or warm <= 0.0 or sec.PARTY.suspended(main):
		_offer(false)
		_put_away()
		return
	if _sits(p):
		_sat += dt
		if p.hold_clip != CLIP and p.hold_clip in ["", "sit"]:
			POSES.install(p)
			p.hold_clip = CLIP
		_offer(_may_offer())
	elif _sat > 0.0:
		if p.hold_clip == CLIP: p.hold_clip = ""
		if _sat > SIP_S: warm = 0.0
		_sat = 0.0
		_taken = false
		_offer(false)
		if warm <= 0.0:
			_put_away()
			return
	_look -= dt
	if _look <= 0.0 or (_held == "bench") != _sits(p):
		_look = .25
		_hand_it(p)
	if _held in ["hand", "bench"]: _upright(p)

# Into whichever hand or holder it belongs now.
func _hand_it(p: Node3D):
	var how := ""
	if _sits(p): how = "bench"
	elif p.parked or p.hold_clip != "" or p.indoors or p.afloat: how = ""
	elif p.mode in ON_FOOT: how = "hand"
	elif p.mode in main.PLAYER.ROLLING.CYCLES: how = "bar"
	var body: Node3D = p.get("visual")
	var bones: Skeleton3D = p.get("rider_skel")
	if how == "" or not is_instance_valid(body) or not is_instance_valid(bones):
		if _held != "": _put_away()
		return
	var into: Node3D = body
	if how != "bar":
		into = bones.get_node_or_null("CoffeeHand")
		if into == null:
			into = BoneAttachment3D.new()
			into.name = "CoffeeHand"
			into.bone_name = "hand.R"
			bones.add_child(into)
	if _cup.get_parent() != into:
		_cup.get_parent().remove_child(_cup)
		into.add_child(_cup)
	if how == "bar":
		var between := (CONTACT.grip_world(p, 1.0) + CONTACT.grip_world(p, -1.0)) * .5
		_cup.transform = Transform3D(Basis().scaled(Vector3.ONE * SIZE), body.global_transform.affine_inverse() * between + Vector3(0, .015, -.055))
	_held = how
	_cup.visible = true
	_steam.emitting = how == "bench"

# Level in her hand, whatever the arm does. With both hands around it, it tips toward her as she lifts it.
func _upright(p: Node3D):
	var hand: Node3D = _cup.get_parent()
	if not is_instance_valid(hand) or not hand.is_inside_tree(): return
	var her: Transform3D = p.visual.global_transform
	var tip := 0.0
	var off := Vector3(-.015, -.055, -.055)
	if _held == "bench":
		var bones: Skeleton3D = p.rider_skel
		var other := bones.global_transform * bones.get_bone_global_pose(bones.find_bone("hand.L")).origin
		var up := smoothstep(.82, 1.0, (her.affine_inverse() * hand.global_position).y)      # on its way to her mouth
		off = her.basis.orthonormalized().inverse() * (other - hand.global_position) * .5 + Vector3(0, lerpf(-.05, .03, up), -.06)
		tip = up * .6
	var level := her.basis.orthonormalized()
	var to := Transform3D((level * Basis(Vector3.RIGHT, tip)).scaled(Vector3.ONE * SIZE), hand.global_position + level * off)
	_cup.transform = hand.global_transform.affine_inverse() * to

# --- the postcard ----------------------------------------------------------------------------------------------------------------
func _may_offer() -> bool:
	if _taken or _sat < OFFER_S or ControllerUI.blocks_gameplay(): return false
	var ex: Node = sec.explore()
	if ex == null or ex.photo.active or (main.map and main.map.visible) or (main.cutscenes and main.cutscenes.active()): return false
	return not (main.coop and main.coop.split_active())      # there the picture belongs to two

# The button is ours as long as the offer stands, and in the frame it was pressed (ui/photo_mode.gd).
func wants_camera() -> bool: return _offered or _picture.busy or Engine.get_process_frames() <= _pressed + 1

func _offer(on: bool):
	if on == _offered: return
	_offered = on
	if _strip == null:
		_strip = STRIP.new()
		sec.explore().ui.add_child(_strip)
	_strip.put(OFFER if on else [], false)
	if on: _strip.place(get_viewport().get_visible_rect())

func _input(e: InputEvent):
	if not _offered or not e.is_action_pressed("photo") or e.is_echo(): return
	get_viewport().set_input_as_handled()
	_taken = true
	_pressed = Engine.get_process_frames()
	var p: Node3D = main.me()
	var ex: Node = sec.explore()
	_picture.of_her(p, _view_of(p), _words(ex.place_name(p.global_position)), ex.ui)

func _words(where: String) -> String:
	if main.content.seat_kind == "porch": return "A coffee on my porch"
	var seat: String = main.content.seat_name
	if seat == "Charles Townes statue": return "A coffee with Charles Townes"
	if seat == "Joel Roberts Poinsett statue": return "A coffee with Mr. Poinsett"
	if seat not in ["", "bench"]: where = seat      # a plaza knows its name better than the nearest landmark
	if where.ends_with(" statue") or where == "Downtown": return "A coffee downtown"
	if where.contains("Main Street"): return "A coffee on Main Street"
	if where == "Café on the trail": return "A coffee on the trail"
	where = where.get_slice(" @", 0).trim_prefix("Chico Bolin Athletic Complex at ")
	if where.contains(" ("): where = where.get_slice(" (", 0) + where.get_slice(")", 1)
	return "A coffee %s %s%s" % [_in_at_on(where), "the " if WITH_THE.any(func(end): return where.ends_with(end)) else "", where]

# In Monaghan, on Augusta Road, at Falls Park.
func _in_at_on(where: String) -> String:
	if STREETS.any(func(end): return where.ends_with(end)): return "on"
	var ex: Node = sec.explore()
	var hoods: Array = ex.places.get("neighborhoods", [])
	return "in" if where == "Greenville" or hoods.any(func(n): return ex.profiles.get(n.key, {}).get("display_name", "") == where) else "at"

func _view_of(p: Node3D) -> Transform3D:
	var fwd := -p.global_basis.z
	var side := fwd.cross(Vector3.UP)
	var face := p.global_position + Vector3.UP * 1.12
	var space := p.get_world_3d().direct_space_state
	var at := Vector3.ZERO
	for eye: Vector3 in EYES:
		at = p.global_position + side * eye.x + Vector3.UP * eye.y + fwd * eye.z
		at.y = maxf(at.y, main.ground(Vector2(at.x, at.z)).y + .45)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(face, at + (at - face).normalized() * .3, 1, [p.get_rid()])).is_empty(): break
	return Transform3D(Basis.looking_at(p.global_position + Vector3.UP * .92 + fwd * .12 - at), at)

func _exit_tree():
	if is_instance_valid(_cup) and _cup.get_parent() != self: _cup.queue_free()
