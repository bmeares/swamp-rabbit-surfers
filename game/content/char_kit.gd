extends RefCounted
# b40 CHAR: the stylised low-poly character kit (game/assets/characters, built by blender/characters/build_kit.py on the
# same Codex rigs and clips). content.gd npc_body() dresses a resident with it when ON; the player's wardrobe rider
# (player.gd) uses the rider_wardrobe_* kit glbs the same way.
#  - Parts keep the Codex names (body, face_*, hair_*, outfit_*), plus prop_* (guitar, book, clipboard, bike).
#  - The chosen parts are merged into ONE skinned mesh (cached per part set) on one shared ShaderMaterial; per-person
#    colours are instance uniforms (kit.gdshader). A resident is one draw call per LOD instead of four.
#  - likeness.json: the eight real people's signature looks, props and personality idles (merged over npcs.json rows).
# ON since Bennett approved the b40 lineup (2026-10-07). SRS_CHAR_KIT=0 or --no-char-kit flips back to the Codex bodies.
const ON_DEFAULT := true  # Bennett approved the lineup 2026-10-07
static var on: bool = (ON_DEFAULT or OS.get_environment("SRS_CHAR_KIT") == "1" or "--char-kit" in OS.get_cmdline_user_args()) \
	and OS.get_environment("SRS_CHAR_KIT") != "0" and "--no-char-kit" not in OS.get_cmdline_user_args()

const NPC = "res://assets/characters/npc/%s.glb"
const RIDER = "res://assets/characters/rider/%s.glb"
const SHADER = preload("res://assets/characters/kit.gdshader")
const LIKENESS = "res://assets/characters/likeness.json"
# role outfits keep their own colours (barista apron, trolley vest, Furman purple) unless the row sets outfit_colour
const ROLE := ["barista", "biketaxi", "furman", "gardener", "trolley", "uniform"]
const BADGE_AT := Vector3(0, 1.21, -0.142)  # chest front of the kit torso (Codex bodies: 0, 1.22, -0.24)
# Godot measures visibility ranges from each instance's AABB centre. Keep both
# rigs and their parts on one centre even as the skinned bounds change in motion.
const CHARACTER_BOUNDS := AABB(Vector3(-1.25, -.75, -1.65), Vector3(2.5, 3.5, 3.3))
# Players also dive forward and tread water below their origin. Keep the same
# centre (0, 1, 0) while allowing for those poses, including the helmet.
const RIDER_BOUNDS := AABB(Vector3(-1.25, -1.75, -2.5), Vector3(2.5, 5.5, 5.0))
# Godot 4.8 includes both endpoints. End one binary32 step below 40 m so
# exactly one rig draws at the boundary (see tools/check_rider.gd --render).
const NEAR_END := 40.0 - 1.0 / (1 << 18)
const CACHE_MAX := 320
const CLOTHES := ["#C8553D", "#E9A23B", "#4F7F4A", "#3E6E8E", "#7A5C99", "#D97D8F", "#2F4858", "#E8D7B0", "#8C6A4A", "#5E9EA0",
	"#B5C46A", "#A63D40", "#F2E8CF", "#6B8F71", "#3D5A80", "#EE964B", "#9C6B98", "#4A4E69"]

static var _mat: ShaderMaterial
static var _cache := {}
static var _like := {}
static var _neighbors := {}
static var _wardrobes := {}
static var _side := {}

static var _scenes := {}
# kept loaded: a released glb is re-read from disk (~6 ms) the next time a resident with that body spawns
static func scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat

static func likeness() -> Dictionary:
	if _like.is_empty() and FileAccess.file_exists(LIKENESS):
		var d = JSON.parse_string(FileAccess.get_file_as_string(LIKENESS))
		_like = d.get("people", {}) if d is Dictionary else {}
	return _like

# The row with the person's kit look merged over it (only while the kit is on).
static func look(n: Dictionary) -> Dictionary:
	var id := str(n.get("id", ""))
	var l: Dictionary = likeness().get(id, {})
	if l.is_empty():
		if _neighbors.is_empty():
			var path := "res://assets/characters/residents.json"
			if FileAccess.file_exists(path):
				_neighbors = JSON.parse_string(FileAccess.get_file_as_string(path))
		l = _neighbors.get(id, {})
	if l.is_empty():
		return n
	var out := n.duplicate()
	for k in l:
		if not str(k).begins_with("_"):
			out[k] = l[k]
	return out

static func npc_path(name: String) -> String:
	# Sturdy residents use the adult rig with a wider body.
	var p := NPC % name.replace("sturdy_", "average_")
	return p if ResourceLoader.exists(p) else ""

static func is_kit(path: String) -> bool:
	return path.begins_with("res://assets/characters/")

