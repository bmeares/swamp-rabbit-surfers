extends Node3D
# Round-owned, bounded race road. The authoritative profile is pure data;
# every peer draws and collides the same continuous ribbon exactly once.
const ROUTES=preload("res://party/racing_routes.gd")
const LAYER:=16384
const WIDTH:=12.0
const CLEARANCE:=.42
const FENCE_HEIGHT:=12.0
const CELL:=24.0
var data: Dictionary={}
var center: Array[Vector3]=[]
var left: Array[Vector3]=[]
var right: Array[Vector3]=[]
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
	for i in planar.size():
		var p: Vector2=planar[i]
		var y: float=(party._ground(p)-Vector3.UP*1.2).y
		if world and world.has_method("ground_y"): y=world.ground_y(p,course=="unity",true,last)
		last=y
		var tangent: Vector2=(planar[(i+1)%planar.size()]-planar[posmod(i-1,planar.size())]).normalized()
		if world and is_instance_valid(world.get("terrain")):
			for offset: float in [-6.1,-3.0,0.0,3.0,6.1]:
				var q:=p+tangent.orthogonal()*offset
				y=maxf(y,world.terrain.height(q.x,q.y))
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
	return {"schema":1,"course":course,"center":points,"width":WIDTH,"cumulative":cumulative,"length":total,"riding_lanes":ROUTES.riding_lanes(course,points,cumulative,total)}

static func valid(value: Dictionary) -> bool:
	if not value.get("schema") is int or value.schema!=1 or not value.get("center") is Array:return false
	if not value.get("course") is String or value.course not in ROUTES.COURSES or not value.get("cumulative") is Array:return false
	for key in ["width","length"]:
		if not (value.get(key) is float or value.get(key) is int) or not is_finite(float(value[key])):return false
	var points: Array=value.center
	if points.size()<16 or points.size()>1100 or not is_equal_approx(float(value.width),WIDTH):return false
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
	for i in center.size():
		var direction:=center[(i+1)%center.size()]-center[posmod(i-1,center.size())];direction.y=0;direction=direction.normalized()
		var side:=Vector3(direction.z,0,-direction.x)*WIDTH*.5
		left.append(center[i]-side);right.append(center[i]+side)
		var p:=Vector2(center[i].x,center[i].z)
		var end:=Vector2(center[(i+1)%center.size()].x,center[(i+1)%center.size()].z)
		var box:=Rect2(p,Vector2.ZERO).expand(end).grow(WIDTH*.5+1)
		for x in range(floori(box.position.x/CELL),floori(box.end.x/CELL)+1):
			for z in range(floori(box.position.y/CELL),floori(box.end.y/CELL)+1):_grid.get_or_add(Vector2i(x,z),[]).append(i)
	_build()
	return true

func nearest(at: Vector2) -> Dictionary:
	var best:=INF;var result: Dictionary={}
	var candidates: Array=_grid.get(Vector2i(floori(at.x/CELL),floori(at.y/CELL)),[])
	if candidates.is_empty():candidates=range(center.size())
	for i: int in candidates:
		var a:=Vector2(center[i].x,center[i].z);var b:=Vector2(center[(i+1)%center.size()].x,center[(i+1)%center.size()].z)
		var point:=Geometry2D.get_closest_point_to_segment(at,a,b);var distance:=point.distance_squared_to(at)
		if distance>=best:continue
		best=distance;var t:=a.distance_to(point)/maxf(.001,a.distance_to(b))
		result={"at":center[i].lerp(center[(i+1)%center.size()],t),"index":i,"t":t,"distance":sqrt(best),"along":float(data.cumulative[i])+center[i].distance_to(center[(i+1)%center.size()])*t}
	return result

func _triangle_y(at: Vector2,a: Vector3,b: Vector3,c: Vector3) -> float:
	var den: float=(b.z-c.z)*(a.x-c.x)+(c.x-b.x)*(a.z-c.z)
	if absf(den)<.000001:return NAN
	var u: float=((b.z-c.z)*(at.x-c.x)+(c.x-b.x)*(at.y-c.z))/den
	var v: float=((c.z-a.z)*(at.x-c.x)+(a.x-c.x)*(at.y-c.z))/den
	if minf(u,minf(v,1-u-v))<-.00001:return NAN
	return a.y*u+b.y*v+c.y*(1-u-v)

func surface_y(at: Vector2) -> float:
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
	var side: Vector3=(right[index]-left[index]).normalized()
	return center[index]+side*offset+Vector3.UP*lane_lift(float(data.cumulative[index]),offset)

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
				var offset:=-6.0+float(lane_index)*1.5
				var a:=_lane_point(i,offset);var b:=_lane_point(j,offset);var c:=_lane_point(j,offset+1.5);var d:=_lane_point(i,offset+1.5)
				for p: Vector3 in [a,b,c,a,c,d]:segment.append(p)
			_raised_faces[i]=segment
		else:
			segment=_faces.slice(i*6,i*6+6)
		for p: Vector3 in segment:road.set_uv(Vector2(p.x*.18,p.z*.18));road.add_vertex(p);drive_faces.append(p)
		for side in [left,right]:
			var a: Vector3=side[i];var b: Vector3=side[j]
			for p: Vector3 in [a,b,b+Vector3.UP*FENCE_HEIGHT,a,b+Vector3.UP*FENCE_HEIGHT,a+Vector3.UP*FENCE_HEIGHT]:fence_faces.append(p)
			# A few calm horizontal rails show the full containment height;
			# no alpha-scissor chainlink grid to shimmer in small split views.
			for height: float in [.90,2.6,5.5,8.5,FENCE_HEIGHT]:
				for p: Vector3 in [a+Vector3.UP*(height-.05),b+Vector3.UP*(height-.05),b+Vector3.UP*height,a+Vector3.UP*(height-.05),b+Vector3.UP*height,a+Vector3.UP*height]:fences.add_vertex(p)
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
	var fence_material:=_material(Color("5a8471"))
	fence_material.distance_fade_mode=BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	fence_material.distance_fade_min_distance=90.0;fence_material.distance_fade_max_distance=55.0
	fence_material.disable_receive_shadows=true
	var fence_visual:=_visual(fences,"VisibleTallCourseFencing",fence_material)
	fence_visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body(fence_faces,"ContinuousRaceFence")
