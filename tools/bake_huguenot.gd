extends "res://../tools/bake_greenville_theatre.gd"
## Huguenot Mill on West Broad Street. The county survey and municipal
## model give the walls, roof pitches and eave levels. The segmental heads,
## office arches and glazed monitor follow street and loft photographs.
## All drawings are original. No imagery or external tools are required.
## godot --headless --path game -s ../tools/bake_huguenot.gd -- --write
const MILL = preload("res://world/huguenot.gd")
const FIRED := Color("ad5137")
const CLAY := Color("b95c3f")
const HEART := Color("8a3828")
const SOOT := Color("5a3229")
const ARCH := Color("ca7151")
const FLINT := Color("8e7060")
const REDWOOD := Color("8b412e")
const SPRUCE := Color("214643")
const BLUE_GREEN := Color("41746b")
const DARK_METAL := Color("293739")
const SLATE := Color("3e5058")
const COPING := Color("eed1a0")
const VERDIGRIS := Color("61978b")
const LIGHT := Color("ffd288")

# UV.y selects a finish. UV.x controls the light behind each sash.
const ROWLOCK := 2.
const ROUND_HEAD := 4.
const ENTRY := 5.
const MONITOR := 7.
const TIN := 8.
const SLATES := 10.
const VENT := 11.
const STONEWORK := 12.
const COLEUS := 13.
const MILL_NAME := Rect2(8,8,1008,220)
const OFFICE_NAME := Rect2(12,260,510,610)
const MILL_SEAL := Rect2(544,264,464,459)
const LOFT_NAME := Rect2(538,751,476,246)
const FLOOR := 7.65
const EAVES := 14.53
const RIDGE := 15.73
const STACK := Vector2(-24.41,15.81)
const BELL := Vector2(5.16,-1.15)
const WINDOW := Vector4(8.08,10.44,1.28,.205)
const UPPER := Vector4(11.64,13.85,1.28,.205)
const LOWER := Vector4(5.39,6.95,1.19,.177)
const UNDER := 1.75

var raster: Image
var pitch: float
var corner: Vector2
var contact := PackedVector3Array()
var products := {}

# Let the city restore its validated startup cache or prepare from the
# source DEM. Grade the same path, crossing and plaza pads as world build.
static func graded_terrain():
	var city = load("res://world/world_builder.gd").new()
	city.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(city.world_json)
	var ground = load("res://world/terrain.gd").new(true)
	city.terrain = ground
	city.prepare_ground_raster(false)
	city.free()
	return ground

