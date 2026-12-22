extends Node3D
# What stays on her porch: Dale's feeder over the rail, with a red visitor by day, Nico's paper star by the steps, which lights
# up after dark in the Christmas weeks, and beside the door the bells from Santa's sleigh, which ring when somebody comes in or
# out. In the meters of the cottage, like porch.gd.
const ART := "res://events/christmas/art/"
const VISITOR = preload("res://content/handwork/visitor.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const FEEDER := Vector3(-1.55, 1.99, 4.44)
const STAR := Vector3(2.03, 2.56, 4.80)     # over the steps
const TRAY := Vector3(.10, .035, .115)       # where a bird sits, on the feeder
const BELLS := Vector3(3.02, 2.12, 2.56)     # on the wall beside the door
const SHY := 2.6                             # m: closer than this, on the move, and he is off
var home: Node
var _feeder: MeshInstance3D
var _star: MeshInstance3D
var _glow: OmniLight3D
var _bird: Node3D
var _bells: MeshInstance3D
var _ring := 0.0                             # s they still swing
var _near_door := false
var _away := 6.0                             # s until the bird comes (back)
var _t := 0.0

func _ready():
	name = "ChristmasKeepsakes"

func hang(feeder: bool, star: bool, bells: bool):
	if feeder and _feeder == null: _feeder = _piece("bird_feeder", FEEDER)
	if bells and _bells == null: _bells = _piece("door_bells", BELLS)
	if star == (_star != null): return
	if star:
		_star = _piece("paper_star", STAR)
		_glow = OmniLight3D.new()
		_glow.light_color = Color("ffbe7a")
		_glow.omni_range = 3.0
		_glow.position = STAR + Vector3(0, -.30, -.25)
		add_child(_glow)
	else:
		_star.queue_free()
		_glow.queue_free()
		_star = null
		_glow = null

func _piece(id: String, at: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = load(ART + id + ".res")
	m.position = at
	m.visibility_range_end = 90.0
	add_child(m)
	return m

# Four times a second.
func look(night: float, riders: Array):
	if _star:
		_glow.light_energy = .75 * night
		_glow.visible = night > .05
	if _bells:
		var here := riders.any(func(r: Node3D): return r.global_position.distance_squared_to(_bells.global_position) < (1.9 if not _near_door else 6.0))
		if here and not _near_door:
			_ring = 1.8
			get_node("/root/Events").christmas.bells(_bells.global_position, -21.0)
		_near_door = here
	if _feeder == null: return
	var near := false; var close := false
	for r: Node3D in riders:
		var d := r.global_position.distance_to(_feeder.global_position)
		near = near or d < 34.0
		var still: bool = r.get("parked") == true or (r.get("velocity") as Vector3).length() < .3
		close = close or d < (1.1 if still else SHY)
	if is_instance_valid(_bird):
		if close or night > .45 or not near: _off(close)
		return
	_away -= .25
	if _away > 0.0 or close or not near or night > .3: return
	var bird := VISITOR.new()
	add_child(bird)
	var seat := _feeder.global_transform * TRAY
	bird.come("cardinal", seat, seat + home.lot_xf.basis * Vector3(.5, 0, 1), home.lot_xf.basis * Vector3(-.8, 0, .7))
	_bird = bird
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event("bird_cardinal", seat, -4.0)

func _off(startled: bool):
	var bird := _bird
	_bird = null
	_away = randf_range(9.0, 18.0)
	bird.set_process(false)
	bird._clip("fly")
	var way: Vector3 = home.lot_xf.basis * Vector3(-1.0, .62, .55)
	bird.look_at(bird.global_position + way.slide(Vector3.UP), Vector3.UP)
	var tw := bird.create_tween()
	tw.tween_property(bird, "global_position", bird.global_position + way * 11.0, 1.7 if startled else 2.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(bird.queue_free)

func _process(dt: float):
	if FEEL.reduce_motion(): return
	_t += dt
	if _feeder: _feeder.rotation = Vector3(.018 * sin(_t * 1.1), 0, .026 * sin(_t * .83))
	if _star: _star.rotation.y = .5 * sin(_t * .31)
	if _ring > 0.0:
		_ring = maxf(0.0, _ring - dt)
		_bells.rotation.z = .11 * _ring / 1.8 * sin(_t * 9.0)
