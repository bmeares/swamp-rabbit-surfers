extends SceneTree
## The low flowers of Falls Park as one mesh in the falls' own frame: drifts along the paths and shores, vines on bare earth, soft
## grass between the stones. What grows where stands in data/falls_landscape.json; tools/falls_planting_2026.py writes that. Rebuild with
## godot --headless --path game -s ../tools/bake_river_garden.gd -- --write
## Every stem is rooted on the park's own ground (reedy_field.gd), so nothing floats on a slope. The shapes are few and big, as in
## a picture book: whoever rides by must know a tulip from a daisy. Budget: 24,000 triangles, one surface.
const FIELD = preload("res://world/reedy_field.gd")
const GARDEN := "res://world/market/reedy_garden.res"
const LIST := "res://data/falls_landscape.json"
const MOST := 24000
const PAINT := {"white": "fff6e8", "cream": "ffe7b4", "yellow": "ffd03a", "orange": "f98f35", "coral": "fb7a62", "red": "e2403d", "pink": "f691b4",
	"lilac": "c39df0", "violet": "7c5fd6", "blue": "78a2f2"}
const LEAF := ["4c8a34", "5b9a3b", "6caa43", "43792f", "7bb34c"]
const MAT := ["427535", "4a7f3a", "3c6d31"]                  # the vines' dense underside
const VINE := ["4f8d3a", "5f9d43", "6fab4b", "447f35", "83b955"]   # and the leaves on it
const EYE := "ffb52b"
const U := Vector3.UP
# The same wind and the same push of feet and wheels as the meadow plants (interact/foliage_wind_disturb.gdshader), which ask each plant's
# own transform. This is one mesh, so UV.x says how high a corner is above its root, UV.y = 1 marks a blossom.
const SHADE := """shader_type spatial;
render_mode cull_disabled;
// Falls Park's low flowers (tools/bake_river_garden.gd). COLOR: paint. UV.x: metres above the root. UV.y: 1 on a blossom.
global uniform vec2 interact_wind;
global uniform sampler2D interact_disturb;
global uniform vec2 interact_disturb_origin;
global uniform float interact_disturb_size;
global uniform float weather_snow;
uniform bool dormant = false;   // winter: leaves only
varying vec3 up_view;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = min(UV.x, 0.9);
	float t = TIME * 2.2 + dot(w.xz, vec2(0.31, 0.19));
	vec2 wind = length(interact_wind) > 0.001 ? interact_wind : vec2(0.8, 0.6);
	vec2 lean = wind * (sin(t) * 0.7 + sin(t * 2.7 + w.x) * 0.3) * 0.085 * h;
	vec2 uv = (w.xz - interact_disturb_origin) / max(interact_disturb_size, 0.001);
	vec2 push = vec2(0.0);
	if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
		push = textureLod(interact_disturb, uv, 0.0).rg * h;
	}
	VERTEX += (inverse(MODEL_MATRIX) * vec4(lean.x + push.x, -length(push) * 0.75, lean.y + push.y, 0.0)).xyz;
	up_view = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	if (dormant && UV.y > 0.5) { discard; }
	NORMAL = normalize(up_view);   // both sides of a petal take the light alike
	ALBEDO = mix(COLOR.rgb * mix(0.62, 1.0, smoothstep(0.0, 0.16, UV.x + UV.y)), vec3(0.9, 0.92, 0.96), weather_snow * 0.7 * smoothstep(0.02, 0.2, UV.x));
	BACKLIGHT = ALBEDO * 0.22;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
"""
var rng := RandomNumberGenerator.new()
var surface := SurfaceTool.new()
var count := 0
var foot := 0.0   # height of the ground under the stem being drawn
var flat := false   # what is being drawn lies on the ground: heights count from right below it

