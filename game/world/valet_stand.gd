extends Node3D
# Mary's stand under South Main: eight wheel stands fanned out either side of the sign, ribbon rolls on the counter and
# a string of bulbs from lantern to sign to lantern. The stands are empty until somebody parks (content/valet/).
# Built once by meeting_places.gd. Every stand has its own footing, because the bank falls toward both ends.
const ART := "res://content/valet/art/"
const MARY := Vector2(-40., -25.4)
const TOWARD := Vector2(.707107, -.707107)       # from Mary to the trail
const ALONG := Vector2(-.707107, -.707107)       # upstream
const ROW := [1.15, 1.95, 2.75, 3.55, 4.35, -2.66, -3.46, -4.26]   # m along the row, first the stand next to the sign
const HUB := -3.24          # m from Mary's line: where the front wheels stand
const FAN := .36            # rad: every bike turns its nose to the sign, so baskets and ribbons show from the trail
const FRONT_HUB := .655     # m from the middle of a bike to its front wheel (content/valet/bicycle.gd)
const REAR_HUB := .68
const BULB_GAP := .62

var slots: Array[Transform3D] = []      # where a parked bike stands: its middle, on the ground, facing the bank
var bulbs: MeshInstance3D
var halos: MultiMeshInstance3D
var board: Node3D                       # only there on days when anybody may help
var glow: OmniLight3D                   # evening gold on the row; content/valet/mission.gd raises it at the golden hour
var sunset: SpotLight3D                 # and the low sun that the river throws up under the bridge
var _city: Node
var _hung: Array = []                   # where the bulbs are

static func spot(along: float, toward: float) -> Vector2:
	return MARY + ALONG * along + TOWARD * toward

func build(places: Node3D, sign: Node3D, lanterns: Array):
	name = "ValetStand"
	_city = places.city
	places.add_child(self)
	for i in ROW.size(): _stand(i, float(ROW[i]))
	var rolls := MeshInstance3D.new()
	rolls.name = "RibbonRolls"
	rolls.mesh = load(ART + "spools.res")
	rolls.position = Vector3(-.03, .937, .24)
	rolls.visibility_range_end = 40.
	sign.add_child(rolls)
	_string([_top(lanterns[0], 2.97), sign.to_global(Vector3(-1.14, 2.70, 0)), sign.to_global(Vector3(1.14, 2.70, 0)), _top(lanterns[1], 2.97)])
	glow = OmniLight3D.new()
	glow.name = "GoldenGlow"
	glow.light_color = Color("ffb765")
	glow.light_energy = 0.
	glow.omni_range = 8.5
	glow.omni_attenuation = .9
	glow.shadow_enabled = false
	glow.visible = false
	add_child(glow)
	glow.global_position = _city.ground(spot(.6, 1.2), true) + Vector3.UP * 3.1
	sunset = SpotLight3D.new()
	sunset.name = "LowSun"
	sunset.light_color = Color("ff9f45")
	sunset.light_energy = 0.
	sunset.spot_range = 24.
	sunset.spot_angle = 34.
	sunset.spot_attenuation = .5
	sunset.spot_angle_attenuation = .7
	sunset.shadow_enabled = true
	sunset.shadow_blur = 1.6
	sunset.distance_fade_enabled = true
	sunset.distance_fade_begin = 45.
	sunset.distance_fade_length = 12.
	sunset.visible = false
	add_child(sunset)
	var from: Vector3 = _city.ground(spot(10.5, 5.6), true) + Vector3.UP * 2.7
	sunset.look_at_from_position(from, _city.ground(spot(-1.2, -2.6), true) + Vector3.UP * .5)

func _top(lantern: Node3D, h: float) -> Vector3:
	return lantern.global_position + Vector3.UP * h

func _stand(i: int, along: float):
	# nose to the sign: the right-hand bikes look a little left, the left-hand ones a little right
	var nose := (-TOWARD * cos(FAN) - ALONG * sin(FAN) * signf(along)).normalized()
	var hub := spot(along, HUB)
	var front: Vector3 = _city.ground(hub, true)
	var rear: Vector3 = _city.ground(hub - nose * (FRONT_HUB + REAR_HUB), true)
	var facing := Basis.looking_at(front - rear, Vector3.UP)
	slots.append(Transform3D(facing, front - facing * Vector3(0, 0, -FRONT_HUB)))
	var item := MeshInstance3D.new()
	item.name = "WheelStand%d" % i
	item.mesh = load(ART + "rack.res")
	item.visibility_range_end = 70.
	item.visibility_range_end_margin = 4.
	add_child(item)
	item.global_transform = Transform3D(facing, front)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(.26, .56, .5)
	shape.position = Vector3(0, .28, -.22)
	body.add_child(shape)
	item.add_child(body)