static func sidecar(path: String) -> Dictionary:
	var base := path.get_basename().trim_suffix("_lod1") + ".json"
	if not _side.has(base):
		var d = JSON.parse_string(FileAccess.get_file_as_string(base)) if FileAccess.file_exists(base) else {}
		_side[base] = d if d is Dictionary else {}
	return _side[base]

# b40 RIDERCACHE: every kit glb is instantiated ONCE into a bare template scene (root, skeleton, AnimationPlayer; the
# parts' meshes, skins and transforms kept as data). A body is that bare scene instantiated plus only the parts it wears, so the full wardrobe (35-43 parts) is
# never instantiated and freed per spawn.
#  - The merge reads the parts' vertex arrays from the CPU-side sidecar <glb>.arrays.bin (tools/bake_kit_arrays.gd
#    --write), never from the mesh: on a GPU renderer ArrayMesh.surface_get_arrays is a synchronous GPU readback, ~1 ms
#    a surface on the M1, and that made a new crowd look cost 15-36 ms (docs/CHECKPOINT-b40-ridercache.md).
#  - A part whose sidecar entry is missing or stale (vertex/index counts differ from the glb) falls back to that
#    readback (counted in stats().readbacks; check_b40_char asserts 0).
const ARRAYS := ".arrays.bin"
static var _tpls := {}
static var _stats := {"readbacks": 0, "sync_looks": 0, "async_looks": 0, "subs": 0, "stale_parts": 0}

static func stats() -> Dictionary:
	var o := _stats.duplicate()
	o.rider_looks = _rready.size()
	o.pending = _rpending.size()
	return o

static func arrays_path(path: String) -> String:
	return path.get_basename() + ARRAYS

# {part: [[vertex count, index count, V, N, C, UV, BONES, WEIGHTS, INDEX] per surface]}: the bake's format
static func part_arrays(mesh: Mesh) -> Array:
	var out := []
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		out.append([a[Mesh.ARRAY_VERTEX].size(), a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else 0, a[Mesh.ARRAY_VERTEX],
			a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_COLOR], a[Mesh.ARRAY_TEX_UV], a[Mesh.ARRAY_BONES], a[Mesh.ARRAY_WEIGHTS], a[Mesh.ARRAY_INDEX]])
	return out

static func _fresh(mesh: Mesh, e) -> bool:
	if not (e is Array) or e.size() != mesh.get_surface_count():
		return false
	for s in mesh.get_surface_count():
		if e[s][0] != mesh.surface_get_array_len(s) or e[s][1] != mesh.surface_get_array_index_len(s):
			return false
	return true

