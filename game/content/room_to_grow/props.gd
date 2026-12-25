extends RefCounted
# Room to Grow props: the models of assets-src/room_to_grow/build.py (art/*.glb, one paint), the yard's draped floor and
# fence, the few flat signs the yard answers with, and confetti. No collision: nothing here changes the city or can catch a rider.
const RULES = preload("res://content/room_to_grow/rules.gd")
const PAPER := Color("fff6e2")
const CREAM := Color("f7e8c8")
const DARK := Color("3b2a33")
const GREEN := Color("6fb85c")
const RED := Color("d9583f")
const GREY := Color("cfc0a4")
const GOLD := Color("f4b94c")
const KIT_COLORS := {"ball": Color("de6e43"), "blocks": Color("6fb4d2"), "paint": Color("8a659c"), "books": Color("6f9c46")}
const WISH := {"ball": preload("res://content/room_to_grow/art/wish_ball.png"), "blocks": preload("res://content/room_to_grow/art/wish_blocks.png"),
	"paint": preload("res://content/room_to_grow/art/wish_paint.png"), "books": preload("res://content/room_to_grow/art/wish_books.png")}
const FILES := ["yard", "toys", "day"]
const FLOOR := [Color("ecd7a6"), Color("e0c48c")]   # the tiles, by turns
const CHIPS := Color("b88d62")                      # wood chips between and around them
const FLOOR_LIFT := .06
# Children of the neighborhood: everybody looks like somebody else.
const KID_ROWS := [
	{"id": "rtg_kid_0", "age_band": "child", "sex": "female", "body_type": "average", "outfit_style": "casual", "outfit_colour": "#E8724F", "hair": "ponytail", "face": "round"},
	{"id": "rtg_kid_1", "age_band": "child", "sex": "male", "body_type": "average", "outfit_style": "hoodie", "outfit_colour": "#6CB6D9", "hair": "swept", "face": "freckles"},
	{"id": "rtg_kid_2", "age_band": "child", "sex": "female", "body_type": "average", "outfit_style": "sundress", "outfit_colour": "#F2C14E", "hair": "curls", "face": "round"},
	{"id": "rtg_kid_3", "age_band": "child", "sex": "male", "body_type": "average", "outfit_style": "casual", "outfit_colour": "#8BC97B", "hair": "crop", "face": "glasses"},
	{"id": "rtg_kid_4", "age_band": "child", "sex": "female", "body_type": "average", "outfit_style": "hoodie", "outfit_colour": "#B98AC4", "hair": "bob", "face": "oval"},
	{"id": "rtg_kid_5", "age_band": "child", "sex": "male", "body_type": "average", "outfit_style": "casual", "outfit_colour": "#F0A24A", "hair": "afro", "face": "round"},
	{"id": "rtg_kid_6", "age_band": "child", "sex": "female", "body_type": "average", "outfit_style": "sundress", "outfit_colour": "#5FB0A6", "hair": "bun", "face": "freckles"},
	{"id": "rtg_kid_7", "age_band": "child", "sex": "male", "body_type": "average", "outfit_style": "hoodie", "outfit_colour": "#D96A6A", "hair": "curls", "face": "oval"},
]
const CARER_ROW := {"id": "rtg_carer", "age_band": "adult", "sex": "female", "body_type": "average", "outfit_style": "casual", "outfit_colour": "#2F6F9E", "hair": "bob"}
const PARENT_ROWS := [
	{"id": "rtg_parent_0", "age_band": "adult", "sex": "male", "body_type": "average", "outfit_colour": "#7A2E3A", "hair": "crop"},
	{"id": "rtg_parent_1", "age_band": "adult", "sex": "female", "body_type": "slim", "outfit_colour": "#26415E", "hair": "ponytail"},
	{"id": "rtg_parent_2", "age_band": "senior", "sex": "female", "body_type": "average", "outfit_colour": "#5A4632", "hair": "crop"},
]
static var _models := {}
static var _paint: ShaderMaterial

static func paint() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new(); _paint.shader = preload("res://content/room_to_grow/art/paint.gdshader")
	return _paint

static func mesh(id: String) -> Mesh:
	if _models.is_empty():
		for file in FILES:
			var scene: Node = load("res://content/room_to_grow/art/%s.glb" % file).instantiate()
			for m: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false): _models[String(m.name)] = m.mesh
			scene.free()
	return _models.get(id)

static func model(id: String, scale := 1.0) -> MeshInstance3D:
	var node := MeshInstance3D.new(); node.name = id
	node.mesh = mesh(id); node.material_override = paint()
	node.scale = Vector3.ONE * scale
	node.visibility_range_end = 200.0
	return node

