# 1:1 heightmap terrain from res://data/heightmap_4m.{bin,json} (tools/osm/osm_to_world.py converts
# data/elevation/heightmap_4m.png; Godot's PNG loader would drop it to 8 bits). Heights are meters above
# the Liberty Bridge ground (world origin, DESIGN.md). Terrain3D renders + collides when the addon loads;
# otherwise chunked MeshInstance3D + HeightMapShape3D. height() is the one sampler everything uses.
extends Node3D

const HM = "res://data/heightmap_4m"
const CHUNK = 128  # fallback chunk, pixels (512 m)
const CTL = "res://data/control_4m.bin"  # tools/osm control_map(): uint32 Terrain3D control bits per pixel
const TEX = "res://data/terrain_tex"  # tools/osm terrain_textures(): six painted layers, full mip chains
# Terrain3D texture ids (tools/osm TEX): [reference colour, noise frequency, roughness]. The colour is the layer's
# average (far field, berm, world_builder's tint divisor); the painted textures carry the real look.
const MATS = [[Color("#7C8A44"), 0.08, 0.92], [Color("#4F4A2C"), 0.12, 0.95], [Color("#8E6D48"), 0.2, 0.97],
	[Color("#A4A257"), 0.1, 0.93], [Color("#8C8B86"), 0.1, 0.82], [Color("#968C79"), 0.2, 0.88]]
const NAMES = ["lawn", "forest_floor", "dirt", "meadow", "rock", "gravel"]
# Far-field mesh (beyond the Terrain3D regions): a forest is seen from above, so its colour is the canopy's.
const FAR_COL = [Color("#6A8A3E"), Color("#35512A"), Color("#8E6D48"), Color("#9C9C54"), Color("#8C8B86"), Color("#8C8472")]
# Season multipliers per layer (the painted textures are summer): [spring, summer, fall, winter]. Forest floor
# carries the far canopy in its small mips, so its fall tint warms both (litter rust, crowns gold-olive).
const SEASON_MUL = {
	"spring": [Color(1.02, 1.08, 0.92), Color(1.0, 1.06, 0.9), Color.WHITE, Color(1.0, 1.06, 0.9), Color.WHITE, Color.WHITE],
	"summer": [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE],
	"fall": [Color(1.04, 0.97, 0.88), Color(1.25, 0.97, 0.8), Color(1.04, 0.98, 0.94), Color(1.14, 0.98, 0.8), Color.WHITE, Color.WHITE],
	"winter": [Color(1.32, 1.0, 0.74), Color(1.18, 0.98, 0.9), Color(0.96, 0.95, 0.96), Color(1.25, 1.02, 0.8), Color(0.98, 0.99, 1.02), Color.WHITE],
}
const SNOW = Color(0.86, 0.88, 0.92)
static var _tex_cache := {}  # layer index -> [albedo ImageTexture, normal ImageTexture]
static var _half := false  # Low / mobile tier (Terrain3D radius < 2 km): layers from mip 1 (256 px), a quarter of the memory
static var _tex_raw := PackedByteArray()  # the decompressed terrain_tex.bin while layers are being made

var meta := {}
var img: Image      # FORMAT_RH (the .bin is float16: RF would only double the memory)
var t3d: Node3D     # Terrain3D, or null on the fallback path
var origin := Vector2.ZERO  # world XZ of pixel (0, 0)
var px := 4.0
var server := false  # no render meshes needed
var cam: Camera3D
var use_terrain3d := ClassDB.class_exists("Terrain3D") and not "--no-terrain3d" in OS.get_cmdline_user_args()
# Terrain3D streams by region (256 px = 1024 m) around `cam`: regions within `radius` (world_builder.TIERS
# "terrain") hold height + control maps, the rest of the map is a coarse far-field mesh (64 m grid, 1.5 m low,
# splat colours) that shows only where its region is not loaded. The whole map in Terrain3D was ~410 MB.
var radius := 3000.0
const REGION_HYST := 512.0
const FAR_STEP := 16  # px (64 m)
const FAR_END := 4500.0  # past the cameras' far planes (player 3 km, title vista 4 km)
var _reg_m := 1024.0
var _corner := Vector2.ZERO   # world XZ of Terrain3D pixel (0, 0) (a region corner at or before `origin`)
var _pad := Vector2i.ZERO     # heightmap pixel (0, 0) in that padded grid
var _ctl := {}                # Vector2i region -> zlib bytes of its RF control map
var _far := {}                # Vector2i region -> far-field MeshInstance3D
var _holes := []              # [Transform3D, Vector2 half]: re-cut when a region streams in
var _stream_at := Vector2.INF
var focus0 := Vector2.ZERO    # first streaming point (world_builder sets its stream focus)

