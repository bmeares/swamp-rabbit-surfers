extends RefCounted
## Walt's windowsill tomato. A single mesh for the pot, vine and unripe
## fruit. The little red tomato can come off the stem and ride home again.
const ID := "walt_tomato"
const GIFT := {"name":"Walt’s tomato plant", "kind":"shelf", "color":"e55536",
	"desc":"A seedling from Walt’s garden. Pick a tomato each morning to give a neighbor."}
const LEAF := Color("478044")
const GOLD := Color("ffc234")
const STEM := Color("699345")
static var _fruit: Mesh

static func _twig(k, a: Vector3, b: Vector3, radius := .005, color := STEM):
	var basis := Basis(Quaternion(Vector3.UP, a.direction_to(b)))
	k.cyl((a + b) * .5, radius, a.distance_to(b), color, 6, 0, basis, radius * .82)

# Fold each leaf along its vein. The smaller leaflets turn up at the tip.
static func _leaf(k, a: Vector3, b: Vector3, w: float, color: Color):
	var edge := Vector3.UP.cross(a.direction_to(b)).normalized() * w
	var ridge := a.lerp(b,.47) + Vector3.UP * w * .44
	for side: float in [-1., 1.]:
		var rim := a.lerp(b,.41) + edge * side
		var tip := a.lerp(b,.76) + edge * side * .61
		var c := color.lightened(.075) if side > 0. else color
		for f in [[a,rim,ridge],[ridge,rim,tip],[ridge,tip,b]]:
			k._tri(0, f[0], f[1], f[2], c)
			k._tri(0, f[2], f[1], f[0], c)

static func _branch(k, a: Vector3, turn: float, length: float, c: Color):
	var out := Vector3(cos(turn),0,sin(turn))
	var side := out.cross(Vector3.UP)
	var b := a + out * length + Vector3.UP * .024
	_twig(k,a,b,.0038)
	for i in 2:
		var base := a.lerp(b, .35 + i*.31)
		for sign_x: float in [-1.,1.]:
			var tip := base + side * (.05 * sign_x) + out * .035 + Vector3.UP * (.016 - .033 * i)
			_leaf(k,base,tip,.023,c)
	_leaf(k,a.lerp(b,.85),b + out*.064 + Vector3.DOWN*.019,.034,c)

static func _flower(k, at: Vector3):
	for i in 5:
		var angle := TAU * i / 5.
		k.ball(at + Vector3(cos(angle),sin(angle),0.) * .012,.009,GOLD,0,Vector3(1.,1.,.53))
	k.ball(at + Vector3.BACK * .003,.008,Color("e78020"))

static func _berry(k, at: Vector3, r: float, color: Color):
	k.ball(at,r,color,0,Vector3(1.,.88,1.),12,8)
	var top := at + Vector3.UP * r * .9
	for i in 5:
		var angle := TAU * i/5.
		_leaf(k,top,top + Vector3(cos(angle),-.24,sin(angle)) * r*.67,r*.119, LEAF)
	_twig(k,top,top + Vector3(.08,.27,.04) * r,r*.076,LEAF)

static func fruit() -> MeshInstance3D:
	if _fruit == null:
		var k = load("res://home/decor_kit.gd").new()
		_berry(k,Vector3.ZERO,.058,Color("ef4127"))
		k.ball(Vector3(-.024,.027,.041),.009,Color("ff9470"),0,Vector3(1.,.82,.70))
		var art: Node3D = k.finish()
		_fruit = art.get_node("Mesh").mesh
		art.free()
	var ripe := MeshInstance3D.new()
	ripe.mesh = _fruit
	ripe.name = "Ripe"
	return ripe

static func draw(k):
	# Glazed clay flowerpot with a tiny rabbit on the front.
	var clay := Color("d7734f")
	var milk := Color("ffe7bb")
	k.cyl(Vector3(0,.013,0),.097,.026,clay,18)
	k.cyl(Vector3(0,.087,0),.092,.14,milk,18,0,Basis(),.125)
	k.cyl(Vector3(0,.156,0),.134,.032,clay,18)
	k.cyl(Vector3(0,.14,0),.128,.009,Color("eead47"),18)
	k.cyl(Vector3(0,.174,0),.119,.006,Color("6e452e"),18)
	k.ball(Vector3(0,.069,.108),.034,Color("fff6df"),0,Vector3(1.,.85,.44),10,6)
	for sign_x: float in [-1.,1.]:
		k.orb(Vector3(.014*sign_x,.103,.114),.010,Color("fff6df"),Vector3(1.,2.35,.63),0,Basis(Vector3.FORWARD,sign_x*.18),8,5)
		k.ball(Vector3(.012*sign_x,.073,.121),.0036,Color("4b342e"))
		k.ball(Vector3(.021*sign_x,.062,.119),.005,Color("ffac83"),0,Vector3(1.,.61,.58))
	k.ball(Vector3(0,.065,.123),.004,Color("a44b3d"))
	# A bent, branching stem, tied to its stake with a strand of jute.
	var foot := Vector3(-.016,.176,-.013)
	var fork := Vector3(.018,.326,-.024)
	var top := Vector3(-.023,.483,-.015)
	_twig(k,Vector3(0,.17,-.058),Vector3(.016,.492,-.065),.008,Color("b98754"))
	_twig(k,foot,fork,.009)
	_twig(k,fork,top,.007)
	k.ball(Vector3(.014,.318,-.043),.023,Color("d7a466"),0,Vector3(.73,.20,1.38))
	_branch(k,foot.lerp(fork,.28),2.6,.138,Color("397843"))
	_branch(k,foot.lerp(fork,.35),.45,.121,LEAF)
	_branch(k,foot.lerp(fork,.59),-1.14,.118,Color("528a3d"))
	_branch(k,foot.lerp(fork,.63),.93,.112,Color("49813d"))
	_branch(k,fork,-2.62,.105,Color("326d41"))
	_branch(k,fork.lerp(top,.2),3.60,.139,LEAF)
	_branch(k,fork.lerp(top,.46),-.20,.117,Color("6b9d41"))
	_branch(k,fork.lerp(top,.52),1.97,.098,Color("578c3d"))
	_branch(k,fork.lerp(top,.82),2.41,.098,Color("83ae44"))
	_branch(k,top,-.95,.076,Color("8bb34d"))
	var at := Vector3(.094,.366,.064)
	_twig(k,fork,at+Vector3.UP*.039)
	_berry(k,at,.033,Color("aad24d"))
	var bloom := Vector3(.049,.478,.057)
	_twig(k,fork.lerp(top,.65),bloom,.0034)
	_flower(k,bloom)
	_flower(k,bloom + Vector3(.027,-.022,0.))
	var ripe := fruit()
	ripe.position = Vector3(-.046,.308,.097)
	_twig(k, fork.lerp(top,.37),ripe.position + Vector3.UP*.064,.004)
	k.root.add_child(ripe)
