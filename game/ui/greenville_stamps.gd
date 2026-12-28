extends RefCounted
## Two-color reliefs for the places riders can discover. One plate is used
## at three sizes, from a small postmark to a stamp in the Scrapbook.
const P = preload("res://ui/palette.gd")

static func imprint(canvas: CanvasItem, at: Vector2, r: float, frame: Dictionary):
	if frame.is_empty() or r <= 0.: return
	var ink := Color(frame.ink)
	var paper := Color(frame.border)
	var accent := Color(frame.rule)
	canvas.draw_set_transform(at, 0.0, Vector2.ONE * r * .01)
	var p := Plate.new()
	p.c = canvas
	match str(frame.id):
		"pressed_flowers":
			# A hand-tied bunch on the postmark.
			for x in [-43,0,43]:
				var y := -46 if x == 0 else -17
				p.stroke([x,y,-x*.24,59],ink,7)
				for i in 6:
					p.dot(x + 16*cos(i*PI/3.), y + 16*sin(i*PI/3.),11,accent)
				p.dot(x,y,10,ink)
				p.dot(x,y,5,paper)
			p.fill([0,30,-34,15,-31,47,0,33,32,46,34,15],accent)
			p.dot(0,31,9,ink)
		"christmas_outing":
			# An evergreen cut into the gold of a hanging ornament.
			p.ring(0,-65,13,ink,7)
			p.block(-17,-54,34,16,ink)
			p.dot(0,14,61,accent)
			p.dot(0,14,52,paper)
			p.fill([0,-26,24,6,13,6,34,34,-34,34,-13,6,-24,6],ink)
			p.block(-5,33,10,15,ink)
			for side in [-1,1]:
				p.dot(side*34,-7,5,accent)
				p.dot(side*67,-39,6,ink)
		"heritage_green":
			# Garden Ticket. A library roof above the leaves of an open book.
			p.fill([-61,-21,0,-61,61,-21],ink)
			p.dot(0,-36,9,paper)
			for x in [-42,-17,8,33]: p.block(x,-13,10,28,ink)
			p.stroke([-58,19,58,19],ink,9)
			for side in [-1,1]:
				p.fill([0,44,side*29,31,side*60,30,side*60,53,side*27,54,0,66],accent)
			p.stroke([0,33,0,69],paper,6)
			for side in [-1,1]: p.dot(side*48,-53,5,accent)
		"hughes_main_library":
			for side in [-1,1]:
				p.fill([0,-25,side*29,-44,side*70,-45,side*70,36,side*31,38,0,53],ink)
				p.stroke([side*20,-14,side*32,-21,side*52,-21],paper,8)
				p.stroke([side*20,8,side*32,2,side*52,2],paper,8)
			p.stroke([0,-43,0,58],paper,7)
			p.fill([34,20,53,20,53,63,43,52,34,63],accent)
		"upcountry_history_museum":
			p.block(-42,-54,84,108,ink)
			p.block(-57,-64,114,13,accent)
			p.block(-57,51,114,15,ink)
			p.dot(0,-8,32,paper)
			p.stroke([0,-27,0,-8,14,1],ink,10)
			p.block(-10,34,20,22,paper)
		"sigal_music_museum":
			p.stroke([-27,29,-27,-33,52,-56,52,12],ink,14)
			p.fill([-30,-34,54,-60,54,-28,-30,-3],ink)
			p.dot(-46,40,26,ink)
			p.dot(32,21,26,ink)
			p.stroke([-61,-38,-52,-52],accent,9)
		"greenville_theatre":
			p.fill([-70,-53,70,-53,70,58,-70,58],ink)
			p.fill([-45,50,-49,8,-20,-19,0,-45,21,-19,49,8,45,50],paper)
			p.stroke([-56,-29,-45,-11,-29,-3],accent,7)
			p.stroke([56,-29,45,-11,29,-3],accent,7)
			p.fill([0,-21,9,1,31,3,13,18,20,39,0,27,-19,39,-13,18,-31,3,-8,1],ink)
			p.block(-72,-63,144,16,accent)
		"greenville_county_museum_of_art":
			p.dot(-4,1,67,ink)
			p.dot(52,37,32,paper)
			p.dot(21,14,13,paper)
			p.dot(-43,16,13,paper)
			p.dot(-38,-23,13,accent)
			p.dot(-4,-43,13,paper)
			p.dot(30,-27,12,accent)
		"childrens_museum_upstate":
			p.stroke([-4,9,-20,72],ink,12)
			for k in 4:
				var a:=Vector2.RIGHT.rotated(k*PI*.5)
				var b:=a.orthogonal()
				var t:=a*71+b*15
				var u:=a*48+b*43
				p.fill([0,0,t.x,t.y,u.x,u.y,b.x*24,b.y*24],ink if k%2 else accent)
			p.dot(0,0,16,paper)
			p.dot(0,0,9,ink)
		"reedy_ride":
			for side in [-1,1]:
				p.ring(51*side,22,32,ink,7)
			p.stroke([-51,22,-17,-22,28,-22,0,22,-51,22,0,22,-22,-36],ink,7)
			p.stroke([-34,-37,-12,-37],accent,10)
			p.stroke([51,22,20,-42,36,-42],ink,7)
			p.dot(0,22,8,accent)
			p.dot(-51,22,5,ink)
		"gingersnap":
			p.gingerbread(ink,paper,accent)
		"survivors_gold":
			# A sunburst flower above the overlook.
			p.stroke([0,77,0,25],ink,7)
			p.fill([-2,69,-38,65,-63,38,-25,42],accent)
			p.fill([3,62,31,33,62,28,38,55],ink)
			for i in 12:
				var radial := Vector2.from_angle(i*TAU/12.)
				p.dot(radial.x*43,-21+radial.y*43,14,accent)
			p.dot(0,-21,33,paper)
			p.dot(0,-21,26,ink)
			for i in 6:
				var radial := Vector2.from_angle(i*TAU/6.)
				p.dot(radial.x*15,-21+radial.y*15,3.6,accent)
		"carriage_brick":
			# Open masonry arcade of the Wyche Pavilion.
			p.fill([-76,49,-76,-30,0,-60,76,-30,76,49],ink)
			p.stroke([-77,-37,0,-69,77,-37],accent,6)
			for x in [-48,0,48]:
				p.dot(x,0,17,paper)
				p.block(x-17,0,34,51,paper)
			p.stroke([-68,52,68,52],accent,8)
			p.dot(0,-40,7,paper)
			for x in [-50,0,50]:
				p.stroke([x-12,66,x+12,66],accent,4)
		"paladin_purple":
			# Furman's lantern, spire and lake reflection.
			p.stroke([0,-86,0,-54],accent,6)
			p.fill([-36,-22,0,-71,36,-22],accent)
			p.block(-30,-20,60,56,ink)
			p.block(-38,29,76,10,accent)
			p.block(-35,38,70,14,ink)
			for x in [-13,13]:
				p.dot(x,-3,8,paper)
				p.block(x-8,-3,16,24,paper)
			p.stroke([-60,55,60,55],accent,6)
			p.stroke([-43,67,16,67],ink,5)
			p.stroke([-8,78,32,78],accent,4)
		"blue_ridge_haze":
			p.dot(30,-39,23,Color("ffce73"))
			p.fill([-86,15,-28,-54,24,-2,41,-16,84,22,64,47,-65,47],ink)
			p.fill([-77,26,-41,-3,-7,21,21,7,70,35,56,57,-52,57],paper)
			p.fill([-65,39,-30,17,16,38,49,27,60,51,-52,51],ink)
			p.stroke([-43,64,38,64],accent,5)
		"unity_meadow":
			# Honor Tower with its open top deck and helical staircase.
			p.stroke([-47,56,-21,-54,21,-54,47,56],ink,8)
			p.block(-37,-62,74,14,ink)
			p.block(-32,-75,64,6,accent)
			p.stroke([-20,-31,25,-18,-28,0,34,21,-36,42],accent,7)
			p.stroke([-60,57,60,57],ink,7)
			p.stroke([-39,69,39,69],ink,4)
		"tunnel_lamp":
			p.ring(0,-59,14,accent,6)
			p.fill([-50,-25,-24,-47,24,-47,50,-25],accent)
			p.stroke([-40,-19,-30,46,30,46,40,-19,-40,-19],ink,7)
			p.fill([-38,57,-31,44,31,44,38,57],accent)
			p.dot(0,14,16,accent)
			p.fill([-14,11,4,-9,14,12],accent)
			for side in [-1,1]:
				for y in [-20,6,32]:
					p.stroke([side*56,y,side*73,y+signi(y-6)*8],accent,5)
		"reedy_falls":
			p.stroke([-36,22,-47,-63],ink,8)
			p.stroke([-74,5,-46,-58,-31,-36,-12,-20,14,-12,80,-8],ink,5)
			p.stroke([-81,12,-37,8,18,2,80,-8],ink,7)
			for x in [-22,-3,16,35]:
				p.stroke([x,17,x-6,40],accent,5)
			p.waves(53,ink)
		"rabbit_cream":
			p.ring(45,5,21,ink,8)
			p.block(-57,-11,101,18,ink)
			p.fill([-57,6,44,6,35,31,16,49,-30,49,-49,31],ink)
			p.stroke([-58,57,55,57],accent,8)
			p.dot(-16,11,10,paper)
			p.dot(1,11,10,paper)
			p.fill([-25,15,-8,33,10,15],paper)
			for x in [-20,9]:
				p.stroke([x,-27,x-6,-40,x+6,-54,x,-69],accent,7)
		_:
			# Swamp rabbit with one ear cocked toward the trail.
			p.stroke([-17,-13,-35,-61],ink,26)
			p.stroke([14,-14,50,-51],ink,25)
			p.stroke([-17,-18,-35,-59],accent,10)
			p.stroke([15,-15,49,-50],accent,10)
			p.dot(0,15,47,ink)
			for side in [-1,1]:
				p.dot(side*26,28,25,ink)
				p.dot(side*20,10,6,paper)
				p.dot(side*12,34,14,paper)
			p.dot(0,24,7,accent)
			p.stroke([-19,72,19,72],accent,5)
	canvas.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

