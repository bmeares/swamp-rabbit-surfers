extends RefCounted
# b37 MOVE: tree crowns have no colliders (street trees and the streamed aerial forest are MultiMesh cells), so cameras
# ask this instead. world.tree_spots / tree_species list every built tree.
#   is_in_canopy(pos)             the point is inside a crown (plus CROWN_PAD)
#   occluded_by_canopy(from, to)  the segment passes through a crown (sampled every ~0.6 m)
#   in_crown(pos)                 inside a crown's body (no pad)
# All take an optional world node (default /root/Main/World) and are false when no world / trees are loaded.
# b40 MOVE (re-tuned for CANOPY's final trees; the follow cam swung into crowns on the Falls bank walks):
#   - each crown is its canopy mesh's measured radial profile (crown_profiles.json, tools/build_crown_profiles.gd): per
#     0.5 m ring out from the trunk, the lowest and highest leaf. b37 used a cylinder from 0.28 h for every species:
#     too low for oaks, pines and birches, far too high for crepe myrtle and magnolia skirts.
#   - each tree's real foot and planting scale, from the world's planted transforms (world.nature), looked up once by
#     position. b37 took the terrain raster, which over the Falls holes is the old surface metres above the banks.
const CROWN_PAD := 0.8
const NEAR_R := 12.5        # the widest crown (red maple mature, 10 m of rings) x the 1.15 planting scale + pad
const PROFILES := "res://camera/crown_profiles.json"
static var _prof := {}      # id -> {lo: [], hi: []}
static var _ring := 0.5
static var _tree := {}      # tree index -> [foot y, scale, turn]
static var _by_xz := {}     # Vector2i(x*10, z*10) -> [foot y, scale, turn] from world.nature
static var _world := 0
static var _indexed := -1   # tree_spots.size() when _by_xz was built
static var _nat_n := {}     # nature id -> transforms already in _by_xz (b40 DECKCPU)

static func world() -> Node:
	var ml := Engine.get_main_loop()
	var root: Node = (ml as SceneTree).root if ml is SceneTree else null
	return root.get_node_or_null("Main/World") if root else null

static func profiles() -> Dictionary:
	if _prof.is_empty() and FileAccess.file_exists(PROFILES):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PROFILES))
		if d is Dictionary:
			_prof = d.get("trees", {})
			_ring = float(d.get("ring_m", 0.5))
	return _prof

# [foot y, planting scale, turn] of tree i; without the turn when the world did not write the tree down.
static func warm(wn: Node) -> void:
	if wn == null or not ("tree_spots" in wn): return
	var wid := wn.get_instance_id()
	if _world != wid:
		_world = wid
		_tree.clear()
		_entry.clear()
		_indexed = -1
		_by_xz.clear()
		_nat_n.clear()
	var ts_size: int = wn.tree_spots.size()
	if _indexed == ts_size: return
	_indexed = ts_size
	var nat = wn.get("nature")
	if not (nat is Dictionary): return
	var prof := profiles()
	for id in nat:
		var arr = nat[id]
		if not (arr is Array): continue
		var sid := str(id)
		if sid.begins_with("_") or not prof.has(sid): continue
		var from: int = _nat_n.get(id, 0)
		if from > arr.size(): from = 0  # rebuilt smaller: index it again
		for j in range(from, arr.size()):
			var xf = arr[j]
			if xf is Transform3D:
				_by_xz[Vector2i(roundi(xf.origin.x * 10.0), roundi(xf.origin.z * 10.0))] = [xf.origin.y, xf.basis.get_scale().x, xf.basis.get_euler().y]
		_nat_n[id] = arr.size()

static func planted(wn: Node, i: int) -> Array:
	if _world == wn.get_instance_id() and _tree.has(i): return _tree[i]
	warm(wn)
	if _tree.has(i): return _tree[i]
	var tp: Vector2 = wn.tree_spots[i]
	var e = _by_xz.get(Vector2i(roundi(tp.x * 10.0), roundi(tp.y * 10.0)))
	if e == null:  # not in nature (an old build): the planting surface, the largest scale
		var y: float
		if wn.has_method("_plant_at"): y = wn._plant_at(tp).y
		else:
			var terrain = wn.get("terrain")
			y = terrain.height(tp.x, tp.y) if terrain and terrain.has_method("height") else 0.0
		e = [y, 1.15]
	_tree[i] = e
	return e

# Tree i as the queries need it, built once: [x, z, foot y, scale, reach (m), lo: PackedFloat32Array, hi, ring (m)]
# (profiles scaled to metres above the foot; no profile = b37's cylinder from 0.28 h, radius 0.36 h, as one ring).
static var _entry := {}
static func entry(wn: Node, i: int) -> Array:
	var e = _entry.get(i)
	if e != null and _world == wn.get_instance_id(): return e
	if _world != wn.get_instance_id(): _entry.clear()
	var id: String = wn.tree_species[i] if i < wn.tree_species.size() else ""
	var pl := planted(wn, i)
	var s: float = pl[1]
	var tp: Vector2 = wn.tree_spots[i]
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	var ring := _ring * s
	var pr = profiles().get(id)
	if pr == null:
		var h: float = float(wn._tt_h.get(id, 12.0)) * s
		ring = h * 0.36
		lo.append(h * 0.28)
		hi.append(h)
	else:
		for v in pr.lo: lo.append(float(v) * s)
		for v in pr.hi: hi.append(float(v) * s)
	e = [tp.x, tp.y, float(pl[0]), s, ring * lo.size(), lo, hi, ring]
	_entry[i] = e
	return e

