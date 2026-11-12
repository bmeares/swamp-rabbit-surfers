extends Node3D
# Round-owned, bounded race road. The authoritative profile is pure data;
# every peer draws and collides the same continuous ribbon exactly once.
const ROUTES=preload("res://party/racing_routes.gd")
const LAYER:=16384
const ROAD_WIDTH:=12.0 # the published profile's base road width (pinches narrow it, rooftop runs widen it)
# The city lease (race_track_lease.gd reads track.WIDTH) clears this whole band:
# the widest road (2 x ROOF_OUTER) plus a canopy margin, so no city tree, lamp
# or prop stands on the road, the roof lanes or the leap arcs between roofs.
const WIDTH:=24.0
const CLEARANCE:=.42
const FENCE_HEIGHT:=32.0 # invisible containment (b93): the host's own height limit (greenville_racing._on_course); a three-Jump-stack BMX reaches 27.3 m off the 11.2 m blocks
const BARRIER_HEIGHT:=.75
const BARRIER_DEPTH:=.35
const CELL:=24.0
var data: Dictionary={}
var center: Array[Vector3]=[]
var left: Array[Vector3]=[]
var right: Array[Vector3]=[]
var half: PackedFloat32Array=PackedFloat32Array()    # drivable half width per station (pinches)
var bank_tan: PackedFloat32Array=PackedFloat32Array() # tan(bank) per station, + lowers the left of travel
var lateral: Array[Vector3]=[]                        # unit left-of-travel per station
var roofs: Array[Dictionary]=[]                       # rooftop ramps/blocks (racing_routes.roof_elements)
var _grid: Dictionary={}
var _faces:=PackedVector3Array()
var _raised_faces: Dictionary={}
var builds:=0
var bounds:=Rect2()

static func profile(party: Node,course: String) -> Dictionary:
	var planar:=ROUTES.centerline(course,2.0)
	var world: Node=party.main.get_node_or_null("World") if is_instance_valid(party.main) else null
	var heights: Array[float]=[]
	var last:=NAN
	var width_total:=ROUTES.length(planar);var along:=0.0
	for i in planar.size():
		var p: Vector2=planar[i]
		var y: float=(party._ground(p)-Vector3.UP*1.2).y
		if world and world.has_method("ground_y"): y=world.ground_y(p,course=="unity",true,last)
		last=y
		var tangent: Vector2=(planar[(i+1)%planar.size()]-planar[posmod(i-1,planar.size())]).normalized()
		if world and is_instance_valid(world.get("terrain")):
			# Clear the terrain across the full width here (rooftop runs are wider).
			var edge_half:=ROUTES.half_width(course,along/width_total,ROAD_WIDTH)+.1
			for offset: float in [-edge_half,-edge_half*.5,0.0,edge_half*.5,edge_half]:
				var q:=p+tangent.orthogonal()*offset
				y=maxf(y,world.terrain.height(q.x,q.y))
		along+=p.distance_to(planar[(i+1)%planar.size()])
		heights.append(y+CLEARANCE)
	# A conservative grade envelope clears the city terrain across the whole
	# width without a sharp pavement/bridge or terrain-cell step.
	for _pass in 8:
		for i in planar.size():
			for step: int in [-1,1]:
				var j:=posmod(i+step,planar.size())
				heights[j]=maxf(heights[j],heights[i]-planar[i].distance_to(planar[j])*.12)
	# Smooth road-wide rollers are part of the authoritative road itself.
	# They lift above the terrain envelope; every peer uses these same heights.
	var planar_total:=ROUTES.length(planar);var walked:=0.0
	for i in planar.size():
		heights[i]+=ROUTES.hill_height(course,walked/planar_total)
		walked+=planar[i].distance_to(planar[(i+1)%planar.size()])
	var points: Array[Vector3]=[];var cumulative: Array[float]=[0.0];var total:=0.0
	for i in planar.size():points.append(Vector3(planar[i].x,heights[i],planar[i].y))
	for i in points.size():
		total+=points[i].distance_to(points[(i+1)%points.size()])
		if i<points.size()-1:cumulative.append(total)
	return {"schema":1,"course":course,"center":points,"width":ROAD_WIDTH,"cumulative":cumulative,"length":total,"riding_lanes":ROUTES.riding_lanes(course,points,cumulative,total)}

