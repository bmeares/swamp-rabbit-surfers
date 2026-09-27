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
var _active_regions := {}     # regions added by this streamer; has_regionp may still see removed data
var _stream_at := Vector2.INF
var focus0 := Vector2.ZERO    # first streaming point (world_builder sets its stream focus)

# ---- aerial colour (docs/CHECKPOINT-aerial.md) -------------------------------------------------------------------
# res://data/aerial_8m + aerial_2m_core (tools/bwg/export_aerial.py): SC RFA orthoimagery, graded for the art direction.
# Each region's Terrain3D colour map tints the painted layers toward the aerial colour: per vertex
#   colour = lerp(1, aerial / layer_reference, AERIAL_K[layer]) / AERIAL_GAIN   (linear; the layers' albedo_color x GAIN)
# so a lawn pixel's painted texture averages to lerp(its own colour, the real colour, k) and the brushwork stays.
# Lazy: the load and every region's map run on WorkerThreadPool; a region shows the flat 1 / GAIN map (= untinted)
# until its map lands (_aerial_poll, each physics frame). Waiting for the start ring cost the M1 +1 s of launch.
# Worker code is static over `_ax` (a Dictionary the tasks capture), so a task never locks or outlives the node.
const AERIAL = "res://data/aerial_8m"
const AERIAL_CORE = "res://data/aerial_2m_core"
const AERIAL_K := [0.45, 0.2, 0.4, 0.45, 0.3, 0.35]  # lawn, forest_floor (under trees: little), dirt, meadow, rock, gravel
const AERIAL_GAIN := 1.6  # colour maps can only darken (<= 1): tints are / GAIN, apply_season() multiplies the layers by it
const AERIAL_FAR_K := 0.6  # far-field vertex colours: FAR_COL.lerp(aerial, k)
# _ax keys: aer, m (8 m Image RGB8 + sidecar), core, cm (2 m core or null: Low tier skips it), far (64 m copy),
# col (region -> Image), mx (Mutex for col), reg_m, px, ref (per layer 1 / linear MATS colour).
var _ax := {}
var _aer_on := false     # an aerial file exists: the layers take the gain, regions start on the flat map
var _aer_ready := false  # the load finished (main thread reads _ax.aer only after this)
var _aer_task := -1      # WorkerThreadPool id of the load
var _col_task := {}      # Vector2i region -> WorkerThreadPool task id
var _col_wait := {}      # loaded region -> true while it shows the flat map
var _flat: Image         # uniform 1 / GAIN (linear)
var _far_redo := []      # far regions still coloured without the aerial
static var _lin_lut := PackedFloat32Array()  # sRGB byte -> linear
static var _srgb_lut := PackedByteArray()    # linear 0..1 in 4096 steps -> sRGB byte

# The imported Image resource, else the PNG itself (a checkout that has not run --import yet), else null.
static func _aer_img(base: String) -> Image:
	if not FileAccess.file_exists(base + ".json"):
		return null
	var im: Image = null
	if ResourceLoader.exists(base + ".png"):
		im = ResourceLoader.load(base + ".png", "Image") as Image
	if im == null and FileAccess.file_exists(base + ".png"):
		im = Image.load_from_file(ProjectSettings.globalize_path(base + ".png"))
	if im == null or im.is_empty():
		return null
	im.convert(Image.FORMAT_RGB8)
	return im

static func _aer_exists() -> bool:
	return FileAccess.file_exists(AERIAL + ".json") and (ResourceLoader.exists(AERIAL + ".png") or FileAccess.file_exists(AERIAL + ".png"))

static func _luts():
	if _lin_lut.is_empty():
		var lin := PackedFloat32Array()
		lin.resize(256)
		for i in 256:
			var c := i / 255.0
			lin[i] = c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)
		var srgb := PackedByteArray()
		srgb.resize(4096)
		for i in 4096:
			var t := i / 4095.0
			srgb[i] = int(255.0 * (t * 12.92 if t <= 0.0031308 else 1.055 * pow(t, 1.0 / 2.4) - 0.055) + 0.5)
		_srgb_lut = srgb
		_lin_lut = lin