static func template(path: String) -> Dictionary:
	if _tpls.has(path):
		return _tpls[path]
	var g: Node3D = scene(path).instantiate()
	var side = {}
	var ap := arrays_path(path)
	if FileAccess.file_exists(ap):
		var f := FileAccess.open_compressed(ap, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		side = f.get_var() if f else {}
	var stale := 0
	var t := {"bare": g, "mi": {}, "parent": {}, "arr": {}, "order": []}
	for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		t.order.append(nm)
		t.parent[nm] = g.get_path_to(mi.get_parent())
		t.mi[nm] = {"mesh": mi.mesh, "skin": mi.skin, "skeleton": mi.skeleton, "transform": mi.transform, "cast_shadow": mi.cast_shadow}
		if side is Dictionary and side.has(nm):
			if _fresh(mi.mesh, side[nm]):
				t.arr[nm] = side[nm]
			else:
				stale += 1
		mi.get_parent().remove_child(mi)
		mi.free()
	_stats.stale_parts += stale
	if stale > 0:
		push_warning("char_kit: %s is stale for %s; rebake with tools/bake_kit_arrays.gd --write" % [ap, path])
	t.bare = PackedScene.new()  # a scene, not a node: static vars must not hold nodes (leaked at exit)
	t.bare.pack(g)
	g.free()
	_tpls[path] = t
	return t

static func _arrays_of(t: Dictionary, nm: String) -> Array:
	if not t.arr.has(nm):
		_stats.readbacks += t.mi[nm].mesh.get_surface_count()
		t.arr[nm] = part_arrays(t.mi[nm].mesh)
	return t.arr[nm]

static func neighbor_template(path: String, far: bool) -> Dictionary:
	var family := path.get_file().get_basename().trim_suffix("_lod1")
	if not family.begins_with("rider_"):
		if family.ends_with("_female"): family = "average_female"
		elif family.ends_with("_male"): family = "average_male"
	if not _wardrobes.has(family):
		var res := "res://assets/characters/town/%s.res" % family
		if not ResourceLoader.exists(res): return template(path)
		var stock: Resource = load(res)
		var near: Dictionary = stock.template(false)
		var distant: Dictionary = stock.template(true)
		# Some reduced hair shells cut through the scalp. The town's
		# reduced faces omit glasses and stubble entirely. Reuse just those
		# CPU-side parts, still merged in a single draw for crowd actors.
		var keep := ["face_glasses", "face_stubble"]
		if family.begins_with("rider_"):
			keep = ["hair_crop", "hair_curls", "hair_bun", "hair_ponytail",
				"hair_bald", "hair_tucked", "hair_cap", "hair_under_long"]
		distant.arr = distant.arr.duplicate()
		for key in keep:
			if near.arr.has(key): distant.arr[key] = near.arr[key]
		_wardrobes[family] = [near, distant]
	return _wardrobes[family][int(far)]

# One kit glb dressed for row n: pick parts (same seed -> same choices for LOD0 and LOD1), merge, tint, idle.
static func dress(path: String, n: Dictionary, col: Color, vis: Array, skins_fallback: Array, hairs_fallback: Array) -> Node3D:
	var t := neighbor_template(path, vis[0] > 0.0)
	var g: Node3D = t.bare.instantiate()
	var shape: Array = n.get("body_scale", [1.0, 1.0, 1.0])
	g.scale = Vector3(shape[0], shape[1], shape[2])
	if not n.has("body_scale") and n.get("age_band") != "child":
		match n.get("body_type"):
			"sturdy": g.scale *= Vector3(1.13, 1.0, 1.11)
			"slim": g.scale *= Vector3(.95, 1.0, .95)
			"athletic": g.scale *= Vector3(1.025, 1.025, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(n.id)
	var keep := {"body": true}
	for part in ["face", "hair", "outfit"]:
		var names: Array = []
		for nm: String in t.order:
			if not nm.begins_with(part + "_"):
				continue
			if part == "hair" and (nm == "hair_tucked" or nm.begins_with("hair_under_")):
				continue
			names.append(nm)
		if names.is_empty():
			continue
		var want: String = part + "_" + str(n.get("outfit_style" if part == "outfit" else part, ""))
		if part == "outfit" and want not in names and t.mi.has("outfit_casual"):
			# The apron, staff uniform and trolley cap belong to their jobs.
			names = names.filter(func(key): return key in ["outfit_casual","outfit_runner",
				"outfit_cardigan","outfit_hoodie","outfit_henley","outfit_cycling","outfit_vest_top"])
		keep[want if want in names else names[rng.randi() % names.size()]] = true
	for pr in n.get("trimmings", []):
		keep["trim_" + str(pr)] = true
	for pr in n.get("props", []):
		keep["prop_" + str(pr)] = true
	var side := sidecar(path)
	var skins: Array = side.get("skin_palette_srgb", []).map(func(h): return Color(h))
	var hairs: Array = side.get("hair_palette_srgb", []).map(func(h): return Color(h))
	if skins.is_empty(): skins = skins_fallback
	if hairs.is_empty(): hairs = hairs_fallback
	var skin: Color = skins[rng.randi() % skins.size()]
	var hair: Color = hairs[-1] if n.get("age_band") == "senior" and rng.randf() < 0.7 else hairs[rng.randi() % maxi(1, hairs.size() - 1)]
	skin = Color(n.skin_colour) if n.has("skin_colour") else skin
	hair = Color(n.hair_colour) if n.has("hair_colour") else hair
	var style := str(n.get("outfit_style", ""))
	if not n.has("outfit_colour") and style in ROLE:
		col = Color.WHITE  # retain authored uniforms
	elif not n.has("outfit_colour"):
		col = Color(CLOTHES[absi(hash(str(n.id) + "|kit")) % CLOTHES.size()])
	var tint := {
		"outfit_tint": col,
		"outfit_replace": 1.0 if (n.has("outfit_colour") or style not in ROLE) else 0.0,
		"skin_tint": skin,
		"hair_tint": hair,
		"hair_lift": clampf((hair.get_luminance() - 0.55) / 0.35, 0.0, 0.7),
		"accent_tint": Color(n.accent_colour) if n.has("accent_colour") else Color.WHITE,
		"accent_replace": 1.0 if n.has("accent_colour") else 0.0,
	}
	# Close-range named residents share their portrait sculpt with Sunday Rides.
	# The far mesh is cut from the same sculpt. Alternate outfits use the interchangeable kit.
	var ready = null
	if likeness().has(n.id):
		var sculpt := "res://sunday/cast/%s%s.res" % [n.id, "_far" if vis[0] > 0 else ""]
		if ResourceLoader.exists(sculpt):
			var mesh := load(sculpt) as ArrayMesh
			if mesh and mesh.get_meta("rig","") == path and mesh.get_meta("outfit","") == style:
				keep.erase("prop_helmet")
				ready = {_skinned(t,keep,path)[1]: mesh}
	build(g, t, keep, path, tint, vis, vis[0] > 0.0, ready)
	var ap: AnimationPlayer = g.find_children("*", "AnimationPlayer", true, false).front() if g.find_children("*", "AnimationPlayer", true, false) else null
	if ap:
		preload("res://content/social_animation.gd").fix_wave(ap)
		personality(ap, str(n.get("idle", "")))
		for c in ap.get_animation_list():
			var an := ap.get_animation(c)
			if an.loop_mode != Animation.LOOP_LINEAR:  # shared resource: a no-op set still emits changed to every player
				an.loop_mode = Animation.LOOP_LINEAR
		ap.play("idle")
	if n.get("badge", "") != "" and vis[0] == 0.0:
		var badge := Label3D.new()
		badge.text = n.badge
		badge.font_size = 40
		badge.pixel_size = .0016
		badge.position = BADGE_AT
		badge.rotation.y = PI
		badge.outline_size = 8
		badge.modulate = Color.WHITE
		badge.visibility_range_begin = vis[0]
		badge.visibility_range_end = vis[1]
		g.add_child(badge)
	g.set_meta("anim", ap)
	g.set_meta("kit", true)
	return g

# The kept skinned parts of template t, in glb order (the merge order), and their cache key.
static func _skinned(t: Dictionary, keep: Dictionary, key_path: String) -> Array:
	var names: Array = t.order.filter(func(nm): return keep.has(nm) and t.mi[nm].skin != null)
	var sorted := names.duplicate()
	sorted.sort()
	return [names, key_path + "|" + ",".join(sorted)]

# Add the `keep` parts of template t to g (an instance of t.bare): the skinned ones as one merged mesh under the
# skeleton (cache: _cache, or `ready` when given), the rest (props without bones) as copies; all on the shared material.
# tint: the kit.gdshader instance uniforms.
static func build(g: Node3D, t: Dictionary, keep: Dictionary, key_path: String, tint: Dictionary, vis: Array, far := false, ready = null) -> MeshInstance3D:
	var loose: Array = []
	var sk: Array = _skinned(t, keep, key_path)
	for nm: String in t.order:
		if keep.has(nm) and (t.mi[nm].skin == null or not (nm in sk[0])):
			loose.append(nm)
	var merged: MeshInstance3D = null
	if sk[0].size() > 0:
		var mesh: ArrayMesh = ready.get(sk[1]) if ready is Dictionary else null
		if mesh == null:
			mesh = merge_parts(t, sk[0], sk[1])
		if mesh:
			var first: Dictionary = t.mi[sk[0][0]]
			merged = MeshInstance3D.new()
			merged.name = "kit_body"
			merged.mesh = mesh
			merged.skin = first.skin
			g.get_node(t.parent[sk[0][0]]).add_child(merged)
			merged.transform = first.transform
			merged.skeleton = first.skeleton  # a sibling: the same relative path
		else:
			loose += sk[0]
	var out: Array = [merged] if merged else []
	for nm: String in loose:
		var d: Dictionary = t.mi[nm]
		var mi := MeshInstance3D.new()
		mi.name = nm
		mi.mesh = d.mesh
		mi.skin = d.skin
		g.get_node(t.parent[nm]).add_child(mi)
		mi.transform = d.transform
		mi.skeleton = d.skeleton
		mi.cast_shadow = d.cast_shadow
		out.append(mi)
	for mi: MeshInstance3D in out:
		mi.material_override = material()
		for k in tint:
			mi.set_instance_shader_parameter(k, tint[k])
		mi.custom_aabb = CHARACTER_BOUNDS
		mi.visibility_range_begin = vis[0]
		mi.visibility_range_end = NEAR_END if vis[1] == 40.0 else vis[1]
		if far:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # LOD1 (beyond 40 m): its shadow is a few pixels
	return merged

# The merged ArrayMesh of parts `names` of template t (cached in _cache under key). null when they can't merge.
static func merge_parts(t: Dictionary, names: Array, key: String) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var skin0: Skin = t.mi[names[0]].skin
	for nm in names:
		var s: Skin = t.mi[nm].skin
		if s != skin0 and s.get_bind_count() != skin0.get_bind_count():
			return null
	var arr := merge_arrays(names.map(func(nm): return _arrays_of(t, nm)))
	if arr.is_empty():
		return null
	var out := mesh_of(arr)
	if _cache.size() >= CACHE_MAX:
		_cache.erase(_cache.keys()[0])
	_cache[key] = out
	return out

static func mesh_of(arr: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out

# Concatenate parts' surfaces (part_arrays format; same skin, 4 weights a vertex) into Mesh.ARRAY_MAX arrays.
# [] when they can't merge. Pure function of its input: safe on a WorkerThreadPool thread.
static func merge_arrays(parts: Array) -> Array:
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var C := PackedColorArray()
	var U := PackedVector2Array()
	var B := PackedInt32Array()
	var W := PackedFloat32Array()
	var I := PackedInt32Array()
	for surfs: Array in parts:
		for a: Array in surfs:
			var v: PackedVector3Array = a[2]
			var bones = a[6]
			var wts = a[7]
			if bones == null or wts == null or bones.size() != v.size() * 4:
				return []
			var off := V.size()
			V.append_array(v)
			N.append_array(a[3])
			if a[4] != null:
				C.append_array(a[4])
			else:
				for i in v.size(): C.append(Color.WHITE)
			if a[5] != null:
				U.append_array(a[5])
			else:
				for i in v.size(): U.append(Vector2(0.01, 1.0))
			B.append_array(bones)
			W.append_array(wts)
			var idx = a[8]
			if idx == null or idx.is_empty():
				for i in v.size(): I.append(off + i)
			else:
				var base := I.size()
				I.append_array(idx)
				if off > 0:
					for i in idx.size(): I[base + i] += off
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = V
	arr[Mesh.ARRAY_NORMAL] = N
	arr[Mesh.ARRAY_COLOR] = C
	arr[Mesh.ARRAY_TEX_UV] = U
	arr[Mesh.ARRAY_BONES] = B
	arr[Mesh.ARRAY_WEIGHTS] = W
	arr[Mesh.ARRAY_INDEX] = I
	return arr

# The person's personality clip (idle_guitar, idle_bike, ...) plays as their "idle": the player gets its own library so
# the shared imported one is untouched.
static func personality(ap: AnimationPlayer, clip: String):
	if clip == "" or not ap.has_animation(clip) or not ap.has_animation_library(""):
		return
	var src: AnimationLibrary = ap.get_animation_library("")
	var lib := AnimationLibrary.new()
	for nm in src.get_animation_list():
		var animation: Animation = src.get_animation(clip) if nm == &"idle" else src.get_animation(nm)
		# The clipboard and pen are skinned to the hands. Generic conversation /
		# greeting clips otherwise swing them away from the carrying pose.
		if clip == "idle_clipboard" and nm in [&"talk", &"wave"]:
			animation = _clipboard_gesture(animation, src.get_animation(clip))
		lib.add_animation(nm, animation)
	ap.remove_animation_library("")
	ap.add_animation_library("", lib)

static func _clipboard_arm(path: NodePath) -> bool:
	if path.get_subname_count() == 0: return false
	var bone := String(path.get_subname(0))
	return bone.begins_with("upper_arm.") or bone.begins_with("forearm.") or bone.begins_with("hand.")

static func _clipboard_gesture(gesture: Animation, carrying: Animation) -> Animation:
	var out: Animation = gesture.duplicate()
	for i in range(out.get_track_count()-1, -1, -1):
		if _clipboard_arm(out.track_get_path(i)): out.remove_track(i)
	for i in carrying.get_track_count():
		if _clipboard_arm(carrying.track_get_path(i)): carrying.copy_track(i, out)
	out.length = carrying.length
	return out

# --- the player's wardrobe rider (player.gd apply_look): parts stay separate so the Wardrobe can switch them live --------
const GEAR = preload("res://player/gear_visuals.gd")
const CODEX_HEAD := Vector3(0, 1.642, -0.015)  # the Codex rider head centre / half width the gear hats were authored on
const CODEX_HEAD_R := 0.114
# Shared by the offline wardrobe sculpt and the live hat / helmet mounts.
const RIDER_HEAD_SCALE := 1.63
const RIDER_HEAD_OFFSET := Vector3(0,.042,0)

static var _head_meshes := {}
static func preserve_head_detail(mi: MeshInstance3D):
	var source := mi.mesh as ArrayMesh
	if source == null or source.has_meta("preserved_head_detail"): return
	var id := source.get_instance_id()
	if not _head_meshes.has(id):
		var mesh := ArrayMesh.new()
		mesh.blend_shape_mode = source.blend_shape_mode
		for shape in source.get_blend_shape_count(): mesh.add_blend_shape(source.get_blend_shape_name(shape))
		for surface in source.get_surface_count():
			mesh.add_surface_from_arrays(source.surface_get_primitive_type(surface), source.surface_get_arrays(surface), source.surface_get_blend_shape_arrays(surface), {}, source.surface_get_format(surface))
			mesh.surface_set_material(surface, source.surface_get_material(surface))
		mesh.set_meta("preserved_head_detail", true)
		_head_meshes[id] = mesh
	mi.mesh = _head_meshes[id]

# The glasses are one more skinned piece beside the face, the same one near and far; without glasses there is none.
static func _wear_glasses(r: Node3D, id: String, build: String):
	var worn := r.find_child("glasses", true, false) as MeshInstance3D
	var path := "res://sunday/cast/%s_glasses_%s.res" % [build, id]
	if id == "none" or not ResourceLoader.exists(path):
		if worn:
			worn.get_parent().remove_child(worn)
			worn.free()
		return
	if not worn:
		var face := r.find_child("face_oval", true, false) as MeshInstance3D
		worn = face.duplicate(0)
		worn.name = "glasses"
		worn.visible = true
		face.add_sibling(worn)
	if not _frames.has(path): _frames[path] = load(path)
	worn.mesh = _frames[path]

static var _frames := {}

static func _distant_piece(rig: String, parts: Dictionary, node: String, sculpt: String) -> ArrayMesh:
	var key := rig + "|" + sculpt
	if not _head_meshes.has(key):
		var arrays := merge_arrays([parts.get(sculpt, parts[node])])
		if node == "face_oval" and sculpt == "face_freckles" and not parts.has(sculpt):
			# The male kit predates freckles. They have the same profile as
			# Classic, with the expression UV centred on 14 instead of 12
			# (sunday/face.gd). Keep the ears on their ordinary skin channel.
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			for i in uv.size():
				if uv[i].x > 11.5: uv[i].x += 2.0
			arrays[Mesh.ARRAY_TEX_UV] = uv
		var part := mesh_of(arrays)
		part.set_meta("preserved_head_detail", true)
		_head_meshes[key] = part
	return _head_meshes[key]

static func apply_rider_look(r: Node3D, a: Dictionary, riding_helmet: bool, helmet_outfit: bool, w: Dictionary, helmet_col: Color):
	var hat: bool = GEAR.hat_on(a, riding_helmet, helmet_outfit)
	var covered: bool = helmet_outfit or riding_helmet
	var hair_node: String = "hair_tucked" if covered or (hat and GEAR.tuck_hair(a)) else "hair_" + str(a.hair)
	var face_node := "face_" + str(a.face)
	if not r.find_child(face_node, true, false): face_node = "face_oval"  # its sculpt goes on the plain face
	var want := {"outfit_" + str(a.outfit): true, hair_node: true, face_node: true, "body": true}
	if covered:
		want["helmet_riding"] = true
	var skin := Color(w.skin_tones[a.skin_tone].srgb) if w.get("skin_tones", []).size() > a.skin_tone else Color.WHITE
	var hair := Color(w.hair_colours[a.hair_colour].srgb) if w.get("hair_colours", []).size() > a.hair_colour else Color.WHITE
	var far := String(r.name).ends_with("_lod1")
	var rig := str(r.get_meta("kit"))
	var build_name := rig.get_file().get_basename().trim_suffix("_lod1").trim_prefix("rider_wardrobe_")
	var distant := neighbor_template(rig,true) if far else {}
	_wear_glasses(r, str(a.get("glasses", "none")), build_name)
	var frame: Dictionary = w.glasses_colours[a.get("glasses_colour", 0)] if w.has("glasses_colours") else {"srgb": "#FFFFFF"}
	var tint := {"outfit_tint": GEAR.jersey_tint(a), "outfit_replace": 0.0, "skin_tint": skin, "hair_tint": hair,
		"hair_lift": clampf((hair.get_luminance() - 0.55) / 0.35, 0.0, 0.7), "accent_tint": Color.WHITE, "accent_replace": 0.0}
	for mi: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		mi.custom_aabb = RIDER_BOUNDS
		if want.has(n) or n == "hair_under_" + str(a.hair):
			var piece := "face_" + str(a.face) if n == face_node else n
			if far and distant.arr.has(n):
				mi.mesh = _distant_piece(rig, distant.arr, n, piece)
			elif not far:
				var sculpt := "res://sunday/cast/%s_%s.res" % [build_name, piece]
				if ResourceLoader.exists(sculpt): mi.mesh = load(sculpt)
		if (want.has(n) and (n.begins_with("face_") or n.begins_with("hair_"))) or n == "hair_under_" + str(a.hair): preserve_head_detail(mi)
		if n.begins_with("outfit_") or n.begins_with("hair_") or n.begins_with("face_") or n.begins_with("prop_") or n == "body" or n == "helmet_riding":
			mi.visible = want.has(n)
		mi.material_override = material()
		for k in tint:
			mi.set_instance_shader_parameter(k, tint[k])
		if n == "glasses":  # "blend": the sculpt's own tortoise pattern shows through
			mi.set_instance_shader_parameter("accent_tint", Color(frame.get("blend", frame.srgb)))
			mi.set_instance_shader_parameter("accent_replace", 0.0 if frame.has("blend") else 1.0)
			mi.set_instance_shader_parameter("outfit_tint", skin.lerp(Color.WHITE, .2))  # the bare edge of a lens: a glint on her own skin
		if n == "helmet_riding" or n == "hair_cap":
			mi.set_instance_shader_parameter("accent_tint", helmet_col if n == "helmet_riding" else Color.WHITE)
			mi.set_instance_shader_parameter("accent_replace", 1.0 if n == "helmet_riding" else 0.0)
		if far:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# gear hats were authored on the smaller Codex head: fit them onto the kit head
	var side := sidecar(str(r.get_meta("kit")))
	var sks := r.find_children("*", "Skeleton3D", true, false)
	if not sks.is_empty() and side.has("head_centre_godot"):
		var c: Array = side.head_centre_godot
		var k: float = float(side.head_radius) * 0.93 / CODEX_HEAD_R
		var center := Vector3(c[0], c[1], c[2])
		if ResourceLoader.exists("res://sunday/cast/%s_body.res" % a.build):
			sks[0].set_meta("touring_fit",true)
			k *= RIDER_HEAD_SCALE
			center += RIDER_HEAD_OFFSET
		var fit := Transform3D(Basis.from_scale(Vector3.ONE * k), center) * Transform3D(Basis.IDENTITY, -CODEX_HEAD)
		sks[0].set_meta("kit_head_fit", fit)

# A crowd rider (crowd.gd _rider) on the kit: a seeded look in the given wardrobe outfit, parts merged like a resident.
# b40 RIDERCACHE: each look's two merged meshes (LOD0, LOD1) are kept in _rready (up to RIDER_LOOKS looks); a rider is
# then two template duplicates plus its per-person colours (instance uniforms). A seeded look that isn't merged yet is
# merged on a WorkerThreadPool thread, and meanwhile the rider wears a ready look of the same outfit (its own colours).
# Only an outfit with no ready look at all merges on the main thread (prewarm_riders does those under the loading screen).
# wait: always the seeded look (merged now if needed): checks.
const CROWD_HAIR := ["crop", "swept", "long", "bob", "bun", "ponytail", "curls", "afro", "cap", "bald"]
const HELMET_COLS := ["#FFFFFF", "#356B78", "#C8342B", "#E8C23A", "#1E1E1E", "#2F5FA8"]
const RIDER_LOOKS := 160   # of the 244 possible shapes (2 builds x 4 faces x 10 hairs x 5 crowd outfits, helmets tuck hair)
const RIDER_TASKS := 2     # merges in flight
static var _rready := {}   # look key -> [bt, keep]: both LODs' meshes in _rmesh
static var _rmesh := {}    # merge key -> ArrayMesh (never evicted: bounded by RIDER_LOOKS)
static var _routfit := {}  # outfit -> [look keys ready]
static var _rpending := {} # look key -> [task id, holder [arr0, arr1], [merge keys], outfit, look]

static func _rider_paths(bt: String) -> Array:
	var out := []
	for lod in ["", "_lod1"]:
		var path := RIDER % ("rider_wardrobe_" + bt + lod)
		if ResourceLoader.exists(path):
			out.append(path)
	return out

static func _rider_ready(lk: String, outfit: String, look: Array):
	_rready[lk] = look
	if not _routfit.has(outfit):
		_routfit[outfit] = []
	_routfit[outfit].append(lk)

# Finish merges done on the worker threads (main thread: mesh creation).
static func poll_riders():
	for lk in _rpending.keys():
		var p: Array = _rpending[lk]
		if not WorkerThreadPool.is_task_completed(p[0]):
			continue
		WorkerThreadPool.wait_for_task_completion(p[0])
		_rpending.erase(lk)
		var ok := true
		for i in p[2].size():
			if p[1][i] is Array and not p[1][i].is_empty():
				_rmesh[p[2][i]] = mesh_of(p[1][i])
			elif not _rmesh.has(p[2][i]):
				ok = false
		if ok:
			_stats.async_looks += 1
			_rider_ready(lk, p[3], p[4])

static func _rider_merge_now(lk: String, outfit: String, look: Array) -> bool:
	for path in _rider_paths(look[0]):
		var t := neighbor_template(path,path.ends_with("_lod1.glb"))
		var sk := _skinned(t, look[1], path)
		if sk[0].is_empty() or _rmesh.has(sk[1]):
			continue
		var arr := merge_arrays(sk[0].map(func(nm): return _arrays_of(t, nm)))
		if arr.is_empty():
			return false
		_rmesh[sk[1]] = mesh_of(arr)
	_stats.sync_looks += 1
	_rider_ready(lk, outfit, look)
	return true

static func _rider_merge_async(lk: String, outfit: String, look: Array):
	var inputs := []
	var keys := []
	for path in _rider_paths(look[0]):
		var t := neighbor_template(path,path.ends_with("_lod1.glb"))
		var sk := _skinned(t, look[1], path)
		keys.append(sk[1])
		inputs.append([] if _rmesh.has(sk[1]) else sk[0].map(func(nm): return _arrays_of(t, nm)))  # arrays gathered here
	var holder := []
	holder.resize(inputs.size())
	var job := func():
		for i in inputs.size():
			holder[i] = merge_arrays(inputs[i]) if not inputs[i].is_empty() else []
	var id := WorkerThreadPool.add_task(job, false, "kit rider merge")
	var tree := Engine.get_main_loop() as SceneTree
	if tree and not tree.root.tree_exiting.is_connected(finish):
		tree.root.tree_exiting.connect(finish)
	_rpending[lk] = [id, holder, keys, outfit, look]

static func _rider_spec(outfit: String, seed: int, w: Dictionary, helmet_outfits: Array) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var bt := "male" if rng.randf() < 0.5 else "female"
	var hair: String = CROWD_HAIR[rng.randi() % (CROWD_HAIR.size() - (0 if bt == "male" else 1))]
	var faces := ["oval", "round", "glasses", "beard" if bt == "male" else "freckles"]
	var face: String = faces[rng.randi() % faces.size()]
	var skins: Array = w.get("skin_tones", [])
	var hairs: Array = w.get("hair_colours", [])
	var skin := Color(skins[rng.randi() % skins.size()].srgb) if skins else Color.WHITE
	var hc := Color(hairs[rng.randi() % hairs.size()].srgb) if hairs else Color.WHITE
	var helmet: bool = outfit in helmet_outfits
	var keep := {"body": true, "outfit_" + outfit: true, "face_" + face: true, ("hair_tucked" if helmet else "hair_" + hair): true}
	if helmet:
		keep["helmet_riding"] = true
	var tint := {"outfit_tint": Color(CLOTHES[rng.randi()%CLOTHES.size()]).lightened(.28) if outfit in ["casual", "hoodie", "jogger"] else Color.WHITE,
		"outfit_replace": 0.0, "skin_tint": skin, "hair_tint": hc, "hair_lift": clampf((hc.get_luminance() - 0.55) / 0.35, 0.0, 0.7),
		"accent_tint": Color(HELMET_COLS[rng.randi() % HELMET_COLS.size()]) if helmet else Color.WHITE, "accent_replace": 1.0 if helmet else 0.0}
	var ks := keep.keys()
	ks.sort()
	var lk := bt + "|" + ",".join(ks)
	return {"rng": rng, "lk": lk, "look": [bt, keep], "tint": tint}

static func crowd_rider(outfit: String, seed: int, w: Dictionary, helmet_outfits: Array, wait := false) -> Array:
	var spec := _rider_spec(outfit, seed, w, helmet_outfits)
	var rng: RandomNumberGenerator = spec.rng
	var lk: String = spec.lk
	var look: Array = spec.look
	var tint: Dictionary = spec.tint
	poll_riders()
	if not _rready.has(lk):
		var have: Array = _routfit.get(outfit, [])
		if wait or have.is_empty():
			if not _rider_merge_now(lk, outfit, look):
				have = []
		else:
			if not _rpending.has(lk) and _rpending.size() < RIDER_TASKS and _rready.size() + _rpending.size() < RIDER_LOOKS:
				_rider_merge_async(lk, outfit, look)
			look = _rready[have[rng.randi() % have.size()]]
			_stats.subs += 1
	var out := []
	for path in _rider_paths(look[0]):
		var t := neighbor_template(path,path.ends_with("_lod1.glb"))
		var g: Node3D = t.bare.instantiate()
		var lod1: bool = path.ends_with("_lod1.glb")
		build(g, t, look[1], path, tint, [40.0, 0.0] if lod1 else [0.0, 40.0], lod1, _rmesh)
		out.append(g)
	return out

static func prewarm_template(bt: String) -> void:
	for path in _rider_paths(bt):
		neighbor_template(path, path.ends_with("_lod1.glb"))

static func prewarm_outfit_look(outfit: String, seed: int, w: Dictionary, helmet_outfits: Array) -> void:
	var spec := _rider_spec(outfit, seed, w, helmet_outfits)
	if not _rready.has(spec.lk):
		_rider_merge_now(spec.lk, outfit, spec.look)

# Under the loading screen (crowd.gd _load): templates + sidecar arrays of the rider glbs, and `per` looks of each crowd
# outfit merged, so no crowd rider ever merges on the main thread in play.
static func prewarm_riders(outfits: Array, w: Dictionary, helmet_outfits: Array, per := 3):
	var t0 := Time.get_ticks_usec()
	for bt in ["male", "female"]:
		prewarm_template(bt)
	for o in outfits:
		for i in per:
			prewarm_outfit_look(o, hash(o) + i * 7919, w, helmet_outfits)
	_stats.prewarm_ms = (Time.get_ticks_usec() - t0) / 1000.0

# Wait for merges still in flight: a task left un-waited at exit crashes
# the engine's shutdown (connected to the root's tree_exiting with the first task).
static func finish():
	for lk in _rpending.keys():
		WorkerThreadPool.wait_for_task_completion(_rpending[lk][0])
	_rpending.clear()