static func valid(value: Dictionary) -> bool:
	if not value.get("schema") is int or value.schema!=1 or not value.get("center") is Array:return false
	if not value.get("course") is String or value.course not in ROUTES.COURSES or not value.get("cumulative") is Array:return false
	for key in ["width","length"]:
		if not (value.get(key) is float or value.get(key) is int) or not is_finite(float(value[key])):return false
	var points: Array=value.center
	if points.size()<16 or points.size()>1100 or not is_equal_approx(float(value.width),ROAD_WIDTH):return false
	if value.cumulative.size()!=points.size() or float(value.length)<100 or float(value.length)>2200:return false
	for point: Variant in points:
		if not point is Vector3 or not point.is_finite() or absf(point.x)>20000 or absf(point.y)>500 or absf(point.z)>20000:return false
	var total:=0.0
	for i in points.size():
		if not (value.cumulative[i] is float or value.cumulative[i] is int) or not is_finite(float(value.cumulative[i])) or absf(float(value.cumulative[i])-total)>.05:return false
		var distance: float=points[i].distance_to(points[(i+1)%points.size()])
		if distance<.05 or distance>5.0:return false
		total+=distance
	if not value.get("riding_lanes",[]) is Array or value.get("riding_lanes",[]).size()>6:return false
	for lane: Variant in value.get("riding_lanes",[]):
		if not lane is Dictionary:return false
		for key in ["start","span","lane","half_width","height"]:
			if not (lane.get(key) is float or lane.get(key) is int) or not is_finite(float(lane[key])):return false
		if float(lane.start)<0 or float(lane.start)>=total or float(lane.span)<24 or float(lane.span)>40 or absf(float(lane.lane))>3.3 or absf(float(lane.lane))<3.0 or float(lane.half_width)!=2.5 or float(lane.height)<0 or float(lane.height)>1.65:return false
	return absf(total-float(value.length))<.05

func setup(value: Dictionary) -> bool:
	if not valid(value):return false
	if not data.is_empty():return data.course==value.course and data.center==value.center
	data=value.duplicate(true);builds+=1
	for p: Vector3 in data.center:center.append(p)
	bounds=Rect2(Vector2(center[0].x,center[0].z),Vector2.ZERO)
	for p: Vector3 in center:bounds=bounds.expand(Vector2(p.x,p.z))
	bounds=bounds.grow(WIDTH*.5+1.0)
	_shape_road()
	for i in center.size():
		var p:=Vector2(center[i].x,center[i].z)
		var end:=Vector2(center[(i+1)%center.size()].x,center[(i+1)%center.size()].z)
		var box:=Rect2(p,Vector2.ZERO).expand(end).grow(WIDTH*.5+1)
		for x in range(floori(box.position.x/CELL),floori(box.end.x/CELL)+1):
			for z in range(floori(box.position.y/CELL),floori(box.end.y/CELL)+1):_grid.get_or_add(Vector2i(x,z),[]).append(i)
	_build()
	return true

## Per-station width/bank from the circuit design (pure data, same on every peer).
func _shape_road():
	var course:=str(data.course);var total:=float(data.length)
	half.resize(center.size());bank_tan.resize(center.size())
	for i in center.size():
		var direction:=center[(i+1)%center.size()]-center[posmod(i-1,center.size())];direction.y=0;direction=direction.normalized()
		var lt:=Vector3(direction.z,0,-direction.x)
		lateral.append(lt)
		var f:=float(data.cumulative[i])/total
		var before:=center[i]-center[posmod(i-6,center.size())];var after:=center[(i+6)%center.size()]-center[i];before.y=0;after.y=0
		var turn:=before.normalized().signed_angle_to(after.normalized(),Vector3.UP) if before.length_squared()>.01 and after.length_squared()>.01 else 0.0
		half[i]=ROUTES.half_width(course,f,ROAD_WIDTH)
		bank_tan[i]=tan(ROUTES.bank(course,f,turn))
	# Smooth the bank sign across tiny wiggles so a carousel stays one plane.
	for i in center.size():
		left.append(edge(i,-half[i]));right.append(edge(i,half[i]))
	roofs=ROUTES.roof_elements(course,total)

