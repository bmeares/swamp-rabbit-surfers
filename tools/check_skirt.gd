extends SceneTree
## Do legs stay under skirts? Poses the baked meshes on the CPU through every clip and
## ride and measures how far a leg sticks out of the cloth that covers it at rest.
## tools/run_check.sh check_skirt   (-- --list prints the worst poses of every figure)
const Kit = preload("res://content/char_kit.gd")
const PEEK := .006        # what the eye forgives, near
const PEEK_FAR := .03     # the distant version is some pixels tall
const STRETCH := 6.       # how much longer a stretch of hem may get
const RIDES := {"jetpack": ["fly"], "longboard": ["ride/drive", "ride/coast"], "scooter": ["ride/drive", "ride/coast"],
	"bmx": ["ride/drive", "ride/coast"], "bike": ["pedal", "coast"], "ebike": ["pedal"], "cargo_bike": ["pedal"], "trishaw": ["pedal"]}
var failures := 0
var rig: Skeleton3D
var seen := {}

func _initialize(): run.call_deferred()

func check(ok: bool, message: String):
	print("SKIRT ", "PASS " if ok else "FAIL ", message)
	if not ok: failures += 1

func snap():
	for i in rig.get_bone_count(): seen[rig.get_bone_name(i)] = rig.get_bone_global_pose(i)

# Rides place feet and hips after the clip, so their poses are read when the skeleton is done.
func rider_poses(build: String) -> Array:
	var p: CharacterBody3D = load("res://player/player.gd").new()
	p.name = "1"
	root.add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	p.appearance = {"build": build, "outfit": "sundress", "hair": "bob", "face": "oval", "skin_tone": 1, "hair_colour": 1}
	p.mode = "walk"
	for i in 2: await process_frame
	load("res://home/poses.gd").install(p)
	var poses := clip_poses(p.rider_anim, p.rider_skel)
	for mode: String in RIDES:
		p.mode = mode
		for i in 2: await process_frame
		rig = p.rider_skel
		rig.skeleton_updated.connect(snap)
		var contact = p.get_node_or_null("RideContact")
		for clip: String in RIDES[mode]:
			for f in 12:
				p.rider_anim.play(clip)
				p.rider_anim.seek(p.rider_anim.get_animation(clip).length*f/12., true)
				p.rider_anim.pause()
				for e in p._veh_bones:
					if e.crank_i>=0: e.skel.set_bone_pose_rotation(e.crank_i, e.crank_q*Quaternion(Vector3.UP, -TAU*f/12.))
				if mode=="bmx": load("res://player/new_rides.gd").animate(p.visual, 0., 0., f/12.)
				if contact: contact.sync()
				seen = {}
				for i in 2: await process_frame
				if seen.is_empty(): snap()
				poses.append(["%s %s %d/12" % [mode, clip, f], seen])
	p.free()
	return poses

func clip_poses(anim: AnimationPlayer, sk: Skeleton3D) -> Array:
	var poses := []
	rig = sk
	for clip in anim.get_animation_list():
		for f in 12:
			anim.play(clip)
			anim.seek(anim.get_animation(clip).length*f/12., true)
			sk.force_update_all_bone_transforms()
			seen = {}
			snap()
			poses.append(["%s %d/12" % [clip, f], seen])
	return poses

