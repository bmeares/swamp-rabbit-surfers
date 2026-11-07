extends RefCounted
# The two short Reedy crossings meet turning trail junctions. A generic 30 m
# truss ran past those banks and fenced the main SRT off at its side. Fit the
# crossing to its real bank vertices, then carry every connecting trail onto
# its deck through an open, supported mouth. Shared by Story and Party.
const CROSSINGS := [
	[Vector2(-1389.7754,-1004.8803),Vector2(-1379.3,-1014.0),Vector2(-1396.3,-999.2)],
	[Vector2(-837.7855,-485.8261),Vector2(-843.8,-475.0),Vector2(-830.3,-499.3)]]
const HALF_WIDTH := 2.3
const APPROACH := 10.0
const OPEN_MOUTH := 4.0

static func specification(at: Vector2) -> Array:
	for spec: Array in CROSSINGS:
		if at.distance_to(spec[0]) < 5.0: return spec
	return []

static func recipe(spec: Array, trails: Array, terrain: Node) -> Dictionary:
	var a: Vector2=spec[1];var b: Vector2=spec[2]
	var ya: float=terrain.height(a.x,a.y)+.2
	var yb: float=terrain.height(b.x,b.y)+.2
	var floor_segments: Array=[[a,b,ya,yb,HALF_WIDTH]]
	var ramps: Array=[]
	for end_index in 2:
		var end: Vector2=a if end_index==0 else b
		var inward: Vector2=(b-a).normalized() if end_index==0 else (a-b).normalized()
		var edge_y: float=ya if end_index==0 else yb
		for raw: Array in trails:
			for i in raw.size():
				var vertex:=Vector2(raw[i][0],raw[i][1])
				if vertex.distance_to(end)>.08: continue
				for walk: int in [-1,1]:
					var next:=i+walk
					if next<0 or next>=raw.size(): continue
					var first:=Vector2(raw[next][0],raw[next][1])
					if (first-end).normalized().dot(inward)>.85: continue
					var points: Array[Vector3]=[Vector3(end.x,edge_y,end.y)]
					var walked:=0.0
					var previous:=end
					while next>=0 and next<raw.size() and walked<APPROACH:
						var target:=Vector2(raw[next][0],raw[next][1])
						var length:=previous.distance_to(target)
						if length>.001:
							var keep:=minf(length,APPROACH-walked)
							var count:=maxi(1,ceili(keep/.5))
							for step in range(1,count+1):
								var distance:=keep*float(step)/count
								var p:=previous.lerp(target,distance/length)
								# The shallow paved approach meets the physical terrain,
								# rather than ending at the trail's cosmetic 20 cm lift.
								var ground: float=terrain.height(p.x,p.y)+.025
								var blend:=smoothstep(0.0,APPROACH,walked+distance)
								var height:=maxf(ground,lerpf(edge_y,ground,blend))
								points.append(Vector3(p.x,height,p.y))
							walked+=keep
						previous=target;next+=walk
					if points.size()>1:
						ramps.append(points)
						for j in points.size()-1:
							floor_segments.append([Vector2(points[j].x,points[j].z),Vector2(points[j+1].x,points[j+1].z),points[j].y,points[j+1].y,HALF_WIDTH])
	var bounds:=Rect2(a,Vector2.ZERO).expand(b)
	for seg: Array in floor_segments: bounds=bounds.expand(seg[0]).expand(seg[1])
	return {"a":a,"b":b,"ya":ya,"yb":yb,"ramps":ramps,"segments":floor_segments,"bounds":bounds.grow(HALF_WIDTH+.1)}

static func floor_y(records: Array, at: Vector2) -> float:
	var best: float=NAN
	for rec: Dictionary in records:
		if not rec.bounds.has_point(at): continue
		for seg: Array in rec.segments:
			var a: Vector2=seg[0];var b: Vector2=seg[1];var delta:=b-a
			var along: float=(at-a).dot(delta)/delta.length_squared()
			if along<-.0001 or along>1.0001: continue
			if absf((at-a).cross(delta.normalized()))>float(seg[4]): continue
			var y:=lerpf(seg[2],seg[3],clampf(along,0,1))
			best=y if is_nan(best) else maxf(best,y)
	return best

static func near(records: Array, a: Vector2,b: Vector2) -> bool:
	for rec: Dictionary in records:
		if Geometry2D.get_closest_point_to_segment(rec.bounds.get_center(),a,b).distance_to(rec.bounds.get_center())<45: return true
	return false

static func _beam(st: SurfaceTool,body: StaticBody3D,a: Vector3,b: Vector3,width: float,depth: float,solid:=true):
	var mesh:=BoxMesh.new();mesh.size=Vector3(width,depth,a.distance_to(b))
	var direction: Vector3=(b-a).normalized()
	var xf:=Transform3D(Basis.looking_at(direction,Vector3.FORWARD if absf(direction.y)>.95 else Vector3.UP),(a+b)*.5)
	st.append_from(mesh,0,xf)
	if solid:
		var shape:=CollisionShape3D.new();shape.shape=BoxShape3D.new();shape.shape.size=mesh.size
		shape.transform=xf;body.add_child(shape)