## A point across the road at `offset` metres (+ = left of travel), on the
## banked surface (the low edge keeps the profile height).
func edge(index: int,offset: float) -> Vector3:
	var t:=bank_tan[index]
	return center[index]+lateral[index]*offset+Vector3.UP*(absf(t)*half[index]-offset*t)

func bank_at(station: float) -> float:
	if center.is_empty():return 0.0
	return bank_tan[clampi(data.cumulative.bsearch(fposmod(station,float(data.length)))-1,0,center.size()-1)]

func half_at(station: float) -> float:
	if center.is_empty():return ROAD_WIDTH*.5
	var i:=clampi(data.cumulative.bsearch(fposmod(station,float(data.length)))-1,0,center.size()-1)
	return half[i]

func nearest(at: Vector2) -> Dictionary:
	var best:=INF;var result: Dictionary={};var found:=-1;var found_t:=0.0
	var candidates: Array=_grid.get(Vector2i(floori(at.x/CELL),floori(at.y/CELL)),[])
	if candidates.is_empty():candidates=range(center.size())
	for i: int in candidates:
		var a:=Vector2(center[i].x,center[i].z);var b:=Vector2(center[(i+1)%center.size()].x,center[(i+1)%center.size()].z)
		var point:=Geometry2D.get_closest_point_to_segment(at,a,b);var distance:=point.distance_squared_to(at)
		if distance>=best:continue
		best=distance;found=i;found_t=a.distance_to(point)/maxf(.001,a.distance_to(b))
	# One dictionary per query (this runs per rider per tick), built from the winner.
	if found>=0:
		var next:=(found+1)%center.size()
		var mid:=center[found].lerp(center[next],found_t)
		result={"at":mid,"index":found,"t":found_t,"distance":sqrt(best),"along":float(data.cumulative[found])+center[found].distance_to(center[next])*found_t,"offset":(at-Vector2(mid.x,mid.z)).dot(Vector2(lateral[found].x,lateral[found].z))}
	return result

func _triangle_y(at: Vector2,a: Vector3,b: Vector3,c: Vector3) -> float:
	var den: float=(b.z-c.z)*(a.x-c.x)+(c.x-b.x)*(a.z-c.z)
	if absf(den)<.000001:return NAN
	var u: float=((b.z-c.z)*(at.x-c.x)+(c.x-b.x)*(at.y-c.z))/den
	var v: float=((c.z-a.z)*(at.x-c.x)+(a.x-c.x)*(at.y-c.z))/den
	if minf(u,minf(v,1-u-v))<-.00001:return NAN
	return a.y*u+b.y*v+c.y*(1-u-v)

## Height of a rooftop element above the road at (station, offset), 0 if none.
func roof_height(station: float,offset: float) -> float:
	for element: Dictionary in roofs:
		var into:=fposmod(station-float(element.start),float(data.length))
		if into>float(element.span) or offset*float(element.side)<ROUTES.ROOF_INNER:continue
		return lerpf(float(element.h0),float(element.h1),into/maxf(.01,float(element.span)))
	return 0.0
## The roof element (ramp/block) covering a station, {} in a gap or elsewhere.
func roof_run(station: float) -> Dictionary:
	for element: Dictionary in roofs:
		var into:=fposmod(station-float(element.start),float(data.length))
		if into<=float(element.span):return element
	return {}
## Side (+1/-1) of the roof element covering a station; inside a gap of a run,
## the side of the run's next element (a leap may cross the street). Else 0.
func roof_side(station: float) -> float:
	for n in roofs.size():
		var element: Dictionary=roofs[n]
		var into:=fposmod(station-float(element.start),float(data.length))
		if into<=float(element.span):return float(element.side)
		if n+1<roofs.size() and int(roofs[n+1].run)==int(element.run):
			var gap_end:=float(roofs[n+1].start)-float(element.start)
			if into<=gap_end:return float(roofs[n+1].side)
	return 0.0