func _initialize():
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(LIST)).get("flowers", [])
	if list.is_empty() or not FIELD.ready():
		push_error("No flowers in " + LIST); quit(1); return
	var home := Transform3D(Basis(U, deg_to_rad(-188.0)), Vector3(0, -3.078578, 95.6)).affine_inverse()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lost := 0
	for i in list.size():   # [world x, world z, kind, colour, radius]
		var f: Array = list[i]
		var p := home * Vector3(f[0], 0, f[1])
		if is_nan(FIELD.ground(Vector2(p.x, p.z))):
			lost += 1
			continue
		rng.seed = 4153 + i
		call(f[2], Vector2(p.x, p.z), float(f[4]), Color(PAINT.get(f[3], LEAF[0])))
	surface.index()
	var mesh := surface.commit()
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = SHADE
	mesh.surface_set_material(0, m)
	print("RIVER GARDEN ", list.size() - lost, " plants, ", count, " triangles, ", mesh.get_surface_count(), " surface, ", mesh.get_aabb())
	if lost > 0 or count >= MOST or mesh.get_surface_count() != 1:
		push_error("%d plants off the model's ground, %d triangles of %d" % [lost, count, MOST]); quit(1); return
	if "--write" in OS.get_cmdline_user_args():
		var fresh := GARDEN.replace(".res", "_new.res")   # a new file under the old name: other folders may share the old one's data
		var result := ResourceSaver.save(mesh, fresh, ResourceSaver.FLAG_COMPRESS)
		if result == OK: result = DirAccess.rename_absolute(ProjectSettings.globalize_path(fresh), ProjectSettings.globalize_path(GARDEN))
		if result != OK: quit(result); return
	quit()

# ---------------------------------------------------------------- strokes
func ground(q: Vector2) -> float:
	var y := FIELD.ground(q)
	return y if not is_nan(y) else foot

func at(q: Vector2, dir: Vector2, d: float, y: float) -> Vector3:   # d metres along dir, y over the foot
	return Vector3(q.x + dir.x * d, foot + y, q.y + dir.y * d)

func tri(a: Vector3, b: Vector3, c: Vector3, n, ca: Color, cb: Color, cc: Color, bloom := 0.0):   # n: one normal, or one for each corner of something round
	var at := [a, b, c]
	var tint := [ca, cb, cc]
	for i in 3:
		var p: Vector3 = at[i]
		surface.set_normal((n[i] if n is Array else n as Vector3).normalized())
		surface.set_color(tint[i])
		surface.set_uv(Vector2(maxf(p.y - (ground(Vector2(p.x, p.z)) if flat else foot), 0.0), bloom))
		surface.add_vertex(p)
	count += 1

func lie(q: Vector2) -> Vector3:   # which way the ground looks
	return Vector3(ground(q - Vector2(.3, 0)) - ground(q + Vector2(.3, 0)), .6, ground(q - Vector2(0, .3)) - ground(q + Vector2(0, .3))).normalized()

func paint(tint, light := 1.0) -> Color:
	var c := (tint as Color if tint is Color else Color(tint)).srgb_to_linear() * light
	return Color(minf(c.r, 1), minf(c.g, 1), minf(c.b, 1))

func ray(a: float) -> Vector2: return Vector2(cos(a), sin(a))

func leaf(q: Vector2, a: float, long: float, wide: float, high: float, droop: float, tint: String):   # a bent blade: up, over and down
	var d := ray(a)
	var side := Vector3(-d.y, 0, d.x) * wide
	var heel := at(q, d, .0, -.03)
	var bend := at(q, d, long * .52, high)
	var tip := at(q, d, long, high * droop)
	var n := U + Vector3(d.x, 0, d.y) * .35
	var low := paint(tint, .72)
	var mid := paint(tint)
	tri(heel, bend - side, bend + side, n, low, mid, mid)
	tri(bend - side, tip, bend + side, n, mid, paint(tint, 1.25), mid)

func leaves(q: Vector2, n: int, r: float, high: float, wide: float, droop := .72, from := .1):
	var turn := rng.randf() * TAU
	for i in n:
		var a := turn + (i + rng.randf_range(-.25, .25)) * TAU / n
		leaf(q + ray(a) * r * from, a, r * rng.randf_range(.8, 1.12), wide, high * rng.randf_range(.75, 1.15), droop, LEAF[rng.randi() % LEAF.size()])

