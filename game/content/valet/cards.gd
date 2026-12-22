extends CanvasLayer
# Everything that hangs over people's heads at the bike valet, drawn flat on the screen: words in the same cream card as
# any hello in town (ui/speech_card.gd) and round cards with half a ribbon. They keep their size, so she can read them
# from the racks on a Deck and from the couch. On a divided screen every view has its own set.
const OVERHEAD = preload("res://content/valet/overhead.gd")
const SPEECH = preload("res://ui/speech_card.gd")
const RULES = preload("res://content/valet/rules.gd")
const HEAD_PX := 96.0
const SADDLE_PX := 72.0
const FAR_M := 15.0          # farther away the ribbons get smaller
const GAP := 7.0
var stage: RefCounted        # stage.gd: where in the picture there is room for words
var _heads: Array = []
var _views: Array = []       # {frame, ribbons, words, rows: overhead -> {card, badge, said, ribbon, a, b}}

func _init():
	name = "ValetCards"
	layer = 1                # over the views, under the signs (as content/hellos.gd)

func add() -> RefCounted:
	var o := OVERHEAD.new()
	_heads.append(o)
	return o

func remove(o: RefCounted):
	_heads.erase(o)
	for v in _views:
		if not v.rows.has(o): continue
		for n in [v.rows[o].card, v.rows[o].badge]: if is_instance_valid(n): n.queue_free()
		v.rows.erase(o)

func _view(i: int) -> Dictionary:
	while _views.size() <= i:
		var frame := Control.new()
		frame.clip_contents = true
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(frame)
		var layers := []
		for k in 2:
			var sheet := Control.new()
			sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sheet.z_index = k * 80      # words over every ribbon
			frame.add_child(sheet)
			layers.append(sheet)
		_views.append({"frame": frame, "ribbons": layers[0], "words": layers[1], "rows": {}})
	return _views[i]

# `lenses`: {cam, rect} of every view on this screen (mission.gd). Every drawn frame, after the people have moved.
func draw(lenses: Array, dt: float):
	for o in _heads: o.left = maxf(0.0, o.left - dt)
	for i in maxi(lenses.size(), _views.size()):
		var v := _view(i)
		v.frame.visible = i < lenses.size()
		if not v.frame.visible: continue
		var rect: Rect2 = lenses[i].rect
		v.frame.position = rect.position
		v.frame.size = rect.size
		var lens: Camera3D = lenses[i].cam
		var view := lens.get_global_transform_interpolated().orthonormalized().affine_inverse()
		var half := tan(deg_to_rad(lens.fov) * .5)
		var room := Rect2(rect.size * stage.room.position, rect.size * stage.room.size) if lenses.size() == 1 else Rect2(Vector2.ZERO, rect.size).grow_individual(-12, -12, -12, -70)
		for o in _heads: _set_down(v, o, view, half, rect.size, room, dt)

func _set_down(v: Dictionary, o: RefCounted, view: Transform3D, half: float, size: Vector2, room: Rect2, dt: float):
	var row: Dictionary = v.rows.get(o, {})
	var wants: bool = o.here and o.at.is_finite()
	if row.is_empty():
		if not wants or not (o.ribbon_on or o.left > 0.0): return
		row = {"card": null, "badge": null, "said": -1, "ribbon": [], "a": 0.0, "b": 0.0}
		v.rows[o] = row
	var local: Vector3 = view * o.at if wants else Vector3(0, 0, 1)
	var behind := local.z > -.4
	var tip := Vector2(size.x * (0.0 if local.x < 0.0 else 1.0), size.y * .45)
	if not behind: tip = size * .5 + Vector2(local.x, -local.y) / (-local.z * half) * size.y * .5
	# the ribbon
	row.b = move_toward(row.b, 1.0 if wants and o.ribbon_on and not behind else 0.0, dt * 5.0)
	var tall := 0.0
	if row.b > 0.0:
		if not is_instance_valid(row.badge) or row.ribbon != [o.ribbon, o.half_side]: _new_badge(v, o, row)
		var k := minf(1.0, FAR_M / maxf(-local.z, .5))
		var px: float = (SADDLE_PX if o.saddle else HEAD_PX) * k
		row.badge.visible = not behind
		row.badge.scale = Vector2.ONE * px / row.badge.size.x * (1.0 - pow(1.0 - row.b, 2.0) * .5 + .12 * sin(row.b * PI))
		row.badge.position = tip - Vector2(0, px * .5 + GAP) - row.badge.size * .5
		row.badge.modulate.a = minf(1.0, row.b * 1.6)
		row.badge.z_index = clampi(60 - int(-local.z * 3.0), 0, 60)
		if o.ribbon_on and not o.saddle: tall = px + GAP
	elif is_instance_valid(row.badge):
		row.badge.queue_free()
		row.badge = null
	# the words
	row.a = move_toward(row.a, 1.0 if wants and o.left > 0.0 else 0.0, dt * 6.0)
	if row.a <= 0.0:
		if is_instance_valid(row.card): row.card.queue_free()
		row.card = null
		return
	if not is_instance_valid(row.card):
		row.card = SPEECH.new()
		row.said = -1
		v.words.add_child(row.card)
	if row.said != o.said and o.left > 0.0:
		row.said = o.said
		row.card.put(o.who, o.line)
	row.card.modulate.a = row.a
	row.card.place(tip - Vector2(0, tall + GAP * .6), room, behind or tip.x < 0.0 or tip.x > size.x)

func _new_badge(v: Dictionary, o: RefCounted, row: Dictionary):
	if is_instance_valid(row.badge): row.badge.queue_free()
	var badge := ColorRect.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size = Vector2.ONE * 112.0
	badge.pivot_offset = badge.size * .5
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://content/valet/badge.gdshader")
	var r: Dictionary = RULES.RIBBONS[o.ribbon]
	paint.set_shader_parameter("px", badge.size.x)
	paint.set_shader_parameter("ground", Color(r.ground))
	paint.set_shader_parameter("mark", Color(r.mark))
	paint.set_shader_parameter("pattern", int(r.pattern))
	paint.set_shader_parameter("half_side", o.half_side)
	badge.material = paint
	v.ribbons.add_child(badge)
	row.badge = badge
	row.ribbon = [o.ribbon, o.half_side]
