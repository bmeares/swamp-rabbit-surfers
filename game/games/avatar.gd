extends CharacterBody3D
## A party guest: the player's own dressed character, quick on its feet and easy to read from a distance.
## The game's rules move it (walk, hop, shove, fling, seat); the looks follow by themselves.
const PLAYER := preload("res://player/player.gd")
const LOCO := preload("res://player/locomotion.gd")
const HANDS := preload("res://games/hands.gd")
const KIT := preload("res://games/kit.gd")
const LAYER := 2

var seat: RefCounted
var stage: Node
var facing := 0.0                 # yaw; 0 looks toward -z
var pace := 6.5                   # m/s at full stick
var grip := 1.0                   # 1 = stops at once, .1 = ice
var gravity := 26.0
var jump_v := 9.0
var shove_v := Vector3.ZERO       # what others did to it, fades by itself
var dazed := 0.0                  # s without control, standing (stars)
var floored := 0.0                # s lying on the ground
var safe := 0.0                   # s nobody can touch it
var out := false                  # not in this round any more
var frozen := false               # the game places it itself (seat in a kart, on a duck)
var clip := ""                    # play this instead of the usual walking ("" = automatic)
var clip_speed := 1.0
var look_at_dir := Vector3.ZERO   # turn there instead of where it walks
var lift := 1.0                   # size, for power-ups
const SIZE := 1.22                # party guests are a little larger than life: easy to find from above

var body: Node3D                  # everything you see
var rig: Node3D
var skeleton: Skeleton3D
var anim: AnimationPlayer
var hands: SkeletonModifier3D
var tag: Label3D
var ring: MeshInstance3D
var _walk := Vector3.ZERO
var _coyote := 0.0
var _want_jump := 0.0
var _squash := 0.0
var _squash_v := 0.0
var _air := 0.0
var _lean := 0.0
var _last_face := 0.0
var _stars: Node3D
var _goals := {}                  # limb -> [target, weight wanted, weight now]
var _spin := 0.0

func setup(s: RefCounted, host: Node):
	seat = s
	stage = host
	name = "Guest%d" % s.id
	collision_layer = LAYER
	collision_mask = 1 | LAYER
	floor_snap_length = .25
	floor_max_angle = deg_to_rad(50)
	var c := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = .42
	cap.height = 1.8
	c.shape = cap
	c.position.y = .9
	add_child(c)
	body = Node3D.new()
	add_child(body)
	dress()
	ring = KIT.put(self, KIT.ring(.62, .12 if stage.teams else .06), Vector3(0, .05, 0), KIT.mat(color(), .6, .5))
	ring.scale.y = .3
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tag = Label3D.new()
	tag.text = s.name if s.human() else ""
	if stage.teams and s.human(): tag.text = KIT.TEAM_NAME[s.team] + " · " + s.name
	tag.font = KIT.text_font(750)
	tag.font_size = 56
	tag.outline_size = 18
	tag.pixel_size = .0066
	tag.modulate = color().lightened(.45)
	tag.outline_modulate = Color(KIT.INK, .9)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.render_priority = 5
	tag.position.y = 2.75
	add_child(tag)

func color() -> Color: return KIT.TEAM[seat.team] if stage and stage.get("teams") else seat.color()

func dress():
	if rig: rig.free()
	rig = PLAYER.wardrobe_rider(PLAYER.normalize(seat.look), false, false)
	body.add_child(rig)
	skeleton = rig.find_children("*", "Skeleton3D", true, false)[0]
	anim = rig.find_children("*", "AnimationPlayer", true, false)[0]
	for a in anim.get_animation_list(): anim.get_animation(a).loop_mode = Animation.LOOP_NONE if a in ["jump", "dive"] else Animation.LOOP_LINEAR
	LOCO.install(anim, skeleton)
	hands = HANDS.new()
	skeleton.add_child(hands)
	anim.play("idle")
	anim.seek(randf() * 2.0)

func place(at: Vector3, yaw := 0.0):
	position = at
	facing = yaw
	_last_face = yaw
	body.rotation = Vector3(0, yaw, 0)
	velocity = Vector3.ZERO; _walk = Vector3.ZERO; shove_v = Vector3.ZERO
	if is_inside_tree(): reset_physics_interpolation()

