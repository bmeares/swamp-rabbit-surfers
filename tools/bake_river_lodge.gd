extends "res://../tools/bake_meeting_places.gd"
## OSM 41373265 from the existing DJI_0460 footprint. Timber verandas,
## arched openings, full-height window bays and eaves after the river-side
## 2024-05-06 photograph and the 2022-11-15 evening reference.
## godot --headless --path game -s ../tools/bake_river_lodge.gd -- --write
const STONE := Color("c2ad91")
const PIER := Color("d9c6a7")
const BOARD := Color("8a6a50")
const TRIM := Color("503a2e")
const CAP := Color("634637")
const SHADE := Color("35282a")
const SLATE := Color("403f41")
const TIN := Color("565454")
const GLAZE := [Color("37535b"), Color("30535b"),Color("40595e"),Color("293c40")]
const BAY := 4.45
var bays := 0

func _initialize():
	var plan = JSON.parse_string(FileAccess.get_file_as_string("res://data/falls_district.json"))
	var points := PackedVector2Array()
	for row in plan.features:
		if row.id=="grand_bohemian_lodge":
			for p in row.footprint_xz:
				points.append(Vector2(p[0],p[1]))
	if points.size()<4 or not points[0].is_equal_approx(points[-1]):
		push_error("Grand Bohemian footprint missing or open")
		quit(1)
		return
	var area := 0.
	for i in points.size()-1: area+=points[i].cross(points[i+1])
	material.shader = load(DEST+"lodge.gdshader")
	for low in [false,true]:
		far = low
		rng.seed = 41373265
		bays = 0
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in points.size()-1:
			var a := points[i]
			var b := points[i+1]
			var right := (b-a).normalized()
			var out := Vector2(right.y,-right.x) * (1. if area>0. else -1.)
			var len := a.distance_to(b)
			var center := (a+b)*.5
			xf = Transform3D(Basis(Vector3(right.x,0,right.y),U,Vector3(out.x,0,out.y)),Vector3(center.x,0.,center.y))
			frontage(len,out.y<-.53 or out.x<-.94,i)
		terrace()
		xf=Transform3D.IDENTITY
		for x in [78.,125.]:
			var neck := Vector3(x,24.87,122)
			plank(neck,Vector3(2.052,.34,2.052),TRIM)
			plank(neck+U*.261,Vector3(2.22,.19,2.22),STONE)
			for s in [-1,1]:
				plank(neck+U*.536+X*.724*s,Vector3(.272,.581,1.411),PIER)
			plank(neck+U*.84,Vector3(2.285,.166,2.21),SLATE)
		surface.index()
		var mesh := surface.commit()
		mesh.surface_set_material(0,material)
		var tris := mesh.surface_get_array_index_len(0)/3
		var name := "river_lodge_far" if far else "river_lodge"
		print("LODGE ",name," bays=",bays," triangles=",tris," ",mesh.get_aabb())
		valid = valid and bays>=38 and tris<(6200 if far else 38000)
		if "--write" in OS.get_cmdline_user_args():
			valid = (ResourceSaver.save(mesh,DEST+name+".res",ResourceSaver.FLAG_COMPRESS)==OK) and valid
	quit(0 if valid else 1)

func paint(x: float,y: float,z: float,w: float,h: float,col: Color,lit := .0,finish := .0):
	tone(col,lit,finish)
	var a := Vector3(x-w*.5,y-h*.5,z)
	quad(a,a+U*h,a+X*w+U*h,a+X*w,Z)