func surface_y(at: Vector2) -> float:
	if not roofs.is_empty():
		var road:=_road_y(at)
		var hit:=nearest(at)
		if not hit.is_empty() and is_finite(road):
			var lift:=roof_height(float(hit.along),float(hit.offset))
			if lift>0.0:return road+lift
		return road
	return _road_y(at)

func _road_y(at: Vector2) -> float:
	for i: int in _grid.get(Vector2i(floori(at.x/CELL),floori(at.y/CELL)),[]):
		if _raised_faces.has(i):
			var faces: PackedVector3Array=_raised_faces[i]
			for j in range(0,faces.size(),3):
				var y:=_triangle_y(at,faces[j],faces[j+1],faces[j+2])
				if not is_nan(y):return y
			continue
		var offset:=i*6
		var y:=_triangle_y(at,_faces[offset],_faces[offset+1],_faces[offset+2])
		if not is_nan(y):return y
		y=_triangle_y(at,_faces[offset+3],_faces[offset+4],_faces[offset+5])
		if not is_nan(y):return y
	return NAN

func lane_lift(along: float,offset: float) -> float:
	var result:=0.0
	for lane: Dictionary in data.get("riding_lanes",[]):
		var station:=fposmod(along-float(lane.start),float(data.length))
		if station>float(lane.span):continue
		var across:=absf(offset-float(lane.lane))/float(lane.half_width)
		if across>=1:continue
		# Both edges and both ends meet the road with zero slope. The low
		# convex lane is optional, with a full-width flat passing line beside it.
		result=maxf(result,pow(sin(station/float(lane.span)*PI),2)*pow(cos(across*PI*.5),2)*float(lane.height))
	return result

func _lane_point(index: int,offset: float) -> Vector3:
	return edge(index,offset)+Vector3.UP*lane_lift(float(data.cumulative[index]),offset)

func corridor(at: Vector2,margin:=0.0) -> bool:
	var hit:=nearest(at)
	return not hit.is_empty() and float(hit.distance)<=WIDTH*.5+margin

func _material(color: Color) -> StandardMaterial3D:
	var mat:=StandardMaterial3D.new();mat.albedo_color=color;mat.roughness=.94;mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	return mat

func _visual(st: SurfaceTool,title: String,material: Material) -> MeshInstance3D:
	st.generate_normals();var node:=MeshInstance3D.new();node.name=title;node.mesh=st.commit();node.material_override=material;add_child(node);return node

func _body(faces: PackedVector3Array,title: String):
	var body:=StaticBody3D.new();body.name=title;body.collision_layer=LAYER;body.collision_mask=0
	var collision:=CollisionShape3D.new();var shape:=ConcavePolygonShape3D.new();shape.set_faces(faces);shape.backface_collision=true;collision.shape=shape;body.add_child(collision);add_child(body)

