extends Node3D
## The end of the ride: two long tables under the café's sails, tea with whoever got flowers, and once all ten friends have
## some, all of them around her. The node stands at the end of the road and looks at the café's door (local -Z).
const KIT = preload("res://sunday/workshop.gd")
const SITTER = preload("res://sunday/sitter.gd")
const CYCLE = preload("res://sunday/cycle.gd")
const VALLEY = preload("res://sunday/valley.gd")
const UP = Vector3.UP
const X = Vector3.RIGHT
const Z = Vector3.BACK
const WOOD = "995737"
const PALE_WOOD = "c48148"
const SLATE = "2a4b54"
const CLOTH = "fff2ca"
const FUR = "8f6d4e"
const FUR_LIGHT = "c9a77f"
const TOP := .74                   # the table
const SEAT := SITTER.SEAT
const REACH := .84                 # from the middle of a table to the bench along it
# Around the long table, from the left front along the back to the right front; she has the place in the middle.
const ROUND := ["steve_eager","shanna_raines","cameron_campbell","mary_mcgowan","shannon_lavrine","","knox_white","tima_belge","calin_owens","main_st_mike","ty_houck"]
const HERS := 5

var laid := KIT.new()
var sails: Node3D
var feast := false                 # all ten
var company := []                  # the figures at the table
var her: Node3D
var parked: Node3D
var rabbit: Node3D
var rabbit_head: Node3D
var _hop := 0.                     # 1..0 while it hops: when the cups go up
var _clock := 0.
var waiting := []                  # who still has to be seated, one per frame
var steam: ShaderMaterial
var puff_mesh: QuadMesh

## Tables, benches and sails. For ten friends a third table joins the other two, and the inner benches come along.
func lay(for_ten: bool):
	feast = for_ten
	laid.queue_free()
	laid = KIT.new()
	add_child(laid)
	if is_instance_valid(sails): sails.queue_free()
	sails = KIT.new()
	add_child(sails)
	if feast:
		# One table around three sides, and both sails drawn over all of it.
		_table(-Z*3.55,6.1,true,.94)
		_bench(-Z*4.32,6.0,true)
		for s in [-1,1]:
			_table(Vector3(s*2.58,0,-2.28),1.6,false,.94)
			_bench(Vector3(s*3.36,0,-2.28),1.7,false)
			_sail([Vector3(s*.95,3.72,-7.3),Vector3(s*4.9,3.72,-7.3),Vector3(s*.95,3.92,-.9),Vector3(s*4.9,3.05,-.9)],20)
			laid.rod(Vector3(s*4.9,0,-.9),Vector3(s*4.9,3.05,-.9),.054,SLATE)
			_bulbs(Vector3(s*.95,3.9,-.9),Vector3(s*4.9,3.05,-.9),.14,7)
		_bulbs(Vector3(-.95,3.9,-.9),Vector3(.95,3.9,-.9),.06,3)
		_bulbs(Vector3(-4.9,3.62,-5.5),Vector3(4.9,3.62,-5.5),.16,15)
	else:
		for s in [-1,1]:
			var middle := Vector3(s*4.31,0,-2.67)
			_table(middle,2.42,false,1.24)
			for side in [-1,1]: _bench(middle+X*side*REACH,2.42,false)
			var corners := [Vector3(-1.86,3.,-1.86),Vector3(1.86,3.86,-1.86),Vector3(-1.86,3.86,1.86),Vector3(1.86,3.,1.86)]
			corners = corners.map(func(corner): return middle+corner)
			_sail(corners,12)
			for corner in corners: laid.rod(Vector3(corner.x,0,corner.z),corner,.054,SLATE)
			for edge in [[0,1],[2,3],[0,2],[1,3]]: _bulbs(corners[edge[0]],corners[edge[1]],.2,6)
		_stool(Vector3(4.31,0,-4.16))
	laid.finish()
	sails.finish()
	for cloth in sails.get_children(): cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if feast else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _table(at: Vector3, long: float, across: bool, deep: float):
	var half := long*.5
	laid.box(at+UP*(TOP-.04),Vector3(long,.08,deep) if across else Vector3(deep,.08,long),WOOD)
	for a in [-1,1]:
		for b in [-1,1]:
			var leg := Vector3(a*(half-.2),0,b*(deep*.5-.14)) if across else Vector3(a*(deep*.5-.14),0,b*(half-.2))
			laid.box(at+leg+UP*(TOP*.5-.04),Vector3(.1,TOP-.08,.1),SLATE)

