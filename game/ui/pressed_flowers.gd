extends Control
## Five pressed sprigs, in picking order. The album and camera draw from the
## same little botanical plates, at the resolution of the finished picture.
const BASKET = preload("res://explore/flower_basket.gd")
const GREEN := Color("3d714b")
const LIGHT := Color("87a657")
const DARK := Color("6d3928")
const CREAM := Color("ffedbb")
const GOLD := Color("ffc94f")
const BERRY := Color("ca4b42")
const PETALS := {
	"susan":[11, "f7b628", .23], "sunflower":[16, "f9bf31", .20],
	"cosmos":[8, "e881aa", .32], "coneflower":[12, "bd5797", .19],
	"zinnia":[12, "e85f38", .24], "camellia":[7, "d94c71", .37],
	"daffodil":[6, "ffe06b", .34],
}
var postcard := false
var stems: Array = []

func _init():
	name = "PressedFlowers"
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func show_bunch(flowers: Array):
	stems = flowers.slice(0,BASKET.FULL)
	visible = not stems.is_empty()
	queue_redraw()

func _draw():
	if minf(size.x,size.y) < 1.: return
	if postcard:
		var unit := minf(size.x, size.y) * .044
		# A few stems cross the inner rule of the frame like a real pressed
		# flower tucked under the photograph. Keep the caption clear.
		for hand: float in [1.,-1.]:
			var foot := Vector2(size.y * .03 + unit * .45, size.y * .861)
			if hand < 0: foot.x = size.x - foot.x
			var spread := [Vector2(.17,-2.8),Vector2(1.64,-2.04),Vector2(3.,-.66)] if hand > 0 else [Vector2(2.25,-.85),Vector2(.4,-2.32)]
			for i in spread.size():
				var index := i if hand > 0. else i + 3
				if index >= stems.size(): continue
				var top: Vector2 = foot + spread[i] * Vector2(hand,1.) * unit
				_sprig(str(stems[index]), foot, top, unit * (.89 if i == 1 else .78), index)
			_tape(foot + Vector2(hand*.38,-.39)*unit,unit,hand)
	else:
		var pitch := minf(size.x / BASKET.FULL, size.y * 1.13)
		var x := .5 * (size.x - pitch * (BASKET.FULL - 1))
		for i in BASKET.FULL:
			var base := Vector2(x + i*pitch, size.y*.84)
			if i < stems.size():
				var tip := base + Vector2((i % 2 - .5)*.17,-.41) * pitch
				_sprig(str(stems[i]), base,tip,pitch*.30,i)
			else:
				draw_arc(base - Vector2.DOWN*pitch*.37,pitch*.26,0.,TAU,28,Color("c9ae82"),1.7,true)
				draw_circle(base - Vector2.DOWN*pitch*.37,pitch*.052,Color("ddcaa3"),true,-1.,true)
	draw_set_transform(Vector2.ZERO)

func _tape(at: Vector2, r: float, hand: float):
	draw_set_transform(at,hand*.65,Vector2.ONE*r)
	draw_rect(Rect2(-.71,-.2,1.42,.4),Color("edb05ee8"))
	for i in 5: _dot(Vector2(-.55+i*.27,0.),.06,CREAM)
	draw_set_transform(Vector2.ZERO)

