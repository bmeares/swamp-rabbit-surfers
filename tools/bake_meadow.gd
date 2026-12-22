extends SceneTree
## Opaque folded grasses, ferns, black-eyed Susans and coneflowers.
## UV.x = flexibility at the tip, UV.y = flower head. Local metres.
## godot --headless --path game -s ../tools/bake_meadow.gd -- --write
const DIR := "res://world/market/"
const U := Vector3.UP
const Z := Vector3.BACK
const BLADE := [Color("709135"),Color("779c41"),Color("498043"),Color("597932"),Color("98a83e"),Color("a9ae4e")]
const STEM := Color("396333")
const ITEMS := ["grass_cluster_1","grass_cluster_2","grass_cluster_3","fern_cluster","wildflowers_black_eyed_susan","wildflowers_coneflower","winterberry","river_stone","switchgrass"]
var surf := SurfaceTool.new()
var rng := RandomNumberGenerator.new()
var flower := false

func _initialize():
	var ok := true
	for id in ITEMS.size():
		surf=SurfaceTool.new()
		surf.begin(Mesh.PRIMITIVE_TRIANGLES)
		rng.seed=2861+393*id
		match id:
			0,1,2: grass(id)
			3: ferns()
			4,5: flowers(id==5)
			6: shrub()
			7: riprap()
			8: sedges()
		surf.index()
		var mesh:=surf.commit()
		var triangles:=mesh.surface_get_array_index_len(0)/3
		print("MEADOW ",ITEMS[id]," triangles=",triangles," bounds=",mesh.get_aabb())
		ok=ok and triangles<500 and triangles>18
		if "--write" in OS.get_cmdline_user_args():
			ok=(ResourceSaver.save(mesh,DIR+ITEMS[id]+".res",ResourceSaver.FLAG_COMPRESS)==OK) and ok
	quit(0 if ok else 1)

func vertex(p: Vector3,n: Vector3,tint: Color):
	surf.set_normal(n.normalized())
	surf.set_uv(Vector2(clampf(p.y*1.63,0.,1.),1. if flower else 0.))
	surf.set_color(tint.srgb_to_linear())
	surf.add_vertex(p)

func triangle(a: Vector3,b: Vector3,c: Vector3,n: Vector3,paint: Color):
	vertex(a,n,paint)
	vertex(b,n,paint)
	vertex(c,n,paint)

func grass(id: int):
	var patches: int=[4,6,8][id]
	for i in patches:
		var a := i*2.39996+.314
		var distance := sqrt(float(i)/patches)
		var p := Vector3(cos(a)*1.063,0,sin(a)*.659)*distance
		var size := rng.randf_range(.185,.298)*(1.-.473*distance+.136*id)
		tuft(p,size,6+id,i)

func tuft(start: Vector3,size: float,num: int,offset: int):
	for k in num:
		var axis := Z.rotated(U,float(k+offset)*2.39996)
		var side := axis.cross(U)*size*rng.randf_range(.049,.125)
		var base := start+axis*size*rng.randf_range(.038,.62)-U*.106
		var height := size*rng.randf_range(.61,1.39)
		var high := base+U*(height+.1)
		var tip := high+axis*size*rng.randf_range(.14,1.08)
		var fold := high.lerp(tip,.21)-U*height*.362
		var n := (axis+U*.99).normalized()
		var paint:Color=BLADE[(k+offset)%BLADE.size()]
		var shade := paint.darkened(.36)
		var edge := side * .83
		# A tapering ribbon with an arched middle. Each segment shares its edge.
		vertex(base-side,n,shade)
		vertex(fold-edge,n,paint)
		vertex(fold+edge,n,paint.darkened(.05))
		vertex(base-side,n,shade)
		vertex(fold+edge,n,paint.darkened(.05))
		vertex(base+side,n,shade)
		vertex(fold-edge,n,paint)
		vertex(tip,n,paint.lightened(.111))
		vertex(fold+edge,n,paint.darkened(.05))
	if offset%2:
		# Low sprays taper into the grass instead of ending at a hard edge.
		for i in 5:
			var ray:=Z.rotated(U,(i+.48)*TAU/5.)
			var p:=start+ray*size*.517
			var q:=p+ray*size*.467+U*size*.382
			var w:=ray.cross(U)*size*.159
			triangle(p-U*.06,q+w,q-w,U,BLADE[(i+offset)%4])
			triangle(q-w,q+w,q+ray*size*.423+U*.008,U,BLADE[(i+offset)%4])