func _init():
	meta = JSON.parse_string(FileAccess.get_file_as_string(HM + ".json"))
	var raw := FileAccess.get_file_as_bytes(HM + ".bin").decompress(int(meta.bytes), FileAccess.COMPRESSION_DEFLATE)
	img = Image.create_from_data(int(meta.cols), int(meta.rows), false, Image.FORMAT_RH, raw)
	px = meta.px_m
	# ponytail: pixel centers are really at top_left + px/2; Terrain3D vertices sit on multiples of px,
	# so the whole terrain is taken 2 m north-west of true (well under the 4 m contour interpolation noise).
	origin = Vector2(meta.top_left_x_m, meta.top_left_z_m)

func _ready():
	name = "Terrain"
	if server:
		return  # dedicated server: height() only
	if use_terrain3d:
		_terrain3d()
	else:
		_fallback()

# Bilinear, clamped at the edges.
func height(x: float, z: float) -> float:
	var u := clampf((x - origin.x) / px, 0, img.get_width() - 1.001)
	var v := clampf((z - origin.y) / px, 0, img.get_height() - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	return lerpf(lerpf(img.get_pixel(i, j).r, img.get_pixel(i + 1, j).r, fu),
		lerpf(img.get_pixel(i, j + 1).r, img.get_pixel(i + 1, j + 1).r, fu), fv)

func normal(x: float, z: float) -> Vector3:
	return Vector3(height(x - px, z) - height(x + px, z), 2 * px, height(x, z - px) - height(x, z + px)).normalized()

func _terrain3d():
	t3d = ClassDB.instantiate("Terrain3D")
	t3d.name = "Terrain3D"
	t3d.vertex_spacing = px
	t3d.collision_mode = 1  # dynamic game: shapes follow the camera
	add_child(t3d)
	t3d.material.set_world_background(0)  # NONE: nothing where no region is loaded (the far field covers it)
	# regions snap to a region corner, so the heightmap sits `_pad` pixels into a grid starting at `_corner`.
	var rs: int = t3d.get_region_size()
	_reg_m = rs * px
	_corner = (origin / _reg_m).floor() * _reg_m
	_pad = Vector2i(((origin - _corner) / px).round())
	var n := Vector2i(((Vector2(img.get_size() + _pad)) / rs).ceil())
	var c0 := Vector2i((_corner / _reg_m).round())
	_far_mat = StandardMaterial3D.new()
	_far_mat.vertex_color_use_as_albedo = true
	_far_mat.roughness = 1.0
	_locs.clear()
	for j in n.y:
		for i in n.x:
			_locs.append(c0 + Vector2i(i, j))
	var pre := _read_regions(rs)  # tools/osm's pre-cut regions: no whole-map decompress at launch
	var ctl: Image = null
	if not pre and FileAccess.file_exists(CTL):
		var raw := FileAccess.get_file_as_bytes(CTL).decompress(img.get_width() * img.get_height() * 4, FileAccess.COMPRESSION_DEFLATE)
		ctl = Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RF, raw)
	# per region (perf round: was ~5.7 s on one thread): the control map cut + deflated, the far field's colours;
	# on the worker threads. Far-field meshes are built lazily, only for unloaded regions within FAR_END (stream()).
	if not pre:
		var out_ctl := []
		var out_col := []
		out_ctl.resize(_locs.size())
		out_col.resize(_locs.size())
		var task := WorkerThreadPool.add_group_task(_region_prep.bind(ctl, rs, out_ctl, out_col), _locs.size(), -1, true, "terrain regions")
		WorkerThreadPool.wait_for_group_task_completion(task)
		for idx in _locs.size():
			if out_ctl[idx] != null:
				_ctl[_locs[idx]] = out_ctl[idx]
			_far_col[_locs[idx]] = out_col[idx]
	t3d.assets = ClassDB.instantiate("Terrain3DAssets")
	if _half != (radius < 2000.0):
		_half = radius < 2000.0
		_tex_cache.clear()
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEX + ".json")) if FileAccess.file_exists(TEX + ".json") else {}
	for i in MATS.size():
		var ta = ClassDB.instantiate("Terrain3DTextureAsset")
		ta.name = NAMES[i]
		var tex := _noise_tex(MATS[i][0], MATS[i][1], MATS[i][2], i)
		ta.albedo_texture = tex[0]
		ta.normal_texture = tex[1]
		ta.uv_scale = float(info.get("uv_scale", {}).get(NAMES[i], 0.1))
		ta.normal_depth = 0.35  # subtle detail normals
		ta.ao_strength = 0.3
		ta.detiling_rotation = 0.4 if NAMES[i] in ["lawn", "meadow", "forest_floor", "gravel"] else 0.15
		ta.detiling_shift = 0.3
		t3d.assets.set_texture(i, ta)
	var m = t3d.material  # painterly: soft blends, a gentle large-scale colour drift across fields and slopes
	m.set_shader_param("blend_sharpness", 0.55)
	m.set_shader_param("enable_macro_variation", true)
	m.set_shader_param("macro_variation1", Color(1.0, 0.96, 0.86))
	m.set_shader_param("macro_variation2", Color(0.9, 0.98, 0.92))
	m.set_shader_param("macro_variation_slope", 0.4)
	m.set_shader_param("noise1_scale", 0.012)
	m.set_shader_param("noise2_scale", 0.05)
	apply_season("fall", 0.0)
	# Terrain3D streams collision around "its camera"; headless has none, so a proxy follows the first collide_focus
	# node (the local rider). It lives in its own never-rendered SubViewport (sharing this World3D): a Camera3D in the
	# main viewport becomes the fallback current camera when the title / player camera leaves the tree, which drew the
	# game from the rider's feet. Never make_current on it.
	var vp := SubViewport.new()
	vp.name = "Terrain3DProxyView"
	vp.size = Vector2i(2, 2)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.world_3d = get_viewport().find_world_3d() if is_inside_tree() else null
	add_child(vp)
	cam = Camera3D.new()
	cam.name = "Terrain3DProxyCamera"
	cam.current = false
	vp.add_child(cam)
	t3d.set_camera(cam)
	cam.position = Vector3(focus0.x, 0, focus0.y)
	stream(focus0)

