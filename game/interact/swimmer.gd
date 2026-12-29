extends RefCounted
# One rider in the water: in with a splash, swimming where the thumb points, a dive, out again where the bank is low. Player 1
# has one of these and so has every friend on the couch; swim.gd knows the water. What going in costs is spread over three
# physics steps: the splash, then her swimming body (spare_body.gd), then her wheels at the bank.
const SPARE := preload("res://interact/spare_body.gd")
const FEEL := preload("res://player/feel_prefs.gd")
const SWIM_DEPTH := 1.2
const STROKE := 1.6
const SPRINT := 2.4
const DRAIN := 1.0 / 8.0
const TURN := 120.0
const SUBMERGE := 1.25   # fallback (walk/idle clips): rider origin this far below the surface
# The swim / tread / dive / climb_out clips are authored with the water plane at rider Y 0.
const DIVE_S := 1.4
const DIVE_M := 1.2
const BANK_MAX := 1.0
const DRIP_S := 5.0
const LEDGE_MAX := 2.6   # m above the water a ledge grab still reaches
const EXIT_REACH := 3.2  # m ahead (or round you, on Jump) searched for a dry spot
const SEARCH_S := .08

var water: Node          # swim.gd
var p: CharacterBody3D
var swimming := false
var surface := 0.0
var entries := 0
var exits := 0
var last_dry := Vector3.ZERO
var saved_mode := ""
var marker: Node3D       # her wheels at the bank
var clip_t := 0.0
var _ledge := Vector3.ZERO
var _dive_t := 0.0
var _look := 0
var _search_t := 0.0
var _step := 0           # what is still to do after going in: 2 her swimming body, 1 her wheels
var _spares := {}        # mode -> body (spare_body.gd)
var _splash: GPUParticles3D
var _ring: Decal
var _drips: GPUParticles3D
var _tag: Label3D
var _tag_mode := ""
var _drip_t := 0.0
var _wade_t := 0.0

func _init(of: Node, rider: CharacterBody3D):
	water = of
	p = rider

# Splash, ring, drips and the name over her wheels, made before anybody gets wet: under the loading picture, or when a friend joins.
func prepare():
	var world: Node3D = water.ix.world
	if not is_instance_valid(p) or world == null or is_instance_valid(_splash): return
	_splash = water.ix.particles(Color(0.9, 0.95, 1.0, 0.7), 40, 0.9, 0.12, Vector3(0, -9.8, 0), 35.0, Vector2(2.0, 4.5))
	_splash.one_shot = true
	_splash.explosiveness = 0.9
	_splash.emitting = false
	world.add_child(_splash)
	_ring = Decal.new()
	_ring.texture_albedo = _ring_tex()
	_ring.visible = false
	world.add_child(_ring)
	if not is_instance_valid(_drips):
		_drips = water.ix.particles(Color(0.75, 0.85, 0.95, 0.6), 24, 0.6, 0.04, Vector3(0, -9.8, 0), 20.0, Vector2(0.0, 0.3), Vector3(0.25, 0.6, 0.15))
		_drips.name = "interact_drip"
		_drips.position = Vector3(0, 1.0, 0)
		_drips.emitting = false
		p.add_child(_drips)
	marker = Node3D.new()
	marker.name = "interact_parked"
	marker.visible = false
	world.add_child(marker)
	_tag = Label3D.new()
	_tag.position.y = 1.6
	_tag.visibility_range_end = 60.0
	marker.add_child(_tag)

# The body she swims in, built while the loading picture still covers the game: she arrives on wheels, so there is none yet.
func prepare_body():
	var ride: String = p.mode
	if ride in ["walk", "plane"]: return
	SPARE.change(p, "walk", _spares)
	SPARE.change(p, ride, _spares)

# The rider or the world has gone.
func forget():
	for mode: String in _spares.keys(): SPARE.drop(_spares, mode)
	for n in [_splash, _ring, _drips, marker]:
		if is_instance_valid(n): n.queue_free()
	_splash = null
	_drips = null

func _clip(want: String, fallback: String) -> String:
	return want if p.rider_anim and p.rider_anim.has_animation(want) else fallback

# Clip length (non-looping transitions) or the fallback when the rider has no such clip.
func _len(c: String, fallback: float) -> float:
	if _clip(c, "") == "": return fallback
	var a: Animation = p.rider_anim.get_animation(c)
	a.loop_mode = Animation.LOOP_NONE  # player.gd loops every clip but `jump`; climb_out / dive play once
	return a.length

