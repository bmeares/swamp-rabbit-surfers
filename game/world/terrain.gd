# 1:1 heightmap terrain from res://data/heightmap_4m.{bin,json} (tools/osm/osm_to_world.py converts
# data/elevation/heightmap_4m.png; Godot's PNG loader would drop it to 8 bits). Heights are meters above
# the Liberty Bridge ground (world origin, DESIGN.md). Terrain3D renders + collides when the addon loads;
# otherwise chunked MeshInstance3D + HeightMapShape3D. height() is the one sampler everything uses.
extends Node3D

const HM = "res://data/heightmap_4m"
const CHUNK = 128  # fallback chunk, pixels (512 m)
const CTL = "res://data/control_4m.bin"  # tools/osm control_map(): uint32 Terrain3D control bits per pixel
# grass, forest floor, bare dirt: [base color, noise frequency, roughness]. ponytail: generated noise
# textures, no CC0 photo sets, until Codex's terrain materials.
const MATS = [[Color("#6E8A3A"), 0.08, 0.9], [Color("#4F3F2A"), 0.12, 0.95], [Color("#9A7A55"), 0.2, 1.0]]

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
	var ctl: Image = null
	if FileAccess.file_exists(CTL):
		var raw := FileAccess.get_file_as_bytes(CTL).decompress(img.get_width() * img.get_height() * 4, FileAccess.COMPRESSION_DEFLATE)
		ctl = Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RF, raw)
	var n := Vector2i(((Vector2(img.get_size() + _pad)) / rs).ceil())
	var c0 := Vector2i((_corner / _reg_m).round())
	var far_mat := StandardMaterial3D.new()
	far_mat.vertex_color_use_as_albedo = true
	far_mat.roughness = 1.0
	for j in n.y:
		for i in n.x:
			var loc := c0 + Vector2i(i, j)
			if ctl:
				var c := Image.create_empty(rs, rs, false, Image.FORMAT_RF)
				_blit(c, ctl, loc)
				_ctl[loc] = c.get_data().compress(FileAccess.COMPRESSION_DEFLATE)
			_far[loc] = _far_mesh(loc, ctl, far_mat)
			add_child(_far[loc])
	t3d.assets = ClassDB.instantiate("Terrain3DAssets")
	for i in MATS.size():
		var ta = ClassDB.instantiate("Terrain3DTextureAsset")
		ta.name = ["grass", "forest_floor", "dirt"][i]
		var tex := _noise_tex(MATS[i][0], MATS[i][1], MATS[i][2], i)
		ta.albedo_texture = tex[0]
		ta.normal_texture = tex[1]
		ta.uv_scale = 0.1
		t3d.assets.set_texture(i, ta)
	cam = Camera3D.new()  # ponytail: Terrain3D streams collision around "its camera"; headless has none, so a
	cam.current = false   # non-current proxy camera follows the first collide_focus node (the local rider)
	add_child(cam)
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

# Coarse stand-in for an unloaded region: a FAR_STEP grid of height() samples, 1.5 m under the real surface,
# coloured by the control map's base texture.
func _far_mesh(loc: Vector2i, ctl: Image, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rs: int = t3d.get_region_size()
	var k := rs / FAR_STEP + 1
	var o := Vector2(loc) * _reg_m
	for j in k:
		for i in k:
			var x := o.x + i * FAR_STEP * px
			var z := o.y + j * FAR_STEP * px
			var col: Color = MATS[0][0]
			if ctl:
				var q := Vector2i(((Vector2(x, z) - origin) / px).round()).clamp(Vector2i.ZERO, ctl.get_size() - Vector2i.ONE)
				var bits := PackedFloat32Array([ctl.get_pixelv(q).r]).to_byte_array().decode_u32(0)
				col = MATS[clampi(bits >> 27 & 0x1F, 0, MATS.size() - 1)][0]
			st.set_color(col)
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
	m.material_override = mat
	m.visibility_range_end = FAR_END
	return m

# Load the regions within `radius` of p (rect distance), drop those beyond radius + REGION_HYST.
func stream(p: Vector2):
	if t3d == null or p.distance_to(_stream_at) < 64.0:
		return
	_stream_at = p
	var changed := false
	for loc: Vector2i in _far:
		var r := Rect2(Vector2(loc) * _reg_m, Vector2.ONE * _reg_m)
		var d := p.distance_to(p.clamp(r.position, r.end))
		var on: bool = t3d.data.has_region(loc)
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
			if _ctl.has(loc):
				reg.set_control_map(Image.create_from_data(rs, rs, false, Image.FORMAT_RF, _ctl[loc].decompress(rs * rs * 4, FileAccess.COMPRESSION_DEFLATE)))
			reg.sanitize_maps()
			reg.calc_height_range()
			t3d.data.add_region(reg, false)
			_far[loc].visible = false
			changed = true
		elif d > radius + REGION_HYST and on:
			t3d.data.remove_regionl(loc, false)
			_far[loc].visible = true
			changed = true
	if changed:
		for e in _holes:
			_cut(e[0], e[1])
		t3d.data.update_maps(3, true, false)  # TYPE_MAX: height, control, color

func _physics_process(_dt):
	if cam:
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
			m.material_override.albedo_color = Color("#8FA35A")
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

# Terrain3D wants RGBA8 + mipmaps: albedo.rgb + height in alpha, normal.rgb + roughness in alpha.
static func _noise_tex(c: Color, freq: float, rough: float, seed: int) -> Array[ImageTexture]:
	var n := FastNoiseLite.new()
	n.seed = seed + 11
	n.frequency = freq
	n.fractal_octaves = 4
	var h := n.get_seamless_image(256, 256)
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
	return [ImageTexture.create_from_image(alb), ImageTexture.create_from_image(nrm)]