# Sort a baked figure into cloth, legs and top, by where its closed shells are and what carries them.
func cut(a: Array, skin: Skin) -> Dictionary:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var tri: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var names := []
	var at := {}
	for i in skin.get_bind_count():
		names.append(String(skin.get_bind_name(i)))
		at[names[i]] = skin.get_bind_pose(i).affine_inverse().origin
	var spots := {}
	var spot := PackedInt32Array()
	var parent := []
	for i in v.size():
		# Two thighs may touch in the middle; they are still two legs.
		var own := {"L": 0., "R": 0.}
		for k in range(i*4,i*4+4):
			for side in own:
				if names[bones[k]] in ["thigh."+side,"shin."+side]: own[side] += weights[k]
		var key := Vector4i(roundi(v[i].x*5000.),roundi(v[i].y*5000.),roundi(v[i].z*5000.),1 if own.L>.99 else (2 if own.R>.99 else 0))
		if not spots.has(key):
			spots[key] = parent.size()
			parent.append(parent.size())
		spot.append(spots[key])
	var top := func(i: int) -> int:
		while parent[i]!=i: i = parent[i]
		return i
	for i in range(0,tri.size(),3):
		for k in [1,2]: parent[top.call(spot[tri[i+k]])] = top.call(spot[tri[i]])
	var shells := {}
	for i in v.size():
		var id: int = top.call(spot[i])
		if not shells.has(id): shells[id] = {"box": AABB(v[i],Vector3.ZERO), "L": 0., "R": 0., "n": 0}
		var s: Dictionary = shells[id]
		s.box = s.box.expand(v[i])
		s.n += 1
		for k in 4:
			var bone: String = names[bones[i*4+k]]
			for side in ["L","R"]:
				if bone in ["thigh."+side,"shin."+side]: s[side] += weights[i*4+k]
	var hips: Vector3 = at.hips
	var size := hips.y/.98    # children wear the same cut, smaller
	var kind := {}
	for id in shells:
		var s: Dictionary = shells[id]
		if s.L>s.n*.97: kind[id] = "L"
		elif s.R>s.n*.97: kind[id] = "R"
		elif s.box.size.x>.45*size and s.box.position.y<hips.y-.25*size and s.box.end.y>hips.y: kind[id] = "cloth"
		elif s.box.size.x>.35*size and s.box.end.y>hips.y+.35*size and s.box.position.y<hips.y+.1: kind[id] = "top"
	var out := {"names": names, "at": at, "skin": skin, "v": v, "bones": bones, "weights": weights, "spot": spot,
		"color": a[Mesh.ARRAY_COLOR], "tint": a[Mesh.ARRAY_TEX_UV], "cloth": PackedInt32Array(), "inside": PackedInt32Array(), "top": PackedInt32Array(), "legs": {"L": {}, "R": {}}, "hem": INF}
	for i in range(0,tri.size(),3):
		var part = kind.get(top.call(spot[tri[i]]))
		if part=="top": out.top.append_array(tri.slice(i,i+3))
		if part!="cloth": continue
		var n := (v[tri[i+2]]-v[tri[i]]).cross(v[tri[i+1]]-v[tri[i]]).normalized()
		var mid := (v[tri[i]]+v[tri[i+1]]+v[tri[i+2]])/3.
		if n.dot(Vector3(mid.x*.5,0,mid.z).normalized())>.3:
			out.cloth.append_array(tri.slice(i,i+3))
			for k in 3: out.hem = minf(out.hem,v[tri[i+k]].y)
		else: out.inside.append_array(tri.slice(i,i+3))
	for i in v.size():
		var part = kind.get(top.call(spot[i]))
		if part in ["L","R"] and v[i].y>out.hem+.004: out.legs[part][i] = true
	return out

