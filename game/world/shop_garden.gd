extends RefCounted
## One opaque surface for the street awning, scalloped valance, window boxes
## and flowers. It uses the catalog's existing MultiMesh and instance origins,
## including the second face on a corner. Dimensions are in storefront space.
const FLOWERS := ["fff3cf", "ffba24", "ed5940", "ffa7a1"]
const LEAVES := ["407557", "739745", "95af47"]
var _shop := SurfaceTool.new()
var _face := Basis.IDENTITY
var _paint := Color.WHITE
var _box := BoxMesh.new()
var _bud := SphereMesh.new()

func make(narrow: bool, corner: bool) -> ArrayMesh:
	_bud.radial_segments = 5
	_bud.rings = 2
	_bud.radius = 1
	_bud.height = 2
	_shop.begin(Mesh.PRIMITIVE_TRIANGLES)
	_front(1.86 if narrow else 3.86, 4.0 if corner else 5.0, narrow)
	if corner:
		_face = Basis(Vector3.UP, -PI * .5)
		_front(3.86, 4.0, false)
	_shop.index()
	return _shop.commit()

func _point(p: Vector3, normal: Vector3):
	_shop.set_color(_paint)
	_shop.set_normal(_face * normal)
	_shop.add_vertex(_face * p)

func _form(mesh: PrimitiveMesh, p: Vector3, size: Vector3, tint: String):
	_paint = Color(tint).srgb_to_linear()
	var arrays := mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in arrays[Mesh.ARRAY_INDEX]:
		_point(p + vertices[i] * size, (normals[i] / size).normalized())

func _front(half_width: float, depth: float, narrow: bool):
	# The two alternating cloth colours use the same six swatches as the
	# catalog. Vertex alpha zero selects the instance's coloured stripe.
	var count := 9 if narrow else 19
	var pitch := 2.0 * half_width / count
	var profile := [Vector2(.24,2.77), Vector2(.66,2.69), Vector2(.99,2.55), Vector2(1.18,2.37)]
	for i in count:
		_paint = Color("fff0c9").srgb_to_linear() if i % 2 else Color(1,1,1,0)
		var x := -half_width + i * pitch
		for j in range(1,profile.size()):
			var a: Vector2 = profile[j-1]
			var b: Vector2 = profile[j]
			var norm := Vector3(0,b.x-a.x,b.y-a.y).normalized()
			var u := Vector3(x,a.y,-depth-a.x)
			var v := Vector3(x,b.y,-depth-b.x)
			var dx := Vector3.RIGHT * pitch
			for point in [u,u+dx,v,v,u+dx,v+dx]:
				_point(point,norm)
		# A short hem with a curved lower edge. The back is also visible
		# from the sidewalk through the two-sided fabric material.
		var top := Vector3(x,2.37,-depth-1.18)
		var center := top + Vector3.RIGHT * pitch*.5
		var prior := top
		for j in 7:
			var a := PI*j/6.0
			var point := center + Vector3(-cos(a)*pitch*.5,-.054-.13*sin(a),0)
			for v in [center, prior, point]:
				_point(v, Vector3.FORWARD)
			prior = point
		for v in [center,prior,top + Vector3.RIGHT * pitch]:
			_point(v, Vector3.FORWARD)
	# Keep the central balcony of painted row shops free.
	for x in ([0.0] if narrow else [-2.48,2.48]):
		var p := Vector3(x,3.77,-depth-.415)
		_form(_box,p,Vector3(1.63,.225,.32),"9f5134")
		_form(_box,p+Vector3.UP*.095,Vector3(1.72,.074,.37),"d38a4f")
		for j in 6:
			var at := p + Vector3((j-2.5)*.26,.184,-.035)
			_form(_bud,at,Vector3(.23,.17,.20),LEAVES[j%3])
			_form(_bud,at+Vector3(.02,.117+.05*(j%2),-.067),Vector3(.123,.115,.117),FLOWERS[j%4])