func frontage(length: float,river: bool,index: int):
	# Stone ashlar and cedar boarding extend along even the very short
	# returns, right up to the pre-existing watertight gable roof.
	paint(0,5.959,.024,length,2.93,STONE,0.,3.)
	paint(0,12.223,.024,length,9.551,BOARD,0.,4.)
	if length<3.2: return
	var n := maxi(1,roundi(length/BAY))
	var step := length/n
	var span := minf(step,4.95)
	var frame := xf
	var main := river and length>14.
	for i in n:
		var x := (i-(n-1)*.5)*step
		xf = frame.translated_local(X*x)
		bays+=1
		# Each light has a stable window and time-independent brightness.
		var lights: Array[float]=[]
		for row in 4: lights.append(.057 if rng.randf()<.36 else rng.randf_range(.29,.87))
		var veranda := main and (i==0 or i==n-1) and n>=3
		var dormer := river and not veranda and (i+index)%2==0
		arcade(span,lights[0],bays)
		tall_windows(span,veranda,dormer,lights)
		if not far:
			if veranda:
				balcony(span,10.825,3.386,1.316)
			if main:
				balcony(span,7.615,3.194,1.173 if veranda else .841)
			if dormer:
				plank(Vector3(0,16.888,.39),Vector3(span*.889,.272,1.008),SLATE,Basis(X,.139))
				plank(Vector3(0,16.742,.866),Vector3(span*.884,.099,.105),TIN)
			if river:
				for s in [-1,1]:
					rail(Vector3(s*span*.35,16.036,.145),Vector3(s*span*.35,16.73,.641),.092,.13,TRIM)
	xf=frame
	if far:
		for y in [7.5,10.69,16.76]:
			paint(0,y,.307,length,.232,SHADE)
		return
	for item in [[4.55,.108,.215,PIER],[7.445,.189,.31,PIER],[7.614,.139,.34,CAP],
			[10.743,.168,.268,SHADE],[16.755,.242,.51,TRIM],[16.878,.089,.56,SLATE]]:
		plank(Vector3(0,item[0],item[2]*.48),Vector3(length-.018,item[1],item[2]),item[3])

func arcade(span: float,window: float,number: int):
	# Unequal axes give the spring of the arcade a shallow elliptical crown.
	var r := span*.324
	var start := 2.961
	var line := 6.172
	var height := line-start
	var glass: Color = GLAZE[number%4]
	paint(0,start+height*.5,.091,r*2.,height,glass,window*.56,2.)
	var cuts := 4 if far else 11
	for j in cuts:
		var a := PI*j/cuts
		var b := PI*(j+1)/cuts
		var p := Vector3(r*cos(a),line+.614*sin(a),.091)
		var q := Vector3(r*cos(b),line+.614*sin(b),.091)
		tone(glass,window*.56,2.)
		vertex(Vector3(0,line,.091),Z)
		vertex(q,Z)
		vertex(p,Z)
		if far: continue
		var u := Vector3((r+.202)*cos(a),line+.84*sin(a),.263)
		var v := Vector3((r+.202)*cos(b),line+.84*sin(b),.263)
		var h := p+Z*.171
		var k := q+Z*.171
		tone(PIER.darkened(.038*((number+j)%3)))
		quad(h,u,v,k,Z)
		tone(TRIM)
		quad(p,h,k,q,(Vector3(0,line,.091)-p).normalized())
	if far: return
	plank(Vector3(0,line+.745,.262),Vector3(.213,.322,.147),PIER)
	for sign_x in [-1,1]:
		var x: float = sign_x*(r+.121)
		plank(Vector3(x,line-height*.5,.14),Vector3(.242,height,.247),STONE)
		plank(Vector3(x,line,.157),Vector3(.286,.179,.246),PIER)
		paint(sign_x*(r-.085),line-height*.5,.112,.166,height,TRIM)
	for y in [3.558,4.613,5.89,6.217]:
		paint(0,y,.14,r*2.,.126 if y==4.613 else .073,INK)
	paint(0,4.856,.161,.084,3.779,INK)
	for s in [-1.,1.]:
		paint(r*s*.537,4.798,.157,.051,3.638,INK)
	plank(Vector3(0,4.692,.144),Vector3(2.*r+.082,.136,.448),SHADE)
	if number%3!=0:
		# Wrought-iron balcony above each lower door.
		pipe(Vector3(-r,5.267,.38),Vector3(r,5.267,.38),.027,CAP,5)
		for j in 10:
			paint((j-4.5)*r*.204,4.981,.379,.032,.555,INK)