func tick(dt: float):
	if _drip_t > 0.0:
		_drip_t -= dt
		if _drip_t <= 0.0 and is_instance_valid(_drips): _drips.emitting = false
	_wade_t = maxf(0.0, _wade_t - dt)
	if clip_t > 0.0:  # climbing out: the clip lifts the pelvis to the ledge, then the root steps onto it
		clip_t -= dt
		if clip_t <= 0.0:
			p.global_position = _ledge
			p.hold_clip = ""
			p.parked = false
			_wheels_back()
		return
	if not swimming:
		_look = (_look + 1) % 3   # every third step is soon enough: at full speed that is less than a meter
		if _look or p.parked or p.mode == "plane" or (p == water.ix.p and water.ix.glide.active): return
		var q: Dictionary = water.water_at(Vector2(p.global_position.x, p.global_position.z))
		if q.depth > SWIM_DEPTH and p.global_position.y < q.surface + 0.4:
			enter(q)
		elif p.is_on_floor():
			if q.depth < 0.3 or p.global_position.y > q.surface + 0.4: last_dry = p.global_position  # the bank or a bridge, not the river bed
			if _wade_t <= 0.0 and q.kind in ["pool", "river", "lake"] and q.depth > 0.05 and p.global_position.y < q.surface + 0.08 \
					and Vector2(p.velocity.x, p.velocity.z).length() > 0.25:
				_wade_t = 0.9   # longer than a ring lives
				prepare()
				_wade_ripple(Vector3(p.global_position.x, q.surface + 0.02, p.global_position.z))
		return
	if _step > 0: _settle()
	var here := Vector2(p.global_position.x, p.global_position.z)
	var q: Dictionary = water.water_at(here)
	if q.kind in ["none", "drop"] or p.global_position.y > q.surface + 1.0:  # teleported / map travel out of the water (b36: or up onto a bridge deck over it)
		leave(p.global_position, false)
		return
	surface = q.surface
	if q.kind == "pool" and q.depth < SWIM_DEPTH * 0.5:  # standing over a granite ledge / boulder / shallow (teleported, drifted): on foot
		var gy := _ground(here, q.surface + LEDGE_MAX + 1.5)
		if gy > q.surface - 1.0:
			leave(Vector3(here.x, gy + 0.05, here.y), false)
			return
	var throttle: float
	var turned := 1.0
	if p._points():  # she swims where the thumb points, as she walks, only in a wider bend
		var stick: Vector2 = p._walk_stick()
		throttle = stick.length()
		turned = p._walk_turn(stick, dt)
	else:
		throttle = p._iax("move_back", "move_forward")
		p.rotation.y += deg_to_rad(TURN) * p._iax("move_right", "move_left") * FEEL.turn_sensitivity() * dt
	var sprint: bool = p._ip("sprint") and throttle > 0.1 and p.stamina > 0.0 and p.sprint_ready()
	p.sprinting = sprint
	p.stamina = clampf(p.stamina + (-DRAIN if sprint else p.STAMINA_REGEN * 0.5 * p.regen_mult * p.gear_regen) * dt / p.stamina_rings, 0.0, 1.0)
	p.speed = move_toward(p.speed, throttle * turned * (SPRINT if sprint else STROKE) * (1.0 if throttle >= 0.0 else 0.5), 3.0 * dt)
	if p._ijp("dive") and _dive_t <= 0.0:
		_dive_t = _len("water/dive", DIVE_S)
	_dive_t = maxf(0.0, _dive_t - dt)
	var fwd := -p.global_transform.basis.z
	var next: Vector2 = here + (Vector2(fwd.x, fwd.z) * p.speed + q.current) * dt
	# world-content round (Bennett: "the player must be able to leave the water quickly and easily"): swimming toward
	# any bank or wall, the first dry spot within EXIT_REACH ahead is taken: stepped onto when it is under BANK_MAX
	# above the water, climbed onto (the climb_out clip, a ledge grab) up to LEDGE_MAX; Jump climbs out at the nearest
	# dry spot round you at once. Higher walls hold you in the water (never through them).
	_search_t -= dt
	var search := _search_t <= 0.0   # a dozen times a second: it asks for the ground all round her
	if p._ip("jump") and search:
		_search_t = SEARCH_S
		var ex := exit_spot(here, q.surface, Vector2.ZERO)
		if ex != Vector3.INF:
			leave(ex, ex.y - q.surface > BANK_MAX * 0.5)
			return
	var qn: Dictionary = water.water_at(next)
	if qn.depth < SWIM_DEPTH or (throttle > 0.1 and _wall_ahead(here, Vector2(fwd.x, fwd.z), q.surface)):
		if qn.kind == "drop":
			next = here + q.current * dt  # the lip: only the current moves you, back downstream
			p.speed = 0.0
		else:
			var ex := Vector3.INF
			if throttle > 0.1 and search:
				_search_t = SEARCH_S
				ex = exit_spot(here, q.surface, Vector2(fwd.x, fwd.z))
			if ex != Vector3.INF:
				leave(ex, ex.y - q.surface > BANK_MAX * 0.5)
				return
			# The plunge pool ends at a sheer wall. Only a checked exit above
			# can land here. A blind step into the wall would leave us below it.
			var cliff: bool = q.kind == "pool" and water.PLUNGE_EDGE.has_point(here)
			if qn.depth < SWIM_DEPTH * 0.5 and throttle > 0.1 and not cliff:
				pass  # wading up a gentle shelf: keep going (the next frame's step leaves the water)
			else:
				next = here  # a wall higher than LEDGE_MAX (or backing into the shallows): hold on
	var bob := sin(Time.get_ticks_msec() * 0.003) * 0.04
	var dive := sin(PI * (1.0 - _dive_t / DIVE_S)) * DIVE_M if _dive_t > 0.0 else 0.0
	var swims := _clip("water/swim", "") != ""
	if _clip("water/dive", "") != "": dive = 0.0  # the clip carries the dive motion
	p.global_position = Vector3(next.x, q.surface - (0.0 if swims else SUBMERGE) + bob - dive, next.y)
	p.velocity = Vector3(next.x - here.x, 0.0, next.y - here.y) / maxf(dt, 1e-4)
	if _dive_t > 0.0: p.hold_clip = _clip("water/dive", _clip("water/swim", "walk"))
	elif absf(p.speed) > 0.2: p.hold_clip = _clip("water/swim", "walk")
	else: p.hold_clip = _clip("water/tread", "idle")
	p._follow_cam(dt, Vector3(0, 2.5, 6.5))