# Copy region `loc` of `src` (a heightmap-sized image) into `dst` (region-sized, zero outside the data).
func _blit(dst: Image, src: Image, loc: Vector2i):
	var rs := dst.get_width()
	var at := (loc - Vector2i((_corner / _reg_m).round())) * rs - _pad  # heightmap pixel of the region's (0, 0)
	var r := Rect2i(at, Vector2i(rs, rs)).intersection(Rect2i(Vector2i.ZERO, src.get_size()))
	if r.has_area():
		dst.blit_rect(src, r, r.position - at)

var _locs: Array[Vector2i] = []  # every region of the map
var _far_col := {}                # Vector2i region -> PackedColorArray: its far-field grid colours (_region_prep)
var _far_mat: StandardMaterial3D

# res://data/control_4m_regions.bin (tools/osm write_control_regions): per region its deflated control map and the
# far-field grid's base texture ids. false (and the per-launch cut below) if missing or cut for another region size.
const CTL_REGIONS = "res://data/control_4m_regions.bin"
var _ctl_at := {}  # Vector2i region -> Vector2i(file offset, length) of its blob in CTL_REGIONS
func _ctl_blob(loc: Vector2i) -> PackedByteArray:
	if _ctl.has(loc):
		return _ctl[loc]
	if not _ctl_at.has(loc):
		return PackedByteArray()
	var f := FileAccess.open(CTL_REGIONS, FileAccess.READ)
	f.seek(_ctl_at[loc].x)
	return f.get_buffer(_ctl_at[loc].y)