func posed(cloth: Dictionary, list: Array, bone: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i: int in list:
		var p := Vector3.ZERO
		for k in range(i*4,i*4+4):
			if cloth.weights[k]>0.: p += (bone[cloth.bones[k]]*cloth.v[i])*cloth.weights[k]
		out.append(p)
	return out

# Walk a path and count leaving minus entering. Also where it left last.
func leave(net: TriangleMesh, faces: PackedVector3Array, path: Array) -> Array:
	var count := 0
	var last := Vector3.ZERO
	for j in path.size()-1:
		var from: Vector3 = path[j]
		var way: Vector3 = path[j+1]-from
		for guard in 12:
			var hit := net.intersect_segment(from,path[j+1])
			if hit.is_empty(): break
			var f: int = hit.face_index*3
			var out: bool = (faces[f+2]-faces[f]).cross(faces[f+1]-faces[f]).dot(way)>0.
			count += 1 if out else -1
			if out: last = hit.position
			from = hit.position+way.normalized()*.0002
			if (path[j+1]-from).dot(way)<=0.: break
	return [count,last]

func mesh_of(points: PackedVector3Array) -> TriangleMesh:
	var net := TriangleMesh.new()
	net.create_from_faces(points)
	return net

func look(label: String, arrays: Array, skin: Skin, poses: Array, limit: float, distant := false):
	var c := cut(arrays,skin)
	if c.cloth.is_empty() or c.top.is_empty() or c.legs.L.is_empty() or c.legs.R.is_empty():
		check(false,label+": no skirt, top or legs found")
		return
	var used := {}
	for i in c.cloth: used[i] = used.size() if not used.has(i) else used[i]
	var list := used.keys()
	# The hem: neighbors around the lowest ring. Same place, same weights, or it tears.
	var hem := {}
	var torn := 0.
	var twins := {}
	for i: int in list:
		if twins.has(c.spot[i]):
			for k in 4: torn = maxf(torn,absf(c.weights[i*4+k]-c.weights[twins[c.spot[i]]*4+k]))
		twins[c.spot[i]] = i
	for f in range(0,c.cloth.size(),3):
		for k in 3:
			var i: int = c.cloth[f+k]
			var j: int = c.cloth[f+(k+1)%3]
			if maxf(c.v[i].y,c.v[j].y)<c.hem+.06 and absf(c.v[i].y-c.v[j].y)<.004: hem[Vector2i(used[i],used[j])] = c.v[i].distance_to(c.v[j])
	var worst := 0.
	var where := ""
	var over := 0
	var stretched := 0.
	var flipped := 0.
	var flip_at := ""
	var ranking := []
	for pose in poses:
		var bone := []
		for i in c.names.size(): bone.append(pose[1].get(c.names[i],Transform3D.IDENTITY)*c.skin.get_bind_pose(i))
		var points := posed(c,list,bone)
		var faces := PackedVector3Array()
		for i in c.cloth: faces.append(points[used[i]])
		var net := mesh_of(faces)
		var belly := posed(c,c.top,bone)
		var belly_net := mesh_of(belly)
		var heart: Vector3 = bone[c.names.find("spine")]*(c.at.hips+Vector3.UP*.25*c.at.hips.y/.98)
		var out := 0.
		var spot := Vector3.ZERO
		for side in ["L","R"]:
			var hip: Vector3 = c.at["thigh."+side]
			var knee: Vector3 = c.at["shin."+side]
			var thigh: Transform3D = bone[c.names.find("thigh."+side)]
			var start := thigh*Vector3(hip.x*.78,hip.y-.02,hip.z)
			var legs: Array = c.legs[side].keys()
			var skinned := posed(c,legs,bone)
			for i in legs.size():
				var down := clampf(inverse_lerp(hip.y,knee.y,c.v[legs[i]].y),0.,1.)
				var path := [start,thigh*Vector3(lerpf(hip.x*.78,knee.x,down),lerpf(hip.y,knee.y,down),lerpf(hip.z,knee.z,down)),skinned[i]]
				var left := leave(net,faces,path)
				if left[0]<=0 or leave(belly_net,belly,[heart,skinned[i]])[0]<=0: continue
				var far_out: float = left[1].distance_to(skinned[i])
				if far_out>out: spot = c.v[legs[i]]
				out = maxf(out,far_out)
		ranking.append([out,pose[0],spot])
		if out>limit: over += 1
		if out>worst:
			worst = out
			where = pose[0]
		for e: Vector2i in hem: stretched = maxf(stretched,points[e.x].distance_to(points[e.y])/maxf(hem[e],.012))
		# Cloth never turns its inside out at the hem. The distant mesh ends in
		# long slivers, so it may turn a trace of them.
		var turns := 0.
		var whole := 0.
		for f in range(0,c.cloth.size(),3):
			var a: int = c.cloth[f]
			var n := (faces[f+2]-faces[f]).cross(faces[f+1]-faces[f])
			whole += n.length()
			if maxf(c.v[a].y,maxf(c.v[c.cloth[f+1]].y,c.v[c.cloth[f+2]].y))>c.hem+.06: continue
			var rest: Vector3 = (c.v[c.cloth[f+2]]-c.v[a]).cross(c.v[c.cloth[f+1]]-c.v[a])
			var turned := Vector3.ZERO
			for j in range(f,f+3):
				for k in range(c.cloth[j]*4,c.cloth[j]*4+4): turned += (bone[c.bones[k]].basis*rest)*c.weights[k]
			if n.dot(turned)<0.: turns += n.length()
		turns /= whole
		if turns>flipped:
			flipped = turns
			flip_at = pose[0]
	if "--list" in OS.get_cmdline_user_args():
		ranking.sort_custom(func(a,b): return a[0]>b[0])
		for r in ranking.slice(0,8).filter(func(a): return a[0]>0.): print("   %5.1f mm  %s, the leg at %s" % [r[0]*1000.,r[1],r[2]])
	check(worst<=limit,"%s: a leg sticks out %.1f mm at most%s, in %d of %d poses more than %d mm" % [label,worst*1000.," ("+where+")" if where else "",over,poses.size(),roundi(limit*1000)])
	check(torn<.001 and stretched<STRETCH and flipped<(.03 if distant else .001),"%s: the hem stays whole (stretched %.1f times at most, %.2f%% of the cloth turned%s)" % [label,stretched,flipped*100.," in "+flip_at if flipped>0. else ""])
	if distant: return
	# What lies above the hem is cloth of the skirt too, not shorts or skin.
	var dress: Color = c.color[c.cloth[0]]
	var foreign := 0
	for side in ["L","R"]:
		for i: int in c.legs[side]:
			# The knee of a bare shin is tucked inside the thigh.
			if c.v[i].y<c.hem+.035 or c.names[c.bones[i*4]].begins_with("shin"): continue
			var ink: Color = c.color[i]
			if absf(ink.r-dress.r)+absf(ink.g-dress.g)+absf(ink.b-dress.b)>.02 or absf(c.tint[i].x-c.tint[c.cloth[0]].x)>.01: foreign += 1
	check(foreign==0,"%s: under the skirt the legs wear its cloth (%d points don't)" % [label,foreign])

func surface(part: Array) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var s: Array = part[0]
	for k in [[Mesh.ARRAY_VERTEX,2],[Mesh.ARRAY_COLOR,4],[Mesh.ARRAY_TEX_UV,5],[Mesh.ARRAY_BONES,6],[Mesh.ARRAY_WEIGHTS,7],[Mesh.ARRAY_INDEX,8]]: a[k[0]] = s[k[1]]
	return a

func town_poses(path: String) -> Array:
	var body: Node3D = Kit.template(path).bare.instantiate()
	root.add_child(body)
	var poses := clip_poses(body.find_children("*","AnimationPlayer",true,false)[0],body.find_children("*","Skeleton3D",true,false)[0])
	body.free()
	return poses

func run():
	for build in ["female","male"]:
		var poses: Array = await rider_poses(build)
		var stock = load("res://assets/characters/town/rider_wardrobe_%s.res" % build)
		var near: ArrayMesh = load("res://sunday/cast/%s_outfit_sundress.res" % build)
		look("rider "+build,near.surface_get_arrays(0),stock.binding,poses,PEEK)
		look("rider %s, far" % build,surface(stock.distant.outfit_sundress),stock.binding,poses,PEEK_FAR,true)
	for family in ["average_female","average_male","elder","child"]:
		var stock = load("res://assets/characters/town/%s.res" % family)
		var poses := town_poses(Kit.NPC % family)
		for style in ["sundress","blazer_skirt"]:
			if not stock.primary.has("outfit_"+style): continue
			look("%s %s" % [family,style],surface(stock.primary["outfit_"+style]),stock.binding,poses,PEEK)
			look("%s %s, far" % [family,style],surface(stock.distant["outfit_"+style]),stock.binding,poses,PEEK_FAR,true)
	for far in ["","_far"]:
		var mesh: ArrayMesh = load("res://sunday/cast/shanna_raines%s.res" % far)
		var rig_path: String = str(mesh.get_meta("rig")).replace("_lod1","")
		look("cardigan skirt"+(", far" if far else ""),mesh.surface_get_arrays(0),Kit.template(rig_path).mi.body.skin,town_poses(rig_path),PEEK_FAR if far else PEEK,far!="")
	print("SKIRT DONE failures=",failures)
	quit(1 if failures else 0)
