extends Node3D
# b36 UNITY SIGN: the five freestanding painted-metal letters U N I T Y on the lawn at Unity Park's Hudson St corner
# (Bennett: "Also model 'UNITY' sign in Unity Park").
# Site (SC RFA ortho z20, cross-checked against Bennett's own photos of 2022-09-28 13:39 UTC / 2023-01-29, Immich GPS
# 34.85046, -82.40985 = world (-797.5, -555.3), the sidewalk on S Hudson St): the letter row runs NNW-SSE on the open lawn
# between the Hudson St sidewalk and the curving park path, about 26 m west of the camera, U at the south end, Y at the north,
# the letters facing ESE toward Hudson St (morning sun on their faces) with the concrete pad's apron on that side.
# Look: each letter is a deep box-section outline in a saturated painted-metal colour with an inset pierced lattice panel
# (diagonal trellis + quatrefoil piercings, see-through) drawn by a shader on the letter's inner polygon; past ~60 m the
# lattice resolves to a solid, slightly darker panel so it never shimmers. After dark (env.night, the global shader uniform the
# street lamps and windows use, so it fades in at dusk and out at dawn) each letter glows in its own colour: an LED-strip
# glow inside the box section and a softly backlit lattice. A warm uplight fixture in front of each
# letter washes it from the base (shader emission falling off with height) and a single unshadowed omni lights the pad.
# Two dark-green "PLEASE DO NOT CLIMB" signs on stakes at the ends. Collision: the letters (convex pieces) and the pad.
# Cheap: 2 draw calls for the letters (frame + lattice, vertex-coloured), 1 for the pad + fixtures, 2 small signs.
# Built procedurally once within BUILD_M, hidden beyond HIDE_M. Group "unity_sign" (photo_spot() for a photo request).

const CENTER := Vector2(-822.9, -562.2)   # middle of the letter row
const ROW := Vector2(0.351, -0.936)       # along the row, U -> Y (toward the NNW)
const H := 2.6                            # letter height
const S := 0.72                           # stroke width
const B := 0.13                           # box-section frame width (face)
const D := 0.34                           # box-section depth
const BUILD_M := 350.0
const HIDE_M := 650.0
const COLORS := {
	"U": Color(0.16, 0.72, 0.22), "N": Color(0.33, 0.68, 0.93), "I": Color(0.98, 0.84, 0.12),
	"T": Color(0.10, 0.42, 0.85), "Y": Color(0.90, 0.14, 0.16)}
# letter widths and the gap after each (measured off the reference photo, 2.6 m tall letters)
const LETTERS := [["U", 2.15, 0.45], ["N", 2.25, 0.52], ["I", 0.74, 0.45], ["T", 2.06, 0.22], ["Y", 2.6, 0.0]]
const PAD_BACK := 0.35                    # pad behind the letter faces' back
const PAD_FRONT := 1.6                    # pad apron in front (toward Hudson St)
const PAD_END := 0.45                     # pad past the end letters

const SHADER := """
shader_type spatial;
render_mode cull_back;
global uniform float night;  // env.gd: 0 day .. 1 night, the street lamps' and windows' own timing
uniform float lattice = 0.0;
uniform float cell = 0.30;
varying float h;
void vertex() {
	h = VERTEX.y;
}
void fragment() {
	vec3 c = COLOR.rgb;
	float a = 1.0;
	if (lattice > 0.5) {
		vec2 p = UV / cell;
		vec2 q = vec2(p.x + p.y, p.x - p.y) * 0.7071;
		vec2 f = fract(q) - 0.5;
		vec2 af = abs(f);
		float solid = 0.0;
		solid = max(solid, step(0.34, max(af.x, af.y)));           // the diagonal trellis bars
		solid = max(solid, step(af.x + af.y, 0.13));               // the centre boss
		solid = max(solid, step(min(af.x, af.y), 0.035));          // spokes: four quatrefoil piercings per cell
		float blur = clamp(length(fwidth(p)) * 2.2 - 0.4, 0.0, 1.0);
		a = mix(solid, 1.0, blur);
		c *= mix(1.0, 0.72, blur);                                  // far: a solid, slightly darker panel
	}
	ALBEDO = c;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	METALLIC = 0.25;
	ROUGHNESS = 0.42;
	// night: each letter lit in its own colour. Frame: an LED-strip glow on the inner walls of the box section, bleeding
	// onto the face ring toward its inner edge (UV.x: 0 outer .. 1 inner). Lattice: a soft backlit panel. Both: the
	// fixtures' warm-ish wash from the base. Moderate values so AgX + glow never blow out.
	float wash = pow(clamp(1.0 - h / 3.0, 0.0, 1.0), 2.2);
	float lit = lattice > 0.5 ? 0.27 : 0.05 + 0.92 * pow(UV.x, 3.0);
	EMISSION = c * night * (lit + 0.45 * wash);
}
"""

