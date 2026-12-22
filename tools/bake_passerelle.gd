extends "res://../tools/bake_greenville_theatre.gd"
## Passerelle, beside the west end of Liberty Bridge. The county ortho and
## mapped footprint set out the two terraces. The bistro's exterior photos
## inform the fieldstone, sail, ironwork, glazing and five canopy posts.
## Lettering uses the bundled typefaces. All illustrations are drawn here.
## godot --headless --path game -s ../tools/bake_passerelle.gd -- --write
const SITE = preload("res://world/passerelle.gd")
const FIELD := 2.
const FLAGS := 3.
const FIRED := 4.
const CLOTH := 7.
const GRAIN := 8.
const BOULDER := Color("b89a78")
const FOSSIL := Color("d2b496")
const PAVERS := Color("c6b59b")
const WINE := Color("552b2b")
const MAHOGANY := Color("793f33")
const EBONY := Color("30272a")
const IRONWORK := Color("2a3536")
const SILK := Color("ffefd1")
const POPPY := Color("de2f39")
const CARMINE := Color("bc1f34")
const BERRY := Color("9f2332")
const BLUSH := Color("ffd492")
const CREST := Rect2(5,5,1014,125)
const OVAL := Rect2(9,150,487,487)
const CARTE := Rect2(514,149,500,713)
const EASEL := Rect2(11,654,483,358)
const WELCOME := Rect2(518,883,496,128)
const POSTS := [-6.57,-2.36,.89,4.14,6.64]
const PIERS := [-4.,-.75,2.5]
var contact := PackedVector3Array()

