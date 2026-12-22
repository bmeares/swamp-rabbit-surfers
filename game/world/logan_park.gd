extends RefCounted
## Ella Mae Logan Park. The long walk crosses the hill below the picnic
## shelter. +X runs along it toward the street and +Z into the playground.
## Coordinates from the 2025 county ortho, details from the park photos.
const NAME := "Ella Mae Logan Park"
const YAW := .291
const BASE := Vector3(-242.,10.94,850.)
const TOWER := Vector3(-4.7,0.,8.55)
const SHED := Vector3(-9.55,0.,-4.85)
const SWING := Vector3(9.51,0.,6.97)
const PIVOT := 2.96
const DROP := 2.42
const GIRAFFE := Vector3(-14.07,0.,6.51)
const ROCKER := Vector3(-11.22,0.,3.76)
const SLIDE_SEG := 16
const LEVEL := 1.87
const PATH := .057
const TABLES := [-1.477,1.477]

static func frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP,YAW),BASE)

static func plan(p: Vector2) -> Vector2:
	return (p-Vector2(BASE.x,BASE.z)).rotated(YAW)

static func world(p: Vector2) -> Vector2:
	return p.rotated(-YAW)+Vector2(BASE.x,BASE.z)

static func reserve(w):
	var outline := PackedVector2Array()
	for p in [Vector2(-17.9,-10.),Vector2(-4.4,-10.),Vector2(-4.4,-2.),Vector2(17.2,-2.),Vector2(17.2,14.88),Vector2(-17.9,14.88)]:
		outline.append(world(p))
	w._index_poly(outline)

# A single cut and fill, with the grade blending back to the street
# and to the houses behind the wall. Include the full diagonal support
# of the 4 m terrain lattice at the corners.
static func grade(terrain: Node):
	var img: Image = terrain.img
	if img==null: return
	var px: float = terrain.px
	var origin: Vector2 = terrain.origin
	var focus := Vector2(BASE.x,BASE.z)
	var lo := Vector2i(((focus-Vector2(36,32)-origin)/px).floor())
	var hi := Vector2i(((focus+Vector2(35,36)-origin)/px).ceil())
	for j in range(maxi(0,lo.y),mini(img.get_height(),hi.y)):
		for i in range(maxi(0,lo.x),mini(img.get_width(),hi.x)):
			var p := plan(origin+Vector2(i,j)*px)
			var play := maxf(absf(p.x)-16.25,absf(p.y-6.42)-7.32)
			var picnic := maxf(absf(p.x-SHED.x)-3.74,absf(p.y+4.13)-4.46)
			var w := 1.-smoothstep(4.99,11.8,minf(play,picnic))
			if w>0.:
				img.set_pixel(i,j,Color(lerpf(img.get_pixel(i,j).r,BASE.y,w),0,0))

static func slide(t: float) -> Vector3:
	var u := smoothstep(0.,.94,t)
	return Vector3(.39*sin(t*PI)*sin(t*PI),lerpf(LEVEL,.346,u)+.036*smoothstep(.928,1.,t),-1.05-3.558*t)

static func pivot(index: int) -> Vector3:
	return SWING+Vector3(0.,PIVOT,(index-1)*2.17)

static func _box(w,at: Vector3,size: Vector3,basis := Basis.IDENTITY):
	var shape := BoxShape3D.new()
	shape.size = size
	w._collide(shape,frame()*Transform3D(basis,at))

static func register(w):
	w.park_counts["playground"] = 1
	w.nb_home_log["playground"] = {"y":BASE.y,"tower":world(Vector2(TOWER.x,TOWER.z)),"swings":world(Vector2(SWING.x,SWING.z))}
	# Ground and paving are 0-5.7 cm above the graded terrain. Keep them
	# continuous for bicycles. Only solid objects need streaming colliders.
	_box(w,SHED+Vector3.UP*2.98,Vector3(6.7,.56,6.7))
	for side in [-1.,1.]:
		for end in [-1.,1.]:
			_box(w,SHED+Vector3(side*2.78,1.36,end*2.78),Vector3(.267,2.72,.267))
			_box(w,TOWER+Vector3(side*1.05,1.84,end*1.05),Vector3(.158,3.68,.158))
			var foot := SWING+Vector3(side*1.51,0.,end*3.224)
			var top := SWING+Vector3(0.,PIVOT,end*3.224)
			_box(w,(foot+top)*.5,Vector3(.171,foot.distance_to(top),.171),Basis(Vector3.BACK,atan2(side*1.51,PIVOT)))
		_box(w,TOWER+Vector3(.81,LEVEL+.5,side*1.056),Vector3(.58,1.,.087))
		_box(w,TOWER+Vector3(-.81,LEVEL+.5,side*1.056),Vector3(.58,1.,.087))
		_box(w,TOWER+Vector3(1.04,LEVEL+.46,.835*side),Vector3(.11,.934,.427))
		_box(w,TOWER+Vector3(2.578,1.6,.68*side),Vector3(3.56,.832,.069),Basis(Vector3.BACK,-.546))
	for z in TABLES:
		_box(w,SHED+Vector3(0.,.42,z),Vector3(2.38,.81,1.648))
	_box(w,GIRAFFE+Vector3(0.,.92,0.),Vector3(.26,1.84,1.02))
	_box(w,ROCKER+Vector3(0.,.365,0.),Vector3(1.32,.73,1.075))
	_box(w,TOWER+Vector3(0.,LEVEL-.123,0.),Vector3(2.137,.246,2.137))
	_box(w,TOWER+Vector3(0.,LEVEL+.51,1.045),Vector3(1.37,1.044,.126))
	_box(w,TOWER+Vector3(-1.036,2.04,0.),Vector3(.11,1.798,2.18))
	_box(w,TOWER+Vector3(-2.16,1.062,.0),Vector3(.113,3.156,2.36),Basis(Vector3.BACK,-.859))
	# The high center of the pitched roof clears the final 35 cm
	# step probe as the walker crests the top tread.
	_box(w,TOWER+Vector3(0.,4.376,0.),Vector3(2.61,.46,2.746))
	for j in 10:
		var h := lerpf(LEVEL,.031,(j+1)*.1)
		_box(w,TOWER+Vector3(1.21+j*.305,(h+.013)*.5,0.),Vector3(.31,h+.013,1.277))
	for j in SLIDE_SEG:
		var a := slide(j/float(SLIDE_SEG))
		var b := slide((j+1)/float(SLIDE_SEG))
		var dir := a.direction_to(b)
		var across := Vector3.UP.cross(dir).normalized()
		var basis := Basis(across,dir.cross(across),dir)
		var c := TOWER+(a+b)*.5
		_box(w,c-basis.y*.048,Vector3(1.04,.094,a.distance_to(b)+.027),basis)
		for side in [-1.,1.]:
			_box(w,c+basis.x*.542*side+basis.y*.104,Vector3(.087,.237,a.distance_to(b)+.025),basis)
	_box(w,SWING+Vector3(0.,PIVOT,0.),Vector3(.235,.23,6.91))
	_box(w,Vector3(-16.482,.486,5.98),Vector3(.473,.972,14.))
	_box(w,Vector3(0.,.43,13.707),Vector3(32.06,.86,.5))
