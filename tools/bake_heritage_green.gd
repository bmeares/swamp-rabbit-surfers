extends "res://../tools/bake_greenville_walks.gd"
## Footways across the two halves of Heritage Green. Rebuild alongside
## bake_greenville_walks when a museum or its grading changes.
## godot --headless --path game -s ../tools/bake_heritage_green.gd -- --write
const GREEN = preload("res://world/heritage_green.gd")
const PORCELAIN := Color("e8d6b1")
const OLD_BRICK := Color("ab5239")
const VIRIDIAN := Color("356858")
const EARTH := Color("7d5942")
const MINT := Color("87aa6c")
var center:Vector2

func generate():
	city = load("res://world/world_builder.gd").new()
	city.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(city.world_json)
	city.terrain = load("res://world/terrain.gd").new(true)
	city.prepare_ground_raster(false)
	px=city.terrain.px
	zero=city.terrain.origin
	paving.shader=load(DEST+"walkway.gdshader")
	material.shader=load(DEST+"ironwork.gdshader")
	for west in [true,false]:
		center=GREEN.WEST if west else GREEN.EAST
		var name:="green_west" if west else "green_east"
		site=Transform3D(Basis.IDENTITY,Vector3(center.x,24.,center.y))
		inv=site.affine_inverse()
		for garden in [false,true]:
			surface=SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			xf=Transform3D.IDENTITY
			rng.seed=444
			if garden: landscape(west)
			else: promenade(west)
			surface.index()
			var mesh:=surface.commit()
			mesh.surface_set_material(0,material if garden else paving)
			var count:=mesh.surface_get_array_index_len(0)/3
			var label:=name+("_garden" if garden else "_walk")
			print("GREEN ",label," faces ",count," ",mesh.get_aabb())
			valid=valid and count>0 and count<29500
			if "--write" in OS.get_cmdline_user_args() and valid:
				valid=ResourceSaver.save(mesh,DEST+label+".res",ResourceSaver.FLAG_COMPRESS)==OK
	city.terrain.free()
	city.free()
	quit(int(not valid))

func promenade(west:bool):
	for i in GREEN.BENCHES.size():
		var row:Array=GREEN.BENCHES[i]
		if west!=(i<5): continue
		var point:Vector2=row[0]-center
		var axis:=Vector2.RIGHT.rotated(-row[1])
		tape(point-axis*2.23,point+axis*2.23,3.17,PAVER,BRICKS,.106)
		tape(point-axis*2.07,point+axis*2.07,2.96,BUFF,FLAG,.109)
	var side:=-1. if west else 1.
	for crossing:Vector2 in GREEN.CROSSINGS:
		var across:Vector2=GREEN.ACROSS*side
		var start:Vector2=crossing-center+across*GREEN.KERB
		var end:Vector2=crossing-center+across*6.60
		tape(start,end,3.06,PORCELAIN,SLAB,.115)
		tape(start+across*.06,start+across*.48,3.06,OLD_BRICK,BRICKS,.122)
	var routes:Array=GREEN.WEST_LINKS if west else GREEN.EAST_LINKS
	for i in routes.size():
		var row:Array=routes[i]
		var a:Vector2=row[0]-center
		var b:Vector2=row[1]-center
		var width:float=row[2]
		var major:bool=row[3]
		var level:float=(.119 if major else .111)+float(i%3)*.002
		var d:=a.direction_to(b)
		# Let all paths meet neatly at their mitres. Brick bands stop
		# just inside the round courts, before the first star point.
		if not major:
			oval(a,width*.5,width*.5,BUFF,FLAG,level-.002,14)
			oval(b,width*.5,width*.5,BUFF,FLAG,level-.002,14)
		tape(a,b,width,PORCELAIN if major else AGGREGATE,SLAB if major else FLAG,level)
		if major:
			var delta:=.33 if width>5. else .213
			for sign_dir:float in [-1.,1.]:
				var offset:=d.orthogonal()*sign_dir*(width-delta)*.5
				tape(a+offset,b+offset,delta,OLD_BRICK,BRICKS,level+.003)
				if width>4.:
					offset-=d.orthogonal()*sign_dir*(delta+.07)
					tape(a+offset,b+offset,.07,SAND,PLAIN,level+.004)
	var nodes:Array=GREEN.WEST_CIRCLES if west else GREEN.EAST_CIRCLES
	for i in nodes.size():
		var row:Array=nodes[i]
		wheel(row[0]-center,row[1],i+int(not west)*2)