func stem(q: Vector2, top: Vector3):
	var side := ray(rng.randf() * TAU) * .017
	tri(Vector3(q.x - side.x, foot - .03, q.y - side.y), Vector3(q.x + side.x, foot - .03, q.y + side.y), top, U, paint(LEAF[3]), paint(LEAF[3]), paint(LEAF[1]))

func stand(q: Vector2, r: float, i: int, n: int, spread := .62) -> Vector2:   # the i-th of n stems, round the middle
	var a := i * 2.39996 + rng.randf_range(-.4, .4)
	return q + ray(a) * r * spread * sqrt((i + .35) / n) * rng.randf_range(.85, 1.2)

func rosette(c: Vector3, n: Vector3, r: float, petals: int, cup: float, broad: float, tint: Color, eye := EYE):   # an open blossom that looks along n
	var x := n.cross(Vector3.RIGHT if absf(n.x) < .9 else U).normalized()
	var turn := rng.randf() * TAU
	var deep := paint(tint, .74)
	var full := paint(tint)
	for i in petals:
		var v := x.rotated(n, turn + i * TAU / petals)
		var w := n.cross(v) * r * broad
		var mid := c + v * r * .6 + n * r * cup * .55
		var h := n + v * .35 + U * .4
		tri(c, mid - w, mid + w, h, deep, full, full, 1)
		tri(mid - w, c + v * r + n * r * cup, mid + w, h, full, paint(tint, 1.12), full, 1)
	if eye == "": return
	var gold := paint(eye)
	for i in 4:
		tri(c + (x.rotated(n, i * TAU / 4) * .30 + n * .10) * r, c + n * r * .30, c + (x.rotated(n, (i + 1) * TAU / 4) * .30 + n * .10) * r, n + x.rotated(n, (i + .5) * TAU / 4) * .5, paint(eye, .8), gold, paint(eye, .8), 1)

# ---------------------------------------------------------------- the plants: (place, radius, colour)
func daisy(q: Vector2, r: float, tint: Color):
	for i in 4:
		var p := stand(q, r, i, 4)
		foot = ground(p)
		var lean := (p - q) / r
		var top := Vector3(p.x + lean.x * .05, foot + rng.randf_range(.34, .52), p.y + lean.y * .05)
		stem(p, top)
		rosette(top, (U + Vector3(lean.x, 0, lean.y) * .55 + Vector3(rng.randf_range(-.2, .2), 0, rng.randf_range(-.2, .2))).normalized(), rng.randf_range(.125, .155), 5, .16, .37, tint)
	foot = ground(q)
	leaves(q, 5, r * 1.05, .18, .06)

func tulip(q: Vector2, r: float, tint: Color):
	for i in 5:
		var p := stand(q, r, i, 5)
		foot = ground(p)
		var h := rng.randf_range(.32, .48)
		var turn := rng.randf() * TAU
		var fat := rng.randf_range(.086, .102)
		stem(p, at(p, Vector2.ZERO, 0, h + .02))
		for k in 4:   # four petals, each a kite; neighbours share their shoulders, so the cup is closed
			var a := turn + k * TAU / 4
			var left := at(p, ray(a - TAU / 8), fat, h + .10)
			var right := at(p, ray(a + TAU / 8), fat, h + .10)
			var n := Vector3(cos(a), .55, sin(a))
			tri(at(p, Vector2.ZERO, 0, h), left, right, n, paint(tint, .66), paint(tint, .95), paint(tint, .95), 1)
			tri(left, at(p, ray(a), fat * .80, h + .215), right, n, paint(tint, .95), paint(tint, 1.18), paint(tint, .95), 1)
	foot = ground(q)
	leaves(q, 4, r * .85, .29, .055, 1.05, .25)

