extends RefCounted
## One offline subdivision of the player's modular wardrobe. Weld geometry for
## curvature only. Keep the original paint seams and four joint influences.
const Kit = preload("res://content/char_kit.gd")

static func refine(source: ArrayMesh, head: Vector3) -> ArrayMesh:
	var a := Kit.merge_arrays([Kit.part_arrays(source)])
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var color: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var neighbors := {}
	var normal_sum := {}
	for point in pos:
		neighbors[point] = {}
		normal_sum[point] = Vector3.ZERO
	for tri in range(0,indices.size(),3):
		var a0 := pos[indices[tri]]
		var a1 := pos[indices[tri+1]]
		var a2 := pos[indices[tri+2]]
		var normal := (a2-a0).cross(a1-a0).normalized()
		for k in 3:
			var point := pos[indices[tri+k]]
			normal_sum[point] += normal
			neighbors[point][pos[indices[tri+(k+1)%3]]] = true
			neighbors[point][pos[indices[tri+(k+2)%3]]] = true
	var original := pos.duplicate()
	for i in pos.size():
		var p := original[i]
		var n: Vector3 = normal_sum[p].normalized()
		if n.length_squared()>.1: normals[i] = n
		var delta := Vector3.ZERO
		for other in neighbors[p]: delta += other-p
		pos[i] += (delta*.27/neighbors[p].size()).limit_length(.008)
	var refined := PackedInt32Array()
	var midpoints := {}
	for tri in range(0,indices.size(),3):
		var mid := []
		for k in 3:
			var u := indices[tri+k]
			var v := indices[tri+(k+1)%3]
			var key := Vector2i(mini(u,v),maxi(u,v))
			if not midpoints.has(key):
				midpoints[key] = pos.size()
				var edge := pos[v]-pos[u]
				var lift := normals[v]*edge.dot(normals[v])-normals[u]*edge.dot(normals[u])
				pos.append((pos[u]+pos[v])*.5+(lift*.09375).limit_length(.008))
				normals.append((normals[u]+normals[v]).normalized())
				color.append(color[u].lerp(color[v],.5))
				uv.append(uv[u].lerp(uv[v],.5))
				var influence := {}
				for point in [u,v]:
					for j in 4:
						var ix: int = point*4+j
						var joint := bones[ix]
						if weights[ix]>0: influence[joint] = influence.get(joint,0.)+weights[ix]
				var joints := influence.keys()
				joints.sort_custom(func(l,r): return influence[l]>influence[r])
				var total := 0.
				for j in mini(4,joints.size()): total += influence[joints[j]]
				for j in 4:
					bones.append(joints[j] if j<joints.size() else 0)
					weights.append(influence[joints[j]]/total if j<joints.size() else 0.)
			mid.append(midpoints[key])
		for k in 3: refined.append_array([indices[tri+k],mid[k],mid[(k+2)%3]])
		refined.append_array(mid)
	for i in pos.size():
		pos[i] = head + Kit.RIDER_HEAD_OFFSET + (pos[i]-head)*Kit.RIDER_HEAD_SCALE
	a[Mesh.ARRAY_INDEX] = refined
	var mesh := Kit.mesh_of(a)
	mesh.set_meta("preserved_head_detail",true)
	return mesh