var main: Node
var built := false
var base_y := 0.0
var _tick := 0.0
var _frame_mat: ShaderMaterial
var _lat_mat: ShaderMaterial
var _fix_mat: StandardMaterial3D
var _light: OmniLight3D

func _ready() -> void:
	name = "UnitySign"
	add_to_group("unity_sign")
	main = get_parent()

# ---- public -----------------------------------------------------------------------------------------------------------
# A good photo stand: on the lawn in front of the letters, a little off to the south, facing the row.
func photo_spot() -> Dictionary:
	var fwd := _fwd()
	var at := CENTER + fwd * 9.5 - ROW * 1.5
	return {"id": "unity_sign", "name": "UNITY sign", "pos": Vector3(at.x, base_y, at.y),
		"look": Vector3(CENTER.x, base_y + 1.3, CENTER.y), "radius": 14.0}

static func site() -> Vector2:
	return CENTER

# The lawn the sign stands on, kept clear of scatter trees, shrubs and props: the pad plus the open view east to the
# S Hudson St sidewalk (Bennett's photo angle). World xz ring; for FIXES's world_builder keep-outs (lm_keep), static so it
# can be read at world build time without the node.
static func keep_ring() -> PackedVector2Array:
	var t := 0.0
	for l in LETTERS: t += float(l[1]) + float(l[2])
	var half := t * 0.5 + 3.0
	var f := Vector2(-ROW.y, ROW.x)
	var ring := PackedVector2Array()
	for q in [Vector2(-half, -3.0), Vector2(half, -3.0), Vector2(half, 21.0), Vector2(-half, 21.0)]:
		ring.append(CENTER + ROW * q.x + f * q.y)
	return ring

func _fwd() -> Vector2:  # the letters' faces look this way (ESE, toward S Hudson St)
	return Vector2(-ROW.y, ROW.x)