func spike(q: Vector2, r: float, tint: Color):   # lavender, sage, lupine
	for i in 5:
		var p := stand(q, r, i, 5)
		foot = ground(p)
		var h := rng.randf_range(.48, .72)
		var lean := (p - q) / r * .06
		var turn := rng.randf() * TAU
		var tip := at(p + lean, Vector2.ZERO, 0, h)
		stem(p, at(p + lean * .5, Vector2.ZERO, 0, h * .45))
		for k in 3:
			var a := turn + k * TAU / 3
			var b := a + TAU / 3
			var n := Vector3(cos(a + TAU / 6), .5, sin(a + TAU / 6))
			var l0 := at(p + lean * .4, ray(a), .042, h * .34)
			var r0 := at(p + lean * .4, ray(b), .042, h * .34)
			var l1 := at(p + lean * .6, ray(a + .5), .080, h * .56)
			var r1 := at(p + lean * .6, ray(b + .5), .080, h * .56)
			tri(l0, l1, r0, n, paint(tint, .7), paint(tint), paint(tint, .7), 1)
			tri(r0, l1, r1, n, paint(tint, .7), paint(tint), paint(tint), 1)
			tri(l1, tip, r1, n, paint(tint), paint(tint.lightened(.3)), paint(tint), 1)
	foot = ground(q)
	leaves(q, 5, r * .85, .17, .035)

func lily(q: Vector2, r: float, tint: Color):   # daylilies: long leaves, open trumpets
	for i in 3:
		var p := stand(q, r, i, 3, .5)
		foot = ground(p)
		var lean := (p - q) / r
		var top := Vector3(p.x + lean.x * .1, foot + rng.randf_range(.42, .58), p.y + lean.y * .1)
		stem(p, top)
		rosette(top, (U * .8 + Vector3(lean.x, 0, lean.y) * .8 + Vector3(rng.randf_range(-.2, .2), 0, rng.randf_range(-.2, .2))).normalized(), rng.randf_range(.15, .185), 5, .42, .29, tint, "")
	foot = ground(q)
	leaves(q, 7, r * 1.25, .34, .038, .45)

func globe(q: Vector2, r: float, tint: Color):   # hydrangea: round heads over broad leaves
	for i in 3:
		var p := stand(q, r, i, 3, .72)
		foot = ground(p)
		var size := rng.randf_range(.145, .185)
		var c := at(p, Vector2.ZERO, 0, rng.randf_range(.27, .40))
		var turn := rng.randf() * TAU
		var ring := []
		for k in 5: ring.append([c + (Vector3(cos(turn + k * TAU / 5), .22, sin(turn + k * TAU / 5)) * size), c + Vector3(cos(turn + (k + .5) * TAU / 5) * .8, -.52, sin(turn + (k + .5) * TAU / 5) * .8) * size])
		for k in 5:   # a cap of five and a skirt of ten; nobody sees it from below
			var a: Array = ring[k]
			var b: Array = ring[(k + 1) % 5]
			var tone := tint.lerp(Color(PAINT.lilac if k % 2 else PAINT.white), rng.randf_range(0, .3))
			tri(a[0], c + U * size * .95, b[0], [a[0] - c, U, b[0] - c], paint(tone, .97), paint(tone, 1.15), paint(tone, .97), 1)
			tri(a[0], b[0], a[1], [a[0] - c, b[0] - c, a[1] - c], paint(tone, .95), paint(tone, .95), paint(tone, .7), 1)
			tri(b[0], b[1], a[1], [b[0] - c, b[1] - c, a[1] - c], paint(tone, .95), paint(tone, .7), paint(tone, .7), 1)
	foot = ground(q)
	leaves(q, 6, r * 1.15, .21, .10)