# Worker: fill ax (aer, m, core, cm, far). Leaves ax.aer null when the file is missing or does not decode.
static func _aerial_load(ax: Dictionary, core: bool):
	_luts()
	var a := _aer_img(AERIAL)
	if a == null:
		return
	ax.m = JSON.parse_string(FileAccess.get_file_as_string(AERIAL + ".json"))
	if not core:  # Low / phones: 16 m (8 MB instead of 33; the memory budget is 1 GB resident)
		a.shrink_x2()
		ax.m.px_m = float(ax.m.px_m) * 2.0
		ax.m.cols = a.get_width()
		ax.m.rows = a.get_height()
	if core:
		var c := _aer_img(AERIAL_CORE)
		if c:
			ax.cm = JSON.parse_string(FileAccess.get_file_as_string(AERIAL_CORE + ".json"))
			ax.core = c
	var f := a.duplicate()
	var fpx := float(ax.m.px_m)
	while fpx < 64.0:
		f.shrink_x2()  # -> 64 m, box filter
		fpx *= 2.0
	ax.far = f
	ax.aer = a

# Aerial colour at world (x, z) from the 64 m copy (far field), sRGB.
func aerial_far(x: float, z: float) -> Color:
	if not _aer_ready:
		return FAR_COL[0]
	var m: Dictionary = _ax.m
	var f: Image = _ax.far
	var s := 64.0
	var q := Vector2i(((Vector2(x, z) - Vector2(m.top_left_x_m, m.top_left_z_m)) / s).floor()).clamp(Vector2i.ZERO, f.get_size() - Vector2i.ONE)
	return f.get_pixelv(q)

