# Interact autoload (DESIGN.md "Interactivity"): the world answers the player. Owns five small pieces,
# each a child node ticked here once per physics frame against the local rider:
#   field.gd   foliage disturbance field + gusting season wind (global shader params) + rustle events
#   swim.gd    water volumes (Reedy reaches, Falls Park lower pool, lakes) and the swim state
#   glide.gd   paraglider launch / glide / land
#   loop.gd    Three Parks Loop wayfinding (Unity -> Falls -> Cleveland), route line, HUD, signs
#   touch.gd   F on a tree trunk shakes it (leaves/blossoms, squirrel, acorn/pecan once a day)
# and explore.gd (photo mode, sit and watch, the wildlife journal, hidden spots), which runs headless too and binds
# itself (it is not gated by `enabled`).
# It never edits player.gd / main.gd: it drives the rider through `parked` + `hold_clip` (the hammock
# contract), adds its own nodes under the rider/world, and swaps the foliage shader on world.foliage_mats.
# Check: tools/check_interact.gd
extends Node

# ponytail: inert under --headless (dedicated server and every other check) unless a check sets it
var enabled := DisplayServer.get_name() != "headless"
var main: Node
var world: Node3D
var p: CharacterBody3D
var field: Node
var swim: Node
var glide: Node
var loop: Node
var touch: Node
var explore: Node
var hud := Label.new()
var _ui := CanvasLayer.new()
var _field_dt := 0.0
var _bind_queue: Array = []

func _ready():
	if InputMap.has_action("route_toggle"): InputMap.erase_action("route_toggle")
	process_priority = 100  # after main.gd: closes the map it just opened while gliding
	for a in [["dive", KEY_CTRL]]:  # runtime actions (project.godot is not ours)
		if not InputMap.has_action(a[0]):
			InputMap.add_action(a[0])
			var e := InputEventKey.new()
			e.physical_keycode = a[1]
			InputMap.action_add_event(a[0], e)
	for k in ["field", "swim", "glide", "loop", "touch"]:
		var n: Node = load("res://interact/%s.gd" % k).new()
		n.name = k
		n.set("ix", self)
		set(k, n)
		add_child(n)
	explore = load("res://interact/explore.gd").new()
	add_child(explore)
	field.register_globals()  # before any foliage material using foliage_wind_disturb compiles
	_ui.layer = 5
	add_child(_ui)
	hud.position = Vector2(18, 96)  # under ui/hud.gd's card, in its pill (hidden while empty)
	hud.theme_type_variation = "HudPill"
	hud.add_theme_font_size_override("font_size", 15)
	_ui.add_child(hud)

# Finds Main / World / the local rider; (re)binds every piece when the world is rebuilt.
func _bind() -> bool:
	if main == null or not is_instance_valid(main):
		main = null
		for n in get_tree().root.get_children():
			if n.has_method("me") and n.has_method("ground"):
				main = n
		if main == null:
			return false
	var w: Node3D = main.get_node_or_null("World")
	if w == null or not w._boot_complete:  # not while the city goes up: the falls, the bridge, the tower and the parks come after the ground
		return false
	if w != world:
		world = w
		_bind_queue = [field, swim, glide, loop, touch]
	if not _bind_queue.is_empty():
		if bool(main.get("begin_pending")):
			_bind_queue.pop_front().bind()
			if not _bind_queue.is_empty():
				return false
		else:
			while not _bind_queue.is_empty():
				_bind_queue.pop_front().bind()
	p = main.me()
	return p != null

# Competitive rounds share movement/world effects, but exploration actions stay suspended
# through the results screen. Callers pass their Main so this also works before binding.
static func competition_active(host: Node) -> bool:
	return preload("res://party/input_guard.gd").competition_active(host)

func _physics_process(dt):
	var _pt := Time.get_ticks_usec()
	_physics_process_body(dt)
	PerfTelemetry.add(&"interact_phys", Time.get_ticks_usec() - _pt)