static func build(rec: Dictionary,label: String) -> Node3D:
	var node:=Node3D.new();node.name=label
	var timber:=ShaderMaterial.new();timber.shader=load("res://world/bridge_timber.gdshader")
	var steel:=StandardMaterial3D.new();steel.albedo_color=Color("70462f");steel.roughness=.8
	var a:=Vector3(rec.a.x,rec.ya,rec.a.y);var b:=Vector3(rec.b.x,rec.yb,rec.b.y)
	var tangent: Vector3=(b-a).normalized();var side:=Vector3(tangent.z,0,-tangent.x).normalized()
	# The same top triangles drive both the drawn timber and physical support.
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paths: Array=[Array([a,b])];paths.append_array(rec.ramps)
	for path: Array in paths:
		var left: Array[Vector3]=[];var right: Array[Vector3]=[]
		for i in path.size():
			var previous: Vector3=path[maxi(0,i-1)];var following: Vector3=path[mini(path.size()-1,i+1)]
			var dir:=Vector3(following.x-previous.x,0,following.z-previous.z).normalized()
			var lateral:=Vector3(dir.z,0,-dir.x)
			if i>0 and i<path.size()-1:
				var outgoing: Vector3=(following-path[i])*Vector3(1,0,1)
				outgoing=outgoing.normalized()
				lateral*=HALF_WIDTH/maxf(.5,lateral.dot(Vector3(outgoing.z,0,-outgoing.x)))
			else: lateral*=HALF_WIDTH
			# Tiny longitudinal overlap closes imported-coordinate rounding at
			# the bank/deck seam; the physical and visual triangles share it.
			var center: Vector3=path[i]+dir*(-.025 if i==0 else .025 if i==path.size()-1 else 0.0)
			left.append(center-lateral);right.append(center+lateral)
		for i in path.size()-1:
			for p: Vector3 in [left[i],left[i+1],right[i+1],left[i],right[i+1],right[i]]:
				st.set_uv(Vector2((p-a).dot(side),(p-a).dot(tangent)));st.add_vertex(p)
	st.generate_normals();var mesh:=st.commit()
	var top:=MeshInstance3D.new();top.name="TimberDeckAndLandings";top.mesh=mesh;top.material_override=timber;node.add_child(top)
	var body:=StaticBody3D.new();body.name="SupportedTrailDeck"
	var shape:=CollisionShape3D.new();shape.shape=mesh.create_trimesh_shape();shape.shape.backface_collision=true
	body.add_child(shape);node.add_child(body)
	# Low, readable brown trusses keep the river crossing recognizable. All
	# posts and diagonals stop before the branching paths at either bank.
	var truss:=SurfaceTool.new();truss.begin(Mesh.PRIMITIVE_TRIANGLES)
	var guards:=StaticBody3D.new();guards.name="TrussGuards";node.add_child(guards)
	var length:=a.distance_to(b);var count:=maxi(1,ceili((length-OPEN_MOUTH*2)/3.0))
	for sign_value: float in [-1.0,1.0]:
		for i in count:
			var d0:=lerpf(OPEN_MOUTH,length-OPEN_MOUTH,float(i)/count)
			var d1:=lerpf(OPEN_MOUTH,length-OPEN_MOUTH,float(i+1)/count)
			var p:=a+tangent*d0+side*HALF_WIDTH*sign_value
			var q:=a+tangent*d1+side*HALF_WIDTH*sign_value
			_beam(truss,guards,p+Vector3.UP*.1,p+Vector3.UP*1.25,.16,.16)
			_beam(truss,guards,p+Vector3.UP*1.2,q+Vector3.UP*1.2,.14,.14)
			_beam(truss,guards,p+Vector3.UP*.18,q+Vector3.UP*.18,.14,.14)
			_beam(truss,guards,p+Vector3.UP*(.2 if i%2==0 else 1.2),q+Vector3.UP*(1.2 if i%2==0 else .2),.1,.1,false)
			if i==count-1: _beam(truss,guards,q+Vector3.UP*.1,q+Vector3.UP*1.25,.16,.16)
	var frame:=MeshInstance3D.new();frame.name="BrownRiverTruss";frame.mesh=truss.commit();frame.material_override=steel;node.add_child(frame)
	# Keep the landmark/reverb node at its real crossing, while all authored
	# vertices and shapes retain the exact world coordinates used by ground_y.
	var origin: Vector3=(a+b)*.5
	node.position=origin
	for child: Node3D in node.get_children(): child.position-=origin
	return node