func enter(q: Dictionary):
	prepare()
	swimming = true
	entries += 1
	surface = q.surface
	p.parked = true
	p.afloat = true
	p.sprinting = false
	p.speed = minf(absf(p.speed), STROKE)
	_dive_t = DIVE_S * 0.6 if p.velocity.y < -6.0 else 0.0  # jumped in from height: go under briefly
	_step = 2 if p.mode != "walk" else 0
	var at := Vector3(p.global_position.x, q.surface + 0.02, p.global_position.z)
	_ripple(at)
	water.splash_missing = not water.ix.play("splash", at)
	if p.coop_index > 0 and p.rumble: p.rumble.give("splash")   # player 1's is given by rumble.gd itself

func _settle():
	_step -= 1
	if _step == 1:  # wheels stay at the bank
		saved_mode = p.mode
		SPARE.change(p, "walk", _spares)
	elif saved_mode != "": _park(saved_mode, last_dry if last_dry != Vector3.ZERO else p.global_position)

func leave(at: Vector3, climb: bool):
	swimming = false
	exits += 1
	_step = 0
	clip_t = 0.0
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	p.hold_clip = ""
	p.sprinting = false
	p.parked = false
	p.afloat = false
	p.global_position = at
	if climb and _clip("climb_out", "") != "":  # hold at the water edge while the clip climbs the ledge
		clip_t = _len("climb_out", 0.0)
		_ledge = at
		p.global_position = Vector3(at.x, surface, at.z) - Vector3(-p.global_transform.basis.z.x, 0, -p.global_transform.basis.z.z) * 0.4
		p.parked = true
		p.hold_clip = "climb_out"
	else:
		_wheels_back()
	if is_instance_valid(_drips):
		_drips.emitting = true
		_drip_t = DRIP_S

func _wheels_back():
	if is_instance_valid(marker): marker.visible = false
	if saved_mode == "": return
	var body: Node3D = _spares[saved_mode].visual if _spares.has(saved_mode) else null
	if is_instance_valid(body) and body.get_parent(): body.get_parent().remove_child(body)
	SPARE.change(p, saved_mode, _spares)  # wherever she climbs out
	saved_mode = ""

func _park(mode: String, at: Vector3):
	if not is_instance_valid(marker): return
	var pack := marker.get_node_or_null("Pack")
	if pack: pack.free()
	if mode == "jetpack":  # it hangs on the back of the body that waits
		pack = (load(p.VEHICLE % mode) as PackedScene).instantiate()
		pack.name = "Pack"
		marker.add_child(pack)
	elif _spares.has(mode):
		SPARE.alone(_spares[mode], true)
		marker.add_child(_spares[mode].visual)
	if _tag_mode != mode:
		_tag_mode = mode
		_tag.text = "Your %s" % preload("res://ui/vehicle_selector.gd").NAMES.get(mode, mode)
		preload("res://content/content.gd").style_tag(_tag)  # the menus' small caps on a warm backing card
	marker.global_position = at
	marker.rotation.y = p.rotation.y + PI / 2.0  # along the bank, so that both wheels stand on it
	marker.visible = true

