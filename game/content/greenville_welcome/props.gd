extends RefCounted
# A Greenville Welcome props: the gold route line, the photographer's spot, a delegate's phone (held up to
# photograph a landmark), and the existing e-bike, trolley and bag models. Cached vertex-coloured primitives
# (content/ride_props.gd helpers); no collision; everything is spawned at runtime and freed with the tour.
const RP = preload("res://content/ride_props.gd")
const CREAM := Color("f4e6bd")
const DARK := Color("253f40")
const GREEN := Color("5fc46a")
const GOLD := Color("f2c14e")
const CORAL := Color("e8724f")
const SKY := Color("6cb6d9")
const LINE_W := .55                 # m: the gold line's width on the ground
const LINE_LIFT := .09              # m above the surface (no z-fight with grass, brick or pavement)
const CHEVRON_EVERY := 4.0          # m between the arrows painted on the line
static var _meshes := {}
static var _material: StandardMaterial3D

static func _vertex_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new(); _material.vertex_color_use_as_albedo = true; _material.roughness = .85
	return _material

static func _instance(key: String, build: Callable) -> MeshInstance3D:
	if not _meshes.has(key):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		build.call(st)
		_meshes[key] = st.commit()
	var node := MeshInstance3D.new(); node.mesh = _meshes[key]; node.material_override = _vertex_material()
	return node

static func unshaded(color: Color, both_sides := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = color
	if color.a < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if both_sides: m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func label(text: String, color: Color, size := 64, pixel := .0085) -> Label3D:
	var l := Label3D.new(); l.text = text; l.font_size = size; l.pixel_size = pixel
	var light := color.get_luminance() > .6
	l.modulate = color if light else Color("fff6e4"); l.outline_size = 14 if light else 18; l.outline_modulate = DARK if light else color.darkened(.25)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.fixed_size = false
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return l

# The gold line: a flat ribbon over `pts` (world points on the surface, about a metre apart, in walking order)
# with darker chevrons pointing the way. One mesh per leg.
static func route_line(pts: PackedVector3Array) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.name = "GoldLine"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if pts.size() < 2: return mi
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge := Color(DARK, .55)
	var fill := Color(GOLD, .92)
	var acc := 0.0
	var next_chevron := CHEVRON_EVERY * .5
	for i in pts.size() - 1:
		var a: Vector3 = pts[i] + Vector3.UP * LINE_LIFT; var b: Vector3 = pts[i + 1] + Vector3.UP * LINE_LIFT
		var f := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var seg := f.length()
		if seg < .01: continue
		f /= seg
		var side := Vector3(-f.z, 0.0, f.x)
		for band in [[LINE_W * .5 + .07, edge, -.005], [LINE_W * .5, fill, 0.0]]:
			var w: float = band[0]; var c: Color = band[1]; var dy := Vector3.UP * float(band[2])
			_quad(st, a - side * w + dy, a + side * w + dy, b + side * w + dy, b - side * w + dy, c)
		while next_chevron < acc + seg:
			var p := a.lerp(b, (next_chevron - acc) / seg) + Vector3.UP * .01
			var tip := p + f * .3; var back := p - f * .2
			st.set_color(Color(DARK, .75))
			st.add_vertex(tip); st.add_vertex(back + side * .2); st.add_vertex(back - side * .2)
			next_chevron += CHEVRON_EVERY
		acc += seg
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.render_priority = 1
	mi.material_override = m
	return mi

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color):
	st.set_color(col)
	st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	st.add_vertex(a); st.add_vertex(c); st.add_vertex(d)

# The photographer's spot on the pavement: a gold ring.
static func spot_ring(radius: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.name = "Spot"
	var t := TorusMesh.new(); t.inner_radius = radius - .18; t.outer_radius = radius; t.rings = 28; t.ring_segments = 4
	mi.mesh = t; mi.material_override = unshaded(Color(GOLD, .85)); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(1, .2, 1)
	return mi

# A phone, held up by a delegate photographing a landmark.
static func phone() -> Node3D:
	return _instance("phone", func(st: SurfaceTool): RP._box(st, Vector3(.08, .15, .015), Vector3.ZERO, Color("1c1c22")))

# Shannon's e-bike, parked: the same model the rider gets.
static func ebike() -> Node3D:
	var node := Node3D.new(); node.name = "LoanEbike"
	node.add_child(preload("res://player/touring.gd").parked("ebike"))
	return node

# The welcome bags: paper bags with tissue on top and the rabbit on both sides, in two rows of three. They stand on
# the pavement at City Hall, and in a crate on the e-bike's rack.
static func bags(count: int, crate := false) -> Node3D:
	var node := Node3D.new(); node.name = "WelcomeBags"
	for i in count:
		var c := (i + i / 3) % 3
		var bag := _instance("bag_%d" % c, _bag.bind([CORAL, GOLD, RP.TEAL][c]))
		node.add_child(bag)
		bag.position = Vector3((i % 3 - 1) * .37, (.12 if i < 3 else .03) if crate else 0.0, (i / 3 - .5) * .24)   # the front row looks over the rear one
		bag.rotation.y = [.12, -.08, -.15, -.1, .14, .05][i % 6]
	if crate: node.add_child(_instance("bag_crate", _crate))
	return node

static func _bag(st: SurfaceTool, paper: Color):
	var c := paper.srgb_to_linear()
	var cream := CREAM.srgb_to_linear()
	RP._box(st, Vector3(.32, .36, .17), Vector3(0, .18, 0), c)
	RP._box(st, Vector3(.33, .035, .18), Vector3(0, .345, 0), c.lightened(.25))
	for i in 5:
		var x := -.12 + i * .06
		var z := .035 if i % 2 == 0 else -.035
		RP._pennant(st, Vector3(x - .05, .35, z), Vector3(x + .05, .35, z), Vector3(x + (i - 2) * .015, .47 - (i % 2) * .03, z * 1.6), cream)
	for z in [-.075, .075]:
		for x in [-.063, .063]: RP._tube(st, .008, .12, Vector3(x, .42, z), cream, Vector3(0, 0, x * 2.0))
		RP._tube(st, .008, .12, Vector3(0, .478, z), cream, Vector3(0, 0, PI * .5))
		var face: float = z * 1.17
		RP._tube(st, .062, .006, Vector3(0, .14, face), cream, Vector3(PI * .5, 0, 0))
		for x in [-.03, .03]: RP._box(st, Vector3(.03, .1, .006), Vector3(x, .23, face), cream, Vector3(0, 0, -x * 5.0))

static func _crate(st: SurfaceTool):
	var wood: Color = RP.WOOD.srgb_to_linear()
	RP._box(st, Vector3(1.16, .03, .5), Vector3(0, .015, 0), wood.darkened(.3))
	for y in [.05, .13]:
		for z in [-.25, .25]: RP._box(st, Vector3(1.18, .06, .025), Vector3(0, y, z), wood)
		for x in [-.58, .58]: RP._box(st, Vector3(.025, .06, .5), Vector3(x, y, 0), wood)

# The delegation's trolley: the game's Greenlink heritage trolley model, parked (no collision).
static func trolley() -> Node3D:
	var node := Node3D.new(); node.name = "WelcomeTrolley"
	var path := "res://assets/v2/vehicles/trolley.glb"
	if ResourceLoader.exists(path): node.add_child(load(path).instantiate())
	return node