func pillow(q: Vector2, r: float, high: float, tint: String, sides: int, rim := .62) -> Array:   # a round leafy cushion that follows the ground, rim: how light its edge is; returns places on it
	foot = ground(q)
	flat = true
	var turn := rng.randf() * TAU
	var up := lie(q)
	var mid := Vector3(q.x, foot + high, q.y)
	var rings := [[], []]
	var looks := [[], []]
	for k in sides:
		for j in 2:
			var a := turn + (k + j * .5) * TAU / sides
			var p := q + ray(a) * r * (.64 if j == 0 else 1.0) * rng.randf_range(.88, 1.1)
			var on := Vector3(p.x, ground(p) + (high * rng.randf_range(.76, .92) if j == 0 else -.03), p.y)
			rings[j].append(on)
			looks[j].append(up + (on - mid).normalized() * (.55 if j == 0 else 1.5))
	var spots := []
	for k in sides:
		var l := (k + 1) % sides
		var a: Vector3 = rings[0][k]
		var b: Vector3 = rings[0][l]
		var c: Vector3 = rings[1][k]
		var d: Vector3 = rings[1][l]
		var full := paint(tint, rng.randf_range(.94, 1.04))
		var low := paint(tint, rim)
		tri(a, mid, b, [looks[0][k], up, looks[0][l]], full, paint(tint, 1.14), full)
		tri(a, b, c, [looks[0][k], looks[0][l], looks[1][k]], full, full, low)
		tri(b, d, c, [looks[0][l], looks[1][l], looks[1][k]], full, low, low)
		spots.append(a.lerp(mid, rng.randf_range(0, .45)))
		spots.append((a + b + c) / 3)
	flat = false
	return spots

func mound(q: Vector2, r: float, tint: Color):   # vinca, phlox: a cushion with open flowers
	var spots := pillow(q, r * 1.1, r * .42, LEAF[rng.randi() % LEAF.size()], 5)
	var mid := Vector3(q.x, ground(q), q.y)
	for i in spots.size() - 2:
		var p: Vector3 = spots[i]
		var n := (U + (p - mid) * Vector3(1, 0, 1) * 2.0).normalized()
		foot = p.y - .12
		var x := n.cross(Vector3.RIGHT).normalized()
		var size := rng.randf_range(.088, .108)
		var turn := rng.randf() * TAU
		var heart := p + n * .03
		var eye := paint(tint.lerp(Color("ffdc6a"), .6))
		for k in 5:   # five blunt petals with a gap between them
			var a := turn + k * TAU / 5
			tri(heart, heart + x.rotated(n, a - .47) * size + n * .02, heart + x.rotated(n, a + .47) * size + n * .02, n + x.rotated(n, a) * .3, eye, paint(tint, 1.06), paint(tint, .96), 1)

func ivy(q: Vector2, r: float, _tint: Color):   # a mat of vines on a steep bank: a dark cushion under broad leaves that hang down the slope
	pillow(q, r, .12, MAT[rng.randi() % MAT.size()], 6, 1.15)
	flat = true
	var turn := rng.randf() * TAU
	for i in 12:   # seven hang over the edge, five lie on top
		var edge := i < 7
		var way := ray(turn + i * TAU / 7 + rng.randf_range(-.2, .2))
		var p := q + way * r * rng.randf_range(.80, .95) if edge else stand(q, r, i - 7, 5, .66)
		var up := lie(p)
		var down := Vector3(way.x, 0, way.y) if edge else Vector3(up.x, 0, up.z).normalized().rotated(U, rng.randf_range(-1.2, 1.2))
		var along := (down - up * down.dot(up)).normalized()
		var side := along.cross(up) * rng.randf_range(.13, .18)
		var long := rng.randf_range(.36, .50)
		var heel := Vector3(p.x, ground(p), p.y) + up * .12
		var mid := heel + along * long * .36 + up * .07
		var tint: String = VINE[rng.randi() % VINE.size()]
		tri(heel, mid - side, mid + side, up - along * .25, paint(tint, .78), paint(tint), paint(tint))
		tri(mid - side, heel + along * long + up * .01, mid + side, up + along * .3, paint(tint), paint(tint, 1.16), paint(tint))
	flat = false

func tuft(q: Vector2, r: float, _tint: Color):
	foot = ground(q)
	leaves(q, 5, r, r * rng.randf_range(.9, 1.3), .028, .8, .05)
