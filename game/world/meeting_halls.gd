extends RefCounted
## Greenville's small churches and schools. The compact city file preserves
## OSM building types but often omits the legacy flags and neighborhood IDs.
## Use accepted street-facing lots from tools/bake_community_sites.py.
const DATA := "res://data/content/community_sites.json"
const PAVILION := Vector2(-300.,919.7)

static func sites() -> Dictionary:
	var set_of_sites:={}
	for raw in JSON.parse_string(FileAccess.get_file_as_string(DATA)):
		var lot:Dictionary=raw
		for key in ["at","dir","curb","step"]:
			lot[key]=Vector2(lot[key][0],lot[key][1])
		lot.dir=lot.dir.normalized()
		lot.extent=Vector3(lot.extent[0],lot.extent[1],lot.extent[2])
		set_of_sites[int(lot.fid)]=lot
	return set_of_sites

# The porch, steps and shell must be on the same plane in both the CPU
# terrain and the GPU elevation map. Leave the rest of the yard on grade.
static func _level(terrain,c:Vector2,front:Vector2,span:Vector3,small:=false):
	var img:Image=terrain.img
	var h:float=terrain._base_height(c.x,c.y)
	var px:float=terrain.px
	var centre:=Vector2i((c-terrain.origin)/px)
	var radius:=ceili((span.length()+13.)/px)
	var side:=front.orthogonal()
	var edge:=7.3 if small else 13.1
	for j in range(maxi(0,centre.y-radius),mini(centre.y+radius+1,img.get_height())):
		for i in range(maxi(0,centre.x-radius),mini(centre.x+radius+1,img.get_width())):
			var diff:Vector2=terrain.origin+Vector2(i,j)*px-c
			var z:=diff.dot(front)
			var gap:=maxf(absf(diff.dot(side))-span.x,maxf(z-span.y,-span.z-z))
			if gap>=edge: continue
			var y:=lerpf(h,img.get_pixel(i,j).r,smoothstep(4.93,edge,gap))
			img.set_pixel(i,j,Color(y,0.,0.))

static func grade(terrain):
	if not terrain.img: return
	_level(terrain,PAVILION,Vector2.UP,Vector3(2.,3.,3.),true)
	for lot in sites().values():
		_level(terrain,lot.at,lot.dir,lot.extent*lot.scale)

static func outline(lot:Dictionary,margin:=.0) -> PackedVector2Array:
	var d:Vector2=lot.dir
	var w:Vector3=lot.extent*lot.scale
	var left:Vector2=d.orthogonal()*(w.x+margin)
	var back:Vector2=lot.at-d*(w.z+margin)
	var edge:Vector2=lot.at+d*(w.y+margin)
	return PackedVector2Array([back-left,edge-left,edge+left,back+left])

static func place(w,lot:Dictionary,bld:Dictionary,tile:Vector2i)->bool:
	var kind:String=lot.model
	var school:=kind=="school_1920s"
	if bld.type!=("school" if school else "church"): return false
	# Refuse a stale footprint number after a data rebuild.
	if not Geometry2D.is_point_in_polygon(lot.at,bld.pts): return false
	if not w._has("res://assets/v2/buildings/"+kind+".glb"): return false
	var xf:Transform3D=w._front_xf(lot.at,lot.dir)
	xf.basis=xf.basis.scaled(Vector3.ONE*lot.scale)
	var step:Vector2=lot.step
	var mouth:Vector2=lot.curb
	var side:Vector2=step.direction_to(mouth).orthogonal()*2.14
	w._index_poly(outline(lot,.7))
	w._index_poly(PackedVector2Array([step-side,step+side,mouth+side,mouth-side]))
	w.hall_sites[int(lot.fid)]=lot
	if not w.server:
		w._placeholder(kind,xf,lot.extent,Color.WHITE,"")
		if school: w.schools+=1
		else:
			w.churches+=1
			w.church_types[kind]=w.church_types.get(kind,0)+1
	# Hold the other wings of a large campus. Preserve the single
	# original window-seed draw regardless of the number of cut pieces.
	w.rng.randf()
	var after:int=w.rng.state
	for part in lot.wings:
		var wing:=PackedVector2Array()
		for v in part: wing.append(Vector2(v[0],v[1]))
		w._bcol[tile]=Color("a96043") if school else Color("ba825d")
		w._extrude(tile,wing,6.61 if school else 5.6)
	w.rng.state=after
	return true

# Lay the brick edge and stone flags on the actual approach grade. One
# stretch of flags shares a single mesh, including the angled curb ends.
static func walks(w):
	if w.server or w.hall_sites.is_empty(): return
	var flags: Array=[]
	var beds: Array=[]
	for lot in w.hall_sites.values():
		var a:Vector2=lot.step
		var b:Vector2=lot.curb
		var length:=a.distance_to(b)
		var n:=maxi(1,roundi(length/1.14))
		var half:=a.direction_to(b).orthogonal()*1.5
		var last:Vector3=w._at(a)
		for i in range(1,n+1):
			var p:=a.lerp(b,i/float(n))
			var v:Vector3=w._at(p)
			var mid:=a.lerp(b,(i-.5)/n)
			var axis:Vector3=(w._at(mid+half)-w._at(mid-half))/3.
			flags.append(Transform3D(Basis(axis,Vector3.UP,v-last),(last+v)*.5+Vector3.UP*.075))
			last=v
		if length<4.05 or w.in_carriageway(a+lot.dir*2.88,.73): continue
		beds.append(w._front_xf(a,lot.dir))
	for item in [["civic_flag",flags,122.],["civic_beds",beds,77.]]:
		var path:=("res://assets/v3/town/%s.res" if item[0]=="civic_beds" else "res://world/market/%s.res")%item[0]
		w._multimesh(item[0],path,item[1],"props",[0.,item[2],0.,6.,94.],load(path))
