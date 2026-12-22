extends SubViewportContainer
# One thing out of the water on a small stage of its own, turning slowly: the Fish page of the scrapbook.
const TACKLE = preload("res://interact/fishing/tackle.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const FOV := 26.0
const TURN := 3.44             # rad: swims to the left and looks at us a little
var _view := SubViewport.new()
var _cam := Camera3D.new()
var _thing := MeshInstance3D.new()
var _alive := false
var _beat := 0.0
var _t := 0.0

func _init():
	name = "Showcase"
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	light(_view)
	_cam.fov = FOV
	_view.add_child(_cam)
	_thing.material_override = TACKLE.coat()
	_view.add_child(_thing)

# Also for tools/fish_cards.gd, so that the small pictures and this are the same.
static func light(view: SubViewport):
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_CLEAR_COLOR
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color("dfe8ee")
	air.environment.ambient_light_energy = .62
	view.add_child(air)
	for spec in [[Vector3(-.95, .55, 0), Color("fff0d8"), 1.15], [Vector3(-.35, -1.0, 0), Color("cfe4f2"), .30]]:
		var sun := DirectionalLight3D.new()
		sun.rotation = spec[0]
		sun.light_color = spec[1]
		sun.light_energy = spec[2]
		view.add_child(sun)

func put(id: String, alive: bool):
	_thing.mesh = TACKLE.model(id)
	_alive = alive
	_beat = .16 if alive else 0.0
	_t = 0.0
	var box := _thing.mesh.get_aabb()
	var wide := maxf(box.size.x, box.size.z) * 1.14
	var half := tan(deg_to_rad(FOV) * .5) * 2.0
	var far := maxf(box.size.y * 1.35 / half, wide / (half * maxf(1.0, size.x / maxf(1.0, size.y)))) + box.size.z * .3
	_cam.look_at_from_position(Vector3(0, box.get_center().y + far * .16, far), Vector3(0, box.get_center().y, 0))
	_place()

func wiggle():
	_beat = .30 if _alive else 0.0
	if not _alive: _t += .8

func _process(dt: float):
	if not is_visible_in_tree() or _thing.mesh == null: return
	if not FEEL.reduce_motion(): _t += dt
	_beat = move_toward(_beat, .035 if _alive else 0.0, dt * .22)
	_place()

func _place():
	_thing.rotation.y = TURN + _t * .42
	_thing.set_instance_shader_parameter("beat", _beat)