func _sprig(kind: String, foot: Vector2, tip: Vector2, r: float, index: int):
	var up := foot.direction_to(tip)
	var mid := foot.lerp(tip,.48) + up.orthogonal()*r*.09
	var stem := PackedVector2Array([foot,mid,tip])
	draw_polyline(stem,Color("f5e8be"),r*.19,true)
	draw_polyline(stem,GREEN,r*.115,true)
	for hand: float in [-1.,1.]:
		var angle: float = up.angle() + hand * (1.16 if hand < 0 else .84)
		var at := foot.lerp(mid, .64 if hand < 0 else 1.)
		draw_set_transform(at,angle,Vector2.ONE*r)
		var blade := PackedVector2Array([Vector2.ZERO,Vector2(.28,-.17), Vector2(.68,-.17),Vector2(1.02,0),Vector2(.58,.2),Vector2(.29,.18)])
		draw_colored_polygon(blade,GREEN if hand < 0 else LIGHT)
		draw_line(Vector2.ZERO,Vector2(.78,0),Color("c2cc82"),.049,true)
	var tilt := clampf(up.x, -.6,.6) + sin(index * 8.2)*.22
	draw_set_transform(tip,tilt,Vector2.ONE*r)
	match kind:
		"tulip":
			_oval(Vector2(0,-.08),.51,.84,.02,Color("f57f76"))
			for side in [-1,1]:
				_oval(Vector2(.29*side,.08),.44,.84,.45*side,Color("e44742") if side < 0 else Color("bf3232"))
				draw_line(Vector2(.18*side,.45),Vector2(.55*side,-.39),Color("ff8d76"),.08,true)
		"pansy":
			for i in 5:
				var a := PI*(i*.4+.2)
				_oval(Vector2.UP.rotated(a)*.48,.48,.525,a,Color("714395") if i in [0,4] else Color("b78ed2"))
				_oval(Vector2.UP.rotated(a)*.21,.12,.24,a,Color("fff2dd"))
			_dot(Vector2.ZERO,.17,GOLD)
		"holly":
			for hand: float in [-1.,1.]:
				_oval(Vector2(hand*.48,-.42),.34,.72,hand*.83,GREEN)
				draw_line(Vector2.ZERO,Vector2(hand*.84,-.74),LIGHT,.066,true)
			for at in [Vector2(-.34,.26),Vector2(.31,.34),Vector2(0,-.17)]:
				_dot(at,.39,DARK)
				_dot(at,.342,BERRY)
				_dot(at - Vector2(.1,.115),.098,Color("ffb589"))
		_:
			_radial(kind)
	draw_set_transform(Vector2.ZERO)

func _radial(kind: String):
	var flower: Array = PETALS.get(kind,PETALS.cosmos)
	var color := Color(flower[1])
	var double := kind in ["zinnia","camellia"]
	for i in int(flower[0]):
		var a := i * TAU / int(flower[0])
		var ray := Vector2.UP.rotated(a)
		_oval(ray*.53,flower[2],.47,a,color if i%2 else color.lightened(.17))
		draw_line(ray*.38,ray*.73,color.darkened(.16),.042,true)
	if double:
		for i in 7:
			var a := i*TAU/7. + .16
			_oval(Vector2.UP.rotated(a)*.3,.235,.35,a,color.lightened(.32 if i%2 else .15))
	var r := .45 if kind == "sunflower" else (.35 if kind in ["susan","coneflower","daffodil"] else .235)
	var heart := DARK if kind in ["sunflower","susan"] else (Color("bb572a") if kind=="coneflower" else GOLD)
	_dot(Vector2.ZERO,r+.055,color.darkened(.30))
	_dot(Vector2.ZERO,r,heart)
	for i in 8:
		_dot(Vector2.UP.rotated(i * PI * .25)*r*.81,r*.12,CREAM)
	if kind == "daffodil": _dot(Vector2.ZERO,r*.68,Color("f88b28"))

# draw_circle rounds subpixel radii before applying the canvas transform.
# Keep small details (especially the three holly berries) in petal units.
func _dot(at: Vector2, radius: float, ink: Color):
	var points := PackedVector2Array()
	for i in 16: points.append(at + Vector2.UP.rotated(TAU*i/16.)*radius)
	draw_colored_polygon(points, ink)

func _oval(at: Vector2, w: float, h: float, angle: float, ink: Color):
	var outline := PackedVector2Array()
	for j in 16:
		var t := TAU*j/16.
		outline.append(at + Vector2(w*cos(t),h*sin(t)).rotated(angle))
	draw_colored_polygon(outline,ink)
	outline.append(outline[0])
	draw_polyline(outline,ink.darkened(.19),.04,true)