# `img` (8 m or the 2 m core, meta m) resampled onto region `o`'s rs x rs vertices, RGBA8 (alpha 0 outside the raster).
# Vertex i samples the aerial at o + i * px + 2 m: the same half-pixel convention as the heightmap (terrain.gd _init).
static func _aerial_src(img: Image, m: Dictionary, o: Vector2, rs: int, vpx: float) -> Image:
	var apx := float(m.px_m)
	var u := (o.x + vpx * 0.5 - float(m.top_left_x_m)) / apx - 0.5  # aerial pixel coordinate of vertex 0 (+2 m)
	var v := (o.y + vpx * 0.5 - float(m.top_left_z_m)) / apx - 0.5
	var out: Image
	if apx > vpx:  # 8 m (16 m on Low): bilinear x f = apx / vpx (Godot resizes centre-aligned: dst d <- src (d + 0.5) / f - 0.5,
		var f := roundi(apx / vpx)  # so vertex i, at src u + i / f, is dst f (u - at) + (f - 1) / 2 + i)
		var n := rs / f + 2
		var at := Vector2i(floori(u), floori(v))
		var sub := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
		var r := Rect2i(at, Vector2i(n, n)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		if r.has_area():
			var c := img.get_region(r)
			c.convert(Image.FORMAT_RGBA8)
			sub.blit_rect(c, Rect2i(Vector2i.ZERO, r.size), r.position - at)
		sub.resize(f * n, f * n, Image.INTERPOLATE_BILINEAR)
		var d := Vector2i(((Vector2(u, v) - Vector2(at)) * float(f) + Vector2.ONE * (f - 1) * 0.5).round())
		out = sub.get_region(Rect2i(d, Vector2i(rs, rs)))
	else:  # 2 m core: vertex i sits between aerial pixels 2i, 2i + 1 (+ the 2 m): box-average pairs
		var at := Vector2i(roundi(u - 0.5), roundi(v - 0.5))
		var sub := Image.create_empty(2 * rs, 2 * rs, false, Image.FORMAT_RGBA8)
		var r := Rect2i(at, Vector2i(2 * rs, 2 * rs)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		if r.has_area():
			var c := img.get_region(r)
			c.convert(Image.FORMAT_RGBA8)
			sub.blit_rect(c, Rect2i(Vector2i.ZERO, r.size), r.position - at)
		sub.shrink_x2()
		out = sub
	return out

# Region `loc`'s colour map (Image RGBA8, rs x rs) from its control map bytes (RF). Worker only (static, reads ax).
# Measured headless on the dev box: 70 ms for a core region (65,536 vertices), 18 ms elsewhere.
static func aerial_color_map(ax: Dictionary, loc: Vector2i, ctl: PackedByteArray, rs: int) -> Image:
	var vpx: float = ax.px
	var o := Vector2(loc) * float(ax.reg_m)
	var src := _aerial_src(ax.aer, ax.m, o, rs, vpx)
	var step := 2  # outside the core the source is 8 m: tint every other vertex, then resize (4x less GDScript)
	if ax.get("core"):
		var cm: Dictionary = ax.cm
		var cr := Rect2(Vector2(cm.top_left_x_m, cm.top_left_z_m), Vector2(cm.cols, cm.rows) * float(cm.px_m))
		if cr.intersects(Rect2(o, Vector2.ONE * float(ax.reg_m))):
			src.blend_rect(_aerial_src(ax.core, cm, o, rs, vpx), Rect2i(0, 0, rs, rs), Vector2i.ZERO)
			step = 1
	var n := rs / step
	if step == 2:
		src.shrink_x2()
	var a := src.get_data()
	var ref: PackedFloat32Array = ax.ref
	var out := PackedByteArray()
	out.resize(n * n * 4)
	var g := 4095.0 / AERIAL_GAIN
	var lin := _lin_lut
	var srgb := _srgb_lut
	var has_ctl := ctl.size() >= rs * rs * 4
	for j in n:
		for i in n:
			var p := (j * n + i) * 4
			var bits := ctl.decode_u32((j * step * rs + i * step) * 4) if has_ctl else 0
			var b0 := mini(bits >> 27 & 0x1F, 5) * 3
			var b1 := mini(bits >> 22 & 0x1F, 5) * 3
			var bl := float(bits >> 14 & 0xFF) / 255.0
			var k := lerpf(AERIAL_K[b0 / 3], AERIAL_K[b1 / 3], bl) * a[p + 3] / 255.0
			out[p] = srgb[mini(int((1.0 + (lin[a[p]] * lerpf(ref[b0], ref[b1], bl) - 1.0) * k) * g), 4095)]
			out[p + 1] = srgb[mini(int((1.0 + (lin[a[p + 1]] * lerpf(ref[b0 + 1], ref[b1 + 1], bl) - 1.0) * k) * g), 4095)]
			out[p + 2] = srgb[mini(int((1.0 + (lin[a[p + 2]] * lerpf(ref[b0 + 2], ref[b1 + 2], bl) - 1.0) * k) * g), 4095)]
			out[p + 3] = 128  # roughness neutral
	var im := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, out)
	if step == 2:
		im.resize(rs, rs, Image.INTERPOLATE_BILINEAR)  # ponytail: +-2 m (a quarter aerial pixel) from the centre-aligned resize
	return im

static func _col_job(ax: Dictionary, loc: Vector2i, blob: PackedByteArray, rs: int) -> Callable:
	return func():
		var ctl := blob.decompress(rs * rs * 4, FileAccess.COMPRESSION_DEFLATE) if not blob.is_empty() else PackedByteArray()
		var im := aerial_color_map(ax, loc, ctl, rs)
		ax.mx.lock()
		ax.col[loc] = im
		ax.mx.unlock()

static func _load_job(ax: Dictionary, core: bool) -> Callable:
	return func(): _aerial_load(ax, core)

func _aerial_start(core: bool):
	var ref := PackedFloat32Array()
	for c in MATS:
		var l: Color = c[0].srgb_to_linear()
		ref.append_array([1.0 / l.r, 1.0 / l.g, 1.0 / l.b])
	_ax = {"aer": null, "core": null, "col": {}, "mx": Mutex.new(), "reg_m": _reg_m, "px": px, "ref": ref, "want_core": core}
	_flat = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	var f := Color(1.0 / AERIAL_GAIN, 1.0 / AERIAL_GAIN, 1.0 / AERIAL_GAIN).linear_to_srgb()
	_flat.fill(Color(f.r, f.g, f.b, 128.0 / 255.0))

# Start building region loc's colour map on a worker (stream() prefetches radius + REGION_HYST).
func _aerial_prefetch(loc: Vector2i):
	if not _aer_ready or _col_task.has(loc):
		return
	_ax.mx.lock()
	var have: bool = _ax.col.has(loc)
	_ax.mx.unlock()
	if have:
		return
	var rs := int(_reg_m / px)
	_col_task[loc] = WorkerThreadPool.add_task(_col_job(_ax, loc, _ctl_blob(loc), rs), true, "aerial colour map")

func _aerial_drop(loc: Vector2i):
	if _ax.has("mx"):
		_ax.mx.lock()
		_ax.col.erase(loc)
		_ax.mx.unlock()
	_col_wait.erase(loc)

# Every WorkerThreadPool task must be waited on before the node goes (the suite checks exit codes).
func _exit_tree():
	if _aer_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_aer_task)
		_aer_task = -1
	for t in _col_task.values():
		WorkerThreadPool.wait_for_task_completion(t)
	_col_task.clear()