func _build():
	var road:=SurfaceTool.new();road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fences:=SurfaceTool.new();fences.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge:=SurfaceTool.new();edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fence_faces:=PackedVector3Array()
	var drive_faces:=PackedVector3Array()
	for i in center.size():
		var j: int=(i+1)%center.size()
		for tri: Array in [[left[i],left[j],right[j]],[left[i],right[j],right[i]]]:
			for p: Vector3 in tri:_faces.append(p)
		var raised:=lane_lift(float(data.cumulative[i]),3.2)+lane_lift(float(data.cumulative[i]),-3.2)+lane_lift(float(data.cumulative[j]),3.2)+lane_lift(float(data.cumulative[j]),-3.2)>.00001
		var segment:=PackedVector3Array()
		if raised:
			for lane_index in 8:
				var u:=-1.0+float(lane_index)*.25
				var a:=_lane_point(i,u*half[i]);var b:=_lane_point(j,u*half[j]);var c:=_lane_point(j,(u+.25)*half[j]);var d:=_lane_point(i,(u+.25)*half[i])
				for p: Vector3 in [a,b,c,a,c,d]:segment.append(p)
			_raised_faces[i]=segment
		else:
			segment=_faces.slice(i*6,i*6+6)
		for p: Vector3 in segment:road.set_uv(Vector2(p.x*.18,p.z*.18));road.add_vertex(p);drive_faces.append(p)
		for side in [left,right]:
			var a: Vector3=side[i];var b: Vector3=side[j]
			for p: Vector3 in [a,b,b+Vector3.UP*FENCE_HEIGHT,a,b+Vector3.UP*FENCE_HEIGHT,a+Vector3.UP*FENCE_HEIGHT]:fence_faces.append(p)
			# b93: containment is an invisible wall; the rider sees only a low
			# concrete kerb barrier (inner face + top), so the city stays open.
			var out_a: Vector3=(a-center[i]);out_a.y=0;out_a=out_a.normalized()*BARRIER_DEPTH
			var out_b: Vector3=(b-center[j]);out_b.y=0;out_b=out_b.normalized()*BARRIER_DEPTH
			var up:=Vector3.UP*BARRIER_HEIGHT
			for p: Vector3 in [a,b,b+up,a,b+up,a+up,a+up,b+up,b+up+out_b,a+up,b+up+out_b,a+up+out_a]:fences.add_vertex(p)
			var inward: Vector3=(center[i]-a).normalized()*.19
			var inward_next: Vector3=(center[j]-b).normalized()*.19
			for p: Vector3 in [a+Vector3.UP*.012,b+Vector3.UP*.012,b+inward_next+Vector3.UP*.012,a+Vector3.UP*.012,b+inward_next+Vector3.UP*.012,a+inward+Vector3.UP*.012]:edge.add_vertex(p)
	var road_material:=_material(Color("38434a"))
	var image:=Image.create(64,64,false,Image.FORMAT_RGB8)
	var grain:=RandomNumberGenerator.new();grain.seed=0x517cc1b7
	for y in 64:
		for x in 64:
			# Independent aggregate grains avoid diagonal bands; mipmaps keep
			# distant pavement quiet at the chase camera's grazing angle.
			var gray:=.86+grain.randf()*.192
			image.set_pixel(x,y,Color(gray,gray,gray))
	image.generate_mipmaps()
	road_material.albedo_texture=ImageTexture.create_from_image(image)
	road_material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_visual(road,"RaceAsphalt",road_material);_body(drive_faces,"RaceRoadCollision")
	_visual(edge,"ContinuousWhiteEdges",_material(Color("f6edd0")))
	var barrier:=_visual(fences,"LowKerbBarrier",_material(Color("d8d2c4")))
	barrier.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body(fence_faces,"ContinuousRaceFence")
	_build_roofs()

## Rooftop set pieces: solid buildings on one side of the street with real
## collision. Gaps between them are street, so a missed jump just drops you down.
const ROOF_COLORS:=[Color("c98e6a"),Color("d9c7a4"),Color("8fa3a8"),Color("b9775c")]
func _roof_point(station: float,offset: float,lift: float) -> Vector3:
	var wrapped:=fposmod(station,float(data.length))
	var i:=clampi(data.cumulative.bsearch(wrapped)-1,0,center.size()-1)
	var along:=wrapped-float(data.cumulative[i])
	var forward:=(center[(i+1)%center.size()]-center[i]);var rise:=forward.y;forward.y=0
	var step:=forward.length()
	var p:=edge(i,offset)+forward.normalized()*along+Vector3.UP*(rise*along/maxf(.01,step))
	return p+Vector3.UP*lift