func _initialize():
	var ground = graded_terrain()
	raster = ground.img
	pitch = ground.px
	corner = ground.origin
	ground.free()
	if raster == null or raster.is_empty():
		push_error("Missing city terrain")
		quit(1)
		return
	if not FileAccess.file_exists(MILL.MESH+".gdshader"):
		quit(1)
		return
	for low: bool in [false,true]:
		far = low
		start_mesh()
		material.shader = load(MILL.MESH+".gdshader")
		if not far:
			var paper := drawings()
			paper.generate_mipmaps()
			var ink := PortableCompressedTexture2D.new()
			ink.keep_compressed_buffer = true
			ink.create_from_image(paper,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
			ink.resource_scene_unique_id = "Inscription"
			material.set_shader_parameter("signs",ink)
		weave_room()
		tower()
		river_hall()
		mill_office()
		if not far: grounds()
		store_mesh("_far" if far else "",1600 if far else 36000)
	far = false
	start_mesh()
	material.shader = load(DEST+"walkway.gdshader")
	promenade()
	store_mesh("_walk",3500)
	contact.append_array(products["_walk"].get_faces())
	var shell := ConcavePolygonShape3D.new()
	shell.resource_scene_unique_id = "Envelope"
	shell.set_faces(contact)
	products["_solid"] = shell
	print("HUGUENOT collision ",contact.size()/3," faces")
	if valid and "--write" in OS.get_cmdline_user_args():
		for suffix in products:
			var path := ProjectSettings.globalize_path(MILL.MESH + suffix + ".res")
			var tmp := path.get_base_dir().path_join(".huguenot-%d.res" % OS.get_process_id())
			if ResourceSaver.save(products[suffix],tmp,ResourceSaver.FLAG_COMPRESS) != OK or \
					DirAccess.rename_absolute(tmp,path) != OK:
				valid = false
				break
	quit(int(not valid))

func start_mesh():
	rng.seed = 1882
	xf = Transform3D.IDENTITY
	material = ShaderMaterial.new()
	material.resource_scene_unique_id = "Mill"
	surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_uv2(Vector2.ZERO)

func store_mesh(suffix: String,limit: int):
	surface.index()
	var mesh := surface.commit()
	mesh.resource_scene_unique_id = "Huguenot"
	mesh.surface_set_material(0,material)
	var count := mesh.surface_get_array_index_len(0)/3
	print("HUGUENOT ",suffix," ",count," triangles ",mesh.surface_get_array_len(0)," vertices ",mesh.get_aabb())
	valid = valid and count > 0 and count < limit and mesh.surface_get_array_len(0)<65536 and material.shader != null
	products[suffix] = mesh

# A brass plaque under the paired arches, a cotton spool and river seal,
# and separate hand-set lettering for the main door and the Loft.
func drawings() -> Image:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024">
		<rect width="1024" height="1024" fill="#183235"/>
		<path d="M25 25H999V211H25Z" fill="none" stroke="#dfa863" stroke-width="6"/>
		<path d="M32 31H992V205H32Z" fill="none" stroke="#f8d49c" stroke-width="2"/>
		<path fill="#6b3b28" d="M0 246H531V887H0Z"/>
		<rect x="25" y="273" width="484" height="584" rx="13" fill="none" stroke="#f2ba74" stroke-width="10"/>
		<path stroke="#db9953" stroke-width="4" d="M70 458H468 M70 725H468"/>
		<circle cx="776" cy="494" r="221" fill="#356359" stroke="#dea05d" stroke-width="12"/>
		<circle cx="776" cy="494" r="196" fill="none" stroke="#f1c685" stroke-width="4"/>
		<path fill="#ffc275" d="M700 404h152v22h-11l-9 78h20v21H700v-21h20l-9-78h-11Z"/>
		<path fill="none" stroke="#96502f" stroke-width="6" d="M715 424l123 15-118 17 113 20-109 11 101 14"/>
		<path fill="none" stroke="#99d4c2" stroke-width="9" d="M644 547q39-26 88 0t88 0t88 0 M664 573q30-25 75 0t80 0t68 0"/>
		<path fill="#823f2b" d="M532 736H1024V1024H532Z"/>
		<rect x="551" y="766" width="450" height="215" fill="none" stroke="#e8be7d" stroke-width="5"/>"""
	svg += lettering("HUGUENOT MILL",512,162,870,93,"fff0ce",620,16.,true)
	svg += lettering("HUGUENOT",268,362,386,53,"fcd197",660,9.,true)
	svg += lettering("MILL OFFICE",268,420,368,43,"fcd197",600,14.)
	svg += lettering("CIRCA 1880",268,516,308,30,"edb675",630,24.)
	svg += lettering("GREENVILLE COUNTY",268,594,368,26,"edb675",630,16.)
	svg += lettering("HISTORIC PRESERVATION",268,638,399,25,"ffe0aa",610,12.)
	svg += lettering("COMMISSION",268,684,291,25,"e4a568",660,13.)
	svg += lettering("RESTORED 1979–1980",268,798,367,25,"e4a568",660,13.)
	svg += lettering("1882",776,646,151,45,"fff2c5",700,12.,true)
	svg += lettering("HUGUENOT",776,378,225,27,"fff2c5",680,16.)
	svg += lettering("THE LOFT",776,878,380,69,"ffdd9f",690,9.,true)
	svg += lettering("HUGUENOT MILL",776,939,323,29,"f7cd97",700,18.) + "</svg>"
	var sheet := Image.new()
	if sheet.load_svg_from_string(svg,2.) != OK: valid = false
	sheet.resize(1024,1024,Image.INTERPOLATE_LANCZOS)
	sheet.convert(Image.FORMAT_RGB8)
	return sheet

func grade(q: Vector2) -> float:
	var p: Vector3 = MILL.FRAME * Vector3(q.x,0.,q.y)
	var cell := (Vector2(p.x,p.z)-corner)/pitch
	var a := Vector2i(cell.floor())
	var u := cell.x-a.x
	var v := cell.y-a.y
	return raster.get_pixel(a.x,a.y).r*(1.-maxf(u,v)) + raster.get_pixel(a.x+1,a.y+1).r*minf(u,v) + \
		raster.get_pixel(a.x+1,a.y).r*maxf(u-v,0.) + raster.get_pixel(a.x,a.y+1).r*maxf(v-u,0.)

# Only the continuous envelope, cornices large enough to land on, and
# the actual walking triangles go into physics. Deep reveals stay visual.
func solid(center: Vector3,size: Vector3):
	if far: return
	for i in cubes[Mesh.ARRAY_INDEX]:
		contact.append(xf * (center + cubes[Mesh.ARRAY_VERTEX][i]*size))

func slab(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color,finish := 0.,land := false):
	tone(tint,0.,finish)
	quad(a,b,c,d,(c-a).cross(b-a).normalized())
	if land and not far:
		for p in [a,b,c,a,c,d]: contact.append(xf*p)

func triangle(a: Vector3,b: Vector3,c: Vector3,tint: Color,finish := 0.,land := false):
	tone(tint,0.,finish)
	var n := (c-a).cross(b-a).normalized()
	for p in [a,b,c]:
		vertex(p,n)
		if land and not far: contact.append(xf*p)

func wall(x: float,y: float,end: float,top: float,tint: Color,depth := 0.,finish := BOND):
	if end-x>.001 and top-y>.001:
		panel(Vector3((x+end)*.5,(y+top)*.5,depth),end-x,top-y,tint,finish)

func side(x: float,z: float,yaw := 0.,base := Transform3D.IDENTITY):
	xf = base*Transform3D(Basis(U,yaw),Vector3(x,0.,z))

# Carve each opening all the way back to its glass. Over the spring line
# the same circular arc defines the wall cut, reveal and radiating bricks.
# A row records sill, spring line, clear width and rise of the arch.
func bay(x: float,span: float,bottom: float,top: float,windows: Array,tint: Color,
		kind := PANE,seed_index := 0):
	var edge := x-span*.5
	var y := bottom
	if far: wall(edge,bottom,edge+span,top,tint)
	for i in windows.size():
		var row: Vector4 = windows[i]
		var w := row.z*.5
		var spring := row.y
		var high := spring+row.w
		var s := x-w
		var t := x+w
		var profile := ROUND_HEAD if kind==ROUND_HEAD else PANE
		if kind==ENTRY and i==0: profile = ENTRY
		var light: float = [.73,.135,.86,.011,.449,.771,.021,.485,.078,.958,.218][posmod(seed_index*7+i*5,11)]
		if profile==ENTRY: light = 1.16
		if far:
			glass([Vector3(s,row.x,.046),Vector3(s,high,.046),Vector3(t,high,.046),Vector3(t,row.x,.046)],
				Vector2(s,row.x),Vector2(row.z,high-row.x),profile,light)
			continue
		var lintel := minf(high+.098,top)
		wall(edge,y,edge+span,row.x,tint)
		wall(edge,row.x,s,lintel,tint)
		wall(t,row.x,edge+span,lintel,tint)
		y = lintel
		var depth := -.267 if profile==ENTRY else -.184
		var a := Vector3(s,row.x,0.)
		var b := Vector3(s,spring,0.)
		var c := Vector3(t,spring,0.)
		var d := Vector3(t,row.x,0.)
		var recess := Z*depth
		slab(a,b,b+recess,a+recess,HEART,BOND)
		slab(d+recess,c+recess,c,d,HEART,BOND)
		slab(a,a+recess,d+recess,d,FLINT)
		var lower := Vector2(s,row.x)
		var size := Vector2(row.z,high-row.x)
		glass([a+recess,b+recess,c+recess,d+recess],lower,size,profile,light)
		var radius := (w*w+row.w*row.w)/(2.*row.w)
		var angle := atan2(w,radius-row.w)
		var center := Vector3(x,high-radius,0.)
		var full := row.w>=w*.76
		var count := 12 if full else 4
		var arch_width := minf(.321,span*.5-w-.085) if full else .182
		for k in count:
			var theta := angle*(2.*k/count-1.)
			var omega := angle*(2.*(k+1)/count-1.)
			var l := Vector3(sin(theta),cos(theta),0.)
			var r := Vector3(sin(omega),cos(omega),0.)
			var p := center+l*radius
			var q := center+r*radius
			slab(p,Vector3(p.x,lintel,0.),Vector3(q.x,lintel,0.),q,tint,BOND)
			glass([Vector3(x,spring,depth),p+recess,q+recess],lower,size,profile,light)
			var dp := .072 if full else .037
			var cap := p+l*arch_width
			var end := q+r*arch_width
			var head: Color = ARCH if full else [CLAY,FIRED,Color("b66344")][posmod(seed_index,3)]
			var da := 2.*angle*radius*k/count
			var db := 2.*angle*radius*(k+1)/count
			soldiers(p+Z*dp,cap+Z*dp,end+Z*dp,q+Z*dp,da,db,head,(2. if profile==ENTRY else 3.) if full else 1.)
			slab(p+Z*dp,q+Z*dp,q+recess,p+recess,SOOT)
			if full:
				slab(cap,end,end+Z*dp,cap+Z*dp,CLAY)
				slab(cap+Z*dp,cap+l*.072+Z*dp,end+r*.072+Z*dp,end+Z*dp,REDWOOD)
			slab(p+Z*(depth+.031)-l*.058,p+Z*(depth+.031),
				q+Z*(depth+.031),q+Z*(depth+.031)-r*.058,SPRUCE,.47)
		if profile==ENTRY:
			door_handles(x,row.x,w,depth)
		else:
			box(x,row.x-.052,-.012,row.z+.249,.106,.421,FLINT if kind==PANE else COPING)
			wall(s-.115,row.x-.196,t+.115,row.x-.098,HEART,.012)
	if not far: wall(edge,y,edge+span,top,tint)

func glass(pts: Array,bottom: Vector2,size: Vector2,kind: float,light: float):
	tone(Color.WHITE,light,kind)
	for i in ([0,1,2] if pts.size()==3 else [0,1,2,0,2,3]):
		var p: Vector3 = pts[i]
		surface.set_uv2((Vector2(p.x,p.y)-bottom)/size)
		vertex(p,Z)
	surface.set_uv2(Vector2.ZERO)

func soldiers(a: Vector3,b: Vector3,c: Vector3,d: Vector3,start: float,end: float,col: Color,rings: float):
	tone(col,0.,ROWLOCK)
	var positions := [a,b,c,d]
	var uv := [Vector2(start,0.),Vector2(start,rings),Vector2(end,rings),Vector2(end,0.)]
	for i in [0,1,2,0,2,3]:
		surface.set_uv2(uv[i])
		vertex(positions[i],Z)
	surface.set_uv2(Vector2.ZERO)

func door_handles(x: float,floor_y: float,half_width: float,depth: float):
	for d: float in [-1.,1.]:
		box(x+d*(half_width-.053),floor_y+1.17,depth+.037,.10,2.34,.074,SPRUCE,.41)
		box(x+d*.047,floor_y+1.17,depth+.034,.091,2.34,.071,SPRUCE,.37)
		box(x+d*half_width*.5,floor_y+.17,depth+.038,half_width-.12,.32,.077,SPRUCE,.41)
		var base := Vector3(x+d*.144,floor_y+1.01,depth+.089)
		for h: float in [-.27,.27]:
			pipe(base+U*h,base+U*h-Z*.069,.022,BRASS,5)
		pipe(base-U*.319,base+U*.319,.031,GOLD,6)
	box(x,floor_y+2.35,depth+.04,half_width*2.,.117,.08,SPRUCE,.51)

func signboard(x: float,y: float,depth: float,w: float,h: float,art: Rect2):
	if far: return
	box(x,y,depth,w+.054,h+.054,.066,BRONZE,.33)
	print_face(Vector3(x,y,depth+.035),w,h,art,.52)
	for sx: float in [-1.,1.]:
		for sy: float in [-1.,1.]:
			disk(Vector3(x+sx*(w*.5-.047),y+sy*(h*.5-.047),depth+.038),.012,BRASS,7,Z)

func hoist(x: float,y: float,w: float):
	if far: return
	var dark := Color("233533")
	for side_x: float in [-1.,1.]:
		var a := Vector3(x+side_x*(w*.5-.28),y,.14)
		pipe(a,a+Z*.91,.042,dark)
		pipe(a+U*.597,a+Z*.87,.018,BRONZE,5)
		box(a.x,y+.592,.056,.096,.18,.132,dark)
	var tilt := Basis(X,.076)
	plank(Vector3(x,y+.059,.602),Vector3(w,.076,1.224),SLATE,tilt)
	box(x,y,.99,w+.062,.131,.139,dark)
	box(x,y-.041,1.06,w+.05,.023,.034,BRASS)
	for k in 6:
		plank(Vector3(x+(k-2.5)*w/6.,y+.102,.602),Vector3(.022,.025,1.216),DARK_METAL,tilt)

func sconce(x: float,y: float):
	if far: return
	var p := Vector3(x,y,.307)
	box(x,y,.044,.14,.33,.116,DARK_METAL)
	pipe(p+U*.16-Z*.29,p+U*.16,.036,BRONZE,5)
	rise(p,[[-.224,.052],[-.165,.127,SPRUCE],[-.14,.147,BRONZE]],7)
	taper(p-U*.143,p+U*.091,.122,.143,7,LIGHT,.32,1.7)
	rise(p,[[.091,.174],[.112,.176,BRONZE],[.216,.055,SPRUCE],[.247,.026,BRASS]],7)
	for k in 4:
		var d := X.rotated(U,PI*.25+k*PI*.5)
		pipe(p+d*.121-U*.151,p+d*.143+U*.097,.011,DARK_METAL,4)

func leader(x: float,y0: float,y1: float,reach := .24):
	if far: return
	var p := Vector3(x,y0,.109)
	var q := Vector3(x,y1-.214,.109)
	pipe(p-Z*.02+U*.11,q,.066,SPRUCE,7)
	pipe(q,q+U*.215+Z*reach,.066,SPRUCE,7)
	pipe(p-Z*.02+U*.11,p+Z*.155,.066,SPRUCE,7)
	for offset: float in [.44,2.77,5.25]:
		if y0+offset+.12>=y1: continue
		taper(p+U*offset,p+U*(offset+.087),.079,.079,7,BRONZE,.56)

# Full-depth gables with folded eaves and a standing seam along the ridge.
func gable(left: float,right: float,z0: float,z1: float,eave: float,peak: float,
		roof: Color,cheek: Color,material_kind := TIN):
	var mid := (z0+z1)*.5
	var a := Vector3(left,eave,z0)
	var b := Vector3(right,eave,z0)
	var c := Vector3(right,eave,z1)
	var d := Vector3(left,eave,z1)
	var u := Vector3(left,peak,mid)
	var v := Vector3(right,peak,mid)
	slab(a,b,v,u,roof,material_kind,true)
	slab(d,u,v,c,roof,material_kind,true)
	triangle(a,u,d,cheek,BOND,true)
	triangle(c,v,b,cheek,BOND,true)
	if far: return
	for pair in [[a,u],[d,u],[c,v],[b,v]]:
		rail(pair[0],pair[1],.105,.106,DARK_METAL)
	pipe(u-X*.056,v+X*.056,.083,DARK_METAL,7)
	for z: float in [z0,z1]:
		box((left+right)*.5,eave-.063,z,right-left+.125,.164,.126,DARK_METAL,.43)
		box((left+right)*.5,eave+.01,z,right-left+.133,.028,.155,ZINC,.45)

func hip(x: float,z: float,w: float,depth: float,eave: float,tip: float):
	var p := Vector3(x,eave,z)
	var peak := Vector3(x,tip,z)
	var a := p-X*w*.5-Z*depth*.5
	var rim := [a,p+X*w*.5-Z*depth*.5,p+X*w*.5+Z*depth*.5,p-X*w*.5+Z*depth*.5]
	for i in 4:
		var m: Vector3 = rim[i]
		var n: Vector3 = rim[(i+1)%4]
		triangle(m,n,peak,VERDIGRIS if i%2 else Color("71a396"),TIN,true)
		if not far:
			rail(m,peak,.078,.079,BLUE_GREEN)
			var seams := maxi(2,roundi(m.distance_to(n)/.69))
			for j in range(1,seams):
				var f := float(j)/seams
				rail(m.lerp(n,f)+U*.033,m.lerp(n,f).lerp(peak,.81)+U*.033,.029,.031,BLUE_GREEN)
	box(x,eave-.103,z,w,.212,depth,BLUE_GREEN,.32)
	if not far:
		box(x,eave-.191,z,w+.057,.056,depth+.054,VERDIGRIS,.36)

func clerestory(a: float,b: float,z0: float,z1: float,y: float,high: float):
	var w := b-a
	var d := z1-z0
	var cx := (a+b)*.5
	var cz := (z0+z1)*.5
	var base := xf
	solid(Vector3(cx,(y+high)*.5,cz),Vector3(w,high-y,d))
	for face in 4:
		var length := w if face%2==0 else d
		var deep := d if face%2==0 else w
		var turn := Basis(U,face*PI*.5)
		var p := Vector3(cx,0.,cz)+turn.z*deep*.5
		side(p.x,p.z,face*PI*.5,base)
		var count := roundi(length/2.31)
		var span := length/count
		for j in count:
			var x0 := -length*.5+span*j
			var left := Vector3(x0,y,.008)
			var h := U*(high-y)
			glass([left,left+h,left+h+X*span,left+X*span],Vector2(x0,y),Vector2(span,high-y),
				MONITOR,.275+.23*sin(1.6*j+.35*face))
			if not far:
				box(x0,(y+high)*.5,.027,.103,high-y,.123,SPRUCE,.38)
				box(x0+span*.5,(y+high)*.5,.016,.037,high-y,.074,DARK_METAL)
		if not far:
			for level: float in [y+.042,high-.08]:
				box(0.,level,.027,length+.084,.151,.171,DARK_METAL,.41)
	xf = base
	gable(a-.186,b+.186,z0-.176,z1+.176,high,high+.377,Color("d8d6c5"),DARK_METAL)

func weave_room():
	# 15 equal bays face West Broad. A low basement emerges as the street
	# drops toward the river. Individual windows stay level across the slope.
	var length := 45.54
	var step := length/15.
	var x0 := -43.
	var x1 := x0+length
	side(x1,-3.34,PI)
	for k in 15:
		var row := [WINDOW,UPPER]
		if k>=11: row.push_front(LOWER)
		if k==2: row = [UPPER]
		if k==5:
			row = [Vector4(FLOOR,10.37,1.88,.251),Vector4(11.55,13.82,1.74,.246)]
		var x := (k+.5)*step
		bay(x,step,UNDER,EAVES,row,FIRED,ENTRY if k==5 else PANE,k+3)
		if k==5:
			hoist(x,10.98,2.96)
			for dir: float in [-1.,1.]: sconce(x+1.271*dir,9.68)
		if k==2:
			signboard(x,9.694,.071,2.76,.604,MILL_NAME)
	for i in 3:
		var x: float = [step*.12,step*10.,length-.315][i]
		leader(x,[8.71,6.29,5.12][i],EAVES)
	if not far:
		wall(0.,UNDER,step*11.,7.41,FLINT,.016,STONEWORK)
		wall(step*11.,UNDER,length,5.187,FLINT,.016,STONEWORK)
		box(length*.5,7.46,.032,length,.131,.164,REDWOOD)
		for k in 15:
			for j in 2:
				var x := (k+.24+j*.52)*step
				box(x,10.992,.029,.119,.123,.082,DARK_METAL)
	# The river-facing end is fully exposed above the lower footway.
	side(x0,3.02,-PI*.5)
	for k in 4:
		var x := (k-1.5)*3.18
		bay(x,3.18,UNDER,EAVES,[LOWER,WINDOW,UPPER],CLAY,PANE,k+4)
	leader(-5.913,5.08,EAVES)
	if not far:
		signboard(0.,10.977,.036,1.838,.414,MILL_NAME)
		box(0.,14.23,.041,12.79,.164,.174,HEART)
		for i in 20:
			box(-5.984+.629*i,14.066,.01,.293,.164,.22,FIRED)
	side(0.,9.38)
	for k in 6:
		var center := -43.+(k+.5)*3.198
		var row := [LOWER,WINDOW,UPPER]
		if k==2: row[0] = Vector4(5.026,7.06,1.806,.153)
		bay(center,3.198,UNDER,EAVES,row,FIRED,ENTRY if k==2 else PANE,k+8)
		if k==2:
			hoist(center,7.64,2.832)
			sconce(center+1.273,6.77)
			signboard(center-1.285,6.464,.067,.59,.301,LOFT_NAME)
	wall(-23.815,UNDER,2.54,EAVES,FIRED)
	leader(-42.7,5.12,EAVES)
	leader(-27.618,5.19,EAVES)
	xf = Transform3D.IDENTITY
	var center_x := (x0+x1)*.5
	solid(Vector3(center_x,(EAVES+UNDER)*.5,3.02),Vector3(length,EAVES-UNDER,12.72))
	gable(x0-.016,x1,-3.355,9.395,EAVES,RIDGE,SLATE,CLAY,SLATES)
	clerestory(-29.18,-1.19,.69,5.59,15.154,17.08)
	for z in [-3.362,9.399]:
		box(center_x,14.388,z,length+.101,.264,.303,DARK_METAL,.42)
		if far: continue
		box(center_x,14.247,z,length+.121,.066,.392,SPRUCE,.38)
		# Corbels occupy the piers and leave the upper arches unobstructed.
		var rhythm := step if z<0. else 3.198
		for k in (15 if z<0. else 6):
			for shift: float in [.167,.833]:
				box(x0+(k+shift)*rhythm,14.085,z,.116,.278,.289,BRONZE)
	if not far:
		for x in [-35.76,-17.1,-5.07]:
			var at := Vector3(x,15.18,1.542)
			rise(at,[[0.,.184],[.75,.148,DARK_METAL],[.813,.216,VERDIGRIS],[.9,.04,BLUE_GREEN]],7)

func tower():
	# City model levels 23.66 m (cornice), 24.46 m (cupola spring),
	# 27.41 m (upper cornice) and 28.30 m (cap), in the Liberty Bridge frame.
	var base := Transform3D(Basis.IDENTITY,Vector3(BELL.x,0.,BELL.y))
	xf = base
	solid(U*((23.76+UNDER)*.5),Vector3(5.24,23.76-UNDER,4.38))
	for i in 4:
		var w := 5.24 if i%2==0 else 4.38
		var d := 4.38 if i%2==0 else 5.24
		var turn := Basis(U,i*PI*.5)
		xf = base*Transform3D(turn,turn.z*d*.5)
		var row := [Vector4(16.386,18.201,1.338,.19),Vector4(20.551,22.281,1.338,.19)]
		if i==2: row.push_front(Vector4(10.476,13.36,1.992,.254))
		if i==1: row.push_front(Vector4(10.479,13.36,1.484,.214))
		bay(0.,w,UNDER,23.677,row,CLAY,PANE,i+21)
		if far: continue
		for x in [-1.,1.]:
			box(x*(w*.5-.182),19.136,.025,.327,8.834,.097,FIRED)
		for k in 9:
			box(w*((k+.5)/9.-.5),23.15,.061,w/16.,.372,.214,FIRED)
		if i==2:
			signboard(0.,14.416,.071,.939,.924,MILL_SEAL)
			for x in [-1.,1.]: sconce(x*1.55,11.02)
	xf = base
	for h: float in [14.805,19.371,22.834,23.407]:
		box(0.,h,0.,5.411,.108,4.551,HEART)
		if not far:
			box(0.,h+.095,0.,5.484,.08,4.616,ARCH)
			box(0.,h-.089,0.,5.321,.077,4.467,FIRED)
	box(0.,23.619,0.,5.627,.237,4.757,REDWOOD)
	hip(0.,0.,5.897,4.988,23.896,24.956)
	# Slatted, weathered metal lantern. Window pairs on the longer faces.
	solid(U*25.889,Vector3(2.761,3.083,2.024))
	for face in 4:
		var length := 2.761 if face%2==0 else 2.024
		var depth := 2.024 if face%2==0 else 2.761
		var turn := Basis(U,face*PI*.5)
		xf = base*Transform3D(turn,turn.z*depth*.5)
		wall(-length*.5,24.38,length*.5,27.398,BLUE_GREEN,0.,.34)
		var n := 2 if face%2==0 else 1
		for i in n:
			var x := (i-(n-1)*.5)*1.104
			var span := .938 if n==2 else 1.131
			panel(Vector3(x,25.963,.014),span,2.128,DARK_METAL,VENT,.29)
			if far: continue
			for f: float in [-1.,1.]:
				box(x+f*span*.5,25.96,.056,.087,2.193,.126,VERDIGRIS,.43)
				box(x,25.96+f*1.068,.054,span+.162,.11,.191,VERDIGRIS,.37)
		if not far:
			for s in [-1.,1.]:
				box(s*(length*.5-.071),25.943,.023,.148,2.833,.174,VERDIGRIS,.39)
	xf = base
	box(0.,24.649,0.,2.902,.152,2.142,VERDIGRIS,.4)
	box(0.,27.32,0.,2.988,.236,2.27,BLUE_GREEN,.41)
	hip(0.,0.,3.56,2.826,27.661,28.317)
	if not far:
		rise(U*28.242,[[0.,.122],[.263,.086,BLUE_GREEN],[.348,.147,BRASS],[.406,.138,GOLD],[.613,.014,BRASS]],8)
	xf = Transform3D.IDENTITY

func river_hall():
	# The river block sits one level below Broad. Its flat parapet wraps a
	# shallow return. End the east gallery before the Peace Center's stairs.
	var terrace := [Vector4(4.61,6.914,1.444,.233),Vector4(8.176,10.642,1.449,.247),Vector4(11.863,14.384,1.449,.247)]
	side(-24.672,0.,-PI*.5)
	var run := (35.02-9.38)/8.
	# Pull the two adjacent bays in towards their piers to clear the stack.
	wall(14.809,UNDER,16.807,16.17,FIRED)
	for k in 8:
		var left := 16.807 if k==2 else 9.38+k*run
		var right := 14.809 if k==1 else 9.38+(k+1)*run
		var x := (left+right)*.5
		var row := terrace.duplicate()
		if k==0: row[0] = Vector4(5.89,7.19,1.424,.22)
		elif k==1: row[0] = Vector4(5.369,7.09,1.424,.22)
		elif k==4: row[0] = Vector4(4.677,7.128,1.87,.261)
		elif k in [2,3]: row[0] = Vector4(5.11,7.094,1.424,.217)
		bay(x,right-left,UNDER,16.17,row,FIRED,ENTRY if k==4 else PANE,k+17)
		if k==4:
			hoist(x,7.69,2.878)
			for s in [-1.,1.]: sconce(x+s*1.262,6.595)
			signboard(x,11.345,.066,1.862,.416,MILL_NAME)
	for x: float in [10.02,19.013,34.631]:
		leader(x,grade(Vector2(-24.75,x))+.203,15.941)
	if not far:
		wall(9.381,UNDER,35.019,4.271,FLINT,.016,STONEWORK)
		box(22.2,4.278,.049,25.63,.129,.18,REDWOOD)
	side(-16.716,35.02)
	for k in 5:
		var x := (k-2)*3.1824
		var row := terrace.duplicate()
		row[0] = Vector4(4.46+.32*k,6.968+.053*k,1.444,.223)
		bay(x,3.1824,UNDER,16.17,row,CLAY,PANE,k+34)
		if not far and k in [1,3]: sconce(x+1.53,6.55)
	leader(-7.554,3.993,15.84)
	leader(7.554,5.553,15.84)
	# East return and the covered gallery adjoining the Peace Center plaza.
	side(-8.76,35.02,PI*.5)
	for k in 4:
		var row := terrace.duplicate()
		row[0] = Vector4(5.946,7.267,1.425,.18)
		bay((k+.5)*3.35,3.35,UNDER,16.17,row,FIRED,PANE,k+9)
	# Exposed strips above the adjoining roofs close the upper two sides.
	wall(13.4,14.661,25.64,16.17,FIRED)
	side(-16.716,9.38,PI)
	wall(-7.956,14.417,7.956,16.17,FIRED)
	side(-2.195,21.62)
	for k in 4:
		var row := [Vector4(7.168,9.828,1.48,.196),Vector4(11.031,13.858,1.48,.208)]
		bay((k-1.5)*3.2825,3.2825,UNDER,14.798,row,FIRED,PANE,k+71)
	side(4.37,21.62,PI*.5)
	for k in 6:
		bay((k+.5)*3.43167,3.43167,UNDER,14.788,[Vector4(10.03,13.799,1.59,.23)],FIRED,PANE,k+2)
	xf = Transform3D.IDENTITY
	# The flat roof, a parapet with a warm stone lip and two low roof lights.
	solid(Vector3(-16.716,(16.14+UNDER)*.5,22.2),Vector3(15.912,16.14-UNDER,25.64))
	solid(Vector3(-2.195,(14.79+UNDER)*.5,15.5),Vector3(13.13,14.79-UNDER,12.24))
	solid(Vector3(3.455,(14.79+UNDER)*.5,5.21),Vector3(1.83,14.79-UNDER,8.34))
	slab(Vector3(-24.672,16.14,9.38),Vector3(-8.76,16.14,9.38),
		Vector3(-8.76,16.14,35.02),Vector3(-24.672,16.14,35.02),Color("c8c5b3"),TIN)
	for sign_x: float in [-1.,1.]:
		var x := -16.716+sign_x*7.887
		for h: float in [15.13,15.768,16.194]:
			box(x,h,22.2,.27,.154,25.74,COPING if h>16. else HEART)
		if not far:
			for j in 32:
				box(x,15.564,9.82+j*.797,.345,.202,.345,CLAY)
	for h: float in [15.131,15.769,16.195]:
		box(-16.716,h,35.02,16.16,.154,.217,COPING if h>16. else HEART)
	box(-16.716,16.195,9.38,16.15,.154,.216,COPING)
	if not far:
		for j in 20:
			box(-24.14+j*.781,15.564,35.063,.349,.202,.217,CLAY)
		for j in 3:
			var z := 12.78+j*8.17
			box(-11.372,16.279,z,1.86,.279,2.467,ZINC)
			box(-11.372,16.439,z,2.,.101,2.63,SLATE)
			for i in 6:
				box(-11.372,16.503,z+(i-2.5)*.401,1.784,.071,.052,VERDIGRIS)
	# A second monitor turns through ninety degrees along the east arm.
	side(1.547,11.322,-PI*.5)
	gable(-10.282,10.298,-2.824,2.823,14.807,15.786,SLATE,CLAY,SLATES)
	clerestory(-5.33,8.476,-1.816,1.816,15.068,17.375)
	xf = Transform3D.IDENTITY
	slab(Vector3(-8.76,14.788,9.38),Vector3(-1.165,14.788,9.38),
		Vector3(-1.165,14.788,21.62),Vector3(-8.76,14.788,21.62),SLATE,TIN)
	solid(Vector3(STACK.x,11.761,STACK.y),Vector3(1.877,19.802,1.971))
	box(STACK.x,11.761,STACK.y,1.877,19.802,1.971,Color("963c29"),BOND)
	for h: float in [16.619,20.836,21.175,21.489]:
		var d := 2.036+(h-16.6)*.027
		box(STACK.x,h,STACK.y,d,.139,d+.089,HEART)
	box(STACK.x,21.612,STACK.y,2.132,.12,2.207,CLAY)
	if not far:
		box(STACK.x,21.679,STACK.y,1.461,.025,1.592,DARK_METAL)

func mill_office():
	# The smaller office turns another 31.68 degrees to address the bend.
	# Paired green sash windows sit inside three concentric courses of brick.
	var office := MILL.OFFICE
	xf = office
	solid(U*((UNDER+12.827)*.5),Vector3(9.122,12.827-UNDER,9.52))
	solid(Vector3(.031,13.619,-3.631),Vector3(2.44,1.178,3.072))
	for face in 4:
		var len_x := 9.122 if face%2==0 else 9.52
		var len_z := 9.52 if face%2==0 else 9.122
		var turn := Basis(U,face*PI*.5)
		xf = office*Transform3D(turn,turn.z*len_z*.5)
		var opening := len_x/5.
		for j in 5:
			var x := (j-2)*opening
			var door := face==2 and j==2
			var sashes := [Vector4(6.265,8.096,1.037,.5185),Vector4(9.929,11.594,1.038,.519)]
			if door: sashes[0] = Vector4(5.462,8.011,1.373,.6865)
			bay(x,opening,UNDER,12.818,sashes,CLAY,ENTRY if door else ROUND_HEAD,face*5+j)
			if far: continue
			if j in [0,1,3,4] and face!=3: coleus(x,6.206,1.21)
		if far: continue
		wall(-len_x*.5,UNDER,len_x*.5,5.403,FLINT,.011,STONEWORK)
		for y in [8.103,11.601]:
			for j in 4:
				var x := (j-1.5)*opening
				var outer := opening-1.035
				if face==2 and j in [1,2] and y<9.:
					outer -= .165
					x += signf(x)*.0825
				box(x,y-.048,.034,outer,.086,.126,ARCH)
				for i in 4:
					box(x+(i-1.5)*outer*.199,y-.181,.035,.068,.179,.119,FIRED)
		for j in 5:
			for shift: float in [-.374,.374]:
				box((j-2+shift)*opening,12.436,.053,.23,.265,.184,FIRED)
		for x in [-1.,1.]:
			box(x*(len_x*.5-.086),8.901,.029,.17,7.015,.107,FIRED)
			if face==2:
				sconce(x*1.01,7.752)
			elif face==0:
				leader(x*(len_x*.5-.249),5.075,12.594,.396)
		if face==2:
			signboard(1.51*opening,7.154,.073,.49,.591,OFFICE_NAME)
		elif face==1:
			signboard(-.49*opening,7.201,.074,.54,.641,OFFICE_NAME)
	xf = office
	box(0.,9.037,0.,9.299,.158,9.693,HEART)
	box(0.,9.17,0.,9.377,.085,9.755,ARCH)
	box(0.,12.681,0.,9.483,.197,9.929,REDWOOD)
	hip(0.,0.,10.798,11.193,13.012,15.339)
	# Hipped dormer facing Broad, staggered brick chimney behind it.
	box(.031,13.619,-3.631,2.44,1.178,3.072,BLUE_GREEN,.23)
	hip(.031,-3.613,2.784,3.469,14.162,14.923)
	side(.031,-5.167,PI,office)
	for x: float in [-.602,0.,.602]:
		panel(Vector3(x,13.661,.019),.494,.786,DARK_METAL,VENT,.14)
	xf = office
	solid(Vector3(-.893,15.462,-.064),Vector3(1.232,1.981,1.381))
	box(-.893,15.462,-.064,1.232,1.981,1.381,CLAY,BOND)
	for h: float in [15.954,16.348]:
		box(-.893,h,-.064,1.407,.167,1.527,HEART)
	if not far:
		box(-.893,16.465,-.064,1.207,.055,1.3,DARK_METAL)
	xf = Transform3D.IDENTITY

# Folded two-tone leaf planes, with lime tips on the upright leaves and
# burgundy faces on the trailing coleus under the office windows.
func leaf(at: Vector3,offset: Vector3,width: float,tint: Color):
	var m := at+offset*.493
	var across := Z.cross(offset).normalized()*width
	var tip := at+offset
	var ridge := m+Z*width*.36
	var a := m+across
	var b := m-across
	var base_uv := Vector2(0.,-1.)
	var tip_uv := Vector2(0.,1.)
	for edge: Vector3 in [a,b]:
		var left: bool = edge==a
		var normal := (ridge-at).cross(edge-at).normalized() if left else (edge-at).cross(ridge-at).normalized()
		tone(tint if left else tint.lightened(.067),0.,COLEUS)
		for point: Vector3 in ([at,edge,ridge,edge,tip,ridge] if left else [at,ridge,edge,ridge,tip,edge]):
			var uv := Vector2.ZERO
			if point==at: uv = base_uv
			elif point==tip: uv = tip_uv
			elif point==edge: uv = Vector2.RIGHT if left else Vector2.LEFT
			surface.set_uv2(uv)
			vertex(point,normal)
	surface.set_uv2(Vector2.ZERO)

func coleus(x: float,y: float,w: float):
	box(x,y-.139,.252,w,.262,.317,SPRUCE,.22)
	box(x,y-.045,.252,w+.089,.063,.375,BLUE_GREEN,.27)
	box(x,y+.022,.304,w-.02,.121,.249,Color("446330"))
	for i in 27:
		var q := Vector3(x+((i+.5)/27.-.5)*w,y+.016,.438)
		var d := Vector3(rng.randf_range(-.196,.196),rng.randf_range(.111,.31),rng.randf_range(.042,.179))
		if i%3==1: d.y *= -1.16
		leaf(q,d,.101,[Color("9bb13c"),Color("6e8938"),Color("803046"),Color("98423f")][i%4])

func shrub(a: Vector2,b: Vector2,parts: int,h: float):
	var old := xf
	for j in parts:
		var p := a.lerp(b,(j+.5)/parts)
		var height := h*rng.randf_range(.758,1.139)
		var center := Vector3(p.x,grade(p),p.y+rng.randf_range(-.09,.081))
		var width := a.distance_to(b)/parts*rng.randf_range(.708,1.01)
		var col: Color = [Color("446b41"),Color("447249"),Color("546e39"),Color("587f42")][j%4]
		xf = Transform3D(Basis(U,-a.angle_to_point(b)),center)
		# Rounded, overlapping masses with a dark skirt, faceted shoulders
		# and a few leaves curling out of the silhouette.
		var tip := U*height+Vector3(rng.randf_range(-.158,.172),0.,rng.randf_range(-.164,.166))
		var start := rng.randf_range(0.,TAU)
		var low: Array[Vector3] = []
		var mid: Array[Vector3] = []
		var crown: Array[Vector3] = []
		for k in 6:
			var angle := start+k*TAU/6.
			var v := Vector3(cos(angle)*width,0.,sin(angle)*.562)*rng.randf_range(.904,1.147)
			low.append(v*.842-U*.133)
			mid.append(v+U*height*rng.randf_range(.372,.64))
			crown.append(v*rng.randf_range(.604,.823)+U*height*rng.randf_range(.762,.951))
		for k in 6:
			var n := (k+1)%6
			slab(low[k],low[n],mid[n],mid[k],col.darkened(.253))
			triangle(mid[k],mid[n],crown[n],col)
			triangle(mid[k],crown[n],crown[k],col.lightened(.025))
			triangle(crown[k],crown[n],tip,col.lightened(.096))
			var side_dir := crown[k].direction_to(crown[n])
			var base := crown[k].lerp(crown[n],rng.randf_range(.111,.828))
			var out := Vector3(base.x,0.,base.z).normalized()
			var leaf_top := base+out*.085+U*rng.randf_range(.047,.157)
			var point := base+out*.139-U*.043
			var paint := col.lerp(Color("b9cc60"),rng.randf_range(.109,.523))
			if k%3==0 and j%3==0: paint = Color("efb786") if j%2 else Color("eee5bf")
			triangle(base-side_dir*.117,point,leaf_top,paint)
			triangle(point,base+side_dir*.117,leaf_top,paint.darkened(.131))
	xf = old

# Bronze handrails follow the grade between the west landing and the
# sign on Broad. Model each run with a continuous sloping contact plane.
func ramp_rail(a: Vector2,b: Vector2):
	var run := b.x-a.x
	var start := Vector3(a.x,grade(a)+1.021,a.y)
	var end := Vector3(b.x,grade(b)+1.021,b.y)
	var count := ceili(run/1.81)
	for i in range(count+1):
		var t := float(i)/count
		var cap := start.lerp(end,t)
		var foot := Vector3(cap.x,grade(a.lerp(b,t))-.025,cap.z)
		pipe(foot,cap,.033,SPRUCE)
		taper(foot+U*.059,foot+U*.141,.068,.051,6,BRONZE,.51)
	var dir := start.direction_to(end)
	pipe(start-dir*.112,end+dir*.112,.042,BRASS,7)
	pipe(start-U*.368,end-U*.368,.024,SPRUCE)
	var old := xf
	xf = Transform3D(Basis(Z,atan2(end.y-start.y,run)),(start+end)*.5-U*.485)
	solid(Vector3.ZERO,Vector3(start.distance_to(end)+.107,1.032,.079))
	xf = old

func grounds():
	xf = Transform3D.IDENTITY
	for section in [[-38.38,-31.617,9],[-25.248,-16.889,11],[-11.654,-5.488,8],[-3.131,2.472,7]]:
		shrub(Vector2(section[0],-4.194),Vector2(section[1],-4.194),section[2],.902)
	shrub(Vector2(-25.446,17.8),Vector2(-25.446,21.093),5,.784)
	shrub(Vector2(-25.446,26.117),Vector2(-25.446,32.752),8,.679)
	shrub(Vector2(-21.398,35.824),Vector2(-13.671,35.824),10,.972)
	ramp_rail(Vector2(-12.322,-4.887),Vector2(-4.31,-4.887))
	ramp_rail(Vector2(-12.322,-7.542),Vector2(-5.126,-7.542))
	# The doorway stands slightly above the pavement.
	box(-14.158,7.538,-3.816,2.933,.227,.954,FLINT)
	solid(Vector3(-14.158,7.538,-3.816),Vector3(2.933,.227,.954))

# Clip the convex paving pieces against the very same NW-SE triangles used
# by terrain.gd. The triangle list committed here becomes the walk collider.
func paving(points: Array,col: Color,finish: int,above: float):
	var bounds := Rect2()
	var source := PackedVector2Array()
	for q: Vector2 in points:
		var w := MILL.FRAME*Vector3(q.x,0.,q.y)
		var p := Vector2(w.x,w.z)
		bounds = Rect2(p,Vector2.ZERO) if source.is_empty() else bounds.expand(p)
		source.append(p)
	var lo := Vector2i(((bounds.position-corner)/pitch).floor())
	var hi := Vector2i(((bounds.end-corner)/pitch).ceil())
	tone(col)
	surface.set_uv2(Vector2(finish,0.))
	for x in range(lo.x,hi.x):
		for z in range(lo.y,hi.y):
			var a := corner+Vector2(x,z)*pitch
			var c := a+Vector2.ONE*pitch
			for b in [a+Vector2.RIGHT*pitch,a+Vector2.DOWN*pitch]:
				for clipped: PackedVector2Array in Geometry2D.intersect_polygons(source,PackedVector2Array([a,b,c])):
					var verts := PackedVector3Array()
					for q in clipped:
						var p := MILL.FRAME.affine_inverse()*Vector3(q.x,0.,q.y)
						p.y = grade(Vector2(p.x,p.z))+above
						verts.append(p)
					var normal := Vector3.ZERO
					for k in range(2,verts.size()):
						var p0 := verts[0]
						var p1 := verts[k-1]
						var p2 := verts[k]
						var n := (p2-p0).cross(p1-p0)
						if absf(n.y)<.000003: continue
						if normal==Vector3.ZERO: normal = n if n.y>0. else -n
						var face := [p0,p1,p2] if n.y>0. else [p0,p2,p1]
						for v: Vector3 in face:
							surface.set_uv(Vector2(v.x,v.z))
							vertex(v,normal)

# Give each approach a true opening in the outside brick course. Each
# junction names the next station, two fractions of the segment, the width
# of the approach and its route from the entrance towards the main walk.
func ribbon(line: Array,width: float,level: float,junctions := {},join_at := []):
	var strips := []
	for i in line.size():
		var p: Vector2 = line[i]
		var a: Vector2 = line[maxi(0,i-1)]
		var b: Vector2 = line[mini(line.size()-1,i+1)]
		var n := (a.direction_to(p)+p.direction_to(b)).normalized().orthogonal()
		var tangent := a.direction_to(p) if i>0 else p.direction_to(b)
		n /= maxf(.64,n.dot(tangent.orthogonal()))
		var h := width*.5
		strips.append([p-n*h,p-n*(h-.182),p+n*(h-.182),p+n*h])
	if not join_at.is_empty(): strips[-1] = join_at
	for j in range(1,strips.size()):
		var a: Array = strips[j-1]
		var b: Array = strips[j]
		var brick := Color("aa614a")
		paving([a[1],a[2],b[2],b[1]],Color("d7c7ac"),3,level)
		paving([a[0],a[1],b[1],b[0]],brick,1,level)
		if not junctions.has(j):
			paving([a[2],a[3],b[3],b[2]],brick,1,level)
			continue
		var branch: Array = junctions[j]
		var join := [a[3].lerp(b[3],branch[0]),a[2].lerp(b[2],branch[0]),
			a[2].lerp(b[2],branch[1]),a[3].lerp(b[3],branch[1])]
		paving([a[2],a[3],join[0],join[1]],brick,1,level)
		paving([join[2],join[3],b[3],b[2]],brick,1,level)
		var approach: Array = branch[3].duplicate()
		approach.append((join[1]+join[2])*.5)
		ribbon(approach,branch[2],level,{},join)

func promenade():
	xf = Transform3D.IDENTITY
	# Branches to the Loft, around the courtyard maple to the river door
	# and across the lawn to the lowest landing of the Peace stairs.
	ribbon(MILL.WALK,3.148,.073,{
		10: [.183,.844,2.608,[Vector2(-35.005,9.34),Vector2(-35.005,11.967),
			Vector2(-36.767,14.632),Vector2(-39.378,14.72)]],
		13: [.107,.674,2.648,[Vector2(-24.542,23.802),Vector2(-26.457,23.802),
			Vector2(-27.81,25.673),Vector2(-29.92,26.5)]],
		19: [.29,.86,2.576,[Vector2(-6.16,50.868)]]
	})
	# Connect both entrances on Broad to the existing sidewalk.
	ribbon([Vector2(-14.158,-11.734),Vector2(-14.158,-4.182)],2.93,.126,{
		1: [.568,.897,2.432,[Vector2(-2.734,-10.892),Vector2(-2.734,-7.472),
			Vector2(-4.093,-6.224)]]
	})
	ribbon([Vector2(-41.006,-15.252),Vector2(-39.736,-17.352)],2.314,.096)