func _bench(at: Vector3, long: float, across: bool):
	laid.box(at+UP*(SEAT-.05),Vector3(long,.1,.38) if across else Vector3(.38,.1,long),PALE_WOOD)
	for a in [-1,1]:
		var leg: Vector3 = (X if across else Z)*a*(long*.5-.22)
		laid.box(at+leg+UP*(SEAT*.5-.05),Vector3(.12,SEAT-.1,.12),SLATE)

func _stool(at: Vector3):
	laid.rod(at+UP*(SEAT-.09),at+UP*SEAT,.25,PALE_WOOD)
	laid.rod(at+UP*(SEAT-.1),at+UP*(SEAT-.09),.262,WOOD)
	for i in 4:
		var v := Vector3(cos(i*PI/2+.7),0,sin(i*PI/2+.7))
		laid.rod(at+v*.21,at+v*.15+UP*(SEAT-.09),.03,SLATE)

## A cream tensile sail, as over the real courtyard: twisted between its corners [back left, back right, front left, front right].
func _sail(corners: Array, strips: int):
	var wide: float = corners[0].distance_to(corners[1])/strips
	for j in strips:
		var u := (j+.5)/strips
		sails.beam(corners[0].lerp(corners[1],u),corners[2].lerp(corners[3],u),wide*1.03,.05,CLOTH)

## A string of bulbs: they glow as soon as the sun is low.
func _bulbs(from: Vector3, to: Vector3, sag: float, steps: int):
	var last := from
	for i in range(1,steps+1):
		var u := float(i)/steps
		var next := from.lerp(to,u)-UP*sag*4.*u*(1.-u)
		laid.rod(last,next,.009,SLATE)
		if i<steps:
			laid.rod(next,next-UP*.055,.021,SLATE)
			laid.finish_type = VALLEY.LAMP
			laid.ball(next-UP*.1,Vector3(.046,.056,.046),"ffe09a")
			laid.finish_type = 1.0
		last = next

func seat(index: int) -> Transform3D:
	if not feast:
		# Tea for two: she at the end of the right table, her friend around the corner.
		if index==0: return Transform3D(Basis(UP,-.12),Vector3(4.31,0,-4.16))
		return Transform3D(Basis(UP,-1.06),Vector3(4.31+REACH,0,-3.36))
	if index<2: return Transform3D(Basis(UP,1.),Vector3(-3.36,0,-1.88-index*.82))
	if index>8: return Transform3D(Basis(UP,-1.),Vector3(3.36,0,-2.7+(index-9)*.82))
	return Transform3D(Basis(UP,(HERS-index)*.06),Vector3((index-HERS)*.85,0,-4.32))

## Who sits here: her own look and the friends'. Whoever is here already keeps the body and only moves to the right seat;
## the others are built by seat_next, one at a time.
func invite(her_look: Dictionary, guests: Array, people: Dictionary, bike_paint: String):
	if (guests.size()==10)!=feast: lay(guests.size()==10)
	var wanted := [["",her_look,seat(HERS if feast else 0)]]
	if feast:
		for i in ROUND.size():
			if ROUND[i]!="": wanted.append([ROUND[i],people[ROUND[i]],seat(i)])
	elif not guests.is_empty(): wanted.append([guests[0],people[guests[0]],seat(1)])
	waiting.clear()
	var here := company
	company = []
	for row in wanted:
		var known := here.filter(func(figure): return figure.get_meta("id")==row[0] and figure.get_meta("look")==hash(row[1]))
		if known.is_empty(): waiting.append(row)
		else:
			known[0].transform = row[2]
			company.append(known[0])
	for figure in here:
		if figure in company: continue
		if figure==her: her = null
		figure.queue_free()
	_serve(guests)
	if is_instance_valid(parked): parked.queue_free()
	parked = CYCLE.new()
	add_child(parked)
	parked.bicycle(bike_paint,true)
	# With all ten it stands in front of the tables, basket to the middle: it belongs in the photo.
	parked.position = Vector3(.62,0,-.95) if feast else Vector3(2.75,0,-5.32)
	parked.rotation = Vector3(0,1.36 if feast else -1.48,.06)
	parked.visible = false
	if not is_instance_valid(rabbit): _swamp_rabbit()
	rabbit.position = Vector3(-1.05,0,-1.05) if feast else Vector3(3.49,SEAT,-3.62)     # on the bench beside her
	rabbit.rotation.y = -2.75 if feast else -2.2

