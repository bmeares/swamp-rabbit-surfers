extends "res://../tools/bake_meeting_places.gd"
## Furniture for the cottage and both shops. Origin is the floor at the
## center of the footprint. All dimensions are shared with the placement grid.
## godot --headless --path game -s ../tools/bake_cottage_decor.gd -- --write

const HOME := "res://home/furniture/"
const SAGE := Color("87a16b")
const POND := Color("416574")
const PEACH := Color("c46345")
const TOPAZ := Color("e9a449")
const LINEN := Color("ffebc7")
const FIR := Color("3f6753")
const HAZEL := Color("ac6844")
const CURVE := [-1.,-.72,-.39,0.,0.,.39,.72,1.]

func _initialize():
	var library: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://home/decor.json"))
	var save := "--write" in OS.get_cmdline_user_args()
	if save: DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(HOME))
	var total := 0
	for item in library.items:
		var id := str(item.id)
		var w := float(item.get("w",1))*.5
		var d := float(item.get("d",1))*.5
		var h := float(item.get("h",1))
		xf = Transform3D.IDENTITY
		rng.seed = hash("Pinckney-"+id)
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		match id:
			"armchair","loveseat","sofa": upholstered(id,w,h)
			"coffee_table","side_table","desk","dining_table": table(id,w,d,h)
			"dining_chair": ladder_back()
			"bed": bed(w,d)
			"rag_rug","round_rug","wool_rug","runner": woven(id,w,d)
			"fern","fiddle_fig","monstera","snake_plant": greenery(id,w,h)
			"bookshelf","dresser","hutch","record_console": cabinet(id,w,d,h)
			_: continue
		surface.index()
		var result := surface.commit()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = .88
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		result.surface_set_material(0,mat)
		var tris := result.surface_get_array_index_len(0)/3
		var bounds := result.get_aabb()
		print("COTTAGE ",id," ",tris," triangles ",bounds)
		total+=1
		if tris<36 or tris>16600 or bounds.size.x>w+.095 or bounds.size.z>d+.095 or bounds.position.y<-.006 or bounds.end.y>h+.097:
			push_error("Outside furniture budget or placement bounds: "+id)
			valid=false
		if save and ResourceSaver.save(result,HOME+id+".res",ResourceSaver.FLAG_COMPRESS)!=OK: valid=false
	print("COTTAGE totals ",total)
	quit(0 if valid else 1)

# Smoothly beveled box. The flat center can vary in length while the edge
# radius, upholstery highlights and contact with neighboring pillows stay put.
func cushion(c: Vector3, size: Vector3, r: float, fabric: Color, rot := Basis.IDENTITY):
	var half := size*.5
	r = minf(r,minf(half.x,minf(half.y,half.z))*.992)
	var core := half-Vector3.ONE*r
	for n:Vector3 in [X,-X,U,-U,Z,-Z]:
		var a := U if absf(n.y)<.5 else X
		var b := a.cross(n)
		var row: Array = []
		for i in CURVE.size():
			var next: Array = []
			for j in CURVE.size():
				var a0 := -1. if j<4 else 1.
				var b0 := -1. if i<4 else 1.
				var at := n*core+a*core*a0+b*core*b0
				var dir := (n+a*float(CURVE[j])+b*float(CURVE[i])).normalized()
				next.append([c+rot*(at+dir*r),rot*dir])
				if i>0 and j>0:
					for v in [row[j-1],row[j],next[j],row[j-1],next[j],next[j-1]]:
						var normal: Vector3 = v[1]
						tone(fabric.darkened(.14*(1.-smoothstep(-1.,.52,normal.y))))
						vertex(v[0],normal)
			row=next

func legs(w: float,d: float,h: float,col: Color, r:=.03):
	for x: float in [-1.,1.]:
		for z: float in [-1.,1.]:
			var foot := Vector3(x*w*.5,0,z*d*.5)
			var top := foot-foot.normalized()*minf(.031,h*.144)+U*h
			var heel := foot+U*h*.11
			taper(heel,top,r*.82,r*1.2,9,col)
			taper(foot,heel,r*.879,r*.938,9,BRASS)
			taper(foot.lerp(top,.821),foot.lerp(top,.91),r*1.32,r*1.32,9,col.lightened(.12))