func _read_regions(rs: int) -> bool:
	var f := FileAccess.open(CTL_REGIONS, FileAccess.READ) if FileAccess.file_exists(CTL_REGIONS) else null
	if f == null or f.get_buffer(4).get_string_from_ascii() != "SRC1":
		return false
	var frs := f.get_32()
	var fs := f.get_32()
	var cnt := f.get_32()
	if frs != rs or fs != FAR_STEP:
		return false
	var k := rs / FAR_STEP + 1
	for i in cnt:
		var loc := Vector2i(f.get_32(), f.get_32())
		loc = Vector2i(loc.x - (1 << 32) if loc.x >= 1 << 31 else loc.x, loc.y - (1 << 32) if loc.y >= 1 << 31 else loc.y)
		var ln := f.get_32()
		_ctl_at[loc] = Vector2i(f.get_position(), ln)  # read when the region streams in (memory: ~17 MB of blobs otherwise)
		f.seek(f.get_position() + ln)
		var ids := f.get_buffer(k * k)
		var cols := PackedColorArray()
		cols.resize(k * k)
		for q in k * k:
			cols[q] = FAR_COL[mini(ids[q], FAR_COL.size() - 1)]
		_far_col[loc] = cols
	return not _ctl_at.is_empty()

# Worker thread (WorkerThreadPool group task): region idx's control map (cut from the whole map, deflated) and the
# base-texture colour of each far-field grid vertex. Reads img / ctl only.
func _region_prep(idx: int, ctl: Image, rs: int, out_ctl: Array, out_col: Array):
	var loc: Vector2i = _locs[idx]
	if ctl:
		var c := Image.create_empty(rs, rs, false, Image.FORMAT_RF)
		_blit(c, ctl, loc)
		out_ctl[idx] = c.get_data().compress(FileAccess.COMPRESSION_DEFLATE)
	var k := rs / FAR_STEP + 1
	var o := Vector2(loc) * _reg_m
	var cols := PackedColorArray()
	cols.resize(k * k)
	for j in k:
		for i in k:
			var col: Color = FAR_COL[0]
			if ctl:
				var x := o.x + i * FAR_STEP * px
				var z := o.y + j * FAR_STEP * px
				var q := Vector2i(((Vector2(x, z) - origin) / px).round()).clamp(Vector2i.ZERO, ctl.get_size() - Vector2i.ONE)
				var bits := PackedFloat32Array([ctl.get_pixelv(q).r]).to_byte_array().decode_u32(0)
				col = FAR_COL[clampi(bits >> 27 & 0x1F, 0, MATS.size() - 1)]
			cols[j * k + i] = col
	out_col[idx] = cols

# Coarse stand-in for an unloaded region: a FAR_STEP grid of height() samples, 1.5 m under the real surface,
# coloured by the control map's base texture.
func _far_mesh(loc: Vector2i) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rs: int = t3d.get_region_size()
	var k := rs / FAR_STEP + 1
	var o := Vector2(loc) * _reg_m
	var cols: PackedColorArray = _far_col.get(loc, PackedColorArray())
	for j in k:
		for i in k:
			var x := o.x + i * FAR_STEP * px
			var z := o.y + j * FAR_STEP * px
			st.set_color(cols[j * k + i] if cols.size() == k * k else FAR_COL[0])
			st.add_vertex(Vector3(x, height(x, z) - 1.5, z))
	for j in k - 1:
		for i in k - 1:
			var a := j * k + i
			for v in [a, a + 1, a + k + 1, a, a + k + 1, a + k]:
				st.add_index(v)
	st.generate_normals()
	var m := MeshInstance3D.new()
	m.name = "far_%d_%d" % [loc.x, loc.y]
	m.mesh = st.commit()
	m.material_override = _far_mat
	m.visibility_range_end = FAR_END
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # far haze: no shadow passes
	return m