func _physics_process_body(dt):
	if not enabled or not _bind():
		hud.text = ""
		return
	hud.visible = hud.text != ""
	if ControllerUI.blocks_gameplay(): return
	_field_dt += dt
	var quality: String = str(main.env.quality) if main.env else "High"
	var field_interval := 0.1 if quality == "Basic" else 0.2 if quality == "Low" else 0.0
	var competing := preload("res://explore/party_pickup.gd").suspended(main)
	# Wind/foliage are presentation, so Party samples them at most 30 Hz.
	# Accumulated time preserves decay and gust speed; swimming still runs on
	# every physics step, as do the actual riders and competitive interactions.
	if competing: field_interval=maxf(field_interval,1.0/30.0)
	# b32: one span per part (Deck hitches showed interact_phys at 32-35 ms without saying which)
	var t := Time.get_ticks_usec()
	if _field_dt >= field_interval:
		field.tick(_field_dt)
		_field_dt = 0.0
	t = _part(&"ix_field", t)
	swim.tick(dt)
	t = _part(&"ix_swim", t)
	if competing:
		hud.text = ""
		hud.visible = false
		return  # retain foliage/weather and water physics; suppress launch/routes/tree rewards
	glide.tick(dt)
	t = _part(&"ix_glide", t)
	loop.tick(dt)
	t = _part(&"ix_loop", t)
	touch.tick(dt)
	_part(&"ix_touch", t)

static func _part(span: StringName, t0: int) -> int:
	var now := Time.get_ticks_usec()
	PerfTelemetry.add(span, now - t0)
	return now

func _process(_dt):
	var _pt := Time.get_ticks_usec()
	_process_body(_dt)
	PerfTelemetry.add(&"interact", Time.get_ticks_usec() - _pt)

func _process_body(_dt):
	pass  # Travel permission is checked centrally; teleport safely ends a glide.

# --- shared helpers ------------------------------------------------------------------------------

func xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func day() -> int:
	return main.env.day if main and main.env else 0

func st() -> Dictionary:  # this peer's authoritative save (server / offline), else the local copy
	return main.econ.get(multiplayer.get_unique_id(), main.save)

func award(bucks: int, text: String):
	if preload("res://explore/party_pickup.gd").suspended(main): return
	var s := st()
	if main.econ.has(multiplayer.get_unique_id()):
		s.bucks = int(s.get("bucks", 0)) + bucks
		main.set_save.rpc_id(multiplayer.get_unique_id(), s, text)
	else:  # ponytail: a joined client can't award itself; needs a server rpc (see report hooks)
		main.msg = text

# Rider clip if the glb has it, else the fallback (Codex is adding swim / tread / climb_out / dive / glide).
func clip(want: String, fallback: String) -> String:
	return want if p and p.rider_anim and p.rider_anim.has_animation(want) else fallback

# Ground under a point: physics ray (decks, banks, buildings) or the terrain, whichever is higher.
func ground_y(at: Vector2, from_y: float, who: CollisionObject3D = null) -> float:   # `who`: whose own body does not count
	var g: float = world.surface_y(at) if world.has_method("surface_y") else world.terrain.height(at.x, at.y)  # the falls glb's own ground in its footprint
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, from_y, at.y), Vector3(at.x, from_y - 200.0, at.y))
	q.exclude = [(who if who else p).get_rid()]
	var hit: Dictionary = preload("res://world/ground_ray.gd").intersect(p.get_world_3d().direct_space_state, q)
	return maxf(g, hit.position.y) if hit else g

func play(ev: String, at: Vector3) -> bool:  # false when the Audio autoload has no stream by that name
	var a := get_node_or_null("/root/Audio")
	return a != null and a.play_event(ev, at) != null

static func particles(color: Color, amount: int, life: float, size: float, gravity: Vector3, spread: float, speed: Vector2, box := Vector3.ZERO) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = spread
	pm.initial_velocity_min = speed.x
	pm.initial_velocity_max = speed.y
	pm.gravity = gravity
	if box != Vector3.ZERO:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = box
	pm.angular_velocity_min = -180.0
	pm.angular_velocity_max = 180.0
	gp.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	gp.draw_pass_1 = q
	gp.amount = amount
	gp.lifetime = life
	return gp