func upholstered(id: String,w: float,h: float):
	var fabric:Color = {"armchair":SAGE,"loveseat":PEACH,"sofa":POND}[id]
	var seats := 1 if id=="armchair" else (2 if id=="loveseat" else 3)
	legs(w-.228,.662,.187,CEDAR,.042)
	plank(U*.143,Vector3(w-.167,.065,.747),CHERRY)
	cushion(U*.24,Vector3(w-.075,.19,.842),.072,fabric.darkened(.085))
	cushion(Vector3(0,(h+.261)*.5,-.367),Vector3(w-.061,h-.261,.195),.094,fabric)
	var sw := (w-.388)/seats
	for i in seats:
		var x := (i+.5-seats*.5)*sw
		cushion(Vector3(x,.402,.072),Vector3(sw-.006,.153,.691),.065,fabric.lightened(.108))
		cushion(Vector3(x,.658,-.237),Vector3(sw-.013,h-.362,.133),.061,fabric.lightened(.054),Basis(X,-.122))
		for k in [-1,1]:
			var button := Vector3(x+sw*.217*k,.718,-.175)
			sphere(button,Vector3(.022,.022,.011),fabric.darkened(.18),8)
			sphere(button+Z*.005,Vector3(.015,.015,.009),LINEN,6)
		pipe(Vector3(x-sw*.386,.408,.418),Vector3(x+sw*.386,.408,.418),.006,fabric.lightened(.3),5)
	for side: float in [-1.,1.]:
		var x := (w*.5-.116)*side
		cushion(Vector3(x,.407,.019),Vector3(.179,.392,.837),.073,fabric)
		cushion(Vector3(x,.588,.012),Vector3(.208,.123,.829),.06,fabric.lightened(.066))
		pipe(Vector3(x,.529,.446),Vector3(x,.294,.446),.005,fabric.lightened(.22))
	# Embroidered dogwood cushion, slightly askew against the seat back.
	var offset := Vector3(-w*.5+.382,.639,-.078)
	var tilt := Basis(U,.21)*Basis(X,-.295)*Basis(Z,-.162)
	cushion(offset,Vector3(.359,.344,.152),.074,TOPAZ,tilt)
	var center := offset+tilt*Z*.078
	for k in 5:
		var turn := Basis(Z,TAU*k/5.)
		var point := center+tilt*turn*U*.054
		plank(point,Vector3(.047,.081,.009),LINEN,tilt*turn)
		sphere(point+tilt*turn*U*.034,Vector3(.026,.023,.012),LINEN,8)
	sphere(center+Z*.008,Vector3(.03,.03,.017),CHERRY,8)
	if seats>1:
		cushion(Vector3(w*.5-.418,.616,-.075),Vector3(.438,.28,.145),.071,LINEN,Basis(U,-.306)*Basis(X,-.23)*Basis(Z,.103))

func ladder_back():
	legs(.379,.381,.424,CHERRY,.022)
	cushion(U*.44,Vector3(.461,.085,.462),.038,TOPAZ)
	for side: float in [-1.,1.]:
		taper(Vector3(side*.191,.432,-.189),Vector3(side*.191,.966,-.224),.025,.021,10,CHERRY)
		sphere(Vector3(side*.191,.968,-.224),Vector3.ONE*.036,ASPEN,9)
	for i in 3:
		var pos := Vector3(0,.602+.144*i,-.194-.012*i)
		plank(pos,Vector3(.398,.071,.027),HAZEL)
		plank(pos+U*.029,Vector3(.387,.008,.031),ASPEN)
	pipe(Vector3(-.184,.206,.182),Vector3(.184,.206,.182),.014,CHERRY)

