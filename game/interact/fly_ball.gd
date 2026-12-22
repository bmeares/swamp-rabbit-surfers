extends Node3D
# Fly Ball at Fluor Field: walk onto the outfield and five balls are hit her way, one after the other. Each comes down a few
# steps from where she stands (further out on wheels), so running to it is always worth it. Nothing is lost by a miss.
# The server keeps one record per player in main.fly: {n, caught, flying, at, t0, land, done}. The node itself is only what
# the player sees of one ball: the ball, its shadow and the ring to stand in. It frees itself when the ball is down.
const BALLS := 5
const HOME := Vector3(0, 0, 43)    # home plate in the field's own space
const FLIGHT := 4.0                # s in the air
const GAP := 1.5                   # s between two balls
const BUCKS := 20
const REACH := 3.0                 # m from where it lands: the glove finds it
const AWAY := 10.0                 # m off the outfield: she has left the game

# On the outfield grass? inset keeps that many metres from its edge; below zero it allows as many more.
static func on_grass(field: Transform3D, pos: Vector3, inset := 0.0) -> bool:
	var l := field.affine_inverse() * pos
	if absf(l.y) > 5.0: return false   # flying over it is not playing
	var theta := atan2(l.x, HOME.z - l.z)
	var r := Vector2(l.x, HOME.z - l.z).length()
	return absf(theta) <= PI / 4 + maxf(0.0, -inset) / 60.0 and r >= 45.0 + inset and r <= 123.0 - 34.0 * absf(theta / (PI / 4)) - inset

# Rather in front of her than behind her back, and never past the fence.
static func landing(field: Transform3D, p: Node3D) -> Vector3:
	var on_foot: bool = str(p.get("mode")) == "walk"
	var near := 6.0 if on_foot else 15.0
	var far := 14.0 if on_foot else 26.0
	var spot := p.global_position.move_toward(field * Vector3(0, 0, HOME.z - 75.0), near)
	for i in 24:
		var turn := randf_range(-1.7, 1.7) if i < 12 else randf_range(-PI, PI)
		var at := p.global_position + (-p.global_basis.z).rotated(Vector3.UP, turn) * randf_range(near, far)
		if on_grass(field, at, 2.0):
			spot = at
			break
	var l := field.affine_inverse() * spot
	return field * Vector3(l.x, 0, l.z)

static func tick(main: Node, id: int, p: Node3D, now: float) -> void:
	var f: Dictionary = main.fly.get(id, {})
	var field: Transform3D = main.lmx.fluor_field
	if f.is_empty() and p.global_position.distance_squared_to(field.origin) > 40000.0: return
	if f.is_empty():
		if on_grass(field, p.global_position):
			main.fly[id] = {"n": 0, "caught": 0, "flying": false, "at": now + 1.6}
			main._notify(id, "Fly Ball! Five balls are coming your way. Stand in the gold ring to catch one.")
		return
	if f.flying:
		if now - f.t0 >= FLIGHT: _down(main, id, p, f, now)
		return
	if not on_grass(field, p.global_position, -AWAY):
		main.fly.erase(id)   # stepping off ends it, and the next visit begins again
		return
	if not f.get("done", false) and now >= f.at:
		f.flying = true
		f.t0 = now
		f.land = landing(field, p)
		main.ball.rpc_id(id, field * HOME, f.land, FLIGHT)

static func _down(main: Node, id: int, p: Node3D, f: Dictionary, now: float) -> void:
	f.flying = false
	f.n += 1
	f.at = now + GAP
	f.done = f.n >= BALLS
	var got: bool = Vector2(p.global_position.x - f.land.x, p.global_position.z - f.land.z).length() <= REACH
	if got: f.caught += 1
	var left: int = BALLS - f.n
	var words: String = closing(f.caught) if f.done else ("Got it! " if got else "That one got away. ") + ("One more ball to come." if left == 1 else "%d balls to come." % left)
	if not got:
		main._notify(id, words)
		return
	main._award(id, BUCKS, words + " +%d Rabbit Bucks" % BUCKS)
	if id == main.multiplayer.get_unique_id(): main.minigame_fly_catch()
	else: main.minigame_fly_catch.rpc_id(id)

static func closing(caught: int) -> String:
	var how: String = ["The grass caught all five this time.", "One out of five, and it was a pretty one.", "Two out of five. The bullpen tips its caps.",
		"Three out of five! The crowd is on its feet.", "Four out of five! The crowd is on its feet.", "Five out of five! The crowd is on its feet."][clampi(caught, 0, 5)]
	return how + " Step off the outfield and back on for five more."

# --- what she sees ------------------------------------------------------------------------------------------------

static var _soft: GradientTexture2D
var from := Vector3.ZERO
var to := Vector3.ZERO
var secs := FLIGHT
var _t := 0.0
var _ball := MeshInstance3D.new()
var _shadow := MeshInstance3D.new()
var _ink := StandardMaterial3D.new()

func _init(a := Vector3.ZERO, b := Vector3.ZERO, s := FLIGHT):
	from = a
	to = b
	secs = s
	name = "FlyBall"

func _ready():
	add_to_group("fly_balls")
	var white := StandardMaterial3D.new()
	white.albedo_color = Color("f8f4e6")
	white.roughness = 0.7
	white.emission_enabled = true   # she looks up at its shaded side: still a white ball
	white.emission = white.albedo_color
	white.emission_energy_multiplier = 0.45
	var round_ := SphereMesh.new()
	round_.radius = 0.32
	round_.height = 0.64
	_ball.mesh = round_
	_ball.material_override = white
	add_child(_ball)
	if _soft == null:
		_soft = GradientTexture2D.new()
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.gradient = Gradient.new()
		_soft.gradient.set_color(0, Color(1, 1, 1, 1))
		_soft.gradient.set_color(1, Color(1, 1, 1, 0))
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(3.4, 3.4)
	_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ink.albedo_texture = _soft
	_shadow.mesh = sheet
	_shadow.material_override = _ink
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.position = to + Vector3.UP * 0.09
	add_child(_shadow)
	var gold := StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.albedo_color = preload("res://ui/palette.gd").HONEY
	var hoop := TorusMesh.new()
	hoop.inner_radius = REACH - 0.16
	hoop.outer_radius = REACH
	hoop.rings = 40
	hoop.ring_segments = 6
	var ring := MeshInstance3D.new()
	ring.mesh = hoop
	ring.material_override = gold
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = to + Vector3.UP * 0.12
	add_child(ring)
	var au := get_node_or_null("/root/Audio")
	if au: au.play_event("party_bat_hit", null, -6.0)
	_process(0.0)

func _process(dt: float):
	_t += dt
	var u := clampf(_t / secs, 0.0, 1.0)
	_ball.position = from.lerp(to, u) + Vector3.UP * (1.0 + 78.0 * u * (1.0 - u))    # 20 m at the top, as four seconds in the air ask for
	_shadow.scale = Vector3.ONE * lerpf(0.3, 1.0, u)                                   # small and faint, then the ball is close
	_ink.albedo_color = Color(0.05, 0.08, 0.06, lerpf(0.2, 0.75, u * u))
	if u >= 1.0: queue_free()