## One figure per call: it takes about as long as a picture on the screen, so it is asked for while nothing moves.
func seat_next() -> bool:
	if waiting.is_empty(): return false
	var next: Array = waiting.pop_front()
	var figure := SITTER.new()
	add_child(figure)
	figure.make(next[1])
	figure.transform = next[2]
	figure.clock = company.size()*1.9
	figure.set_meta("id",next[0])
	figure.set_meta("look",hash(next[1]))
	company.append(figure)
	if next[0]=="":
		her = figure
		figure.visible = false
	_steam_over(figure)
	return true

func seat_all():
	while seat_next(): pass

## She has got off, or is on her way again.
func sit_down(on: bool):
	if is_instance_valid(her): her.visible = on
	if is_instance_valid(parked): parked.visible = on

var served: Node3D
## Tea, something to eat, and the bouquets in glasses.
func _serve(guests: Array):
	if is_instance_valid(served): served.queue_free()
	var set_ := KIT.new()
	add_child(set_)
	served = set_
	if feast:
		for i in ROUND.size():
			var at := seat(i)
			_glass(set_,at*Vector3(-.34,0,.5),i)
		for x in [-1.62,1.12]: _teapot(set_,Vector3(x,TOP,-3.36))
		for p in [Vector3(-2.5,TOP,-2.5),Vector3(2.5,TOP,-2.3),Vector3(-.72,TOP,-3.34),Vector3(2.02,TOP,-3.34)]: _plate(set_,p)
		_honey(set_,Vector3(-2.6,TOP,-1.84))
	else:
		_teapot(set_,Vector3(4.02,TOP,-3.12))
		_plate(set_,Vector3(4.42,TOP,-2.86))
		_honey(set_,Vector3(4.72,TOP,-2.62))
		if guests.is_empty(): _cup(set_,Vector3(4.66,TOP,-3.42))
		else: _glass(set_,Vector3(4.0,0,-2.62),0)
		_glass(set_,Vector3(-4.31,0,-2.67),1)
	set_.finish()

func _glass(kit: Node3D, at: Vector3, index: int):
	var foot := Vector3(at.x,TOP,at.z)
	kit.rod(foot,foot+UP*.13,.05,"a9d6d3")
	kit.rod(foot+UP*.13,foot+UP*.137,.043,"5c8d72")
	for i in 3:
		var lean := Vector3(cos(i*2.1+index),0,sin(i*2.1+index))
		var bloom := foot+UP*(.27+.035*(i%2))+lean*.07
		kit.rod(foot+UP*.12,bloom,.008,"558047")
		var petal: String = ["fff8d1","ffbd3e","ff8069"][(i+index)%3]
		for j in 6:
			var v := Vector3(cos(j*PI/3.),0,sin(j*PI/3.))
			kit.puff(bloom+v*.042,Vector3(.034,.016,.034),petal)
		kit.puff(bloom+UP*.013,Vector3(.026,.02,.026),"e99731")
	kit.puff(foot+UP*.17,Vector3(.06,.03,.05),"70a036")

func _teapot(kit: Node3D, at: Vector3):
	kit.ball(at+UP*.105,Vector3(.13,.105,.13),"3f8f86")
	kit.rod(at,at+UP*.02,.085,"2f6f68")
	kit.rod(at+UP*.19,at+UP*.212,.06,"2f6f68")
	kit.ball(at+UP*.232,Vector3.ONE*.024,"f1b252")
	kit.rod(at+Vector3(.1,.09,.03),at+Vector3(.205,.185,.06),.028,"3f8f86",true)
	kit.part("ring",at+Vector3(-.15,.115,-.03),Vector3(.062,.07,.062),"2f6f68",Basis(X,PI/2))

func _plate(kit: Node3D, at: Vector3):
	kit.rod(at,at+UP*.014,.15,"fff8e6")
	kit.rod(at+UP*.014,at+UP*.018,.115,"e9dcc0")
	for i in 5:
		var v := Vector3(cos(i*TAU/5.),0,sin(i*TAU/5.))*.068
		kit.ball(at+v+UP*.036,Vector3(.044,.021,.044),["d99a55","c98446","e0a964"][i%3])
		kit.puff(at+v+UP*.052,Vector3(.012,.008,.012),"6b3d22")

