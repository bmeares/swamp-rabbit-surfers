extends CanvasLayer
## Between two places: a round curtain closes, the next game's card stands on it until everybody is ready, and it opens again.
const KIT := preload("res://games/kit.gd")
const BUTTON := preload("res://games/button.gd")
const SHADE := """shader_type canvas_item;
uniform float open = 1.0; uniform vec4 col : source_color = vec4(1.0); uniform float aspect = 1.6;
float h(vec2 p){ return fract(sin(dot(p, vec2(12.98,78.2)))*43758.5); }
void fragment(){ vec2 p = (UV - .5) * vec2(aspect, 1.0); float d = length(p) / length(vec2(aspect, 1.0) * .5);
 float dots = smoothstep(.0, .02, length(fract(UV * vec2(aspect,1.0) * 9.0 + vec2(0.0, step(1.0, mod(floor(UV.y*0.0),2.0)))) - .5) - .16);
 COLOR = vec4(mix(col.rgb * 1.08, col.rgb, dots), step(open * 1.02, d)); }"""
var _rect: ColorRect
var _mat: ShaderMaterial
var _card: Control
var _ready_marks := {}
var closed := false
var _tween: Tween
var _seq := 0

func _ready():
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = SHADE
	_rect.material = _mat
	_rect.visible = false
	add_child(_rect)

func close(c: Color, secs := .45):
	if not is_inside_tree(): return
	_seq += 1
	if _tween: _tween.kill()
	_mat.set_shader_parameter("col", c)
	var v := _rect.get_viewport_rect().size
	_mat.set_shader_parameter("aspect", v.x / maxf(1.0, v.y))
	_rect.visible = true
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	closed = true
	if secs <= 0: _mat.set_shader_parameter("open", 0.0); return
	_tween = create_tween()
	_tween.tween_method(func(x): _mat.set_shader_parameter("open", x), 1.0, 0.0, secs).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await _tween.finished

func open(secs := .5):
	if not is_inside_tree(): return
	_seq += 1
	var my := _seq
	if _tween: _tween.kill()
	if _card:
		_card.queue_free()
		_card = null
	_tween = create_tween()
	_tween.tween_method(func(x): _mat.set_shader_parameter("open", x), 0.0, 1.0, secs).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await _tween.finished
	if my != _seq or not is_inside_tree(): return
	_rect.visible = false
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed = false

## The card before a game: name, place, one sentence, controls, and who is ready.
func card(info: Dictionary, line: String, seats: Array, touch: CanvasLayer = null):
	var k := 1.0 if touch else clampf(_rect.get_viewport_rect().size.y / 800.0, .7, 2.0)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	if touch:
		_card = touch.frame(self, 960.0, 176.0)
		_card.add_child(center)
	else:
		_card = center
		add_child(_card)
	var p := PanelContainer.new()
	var st := KIT.card(KIT.PAPER, int(34 * k), KIT.INK, 0, int(34 * k))
	st.shadow_size = int(20 * k)
	p.add_theme_stylebox_override("panel", st)
	p.custom_minimum_size = Vector2(720, 0) * k
	center.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", int(12 * k))
	p.add_child(v)
	var add := func(l: Label):
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	add.call(KIT.label(info.place, int(22 * k), Color(info.color).darkened(.15)))
	add.call(KIT.label(info.title, int(74 * k), KIT.INK, true))
	add.call(KIT.label(info.goal, int(27 * k), KIT.INK))
	var gap := Control.new()
	gap.custom_minimum_size.y = 8 * k
	v.add_child(gap)
	v.add_child(BUTTON.row(info.how, k * 1.15, false))
	var aids := []
	if info.get("auto_gas", false): aids.append("Auto gas on")
	if info.get("strong_steering", false): aids.append("The kart follows the road, you pick the lane")
	if not aids.is_empty(): add.call(KIT.label("  ·  ".join(aids), int(21 * k), KIT.TEAL.darkened(.22)))
	if line != "":
		var l := KIT.label(line, int(20 * k), KIT.INK.lightened(.25))
		add.call(l)
	_ready_marks.clear()
	if info.teams:
		var sides := HBoxContainer.new()
		sides.add_theme_constant_override("separation", int(14 * k))
		v.add_child(sides)
		for team in 2:
			var side := PanelContainer.new()
			side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var color: Color = KIT.TEAM[team]
			side.add_theme_stylebox_override("panel", KIT.card(color.lerp(KIT.PAPER, .65), int(20 * k), color, int(4 * k), int(12 * k)))
			sides.add_child(side)
			var list := VBoxContainer.new()
			list.add_theme_constant_override("separation", int(6 * k))
			side.add_child(list)
			var title := KIT.label(KIT.TEAM_NAME[team] + ["  ·  Left", "  ·  Right"][team], int(25 * k), KIT.INK, true)
			title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			list.add_child(title)
			_roster(list, seats.filter(func(s): return s.team == team), team, k)
	else: _roster(v, seats, -1, k)
	p.pivot_offset = Vector2(360, 200) * k
	p.scale = Vector2.ONE * .85
	create_tween().tween_property(p, "scale", Vector2.ONE, .35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _roster(parent: Control, seats: Array, team: int, k: float):
	var who := GridContainer.new()
	who.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	who.columns = 2 if team >= 0 else 4
	who.add_theme_constant_override("h_separation", int(8 * k))
	who.add_theme_constant_override("v_separation", int(6 * k))
	parent.add_child(who)
	var cpus := 0
	for s in seats:
		if not s.human():
			cpus += 1
			continue
		var color: Color = KIT.TEAM[team] if team >= 0 else s.color()
		var m := PanelContainer.new()
		m.add_theme_stylebox_override("panel", KIT.card(KIT.PAPER if team >= 0 else color.lerp(KIT.PAPER, .55), int(20 * k), color.darkened(.2), int(2 * k), int(6 * k)))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", int(6 * k))
		h.add_child(BUTTON.make("a", 24 * k))
		h.add_child(KIT.label(s.name, int(19 * k), KIT.INK))
		m.add_child(h)
		who.add_child(m)
		_ready_marks[s.id] = [m, color, k]
	if team >= 0 and cpus:
		var label := KIT.label("1 computer player" if cpus == 1 else "%d computer players" % cpus, int(20 * k), KIT.INK)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		parent.add_child(label)

func mark(id: int):
	if not _ready_marks.has(id): return
	var m: Array = _ready_marks[id]
	m[0].add_theme_stylebox_override("panel", KIT.card(m[1], int(20 * m[2]), KIT.INK, int(3 * m[2]), int(6 * m[2])))
	var b: Control = m[0].get_child(0).get_child(0)
	b.replace_by(KIT.label("✓", int(22 * m[2]), KIT.INK))
	b.queue_free()
	_ready_marks.erase(id)
