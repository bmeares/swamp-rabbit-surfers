extends RefCounted
# b37 UI: simple procedural vector icons in the game's warm palette (no icon pack, nothing to license). Each icon is a
# short list of shapes in a 0..1 square, rasterised once with distance-field anti-aliasing and cached.
# Shape ops: ["c", x, y, r, w]  circle (w = 0 fills, else a ring of width w)
#            ["l", x1, y1, x2, y2, w]  round-capped line
#            ["b", x, y, w, h, rad, t]  rounded box (t = 0 fills, else an outline of thickness t)
#            ["p", [x, y, x, y, ...], w]  open polyline of round-capped segments
#            ["f", [x, y, x, y, ...]]  filled polygon
# A trailing colour index (1) on any op uses the accent tint instead of the main one.
const GOLD := Color(0.98, 0.78, 0.36)
const CREAM := Color(0.97, 0.92, 0.83)
const INK := Color(0.07, 0.045, 0.03)
static var _cache := {}

const SHAPES := {
	"bag": [["l",.39,.54,.23,.19,.157,1],["l",.55,.5,.66,.14,.152,1],
		["b",.126,.39,.748,.535,.087,0],["l",.121,.405,.877,.405,.086],
		["c",.5,.718,.092,0,1],["l",.468,.68,.427,.562,.056,1],["l",.532,.68,.573,.562,.056,1]],
	"back": [["p", [.5,.17,.17,.5,.5,.83],.09],["l",.19,.5,.88,.5,.09]],
	# Rabbit Bucks: a gold coin with a rabbit's two ears raised from its rim
	"bucks": [["b", .27, .02, .15, .42, .07, 0], ["b", .58, .02, .15, .42, .07, 0], ["c", .5, .62, .36, 0], ["c", .5, .62, .25, .06, 2], ["c", .5, .62, .07, 0, 2]],
	"lock": [["b", .22, .45, .56, .42, .08, 0], ["p", [.33, .45, .33, .32, .4, .2, .5, .16, .6, .2, .67, .32, .67, .45], .09], ["c", .5, .63, .06, 0, 2]],
	"mission": [["l", .26, .86, .26, .14, .09], ["f", [.26, .16, .8, .3, .26, .5]]],
	"card": [["b", .14, .22, .72, .56, .08, .08], ["l", .26, .42, .74, .42, .07], ["l", .26, .58, .6, .58, .07]],
	"map": [["p", [.14, .24, .38, .16, .62, .26, .86, .16, .86, .76, .62, .86, .38, .74, .14, .84, .14, .24], .08], ["l", .38, .16, .38, .74, .06], ["l", .62, .26, .62, .86, .06]],
	"world": [["c", .5, .5, .38, .08], ["f", [.5, .2, .6, .5, .5, .8, .4, .5]], ["c", .5, .5, .05, 0, 2]],
	"journal": [["b", .22, .14, .56, .72, .07, .08], ["l", .36, .14, .36, .86, .07], ["l", .5, .36, .66, .36, .06], ["l", .5, .52, .62, .52, .06]],
	"postcard": [["b", .1, .24, .8, .52, .07, .08], ["p", [.12, .3, .5, .56, .88, .3], .07], ["b", .64, .34, .16, .14, .02, 0, 1]],
	"collection": [["f", [.5, .1, .62, .38, .92, .38, .68, .58, .78, .88, .5, .7, .22, .88, .32, .58, .08, .38, .38, .38]]],
	"info": [["c", .5, .5, .38, .08], ["l", .5, .44, .5, .72, .09], ["c", .5, .29, .06, 0]],
	"actions": [["f", [.58, .08, .22, .56, .46, .56, .38, .92, .78, .4, .54, .4]]],
	"bike": [["c", .22, .64, .17, .07], ["c", .78, .64, .17, .07], ["p", [.22, .64, .42, .64, .56, .34, .78, .64], .07], ["p", [.36, .34, .6, .34], .07], ["l", .42, .64, .6, .34, .07, 1]],
	"shirt": [["f", [.36, .14, .64, .14, .88, .3, .78, .5, .68, .44, .68, .86, .32, .86, .32, .44, .22, .5, .12, .3]], ["c", .5, .14, .1, 0, 2]],
	"unstuck": [["c", .5, .5, .3, .08], ["l", .5, .06, .5, .26, .08], ["l", .5, .74, .5, .94, .08], ["l", .06, .5, .26, .5, .08], ["l", .74, .5, .94, .5, .08], ["c", .5, .5, .07, 0]],
	"updates": [["l", .5, .1, .5, .56, .1], ["p", [.3, .4, .5, .62, .7, .4], .1], ["p", [.16, .62, .16, .86, .84, .86, .84, .62], .08]],
	"quit": [["p", [.4, .14, .18, .14, .18, .86, .4, .86], .08], ["l", .4, .5, .86, .5, .08], ["p", [.68, .32, .88, .5, .68, .68], .08]],
	"gamepad": [["b", .08, .3, .84, .44, .2, 0], ["l", .26, .42, .26, .62, .06, 3], ["l", .16, .52, .36, .52, .06, 3], ["c", .66, .46, .05, 0, 3], ["c", .76, .56, .05, 0, 3]],
	"pushpin": [["l",.48,.51,.14,.90,.085],["f",[.25,.27,.49,.22,.61,.10,.90,.39,.77,.52,.71,.76]],["l",.22,.26,.73,.77,.09],["l",.56,.08,.92,.44,.1],["l",.41,.33,.57,.28,.055,1]],
	"cottage": [["p",[.07,.47,.50,.10,.93,.47],.097],["b",.19,.43,.62,.47,.05,.08],["b",.40,.61,.20,.31,.03,0,1],["l",.74,.14,.74,.31,.09]],
	"gear": [["gear"]],
	"arrow_left": [["arrow", -1., 0.]],
	"arrow_right": [["arrow", 1., 0.]],
	"arrow_up": [["arrow", 0., -1.]],
	"arrow_down": [["arrow", 0., 1.]],
	"glasses": [["c",.27,.56,.17,.075], ["c",.73,.56,.17,.075], ["p",[.43,.51,.5,.48,.57,.51],.07], ["p",[.1,.52,.05,.36],.07], ["p",[.9,.52,.95,.36],.07]],
	"person": [["c",.5,.31,.19,.075], ["p",[.15,.86,.2,.71,.35,.6,.5,.57,.65,.6,.8,.71,.85,.86],.08]],
	"sun": [["c", .5, .5, .2, 0], ["l", .5, .06, .5, .2, .07], ["l", .5, .8, .5, .94, .07], ["l", .06, .5, .2, .5, .07], ["l", .8, .5, .94, .5, .07], ["l", .19, .19, .29, .29, .07], ["l", .71, .71, .81, .81, .07], ["l", .81, .19, .71, .29, .07], ["l", .29, .71, .19, .81, .07]],
	"monitor": [["b", .08, .16, .84, .52, .07, .08], ["l", .5, .68, .5, .84, .08], ["l", .3, .86, .7, .86, .08]],
	"sound": [["f", [.12, .38, .3, .38, .5, .2, .5, .8, .3, .62, .12, .62]], ["p", [.62, .38, .7, .5, .62, .62], .07], ["p", [.72, .26, .86, .5, .72, .74], .07]],
	"keyboard": [["b", .06, .26, .88, .48, .07, .07], ["l", .2, .4, .3, .4, .06], ["l", .42, .4, .52, .4, .06], ["l", .64, .4, .74, .4, .06], ["l", .3, .6, .7, .6, .06]],
	"leaf": [["f", [.2, .8, .16, .42, .42, .16, .84, .14, .86, .56, .6, .84]], ["l", .2, .86, .6, .4, .06, 2]],
	"play": [["f", [.28, .16, .84, .5, .28, .84]]],
	"check": [["p", [.2, .54, .42, .76, .82, .26], .12]],
	"tag": [["f", [.04, .5, .24, .12, .96, .12, .96, .88, .24, .88]], ["c", .2, .5, .07, 0, 2]],
}

