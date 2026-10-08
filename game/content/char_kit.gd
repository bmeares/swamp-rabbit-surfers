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
const CACHE_MAX := 320
const CLOTHES := ["#C8553D", "#E9A23B", "#4F7F4A", "#3E6E8E", "#7A5C99", "#D97D8F", "#2F4858", "#E8D7B0", "#8C6A4A", "#5E9EA0",
	"#B5C46A", "#A63D40", "#F2E8CF", "#6B8F71", "#3D5A80", "#EE964B", "#9C6B98", "#4A4E69"]

static var _mat: ShaderMaterial
static var _cache := {}
static var _like := {}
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
	var l: Dictionary = likeness().get(str(n.get("id", "")), {})
	if l.is_empty():
		return n
	var out := n.duplicate()
	for k in l:
		if not str(k).begins_with("_"):
			out[k] = l[k]
	return out

static func npc_path(name: String) -> String:
	var p := NPC % name
	return p if ResourceLoader.exists(p) else ""

static func is_kit(path: String) -> bool:
	return path.begins_with("res://assets/characters/")

static func sidecar(path: String) -> Dictionary:
	var base := path.get_basename().trim_suffix("_lod1") + ".json"
	if not _side.has(base):
		var d = JSON.parse_string(FileAccess.get_file_as_string(base)) if FileAccess.file_exists(base) else {}
		_side[base] = d if d is Dictionary else {}
	return _side[base]

# One kit glb dressed for row n: pick parts (same seed -> same choices for LOD0 and LOD1), merge, tint, idle.
static func dress(path: String, n: Dictionary, col: Color, vis: Array, skins_fallback: Array, hairs_fallback: Array) -> Node3D:
	var g: Node3D = scene(path).instantiate()
	var shape: Array = n.get("body_scale", [1.0, 1.0, 1.0])
	g.scale = Vector3(shape[0], shape[1], shape[2])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(n.id)
	var keep := {"body": true}
	for part in ["face", "hair", "outfit"]:
		var names: Array = []
		for o in g.find_children(part + "_*", "MeshInstance3D", true, false):
			var nm := String(o.name)
			if part == "hair" and (nm == "hair_tucked" or nm.begins_with("hair_under_")):
				continue
			names.append(nm)
		if names.is_empty():
			continue
		var want: String = part + "_" + str(n.get("outfit_style" if part == "outfit" else part, ""))
		keep[want if want in names else names[rng.randi() % names.size()]] = true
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
	if not n.has("outfit_colour"):  # the old hue-from-hash gave whole crowds the same lime: a curated clothing palette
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
	build(g, keep, path, tint, vis, vis[0] > 0.0)
	var ap: AnimationPlayer = g.find_children("*", "AnimationPlayer", true, false).front() if g.find_children("*", "AnimationPlayer", true, false) else null
	if ap:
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

# Show `keep` only: the skinned parts become one merged mesh under the skeleton, the rest (props without bones) get the
# shared material. tint: the kit.gdshader instance uniforms.
static func build(g: Node3D, keep: Dictionary, key_path: String, tint: Dictionary, vis: Array, far := false) -> MeshInstance3D:
	var skinned: Array = []
	var loose: Array = []
	for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
		if not keep.has(String(mi.name)):
			mi.get_parent().remove_child(mi)
			mi.free()
		elif mi.skin != null:
			skinned.append(mi)
		else:
			loose.append(mi)
	var merged: MeshInstance3D = null
	if skinned.size() > 0:
		var names: Array = skinned.map(func(m): return String(m.name))
		names.sort()
		var mesh := merge(skinned, key_path + "|" + ",".join(names))
		if mesh:
			var first: MeshInstance3D = skinned[0]
			merged = MeshInstance3D.new()
			merged.name = "kit_body"
			merged.mesh = mesh
			merged.skin = first.skin
			first.get_parent().add_child(merged)
			merged.transform = first.transform
			merged.skeleton = first.skeleton  # a sibling: the same relative path
			for m in skinned:
				m.get_parent().remove_child(m)
				m.free()
			loose.append(merged)
		else:
			loose += skinned
	for mi: MeshInstance3D in loose:
		mi.material_override = material()
		for k in tint:
			mi.set_instance_shader_parameter(k, tint[k])
		mi.visibility_range_begin = vis[0]
		mi.visibility_range_end = vis[1]
		if far:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # LOD1 (beyond 40 m): its shadow is a few pixels
	return merged