# All coordinates are relative to a circle of radius 100. Rounded ends and
# broad negative spaces keep the pictures legible after a print is reduced.
class Plate:
	var c: CanvasItem

	func dot(x: float,y: float,r: float,ink: Color):
		c.draw_circle(Vector2(x,y),r,ink,true,-1.,true)

	func ring(x: float,y: float,r: float,ink: Color,w: float):
		c.draw_arc(Vector2(x,y),r,0.,TAU,40,ink,w,true)

	func block(x: float,y: float,w: float,h: float,ink: Color):
		c.draw_rect(Rect2(x,y,w,h),ink)

	func _points(xy: Array) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in range(0,xy.size(),2): pts.append(Vector2(xy[i],xy[i+1]))
		return pts

	func stroke(xy: Array,ink: Color,w: float):
		var pts := _points(xy)
		c.draw_polyline(pts,ink,w,true)
		dot(pts[0].x,pts[0].y,w*.5,ink)
		dot(pts[-1].x,pts[-1].y,w*.5,ink)

	func fill(xy: Array,ink: Color):
		c.draw_colored_polygon(_points(xy),ink)

	func waves(y: float,ink: Color):
		for j in 2:
			var pts := PackedVector2Array()
			for i in range(-20+j*4,21-j*4):
				pts.append(Vector2(i*3.,y+j*15.+3.8*sin(i*.45)))
			c.draw_polyline(pts,ink,5.,true)

	func gingerbread(icing: Color,dough: Color,sugar: Color):
		for layer in 2:
			var tint := icing if not layer else dough
			var width := 39. if not layer else 25.
			for limb in [[-36,53],[37,51],[-56,-4],[54,-14]]:
				stroke([0,6,limb[0],limb[1]],tint,width)
			dot(0,-40,35. if not layer else 28.,tint)
		dot(-11,-44,4,icing)
		dot(11,-44,4,icing)
		c.draw_arc(Vector2(0,-40),16.,.69,2.45,14,icing,4.,true)
		dot(0,2,6,sugar)
		dot(0,20,6,icing)