func table(id: String,w: float,d: float,h: float):
	var body := SEA if id=="side_table" else (IVY if id=="desk" else CHERRY)
	legs(w-.158,d-.171,h-.035,body,.029 if w<1 else .039)
	plank(Vector3(0,h-.09,0),Vector3(w-.123,.092,d-.142),body)
	plank(U*(h-.067),Vector3(w-.081,.018,d-.083),CEDAR)
	cushion(U*(h-.029),Vector3(w-.025,.058,d-.024),.024,HAZEL)
	for k in (2 if w<1 else 4):
		var length := (d-.069)/(2. if w<1 else 4.)
		plank(Vector3(0,h-.001,-(d-.069)*.5+(k+.5)*length),Vector3(w-.06,.003,length-.003),ASPEN.darkened(.046*(k%2)))
	if id in ["coffee_table","side_table"]:
		plank(U*.119,Vector3(w-.184,.027,d-.169),body)
		if id=="coffee_table":
			for i in 3:
				plank(Vector3(-.34,.155+i*.045,.128),Vector3(.22,.04,.31),[SAGE,PEACH,POND][i],Basis(U,.217*i))
	if id in ["desk","side_table"]:
		var drawer := Vector3(.34 if id=="desk" else 0.,h-.13,d*.5-.075)
		plank(drawer,Vector3(w*.57,.127,.09),body.lightened(.083))
		plank(drawer+Z*.046,Vector3(w*.49,.089,.009),body)
		sphere(drawer+Z*.06,Vector3.ONE*.022,BRASS,9)

func bed(w: float,d: float):
	var enamel := Color("fff9e9")
	legs(w-.172,d-.185,.453,enamel,.043)
	for side: float in [-1.,1.]:
		var high := .921 if side<0 else .494
		var at := Z*side*(d*.5-.092)
		var width := w*.5-.089
		pipe(at+Vector3(-width,.301,0),at+Vector3(width,.301,0),.037,enamel,12)
		for x: float in [-1.,1.]:
			var finial := at+X*x*width
			taper(finial,finial+U*high,.043,.034,10,enamel)
			taper(finial+U*(high-.099),finial+U*(high-.048),.046,.046,10,BRASS)
			sphere(finial+U*high,Vector3.ONE*.053,BRASS,12)
		var start := at+Vector3(-width,high-.086,0)
		for i in range(1,19):
			var t := float(i)/18.
			var top := at+Vector3((t*2.-1.)*width,high-.086+.236*sin(t*PI),0)
			pipe(start,top,.031,enamel,10)
			if i%2==1:
				pipe(top,Vector3(top.x,.324,top.z),.017,enamel,8)
				sphere(top-U*.046,Vector3.ONE*.025,BRASS,8)
			start=top
	cushion(U*.399,Vector3(w-.163,.277,d-.245),.093,LINEN)
	cushion(Vector3(0,.545,.27),Vector3(w-.089,.104,d-.779),.048,POND)
	# Pieced quilt. Twelve patchwork stars, a folded cuff and a bound edge.
	for row in 3:
		for col in 4:
			var center:=Vector3((col-1.5)*.443,.598,(row-1)*.484+.319)
			var even := (row+col)%2==0
			plank(center,Vector3(.44,.005,.479),LINEN if even else IVY)
			plank(center+U*.003,Vector3(.221,.005,.221),PEACH if even else SAGE,Basis(U,PI*.25))
			plank(center+U*.005,Vector3(.148,.006,.148),TOPAZ if even else LINEN)
			for a in 4:
				var mat := Basis(U,a*PI*.5)
				plank(center+mat*Vector3(.114,.006,.114),Vector3(.061,.004,.061),POND if even else PEACH,mat)
	cushion(Vector3(0,.607,-.459),Vector3(w-.112,.091,.271),.043,LINEN)
	for x: float in [-1.,1.]:
		cushion(Vector3(x*.438,.673,-.838),Vector3(.839,.232,.478),.114,Color("fff1d8"),Basis(X,.235))