func tall_windows(span: float,veranda: bool,dormer: bool,lights: Array[float]):
	var width := span*(.743 if dormer else .638)
	var sides := width*.5
	var tone1 := Color("213438") if veranda else Color("344d52")
	paint(0,9.124,.047,span*.98,3.13,CAP,0.,4.)
	paint(0,12.143,.076,width+.318,9.303,SHADE)
	for level in 3:
		var base := 7.749+level*2.969
		var glow: float = lights[level+1]
		var tint := tone1.lightened(level*.063)
		paint(0,base+1.373,.097,width,2.746,tint,glow,2.)
		if far: continue
		paint(0,base+1.36,.154,.098,2.766,INK)
		paint(0,base+1.914,.149,width,.076,INK)
		if level==0:
			for i in [-1,1]: paint(width*.284*i,base+1.36,.142,.057,2.75,INK)
		if glow<.13:
			paint(-sides*.746,base+1.37,.133,sides*.34,2.685,Color("988b75"))
		plank(Vector3(0,base-.068,.139),Vector3(width+.29,.153,.241),TRIM)
	if far: return
	for s in [-1.,1.]:
		var p := Vector3((sides+.089)*s,12.056,.148)
		plank(p,Vector3(.175,9.233,.26),TRIM)
		paint(p.x,12.066,.283,.034,9.22,CAP)
		if dormer:
			plank(Vector3((sides+.172)*s,13.79,.26),Vector3(.113,5.78,.463),CAP)

func balcony(span: float,y: float,h: float,d: float):
	var half := span*.473
	plank(Vector3(0,y,d*.5),Vector3(half*2.,.166,d+.059),TRIM)
	plank(Vector3(0,y+h-.028,d*.5),Vector3(half*2.,.144,d+.091),SHADE)
	for s in [-1.,1.]:
		var x: float = (half-.151)*s
		plank(Vector3(x,y+h*.5,d-.086),Vector3(.149,h,.153),CAP)
		rail(Vector3(x,y+h-.632,d-.087),Vector3(x-s*.556,y+h-.105,d-.087),.106,.127,TRIM)
		rail(Vector3(x,y+h-.632,d-.087),Vector3(x,y+h-.088,.124),.094,.119,TRIM)
	for j in 13:
		paint((j-6)*half*.147,y+.571,d-.085,.035,.945,INK)
	for level in [.191,1.034]:
		plank(Vector3(0,y+level,d-.081),Vector3(2*half,.074,.072),INK)
	for s in [-1,1]:
		paint(s*(half-.147),y+h-.324,d+.008,.069,.086,COPPER,.078)

func terrace():
	# Northwest porch overlooking the river, aligned with the actual corner
	# of the footprint. Existing terrace is on the lobby storey.
	var a := Vector3(62.6,0,99.5)
	var b := Vector3(52.,0,99.4)
	var along := a.direction_to(b)
	var out := along.cross(U)
	xf = Transform3D(Basis(along,U,out),(a+b)*.5)
	for y in [7.59,10.79]:
		plank(Vector3(0,y,1.185),Vector3(10.92,.245,2.664),CAP)
		plank(Vector3(0,y+.023,2.513),Vector3(10.99,.218,.151),SLATE)
		plank(Vector3(0,y+.944,2.333),Vector3(10.86,.077,.09),SHADE)
		for x in [-5.19,-2.57,0.,2.57,5.19]:
			plank(Vector3(x,y+1.536,2.304),Vector3(.216,3.183,.21),TRIM)
			if not far:
				for side in [-1,1]:
					rail(Vector3(x,y+2.064,2.304),Vector3(x+side*.624,y+3.004,2.30),.109,.105,BOARD)
		if not far:
			for i in 59:
				paint((i-29)*.179,y+.513,2.318,.041,.864,INK)
			for x in [-5.19,5.19]:
				plank(Vector3(x,y+.948,1.208),Vector3(.079,.077,2.341),SHADE)
	plank(Vector3(0,14.04,1.255),Vector3(11.292,.318,2.931),SLATE,Basis(X,.104))
	plank(Vector3(0,13.815,2.721),Vector3(11.34,.141,.101),TIN)