# One wire and its bulbs, a single mesh. They sag between the posts like any string somebody hung by hand.
func _string(posts: Array):
	var wire := SurfaceTool.new()
	wire.begin(Mesh.PRIMITIVE_TRIANGLES)
	var origin: Vector3 = posts[1]
	for k in posts.size() - 1:
		var a: Vector3 = posts[k] - origin
		var b: Vector3 = posts[k + 1] - origin
		var span := a.distance_to(b)
		var sag := .035 * span * span * .35 if span > 3. else .10
		var steps := maxi(4, roundi(span / BULB_GAP))
		var last := a
		for i in range(1, steps + 1):
			var u := float(i) / steps
			var at := a.lerp(b, u) + Vector3.DOWN * sag * 4. * u * (1. - u)
			_line(wire, last, at)
			if i < steps: _bulb(wire, at)
			last = at
	bulbs = MeshInstance3D.new()
	bulbs.name = "BulbString"
	bulbs.mesh = wire.commit()
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://content/valet/bulbs.gdshader")
	bulbs.mesh.surface_set_material(0, paint)
	bulbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bulbs.visibility_range_end = 110.
	add_child(bulbs)
	bulbs.global_position = origin
	halos = MultiMeshInstance3D.new()
	halos.name = "BulbHalos"
	halos.multimesh = MultiMesh.new()
	halos.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var sheet := QuadMesh.new()
	sheet.size = Vector2.ONE * .5
	halos.multimesh.mesh = sheet
	halos.multimesh.instance_count = _hung.size()
	for i in _hung.size(): halos.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, _hung[i]))
	halos.material_override = ShaderMaterial.new()
	halos.material_override.shader = preload("res://content/valet/halo.gdshader")
	halos.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halos.visibility_range_end = 80.
	add_child(halos)
	halos.global_position = origin

func _line(st: SurfaceTool, a: Vector3, b: Vector3):
	var dir := a.direction_to(b)
	var u := dir.cross(Vector3.UP).normalized() * .011
	var v := dir.cross(u).normalized() * .011
	st.set_color(Color(.07, .08, .07, 0.))
	for i in 3:
		var p := u * cos(TAU * i / 3.) + v * sin(TAU * i / 3.)
		var q := u * cos(TAU * (i + 1) / 3.) + v * sin(TAU * (i + 1) / 3.)
		for corner in [[a + p, p], [b + p, p], [a + q, q], [a + q, q], [b + p, p], [b + q, q]]:
			st.set_normal((corner[1] as Vector3).normalized())
			st.add_vertex(corner[0])

func _bulb(st: SurfaceTool, at: Vector3):
	_hung.append(at + Vector3.DOWN * .105)
	_ball(st, at + Vector3.DOWN * .03, Vector3(.024, .035, .024), Color(.07, .08, .07, 0.), 5, 3)
	_ball(st, at + Vector3.DOWN * .105, Vector3(.05, .058, .05), Color(1., .80, .46, 1.), 8, 6)

func _ball(st: SurfaceTool, at: Vector3, size: Vector3, tint: Color, around: int, rows: int):
	st.set_color(tint)
	for i in rows:
		for j in around:
			var ring := []
			for c in [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
				var lat := PI * float(c[0]) / rows
				var lon := TAU * float(c[1]) / around
				ring.append(Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon)))
			for k in ([0, 1, 2, 0, 2, 3] if i > 0 and i < rows - 1 else ([0, 2, 3] if i == 0 else [0, 1, 2])):
				st.set_normal((ring[k] / size).normalized())
				st.add_vertex(at + ring[k] * size)

# The board at the edge of the trail, to be read from both ways.
func set_open(on: bool):
	if is_instance_valid(board): board.visible = on
	if is_instance_valid(board) or not on: return
	board = Node3D.new()
	board.name = "OpenToday"
	add_child(board)
	var at: Vector3 = _city.ground(spot(6.1, .35), true)
	board.global_transform = Transform3D(Basis(Vector3.UP, atan2(ALONG.x, ALONG.y) - .42), at)
	var item := MeshInstance3D.new()
	item.mesh = load(ART + "open_board.res")
	item.visibility_range_end = 90.
	board.add_child(item)
	for s in [-1., 1.]:
		for line in [["Bike Valet", .285, .115, true], ["open today", .165, .085, false]]:
			var words := Label3D.new()
			words.text = line[0]
			words.font = preload("res://ui/ui_fonts.gd").heading() if line[3] else preload("res://ui/ui_fonts.gd").bold()
			words.font_size = 72
			words.pixel_size = float(line[2]) / 72.
			words.outline_size = 0
			words.modulate = Color("fff0cf") if line[3] else Color("ffd15c")
			words.double_sided = false
			words.visibility_range_end = 45.
			var lean := Basis(Vector3.RIGHT, s * -.19)
			words.transform = Transform3D(lean * Basis(Vector3.UP, 0. if s > 0. else PI), Vector3(0, .475, s * .098) + lean * Vector3(0, float(line[1]), s * .0225))
			board.add_child(words)
	var bow := MeshInstance3D.new()
	bow.mesh = load(ART + "ribbon_bow.res")
	bow.position = Vector3(0, .955, .02)
	bow.scale = Vector3.ONE * 1.25
	bow.visibility_range_end = 60.
	board.add_child(bow)
	preload("res://content/valet/rules.gd").dye(bow, 6)

# 0 by day, 1 when the light turns: the bulbs come on one after another and the row turns gold.
func set_evening(amount: float):
	bulbs.set_instance_shader_parameter("lit", amount)
	halos.set_instance_shader_parameter("lit", amount)
	glow.light_energy = .8 * amount
	glow.visible = amount > .01
	var gold := smoothstep(.5, 1., amount)      # only once the light turns, not for the bulbs of an open day
	sunset.light_energy = 11. * gold
	sunset.visible = gold > .01