func woven(id: String,w: float,d: float):
	if id in ["round_rug","rag_rug"]:
		var bands := [PEACH,LINEN,TOPAZ,CHERRY,LINEN,IVY,SAGE,POND,LINEN,TOPAZ,PEACH]
		for k in bands.size():
			var r := (w*.5-.018)*(1.-k*.084)
			var y := .008+k*.0011
			var col: Color = bands[k]
			var center := U*y
			var dims := Vector3(r,0,r*d/w)
			for i in 48:
				var u := X.rotated(U,TAU*i/48.)*dims
				var v := X.rotated(U,TAU*(i+1)/48.)*dims
				tone(col)
				for point in [center,center+v,center+u]: vertex(point,U)
				var stripe:Color = col.darkened(.16) if (k+i)%2==0 else col.lightened(.1)
				tone(stripe)
				quad(center+u,center+u*.957,center+v*.957,center+v,U)
				if k==0: quad(center+u,center+v,v,u,(u+v).normalized())
		return
	var across := 1 if id=="runner" else 3
	for j in 4:
		var inner := .031+j*.049
		plank(U*(.006+.002*j),Vector3(w-inner*2.,.01,d-inner*2.),[PEACH,LINEN,TOPAZ,IVY][j])
	for i in across:
		for k in 3:
			var center := Vector3((i-(across-1)*.5)*(w-.43)/across,.018,(k-1)*(d-.41)/3.)
			var r := minf((d-.406)/3.,(w-.4)/across)*.601
			plank(center,Vector3(r,.002,r),PEACH,Basis(U,PI*.25))
			plank(center+U*.002,Vector3(r*.62,.002,r*.62),LINEN,Basis(U,PI*.25))
			plank(center+U*.003,Vector3(r*.297,.002,r*.297),POND)
	for side: float in [-1.,1.]:
		for k in int(w*18.):
			plank(Vector3(-w*.5+.035+k/18.,.005,side*(d*.5-.027)),Vector3(.029,.008,.087),LINEN)

# Each leaflet has a folded midrib and tapers from the stem to a drooping tip.
func greenery(id: String,w: float,h: float):
	var size := w*.28
	var pot_h := minf(h*.41,w*.536)
	taper(U*.005,U*pot_h,size*.689,size,14,CHERRY)
	taper(U*pot_h*.808,U*pot_h*.924,size*1.056,size*1.086,14,LINEN)
	taper(U*pot_h*.922,U*pot_h,size*1.089,size*1.096,14,HAZEL)
	disk(U*(pot_h+.005),size*.891,CEDAR,14)
	var tall := id in ["fiddle_fig","monstera"]
	var upright := id=="snake_plant"
	var count := 21 if id=="fern" else 14
	var root_y := pot_h-.013
	if tall: taper(U*root_y,U*h*.918,w*.021,w*.01,7,CHERRY)
	for i in count:
		var t := float(i)/count
		var dir := X.rotated(U,2.399*i+.45)
		var sideways := dir.cross(U)
		var from := U*(lerpf(root_y,h*.741,t) if tall else root_y)
		var reach := w*(.424 if tall else .467)*(.97-.44*t)*(.54 if upright else 1.)
		var rise_y := (h-from.y)*(.461+.601*t)
		if tall: rise_y=(h-from.y)*(.339+.626*t)
		var stem := from+dir*reach*.256+U*rise_y*.164
		pipe(from,stem,.009,FIR,5)
		var tip := from+dir*reach+U*rise_y
		var half := w*(.127 if tall else .067)
		var leaf:Color = [FIR,SAGE,LEAVES[1],LEAVES[2]][i%4]
		var bend := minf(h*.142,reach*.698)
		var prev := stem
		var edge := stem
		var edge2 := stem
		for k in range(1,8):
			var f := k/7.
			var bell := sin(f*PI)
			var curve := stem.lerp(tip,f)+U*bell*bend
			var ridge := (curve-prev).normalized().cross(sideways)
			var spread := bell*half*(1.-.23*(k%2) if id=="monstera" else 1.)
			var a := curve+sideways*spread-U*bell*.024
			var b := curve-sideways*spread-U*bell*.024
			tone(leaf)
			quad(prev,curve,a,edge,ridge+.13*sideways)
			tone(leaf.lightened(.088))
			quad(prev,edge2,b,curve,ridge-.13*sideways)
			if id=="fern" and k<7:
				for sign_x: float in [-1.,1.]:
					var point := curve+sideways*sign_x*half*1.063+dir*.02
					var normal := (ridge+sideways*sign_x*.218).normalized()
					tone(leaf.lightened(.037))
					for c in [prev,point,curve]: vertex(c,normal)
			prev=curve
			edge=a
			edge2=b