static func texture(shape_name: String, px: int, tint := GOLD, accent := CREAM) -> ImageTexture:
	var key := "%s/%d/%s/%s" % [shape_name, px, tint.to_html(), accent.to_html()]
	if _cache.has(key): return _cache[key]
	var ops: Array = SHAPES.get(shape_name, [])
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var tints := [tint, accent, INK, accent]
	for y in px:
		for x in px:
			var p := Vector2((x + 0.5) / px, (y + 0.5) / px)
			var out := Color(0, 0, 0, 0)
			for op in ops:
				var d := _dist(op, p) * px  # signed distance in output pixels
				var cov := clampf(0.5 - d, 0.0, 1.0)
				if cov <= 0.0: continue
				var col: Color = tints[_color_slot(op)]
				var a := cov * col.a
				# source-over
				var oa := a + out.a * (1.0 - a)
				if oa > 0.0:
					out = Color((col.r * a + out.r * out.a * (1.0 - a)) / oa, (col.g * a + out.g * out.a * (1.0 - a)) / oa, (col.b * a + out.b * out.a * (1.0 - a)) / oa, oa)
			img.set_pixel(x, y, out)
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t

# The optional colour slot is the trailing int when it follows the op's fixed arguments.
static func _color_slot(op: Array) -> int:
	var fixed := {"arrow": 3, "gear": 1, "c": 5, "l": 6, "b": 7, "p": 3, "f": 2}[op[0]] as int
	return int(op[fixed]) if op.size() > fixed else 0