func _ground(at: Vector2, from_y: float) -> float:
	return water.ix.ground_y(at, from_y) if p == water.ix.p else water.ix.ground_y(at, from_y, p)

# The first dry, walkable spot ahead (dir) or round you (dir ZERO) within EXIT_REACH: its ground (physics ray: the bank,
# the falls model, a deck) at most LEDGE_MAX over the water, the spot not under water, clear to stand (a capsule test).
# Vector3.INF when there is none.
func exit_spot(here: Vector2, surf: float, dir: Vector2) -> Vector3:
	var dirs: Array = [dir, dir.rotated(-PI/6), dir.rotated(PI/6), dir.rotated(-PI/3), dir.rotated(PI/3)] if dir != Vector2.ZERO else range(24).map(func(k): return Vector2.from_angle(k * TAU / 24.0))
	var best := Vector3.INF
	for d: Vector2 in dirs:
		for r in [0.5, 0.9, 1.3, 1.8, 2.4, EXIT_REACH]:
			var at: Vector2 = here + d * r
			var qa: Dictionary = water.water_at(at)
			if qa.depth >= SWIM_DEPTH * 0.8 and qa.kind != "none":
				continue
			var g := _ground(at, surf + LEDGE_MAX + 1.5)
			if g - surf > LEDGE_MAX: g = _ground(at, surf + LEDGE_MAX)  # a bridge overhead is not the bank
			if g - surf > LEDGE_MAX or g < surf - 1.0:
				break
			# Test exactly the location we sampled: nudging past it could place feet in a wall.
			var spot := Vector3(at.x, g + 0.05, at.y)
			if not _clear(spot):
				continue
			if best == Vector3.INF or Vector2(spot.x, spot.z).distance_to(here) < Vector2(best.x, best.z).distance_to(here):
				best = spot
			break
	return best

func _wall_ahead(here: Vector2, dir: Vector2, surf: float) -> bool:  # a wall / bank face within 0.8 m at the water line
	if dir.length_squared() < 0.01 or not is_finite(surf) or not is_finite(here.x) or not is_finite(here.y):
		return false
	var q := PhysicsRayQueryParameters3D.create(Vector3(here.x, surf + 0.3, here.y), Vector3(here.x + dir.x * 0.8, surf + 0.3, here.y + dir.y * 0.8))
	q.exclude = [p.get_rid()]
	return not p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _clear(at: Vector3) -> bool:  # the rider's capsule fits standing there
	var sh := CapsuleShape3D.new()
	sh.radius = 0.3
	sh.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis(), at + Vector3.UP * 0.95)
	q.exclude = [p.get_rid()]
	return p.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

# Splash burst + an expanding ring on the water.
func _ripple(at: Vector3):
	if not is_instance_valid(_splash): return
	_splash.global_position = at
	_splash.restart()
	_ring.global_position = at
	_ring.size = Vector3.ONE
	_ring.modulate = Color(1, 1, 1, 0.8)
	_ring.visible = true
	var tw := _ring.create_tween().set_parallel()
	tw.tween_property(_ring, "size", Vector3(5.0, 1.0, 5.0), 1.6)
	tw.tween_property(_ring, "modulate:a", 0.0, 1.6)
	tw.chain().tween_callback(_ring.hide)

# Gentle wading ripple + droplets when stepping through ankle- or knee-deep water.
func _wade_ripple(at: Vector3):
	if is_instance_valid(_ring):
		_ring.global_position = at
		_ring.size = Vector3(0.6, 1.0, 0.6)
		_ring.modulate = Color(1, 1, 1, 0.55)
		_ring.visible = true
		var tw := _ring.create_tween().set_parallel()
		tw.tween_property(_ring, "size", Vector3(2.4, 1.0, 2.4), 0.85)
		tw.tween_property(_ring, "modulate:a", 0.0, 0.85)
		tw.chain().tween_callback(_ring.hide)
	if is_instance_valid(_drips):
		_drips.emitting = true
		_drip_t = maxf(_drip_t, 0.65)
	var audio := water.get_node_or_null("/root/Audio")
	if audio and audio.has_method("play_event"):
		audio.play_event("splash", at, -11.0, randf_range(1.25, 1.45))

static var _ring_image: ImageTexture
static func _ring_tex() -> ImageTexture:
	if _ring_image == null:
		var im := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var r := Vector2(x - 31.5, y - 31.5).length() / 31.5
				im.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - absf(r - 0.85) * 12.0, 0.0, 1.0)))
		_ring_image = ImageTexture.create_from_image(im)
	return _ring_image
