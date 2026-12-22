extends SceneTree
# Linear material data. R = light and shadow, G = separate flower heads, B = waxy leaf veins.
# Build once with godot --headless --path game -s ../tools/bake_leaf_print.gd.
const N := 512
var rng := RandomNumberGenerator.new()
var atlas := Image.create(N,N,false,Image.FORMAT_RGB8)
func oval(origin: Vector2, angle: float, length: float, width: float, value: float, flower: bool):
	var axis := Vector2.RIGHT.rotated(angle)
	var reach := ceili(length)+1
	for y in range(-reach,reach+1):
		for x in range(-reach,reach+1):
			var v := Vector2(x,y)
			var t := v.dot(axis)/length
			var d := v.cross(axis)/width
			if t*t+absf(d)*(1. if not flower else absf(d))>1: continue
			var ix := posmod(roundi(origin.x)+x,N)
			var iy := posmod(roundi(origin.y)+y,N)
			var sample := atlas.get_pixel(ix,iy)
			if flower:
				sample.g = value
			else:
				sample.r = clampf(value+.07*t+(.07 if d>0 else -.06),0.,1.)
				sample.b = 1. if absf(d)<.09 else 0.
			atlas.set_pixel(ix,iy,sample)

func _initialize():
	rng.seed=29601
	atlas.fill(Color(.32,0,0))
	for k in 420:
		var center := Vector2(rng.randf()*N,rng.randf()*N)
		var angle := rng.randf()*TAU
		var shade := rng.randf_range(.21,.78)
		for j in 5:
			var a := angle+j*2.4
			var r := rng.randf_range(9,24)
			oval(center+Vector2.RIGHT.rotated(a)*r*.95,a,r,r*.54,shade+rng.randf_range(-.1,.15),false)
	for i in 86:
		var center := Vector2(rng.randf()*N,rng.randf()*N)
		var a := rng.randf()*TAU
		var r := rng.randf_range(3.,7.)
		for k in 4:
			oval(center+Vector2.RIGHT.rotated(a)*r,a,r,r*.77,1.,true)
			a+=PI/2
		oval(center,0.,r*.55,r*.55,.45,true)
	quit(atlas.save_png("res://world/leaf_print.png"))