func _build_roofs():
	if roofs.is_empty():return
	# Each 2 m slice of a ramp/block is one solid convex prism (road to roof top):
	# convex shapes depenetrate sanely, so no rider can end up inside a hollow
	# building shell and be flung out (the b93 "24,655 m/s launch").
	var solid:=StaticBody3D.new();solid.name="RooftopCollision";solid.collision_layer=LAYER;solid.collision_mask=0;add_child(solid)
	var tops:=SurfaceTool.new();tops.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trims:=SurfaceTool.new();trims.begin(Mesh.PRIMITIVE_TRIANGLES)
	var walls: Array[SurfaceTool]=[]
	for color in ROOF_COLORS:
		var tool:=SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES);walls.append(tool)
	var index:=0
	for n in roofs.size():
		var element: Dictionary=roofs[n]
		var side:=float(element.side);var inner:=side*ROUTES.ROOF_INNER;var outer:=side*(ROUTES.ROOF_OUTER-.02)
		var wall: SurfaceTool=walls[index%walls.size()];index+=1
		var steps:=maxi(1,ceili(float(element.span)/2.0))
		var ramp:=str(element.kind)=="ramp"
		for k in steps:
			var s0:=float(element.start)+float(element.span)*float(k)/steps;var s1:=float(element.start)+float(element.span)*float(k+1)/steps
			var h0:=lerpf(float(element.h0),float(element.h1),float(k)/steps);var h1:=lerpf(float(element.h0),float(element.h1),float(k+1)/steps)
			var a:=_roof_point(s0,inner,0);var b:=_roof_point(s1,inner,0)
			var oa:=_roof_point(s0,outer,0);var ob:=_roof_point(s1,outer,0)
			var at:=_roof_point(s0,inner,h0);var bt:=_roof_point(s1,inner,h1)
			var ot:=_roof_point(s0,outer,h0);var pt:=_roof_point(s1,outer,h1)
			var shape:=ConvexPolygonShape3D.new();shape.points=PackedVector3Array([a,b,oa,ob,at,bt,ot,pt])
			var holder:=CollisionShape3D.new();holder.shape=shape;solid.add_child(holder)
			if ramp:
				for v: Vector3 in [at,bt,pt,at,pt,ot]:tops.add_vertex(v)
				for v: Vector3 in [a,b,bt,a,bt,at]:wall.add_vertex(v)
				# A bright edge trim reads the parking-deck ramp from the street.
				var edge_dir:=(Vector3.UP*.18)
				for v: Vector3 in [at+Vector3.UP*.01,bt+Vector3.UP*.01,bt+edge_dir,at+Vector3.UP*.01,bt+edge_dir,at+edge_dir]:trims.add_vertex(v)
		if str(element.kind)=="block":_dress_block(element,n)
	tops.generate_normals();trims.generate_normals()
	_visual(tops,"ParkingRampDecks",_material(Color("8d8f8a")))
	_visual(trims,"ParkingRampEdgeTrim",_material(Color("ffd36b")))
	for i in walls.size():
		walls[i].generate_normals();_visual(walls[i],"ParkingRampWalls%d"%i,_material(ROOF_COLORS[i]))
	_build_storefronts()
	_build_clutter()

## Dress a roof block as a row of Greenville storefronts (the city's own v2
## kit LOD1 shells with their own parapets, roof units and awnings), at the
## roof lane's depth with fronts facing the street and their roof line at the
## block height. All tiles of one module share one MultiMesh per mesh part.
## Each tile also gets a box on CAMERA_LAYER only, so chase cameras stop at the
## facade while riders (mask = LAYER) never touch it.
const CAMERA_LAYER:=1<<19
const STOREFRONT:="res://assets/v2/buildings/storefront_%s_%df_lod1.glb"
const STOREFRONT_STYLES:=["brick","painted","stone"]
const STOREFRONT_ROOF:={2:6.4,3:9.5,4:12.6,5:15.7}
const STOREFRONT_WIDTH:=8.0
const STOREFRONT_DEPTH:=10.0
static var _storefronts: Dictionary={}
static var _storefront_parts: Dictionary={}
var dressed:=0
var storefront_triangles:=0
var storefront_draws:=0
var _towers: Array[Transform3D]=[]
var _tiles: Dictionary={}   # module path -> Array[Transform3D]
var _camera_body: StaticBody3D
func _storefront(style: String,floors: int) -> PackedScene:
	var path:=STOREFRONT%[style,floors]
	if not _storefronts.has(path):_storefronts[path]=load(path) if ResourceLoader.exists(path) else null
	return _storefronts[path]