static func _inside(e: Array, at: Vector3, pad: float) -> bool:
	var dx: float = at.x - float(e[0])
	var dz: float = at.z - float(e[1])
	var reach: float = float(e[4]) + pad
	var d2 := dx * dx + dz * dz
	if d2 >= reach * reach: return false
	var d := sqrt(d2)
	var ring: float = e[7]
	var lo: PackedFloat32Array = e[5]
	var hi: PackedFloat32Array = e[6]
	var k0 := maxi(0, int((d - pad) / ring))
	var k1 := mini(int((d + pad) / ring), lo.size() - 1)
	if k0 >= lo.size(): return false
	var ylo := INF
	var yhi := -INF
	for k in range(k0, k1 + 1):
		ylo = minf(ylo, lo[k])
		yhi = maxf(yhi, hi[k])
	var y: float = at.y - float(e[2])
	return y > ylo - pad and y < yhi + pad

# Inside tree i's crown, grown by pad (m) all round?
static func in_tree(wn: Node, i: int, at: Vector3, pad: float) -> bool:
	return _inside(entry(wn, i), at, pad)

static func _near(wn: Node, c: Vector3, r: float) -> Array:
	var out := []
	for i in wn.trees_near(Vector2(c.x, c.z), r):
		out.append(entry(wn, i))
	return out

static func _hit(wn: Node, at: Vector3, pad: float) -> bool:
	for e in _near(wn, at, NEAR_R):
		if _inside(e, at, pad): return true
	return false

static func _ok(wn: Node) -> bool:
	return wn != null and wn.has_method("trees_near") and not wn.tree_spots.is_empty()

static func is_in_canopy(pos: Vector3, wn: Node = null) -> bool:
	wn = wn if wn else world()
	return _ok(wn) and _hit(wn, pos, CROWN_PAD)

# b40: the point is inside a crown's body (no pad). The follow cam skips avoidance when the rider's own head is "in" a
# crown (pulling in cannot clear it).
static func in_crown(pos: Vector3, wn: Node = null) -> bool:
	wn = wn if wn else world()
	return _ok(wn) and _hit(wn, pos, 0.0)

static func occluded_by_canopy(from: Vector3, to: Vector3, wn: Node = null) -> bool:
	wn = wn if wn else world()
	if not _ok(wn): return false
	var n := maxi(1, int(from.distance_to(to) / 0.6))
	var mid := from.lerp(to, 0.5)
	var near := []
	var a2 := Vector2(from.x, from.z)
	var b2 := Vector2(to.x, to.z)
	for e in _near(wn, mid, NEAR_R + from.distance_to(to) * 0.5):  # only crowns the sight line's footprint reaches
		var q := Vector2(e[0], e[1])
		var closest := Geometry2D.get_closest_point_to_segment(q, a2, b2)
		if closest.distance_to(q) < float(e[4]): near.append(e)
	if near.is_empty(): return false
	for j in range(0, n + 1):
		var at := from.lerp(to, float(j) / n)
		for e in near:
			if _inside(e, at, 0.0): return true  # through a crown's body (no pad on the sight line)
	return false

# b40 CAMTUNE: the canopy shader's camera clearance (world/canopy.gdshader clear_*): leaf blobs near the lens and along
# the sight line to the rider shrink away (trunks and limbs too, to the line down their middle), so the follow cam keeps its height and distance under trees (replaces the
# FEEL / MOVE dip and duck). The follow cam calls this at 10 Hz; materials are only touched when a value changes.
const WORLD_CANOPY = preload("res://world/canopy.gd")
const CLEAR_ON := true      # flip to false for the b40 look (no clearance; player.gd CAMTUNE_CANOPY also brings the dip back)
static var _clear := [-1.0, -1.0, 0, 0.0]
static var wide := Vector2.ZERO   # while everybody shares one picture (coop/shared_view.gd): how far away its lens is, and half of how far apart they are
static var stage := Vector2.ZERO  # a place with a lens of its own (Tina's yard): how far off its middle is, and how wide a view of it the leaves leave free
static func set_clearance(on: bool, arm: float) -> void:
	if not on and stage.x <= 0.0:  # the photo camera (ui/photo_mode.gd) looks at the rider too: the same free view
		var wn := world()
		var vc: Camera3D = wn.get_viewport().get_camera_3d() if wn else null
		if vc and vc.name == &"PhotoCam" and vc.get_parent().has_method("me"):
			var who: Node3D = vc.get_parent().me()
			if who:
				on = true
				arm = vc.global_position.distance_to(who.global_position + Vector3.UP * 1.25)
	var c := 1.0 if (on or stage.x > 0.0) and CLEAR_ON else 0.0
	var l := snappedf(stage.x if stage.x > 0.0 else (wide.x if wide.x > 0.0 else arm), 0.25)
	var r := snappedf(stage.y, 0.5) if stage.x > 0.0 else (snappedf(1.7 + wide.y, 0.5) if wide.x > 0.0 else 1.7)
	var n: int = WORLD_CANOPY.mats.size()
	if c == _clear[0] and absf(l - _clear[1]) < 0.2 and n == _clear[2] and r == _clear[3]: return
	_clear = [c, l, n, r]
	for m: ShaderMaterial in WORLD_CANOPY.mats.values():
		# The ankle-high beds sit below the rider. Clearing their leaves
		# would leave the separate flower heads floating in the air.
		if m.has_meta("flower_bed"): continue
		m.set_shader_parameter("clear_on", c)
		m.set_shader_parameter("clear_len", l)
		m.set_shader_parameter("clear_ray", r)