# Each physics frame: finish the load, then swap in every waiting region's map whose worker is done. Never blocks.
func _aerial_poll():
	if not _aer_ready and _aer_task < 0 and not _ax.has("started"):  # first physics frame = after the (blocking)
		_ax.started = true  # world build: loading alongside it cost the M1 ~0.5 s of launch
		_aer_task = WorkerThreadPool.add_task(_load_job(_ax, _ax.want_core), false, "aerial load")
		return
	if _aer_task >= 0:
		if not WorkerThreadPool.is_task_completed(_aer_task):
			return
		WorkerThreadPool.wait_for_task_completion(_aer_task)
		_aer_task = -1
		_aer_ready = _ax.aer != null
		if not _aer_ready:
			_col_wait.clear()  # missing or undecodable file: regions keep the flat (untinted) map
			return
		_far_redo = _far.keys()  # far meshes built before the load: recoloured one per frame (all at once hitched ~1 s)
	if not _far_redo.is_empty():
		var loc: Vector2i = _far_redo.pop_back()
		var fm: MeshInstance3D = _far.get(loc)
		if is_instance_valid(fm):
			var nm := _far_mesh(loc)
			fm.mesh = nm.mesh
			nm.free()
	if _col_wait.is_empty():
		return
	var done := false
	for loc: Vector2i in _col_wait.keys():
		_aerial_prefetch(loc)
		if _col_task.has(loc):
			if not WorkerThreadPool.is_task_completed(_col_task[loc]):
				continue
			WorkerThreadPool.wait_for_task_completion(_col_task[loc])
			_col_task.erase(loc)
		_ax.mx.lock()
		var im: Image = _ax.col.get(loc)
		_ax.mx.unlock()
		var reg = t3d.data.get_region(loc)
		if im and reg:
			reg.set_color_map(im)
			done = true
		_col_wait.erase(loc)
	if done:
		t3d.data.update_maps(2, true, false)  # 2 = TYPE_COLOR