# A ring of fired brick, a compass and a little four-leaf brass rosette.
# Everything is cut into the same 4 m elevation triangles as the paths.
func wheel(p:Vector2,r:float,phase:int):
	# At Hughes the existing curbside footway is 16 cm above terrain.
	# Let it run underneath the inset instead of through the compass.
	if (p+center).is_equal_approx(GREEN.LIBRARY):
		xf=Transform3D(Basis.IDENTITY,U*GREEN.CROSSOVER)
	oval(p,r,r,OLD_BRICK,BRICKS,.131,32)
	oval(p,r-.29,r-.29,PORCELAIN,FLAG,.134,32)
	oval(p,r-.49,r-.49,PEACH if phase%2 else BLUSH,BRICKS,.137,32)
	var radius:=r*.47
	oval(p,radius+.21,radius+.21,PORCELAIN,SLAB,.14)
	oval(p,radius+.092,radius+.092,VIRIDIAN,PLAIN,.143)
	oval(p,radius,radius,BUFF,FLAG,.146)
	for k in 8:
		var v:=Vector2.from_angle(k*PI/4.+.42242)
		var cross:=v.orthogonal()
		var end:=radius*(.67 if k%2 else .936)
		var c:=p+v*.27*radius
		var edge:=cross*radius*.139
		pad([p,c+edge,p+v*end],VIRIDIAN if k%2==0 else PAVER,PLAIN,.149)
		pad([p,p+v*end,c-edge],SEA if k%2==0 else SUN,PLAIN,.149)
		var m:=p+v*(r-.40)
		pad([m-v*.09,m+cross*.28,m+v*.09,m-cross*.28],VIRIDIAN,PLAIN,.15)
	oval(p,radius*.245,radius*.245,VIRIDIAN,PLAIN,.152,16)
	oval(p,radius*.163,radius*.163,GOLD,PLAIN,.155,16)
	xf=Transform3D.IDENTITY

func reading_lamp(at:Vector3,dir:float,detail:bool):
	xf=Transform3D(Basis(U,dir),at)
	rise(Vector3.ZERO,[[-.22,.216],[.113,.216,IRON],[.168,.202,BRASS],[.314,.143,IRON],
		[.475,.113,VIRIDIAN],[2.74,.067,IRON],[2.82,.139,BRASS],[2.93,.257,IRON],
		[3.48,.318,CREAM],[3.51,.389,VIRIDIAN],[3.62,.367,IRON],[3.83,.103,VIRIDIAN],[3.98,.018,GOLD]],8)
	taper(U*2.924,U*3.475,.248,.323,8,CREAM,.22,1.82)
	for i in 4:
		var d:=X.rotated(U,PI/2.*i+PI*.25)
		pipe(d*.243+U*2.93,d*.323+U*3.5,.026,IRON,5)
	if detail:
		# Enamel hanging pennant with a dogwood emblem.
		var axis:=Vector3(.64,0,0)
		for height in [1.33,2.56]: pipe(U*height,U*height+X*1.06,.031,BRASS)
		var ink:=VIRIDIAN if dir>1. else BRICK
		plank(axis+U*1.95,Vector3(.69,1.204,.029),ink)
		for height:float in [1.445,1.515,2.426]:
			plank(axis+U*height,Vector3(.66,.027,.041),GOLD)
		for k in 4:
			var leaf:=Vector3(.144,0,0).rotated(Z,PI*(k*.5+.25))
			sphere(axis+leaf+U*2.01,Vector3(.112,.116,.046),CREAM,5)
		sphere(axis+U*2.01,Vector3(.082,.082,.082),GOLD,5)
	xf=Transform3D.IDENTITY

func landscape(west:bool):
	for i in GREEN.LIGHTS.size():
		if west!=(i<9):continue
		var q:Vector2=GREEN.LIGHTS[i]-center
		reading_lamp(grade(q,.087),[.69,1.096,-.94,-.42,1.84][i%5],i%2==0)
	# Low, staggered beds flank the bench backs. The two paths that
	# cross the green stay open to the width of an adaptive trishaw.
	for i in GREEN.BENCHES.size():
		if west!=(i<5):continue
		var row:Array=GREEN.BENCHES[i]
		var axis:=Vector2.RIGHT.rotated(-row[1])
		var p:Vector2=row[0]-center+axis.orthogonal()*1.19
		bed(grade(p-axis*2.17,.062),grade(p+axis*2.17,.062),.464,7)