func cabinet(id: String,w: float,d: float,h: float):
	var paint := SEA if id=="dresser" else (FIR if id=="hutch" else CHERRY)
	legs(w-.146,d-.14,.19,CEDAR,.033)
	plank(Vector3(0,(h+.14)*.5,-d*.5+.06),Vector3(w-.11,h-.18,.029),paint.darkened(.42))
	for x: float in [-1.,1.]:
		plank(Vector3(x*(w*.5-.067),(h+.134)*.5,0),Vector3(.07,h-.165,d-.064),paint)
		plank(Vector3(x*(w*.5-.067),(h+.134)*.5,d*.5-.032),Vector3(.048,h-.195,.013),paint.lightened(.094))
	for k in [0.,h-.185]:
		plank(U*(k+.154),Vector3(w-.03,.061,d-.019),paint)
	plank(U*(h-.071),Vector3(w-.064,.023,d-.036),ASPEN)
	var height := .86 if id=="hutch" else h
	var cases := 5 if id=="bookshelf" else (2 if id=="record_console" else 3)
	var gap := (height-.22)/cases
	for j in cases:
		var y := .182+j*gap
		if id in ["dresser","hutch"]:
			for side: float in [-1.,1.]:
				var c := Vector3(side*(w-.202)*.248,y+gap*.5,.142)
				plank(c,Vector3((w-.226)*.5,gap-.019,.135),paint.lightened(.096))
				plank(c+Z*.069,Vector3((w-.328)*.5,gap-.07,.021),paint)
				sphere(c+Z*.092,Vector3.ONE*.024,BRASS,10)
		else:
			plank(U*y,Vector3(w-.125,.035,d-.086),paint)
			var x := -w*.5+.11
			var max_x := (w*.5-.168) if id=="bookshelf" else (w*.5-.561)
			while x<max_x:
				var spine := rng.randf_range(.03,.072)
				var book_h := rng.randf_range(.582,.855)*gap
				if id=="record_console": spine=.021
				var c := Vector3(x+spine*.5,y+.019+book_h*.5,.02+rng.randf_range(-.014,.024))
				var col:Color = [PEACH,CHERRY,POND,IVY,LINEN,TOPAZ,HAZEL,SEA][rng.randi()%8]
				plank(c,Vector3(spine-.003,book_h,.272),col)
				if id=="bookshelf":
					plank(c+U*(book_h*.5)+Z*.015,Vector3(spine*.76,.003,.215),LINEN)
					plank(c+Z*.138-U*book_h*.277,Vector3(spine*.8,.012,.006),TOPAZ)
					plank(c+Z*.138+U*book_h*.243,Vector3(spine*.5,.031,.006),LINEN)
				x+=spine
	if id=="hutch":
		for j in 3:
			var y := height+j*.321
			plank(U*y,Vector3(w-.141,.036,.425),ASPEN)
			for k in 5:
				var center := Vector3((k-2)*.252,y+.143,-.073)
				pipe(center-Z*.042,center+Z*.01,.113,LINEN,18)
				pipe(center,center+Z*.022,.084,SEA,18)
				pipe(center,center+Z*.026,.071,LINEN,18)
	elif id=="record_console":
		# Flush platter and tone arm. Leave the upper surface at its catalog height.
		var hub := Vector3(-.284,h+.003,.0)
		taper(hub,hub+U*.011,.202,.202,24,INK)
		taper(hub+U*.011,hub+U*.014,.072,.072,20,PEACH)
		pipe(hub,hub+U*.027,.014,BRASS)
		var pivot := hub+Vector3(.266,.021,-.138)
		pipe(pivot-U*.023,pivot,.045,BRASS)
		var point := pivot+Vector3(-.148,.017,.166)
		pipe(pivot,point,.011,BRASS)
		plank(point,Vector3(.038,.044,.058),INK,Basis(U,-.61))
		var pos := Vector3(w*.5-.307,h*.566,.146)
		plank(pos,Vector3(.363,.354,.137),INK)
		for k in 10: plank(pos+Vector3((k-4.5)*.034,0,.078),Vector3(.017,.332,.017),ASPEN)
		pipe(pos,pos+Z*.097,.049,BRASS,12)
