extends "res://../tools/bake_greenville_theatre.gd"
## Falls Cottage at 615 South Main. Footprint, eaves, roof ridge and deck
## registered against dt_m0113_p0098 and the 2025 county orthophoto.
## City FallsCottage.jpg shows the park side. The Garden Club's street
## portrait informs the stucco, radial brick lintels and window boxes.
## godot --headless --path game -s ../tools/bake_falls_cottage.gd -- --write
const SITE = preload("res://world/falls_cottage.gd")
const PLASTER := Color("f3dfa9")
const FRAME := Color("fff1d4")
const SHUTTER := Color("24414a")
const CLAY := Color("c67854")
const SLATE := Color("46565d")
const METAL := Color("243635")
const LIME := Color("b9a384")
const DIRT := Color("684131")
const BLADE := [Color("346133"),Color("517d38"),Color("70a149"),Color("97b74b")]
const FLOWER := [Color("ff6463"),Color("fff6c7"),Color("ffab44"),Color("da628a"),Color("bc83de")]
const TITLE := Rect2(5,12,1014,216)
const COFFEE := Rect2(6,268,1012,221)
var contact := PackedVector3Array()

func _initialize():
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024"><rect width="1024" height="1024" fill="#143c37"/>'
	svg += '<path stroke="#e9b365" stroke-width="5" fill="none" d="M22 28H1002V212H22ZM22 285H1002V472H22Z"/>'
	svg += lettering("Falls Cottage",512,156,865,101,"fff1cf",680,2.,true)
	svg += lettering("COFFEE  &  PASTRIES",512,415,896,77,"ffdc9a",710,18.)
	svg += '</svg>'
	var paper := Image.new()
	if paper.load_svg_from_string(svg)!=OK or not valid:
		quit(1)
		return
	paper.convert(Image.FORMAT_RGB8)
	paper.generate_mipmaps()
	var atlas := PortableCompressedTexture2D.new()
	atlas.keep_compressed_buffer = true
	atlas.create_from_image(paper,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	atlas.resource_scene_unique_id = "Sign"
	var resources := {}
	for distant: bool in [false,true]:
		far = distant
		rng.seed = 615
		material = ShaderMaterial.new()
		material.shader = load(SITE.MESH+".gdshader")
		material.resource_scene_unique_id = "Cottage"
		if not far: material.set_shader_parameter("signs",atlas)
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_uv2(Vector2.ZERO)
		xf = Transform3D.IDENTITY
		shell()
		walks()
		joinery()
		tea()
		planting()
		surface.index()
		var mesh := surface.commit()
		mesh.resource_scene_unique_id = "FallsCottage"
		mesh.surface_set_material(0,material)
		var id := "_far" if far else ""
		resources[id] = mesh
		var tris := mesh.surface_get_array_index_len(0)/3
		print("COTTAGE ",id," ",tris," triangles, ",mesh.surface_get_array_len(0)," vertices")
		valid = valid and material.shader!=null and tris>0 and tris<(3000 if far else 48000) and mesh.surface_get_array_len(0)<65536
	var solid := ConcavePolygonShape3D.new()
	solid.resource_scene_unique_id = "CourtsAndHouse"
	solid.backface_collision = true
	solid.set_faces(contact)
	resources["_solid"] = solid
	print("COTTAGE contact ",contact.size()/3)
	if valid and "--write" in OS.get_cmdline_user_args():
		for id in resources:
			var path := ProjectSettings.globalize_path(SITE.MESH+id+".res")
			var tmp := path.get_basename()+"-%d.res"%OS.get_process_id()
			if ResourceSaver.save(resources[id],tmp,ResourceSaver.FLAG_COMPRESS)!=OK or DirAccess.rename_absolute(tmp,path)!=OK:
				valid=false
				break
	quit(0 if valid else 1)

func block(p: Vector3,size: Vector3,rot:=Basis.IDENTITY):
	if far: return
	for i in cubes[Mesh.ARRAY_INDEX]:
		contact.append(p+rot*(cubes[Mesh.ARRAY_VERTEX][i]*size))

func slab(p: Vector3,size: Vector3,tint: Color,finish:=0.,rot:=Basis.IDENTITY):
	plank(p,size,tint,rot,0.,finish)
	block(p,size,rot)

func shell():
	slab(Vector3(0,11.22,0),Vector3(11.8,8.52,5.76),PLASTER)
	slab(Vector3(0,9.785,4.405),Vector3(10.82,5.37,3.07),CLAY,BOND)
	box(0,14.01,2.883,11.78,2.93,.024,CLAY,BOND)
	for side: float in [-1.,1.]:
		var rot := Basis(X,side*.431)
		var top := Vector3(0,16.056,side*1.639)
		slab(top,Vector3(12.49,.168,3.67),SLATE,ROOFING,rot)
		box(0,15.214,side*3.262,12.56,.18,.095,FRAME)
		tone(PLASTER)
		var a:=Vector3(side*5.9,15.47,2.88*side)
		var b:=Vector3(side*5.9,15.47,-2.88*side)
		var c:=Vector3(side*5.9,16.81,0.)
		for v: Vector3 in [b,a,c]: vertex(v,X*side)
		# Brick chimney stacks with a projecting cap.
		var xx:=side*3.61
		box(xx,16.715,.63,.666,1.71,.703,CLAY,BOND)
		box(xx,17.48,.63,.82,.135,.84,SHADE)
		box(xx,17.578,.63,.74,.082,.79,SLATE)
		if not far:
			for i in 2:
				plank(top+rot*(U*.005+X*(6.213*[-1.,1.][i])),Vector3(.112,.208,3.72),FRAME,rot)
			for i in 18:
				box((i-8.5)*.669,15.226,side*3.032,.096,.172,.322,FRAME)
			for j in [-1.,1.]:
				pipe(Vector3(5.761*side,8.28,j*2.966),Vector3(5.761*side,15.23,j*2.966),.059,PATINA)
	pipe(X*-6.26+U*16.84,X*6.26+U*16.84,.09,SLATE,8)
	slab(Vector3(0,12.54,4.49),Vector3(11.21,.28,3.26),FRAME)
	box(0,12.342,6.014,11.13,.102,.164,SHADE)
	box(0,12.678,4.48,11.12,.02,3.158,LIME,TERRAZZO)
	box(0,8.416,6.0,10.88,.362,.17,SHADE,TERRAZZO)
	if far:return
	for x in [-5.18,-4.3,-3.42,-2.55,-1.68,-.81,.06,.93,1.8,2.67,3.54,4.41,5.2]:
		box(x,12.212,6.055,.116,.174,.19,FRAME)

func sash(x: float,base: float,h: float,door:=false,shutters:=true):
	var w:=1.13 if door else 1.03
	var y:=base+h*.5
	box(x,y,.044,w+.177,h+.16,.10,FRAME)
	panel(Vector3(x,y,.102),w,h,GLASS,PANE,.63+.21*sin(3.*x+y))
	if door:
		box(x,y-.214,.126,w-.033,h-.421,.09,IVY)
	if far:
		if shutters:
			for s in [-1.,1.]: panel(Vector3(x+s*.824,y,.072),.419,h,SHUTTER)
		return
	# A fan of individual header bricks above each opening.
	for i in range(-6,7):
		var v:=Vector3.UP.rotated(Z,-i*.054)
		var p:=Vector3(x,base+h-1.758,.075)+v*1.956
		plank(p,Vector3(.099,.245,.159),[CLAY,MASONRY,Color("ab5038")][(i+6)%3],Basis(Z,-i*.054))
	box(x,base+h+.023,.097,w+.12,.097,.102,FRAME)
	box(x,base-.045,.119,w+.31,.137,.311,LIMESTONE)
	for side: float in [-1.,1.]:
		box(x+side*w*.166,y,.119,.032,h,.035,FRAME)
		if shutters:
			var ax:=x+side*(w*.5+.318)
			box(ax,y,.082,.441,h+.081,.11,SHUTTER,FLUTE)
			for z in [-.19,.19]:
				box(ax+z,y,.141,.042,h+.086,.033,SHUTTER)
			for j in [-.48,0.,.48]:
				box(ax,y+j*h,.146,.43,.072,.044,SHUTTER)
	for j in range(1,4):
		box(x,base+h*j/4.,.127,w,.065 if j==2 else .035,.04,FRAME)
	if door:
		for xx in [-.222,.222]:
			for yy in [.513,1.421]:
				box(x+xx,base+yy,.177,.368,.708,.051,Color("386456"))
				box(x+xx,base+yy,.211,.304,.617,.023,IVY)
		sphere(Vector3(x+.438,base+1.005,.247),Vector3.ONE*.066,GOLD)
		for s in [-1.,1.]: wall_lamp(Vector3(x+s*1.072,base+1.98,.231))

func joinery():
	xf = Transform3D(Basis(U,PI),Vector3(0,0,-2.88))
	for x in [-3.58,0.,3.58]:
		sash(x,13.234,1.327)
		if not far: flower_box(Vector3(x,13.15,.28))
		if x==0.: sash(x,9.42,2.543,true,false)
		else:
			sash(x,10.064,1.906)
			if not far: flower_box(Vector3(x,9.985,.28))
	if not far:
		box(0,12.665,.175,2.89,.609,.143,BRASS)
		print_face(Vector3(0,12.665,.251),2.84,.573,TITLE,.705)
		box(-1.36,10.68,.072,.466,.256,.065,BRASS)
		for i in 5: box(-1.36,10.624+i*.031,.108,.356,.011,.01,UMBER)
	for side: float in [-1.,1.]:
		xf = Transform3D(Basis(U,side*PI*.5),X*(5.9*side))
		sash(0.,12.97,1.685)
		sash(0.,9.931,1.89)
		xf = Transform3D(Basis(U,side*PI*.5),Vector3(5.41*side,0,4.4))
		sash(0.,9.332,1.816,false,false)
	xf = Transform3D(Basis.IDENTITY,Z*5.94)
	sash(0.,8.25,2.796,true,false)
	for s in [-1.,1.]:
		sash(3.33*s,9.039,1.981)
		if not far: flower_box(Vector3(3.33*s,8.942,.266))
	xf = Transform3D(Basis.IDENTITY,Z*2.88)
	for s in [-1.,1.]: sash(3.4*s,13.036,1.74,false,false)
	sash(0.,12.69,2.225,true,false)
	xf = Transform3D.IDENTITY

func fence(a: Vector3,b: Vector3,h:=1.):
	var length := a.distance_to(b)
	var middle := a.lerp(b,.5)
	var axis := Basis.looking_at((a-b).normalized(),U)
	block(middle+U*h*.5,Vector3(.072,h,length),axis)
	rail(a+U*h,b+U*h,.059,.065,METAL)
	if far: return
	rail(a+U*.135,b+U*.135,.043,.043,METAL)
	var n:=ceili(length/.181)
	for i in n+1:
		var pt:=a.lerp(b,float(i)/n)
		var post:=i%7==0 or i==n
		pipe(pt+U*(0. if post else .135),pt+U*(h+.046 if post else h),.037 if post else .017,METAL,4)
		if post: sphere(pt+U*(h+.053),Vector3.ONE*.052,BRASS,5)

func ramp(a: Vector3,b: Vector3,width: float,tint: Color,finish: float):
	var axis:=Basis.looking_at((a-b).normalized(),U)
	slab(a.lerp(b,.5)-axis.y*.48,Vector3(width,.96,a.distance_to(b)),tint,finish,axis)

func walks():
	# Entry brick court and the short connector to the sidewalk.
	slab(Vector3(0,9.01,-5.51),Vector3(15.78,.8,5.34),CLAY,BOND)
	ramp(Vector3(0,9.41,-8.18),Vector3(0,9.915,-14.53),3.03,CLAY,BOND)
	ramp(Vector3(6.849,9.41,-2.84),Vector3(6.849,8.24,6.05),1.89,LIME,TERRAZZO)
	# The garden has a shallow bowed overlook, matching the lawn photograph.
	slab(Vector3(0,7.658,8.16),Vector3(10.76,1.164,4.59),LIME,TERRAZZO)
	ramp(Vector3(5.38,8.24,8.07),Vector3(8.6,7.94,8.07),2.12,LIME,TERRAZZO)
	slab(Vector3(6.59,7.76,6.49),Vector3(2.42,.96,1.05),LIME,TERRAZZO)
	for k in 8:
		var x:float=(k-3.5)*1.345
		var depth:=.41+.52*cos(x*.297)
		box(x,8.012,10.451+depth*.5,1.345,.454,depth,LIME,TERRAZZO)
		block(Vector3(x,8.01,10.45+depth*.5),Vector3(1.345,.456,depth))
		var a:=Vector3(x-.6725,8.242,10.673+.52*cos((x-.6725)*.297))
		var b:=Vector3(x+.6725,8.242,10.673+.52*cos((x+.6725)*.297))
		rail(a-U*.786,b-U*.786,.556,1.69,LIME)
		rail(a+U*.064,b+U*.064,.61,.123,STONE)
		if not far:
			for row in 5:
				var n:=2 if row%2 else 3
				for i in n:
					var p:=a.lerp(b,float(i)/n)+Z*.179-U*(.077+row*.22)
					var q:=a.lerp(b,float(i+1)/n)+Z*.179-U*(.077+row*.22)
					rail(p,q,.245,.208,LIME.lightened(rng.randf_range(-.142,.24)))
		fence(a,b,.95)
	fence(Vector3(-5.26,8.24,5.96),Vector3(-5.26,8.24,10.67))
	fence(Vector3(5.26,8.24,9.18),Vector3(5.26,8.24,10.67))
	fence(Vector3(-7.62,12.68,6.02),Vector3(5.48,12.68,6.02))
	fence(Vector3(5.48,12.68,6.02),Vector3(5.48,12.68,2.89))
	slab(Vector3(-6.585,12.53,4.806),Vector3(2.,.3,2.55),SLATE)
	fence(Vector3(-7.54,12.68,3.531),Vector3(-7.54,12.68,6.02))
	fence(Vector3(-5.735,12.68,3.531),Vector3(-5.735,12.68,2.868))
	# The slim iron outside stair has a smooth collision run under its treads.
	var a:=Vector3(-6.772,9.41,-2.84)
	var b:=Vector3(-6.772,12.68,3.531)
	var axis:=Basis.looking_at((a-b).normalized(),U)
	block((a+b)*.5-axis.y*.059,Vector3(1.608,.253,a.distance_to(b)),axis)
	if not far:
		for i in 20:
			var p:=a.lerp(b,(i+.5)/20.)
			plank(p,Vector3(1.61,.17,.321),PATINA)
			plank(p-Z*.143+U*.078,Vector3(1.641,.035,.05),HONEY)
	for side: float in [-1.,1.]:
		var d:=X*.786*side
		rail(a+d,b+d,.089,.21,METAL)
		fence(a+d,b+d)
		pipe(b+d-U*4.795,b+d,.081,METAL)
		if not far:
			for i in 2:
				var t:=Vector3(3.24*side,9.41,-4.594-i*1.905)
				bench(t)
	if far: return
	box(0,8.831,11.273,3.31,.711,.101,BRASS)
	print_face(Vector3(0,8.831,11.329),3.24,.646,TITLE,.86)
	xf = Transform3D(Basis(U,PI-.19),Vector3(-2.67,9.41,-8.706))
	for side in [-1.,1.]:
		box(.976*side,.772,0.,.119,1.993,.119,IVY)
		sphere(Vector3(.976*side,1.812,0),Vector3.ONE*.106,BRASS)
	box(0,1.16,0,2.,.917,.178,IVY)
	print_face(Vector3(0,1.365,.1),1.96,.419,TITLE,.89)
	print_face(Vector3(0,.949,.101),1.92,.411,COFFEE,.86)
	xf = Transform3D.IDENTITY

func bench(p: Vector3):
	var s:=signf(p.x)
	for k in 4:
		plank(p+U*.461+X*(k-1.5)*.105,Vector3(.093,.058,1.68),FRAME)
	for k in 11:
		plank(p+Vector3(.217*s,.725,(k-5)*.145),Vector3(.059,.462,.079),FRAME)
	plank(p+Vector3(.217*s,.978,0),Vector3(.085,.096,1.75),FRAME)
	for z in [-.725,.725]:
		for x in [-.177,.177]:
			plank(p+Vector3(x,.279,z),Vector3(.07,.557,.07),FRAME)
		plank(p+Vector3(0,.574,z),Vector3(.48,.062,.084),FRAME)

func tea():
	for t: Vector3 in SITE.TABLES:
		var upstairs:=t.y>10.
		if upstairs: parasol(t)
		if far: continue
		block(t+U*.39,Vector3(.771,.78,.771))
		rise(t,[[0.,.31],[.06,.25,METAL],[.12,.073,METAL],[.719,.042,METAL],[.768,.467,METAL],[.793,.468,BRASS]],12)
		disk(t+U*.793,.467,CHERRY,16)
		for side: float in [-1.,1.]:
			var at:=t+X*SITE.CHAIR*side
			plank(at+U*.477,Vector3(.446,.07,.503),IVY)
			for z in [-.21,.21]:
				var edge:Vector3=at+Z*z
				pipe(edge-X*.219*side,edge+U*.963+X*.256*side,.023,METAL,5)
				pipe(edge+X*.218*side,edge+U*.46-X*.205*side,.024,METAL,5)
			plank(at+U*.943+X*.245*side,Vector3(.054,.071,.471),METAL)
			for x in [-1.,1.]:
				pipe(at+Vector3(.165*side,.527,x*.182),at+Vector3(.25*side,.939,-x*.182),.014,BRASS,4)
			var mug:=t+Vector3(.26*side,.795,.131*side)
			rise(mug,[[0.,.107],[.019,.109,CREAM],[.028,.061,CREAM],[.151,.084,CREAM],[.16,.083,GOLD]],9)
			disk(mug+U*.161,.072,CEDAR,9)
			for k in 6:
				var start:=mug+X*.073*side+U*.089
				pipe(start+U.rotated(Z,side*PI*k/6.)*.043,start+U.rotated(Z,side*PI*(k+1)/6.)*.043,.012,FRAME,4)
		if not upstairs:
			rise(t+U*.793,[[0.,.068],[.159,.099,SEA],[.211,.043,IVY]],8)
			bouquet(t+U*1.075,.147,3)

func parasol(t: Vector3):
	pipe(t,t+U*2.969,.037,METAL)
	var summit:=t+U*2.943
	for i in 8:
		var a:=X.rotated(U,i*TAU/8.)
		var b:=X.rotated(U,(i+1)*TAU/8.)
		var l:=t+U*2.349+a*1.414
		var r:=t+U*2.349+b*1.414
		var n:=(l-summit).cross(r-summit).normalized()
		tone(CREAM if i%2 else Color("f3c992"))
		for p: Vector3 in [summit,r,l]: vertex(p,n)
		tone(Color("e0ac70"),.028)
		for p: Vector3 in [summit,l,r]: vertex(p,-n)
		if far: continue
		pipe(l-U*.012,summit,.019,CEDAR,4)
		pipe(t+U*2.2,l.lerp(summit,.519),.014,METAL,4)
		pipe(l,r,.019,BRASS,4)
		for j in 5:
			var p:=l.lerp(r,j/5.)
			var q:=l.lerp(r,(j+1)/5.)
			var d:=p-U*(.071+.072*sin(PI*j/5.))
			var e:=q-U*(.071+.072*sin(PI*(j+1)/5.))
			tone(CREAM)
			quad(p,q,e,d,a+b)
			tone(HONEY)
			quad(q,p,d,e,-a-b)
	sphere(summit,Vector3(.091,.105,.091),BRASS)

func flower_box(p: Vector3):
	plank(p,Vector3(1.23,.209,.367),IVY)
	plank(p+U*.074,Vector3(1.279,.059,.416),BRASS)
	for i in 5:
		var c:=p+X*(i-2)*.242+U*.169
		bouquet(c,.171,i%3)
		for j in 3:
			sphere(c+Z*.216-U*(.06+.107*j)+X*.026*sin(j+i),Vector3(.088,.119,.07),BLADE[(i+j)%4],4)

func bouquet(p: Vector3,r: float,variant: int):
	sphere(p,Vector3(r,r*.861,r),BLADE[variant%4],6)
	if far:return
	for k in 4:
		var dir:=Z.rotated(U,k*2.4+variant)
		var q:=p+(dir*.77+U*rng.randf_range(.41,.859))*r
		sphere(q,Vector3(.31,.263,.332)*r,FLOWER[(variant+k%2)%5],5)
		disk(q+U*.245*r,.125*r,GOLD,5)

func planting():
	for side: float in [-1.,1.]:
		var mid:=Vector3(side*4.608,9.224,-9.308)
		box(mid.x,9.183,mid.z,5.88,.554,2.202,DIRT)
		if not far:
			for j in [-1.,1.]:
				box(mid.x,9.392,mid.z+j*1.113,5.97,.29,.124,LIME,TERRAZZO)
				box(mid.x+j*2.909,9.392,mid.z,.115,.29,2.28,LIME,TERRAZZO)
		for k in 9:
			var at:=mid+X*(k-4)*.61
			bouquet(at+U*.429+Z*.305,.531,(k+1)%3)
			bouquet(at+U*.396-Z*.568,.37,k%5)
		for j in range(1,7):
			bouquet(Vector3(side*5.127,9.38,-3.455-j*.62),.514,j%4)
		for k in 5:
			var x:float=side*(1.97+k*.693)
			bouquet(Vector3(x,8.347,10.863-.156*absf(x)),.384,k%5)
		if far: continue
		for c: Vector3 in [Vector3(side*1.615,9.41,-3.66),Vector3(side*1.697,8.24,6.543),Vector3(side*5.047,12.69,5.61)]:
			rise(c,[[0.,.201],[.09,.234,CEDAR],[.474,.322,CLAY],[.506,.357,BRICK],[.579,.351,CLAY]],10)
			bouquet(c+U*.667,.382,2 if side>0 else 0)

# Rounded boxwood, flowers and finials. Both caps face outward so the
# ground-level and balcony views can share a backface-culled material.
func sphere(at: Vector3,size: Vector3,col: Color,n:=6):
	tone(col)
	var h:=U*(0. if far else .42)
	for i in n:
		var a:=X.rotated(U,-TAU*i/n)*.912
		var b:=X.rotated(U,-TAU*(i+1)/n)*.912
		if not far:
			for d: Vector3 in [a+h,a-h,b-h,a+h,b-h,b+h]:
				vertex(at+d*size,d/size)
		for d: Vector3 in [a+h,b+h,U,b-h,a-h,-U]:
			vertex(at+d*size,d/size)