func _process(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0: return
	_tick = 0.5
	var p: Node3D = main.me() if main and main.has_method("me") else null
	var d := INF if p == null else Vector2(p.global_position.x - CENTER.x, p.global_position.z - CENTER.y).length()
	if not built and d < BUILD_M: _build()
	if not built: return
	visible = d < HIDE_M
	if visible: _update_night()

func _update_night() -> void:
	var env = main.get("env") if main else null
	var sun: float = env.sun_elevation() if env and env.has_method("sun_elevation") else 30.0
	var night: float = env.night if env and "night" in env else clampf((2.0 - sun) / 6.0, 0.0, 1.0)  # = the shaders' global
	_fix_mat.emission_energy_multiplier = 0.1 + night * 3.0
	_light.visible = night > 0.02
	_light.light_energy = night * 0.45

# ---- build ------------------------------------------------------------------------------------------------------------
func _gy(xz: Vector2) -> float:
	var w := main.get_node_or_null("World") if main else null
	if w and w.has_method("surface_y"):
		var y: float = w.surface_y(xz)
		if is_finite(y): return y
	return 0.0

func _total_w() -> float:
	var t := 0.0
	for l in LETTERS: t += float(l[1]) + float(l[2])
	return t

func _build() -> void:
	built = true
	var half := _total_w() * 0.5
	var fwd := _fwd()
	# the pad sits on the highest corner (a thin slab with a skirt down to the lowest one)
	var lo := INF
	var hi := -INF
	for sx in [-half - PAD_END, half + PAD_END]:
		for sz in [-D * 0.5 - PAD_BACK, D * 0.5 + PAD_FRONT]:
			var y := _gy(CENTER + ROW * sx + fwd * sz)
			lo = minf(lo, y)
			hi = maxf(hi, y)
	if not is_finite(hi):
		hi = 0.0
		lo = 0.0
	base_y = hi + 0.12
	# local frame: +X along the row (U -> Y), +Z toward the viewer (fwd), origin on the pad top at the row's middle
	var bx := Vector3(ROW.x, 0, ROW.y)
	var bz := Vector3(fwd.x, 0, fwd.y)
	transform = Transform3D(Basis(bx, Vector3.UP, bz), Vector3(CENTER.x, base_y, CENTER.y))
	_make_mats()
	_build_pad(half, base_y - lo + 0.25)
	_build_letters(half)
	_build_signs(half)
	_light = OmniLight3D.new()
	_light.name = "Uplight"
	_light.light_color = Color(1.0, 0.92, 0.78)
	_light.omni_range = 7.5
	_light.omni_attenuation = 1.6
	_light.shadow_enabled = false
	_light.position = Vector3(0, 0.25, D * 0.5 + 1.1)
	_light.visible = false
	add_child(_light)
	_update_night()

func _make_mats() -> void:
	var sh := Shader.new()
	sh.code = SHADER
	_frame_mat = ShaderMaterial.new()
	_frame_mat.shader = sh
	_lat_mat = ShaderMaterial.new()
	_lat_mat.shader = sh
	_lat_mat.set_shader_parameter("lattice", 1.0)
	_lat_mat.render_priority = 0
	_fix_mat = StandardMaterial3D.new()
	_fix_mat.albedo_color = Color(0.12, 0.12, 0.13)
	_fix_mat.emission_enabled = true
	_fix_mat.emission = Color(1.0, 0.9, 0.72)
	_fix_mat.roughness = 0.6

# 2D letter outlines in letter space (x right, y up, 0..w x 0..H), counter-clockwise.
func _outline(ch: String, w: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	match ch:
		"U":
			var r := w * 0.5
			var ri := r - S
			var c := Vector2(r, r)
			p.append(Vector2(w - S, H))
			p.append(Vector2(w - S, r))
			for i in range(1, 8):
				var a := float(i) / 8.0 * PI
				p.append(c + Vector2(cos(a), -sin(a)) * ri)
			p.append(Vector2(S, r))
			p.append(Vector2(S, H))
			p.append(Vector2(0, H))
			p.append(Vector2(0, r))
			for i in range(1, 12):
				var a := PI - float(i) / 12.0 * PI
				p.append(c + Vector2(cos(a), -sin(a)) * r)
			p.append(Vector2(w, r))
			p.append(Vector2(w, H))
		"N":
			var k := 1.3
			p.append_array([Vector2(0, 0), Vector2(S, 0), Vector2(S, H - k), Vector2(w - S, 0), Vector2(w, 0), Vector2(w, H),
				Vector2(w - S, H), Vector2(w - S, k), Vector2(S, H), Vector2(0, H)])
		"I":
			p.append_array([Vector2(0, 0), Vector2(w, 0), Vector2(w, H), Vector2(0, H)])
		"T":
			var tb := 0.66
			p.append_array([Vector2((w - S) * 0.5, 0), Vector2((w + S) * 0.5, 0), Vector2((w + S) * 0.5, H - tb), Vector2(w, H - tb),
				Vector2(w, H), Vector2(0, H), Vector2(0, H - tb), Vector2((w - S) * 0.5, H - tb)])
		"Y":
			var hs := 1.15
			var arm := 0.78
			p.append_array([Vector2((w - S) * 0.5, 0), Vector2((w + S) * 0.5, 0), Vector2((w + S) * 0.5, hs), Vector2(w, H),
				Vector2(w - arm, H), Vector2(w * 0.5, 1.92), Vector2(arm, H), Vector2(0, H), Vector2((w - S) * 0.5, hs)])
	if not Geometry2D.is_polygon_clockwise(p): return p
	p.reverse()
	return p

# Inward offset that keeps vertex correspondence (miter, clamped): the frame's inner edge.
func _inset(p: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := p.size()
	var ccw := not Geometry2D.is_polygon_clockwise(p)
	for i in n:
		var a := p[(i - 1 + n) % n]
		var b := p[i]
		var c := p[(i + 1) % n]
		var e1 := (b - a).normalized()
		var e2 := (c - b).normalized()
		# inward normal of a CCW (y up) polygon edge e is (-e.y, e.x)
		var n1 := Vector2(-e1.y, e1.x) if ccw else Vector2(e1.y, -e1.x)
		var n2 := Vector2(-e2.y, e2.x) if ccw else Vector2(e2.y, -e2.x)
		var m := (n1 + n2)
		if m.length() < 1e-4: m = n1
		m = m.normalized()
		var cosh := maxf(m.dot(n1), 0.35)
		out.append(b + m * (d / cosh))
	return out

func _build_letters(half: float) -> void:
	var fr := SurfaceTool.new()
	fr.begin(Mesh.PRIMITIVE_TRIANGLES)
	fr.set_smooth_group(-1)  # flat: crisp box-section edges, not a pillowy tube
	var la := SurfaceTool.new()
	la.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "Letters_collision"
	add_child(body)
	var x0 := -half
	var zf := D * 0.5
	var zb := -D * 0.5
	for l in LETTERS:
		var ch: String = l[0]
		var w: float = l[1]
		var col: Color = (COLORS[ch] as Color).srgb_to_linear()  # vertex COLOR feeds ALBEDO as is (linear)
		var o := _outline(ch, w)
		var inn := _inset(o, B)
		var n := o.size()
		var P := func(v: Vector2, z: float) -> Vector3: return Vector3(x0 + v.x, v.y, z)
		fr.set_color(col)
		for i in n:
			var j := (i + 1) % n
			var a := o[i]
			var b := o[j]
			var ia := inn[i]
			var ib := inn[j]
			var en := Vector3(b.y - a.y, -(b.x - a.x), 0).normalized()  # outward (the outline is CCW)
			# UV.x = the night glow weight: 0 outer edge .. 1 inner edge / inner wall (the box section's LED strip)
			_quad_uv(fr, [P.call(a, zf), P.call(b, zf), P.call(b, zb), P.call(a, zb)], [0.0, 0.0, 0.0, 0.0], en)       # outer side wall
			_quad_uv(fr, [P.call(ia, zf), P.call(ib, zf), P.call(ib, zb), P.call(ia, zb)], [1.0, 1.0, 1.0, 1.0], -en)  # inner side wall
			_quad_uv(fr, [P.call(a, zf), P.call(b, zf), P.call(ib, zf), P.call(ia, zf)], [0.0, 0.0, 1.0, 1.0], Vector3.BACK)     # front face ring
			_quad_uv(fr, [P.call(a, zb), P.call(b, zb), P.call(ib, zb), P.call(ia, zb)], [0.0, 0.0, 1.0, 1.0], Vector3.FORWARD)  # back face ring
		# the lattice panel: the inner polygon, inset a hair from the frame, at mid-depth (seen from both sides)
		var tris := Geometry2D.triangulate_polygon(inn)
		la.set_color(col)
		for t in range(0, tris.size(), 3):
			for k in [0, 1, 2]:
				var v := inn[tris[t + k]]
				la.set_uv(Vector2(x0 + v.x, v.y))
				la.add_vertex(Vector3(x0 + v.x, v.y, 0.0))
			for k in [0, 2, 1]:
				var v := inn[tris[t + k]]
				la.set_uv(Vector2(x0 + v.x, v.y))
				la.add_vertex(Vector3(x0 + v.x, v.y, -0.002))
		# collision: the letter as convex prisms
		for part in Geometry2D.decompose_polygon_in_convex(o):
			var pts := PackedVector3Array()
			for v in part:
				pts.append(Vector3(x0 + v.x, v.y, zf))
				pts.append(Vector3(x0 + v.x, v.y, zb))
			var cs := CollisionShape3D.new()
			var sh := ConvexPolygonShape3D.new()
			sh.points = pts
			cs.shape = sh
			body.add_child(cs)
		# the uplight fixture on the pad in front of the letter
		_fixture(Vector3(x0 + w * 0.5, 0, zf + 0.55))
		x0 += w + float(l[2])
	fr.generate_normals()
	var fm := MeshInstance3D.new()
	fm.name = "LetterFrames"
	fm.mesh = fr.commit()
	fm.material_override = _frame_mat
	add_child(fm)
	la.generate_normals()
	var lm := MeshInstance3D.new()
	lm.name = "LetterLattice"
	lm.mesh = la.commit()
	lm.material_override = _lat_mat
	add_child(lm)

var _fixtures: Array[Vector3] = []
func _fixture(at: Vector3) -> void:
	_fixtures.append(at)

func _build_pad(half: float, skirt: float) -> void:
	var x1 := half + PAD_END
	var z0 := -D * 0.5 - PAD_BACK
	var z1 := D * 0.5 + PAD_FRONT
	var pad := MeshInstance3D.new()
	pad.name = "Pad"
	var bm := BoxMesh.new()
	bm.size = Vector3(x1 * 2.0, skirt, z1 - z0)
	pad.mesh = bm
	pad.position = Vector3(0, -skirt * 0.5, (z0 + z1) * 0.5)
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.74, 0.73, 0.70)
	pm.roughness = 0.92
	pad.material_override = pm
	add_child(pad)
	var body := StaticBody3D.new()
	body.name = "Pad_collision"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = bm.size
	cs.shape = box
	cs.position = pad.position
	body.add_child(cs)
	add_child(body)

func _build_fixtures() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for at in _fixtures:
		var s := Vector3(0.28, 0.1, 0.16)
		var lo := at - Vector3(s.x * 0.5, 0, s.z * 0.5)
		var c := [lo, lo + Vector3(s.x, 0, 0), lo + Vector3(s.x, 0, s.z), lo + Vector3(0, 0, s.z)]
		var t := []
		for v in c: t.append(v + Vector3(0, s.y, 0))
		_quad(st, t[0], t[1], t[2], t[3], Vector3.UP)
		_quad(st, c[0], c[1], t[1], t[0], Vector3.FORWARD)
		_quad(st, c[2], c[3], t[3], t[2], Vector3.BACK)
		_quad(st, c[1], c[2], t[2], t[1], Vector3.RIGHT)
		_quad(st, c[3], c[0], t[0], t[3], Vector3.LEFT)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Fixtures"
	mi.mesh = st.commit()
	mi.material_override = _fix_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

# "PLEASE DO NOT CLIMB": dark green panels on stakes, angled toward the lawn, just off each end of the pad.
func _build_signs(half: float) -> void:
	_build_fixtures()
	var green := StandardMaterial3D.new()
	green.albedo_color = Color(0.05, 0.24, 0.15)
	green.roughness = 0.7
	var stake := StandardMaterial3D.new()
	stake.albedo_color = Color(0.2, 0.2, 0.2)
	for side in [-1.0, 1.0]:
		var at := Vector2(side * (half + 1.3), D * 0.5 + 0.9)
		var gy := _gy(CENTER + ROW * at.x + _fwd() * at.y) - base_y
		var n := Node3D.new()
		n.name = "NoClimb_" + ("S" if side < 0.0 else "N")
		n.position = Vector3(at.x, gy, at.y)
		n.rotation.y = -side * 0.35
		add_child(n)
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.03, 0.42, 0.03)
		post.mesh = pm
		post.material_override = stake
		post.position = Vector3(0, 0.21, 0)
		n.add_child(post)
		var panel := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.46, 0.34, 0.02)
		panel.mesh = bm
		panel.material_override = green
		panel.position = Vector3(0, 0.5, 0.0)
		panel.rotation.x = -0.35
		n.add_child(panel)
		var lab := Label3D.new()
		lab.text = "PLEASE\nDO NOT\nCLIMB"
		lab.font_size = 40
		lab.outline_size = 0
		lab.pixel_size = 0.0028
		lab.modulate = Color(0.95, 0.97, 0.95)
		lab.line_spacing = -6.0
		lab.position = Vector3(0, 0, 0.012)
		lab.visibility_range_end = 45.0
		panel.add_child(lab)

func _quad_uv(st: SurfaceTool, v: Array, g: Array, hint: Vector3) -> void:
	for t in [[0, 1, 2], [0, 2, 3]]:
		var i: Array = t
		if (v[i[1]] - v[i[0]]).cross(v[i[2]] - v[i[0]]).dot(hint) > 0.0: i = [i[0], i[2], i[1]]
		for k in i:
			st.set_uv(Vector2(g[k], 0.0))
			st.add_vertex(v[k])

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3) -> void:
	_tri(st, a, b, c, hint)
	_tri(st, a, c, d, hint)

# Godot's front face is clockwise seen from the front: order by an outward hint.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, hint: Vector3) -> void:
	if (b - a).cross(c - a).dot(hint) > 0.0:
		var t := b
		b = c
		c = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