func forward() -> Vector3: return Vector3(-sin(facing), 0, -cos(facing))
func able() -> bool: return dazed <= 0.0 and floored <= 0.0 and not out and not frozen
func grounded() -> bool: return is_on_floor()

## Called by the stage for every guest, 60 times a second, after the game's own rules. `dir` is a world direction (length 0..1).
func walk(dir: Vector3, dt: float):
	dazed = maxf(0, dazed - dt); floored = maxf(0, floored - dt); safe = maxf(0, safe - dt)
	if frozen or out: return
	dir.y = 0
	if not able(): dir = Vector3.ZERO
	var want := dir * pace
	var k := (70.0 if want.length() > _walk.length() else 80.0) * grip
	if not is_on_floor(): k *= .55
	_walk = _walk.move_toward(want, k * dt)
	if dir.length() > .15 and look_at_dir == Vector3.ZERO: facing = lerp_angle(facing, atan2(-dir.x, -dir.z), 1.0 - exp(-16.0 * dt))
	elif look_at_dir != Vector3.ZERO: facing = lerp_angle(facing, atan2(-look_at_dir.x, -look_at_dir.z), 1.0 - exp(-20.0 * dt))
	shove_v = shove_v.move_toward(Vector3.ZERO, (9.0 + shove_v.length() * 2.2) * dt * (1.0 if is_on_floor() else .35))
	_coyote = .1 if is_on_floor() else _coyote - dt
	_want_jump -= dt
	var vy := velocity.y
	if is_on_floor() and vy <= 0: vy = -1.0
	else: vy -= gravity * dt * (1.0 if vy > 0 else 1.25)
	if _want_jump > 0 and _coyote > 0 and able():
		vy = jump_v
		_want_jump = 0; _coyote = 0
		_squash_v = 5.0
		hopped()
	var fall := velocity.y
	velocity = _walk + shove_v + Vector3.UP * vy
	var was_down := is_on_floor()
	move_and_slide()
	velocity.y = clampf(velocity.y, -40, 40)
	if is_on_floor() and not was_down and fall < -4:
		_squash_v = fall * .7
		if stage: stage.fx.puff(global_position, 4)
	for i in get_slide_collision_count():   # guests push each other gently aside instead of standing like posts
		var c := get_slide_collision(i).get_collider()
		if c is CharacterBody3D and c.has_method("push"): c.push(-get_slide_collision(i).get_normal() * _walk.length() * .5)

func hopped():
	if stage: stage.sound("hop", global_position, -8)
func jump(): _want_jump = .12
## Letting go of the button early makes the hop smaller.
func cut_jump(): if velocity.y > 3.5: velocity.y = 3.5
func push(v: Vector3): if shove_v.length() < v.length(): shove_v = Vector3(v.x, 0, v.z)

## Knock it: `v` in m/s, `up` how far it flies, then `secs` on its back. Nothing happens while it is safe.
func bonk(v: Vector3, up := 4.0, secs := .8) -> bool:
	if safe > 0 or out: return false
	shove_v = Vector3(v.x, 0, v.z)
	velocity.y = up
	_walk = Vector3.ZERO
	floored = secs
	safe = secs + 1.0
	_spin = 1.0
	seat.rumble(.4, .8, .22)
	return true

func daze(secs: float) -> bool:
	if safe > 0 or out: return false
	dazed = secs
	safe = secs + .8
	seat.rumble(.3, .4, .15)
	return true

## Where a hand or foot goes (body space), how strongly, or null to let go. Limbs: hand_l hand_r foot_l foot_r
func reach(limb: String, target = null, weight := 1.0):
	if target == null:
		if _goals.has(limb): _goals[limb][1] = 0.0
	else: _goals[limb] = [target, weight, _goals[limb][2] if _goals.has(limb) else 0.0]
func carry(on := true, height := 1.12):
	reach("hand_l", Vector3(.27, height, -.42) if on else null)
	reach("hand_r", Vector3(-.27, height, -.42) if on else null)
func cheer(on := true):
	reach("hand_l", Vector3(.42, 2.05, -.05) if on else null)
	reach("hand_r", Vector3(-.42, 2.05, -.05) if on else null)
func let_go(): for l in _goals: _goals[l][1] = 0.0

