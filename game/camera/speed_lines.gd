extends CanvasLayer
# b40 FEEL: faint speed lines at the screen edges at sprint speed (player.speed_lines 0..1, already 0 with Settings >
# Reduce motion). 18 thin 2D streaks drifting outward in the outer ring of the frame; nothing drawn (and hidden) when
# still, so it costs nothing until the rider is flying along. Under every HUD layer; only over the follow camera.
const COUNT := 18
const ALPHA := 0.22        # at full strength (calm: just noticeable at the frame edges; 0.16 read as nothing on the Mac)
const CYCLE := 0.42        # s for a streak to cross its band
var player: Node
var _c: Control
var _t := 0.0
var _seed: Array[Vector2] = []  # per streak: angle, phase

func _init(p: Node = null):
	player = p
	name = "SpeedLines"
	layer = -1
	var rng := RandomNumberGenerator.new()
	rng.seed = 4040
	for i in COUNT:
		_seed.append(Vector2(TAU * (i + rng.randf_range(-0.3, 0.3)) / COUNT, rng.randf()))

func _ready():
	_c = Control.new()
	_c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw_lines)
	add_child(_c)
	visible = false

func _strength() -> float:
	if player == null or not is_instance_valid(player): return 0.0
	var s: float = player.get("speed_lines") if player.get("speed_lines") != null else 0.0
	if s <= 0.001: return 0.0
	var cam = player.get("cam")
	return s if cam != null and get_viewport().get_camera_3d() == cam else 0.0

func _process(dt: float):
	var s := _strength()
	visible = s > 0.0
	if not visible: return
	_t += dt
	_c.queue_redraw()

func _draw_lines():
	var s := _strength()
	if s <= 0.0: return
	var size := _c.size
	var ctr := size * 0.5
	var half := ctr.length()
	for i in COUNT:
		var a: float = _seed[i].x
		var u := fposmod(_t / CYCLE + _seed[i].y, 1.0)
		var dir := Vector2(cos(a), sin(a) * 0.72)
		var r0 := lerpf(0.66, 1.02, u) * half
		var r1 := r0 + 0.11 * half
		var fade := sin(u * PI)
		var col := Color(1, 1, 1, ALPHA * s * fade)
		_c.draw_line(ctr + dir * r0, ctr + dir * r1, col, lerpf(1.2, 2.4, fade), true)
