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
var img: Image      # FORMAT_RF
var t3d: Node3D     # Terrain3D, or null on the fallback path
var origin := Vector2.ZERO  # world XZ of pixel (0, 0)
var px := 4.0
var server := false  # no render meshes needed
var cam: Camera3D
var use_terrain3d := ClassDB.class_exists("Terrain3D") and not "--no-terrain3d" in OS.get_cmdline_user_args()

func _init():
	meta = JSON.parse_string(FileAccess.get_file_as_string(HM + ".json"))
	var raw := FileAccess.get_file_as_bytes(HM + ".bin").decompress(int(meta.bytes), FileAccess.COMPRESSION_DEFLATE)
	img = Image.create_from_data(int(meta.cols), int(meta.rows), false, Image.FORMAT_RH, raw)
	img.convert(Image.FORMAT_RF)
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
	# import_images snaps the image to a region corner, so pad the heightmap out to one.
	var reg: float = t3d.get_region_size() * px
	var corner := (origin / reg).floor() * reg
	var pad := Vector2i(((origin - corner) / px).round())
	var big := Image.create_empty(img.get_width() + pad.x, img.get_height() + pad.y, false, Image.FORMAT_RF)
	big.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), pad)
	var ctl: Image = null
	if FileAccess.file_exists(CTL):
		var raw := FileAccess.get_file_as_bytes(CTL).decompress(img.get_width() * img.get_height() * 4, FileAccess.COMPRESSION_DEFLATE)
		ctl = Image.create_empty(big.get_width(), big.get_height(), false, Image.FORMAT_RF)
		ctl.blit_rect(Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RF, raw), Rect2i(Vector2i.ZERO, img.get_size()), pad)
	# images: height, control, color; offset 0, scale 1 (already meters)
	t3d.data.import_images([big, ctl, null], Vector3(corner.x, 0, corner.y), 0.0, 1.0)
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

func _physics_process(_dt):
	if cam:
		var f := get_tree().get_nodes_in_group("collide_focus")
		if f:
			cam.global_position = f[0].global_position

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
	for x in range(-half.x, half.x + 1, px):
		for z in range(-half.y, half.y + 1, px):
			t3d.data.set_control_hole(xf * Vector3(x, 0, z), true)
	t3d.data.update_maps(1, true, false)  # 1 = TYPE_CONTROL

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