# Load the regions within `radius` of p (rect distance), drop those beyond radius + REGION_HYST.
func stream(p: Vector2):
	if t3d == null or p.distance_to(_stream_at) < 64.0:
		return
	_stream_at = p
	var changed := false
	for loc: Vector2i in _locs:
		var r := Rect2(Vector2(loc) * _reg_m, Vector2.ONE * _reg_m)
		var d := p.distance_to(p.clamp(r.position, r.end))
		var on: bool = t3d.data.has_region(loc)
		var fm: MeshInstance3D = _far.get(loc)
		if (on or d < radius) and fm:
			fm.visible = false
		elif not on and d < FAR_END + REGION_HYST and d >= radius:
			if fm == null:
				fm = _far_mesh(loc)
				_far[loc] = fm
				add_child(fm)
			fm.visible = true
		elif fm and d > FAR_END + 2.0 * REGION_HYST:
			fm.queue_free()
			_far.erase(loc)
		if d < radius and not on:
			var reg = ClassDB.instantiate("Terrain3DRegion")
			var rs: int = t3d.get_region_size()
			reg.set_region_size(rs)
			reg.set_vertex_spacing(px)
			reg.set_location(loc)
			var h := Image.create_empty(rs, rs, false, Image.FORMAT_RH)
			_blit(h, img, loc)
			h.convert(Image.FORMAT_RF)
			reg.set_height_map(h)
			var blob := _ctl_blob(loc)
			if not blob.is_empty():
				reg.set_control_map(Image.create_from_data(rs, rs, false, Image.FORMAT_RF, blob.decompress(rs * rs * 4, FileAccess.COMPRESSION_DEFLATE)))
			reg.sanitize_maps()
			reg.calc_height_range()
			t3d.data.add_region(reg, false)
			changed = true
		elif d > radius + REGION_HYST and on:
			t3d.data.remove_regionl(loc, false)
			if d < FAR_END + REGION_HYST:
				if fm == null:
					fm = _far_mesh(loc)
					_far[loc] = fm
					add_child(fm)
				fm.visible = true
			changed = true
	if changed:
		for e in _holes:
			_cut(e[0], e[1])
		t3d.data.update_maps(3, true, false)  # TYPE_MAX: height, control, color

func _physics_process(_dt):
	if cam:
		if cam.current:  # belt and braces: the proxy never renders
			cam.clear_current(false)
		var f := get_tree().get_nodes_in_group("collide_focus")
		if f:
			cam.global_position = f[0].global_position
		stream(Vector2(cam.global_position.x, cam.global_position.z))

# No Terrain3D (or --no-terrain3d): per 512 m chunk a HeightMapShape3D (heights stored /px, shape scaled
# uniformly by px) and a coarse 32 m render grid. ponytail: no LOD or splat on this path.
func _fallback():
	var step := 8
	for cj in range(0, img.get_height() - 1, CHUNK):
		for ci in range(0, img.get_width() - 1, CHUNK):
			var w := mini(CHUNK, img.get_width() - 1 - ci) + 1
			var h := mini(CHUNK, img.get_height() - 1 - cj) + 1
			var body := StaticBody3D.new()
			body.position = Vector3(origin.x + (ci + (w - 1) / 2.0) * px, 0, origin.y + (cj + (h - 1) / 2.0) * px)
			var cs := CollisionShape3D.new()
			cs.shape = HeightMapShape3D.new()
			cs.shape.update_map_data_from_image(img.get_region(Rect2i(ci, cj, w, h)), 0.0, 1.0 / px)
			cs.scale = Vector3.ONE * px
			body.add_child(cs)
			add_child(body)
			if server:
				continue
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for j in range(0, h - 1, step):
				for i in range(0, w - 1, step):
					var i1 := mini(i + step, w - 1)
					var j1 := mini(j + step, h - 1)
					for q in [[i, j], [i1, j], [i1, j1], [i, j], [i1, j1], [i, j1]]:
						st.add_vertex(Vector3((q[0] - (w - 1) / 2.0) * px, img.get_pixel(ci + q[0], cj + q[1]).r, (q[1] - (h - 1) / 2.0) * px))
			st.generate_normals()
			var m := MeshInstance3D.new()
			m.mesh = st.commit()
			m.material_override = StandardMaterial3D.new()
			m.material_override.albedo_color = FAR_COL[0]
			m.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
			body.add_child(m)

# Cut a hole (Terrain3D only) over a rotated rect: xf = rect center/yaw, half = half extents (m).
# ponytail: the fallback path keeps its ground there; the glb's own terrain sits on top.
func hole(xf: Transform3D, half: Vector2):
	if t3d == null:
		return
	_holes.append([xf, half])
	_cut(xf, half)
	t3d.data.update_maps(1, true, false)  # 1 = TYPE_CONTROL