# Regions still on the flat map, + 1 while loading (render_stills waits for 0).
func aerial_pending() -> int:
	return _col_wait.size() + _far_redo.size() + (1 if _aer_on and not _aer_ready and (_aer_task >= 0 or not _ax.has("started")) else 0)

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
	_aer_on = _aer_exists()
	if _aer_on:
		_aerial_start(radius >= 2000.0)  # the Low tier skips the 9 MB core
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
			var fc: Color = cols[j * k + i] if cols.size() == k * k else FAR_COL[0]
			st.set_color(fc.lerp(aerial_far(x, z), AERIAL_FAR_K) if _aer_ready else fc)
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
	if _aer_ready:
		for loc: Vector2i in _locs:
			var rr := Rect2(Vector2(loc) * _reg_m, Vector2.ONE * _reg_m)
			if not t3d.data.has_region(loc) and p.distance_to(p.clamp(rr.position, rr.end)) < radius + REGION_HYST:
				_aerial_prefetch(loc)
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
			if _aer_on:
				if _flat.get_width() != rs:
					_flat.resize(rs, rs, Image.INTERPOLATE_NEAREST)
				reg.set_color_map(_flat)
				_col_wait[loc] = true
			reg.sanitize_maps()
			reg.calc_height_range()
			t3d.data.add_region(reg, false)
			_active_regions[loc] = true
			changed = true
		elif d > radius + REGION_HYST and on:
			t3d.data.remove_regionl(loc, false)
			_active_regions.erase(loc)
			_aerial_drop(loc)
			if d < FAR_END + REGION_HYST:
				if fm == null:
					fm = _far_mesh(loc)
					_far[loc] = fm
					add_child(fm)
				fm.visible = true
			changed = true
	if changed:
		t3d.data.update_maps(3, true, false)  # publish newly added region maps first; this rebuilds control maps
		for e in _holes:
			_cut(e[0], e[1])
		if not _holes.is_empty():
			t3d.data.update_maps(1, true, false)  # publish the cuts after the region map rebuild
			_collide_rebuild()

func _physics_process(_dt):
	if _aer_on and t3d:
		_aerial_poll()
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
	_collide_rebuild()

# Terrain3D's dynamic collision builds its shapes round the camera on the frames after a region loads and does not
# rebuild them for a control-map change: shapes made before a hole() (the falls: the build yields to the loading bar
# after the start ring loads) kept the uncut heightmap, an invisible floor 2-4.5 m over the falls pool until the
# camera crossed a shape cell (the title camera never does). Rebuild after every cut.
func _collide_rebuild():
	var c = t3d.get_collision() if t3d else null
	if c and c.is_enabled():
		c.update(true)

func _cut(xf: Transform3D, half: Vector2):  # in loaded regions only (stream() re-cuts on load)
	for x in range(-half.x, half.x + 1, px):
		for z in range(-half.y, half.y + 1, px):
			var p := xf * Vector3(x, 0, z)
			var loc := Vector2i(floori(p.x / _reg_m), floori(p.z / _reg_m))
			if _active_regions.has(loc) and t3d.data.has_region(loc):
				t3d.data.set_control_hole(p, true)

# Season tint of layer i (multiplier on its painted texture), with the weather's snow dusting (0..1).
func tint(i: int, season: String, snow := 0.0) -> Color:
	var mul: Color = SEASON_MUL.get(season, SEASON_MUL.summer)[i]
	var avg: Color = MATS[i][0] * mul
	return mul.lerp(Color(SNOW.r / avg.r, SNOW.g / avg.g, SNOW.b / avg.b), clampf(snow, 0.0, 1.0) * (0.6 if i == 4 else 0.8))

func apply_season(season: String, snow := 0.0):
	if t3d and t3d.assets:
		for i in mini(MATS.size(), t3d.assets.get_texture_count()):
			var tc := tint(i, season, snow)
			var gn := AERIAL_GAIN if _aer_on else 1.0
			t3d.assets.get_texture(i).albedo_color = Color(tc.r * gn, tc.g * gn, tc.b * gn, tc.a)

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