static func _seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
	return p.distance_to(a + ab * t)

static func _pts(flat: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size() - 1, 2): out.append(Vector2(flat[i], flat[i + 1]))
	return out

static func _dist(op: Array, p: Vector2) -> float:
	match op[0]:
		"arrow":
			# A broad shaft with rounded tail and a two-stroke arrowhead.
			var axis := Vector2(op[1],op[2])
			var local := p-Vector2(.5,.5)
			var q := Vector2(local.dot(axis),absf(local.dot(axis.orthogonal())))
			var shaft := _seg(q,Vector2(-.34,0),Vector2(.318,0))-.103
			var head := _seg(q,Vector2(.056,.274),Vector2(.346,0))-.101
			return minf(shaft,head)
		"gear":
			# Fold the point into an eighth of the cog. A rounded square
			# tooth joins a solid annulus with a transparent spindle.
			var v := p - Vector2(.5,.5)
			var radius := v.length()
			var angle := fposmod(v.angle() + PI/8., PI/4.) - PI/8.
			var q := (Vector2.from_angle(angle) * radius - Vector2(.36,0.)).abs() - Vector2(.063,.044)
			var tooth := q.maxf(0.).length() + minf(maxf(q.x,q.y),0.) - .026
			return maxf(.145 - radius, minf(radius - .34, tooth))
		"c":
			var d := p.distance_to(Vector2(op[1], op[2])) - float(op[3])
			return d if float(op[4]) <= 0.0 else absf(d + float(op[4]) * 0.5) - float(op[4]) * 0.5
		"l":
			return _seg(p, Vector2(op[1], op[2]), Vector2(op[3], op[4])) - float(op[5]) * 0.5
		"b":
			var c := Vector2(op[1] + op[3] * 0.5, op[2] + op[4] * 0.5)
			var h := Vector2(op[3], op[4]) * 0.5 - Vector2.ONE * float(op[5])
			var q := (p - c).abs() - h
			var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - float(op[5])
			var t := float(op[6])
			return d if t <= 0.0 else absf(d + t * 0.5) - t * 0.5
		"p":
			var pts := _pts(op[1])
			var best := 9.0
			for i in pts.size() - 1: best = minf(best, _seg(p, pts[i], pts[i + 1]))
			return best - float(op[2]) * 0.5
		"f":
			var pts := _pts(op[1])
			var inside := Geometry2D.is_point_in_polygon(p, pts)
			var best := 9.0
			for i in pts.size(): best = minf(best, _seg(p, pts[i], pts[(i + 1) % pts.size()]))
			return -best if inside else best
	return 9.0