func _cut(xf: Transform3D, half: Vector2):  # in loaded regions only (stream() re-cuts on load)
	for x in range(-half.x, half.x + 1, px):
		for z in range(-half.y, half.y + 1, px):
			var p := xf * Vector3(x, 0, z)
			if t3d.data.has_regionp(p):
				t3d.data.set_control_hole(p, true)

# Season tint of layer i (multiplier on its painted texture), with the weather's snow dusting (0..1).
func tint(i: int, season: String, snow := 0.0) -> Color:
	var mul: Color = SEASON_MUL.get(season, SEASON_MUL.summer)[i]
	var avg: Color = MATS[i][0] * mul
	return mul.lerp(Color(SNOW.r / avg.r, SNOW.g / avg.g, SNOW.b / avg.b), clampf(snow, 0.0, 1.0) * (0.6 if i == 4 else 0.8))

func apply_season(season: String, snow := 0.0):
	if t3d and t3d.assets:
		for i in mini(MATS.size(), t3d.assets.get_texture_count()):
			t3d.assets.get_texture(i).albedo_color = tint(i, season, snow)

# Layer `seed` (a MATS index) of res://data/terrain_tex.bin as [albedo, normal] ImageTextures with the painted mip
# chains (Terrain3D wants RGBA8 + mipmaps: albedo.rgb + height in alpha, normal.rgb + roughness in alpha). Without the
# file: generated noise in colour c (the old placeholder). Cached (world_builder's berm reuses the lawn).
static func _noise_tex(c: Color, freq: float, rough: float, seed: int) -> Array[ImageTexture]:
	if _tex_cache.has(seed):
		return _tex_cache[seed]
	if FileAccess.file_exists(TEX + ".bin") and FileAccess.file_exists(TEX + ".json"):
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEX + ".json"))
		var n := int(info.size)
		var per := 0  # bytes of one full RGBA8 mip chain n -> 1
		var e := n
		while e >= 1:
			per += e * e * 4
			e /= 2
		var k: int = seed
		if k < info.layers.size():
			if _tex_raw.is_empty():
				_tex_raw = FileAccess.get_file_as_bytes(TEX + ".bin").decompress(per * 2 * info.layers.size(), FileAccess.COMPRESSION_DEFLATE)
			var raw := _tex_raw
			var m0 := n * n * 4 if _half else 0  # skip mip 0 on the Low tier
			var sz := n / 2 if _half else n
			var alb := Image.create_from_data(sz, sz, true, Image.FORMAT_RGBA8, raw.slice(per * 2 * k + m0, per * (2 * k + 1)))
			var nrm := Image.create_from_data(sz, sz, true, Image.FORMAT_RGBA8, raw.slice(per * (2 * k + 1) + m0, per * (2 * k + 2)))
			_tex_cache[seed] = [ImageTexture.create_from_image(alb), ImageTexture.create_from_image(nrm)] as Array[ImageTexture]
			if _tex_cache.size() >= info.layers.size():
				_tex_raw = PackedByteArray()  # all layers made: drop the 17 MB blob
			return _tex_cache[seed]
	var nz := FastNoiseLite.new()
	nz.seed = seed + 11
	nz.frequency = freq
	nz.fractal_octaves = 4
	var h := nz.get_seamless_image(256, 256)
	h.convert(Image.FORMAT_RGBA8)
	var alb := Image.create_empty(256, 256, false, Image.FORMAT_RGBA8)
	var nrm := Image.create_empty(256, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			var v := h.get_pixel(x, y).r
			alb.set_pixel(x, y, Color(c.r * (0.75 + 0.5 * v), c.g * (0.75 + 0.5 * v), c.b * (0.75 + 0.5 * v), v))
			var dx := h.get_pixel((x + 1) % 256, y).r - h.get_pixel((x + 255) % 256, y).r
			var dy := h.get_pixel(x, (y + 1) % 256).r - h.get_pixel(x, (y + 255) % 256).r
			var nv := Vector3(-dx * 2.0, -dy * 2.0, 1.0).normalized() * 0.5 + Vector3.ONE * 0.5
			nrm.set_pixel(x, y, Color(nv.x, nv.y, nv.z, rough))
	alb.generate_mipmaps()
	nrm.generate_mipmaps()
	_tex_cache[seed] = [ImageTexture.create_from_image(alb), ImageTexture.create_from_image(nrm)] as Array[ImageTexture]
	return _tex_cache[seed]