func stem(a: Vector3,b: Vector3,r: float):
	var x:=Vector3.RIGHT*r
	for j in 3:
		var z:=x.rotated(U,2.*PI/3.)
		var n := (x+z).normalized()
		triangle(a+x,b+x,b+z,n,STEM)
		triangle(a+x,b+z,a+z,n,STEM)
		x=z

func flowers(purple: bool):
	for k in 4: tuft(Z.rotated(U,k*2.4)*(.132*k),.235,5,k)
	for i in 7:
		var d:=Z.rotated(U,2.4*i+.06)
		var p:=d*sqrt(float(i))*.289-U*.077
		var height: float = [.82,.516,.679,.731,.435,.559,.48][i] if purple else [.725,.463,.603,.488,.591,.354,.435][i]
		var center:=p+U*height+d*.088
		var n:=(U+d*rng.randf_range(.69,1.96)).normalized()
		stem(p,center,.009)
		for k in 4:
			var axis:=d.rotated(U,k*2.148)
			var origin:=p.lerp(center,.31+.132*k)
			var w:=axis.cross(U)*.049
			var tip:=origin+U*.074+axis*.139
			triangle(origin,tip+w*.16,origin+axis*.065+w+U*.045,U+axis*.341,BLADE[(k+i)%4])
			triangle(origin,tip,origin+axis*.067-w+U*.036,U+axis*.449,BLADE[(k+i+1)%4])
		var width := rng.randf_range(.112,.15) if purple else rng.randf_range(.092,.132)
		var col := Color("e66572").lerp(Color("ffadc1"),rng.randf()*.85) if purple else Color("ffab13").lerp(Color("ffe358"),rng.randf())
		flower=true
		var x:=n.cross(d).normalized()
		for j in 8:
			var z:=x.rotated(n,TAU/8.)
			var petal:=(x+z).normalized()
			var side:=petal.cross(n)
			var base:=center+petal*width*.113
			var span:=width*rng.randf_range(.883,1.127)
			var l:=base+(petal*.704-side*.243)*span
			var r:=base+(petal*.737+side*.248)*span
			var tip:=base+(petal-n*(.331 if purple else .087))*span
			triangle(base,l,r,n,col.darkened(.045))
			triangle(l,r,tip,n+petal*.312,col.lightened(.102))
			triangle(center+x*width*.354,center+z*width*.354,center+n*width*(.473 if purple else .29),n+petal,
				Color("ce6311") if purple else Color("543526"))
			x=z
		flower=false

func ferns():
	for i in 9:
		var d:=Z.rotated(U,i*2.39996)
		var h:=rng.randf_range(.339,.674)
		var span:=rng.randf_range(.309,.683)
		var p:=d*.07-U*.068
		var last:=p
		for k in 7:
			var v:=(k+1)/7.
			var q:=p+d*v*span+U*h*sin(v*2.091)
			var w:=sin(v*2.59)*.155
			var c: Color=BLADE[(i+k)%4]
			var side:=d.cross(U)
			var n:=(U-d*cos(v*1.9)).normalized()
			triangle(last-side*.016,last+side*.016,q+d*.053,n,c)
			for s in [-1.,1.]:
				var tip:Vector3=q+side*s*w+d*.064+U*.036
				triangle(last,tip,q,n,c)
				triangle(tip,q,q+d*.066,n,c.lightened(.062))
			last=q
		var dir:=last+d*.153-U*.053
		triangle(last-d.cross(U)*.038,last+d.cross(U)*.038,dir,U,BLADE[i%4])


