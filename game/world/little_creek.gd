extends RefCounted
## SRT Green Line, Little Creek at Delta Drive. OSM 58670744, Greenville
## County IFB 26001 and RFP 27001 §3.1 (Little Creek railing reference).
## Keep line 71's graded Terrain3D contact, dashed asphalt and both shoulders.
const SEGMENT := Vector2(25.7,114.5)
const CENTER := Vector2(-3854.7,-6316.5) + SEGMENT*.125
const HALF := 8.5
const RAIL := 2.54 # 2 m to the paint, .4 m capsule clearance, .09 m half guard
const STEEL := Color("945b40")
const CAP := Color("aa6944")
const BASE := Color("624338")
const STONE := Color("b9ac9b")

# Greenville County hydrography, LITTLE CREEK (831). Fit the center bend
# and the short rail alignment to the City's 2026 Pictometry at Delta Dr.
const CREEK := [Vector2(-3823.6,-6327.2), Vector2(-3834.7,-6314.8),
	Vector2(-3837.8,-6309.8), Vector2(-3841.7,-6304.7), Vector2(-3844.5,-6302.5),
	Vector2(-3849,-6300.9), Vector2(-3855.4,-6299.2), Vector2(-3857.8,-6297.3),
	Vector2(-3861.6,-6291.7), Vector2(-3865.5,-6288.8), Vector2(-3870.7,-6276.8),
	Vector2(-3877.2,-6269.6)]
const BOUNDS := Rect2(-3883,-6333,65,69)

static func channel(p: Vector2, margin := .6) -> bool:
	if OS.has_feature("web"): return false
	var width := 2.3+margin
	for i in CREEK.size()-1:
		if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,CREEK[i],CREEK[i+1])) < width*width:
			return true
	return false

# Keep verge flowers and litter out of the four panel faces.
static func apron(p: Vector2) -> bool:
	if OS.has_feature("web"): return false
	var axis := SEGMENT.normalized()
	return (absf((p-CENTER).dot(axis)) < 11.2 and absf((p-CENTER).cross(axis)) < 4.5) or channel(p)

static func build(w):
	# Short chords keep this narrow ribbon over the 4 m DEM triangles. Give it
	# the same ripple shader as the Reedy without sampling that river's 14 m bed.
	var points := PackedVector2Array([CREEK[0]])
	for i in CREEK.size()-1:
		var count := ceili(CREEK[i].distance_to(CREEK[i+1])/1.5)
		for j in count: points.append(CREEK[i].lerp(CREEK[i+1],(j+1.)/count))
	w._ribbons("water",[points],3.6,w.Y.water,w.COL.water)

	var axis := SEGMENT.normalized()
	var side := axis.orthogonal()
	var a := CENTER - axis*HALF
	var b := CENTER + axis*HALF
	var p := Vector3(a.x,w.surface_y(a,true)+w.Y.trail,a.y)
	var q := Vector3(b.x,w.surface_y(b,true)+w.Y.trail,b.y)
	var key: Vector2i = w._tkey(CENTER)
	if not w._bridge_rail_meshes.has(key):
		var mesh := SurfaceTool.new()
		mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
		w._bridge_rail_meshes[key] = mesh
	var st: SurfaceTool = w._bridge_rail_meshes[key]
	# The slab tucks just under the trail, above the two gravel verges.
	_box(w,st,p.lerp(q,.5)-Vector3.UP*.18,q-p,Vector3(5.42,.29,2.*HALF),STONE)
	for sign_x: float in [-1.,1.]:
		var out := Vector3(side.x,0,side.y)*sign_x
		var start := p+out*RAIL
		var finish := q+out*RAIL
		_guard(w,st,start,finish)
		_box(w,st,start.lerp(finish,.5)+out*.07-Vector3.UP*.12,q-p,Vector3(.26,.35,2.*HALF),BASE)
		for i in 11:
			var post := start.lerp(finish,i*.1)
			_box(w,st,post+Vector3.UP*.62,q-p,Vector3(.11,1.2,.11),STEEL)
			_box(w,st,post+Vector3.UP*.073,q-p,Vector3(.2,.07,.23),CAP)
		for end: Vector3 in [start,finish]:
			var away := (q-p).normalized() * (-1. if end == start else 1.)
			var tip := end+(out+away)*1.55
			_guard(w,st,end,tip,(away-out).normalized())
			_box(w,st,tip+Vector3.UP*.47,tip-end,Vector3(.14,1.45,.14),STEEL)
			_box(w,st,end.lerp(tip,.5)-Vector3.UP*.36,tip-end,Vector3(.45,.75,2.54),STONE)

static func _box(w,st: SurfaceTool,at: Vector3,dir: Vector3,size: Vector3,color: Color):
	st.set_color(color.srgb_to_linear())
	w._bridge_box_add(st,at,dir,size)