func _initialize():
	var paper := art()
	if not valid:
		quit(1)
		return
	var products := {}
	for distant: bool in [false,true]:
		far = distant
		rng.seed = 6016
		xf = Transform3D.IDENTITY
		material = ShaderMaterial.new()
		material.resource_scene_unique_id = "Bistro"
		material.shader = load(SITE.MESH+".gdshader")
		if far: paper.resize(256,256,Image.INTERPOLATE_LANCZOS)
		paper.generate_mipmaps()
		var atlas := PortableCompressedTexture2D.new()
		atlas.keep_compressed_buffer = true
		atlas.create_from_image(paper,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
		atlas.resource_scene_unique_id = "Menus"
		material.set_shader_parameter("signs",atlas)
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_uv2(Vector2.ZERO)
		terraces()
		building()
		shopfront()
		canopy()
		sail()
		furnish()
		surface.index()
		var mesh := surface.commit()
		mesh.resource_scene_unique_id = "Passerelle"
		mesh.surface_set_material(0,material)
		var count := mesh.surface_get_array_index_len(0)/3
		var vertices := mesh.surface_get_array_len(0)
		var key := "_far" if far else ""
		print("PASSERELLE ",key," faces ",count," vertices ",vertices," ",mesh.get_aabb())
		valid = valid and count>0 and count<(3400 if far else 46000) and vertices<65536 and material.shader!=null
		products[key] = mesh
	var shell := ConcavePolygonShape3D.new()
	shell.resource_scene_unique_id = "Terrace"
	shell.set_faces(contact)
	print("PASSERELLE shell faces ",contact.size()/3)
	products["_solid"] = shell
	if valid and "--write" in OS.get_cmdline_user_args():
		for key in products:
			var path := ProjectSettings.globalize_path(SITE.MESH+key+".res")
			var tmp := path.get_base_dir().path_join(".passerelle-%d.res" % OS.get_process_id())
			if ResourceSaver.save(products[key],tmp,ResourceSaver.FLAG_COMPRESS)!=OK or DirAccess.rename_absolute(tmp,path)!=OK:
				valid = false
				break
	quit(int(not valid))

func art() -> Image:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024">
	<rect width="1024" height="1024" fill="#794435"/>
	<path stroke="#ebb672" stroke-width="3" d="M0 13H1024M0 122H1024"/>
	<rect x="0" y="140" width="505" height="504" fill="#c52437"/>
	<circle cx="252" cy="394" r="229" fill="#b71c31" stroke="#ffd684" stroke-width="7"/>
	<circle cx="252" cy="394" r="216" fill="none" stroke="#e77153" stroke-width="3"/>
	<g fill="none" stroke="#ffe6a4" stroke-linecap="round">
	<path stroke-width="8" d="M102 261Q252 367 402 261M119 304H385M144 277V304M360 277V304M172 290V304M332 290V304"/>
	<path stroke-width="5" d="M177 479Q252 452 327 479M186 496Q233 521 252 489Q271 521 318 496"/></g>
	<rect x="506" y="139" width="518" height="735" fill="#ffeec9"/>
	<rect x="529" y="164" width="470" height="683" rx="6" fill="none" stroke="#b96d44" stroke-width="5"/>
	<path stroke="#ad6952" stroke-width="3" d="M559 316H970 M559 647H970"/>
	<g fill="#b53035"><path d="M745 316l19 -14 19 14-19 14Z M745 647l19 -14 19 14-19 14Z"/></g>
	<rect x="0" y="646" width="504" height="378" fill="#173834"/>
	<rect x="24" y="665" width="457" height="334" rx="9" fill="none" stroke="#a2baa0" stroke-width="3"/>
	<rect x="507" y="876" width="517" height="148" fill="#a02b2e"/>"""
	svg += lettering("PASSERELLE BISTRO",515,100,943,61,"3e2226",620,19.,true)
	svg += lettering("PASSERELLE BISTRO",511,94,943,61,"ffe29d",620,19.,true)
	svg += lettering("Passerelle",252,393,394,59,"fff1c5",645,1.,true)
	svg += lettering("BISTRO",252,446,212,32,"ffe5a9",720,26.)
	svg += lettering("Passerelle",764,248,374,49,"9b2934",630,2.,true)
	svg += lettering("BISTRO",764,285,163,22,"843e2c",750,27.)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/restaurants.json"))
	var entries: Array = data.restaurants
	for row in entries:
		if row.id != "passerelle_bistro": continue
		for i in row.menu.size():
			var item: String = row.menu[i].item.replace("Cafe","Café")
			svg += lettering(item,719,391+99*i,294. if i<2 else 211.,27.,"49302c",615,1.,true)
			svg += lettering("$"+str(int(row.menu[i].price)),923,391+99*i,61.,27.,"962b30")
			svg += '<path stroke="#b58763" stroke-width="2" stroke-dasharray="3 7" d="M566 %dH961"/>'%(414+i*99)
	svg += lettering("Bon appétit",764,745,338,39,"9b2934",580,3.,true)
	svg += lettering("FALLS PARK",764,797,228,23,"714435",700,25.)
	svg += lettering("OPEN",766,983,339,67,"fff2cf",700,25.,true)
	# A sleepy lop peeks out of a demitasse on the chalkboard.
	svg += """<g fill="#ffedcc">
		<path d="M152 831Q199 762 162 711Q130 700 121 766Q98 686 72 716Q47 759 96 820Z"/>
		<ellipse cx="127" cy="813" rx="61" ry="46"/>
		<path d="M61 843H202Q202 925 132 925Q61 925 61 843ZM44 929H221Q217 944 129 944Q45 944 44 929Z"/>
		</g>
		<path stroke="#ffedcc" stroke-width="10" fill="none" d="M191 858C242 823 250 897 179 898"/>
		<path stroke="#2a3430" stroke-width="6" fill="none" d="M88 809q9 14 20 0m38 0q9 14 20 0"/>
		<path fill="#f38b77" d="M114 819H139L127 829ZM130 884Q107 849 94 876Q88 889 130 909Q173 889 166 876Q151 849 130 884Z"/>"""
	svg += lettering("Café",353,782,168,51,"f6c46f",655,0.,true)
	svg += lettering("au lait",353,844,172,35,"fff1cf",570,0.,true)
	svg += lettering("$5",353,936,98,53,"f6c46f",710,7.,true)
	var sheet := Image.new()
	if sheet.load_svg_from_string(svg+"</svg>",2.)!=OK:
		valid = false
		return sheet
	sheet.resize(1024,1024,Image.INTERPOLATE_LANCZOS)
	sheet.convert(Image.FORMAT_RGB8)
	return sheet

func solid(p: Vector3,size: Vector3):
	if far: return
	for i in cubes[Mesh.ARRAY_INDEX]:
		contact.append(xf*(p+cubes[Mesh.ARRAY_VERTEX][i]*size))

func block(p: Vector3,size: Vector3,col: Color,kind: float):
	plank(p,size,col,Basis.IDENTITY,0.,kind)
	solid(p,size)

func deck(area: Rect2, depth: float):
	var center := Vector3(area.get_center().x,0.,area.get_center().y)-Vector3(SITE.BASE.x,0.,SITE.BASE.z)
	var size := Vector3(area.size.x,depth,area.size.y)
	block(center-U*depth*.5,size,BOULDER,FIELD)
	tone(PAVERS,0.,FLAGS)
	var a := X*size.x*.5
	var b := Z*size.z*.5
	var top := center+U*.008
	quad(top-a-b,top+a-b,top+a+b,top-a+b,U)

func railing(a: Vector3,b: Vector3, height: float, stop: bool):
	var length := a.distance_to(b)
	var n := ceili(length/1.61)
	var mid := (a+b)*.5
	if stop:
		solid(mid+U*height*.5,Vector3(absf(a.x-b.x)+.128,height,absf(a.z-b.z)+.128))
	for i in n+1:
		var at := a.lerp(b,float(i)/n)
		box(at.x,at.y+height*.5,at.z,.076,height,.076,IRONWORK)
		if not far: box(at.x,at.y+height,at.z,.113,.069,.113,BRASS)
	rail(a+U*height,b+U*height,.086,.073,IRONWORK)
	if far: return
	rail(a+U*.12,b+U*.12,.049,.053,IRONWORK)
	rail(a+U*(height-.188),b+U*(height-.188),.041,.037,IRONWORK)
	for i in n*6:
		if i%6==0: continue
		var v := a.lerp(b,float(i)/(6*n))
		pipe(v+U*.12,v+U*height,.017,IRONWORK,4)

func terraces():
	deck(SITE.PATIO,3.68)
	deck(SITE.LOOKOUT,4.48)
	# Leave 7.8 metres for the bridge walk, with the west edge fully open.
	railing(Vector3(-2.12,0.,7.094),Vector3(10.887,0.,7.094),.969,true)
	railing(Vector3(10.887,0.,7.094),Vector3(10.887,0.,-4.09),1.032,true)
	railing(Vector3(10.887,0.,-4.09),Vector3(6.44,0.,-4.09),1.032,true)
	if far: return
	for k in 21:
		box(-9.5+k,-.056,7.195,.989,.119,.176,FOSSIL)
	for k in 12:
		box(11.,-.063,6.704-k*.95,.166,.134,.94,FOSSIL)
	# Brass drainage channel and three contrasting strips at the public edge.
	for depth in [6.814,6.953,7.019]:
		box(-5.99,.013,depth,7.88,.007,.038,BRONZE,.64)
	for i in 45:
		box(-9.82+i*.174,.013,6.885,.046,.009,.116,BRASS,.64)

func building():
	# The terrace rises out of a full storey of fieldstone on the river
	# side. The sloping rear boundary runs parallel with the brick block.
	var back := [Vector3(-6.4,0.,-.97),Vector3(-6.4,0.,-18.44),
			Vector3(6.4,0.,-9.84),Vector3(6.4,0.,-.97)]
	for i in 4:
		var a: Vector3 = back[i]
		var b: Vector3 = back[(i+1)%4]
		var normal := U.cross(b-a).normalized()
		tone(BOULDER,0.,FIELD)
		var corners := [b-U*4.82,b+U*4.09,a+U*4.09,a-U*4.82]
		quad(corners[0],corners[1],corners[2],corners[3],normal)
		if not far:
			for j in [0,1,2,0,2,3]: contact.append(corners[j])
		if i==3: continue
		rail(a+U*4.089,b+U*4.089,.26,.139,FOSSIL)
		var side := Basis(U,atan2(normal.x,normal.z))
		xf = Transform3D(side,(a+b)*.5)
		var span := a.distance_to(b)
		var windows := floori(span/2.63)
		for j in windows:
			var x := ((j+.5)/windows-.5)*span
			var y := 2.61
			panel(Vector3(x,y,.012),1.56,1.7,EBONY)
			panel(Vector3(x,y,.025),1.361,1.52,GLASS,.49,.123)
			if far: continue
			for dx in [-.455,0.,.455]:
				box(x+dx,y,.066,.055,1.54,.088,WINE)
			for dy in [-.318,.292]:
				box(x,y+dy,.072,1.409,.056,.094,WINE)
			box(x,y-.922,.066,1.718,.153,.294,FOSSIL)
			box(x,y+.921,.039,1.693,.144,.179,BOULDER,FIELD)
		if not far:
			for x: float in [-span*.5+.19,span*.5-.19]:
				pipe(Vector3(x,-3.05,.103),Vector3(x,4.033,.103),.076,BRONZE)
				for y in [1.,3.74]: box(x,y,.097,.185,.072,.183,COPPER)
		xf = Transform3D.IDENTITY
	tone(PAVERS,0.,FLAGS)
	quad(back[0]+U*4.09,back[1]+U*4.09,back[2]+U*4.09,back[3]+U*4.09,U)
	if not far:
		for i in [0,1,2,0,2,3]: contact.append(back[i]+U*4.09)
	# Recessed French doors and side returns in front of the display room.
	solid(Vector3(0.,.03,-.485),Vector3(12.8,8.2,.97))
	box(0.,-2.374,-.485,12.8,4.768,.97,BOULDER,FIELD)
	box(0.,3.72,-.487,12.8,1.484,.974,BOULDER,FIELD)
	for ends in [[-6.4,-5.157],[-2.843,-1.907],[.407,1.343],[3.657,6.4]]:
		box((ends[0]+ends[1])*.5,1.487,-.482,ends[1]-ends[0],3.019,.964,BOULDER,FIELD)
	box(0.,4.486,-.15,12.96,.112,.457,FOSSIL)
	# The small brick lift tower and the iron balcony face the falls.
	xf = Transform3D(Basis(U,-.583),Vector3(7.04,0.,-7.82))
	block(Vector3(0.,3.41,0.),Vector3(3.54,15.98,3.664),Color("ad5540"),FIRED)
	box(0.,11.446,0.,3.72,.134,3.856,FOSSIL)
	box(0.,11.52,0.,3.53,.058,3.649,SLATE_COLOR)
	if not far:
		for i in 4:
			var saved := xf
			xf *= Transform3D(Basis(U,PI*.5*i),Vector3.ZERO)
			var z := 1.77 if i%2 else 1.832
			box(0.,10.969,z,z*2.+.092,.118,.166,Color("86412d"),FIRED)
			for x in [-1.476,1.476]:
				box(x,4.63,z,.227,12.48,.136,Color("a34e39"),FIRED)
			for y in [1.39,4.97,8.55]:
				panel(Vector3(0.,y,z+.012),.927,1.56,EBONY)
				panel(Vector3(0.,y,z+.021),.771,1.407,GLASS,.58,.174)
				box(0.,y,z+.044,.042,1.466,.063,IRONWORK)
				box(0.,y+.258,z+.044,.82,.051,.063,IRONWORK)
				box(0.,y-.837,z,.996,.134,.282,FOSSIL)
			xf = saved
	xf = Transform3D.IDENTITY
	block(Vector3(8.604,3.963,-4.393),Vector3(4.498,.252,2.68),IRONWORK,.48)
	railing(Vector3(6.42,4.09,-3.13),Vector3(10.768,4.09,-3.13),.897,true)
	railing(Vector3(10.768,4.09,-3.13),Vector3(10.768,4.09,-5.61),.897,true)
	for x in [6.768,10.402]:
		pipe(Vector3(x,-3.71,-3.606),Vector3(x,3.851,-3.606),.137,IRONWORK)
		solid(Vector3(x,.029,-3.606),Vector3(.258,7.58,.258))

const SLATE_COLOR := Color("46575a")

func shopfront():
	for x: float in PIERS:
		xf = Transform3D(Basis.IDENTITY,X*x)
		if far:
			panel(U*1.498,2.33,2.991,WINE,.2,.175)
			panel(U*1.77+Z*.02,2.068,1.964,GLASS,.4,.229)
			continue
		# An actual shallow room behind the lights and nine-pane leaves,
		# so the pendants move past the display as you walk to the table.
		panel(Vector3(0.,1.492,-.949),2.296,2.936,Color("73442d"),GRAIN,.176)
		box(0.,.457,-.69,2.29,.86,.488,WINE,GRAIN)
		box(0.,.925,-.663,2.292,.08,.561,ASPEN,GRAIN)
		for h in [1.352,1.814]:
			box(0.,h,-.801,2.233,.067,.263,CEDAR,GRAIN)
			for j in 9:
				var at := Vector3((j-4)*.23,h+.034,-.792)
				var tint: Color = [IVY,BRONZE,WINE,SEA][rng.randi_range(0,3)]
				rise(at,[[0.,.064],[.186,.065,tint],[.227,.029,tint],[.296,.027,tint]],5)
				panel(at+U*.101+Z*.066,.093,.079,CREAM)
		for side: float in [-1.,1.]:
			var lamp := Vector3(.573*side,2.101,-.416)
			pipe(lamp,lamp+U*.891,.017,INK)
			taper(lamp,lamp+U*.208,.194,.056,9,BRASS,.61)
			taper(lamp-U*.108,lamp,.065,.141,8,SILK,.17,.82)
			var dx := side*.539
			box(dx,.427,-.047,1.068,.797,.136,WINE,GRAIN)
			for h in [.272,.61]:
				box(dx,h,.029,.932,.272,.061,MAHOGANY,GRAIN)
				panel(Vector3(dx,h,.064),.827,.193,WINE,GRAIN)
			for i in [-1.,1.]:
				box(dx+.498*i,1.249,-.044,.083,2.479,.139,WINE,GRAIN)
				box(dx+.159*i,1.638,-.042,.04,1.635,.061,MAHOGANY)
			for h in [.839,1.385,1.933,2.468]:
				box(dx,h,-.052,1.021,.047,.093,WINE)
			box(side*.111,1.091,.055,.073,.307,.058,BRASS,.62)
			pipe(Vector3(side*.113,1.013,.11),Vector3(side*.113,1.17,.11),.034,GOLD)
			box(side*1.096,1.5,-.081,.116,3.007,.293,EBONY)
		box(0.,2.502,-.063,2.154,.094,.192,EBONY)
		box(0.,2.936,-.04,2.273,.12,.213,EBONY)
		for i in 9:
			var x0 := -.996+.249*i
			var h := 2.796-.124*x0*x0
			box(x0,(h+2.539)*.5,-.043,.039,h-2.528,.066,WINE)
			if i>0:
				var prev := x0-.249
				rail(Vector3(prev,2.796-.124*prev*prev,-.04),Vector3(x0,h,-.04),.082,.056,WINE)
		if x==-4.:
			box(-.521,1.569,.062,.687,.193,.052,BRASS,.48)
			print_face(Vector3(-.521,1.569,.093),.645,.157,WELCOME,.87)
			for d in [-.29,.29]:
				pipe(Vector3(-.521,1.912,.048),Vector3(-.521+d,1.651,.064),.009,GOLD,4)
	xf = Transform3D.IDENTITY
	for x in [-5.756,5.31]:
		box(x,1.514,.102,.925,1.298,.186,IRONWORK,.52)
		if not far:
			box(x,1.514,.2,.849,1.215,.036,BRASS,.6)
			print_face(Vector3(x,1.514,.224),.802,1.161,CARTE,.832)
	if far: return
	for x in [-2.375,.875,4.125]: wall_lamp(Vector3(x,1.994,.176))
	box(-4.,.027,.525,2.333,.033,.927,INK)
	for x in [-5.077,-2.923]:
		box(x,.046,.525,.035,.012,.795,BRASS,.44)
	box(-4.,.046,.921,2.19,.012,.035,BRASS,.44)
	box(-4.,.055,.055,2.327,.092,.13,GOLD,.57)

func blade():
	# A two-sided oval blade at the west corner, legible from the steps
	# and the bridge. UVs follow the ellipse on both faces.
	xf = Transform3D(Basis(U,-.31),Vector3(-7.342,3.967,.273))
	var n := 12 if far else 36
	for i in n:
		var a := Vector2.from_angle(i*TAU/n)
		var b := Vector2.from_angle((i+1)*TAU/n)
		var l := X*.804*a.x+U*.65*a.y
		var r := X*.804*b.x+U*.65*b.y
		tone(IRONWORK,0.,.613)
		quad(l-Z*.081,r-Z*.081,r+Z*.081,l+Z*.081,l+r)
		for sign_z: float in [-1.,1.]:
			tone(Color.WHITE,.96,PRINT)
			for point: Vector2 in [Vector2.ZERO,a,b]:
				surface.set_uv2((OVAL.get_center()+point*Vector2(sign_z,-1.)*OVAL.size*.5)/1024.)
				vertex(X*point.x*.804+U*point.y*.65+Z*.081*sign_z,Z*sign_z)
			surface.set_uv2(Vector2.ZERO)
			if not far:
				var edge := Z*.082*sign_z
				tone(IRONWORK,0.,.51)
				quad(l+edge,l*.949+edge,r*.949+edge,r+edge,Z*sign_z)
	xf = Transform3D.IDENTITY
	for y in [3.78,4.141]:
		pipe(Vector3(-6.235,y,.159),Vector3(-6.824,y,.489),.049,IRONWORK)

func canopy():
	# Rosewood fascia and gold type under the three curved lamp arms.
	box(0.,3.873,.092,12.928,.788,.217,Color("794435"),GRAIN)
	print_face(Vector3(-2.276,3.892,.211),7.497,.721,CREST,1.29)
	for y in [3.493,4.259]:
		box(0.,y,.123,13.048,.091,.289,MAHOGANY)
		if not far: box(0.,y+.041,.268,13.004,.019,.022,HONEY,.617)
	blade()
	if not far:
		for x in [-4.867,-2.32,.232]:
			var arm := Vector3(x,4.368,.097)
			for k in 9:
				var a := PI*k/9.
				var b := PI*(k+1)/9.
				var hinge := arm+Z*.376
				pipe(hinge-Z*cos(a)*.368+U*sin(a)*.346,hinge-Z*cos(b)*.368+U*sin(b)*.346,.029,IRONWORK,5)
			var cap := arm+Z*.747
			taper(cap-U*.125,cap+U*.023,.168,.051,10,IRONWORK,.74)
			disk(cap-U*.121,.149,SILK,10,-U,.899)
	for x: float in POSTS:
		block(Vector3(x,1.346,3.268),Vector3(.129,2.692,.145),IRONWORK,.62)
		if not far:
			for y in [.086,2.572]:
				box(x,y,3.268,.185,.119,.196,IRONWORK)
				box(x,y+.06,3.268,.188,.027,.201,BRASS,.72)
			pipe(Vector3(x,2.047,3.294),Vector3(x,2.959,2.351),.032,IRONWORK)
			box(x,2.709,1.596,.099,.078,3.365,IRONWORK)
	var strips := 5 if far else 32
	for k in strips:
		var l := k*12.8/strips-6.4
		var r := (k+1)*12.8/strips-6.4
		var a := Vector3(l,3.433,.017)
		var b := Vector3(r,3.433,.017)
		var c := Vector3(r*1.096,2.852,3.509)
		var d := Vector3(l*1.096,2.852,3.509)
		var tint := POPPY if k%3 else Color("d42937")
		tone(tint,0.,CLOTH)
		quad(a,b,c,d,U+Z*.168)
		tone(CARMINE,0.,CLOTH)
		quad(d,c,c-U*.273,d-U*.273,Z)
		tone(Color("f58564"),0.,CLOTH)
		quad(d-U*.251,c-U*.251,c-U*.272,d-U*.272,Z)
		if not far and k%3==0: pipe(a+U*.007,d+U*.007,.015,CARMINE,4)
	for s: float in [-1.,1.]:
		var a := Vector3(s*6.4,3.433,.017)
		var b := Vector3(s*7.0144,2.852,3.509)
		var c := Vector3(s*7.0144,2.852,.017)
		tone(CARMINE,0.,CLOTH)
		for v in [a,b,c]: vertex(v,U+X*s)
		quad(b,c,c-U*.273,b-U*.273,X*s)
	rail(Vector3(-6.817,2.669,3.269),Vector3(6.817,2.669,3.269),.113,.116,IRONWORK)
	if far: return
	for bay in 4:
		for j in 8:
			var f := j/8.
			var g := (j+1)/8.
			var a := Vector3(lerpf(POSTS[bay],POSTS[bay+1],f),2.61-.174*sin(PI*f),3.236)
			var b := Vector3(lerpf(POSTS[bay],POSTS[bay+1],g),2.61-.174*sin(PI*g),3.236)
			pipe(a,b,.011,IRONWORK,3)
			if j==0: continue
			taper(a-U*.061,a,.019,.028,5,IRONWORK)
			taper(a-U*.119,a-U*.056,.027,.045,6,BLUSH,.25,.921)
			disk(a-U*.119,.028,SILK,6,-U,.874)

# A tensile shade across the upper terrace. Alternate high and low corners,
# with a catenary cut at each edge and a stitched hem following the cut.
func silk_point(s: float,t: float) -> Vector3:
	var a := Vector3(-3.796,6.473,-18.63).lerp(Vector3(7.386,7.987,-10.036),s)
	var b := Vector3(-7.898,7.879,-11.479).lerp(Vector3(3.183,6.033,-2.607),s)
	return a.lerp(b,t)+Vector3(.862,.0,.654)*sin(PI*t)*(.5-s)+Vector3(-.801,-.395,.843)*sin(PI*s)*(.5-t)-U*.788*sin(s*PI)*sin(t*PI)

func sail():
	var n := 4 if far else 14
	for i in n:
		for j in n:
			var s := float(i)/n
			var t := float(j)/n
			var delta := 1./n
			var a := silk_point(s,t)
			var b := silk_point(s+delta,t)
			var c := silk_point(s+delta,t+delta)
			var d := silk_point(s,t+delta)
			tone(Color("f9f4df") if i%3 else Color("f1ead3"),.041,.07)
			quad(a,b,c,d,(d-a).cross(b-a))
			if far: continue
			if j==0: pipe(a,b,.036,FOSSIL,5)
			if i==0: pipe(a,d,.036,FOSSIL,5)
			if j==n-1: pipe(d,c,.036,FOSSIL,5)
			if i==n-1: pipe(b,c,.036,FOSSIL,5)
	for i in 4:
		var tip := silk_point(i%2,i/2)
		var base := Vector3(clampf(tip.x,-6.,6.),4.09,clampf(tip.z,-13.49+.672*tip.x,-1.33))
		taper(base,tip,.142,.082,7,SLATE_COLOR,.428)
		taper(tip,tip+U*.263,.127,.033,7,IRONWORK,.72)
		if not far: pipe(tip+U*.17,base-X*.37+Z*.51,.023,BRASS)
	if far: return
	railing(Vector3(-6.26,4.09,-1.03),Vector3(-6.26,4.09,-18.132),.81,true)
	railing(Vector3(6.26,4.09,-1.03),Vector3(6.26,4.09,-6.49),.81,true)
	var rear := Vector3(-6.183,4.09,-18.09)
	var end := Vector3(6.13,4.09,-9.828)
	xf = Transform3D(Basis(U,-atan2(end.z-rear.z,end.x-rear.x)),rear)
	railing(Vector3.ZERO,X*rear.distance_to(end),.81,true)
	xf = Transform3D.IDENTITY
	for i in 3:
		var top := silk_point(.209+.287*i,.503)-U*.112
		pipe(top,top-U*.356,.026,IRONWORK)
		for j in 3:
			var blade_axis := Basis(U,j*TAU/3.)
			plank(top-U*.336+blade_axis*X*.356,Vector3(.682,.031,.149),CEDAR,blade_axis)
		taper(top-U*.47,top-U*.345,.082,.134,8,SILK,.224,.592)

func furnish():
	for i in SITE.TABLES.size():
		var at: Vector3 = SITE.TABLES[i]
		xf = Transform3D(Basis.IDENTITY,at)
		if not far:
			solid(U*.385,Vector3(.804,.77,.804))
			rise(Vector3.ZERO,[[.01,.268],[.059,.247,IRONWORK],[.098,.097,IRONWORK],[.13,.048,BRASS],[.716,.04,IRONWORK],[.755,.4,IRONWORK],[.783,.445,BRASS]],10)
			disk(U*.785,.446,MAHOGANY,16)
			disk(U*.788,.405,Color("ba8551"),16)
			for s in [-1.,1.]:
				xf = Transform3D(Basis(U,s*PI/2.),at+X*.856*s)
				chair()
			xf = Transform3D(Basis.IDENTITY,at)
			setting(i)
		elif i>=2:
			box(0.,.421,0.,1.991,.812,.603,IRONWORK)
		if i>=2: parasol(i==2)
	xf = Transform3D.IDENTITY
	if far: return
	for seat in SITE.BENCHES:
		xf = Transform3D(Basis.IDENTITY,seat)
		solid(Vector3(0.,.491,-.173),Vector3(2.034,.968,.211))
		for s in [-1.,1.]:
			var x: float = .897*s
			for z in [-.19,.19]:
				pipe(Vector3(x,.015,z*1.26),Vector3(x,.507,z),.038,IRONWORK)
			pipe(Vector3(x,.41,-.177),Vector3(x,1.049,-.32),.038,IRONWORK)
			for j in 7:
				var a := Vector3(x,.456,.007)
				pipe(a+Z.rotated(X,-PI*j/7.)*.237,a+Z.rotated(X,-PI*(j+1)/7.)*.237,.028,IRONWORK,5)
		for j in 4:
			box(0.,.492,.213-j*.118,2.052,.067,.108,CHERRY,GRAIN)
			box(0.,.631+j*.12,-.231-j*.024,2.052,.103,.056,CHERRY,GRAIN)
			for x in [-.897,.897]:
				disk(Vector3(x,.631+j*.12,-.196-j*.024),.023,BRASS,6,Z)
	xf = Transform3D.IDENTITY
	for pos: Vector3 in [Vector3(-1.744,0,6.693),Vector3(2.22,0,6.696),Vector3(6.501,0,6.696),
			Vector3(-6.56,0.,3.604),Vector3(-2.32,0.,3.406),Vector3(6.576,0.,3.356),
			Vector3(6.836,0.,-.462),Vector3(10.392,0.,6.604),Vector3(10.377,0.,-3.503)]:
		xf = Transform3D(Basis.IDENTITY,pos)
		solid(U*.317,Vector3(.581,.628,.581))
		rise(Vector3.ZERO,[[.005,.169],[.065,.192,BERRY],[.364,.316,CARMINE],[.556,.335,BERRY],[.58,.359,BRASS],[.635,.352,MAHOGANY]],9)
		flowers(Vector3(0.,.675,0.))
	for x in [-1.176,2.479,5.369]:
		xf = Transform3D(Basis.IDENTITY,Vector3(x,0.,.341))
		solid(U*.296,Vector3(1.824,.588,.483))
		for j in 3:
			box(0.,.161+.164*j,0.,1.849,.158,.493,CHERRY,GRAIN)
		box(0.,.589,0.,1.913,.08,.559,CEDAR,GRAIN)
		for j in 4: flowers(Vector3((j-1.5)*.448,.607,0.))
	# A two-sided chalkboard by the host's stand.
	xf = Transform3D(Basis(U,.328),Vector3(-5.978,0.,3.862))
	solid(U*.602,Vector3(1.012,1.204,.51))
	for j in 2:
		xf *= Transform3D(Basis(U,PI),Vector3.ZERO)
		for x in [-.463,.463]:
			rail(Vector3(x,.01,.309),Vector3(x,1.314,0.),.073,.074,MAHOGANY)
		var prev := xf
		xf *= Transform3D(Basis(X,-.223),Vector3(0.,.834,.134))
		box(0.,0.,0.,.973,.789,.072,CHERRY,GRAIN)
		print_face(Z*.041,.875,.677,EASEL,.817)
		xf = prev
	xf = Transform3D.IDENTITY

func chair():
	# Bent iron, rolled back with a fan of spindles and a honey seat.
	solid(Vector3(0.,.277,.032),Vector3(.443,.552,.432))
	for x in [-.199,.199]:
		pipe(Vector3(x,.012,-.238),Vector3(x,.455,-.14),.023,IRONWORK,5)
		pipe(Vector3(x,.012,.238),Vector3(x,.466,.139),.023,IRONWORK,5)
		pipe(Vector3(x,.483,.152),Vector3(x,.966,.209),.021,IRONWORK,5)
		pipe(Vector3(x,.227,-.183),Vector3(x,.227,.184),.016,BRASS,4)
	taper(U*.445,U*.482,.269,.269,10,IRONWORK)
	disk(U*.484,.269,HONEY,12)
	for k in 8:
		var a := PI*k/8.
		var b := PI*(k+1)/8.
		var start := Vector3(.208*cos(a),.949+.146*sin(a),.208+.083*sin(a))
		var end := Vector3(.208*cos(b),.949+.146*sin(b),.208+.083*sin(b))
		pipe(start,end,.022,IRONWORK,5)
		if k%2: pipe(Vector3(start.x*.643,.481,.177),start,.014,IRONWORK,4)
	pipe(Vector3(-.199,.84,.204),Vector3(.199,.84,.204),.016,BRASS,5)

func setting(i: int):
	for side in [-1.,1.]:
		var at := Vector3(.253*side,.792,.04)
		disk(at,.139,SILK,12)
		if side>0.:
			taper(at,at+U*.128,.065,.091,9,SILK)
			disk(at+U*.127,.091,CEDAR,9)
			disk(at+U*.13,.044,Color("deb286"),8)
			for j in 5:
				var mid := at+U*.073+Z*.073
				pipe(mid+U.rotated(X,PI*j/5.)*.047,mid+U.rotated(X,PI*(j+1)/5.)*.047,.012,SILK,4)
		elif i%2:
			taper(at,at+U*.076,.065,.115,10,SILK)
			disk(at+U*.075,.11,CHERRY,10)
			for j in 3: plank(at+Vector3(.048*(j-1),.089,.02*(j%2)),Vector3(.044,.021,.07),HONEY,Basis(U,j*.58))
		else:
			plank(at+U*.033,Vector3(.16,.058,.164),ASPEN,Basis(U,.136))
			disk(at+U*.063,.074,SILK,8)
			disk(at+U*.071,.039,SUN,8)
		plank(at-Z*.178+U*.01,Vector3(.166,.017,.066),POPPY)
	var vase := Vector3(.024,.793,-.238)
	taper(vase,vase+U*.169,.039,.065,7,IVY)
	for k in 3:
		var tip := vase+U*(.28+.033*(k%2))+X*(k-1)*.045
		pipe(vase+U*.151,tip,.009,LEAVES[1],3)
		sphere(tip,Vector3(.049,.043,.046),PETALS[k],4)

func flowers(base: Vector3):
	sphere(base,Vector3(.348,.194,.315),LEAVES[0],6)
	for k in 8:
		var d := Z.rotated(U,k*TAU/8.)
		var p := base+d*.113
		var tip := p+d*rng.randf_range(.132,.267)+U*rng.randf_range(.106,.398)
		var side := d.cross(U)*.091
		tone(LEAVES[rng.randi_range(1,3)])
		quad(p,p.lerp(tip,.52)-side+U*.087,tip,p.lerp(tip,.51)+side+U*.086,d+U)
		if k%2==0:
			sphere(p+d*.145,Vector3(.138,.162,.138),LEAVES[1],5)
		var blossom := base+d*.269+U*rng.randf_range(.113,.251)
		sphere(blossom,Vector3(.086,.081,.089),PETALS[k%5],4)
		disk(blossom+d*.076,.025,SUN,5,d)

func parasol(folded: bool):
	pipe(U*.783,U*2.873,.031,IRONWORK,6)
	if not far: solid(U*1.543,Vector3(.087,2.55,.087))
	if folded:
		taper(U*1.293,U*1.957,.221,.091,9,POPPY)
		taper(U*1.957,U*2.797,.091,.142,9,CARMINE)
		taper(U*1.879,U*1.976,.112,.107,9,BRASS)
		return
	for k in 8:
		var d := Z.rotated(U,TAU*k/8.)
		var e := Z.rotated(U,TAU*(k+1)/8.)
		var a := d*1.608+U*2.235
		var b := e*1.608+U*2.235
		var peak := U*2.839
		tone(POPPY if k%2==0 else Color("e43c46"),0.,CLOTH)
		for v in [peak,b,a]: vertex(v,U+(d+e)*.174)
		tone(CARMINE,0.,CLOTH)
		quad(a,b,b-U*.089,a-U*.089,d+e)
		if not far:
			pipe(peak-U*.036,a-U*.025,.017,BRONZE,4)
			pipe(U*2.134,peak.lerp(a,.568)-U*.021,.013,IRONWORK,4)
	taper(U*2.785,U*2.913,.136,.048,8,BERRY)
	disk(U*2.915,.049,GOLD,8)