# Concatenate the parts' surfaces (same skin, 4 weights a vertex) into one ArrayMesh. null when they can't merge.
static func merge(parts: Array, key: String) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var skin0: Skin = parts[0].skin
	for m: MeshInstance3D in parts:
		if m.skin != skin0 and (m.skin.get_bind_count() != skin0.get_bind_count()):
			return null
	var V := PackedVector3Array()
	var N := PackedVector3Array()
	var C := PackedColorArray()
	var U := PackedVector2Array()
	var B := PackedInt32Array()
	var W := PackedFloat32Array()
	var I := PackedInt32Array()
	for m: MeshInstance3D in parts:
		var mesh: Mesh = m.mesh
		for s in mesh.get_surface_count():
			var a := mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones = a[Mesh.ARRAY_BONES]
			var wts = a[Mesh.ARRAY_WEIGHTS]
			if bones == null or wts == null or bones.size() != v.size() * 4:
				return null
			var off := V.size()
			V.append_array(v)
			N.append_array(a[Mesh.ARRAY_NORMAL])
			if a[Mesh.ARRAY_COLOR] != null:
				C.append_array(a[Mesh.ARRAY_COLOR])
			else:
				for i in v.size(): C.append(Color.WHITE)
			if a[Mesh.ARRAY_TEX_UV] != null:
				U.append_array(a[Mesh.ARRAY_TEX_UV])
			else:
				for i in v.size(): U.append(Vector2(0.01, 1.0))
			B.append_array(bones)
			W.append_array(wts)
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			if idx.is_empty():
				for i in v.size(): I.append(off + i)
			else:
				for i in idx.size(): idx[i] += off
				I.append_array(idx)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = V
	arr[Mesh.ARRAY_NORMAL] = N
	arr[Mesh.ARRAY_COLOR] = C
	arr[Mesh.ARRAY_TEX_UV] = U
	arr[Mesh.ARRAY_BONES] = B
	arr[Mesh.ARRAY_WEIGHTS] = W
	arr[Mesh.ARRAY_INDEX] = I
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if _cache.size() >= CACHE_MAX:
		_cache.erase(_cache.keys()[0])
	_cache[key] = out
	return out

# The person's personality clip (idle_guitar, idle_bike, ...) plays as their "idle": the player gets its own library so
# the shared imported one is untouched.
static func personality(ap: AnimationPlayer, clip: String):
	if clip == "" or not ap.has_animation(clip) or not ap.has_animation_library(""):
		return
	var src: AnimationLibrary = ap.get_animation_library("")
	var lib := AnimationLibrary.new()
	for nm in src.get_animation_list():
		lib.add_animation(nm, src.get_animation(clip) if nm == &"idle" else src.get_animation(nm))
	ap.remove_animation_library("")
	ap.add_animation_library("", lib)

# --- the player's wardrobe rider (player.gd apply_look): parts stay separate so the Wardrobe can switch them live --------
const GEAR = preload("res://player/gear_visuals.gd")
const CODEX_HEAD := Vector3(0, 1.642, -0.015)  # the Codex rider head centre / half width the gear hats were authored on
const CODEX_HEAD_R := 0.114

static func apply_rider_look(r: Node3D, a: Dictionary, riding_helmet: bool, helmet_outfit: bool, w: Dictionary, helmet_col: Color):
	var hat: bool = GEAR.hat_on(a, riding_helmet, helmet_outfit)
	var covered: bool = helmet_outfit or riding_helmet
	var hair_node: String = "hair_tucked" if covered or (hat and GEAR.tuck_hair(a)) else "hair_" + str(a.hair)
	var want := {"outfit_" + str(a.outfit): true, hair_node: true, "face_" + str(a.face): true, "body": true}
	if covered:
		want["helmet_riding"] = true
	var skin := Color(w.skin_tones[a.skin_tone].srgb) if w.get("skin_tones", []).size() > a.skin_tone else Color.WHITE
	var hair := Color(w.hair_colours[a.hair_colour].srgb) if w.get("hair_colours", []).size() > a.hair_colour else Color.WHITE
	var far := String(r.name).ends_with("_lod1")
	var tint := {"outfit_tint": GEAR.jersey_tint(a), "outfit_replace": 0.0, "skin_tint": skin, "hair_tint": hair,
		"hair_lift": clampf((hair.get_luminance() - 0.55) / 0.35, 0.0, 0.7), "accent_tint": Color.WHITE, "accent_replace": 0.0}
	for mi: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		if n.begins_with("outfit_") or n.begins_with("hair_") or n.begins_with("face_") or n.begins_with("prop_") or n == "body" or n == "helmet_riding":
			mi.visible = want.has(n)
		mi.material_override = material()
		for k in tint:
			mi.set_instance_shader_parameter(k, tint[k])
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
		var fit := Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3(c[0], c[1], c[2])) * Transform3D(Basis.IDENTITY, -CODEX_HEAD)
		sks[0].set_meta("kit_head_fit", fit)

# A crowd rider (crowd.gd _rider) on the kit: a seeded look in the given wardrobe outfit, parts merged like a resident.
const CROWD_HAIR := ["crop", "swept", "long", "bob", "bun", "ponytail", "curls", "afro", "cap", "bald"]
const HELMET_COLS := ["#FFFFFF", "#356B78", "#C8342B", "#E8C23A", "#1E1E1E", "#2F5FA8"]
static func crowd_rider(outfit: String, seed: int, w: Dictionary, helmet_outfits: Array) -> Array:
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
	var tint := {"outfit_tint": Color.from_hsv(rng.randf(), 0.5, 0.95) if outfit in ["casual", "hoodie", "jogger"] else Color.WHITE,
		"outfit_replace": 0.0, "skin_tint": skin, "hair_tint": hc, "hair_lift": clampf((hc.get_luminance() - 0.55) / 0.35, 0.0, 0.7),
		"accent_tint": Color(HELMET_COLS[rng.randi() % HELMET_COLS.size()]) if helmet else Color.WHITE, "accent_replace": 1.0 if helmet else 0.0}
	var out := []
	for lod in ["", "_lod1"]:
		var path := RIDER % ("rider_wardrobe_" + bt + lod)
		if not ResourceLoader.exists(path):
			continue
		var g: Node3D = scene(path).instantiate()
		build(g, keep, path, tint, [0.0, 40.0] if lod == "" else [40.0, 0.0], lod != "")
		out.append(g)
	return out