static func _guard(w,st: SurfaceTool,a: Vector3,b: Vector3,face := Vector3.ZERO):
	var run := b-a
	var mid := (a+b)*.5
	var length := run.length()
	var shape := BoxShape3D.new()
	shape.size = Vector3(.18,1.65,length+.08)
	w._collide(shape,Transform3D(Basis.looking_at(run),mid+Vector3.UP*.45))
	_box(w,st,mid+Vector3.UP*1.22,run,Vector3(.165,.11,length+.13),CAP)
	if face == Vector3.ZERO:
		for i in 6:
			_box(w,st,mid+Vector3.UP*(.21+i*.178),run,Vector3(.065,.052,length),STEEL)
		return
	_box(w,st,mid+Vector3.UP*.61,run,Vector3(.062,1.15,length),STEEL)
	_box(w,st,mid+Vector3.UP*.115,run,Vector3(.1,.1,length),BASE)
	# A simple hare in relief on the four angled weathering-steel panels.
	var rabbit := PackedVector2Array([Vector2(-.68,-.22),Vector2(-.39,-.08),Vector2(-.58,-.04),
		Vector2(-.62,.05),Vector2(-.53,.11),Vector2(-.43,.06),Vector2(-.26,.18),Vector2(-.06,.19),
		Vector2(.19,.12),Vector2(.285,.19),Vector2(.025,.31),Vector2(-.04,.4),Vector2(.07,.39),
		Vector2(.31,.27),Vector2(.19,.46),Vector2(.29,.43),Vector2(.41,.265),Vector2(.525,.23),
		Vector2(.64,.11),Vector2(.63,.055),Vector2(.575,.01),Vector2(.39,.005),
		Vector2(.24,-.06),Vector2(.55,-.21),Vector2(.66,-.29),Vector2(.48,-.28),Vector2(.08,-.15),
		Vector2(-.21,-.17),Vector2(-.33,-.13),Vector2(-.54,-.27),Vector2(-.7,-.28)])
	# Both hares run toward the path. Keep the winding facing the approach.
	var across := run.normalized()
	for x: float in [-.89,.89]:
		for y: float in [.27,.99]:
			_box(w,st,mid+across*x+Vector3.UP*y+face*.035,run,Vector3(.019,.044,.044),STONE)
	var indices := Geometry2D.triangulate_polygon(rabbit)
	if across.cross(Vector3.UP).dot(face) < 0.: indices.reverse()
	st.set_color(Color("ffdfac").srgb_to_linear())
	for i in indices:
		st.add_vertex(mid+face*.045-across*rabbit[i].x*.91+Vector3.UP*(.61+rabbit[i].y*.96))
	_box(w,st,mid+face*.054-across*.435+Vector3.UP*.742,run,Vector3(.009,.045,.045),BASE)

# Join the existing seasonal bank MultiMeshes. The thickets close over the
# stream at the bends, where it leaves the crossing.
static func banks(w,groups: Dictionary,small: bool):
	var r := RandomNumberGenerator.new()
	r.seed = 58670744
	var axis := SEGMENT.normalized()
	w._along([CREEK],1.78 if small else 1.13,func(p: Vector2,n: Vector2):
		var edge := minf(p.distance_to(CREEK[0]),p.distance_to(CREEK[-1]))
		var dist := p.distance_to(CENTER)
		for side: float in [-1.,1.]:
			var plant := func(id: String,offset: float,scale: float):
				var at := p + n*side*offset
				# Keep even the broadest wind-blown leaves outside the guard.
				var radius := scale*(.56 if id == "river_stone" else 1.05)
				if absf((at-CENTER).cross(axis)) < 2.8+radius: return
				w._bank_piece(groups[id],at,scale,r)
			if edge < 4.:
				plant.call("winterberry",r.randf_range(.1,1.25),r.randf_range(1.4,2.2))
			if dist < 9.5 or r.randf() < .26:
				plant.call("river_stone",r.randf_range(1.14,2.08),r.randf_range(.82,1.65))
			if r.randf() < .63:
				plant.call("switchgrass",r.randf_range(1.69,2.3),r.randf_range(.84,1.34))
			if r.randf() < .17 or (dist < 9. and r.randf() < .32):
				plant.call("winterberry",r.randf_range(2.36,3.74),r.randf_range(.95,1.68))
	)
	# Cover the round cap from the meadow side too, even on the sparse tier.
	for i in [0,-1]:
		var tip: Vector2 = CREEK[i]
		var along := tip.direction_to(CREEK[1 if i == 0 else -2])
		for k in range(-2,3):
			var at := tip + along.orthogonal()*k*.98 - along*r.randf_range(.5,1.25)
			w._bank_piece(groups.winterberry,at,r.randf_range(1.65,2.12),r)
	# The curved line of boulders in the NE clearing and the riprap by the
	# opposite wing, measured along and across the railbed in the aerial.
	for mark: Vector2 in [Vector2(-15.6,3.55),Vector2(-15.7,4.49),Vector2(-14.9,6.04),
		Vector2(-13.5,6.32),Vector2(-12.2,6.75),Vector2(-11.3,7.2),Vector2(-10.5,8.12),
		Vector2(-9.7,5.85),Vector2(-8.8,4.5),Vector2(7.7,3.75),Vector2(8.36,4.86),
		Vector2(8.6,5.9),Vector2(10.76,4.5)]:
		var at := CENTER + axis*mark.x + axis.orthogonal()*mark.y
		w._bank_piece(groups.river_stone,at,r.randf_range(.89,1.32),r)