# ---- online: what a friend's screen has to know about this guest, and how it follows
var _far := []
var _ground := false
func net() -> Array:
	var f := int(is_on_floor()) | int(frozen) << 1 | int(out) << 2
	return [position, velocity, facing, f, clip, clip_speed, lift, Vector3(dazed, floored, safe), _walk, _goals.keys().map(func(l): return [l, _goals[l][0], _goals[l][1]]), [body.quaternion, body.position] if frozen else []]
func net_to(r: Array):
	if _far.is_empty() or r[0].distance_to(position) > 5: position = r[0]; reset_physics_interpolation()
	_far = r
	velocity = r[1]; facing = r[2]; _ground = r[3] & 1; frozen = r[3] & 2; out = r[3] & 4
	clip = r[4]; clip_speed = r[5]; lift = r[6]; dazed = r[7].x; floored = r[7].y; safe = r[7].z; _walk = r[8]
	for l in _goals: _goals[l][1] = 0.0
	for g in r[9]: reach(g[0], g[1], g[2])
	if not r[10].is_empty(): body.quaternion = r[10][0]; body.position = r[10][1]
func net_step(dt: float):
	if _far.is_empty(): return
	_far[0] += velocity * dt * .8
	position = position.lerp(_far[0], 1 - exp(-20 * dt))
func on_ground() -> bool: return _ground if not _far.is_empty() else is_on_floor()

## Hang something on a bone ("hand.R", "head", "spine") or, with "", on the body itself.
func hold(thing: Node3D, bone := "", at := Vector3.ZERO):
	if bone == "": body.add_child(thing)
	else:
		var a := BoneAttachment3D.new()
		a.bone_name = bone
		skeleton.add_child(a)
		a.add_child(thing)
	thing.position = at

func _process(dt: float):
	if skeleton == null: return
	var speed := Vector2(velocity.x, velocity.z).length() if not frozen else 0.0
	var run := _walk.length()
	# which clip
	var c := clip
	var sp := clip_speed
	if c == "":
		if floored > 0: c = "lie"
		elif not on_ground() and _air > .08 and not frozen: c = "motion/jump_rise" if velocity.y > 0 else "motion/jump_fall"
		elif run > 4.2: c = "motion/run"; sp = clampf(LOCO.cadence(skeleton, "run", run) if true else 1.0, .7, 1.9)
		elif run > .25: c = "motion/walk"; sp = clampf(LOCO.cadence(skeleton, "walk", run), .6, 2.0)
		else: c = "idle"
	_air = _air + dt if not on_ground() else 0.0
	if anim.current_animation != c and anim.has_animation(c): anim.play(c, .1)
	anim.speed_scale = sp
	# squash and stretch, a lean into turns
	_squash_v += (-_squash * 260.0 - _squash_v * 17.0) * dt
	_squash = clampf(_squash + _squash_v * dt, -.3, .3)
	var turn := wrapf(facing - _last_face, -PI, PI) / maxf(dt, .001)
	_last_face = facing
	_lean = lerpf(_lean, clampf(turn * run * .012, -.25, .25), 1 - exp(-10 * dt))
	_spin = maxf(0, _spin - dt * 2.0)
	body.scale = Vector3(1 - _squash * .5, 1 + _squash, 1 - _squash * .5) * lift * SIZE
	if not frozen: body.rotation = Vector3(0, facing + _spin * TAU, _lean)
	if not frozen or _far.is_empty(): body.position.y = .12 if c == "lie" and on_ground() else 0.0
	visible = not out and (safe <= 0 or floored > 0 or dazed > 0 or fmod(safe, .16) < .11)
	for l in _goals:
		var g: Array = _goals[l]
		g[2] = move_toward(g[2], g[1], dt * 9.0)
		hands.goal[l] = [g[0], g[2]]
	if dazed > 0 or floored > 0:
		if _stars == null: _make_stars()
		_stars.visible = true
		_stars.position.y = 2.0 if floored <= 0 else 1.0
		_stars.rotation.y += dt * 5
	elif _stars: _stars.visible = false

func _make_stars():
	_stars = Node3D.new()
	add_child(_stars)
	for i in 4:
		var a := TAU * i / 4
		var l := Label3D.new()
		l.text = "★"
		l.font = KIT.text_font()
		l.font_size = 40
		l.modulate = KIT.HONEY
		l.outline_modulate = KIT.INK
		l.outline_size = 10
		l.pixel_size = .006
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.position = Vector3(cos(a), 0, sin(a)) * .42
		_stars.add_child(l)
