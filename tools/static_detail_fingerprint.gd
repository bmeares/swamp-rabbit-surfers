extends RefCounted
# Compare the render inputs and physical shapes, not node/object instance IDs.
static func digest(value: Variant) -> String:
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(var_to_bytes(value));return hash.finish().hex_encode()
static func resource(value: Resource) -> Variant:
	if value==null: return null
	if value is Shader: return ["shader",value.resource_path,digest(value.code)]
	if value is Texture2D:
		var path:=value.resource_path.split("::")[0]
		return ["texture","" if path.ends_with(".scn") else path,value.get_width(),value.get_height()]
	if value is Mesh:
		var surfaces:=[]
		for index in value.get_surface_count(): surfaces.append([value.surface_get_primitive_type(index) if value is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES,digest(value.surface_get_arrays(index)),resource(value.surface_get_material(index))])
		return ["mesh",value.get_aabb(),surfaces]
	if value is ConcavePolygonShape3D: return ["concave",value.backface_collision,digest(value.get_faces())]
	if value is ConvexPolygonShape3D: return ["convex",digest(value.points)]
	if value is MultiMesh: return ["multimesh",resource(value.mesh),value.instance_count,value.transform_format,value.use_colors,value.use_custom_data,digest(value.buffer)]
	var properties: Dictionary={"class":value.get_class()}
	for p: Dictionary in value.get_property_list():
		var key: String=p.name
		if not (int(p.usage)&PROPERTY_USAGE_STORAGE) or key.begins_with("resource_") or key in ["script","_bundled"]: continue
		var v: Variant=value.get(key)
		if v is Resource: properties[key]=resource(v)
		elif typeof(v) not in [TYPE_OBJECT,TYPE_CALLABLE,TYPE_SIGNAL,TYPE_RID]: properties[key]=v
	return properties
static func tree(node: Node) -> Variant:
	var data: Dictionary={"class":node.get_class()}
	if not str(node.name).begins_with("@") and not str(node.name).begins_with("_"+node.get_class()+"_") and str(node.name)!=node.get_class(): data.name=str(node.name)
	var groups: Array=Array(node.get_groups());groups.sort();data.groups=groups
	if node is Node3D: data.transform=node.transform;data.visible=node.visible
	if node is GeometryInstance3D:
		for key: String in ["layers","cast_shadow","visibility_range_begin","visibility_range_end","visibility_range_begin_margin","visibility_range_end_margin","visibility_range_fade_mode","extra_cull_margin","transparency","custom_aabb"]: data[key]=node.get(key)
		data.material=resource(node.material_override);data.overlay=resource(node.material_overlay)
	if node is MeshInstance3D:
		data.mesh=resource(node.mesh);data.surface_overrides=[]
		for index in node.get_surface_override_material_count(): data.surface_overrides.append(resource(node.get_surface_override_material(index)))
	if node is MultiMeshInstance3D: data.multimesh=resource(node.multimesh)
	if node is CollisionObject3D:
		data.layers=node.collision_layer;data.mask=node.collision_mask
	if node is CollisionShape3D:
		data.shape=resource(node.shape);data.disabled=node.disabled
	if node is GPUParticles3D:
		data.particles=[node.amount,node.lifetime,node.fixed_fps,node.explosiveness,node.randomness,resource(node.process_material),resource(node.draw_pass_1)]
	data.children=[]
	for child: Node in node.get_children(): data.children.append(tree(child))
	return data
