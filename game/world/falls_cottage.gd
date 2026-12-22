extends RefCounted
## 615 South Main. +Z faces Falls Park, heights are in the city's datum.
const YAW := .42
const CENTER := Vector2(-114.16,95.4)
const FRAME := Transform3D(Basis(Vector3.UP,YAW),Vector3(CENTER.x,0.,CENTER.y))
const MESH := "res://world/market/falls_cottage"
const COURT := 9.41
const GARDEN := 8.24
const BALCONY := 12.68
const TABLES := [
	Vector3(-3.45,BALCONY,4.42), Vector3(0.,BALCONY,4.42), Vector3(3.45,BALCONY,4.42),
	Vector3(-2.92,GARDEN,8.69), Vector3(2.92,GARDEN,8.69)
]
const CHAIR := .87

static func seating(places) -> void:
	for table: Vector3 in TABLES:
		for side: float in [-1.,1.]:
			var hip := FRAME*(table+Vector3(side*CHAIR,.55,0.))
			places.seats.append([hip,YAW+side*PI*.5,"Falls Cottage"])

static func clear(point: Vector2, margin:=0.) -> bool:
	var d := point-CENTER
	if d.length_squared() > (18.+margin)*(18.+margin): return false
	var p := d.rotated(YAW)
	return (absf(p.x)<8.02+margin and p.y> -11.6-margin and p.y<11.1+margin) or (
		absf(p.x)<2.2+margin and p.y> -14.65-margin and p.y< -10.)

static func grade(terrain: Node) -> void:
	var img: Image = terrain.img
	if not img: return
	var start: Vector2 = terrain.origin
	var step: float = terrain.px
	var c := Vector2i(((CENTER-start)/step).round())
	var r := ceili(19./step)
	for j in range(maxi(c.y-r,0),mini(c.y+r+1,img.get_height())):
		for i in range(maxi(c.x-r,0),mini(c.x+r+1,img.get_width())):
			var q := (start+Vector2(i,j)*step-CENTER).rotated(YAW)
			# Level the brick court, dip beneath the sloped side walk,
			# and feather the foot of the retaining wall into the hillside.
			var edge := Vector2(maxf(absf(q.x)-7.5,0.),maxf(absf(q.y+1.)-9.,0.))
			var w := 1.-smoothstep(.25,4.25,edge.length())
			if w<=0.: continue
			var target := COURT-.17+maxf(0.,-q.y-7.)*.074-clampf(q.y+4.,0.,10.)*.125
			var y := lerpf(img.get_pixel(i,j).r,target,w)
			img.set_pixel(i,j,Color(y,0.,0.))

static func install(district: Node3D) -> void:
	var cottage := Node3D.new()
	cottage.name = "FallsCottage"
	cottage.transform = FRAME
	for suffix in ["","_far"]:
		var view := MeshInstance3D.new()
		view.mesh = load(MESH+suffix+".res")
		view.name = "Cottage"+suffix
		if suffix=="":
			view.visibility_range_end = 87.
		else:
			view.visibility_range_begin = 87.
			view.visibility_range_begin_margin = 3.
			view.visibility_range_end = 390.
		view.visibility_range_end_margin = 3.
		cottage.add_child(view)
	var body := StaticBody3D.new()
	body.name = "CottageAndTerraces"
	var shape := CollisionShape3D.new()
	shape.shape = load(MESH+"_solid.res")
	body.add_child(shape)
	cottage.add_child(body)
	district.add_child(cottage)
	district.collision_count += 1