func _honey(kit: Node3D, at: Vector3):
	kit.rod(at,at+UP*.09,.048,"e89a2c")
	kit.rod(at+UP*.09,at+UP*.112,.05,"fff0c9")
	kit.box(at+UP*.045+Z*.047,Vector3(.055,.045,.006),"fff8e6")

func _cup(kit: Node3D, at: Vector3):
	kit.rod(at+UP*.01,at+UP*.115,.062,"fff0c9")
	kit.rod(at+UP*.115,at+UP*.118,.052,"a9622c")
	kit.rod(at,at+UP*.012,.1,"fff8e6")

func _steam_over(figure: Node3D):
	if steam==null:
		steam = ShaderMaterial.new()
		steam.shader = preload("res://sunday/steam.gdshader")
		puff_mesh = QuadMesh.new()
		puff_mesh.size = Vector2(.2,.3)
		puff_mesh.material = steam
	var curl := MeshInstance3D.new()
	curl.mesh = puff_mesh
	curl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	figure.add_child(curl)
	curl.position = figure.cup_top()+UP*.13
	figure.set_meta("steam",curl)

## Somebody who lives here and knows when there is cake.
func _swamp_rabbit():
	rabbit = KIT.new()
	add_child(rabbit)
	rabbit.ball(Vector3(0,.125,.02),Vector3(.12,.12,.165),FUR)
	rabbit.ball(Vector3(0,.13,-.09),Vector3(.082,.095,.07),FUR_LIGHT)
	rabbit.ball(Vector3(0,.1,.185),Vector3(.048,.046,.044),CLOTH)
	for s in [-1,1]:
		rabbit.ball(Vector3(s*.088,.085,.07),Vector3(.055,.08,.1),FUR)
		rabbit.ball(Vector3(s*.085,.022,-.01),Vector3(.034,.022,.085),FUR_LIGHT)
		rabbit.ball(Vector3(s*.045,.02,-.135),Vector3(.03,.02,.048),FUR_LIGHT)
	rabbit.finish()
	rabbit_head = KIT.new()
	rabbit.add_child(rabbit_head)
	rabbit_head.position = Vector3(0,.275,-.105)
	rabbit_head.ball(Vector3.ZERO,Vector3(.098,.09,.1),FUR)
	rabbit_head.ball(Vector3(0,-.028,-.08),Vector3(.048,.036,.03),CLOTH)
	rabbit_head.ball(Vector3(0,-.012,-.109),Vector3(.014,.010,.009),"d98a86")
	for s in [-1,1]:
		rabbit_head.ball(Vector3(s*.056,.018,-.079),Vector3(.0145,.019,.011),"23181a")
		var tilt := Basis(Z,-s*.2)*Basis(X,.12)
		rabbit_head.ball(Vector3(s*.052,.175,.015),Vector3(.030,.122,.015),FUR,tilt)
		rabbit_head.ball(Vector3(s*.052,.17,.0045),Vector3(.018,.092,.009),"e3b1a0",tilt)
	rabbit_head.finish()

## The lens, in world space: over the whole company, or close to the two of them.
func view() -> Transform3D:
	var eye := Vector3(0,2.12,3.8) if feast else Vector3(3.02,1.66,-.28)
	var target := Vector3(0,.95,-3.3) if feast else Vector3(4.5,.80,-3.9)
	return global_transform*Transform3D(Basis.looking_at(target-eye,UP),eye)

func focus() -> Vector3:
	return global_transform*(Vector3(0,.7,-3.3) if feast else Vector3(4.6,.7,-3.7))

func tick(dt: float, lens: bool):
	var eye: Vector3 = (global_transform.affine_inverse()*view()).origin
	for figure in company:
		var way: Vector3 = figure.transform.affine_inverse()*eye
		figure.turn = clampf(atan2(way.x,way.z),-.95,.95)
		figure.sit(dt,lens)
		figure.get_meta("steam").visible = figure.cheers<.05
	if is_instance_valid(rabbit):
		_clock += dt
		_hop = maxf(0.,_hop-dt*2.4)
		rabbit.position.y = (0. if feast else SEAT)+.17*sin(_hop*PI)
		rabbit_head.rotation = Vector3(.07*sin(_clock*1.7),.5*sin(_clock*.61)*absf(sin(_clock*.23)),.05*sin(_clock*.9))

func cheers():
	_hop = 1.
	for i in company.size(): company[i].raise_cup(0. if company[i]==her else .12+.05*posmod(i*7,11))

func delight(value: float):
	for figure in company: figure.expression_mat.set_shader_parameter("delight",value)