static func unshaded(color: Color, both_sides := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = color
	if color.a < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if both_sides: m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

# --- the four yard pieces (local -Z is the piece's front: the seats look that way) ---------
static func piece(id: String) -> Node3D: return model(id)

# A crate in the kit's color with the toy looking out of it, and the toy alone (about 0.4 m).
static func kit(kind: String) -> Node3D: return model("kit_" + kind)
static func toy(kind: String, scale := 1.0) -> Node3D: return model("toy_" + kind, scale)

# --- the yard frame -----------------------------------------------------------------------
# ground: Callable(yard-local Vector2) -> world Vector3. Everything flat is draped, so a sloped lawn never swallows it.
static func yard_mat(ground: Callable) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var all := RULES.GRID * RULES.CELL_M * .5 + .12
	_pad(st, ground, Vector2.ZERO, all, .5, FLOOR_LIFT - .03, Color(CHIPS, .65), 20)
	for c in RULES.GRID * RULES.GRID:
		var at := RULES.col_row(c)
		_pad(st, ground, RULES.cell_local(c), RULES.CELL_M * .5 - .06, .30, FLOOR_LIFT, Color(FLOOR[(at.x + at.y) % 2], .65), 6)
	var mi := MeshInstance3D.new(); mi.mesh = st.commit()
	mi.material_override = paint(); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# A square with round corners lying on the ground, its rim turned down into it.
static func _pad(st: SurfaceTool, ground: Callable, mid: Vector2, half: float, corner: float, lift: float, color: Color, n: int):
	var rows := []
	for j in n + 3:
		var row := []
		for i in n + 3:
			var q := Vector2(clampi(i - 1, 0, n), clampi(j - 1, 0, n)) / n * 2.0 - Vector2.ONE
			var at := q * half
			var over := at.abs() - Vector2.ONE * (half - corner)
			if over.x > 0.0 and over.y > 0.0 and over.length() > corner:
				at = (Vector2.ONE * (half - corner) + over.normalized() * corner) * at.sign()
			var rim := i == 0 or j == 0 or i == n + 2 or j == n + 2
			row.append(ground.call(mid + at) + Vector3.UP * (lift - (.10 if rim else 0.0)))
		rows.append(row)
	for j in n + 2:
		for i in n + 2:
			var rim := i == 0 or j == 0 or i == n + 1 or j == n + 1
			for k in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				st.set_color(color if not rim else Color(color.darkened(.18), color.a)); st.set_normal(Vector3.UP); st.add_vertex(rows[j + k[1]][i + k[0]])

const FENCE_M := RULES.GRID * RULES.CELL_M * .5 + .16   # from the middle

static func gate_spot() -> Vector2:
	return Vector2(-FENCE_M, RULES.cell_local(RULES.GATE_CELL).y)

# One side of the fence. It follows the lawn: a panel leans from one post to the next. Drawn as two batches.
static func fence(parent: Node3D, ground: Callable, side: Vector2):
	var half := FENCE_M
	var gate_y := RULES.cell_local(RULES.GATE_CELL).y
	var panels: Array[Transform3D] = []; var posts: Array[Transform3D] = []
	for out: Vector2 in [side]:
		var along := out.orthogonal()
		var n := RULES.GRID * 2
		for i in n + 1:
			var t := lerpf(-half, half, float(i) / n)
			var a := out * half + along * t
			var in_gate := out == Vector2.LEFT and absf(a.y - gate_y) < RULES.CELL_M * .55
			var corner_taken: bool = i in [0, n] and out in [Vector2.UP]      # the open side comes last, between two corners
			if not in_gate and not corner_taken and (i > 0 or out == Vector2.LEFT): posts.append(Transform3D(Basis.IDENTITY, ground.call(a)))
			if i == n: continue
			var b := out * half + along * lerpf(-half, half, float(i + 1) / n)
			if out == Vector2.LEFT and absf((a.y + b.y) * .5 - gate_y) < RULES.CELL_M * .5: continue
			var from: Vector3 = ground.call(a); var to: Vector3 = ground.call(b)
			var x := Vector3(-out.x, 0, -out.y)
			var z := (to - from) if x.cross(Vector3.UP).dot(to - from) > 0.0 else (from - to)
			var up := z.normalized().cross(x)
			panels.append(Transform3D(Basis(x, up, z / 1.1), (from + to) * .5))
	for batch in [["fence", panels], ["post", posts]]:
		var many := MultiMesh.new(); many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh(batch[0]); many.instance_count = batch[1].size()
		for i in batch[1].size(): many.set_instance_transform(i, batch[1][i])
		var node := MultiMeshInstance3D.new(); node.name = "%s_%d_%d" % [batch[0], side.x, side.y]; node.multimesh = many; node.material_override = paint()
		node.visibility_range_end = 200.0
		parent.add_child(node)

# The way in, with the bell on its bracket: swing(gate) rings it.
static func gate() -> Node3D:
	var node := model("gate")
	var bell := model("bell"); bell.name = "Bell"
	node.add_child(bell); bell.position = Vector3(-.36, 1.49, -1.02)
	return node

static func swing(gate: Node3D):
	var bell: Node3D = gate.get_node_or_null("Bell") if is_instance_valid(gate) else null
	if bell == null: return
	var tween := bell.create_tween()
	for a in [.75, -.65, .5, -.36, .22, -.1, 0.0]: tween.tween_property(bell, "rotation:z", a, .20).set_trans(Tween.TRANS_SINE)

static func pallet() -> Node3D: return model("pallet")

# --- what the yard answers with, flat on its floor ---------------------------------------------
# The tiles the caregivers can watch.
static func cell_tint(ground: Callable, cells: Array, color: Color) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in cells: _pad(st, ground, RULES.cell_local(int(c)), RULES.CELL_M * .5 - .14, .26, FLOOR_LIFT + .035, Color.WHITE, 6)
	return _flat(st.commit(), Color(color, .5))

static func _flat(what: Mesh, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = what
	mi.material_override = unshaded(color); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# One footprint of the walk to the pickup desk, toes to -Z; the beat shows them one by one.
static var _sole: ArrayMesh
static func footprint(color: Color) -> MeshInstance3D:
	if _sole == null:
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for part in [[Vector2(0, -.07), Vector2(.085, .13)], [Vector2(0, .14), Vector2(.065, .07)]]:
			for i in 14:
				for q: Vector2 in [Vector2.ZERO, Vector2.from_angle(TAU * i / 14.0), Vector2.from_angle(TAU * (i + 1) / 14.0)]:
					var at: Vector2 = part[0] + q * part[1]
					st.set_normal(Vector3.UP); st.add_vertex(Vector3(at.x, 0, at.y))
		_sole = st.commit()
	return _flat(_sole, color)

# The garden's quiet ripple: a flat ring that the beat pulses outwards.
static func ripple(color: Color) -> MeshInstance3D:
	var ring := TorusMesh.new(); ring.inner_radius = 1.0; ring.outer_radius = 1.12; ring.rings = 32; ring.ring_segments = 4
	var mi := _flat(ring, Color(color, .8)); mi.scale = Vector3(1, .1, 1)
	return mi

# The tile a piece would go to; the little chevron shows which way it will look.
static func cursor(ground: Callable) -> Node3D:
	var node := Node3D.new()
	var plate := _flat(null, Color(GOLD, .55)); plate.name = "Plate"; node.add_child(plate)
	plate.set_meta("ground", ground)
	var way := MeshInstance3D.new(); way.name = "Way"
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in [[0, 1, 2], [0, 2, 3], [0, 4, 5], [0, 5, 1]]:
		for i in k:
			var q: Vector2 = [Vector2(0, -.30), Vector2(0, -.02), Vector2(-.42, .30), Vector2(-.42, .06), Vector2(.42, .06), Vector2(.42, .30)][i]
			st.set_normal(Vector3.UP); st.add_vertex(Vector3(q.x, 0, q.y))
	way.mesh = st.commit(); way.material_override = unshaded(PAPER); way.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(way)
	return node

static func aim_cursor(node: Node3D, cell: int, facing := -1):
	var plate: MeshInstance3D = node.get_node("Plate")
	var ground: Callable = plate.get_meta("ground")
	if int(node.get_meta("cell", -1)) != cell:
		node.set_meta("cell", cell)
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_pad(st, ground, RULES.cell_local(cell), RULES.CELL_M * .5 - .06, .30, FLOOR_LIFT + .05, Color.WHITE, 6)
		plate.mesh = st.commit()
	var way: MeshInstance3D = node.get_node("Way")
	way.visible = facing >= 0
	if facing < 0: return
	var d := Vector2(RULES.DIRS[facing])
	way.global_position = ground.call(RULES.cell_local(cell) + d * .62) + Vector3.UP * (FLOOR_LIFT + .09)
	way.rotation.y = atan2(-d.x, -d.y)

static func tip_arrow() -> Node3D: return model("arrow")

# The few words of a red sign, over the piece they are about.
static func hint(text: String, color: Color) -> Label3D:
	var l := Label3D.new(); l.text = text; l.font = preload("res://ui/hud_art.gd").bold(); l.font_size = 48; l.pixel_size = .0052
	l.modulate = PAPER; l.outline_size = 20; l.outline_modulate = color.darkened(.35)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.render_priority = 5; l.outline_render_priority = 4
	return l

static func flyer() -> MeshInstance3D:
	var mi := model("flyer"); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# Where a family waits for a flyer: a golden ring lying on the street, however the street lies. ground: Callable(world xz) -> world Vector3.
static func wave_ring(ground: Callable, mid: Vector2) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 64
	var rows := []
	for r: float in [RULES.WAVE_ZONE_M * .55, RULES.WAVE_ZONE_M * .55 + .13, RULES.WAVE_ZONE_M * .55 + .26]:
		rows.append(range(n + 1).map(func(i): return ground.call(mid + Vector2.from_angle(TAU * i / n) * r) + Vector3.UP * .07))
	for k in 2:
		for i in n:
			for q: Vector3 in [rows[k][i], rows[k + 1][i], rows[k + 1][i + 1], rows[k][i], rows[k + 1][i + 1], rows[k][i + 1]]:
				st.set_normal(Vector3.UP); st.add_vertex(q)
	return _flat(st.commit(), Color(GOLD, .7))

# Tina's cargo bike, parked: the same bike and crate the rider gets.
static func cargo_bike() -> Node3D:
	var node := Node3D.new(); node.name = "LoanCargoBike"
	node.add_child(preload("res://player/touring.gd").parked("cargo_bike"))
	return node

# The kits on the cargo deck: two by three, each a child that can fall.
static func stack(kinds: Array) -> Node3D:
	var node := Node3D.new(); node.name = "KitStack"
	for i in kinds.size():
		var crate := kit(str(kinds[i]))
		crate.scale = Vector3.ONE * .56
		crate.position = Vector3((-.155 if i % 2 == 0 else .155), .175 * (i / 2), 0)
		crate.rotation.y = .10 * float(i % 3 - 1)
		node.add_child(crate)
	return node

# --- feedback --------------------------------------------------------------------------------
# A short burst of paper (CPU particles: Compatibility, web and phones), freed after.
static func confetti(parent: Node, at: Vector3, amount := 60) -> CPUParticles3D:
	var burst := CPUParticles3D.new(); burst.one_shot = true; burst.amount = amount; burst.lifetime = 2.4; burst.explosiveness = .92
	var quad := QuadMesh.new(); quad.size = Vector2(.12, .08)
	var paper := StandardMaterial3D.new(); paper.vertex_color_use_as_albedo = true; paper.vertex_color_is_srgb = true; paper.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = paper; burst.mesh = quad
	burst.direction = Vector3.UP; burst.spread = 55.0; burst.initial_velocity_min = 4.0; burst.initial_velocity_max = 7.5
	burst.gravity = Vector3(0, -5.5, 0); burst.angular_velocity_min = -360; burst.angular_velocity_max = 360; burst.damping_min = 1.2; burst.damping_max = 2.0
	var ramp := Gradient.new(); ramp.offsets = PackedFloat32Array([0, .33, .66, 1])
	ramp.colors = PackedColorArray([KIT_COLORS.ball, KIT_COLORS.blocks, KIT_COLORS.paint, GOLD])
	burst.color_initial_ramp = ramp
	parent.add_child(burst); burst.global_position = at; burst.emitting = true
	parent.get_tree().create_timer(3.0).timeout.connect(burst.queue_free)
	return burst

# A hop of joy, or a shake of the head and shoulders when `happy` is false. One at a time: a second hop from the air would leave her there.
static func hop(node: Node3D, happy := true):
	if not is_instance_valid(node): return
	if node.has_meta("hop") and (node.get_meta("hop") as Tween).is_running(): return
	var base := node.position
	var tween := node.create_tween()
	node.set_meta("hop", tween)
	if happy:
		tween.tween_property(node, "position:y", base.y + .38, .16).set_ease(Tween.EASE_OUT)
		tween.tween_property(node, "position:y", base.y, .2).set_ease(Tween.EASE_IN)
	else:
		var yaw := node.rotation.y
		for d in [.35, -.35, .2, 0.0]: tween.tween_property(node, "rotation:y", yaw + d, .12)