# Camera trunks follow the canopy asset's bark dimensions, not the world's small
# movement colliders (0.3 m radius, 4 m high; young forest trees omit those).
static var _trunks := {}
static var _trunk_world := 0
static func _trunk(wn: Node, i: int) -> Array:
	if _trunk_world != wn.get_instance_id():
		_trunk_world = wn.get_instance_id()
		_trunks.clear()
	if _trunks.has(i): return _trunks[i]
	var id: String = wn.tree_species[i] if i < wn.tree_species.size() else ""
	var age := id.get_slice("_", id.get_slice_count("_") - 1)
	var base := id.replace("_limbed", "")
	var species := base.trim_suffix("_" + age)
	var radius: float = {"young":0.17, "medium":0.3, "mature":0.48}.get(age,0.48)
	radius = maxf(0.14, radius * (0.6 if species=="crepe_myrtle" else 0.8 if species=="dogwood" else 1.0))
	# Same limbed bark thickening as assets-src/build_tree_canopy.py.
	var meta: Dictionary = WORLD_CANOPY.meta().get(id,{})
	if id.contains("_limbed"):
		var low := INF
		for value in profiles().get(base,{}).get("lo",[]):
			if float(value)>0: low=minf(low,float(value))
		if low<INF: radius *= clampf(pow(float(meta.get("crown_base_m",low))/low,0.35),1.0,1.8)
	var planted_at := planted(wn,i)
	var scale: float = planted_at[1]
	# Enclose the main stem; the existing crown clearance handles leaves.
	var height: float = float(meta.get("height_m",wn._tt_h.get(id,12.0)))
	var top: float = height * (0.95 if species=="loblolly_pine" else 0.6 if species=="southern_magnolia" else 0.825)
	var spot: Vector2 = wn.tree_spots[i]
	var result := [spot.x,spot.y,float(planted_at[0]),top*scale,radius*1.25*scale+(0.25*scale if species=="loblolly_pine" else 0.0)]
	_trunks[i]=result
	return result

# Exact segment/cylinder intervals: one nearby-tree query, no sampling or mesh loads.
# How far the lens may stay back without a trunk in the line of sight. The rider's camera decides what to do about it: at once when
# the lens itself would be in the bark (lens_in_bark, with a hand's breadth of air), later when a tree only stands in between.
static var lens_in_bark := false
static func trunk_arm(pivot: Vector3, direction: Vector3, arm: float, wn: Node = null) -> float:
	lens_in_bark=false
	wn=wn if wn else world()
	if not _ok(wn) or not pivot.is_finite() or not direction.is_finite() or arm<=0: return arm
	var planar := Vector2(direction.x,direction.z)
	var a := planar.length_squared()
	var mid := pivot+direction*arm*.5
	var limit := arm
	for i in wn.trees_near(Vector2(mid.x,mid.z),arm*.5+2.0):
		var trunk := _trunk(wn,i)
		var offset := Vector2(pivot.x-float(trunk[0]),pivot.z-float(trunk[1]))
		var radius: float = float(trunk[4])
		var bark: bool = (offset+planar*arm).length_squared()<pow(radius+.28,2.0)
		if bark: radius+=.28
		var start := 0.0
		var end := arm
		if a<.000001:
			if offset.length_squared()>radius*radius: continue
		else:
			var b := offset.dot(planar)
			if b>0.0: continue  # the tree stands in front of her or beside her, not between her and the lens
			var discriminant := b*b-a*(offset.length_squared()-radius*radius)
			if discriminant<0: continue
			var root := sqrt(discriminant)
			start=maxf(start,(-b-root)/a)
			end=minf(end,(-b+root)/a)
		var bottom: float = float(trunk[2])-.28
		var top: float = float(trunk[2])+float(trunk[3])+.28
		if absf(direction.y)<.000001:
			if pivot.y<bottom or pivot.y>top: continue
		else:
			var y0 := (bottom-pivot.y)/direction.y
			var y1 := (top-pivot.y)/direction.y
			start=maxf(start,minf(y0,y1))
			end=minf(end,maxf(y0,y1))
		if start<=end:
			limit=minf(limit,maxf(.5,start-.10))
			if bark: lens_in_bark=true
	return minf(arm,limit)