func _dress_block(element: Dictionary,index: int):
	var height:=float(element.h1);var floors:=2
	for f: int in STOREFRONT_ROOF:
		if absf(float(STOREFRONT_ROOF[f])-height)<absf(float(STOREFRONT_ROOF[floors])-height):floors=f
	var side:=float(element.side);var depth:=ROUTES.ROOF_OUTER-ROUTES.ROOF_INNER
	var tiles:=maxi(1,roundi(float(element.span)/STOREFRONT_WIDTH));var tile:=float(element.span)/tiles
	if not is_instance_valid(_camera_body):
		_camera_body=StaticBody3D.new();_camera_body.name="StorefrontCameraBlockers";_camera_body.collision_layer=CAMERA_LAYER;_camera_body.collision_mask=0;add_child(_camera_body)
	for k in tiles:
		var style: String=STOREFRONT_STYLES[(index+k)%STOREFRONT_STYLES.size()]
		var path:=STOREFRONT%[style,floors]
		var mid:=float(element.start)+tile*(float(k)+.5)
		var at:=_roof_point(mid,side*(ROUTES.ROOF_INNER+depth*.5),0)
		var ahead:=_roof_point(mid+1.0,side*(ROUTES.ROOF_INNER+depth*.5),0)-at;ahead.y=0;ahead=ahead.normalized()
		var outward:=Vector3.UP.cross(ahead)*side
		_tiles.get_or_add(path,[]).append(Transform3D(Basis(ahead*(tile/STOREFRONT_WIDTH),Vector3.UP*(height/float(STOREFRONT_ROOF[floors])),outward*(depth/STOREFRONT_DEPTH)),at))
		dressed+=1
		var blocker:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(tile,height,depth)
		blocker.shape=box;blocker.transform=Transform3D(Basis(ahead,Vector3.UP,outward),at+Vector3.UP*height*.5);_camera_body.add_child(blocker)
		if floors>=4 and k==tiles-1:_towers.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*.4),_roof_point(mid,side*(ROUTES.ROOF_OUTER-.9),height)))

## Mesh parts (mesh, local transform) of one storefront module, read once.
static func _parts(path: String) -> Array:
	if _storefront_parts.has(path):return _storefront_parts[path]
	var parts: Array=[]
	if ResourceLoader.exists(path):
		var shell: Node3D=load(path).instantiate()
		for node: Node in shell.find_children("*","MeshInstance3D",true,false):
			var mesh_node: MeshInstance3D=node
			if mesh_node.mesh==null:continue
			var local:=Transform3D.IDENTITY;var walk: Node=mesh_node
			while walk!=shell and walk is Node3D:local=(walk as Node3D).transform*local;walk=walk.get_parent()
			var triangles:=0
			for surface in mesh_node.mesh.get_surface_count():
				var arrays:=mesh_node.mesh.surface_get_arrays(surface)
				triangles+=((arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if arrays[Mesh.ARRAY_INDEX]!=null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())/3
			parts.append({"mesh":mesh_node.mesh,"local":local,"material":mesh_node.material_override,"triangles":triangles})
		shell.free()
	_storefront_parts[path]=parts
	return parts

func _build_storefronts():
	for path: String in _tiles:
		var transforms: Array=_tiles[path]
		for part: Dictionary in _parts(path):
			var batch:=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.mesh=part.mesh;batch.instance_count=transforms.size()
			for i in transforms.size():batch.set_instance_transform(i,(transforms[i] as Transform3D)*(part.local as Transform3D))
			var node:=MultiMeshInstance3D.new();node.name="RaceStorefronts";node.multimesh=batch
			if part.material!=null:node.material_override=part.material
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(node)
			storefront_draws+=(part.mesh as Mesh).get_surface_count()
			storefront_triangles+=int(part.triangles)*transforms.size()
	_tiles.clear()

func _build_clutter():
	# A water tower on the tallest blocks, at the outer edge clear of the line.
	var tower_path:="res://assets/v2/buildings/mill_water_tower_lod1.glb"
	if ResourceLoader.exists(tower_path):
		for xf in _towers:
			var tower: Node3D=load(tower_path).instantiate();tower.name="RoofWaterTower";tower.transform=xf;add_child(tower)