# Compact masses with broken edges. World space scatter varies the size, tilt
# and grouping of the plants and boulders, never the player's collision shape.
const BANK_LEAVES := [Color("365e2e"),Color("4c772e"),Color("638a37"),Color("819a41"),Color("a1ae55")]
const SANDSTONE := [Color("bf956b"),Color("d9b484"),Color("a58370"),Color("c09f80"),Color("ae8664")]

func mound(at: Vector3, radii: Vector3, paint: Color, segments: int, stone := false):
	var top := at + (U + Z * rng.randf_range(-.23,.17)) * radii
	var last := PackedVector3Array()
	var dirs := PackedVector3Array()
	for j in segments:
		var ray := Z.rotated(U,(j+rng.randf_range(-.14,.14))*TAU/segments)
		dirs.append(ray * rng.randf_range(.88,1.14))
	for band in 3:
		var ring := PackedVector3Array()
		var radius: float = ([.72,1.,.74] if stone else [.53,1.,.65])[band]
		var elevation: float = ([-1.,.27,.80] if stone else [-1.,.14,.70])[band]
		for ray in dirs:
			ring.append(at+(ray*radius+U*(elevation+rng.randf_range(-.11,.115)))*radii)
		if band > 0:
			for j in segments:
				var k: int=(j+1)%segments
				var n := ((dirs[j]+dirs[k])*.5+U*(.36 if band==1 else 1.09)).normalized()
				var light := paint.lightened(rng.randf_range(.036,.11))
				var base := light.darkened(.342 if band==1 else .071)
				if stone:
					n = (ring[j]-last[j]).cross(last[k]-last[j]).normalized()
					if n.dot(dirs[j])<0: n=-n
				vertex(last[j],n,base)
				vertex(ring[j],n,light)
				vertex(ring[k],n,light)
				vertex(last[j],n,base)
				vertex(ring[k],n,light)
				vertex(last[k],n,base)
		last=ring
	for j in segments:
		var n := ((dirs[j]+dirs[(j+1)%segments])*.15+U).normalized()
		triangle(last[j],top,last[(j+1)%segments],n,paint.lightened(.12))

func shrub():
	# Several overlapping crowns on a root ball sunk into the sloping bank.
	mound(U*.22,Vector3(.57,.78,.54),BANK_LEAVES[0],7)
	for k in 5:
		var out := Z.rotated(U,k*2.4)
		var r := rng.randf_range(.343,.51)
		var center := out*.366 + U*(.21+.246*float(k%3)/2.)
		var tint: Color = BANK_LEAVES[(k+1)%3]
		mound(center,Vector3(r,r*rng.randf_range(1.2,1.56),r),tint,6)
		for j in 11:
			var axis := Z.rotated(U,j*2.39996+k)
			var normal := (U*rng.randf_range(.22,2.8)+axis).normalized()
			var middle := center+normal*Vector3(1.,1.49,1.)*r
			var side := axis.cross(U)*rng.randf_range(.08,.14)
			var dir := (axis+U*rng.randf_range(.0,.9))*.15
			var paint: Color = BANK_LEAVES[rng.randi_range(1,4)]
			triangle(middle-side,middle+side,middle+dir,normal,paint)
			triangle(middle-side,middle+side,middle-normal*.23,normal,paint.darkened(.14))
	# Branches visible from below the rail.
	for j in 5:
		var p := Z.rotated(U,j*TAU/5.)*.305+U*.4
		var ab := Z.rotated(U,j*TAU/5.+PI*.5)*.044
		triangle(-U*.32-ab,p,-U*.32+ab,p,Color("68543a"))

func riprap():
	mound(-U*.022,Vector3(.382,.381,.481),SANDSTONE[1],7,true)
	mound(Vector3(.31,-.054,-.238),Vector3(.241,.24,.186),SANDSTONE[3],6,true)
	mound(Vector3(-.233,.018,.339),Vector3(.216,.173,.214),SANDSTONE[4],5,true)

func sedges():
	for j in 5:
		var at := Z.rotated(U,2.4*j)*.194
		tuft(at,rng.randf_range(.295,.582),9,j)
