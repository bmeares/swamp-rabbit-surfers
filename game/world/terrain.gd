# 1:1 heightmap terrain from res://data/heightmap_4m.{bin,json} (tools/osm/osm_to_world.py converts
# data/elevation/heightmap_4m.png; Godot's PNG loader would drop it to 8 bits). Heights are meters above
# the Liberty Bridge ground (world origin, DESIGN.md). Terrain3D renders + collides when the addon loads;
# otherwise chunked MeshInstance3D + HeightMapShape3D. height() is the one sampler everything uses.
extends Node3D

const Foundation = preload("res://world/foundations.gd")
const NorthVista = preload("res://world/north_vista.gd")

const HM = "res://data/heightmap_4m"
const CHUNK = 128  # fallback chunk, pixels (512 m)
const CTL = "res://data/control_4m.bin"  # tools/osm control_map(): uint32 Terrain3D control bits per pixel
const TEX = "res://data/terrain_tex"  # tools/osm terrain_textures(): six painted layers, full mip chains
const STARTUP_RASTER := "res://data/performance/terrain_startup.bin"
const STARTUP_META := "res://data/performance/terrain_startup.json"
const STARTUP_SCHEMA := 1
const STARTUP_SCRIPT := "res://world/terrain.gd"
const STARTUP_BOOTSTRAP := "res://data/bootstrap/manifest.json"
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
	"winter": [Color(1.24, 0.96, 1.23), Color(1.12, 0.93, 1.13), Color(0.96, 0.95, 0.96), Color(1.19, 0.98, 1.15), Color(0.98, 0.99, 1.02), Color.WHITE],
}
const SNOW = Color(0.86, 0.88, 0.92)
static var _tex_cache := {}  # layer index -> [albedo ImageTexture, normal ImageTexture]
static var _half := false  # Low / mobile tier (Terrain3D radius < 2 km): layers from mip 1 (256 px), a quarter of the memory
static var _tex_raw := PackedByteArray()  # the decompressed terrain_tex.bin while layers are being made

var meta := {}
var startup_cache := {"status": "not_requested"}
var img: Image      # FORMAT_RH (the .bin is float16: RF would only double the memory)
var t3d: Node3D     # Terrain3D, or null on the fallback path
var _web_at := Vector2.ZERO
var _web: Node3D    # web tier (game/web/web_terrain.gd): the heightmap as streamed meshes + HeightMapShape3D, no GDExtension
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
const VISTA_REGION_RING := 1  # Terrain3D locations must stay in [-16, 15]; TR needs the north -16 row
var _reg_m := 1024.0
var _corner := Vector2.ZERO   # world XZ of Terrain3D pixel (0, 0) (a region corner at or before `origin`)
var _pad := Vector2i.ZERO     # heightmap pixel (0, 0) in that padded grid
var _ctl := {}                # Vector2i region -> zlib bytes of its RF control map
var _north_ctl := {}          # the few north-edge control regions with a soft forest tint
var _far := {}                # Vector2i region -> far-field MeshInstance3D
var _far_build_q: Array[Vector2i] = []  # unloaded regions that need a far mesh; one mesh is committed per physics frame
var _far_build_i := 0         # head index avoids Array.pop_front() shifting the pending queue
var _far_build_pending := {}   # region -> queued (stale queue entries are harmless and skipped)
var _holes := []              # [Transform3D, Vector2 half] for camera and rider collision exclusions
var _hole_offsets := {}       # Vector2i region -> byte offsets of gorge cells, including unloaded regions
var _hole_cells := {}         # the same cells by their place on the lattice (opened())
var _active_regions := {}     # regions added by this streamer; has_regionp may still see removed data
var _stream_at := Vector2.INF
var focus0 := Vector2.ZERO    # first streaming point (world_builder sets its stream focus)
# Bounded foundation prototype: one mesh/collider per streamed 1024 m region,
# not one Terrain3D hole or StaticBody per lot. Spatial cells make height()
# agree with the topmost patch triangle without scanning every city lot.
const FOUNDATION_CELL_M := 8.0
const FOUNDATION_PROTOTYPE_LIMIT := 128
var _foundation_specs := {}   # region -> compact footprint/pad/apron dictionaries, never triangles
var _foundation_specs_cells := {}  # 8 m cell -> spec IDs (future protected-area/placement lookup)
var _foundation_apron_rejections := {}  # spec ID -> geometric reason; vertical wall fallback
var _foundation_faces := {}   # active region -> world-space triangles (top, apron, skirt)
var _foundation_cells := {}   # active 8 m cell -> region -> surface triangles
var _foundation_region_cells := {}  # active region -> 8 m keys for fast eviction
# b32: height() runs on worker threads too (forest / far-field tiles), while foundation regions stream in and out on the main
# thread: the cell table changes only under this lock, and its triangle arrays are never mutated once published.
var _foundation_mx := Mutex.new()
var _foundation_nodes := {}   # active region -> Node3D containing one mesh and body
var _foundation_material: StandardMaterial3D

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
# The same at the loaded aerial's own resolution (16 m on the Low tier); web terrain vertex colours.
func aerial_far_fine(x: float, z: float) -> Color:
	if not _aer_ready:
		return FAR_COL[0]
	var m: Dictionary = _ax.m
	var a: Image = _ax.aer
	var q := Vector2i(((Vector2(x, z) - Vector2(m.top_left_x_m, m.top_left_z_m)) / float(m.px_m)).floor()).clamp(Vector2i.ZERO, a.get_size() - Vector2i.ONE)
	return a.get_pixelv(q)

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
		var north_share := clampf((float(ax.north_edge) - (o.y + float(j * step) * vpx)) / 180.0, 0.0, 1.0)
		var wz := o.y + float(j * step) * vpx
		var south_z := smoothstep(3600.0, 3800.0, wz) * (1.0 - smoothstep(4250.0, 4450.0, wz))
		var cue_z := smoothstep(-11900.0, -11600.0, wz) * (1.0 - smoothstep(-11200.0, -10900.0, wz))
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
			if north_share > 0.0:
				out[p] = int(out[p] * lerpf(1.0, 0.55, north_share))
				out[p + 1] = int(out[p + 1] * lerpf(1.0, 0.78, north_share))
				out[p + 2] = int(out[p + 2] * lerpf(1.0, 0.62, north_share))
			if south_z > 0.0 or cue_z > 0.0:
				# Soften coarse sun-burnt aerial patches at the south and Furman
				# boundary views. Their neutral map value keeps authored grass.
				# The neutral map value keeps the authored grass layer while the
				# broad feather preserves the surrounding aerial variation.
				var wx := o.x + float(i * step) * vpx
				var south_x := smoothstep(-1700.0, -1500.0, wx) * (1.0 - smoothstep(-600.0, -400.0, wx))
				var cue_x := smoothstep(-5400.0, -5100.0, wx) * (1.0 - smoothstep(-4400.0, -4100.0, wx))
				var soften := maxf(south_x * south_z, cue_x * cue_z) * 0.84
				out[p] = int(lerpf(float(out[p]), 207.0, soften))
				out[p + 1] = int(lerpf(float(out[p + 1]), 207.0, soften))
				out[p + 2] = int(lerpf(float(out[p + 2]), 207.0, soften))
			out[p + 3] = 128  # roughness neutral
	var im := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, out)
	if step == 2:
		im.resize(rs, rs, Image.INTERPOLATE_BILINEAR)  # ponytail: +-2 m (a quarter aerial pixel) from the centre-aligned resize
	return im

static func _col_job(ax: Dictionary, loc: Vector2i, blob: PackedByteArray, rs: int) -> Callable:
	return func():
		var ctl := blob.decompress(rs * rs * 4, FileAccess.COMPRESSION_DEFLATE) if not blob.is_empty() else PackedByteArray()
		var im := aerial_color_map(ax, loc, ctl, rs)
		if not PerfTelemetry.b39_off:
			im.generate_mipmaps()  # b40 HITCH2: Terrain3DRegion.set_color_map made them on the main thread (~1 ms a region)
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
	_ax = {"aer": null, "core": null, "col": {}, "mx": Mutex.new(), "reg_m": _reg_m, "px": px, "ref": ref, "want_core": core,
		"north_edge": origin.y}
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
	if PerfTelemetry.b39_off:
		_col_task[loc] = WorkerThreadPool.add_task(_col_job(_ax, loc, _vista_ctl_blob(loc), rs), true, "aerial colour map")
		return
	# b39: the control blob (a file read, WebP decode and deflate; the vista tint loop on edge regions) was made here on the
	# main thread for every region entering radius + REGION_HYST: 16-39 ms "terrain_prefetch" hitches every ~0.5 km.
	# _vista_ctl_blob / _ctl_blob are worker-safe (own FileAccess, _north_ctl under _prep_mx), as _region_maps_job uses them.
	var ax := _ax
	_col_task[loc] = WorkerThreadPool.add_task(func(): _col_job(ax, loc, _vista_ctl_blob(loc), rs).call(), true, "aerial colour map")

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
	for t in _prep_task.values():
		WorkerThreadPool.wait_for_task_completion(t)
	_prep_task.clear()
	for j in _far_jobs.values():
		WorkerThreadPool.wait_for_task_completion(j[0])
	_far_jobs.clear()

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
	var edited := []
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
			if not PerfTelemetry.b39_off:
				edited.append(reg)
		_col_wait.erase(loc)
	if done and not edited.is_empty():
		# b39: only these regions' layers (update_maps(.., true) recreates the whole colour array: every region, each time)
		for reg in edited:
			reg.set_edited(true)
		t3d.data.update_maps(2, false, false)
		for reg in edited:
			reg.set_edited(false)
	elif done:
		t3d.data.update_maps(2, true, false)  # 2 = TYPE_COLOR

# Regions still on the flat map, + 1 while loading (render_stills waits for 0).
func aerial_pending() -> int:
	return _col_wait.size() + _far_redo.size() + (1 if _aer_on and not _aer_ready and (_aer_task >= 0 or not _ax.has("started")) else 0)

func _init(use_prepared := false):
	meta = JSON.parse_string(FileAccess.get_file_as_string(HM + ".json"))
	# Party may restore the exact post-constructor raster. The default Story,
	# server and Web path still performs the original decode and edits below.
	if use_prepared and not OS.has_feature("web") and not OS.has_feature("mobile") and "--no-terrain-startup-cache" not in OS.get_cmdline_user_args():
		var began := Time.get_ticks_usec()
		if _restore_startup(STARTUP_META, STARTUP_RASTER):
			startup_cache.elapsed_ms = (Time.get_ticks_usec() - began) / 1000.0
			print("TERRAIN_STARTUP_CACHE ", JSON.stringify(startup_cache))
			return
		startup_cache.elapsed_ms = (Time.get_ticks_usec() - began) / 1000.0
		print("TERRAIN_STARTUP_CACHE ", JSON.stringify(startup_cache))
	var raw := PackedByteArray()
	if FileAccess.file_exists(HM + ".rgba.bin"):  # assets-src/shrink/heightmap_webp.py: the same bytes as a lossless WebP (2 samples per RGBA pixel), 18.6 MB instead of 33.3
		var wp := Image.new()
		if wp.load_webp_from_buffer(FileAccess.get_file_as_bytes(HM + ".rgba.bin")) == OK and wp.get_format() == Image.FORMAT_RGBA8:
			raw = wp.get_data()
		if raw.size() != int(meta.bytes):
			raw = PackedByteArray()
	if raw.is_empty():
		raw = FileAccess.get_file_as_bytes(HM + ".bin").decompress(int(meta.bytes), FileAccess.COMPRESSION_DEFLATE)
	img = Image.create_from_data(int(meta.cols), int(meta.rows), false, Image.FORMAT_RH, raw)
	raw = PackedByteArray()  # Release the shared buffer before the first set_pixel would copy the entire raster.
	px = meta.px_m
	# ponytail: pixel centers are really at top_left + px/2; Terrain3D vertices sit on multiples of px,
	# so the whole terrain is taken 2 m north-west of true (well under the 4 m contour interpolation noise).
	origin = Vector2(meta.top_left_x_m, meta.top_left_z_m)
	_carve_lakes()
	_smooth_park42_ridge()
	_grade_s_main_bridge()
	_grade_unity_playground()
	_carve_river_spans()

# The 4 m DEM steps down 1.2 m across the play surface. Continue the
# adjacent splash plaza level under the turf and feather it into the
# surrounding grass. The rider, paths, mesh skirts and heightmap agree.
func _grade_unity_playground():
	var center := Vector2(-935.4, -759.2)
	var corner := Vector2i(((center - origin - Vector2.ONE * 41.) / px).floor())
	var plaza := Vector2i(((Vector2(-975.5, -743.9) - origin) / px).round())
	var level := img.get_pixelv(plaza).r
	for j in range(corner.y, corner.y + ceili(82.0 / px) + 1):
		for i in range(corner.x, corner.x + ceili(82.0 / px) + 1):
			var p := origin + Vector2(i, j) * px
			var edge := (p - center).rotated(-deg_to_rad(31.)).abs() - Vector2(18., 14.)
			var dist := edge.maxf(0.).length()
			if dist >= 16.: continue
			var h := lerpf(level, img.get_pixel(i, j).r, smoothstep(5.7, 16., dist))
			img.set_pixel(i, j, Color(h, 0., 0.))

# b93: no ground above a deck. A deck's ends take their level from one line (a truss: the terrain under its end point
# + the trail's lift; the Eugenia Duke bridge and the walk up to it: the SRT's ground, ramped), and the raster beside
# that line was left as surveyed: where the bank slopes across the deck, its uphill side stood 0.3-1.3 m over the
# surface inside the walkable width, and the terrain collider blocked a rider on the deck (tools/b93_deck_audit.gd found
# 10 of the world's 21 decks, 570 samples). Rows (from that audit on the built world):
#   "level": a truss on the terrain. An abutment pad at each end in the plane of the deck's line, at the height the end
#            already has (so the deck does not move), and nothing above that line under and beside the deck.
#   "cut":   a deck / walk whose level does not come from this ground: nothing above the given heights along it.
const DECK_PADS := [
	["cut", Vector2(-79.5, -104.1), Vector2(-34.9, -88.6), 1.8, 2.70, 3.27],     # Eugenia Duke bridge: 21 samples, 0.86 m over at its west end (its walk, and so the deck, sits 3 cm over this ground)
	# the walk from the SRT up to its west end, up to 1.04 m under the bank. Not its first 7 m: that ground shapes the
	# SRT's own centreline, which this walk's level is tied to (a cut there lowered the trail, the walk and the deck 0.38 m).
	["cut", Vector2(-86.4, -110.6), Vector2(-83.9, -107.7), 1.8, 2.37, 2.59, 3.0],
	["cut", Vector2(-83.9, -107.7), Vector2(-79.5, -104.1), 1.8, 2.59, 2.90],
	["level", Vector2(1689.5, 885.8), Vector2(1675.8, 912.5), 2.0],              # srt_bridge_3: 144 samples, 1.30 m
	["level", Vector2(2041.4, 2029.6), Vector2(2055.6, 2056.0), 2.0],            # srt_bridge_4: 28 samples, 0.29 m
	["level", Vector2(268.2, 420.4), Vector2(289.1, 441.9), 2.0],                # srt_bridge_6: 7 samples, 0.87 m
	["level", Vector2(-2005.7, -3059.7), Vector2(-1984.3, -3003.6), 2.0],        # srt_bridge_7: 135 samples, 1.24 m
	["level", Vector2(-1813.7, -2092.2), Vector2(-1816.1, -2062.3), 2.0],        # srt_bridge_8: 95 samples, 1.27 m
	["level", Vector2(-1735.8, -2213.2), Vector2(-1716.0, -2190.6), 2.0],        # srt_bridge_9: 92 samples, 0.87 m
	["cut", Vector2(-1161.5, -787.4), Vector2(-1154.9, -795.1), 2.0, 5.60, 6.16, 3.0],  # Spinks east third. Keep the cut below the deck without banking trail 11 at the junction.
	["cut", Vector2(475.8, -359.4), Vector2(477.8, -365.0), 8.5, 15.60, 15.76, 3.0]]    # road bridge 3's north end: 3 samples, 0.05 m
const DECK_PAD_REACH := 5.7  # a 4 m cell's diagonal: every pixel that shapes the ground inside the deck's width
const DECK_END_PAD := 4.0    # the level abutment pad round a truss's end (beyond its half width)
# Called after world_builder._srt_level_across(), which levels the ground 7.7 m
# either side of the trail at the trail's own height, which is what holds a bank beside a truss's first metres.
func grade_deck_pads() -> void:
	if "--no-deck-pads" in OS.get_cmdline_user_args():  # A/B for the b93 probes (the b92 raster); never baked
		return
	for row: Array in DECK_PADS:
		var a: Vector2 = row[1]
		var b: Vector2 = row[2]
		var hw: float = row[3]
		var level: bool = row[0] == "level"
		var ya: float = _grid_height(a.x, a.y) if level else float(row[4])
		var yb: float = _grid_height(b.x, b.y) if level else float(row[5])
		var reach: float = hw + (float(row[6]) if row.size() > 6 else DECK_PAD_REACH)
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(reach + px)
		var lo := Vector2i(((box.position - origin) / px).floor())
		var hi := Vector2i(((box.end - origin) / px).ceil())
		var d := b - a
		for j in range(maxi(lo.y, 0), mini(hi.y + 1, img.get_height())):
			for i in range(maxi(lo.x, 0), mini(hi.x + 1, img.get_width())):
				var p := origin + Vector2(i, j) * px
				if level and minf(p.distance_to(a), p.distance_to(b)) <= hw + DECK_END_PAD:
					# the pad lies in the plane of the deck's own line (level across it): the end keeps its height exactly
					# (a plane is what the raster's triangles interpolate), and a steep deck's pad falls away with it
					img.set_pixel(i, j, Color(lerpf(ya, yb, (p - a).dot(d) / maxf(d.length_squared(), 0.0001)), 0.0, 0.0))
					continue
				var t := clampf((p - a).dot(d) / maxf(d.length_squared(), 0.0001), 0.0, 1.0)
				if p.distance_to(a + d * t) > reach:
					continue
				var target := lerpf(ya, yb, t)
				if img.get_pixel(i, j).r > target:
					img.set_pixel(i, j, Color(target, 0.0, 0.0))
	# The same grading pass can refill Unity's short river crossings.
	if "--no-river-spans" not in OS.get_cmdline_user_args():
		preload("res://world/unity_trail_bridges.gd").grade(self)
		preload("res://world/cleveland_crossings.gd").grade(self)
		preload("res://world/reedy_road_bridges.gd").grade(self)

# b93: the Reedy keeps its channel under the decks that span it. The DEM's river carve (tools/osm river_carve) leaves
# every crossing's ground in place (right for a street on its fill), and two raster edits above then cover the channel:
# _s_main_valley rebuilds the floor under the S Main arch from the BANKS 25 m either side (1.0-1.3 m, over a bed of
# 0.28 m), and _smooth_park42_ridge blurs the kept 6 m hump under Unity Park's SRT bridge 90 m up and down the carved
# bed. The river ribbon lay under that ground (grass where the Reedy runs). Each span here is carved along the river's
# centreline: a flat bed between the existing bed at the span's two ends, banks rising `slope` per m to the ground that
# is there (only ever lowered). height(), Terrain3D, the web heightmap and the colliders all read this raster.
const RIVER_SPANS := [  # [point on the river, reach along it either way (m), flat half width (m), bank rise per m]
	[Vector2(-27.0, -54.0), 46.0, 7.5, 0.8],       # the S Main St arch (RiverPlace to the Falls approach)
	# Unity Park. Keep just the trail landings during the first cut.
	# After grading the paths, reopen the channels under both pairs of
	# decks and tie in the street approaches (unity_trail_bridges.gd).
	[Vector2(-1371.0, -986.0), 100.0, 6.5, 1.2, [[Vector2(-1379.3, -1014.0), Vector2(-1379.3, -1014.0), 1.0],
		[Vector2(-1396.3, -999.2), Vector2(-1396.3, -999.2), 1.0]]],
	[Vector2(-824.0, -477.3), 36.0, 5.5, 1.0, [[Vector2(-843.8, -475.0), Vector2(-843.8, -475.0), 1.0],
		[Vector2(-830.3, -499.3), Vector2(-830.3, -499.3), 1.0]]]]
const RIVER_KEEP_M := 5.7     # a 4 m raster cell's diagonal: no pixel that shapes the ground on a kept strip moves
const RIVER_KEEP_WALL := 3.0  # beyond it the cut may deepen this much per m (the fill's bank)
var river_spans := []  # [PackedVector2Array centreline, bed at its start, bed at its end, half width]: checks read it
var _river_src: Array = []
func _carve_river_spans() -> void:
	if "--no-river-spans" in OS.get_cmdline_user_args():  # A/B for tools/probe_b93_river.gd (the b92 raster); never baked
		_river_src = []
		return
	for span: Array in RIVER_SPANS:
		var best := INF
		var at := [-1, -1, 0.0]  # line, segment, t
		for li in _river_src.size():
			var line: Array = _river_src[li]
			for i in line.size() - 1:
				var a := Vector2(line[i][0], line[i][1])
				var b := Vector2(line[i + 1][0], line[i + 1][1])
				var d := b - a
				var t := clampf((span[0] - a).dot(d) / maxf(d.length_squared(), 0.0001), 0.0, 1.0)
				var dist: float = span[0].distance_to(a + d * t)
				if dist < best:
					best = dist
					at = [li, i, t]
		if best > 20.0:
			continue
		var line: Array = _river_src[at[0]]
		var pts := PackedVector2Array()
		var mid := Vector2(line[at[1]][0], line[at[1]][1]).lerp(Vector2(line[at[1] + 1][0], line[at[1] + 1][1]), at[2])
		# upstream and downstream of `mid` by the reach, along the polyline
		for dir in [-1, 1]:
			var left: float = span[1]
			var from := mid
			var i: int = at[1] if dir < 0 else at[1] + 1
			var side := PackedVector2Array()
			while left > 0.0 and i >= 0 and i < line.size():
				var to := Vector2(line[i][0], line[i][1])
				var step := from.distance_to(to)
				if step >= left:
					side.append(from.lerp(to, left / maxf(step, 0.0001)))
					left = 0.0
				else:
					if step > 0.05:
						side.append(to)
					left -= step
					from = to
					i += dir
			if dir < 0:
				side.reverse()
				pts.append_array(side)
				pts.append(mid)
			else:
				pts.append_array(side)
		if pts.size() < 2:
			continue
		var total := 0.0
		for k in pts.size() - 1:
			total += pts[k].distance_to(pts[k + 1])
		var bed := func(c: Vector2, n: Vector2) -> float:
			return minf(_grid_height(c.x, c.y), minf(_grid_height(c.x + n.x * 3.0, c.y + n.y * 3.0), _grid_height(c.x - n.x * 3.0, c.y - n.y * 3.0)))
		var bed0: float = bed.call(pts[0], (pts[1] - pts[0]).normalized().orthogonal())
		var bed1: float = bed.call(pts[pts.size() - 1], (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized().orthogonal())
		var half: float = span[2]
		var slope: float = span[3]
		var keeps: Array = span[4] if span.size() > 4 else []
		var box := Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			box = box.expand(q)
		box = box.grow(half + 16.0)
		var lo := Vector2i(((box.position - origin) / px).floor())
		var hi := Vector2i(((box.end - origin) / px).ceil())
		for j in range(maxi(lo.y, 0), mini(hi.y + 1, img.get_height())):
			for i in range(maxi(lo.x, 0), mini(hi.x + 1, img.get_width())):
				var p := origin + Vector2(i, j) * px
				var near := INF
				var near_s := 0.0
				var run := 0.0
				var capped := false
				for k in pts.size() - 1:
					var d := pts[k + 1] - pts[k]
					var seg := d.length()
					var raw_t := (p - pts[k]).dot(d) / maxf(seg * seg, 0.0001)
					var t := clampf(raw_t, 0.0, 1.0)
					var dist := p.distance_to(pts[k] + d * t)
					if dist < near:
						near = dist
						near_s = run + seg * t
						capped = (k == 0 and raw_t < 0.0) or (k == pts.size() - 2 and raw_t > 1.0)
					run += seg
				if capped or near > half + 16.0:
					continue  # beyond the span's ends: the DEM's own channel
				var target := lerpf(bed0, bed1, near_s / maxf(total, 0.001)) + slope * maxf(near - half, 0.0)
				var old := img.get_pixel(i, j).r
				for keep: Array in keeps:
					target = maxf(target, old - maxf(p.distance_to(Geometry2D.get_closest_point_to_segment(p, keep[0], keep[1])) - float(keep[2]) - RIVER_KEEP_M, 0.0) * RIVER_KEEP_WALL)
				if target < old:
					img.set_pixel(i, j, Color(target, 0.0, 0.0))
		river_spans.append([pts, bed0, bed1, half])
	_river_src = []

# These are the complete inputs of _init's raster edits. Exported GDScript
# sources can be remapped to bytecode, so their source MD5 comes from the real
# global-cache bake manifest when FileAccess cannot see the original script.
static func startup_sources() -> Array[String]:
	return [STARTUP_SCRIPT, "res://world/trail_decks.gd", "res://world/unity_trail_bridges.gd", "res://world/cleveland_crossings.gd", "res://world/reedy_road_bridges.gd", "res://world/richland_creek.gd", HM + ".json", HM + (".rgba.bin" if FileAccess.file_exists(HM + ".rgba.bin") else ".bin"),
		"res://data/world.json", "res://interact/lakes.json", "res://data/path_grade.json"]

static func startup_source_hashes() -> Dictionary:
	var result := {}
	var bootstrap: Dictionary = {}
	for source: String in startup_sources():
		if FileAccess.file_exists(source):
			result[source] = FileAccess.get_md5(source)
		elif source.ends_with(".gd"):
			if bootstrap.is_empty():
				var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(STARTUP_BOOTSTRAP)) if FileAccess.file_exists(STARTUP_BOOTSTRAP) else null
				if value is Dictionary:
					bootstrap = value.get("files", {})
			result[source] = bootstrap.get(source, "")
		else:
			result[source] = ""
	return result

static func _startup_sha(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()

func _restore_startup(metadata_path: String, raster_path: String) -> bool:
	startup_cache.status = "unavailable"
	if not FileAccess.file_exists(metadata_path) or not FileAccess.file_exists(raster_path):
		return false
	startup_cache.status = "rejected"
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(metadata_path))
	if not metadata is Dictionary or metadata.get("schema") != STARTUP_SCHEMA or metadata.get("compression") != "zstd":
		return false
	if metadata.get("format") != Image.FORMAT_RH or metadata.get("cols") != meta.cols or metadata.get("rows") != meta.rows or metadata.get("raw_bytes") != meta.bytes:
		return false
	var hashes := startup_source_hashes()
	if metadata.get("source_files") != hashes or hashes.values().any(func(value): return not value is String or value.length() != 32):
		return false
	# JSON's decimal parser can lose a last float64 bit even with full-precision
	# output. The Variant state stores lake/underpass bookkeeping losslessly.
	var encoded: Variant = metadata.get("state")
	if metadata.get("state_encoding") != "godot4-variant" or not encoded is String or encoded.length() > 2097152 or encoded.length() % 2 != 0 or not encoded.is_valid_hex_number(false):
		return false
	var state_bytes: PackedByteArray = encoded.hex_decode()
	if _startup_sha(state_bytes) != metadata.get("state_sha256", ""):
		return false
	var state: Variant = bytes_to_var(state_bytes)
	if not state is Dictionary:
		return false
	var levels: Variant = state.get("lake_levels")
	var slot: Variant = state.get("srt_slot")
	if not levels is Dictionary or levels.is_empty() or levels.size() > 4096 or not slot is Dictionary:
		return false
	for key: Variant in levels:
		if not key is String or not (levels[key] is float or levels[key] is int) or not is_finite(float(levels[key])):
			return false
	var points: Variant = slot.get("pts")
	var beds: Variant = slot.get("bed")
	var half_width: Variant = slot.get("half_w")
	if not points is PackedVector2Array or points.size() < 2 or points.size() > 4096 or not beds is Array or beds.size() != 2 or not (half_width is float or half_width is int) or not is_finite(float(half_width)) or float(half_width) <= 0.0:
		return false
	for bed: Variant in beds:
		if not (bed is float or bed is int) or not is_finite(float(bed)):
			return false
	for point: Vector2 in points:
		if not point.is_finite():
			return false
	var compressed_bytes: Variant = metadata.get("compressed_bytes")
	if not (compressed_bytes is int or compressed_bytes is float) or not is_finite(float(compressed_bytes)) or float(compressed_bytes) < 1.0 or float(compressed_bytes) > float(meta.bytes) + 1048576.0 or float(compressed_bytes) != floor(float(compressed_bytes)):
		return false
	var file := FileAccess.open(raster_path, FileAccess.READ)
	if file == null or file.get_length() != int(compressed_bytes):
		return false
	var packed := file.get_buffer(file.get_length())
	if _startup_sha(packed) != metadata.get("sha256", ""):
		return false
	var raw := packed.decompress(int(meta.bytes), FileAccess.COMPRESSION_ZSTD)
	if raw.size() != int(meta.bytes):
		return false
	var restored := Image.create_from_data(int(meta.cols), int(meta.rows), false, Image.FORMAT_RH, raw)
	if restored == null or restored.is_empty():
		return false
	# Publish only after all validation, so rejected data cannot partly replace
	# the normal sampler or its lake/underpass bookkeeping.
	img = restored
	px = meta.px_m
	origin = Vector2(meta.top_left_x_m, meta.top_left_z_m)
	lake_levels = levels.duplicate(true)
	srt_slot = {"pts": points.duplicate(), "half_w": float(half_width), "bed": beds.duplicate()}
	startup_cache.status = "ready"
	startup_cache.raw_bytes = raw.size()
	startup_cache.compressed_bytes = packed.size()
	startup_cache.source_md5 = hashes[STARTUP_SCRIPT]
	startup_cache.payload_sha256 = metadata.sha256
	return true

# Preserve one surface level before lowering any lake bed. Both renderers and swimming
# use this value; sampling the carved shoreline again would slowly lower the lake.
var lake_levels := {}
func lake_level(pts: PackedVector2Array) -> float:
	var key := str(pts[0])
	if lake_levels.has(key): return lake_levels[key]
	var level := INF
	for q in pts: level = minf(level, height(q.x, q.y))
	return level + 0.12

func _carve_lakes():
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var extra: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://interact/lakes.json"))
	_river_src = world.get("river", [])  # (_carve_river_spans: the one parse of world.json)
	var polygons: Array = world.get("water", []).duplicate()
	for lake in extra.get("lakes", []): polygons.append(lake.pts)
	# Collect every level against the unmodified raster first.
	var lakes: Array = []
	for raw in polygons:
		var pts := PackedVector2Array()
		for q in raw: pts.append(Vector2(q[0], q[1]))
		if pts.size() < 3: continue
		var surface := lake_level(pts)
		lake_levels[str(pts[0])] = surface
		var bounds := Rect2(pts[0], Vector2.ZERO)
		for q in pts: bounds = bounds.expand(q)
		lakes.append([pts, bounds, surface])
	for lake in lakes:
		var pts: PackedVector2Array = lake[0]
		var bounds: Rect2 = lake[1]
		var start := Vector2i(((bounds.position-origin)/px).floor())
		var end := Vector2i(((bounds.end-origin)/px).ceil())
		for z in range(maxi(0,start.y), mini(img.get_height(),end.y+1)):
			for x in range(maxi(0,start.x), mini(img.get_width(),end.x+1)):
				var at := origin+Vector2(x,z)*px
				if not Geometry2D.is_point_in_polygon(at,pts): continue
				var edge := INF
				for i in pts.size(): edge = minf(edge, at.distance_to(Geometry2D.get_closest_point_to_segment(at,pts[i],pts[(i+1)%pts.size()])))
				var bed: float = lake[2]-clampf(edge*.5,.35,3.0)
				img.set_pixel(x,z,Color(minf(img.get_pixel(x,z).r,bed),0,0))

# One longitudinal grade for both the terrain raster and the City road/walk
# ribbons at the white S Main bridge. The authored deck top is 7.874 m; the
# approaches join the undisturbed street near these two surveyed bank points.
const S_MAIN_SOUTH := Vector2(34.0, -125.0)
const S_MAIN_NORTH := Vector2(-79.0, 27.0)
const S_MAIN_DECK_S := 86.0
const S_MAIN_DECK_N := 104.0
const S_MAIN_DECK_Y := 7.874

# Three masonry arches cross the east-bank trail (~68 m), river (~95 m), and west-bank SRT (~122 m).
# The two piers sit between these corridors. Inside the full bridge interval (metres along the S -> N axis)
# the raster keeps the natural valley (no dam, no SRT slot), and the deck grade is only the deck's own footprint
# (|across| < S_MAIN_ARCH_HW): the street, its walks and the cars read the deck; under it the ground is the ground.
const S_MAIN_ARCH := Vector2(50.0, 140.0)
const S_MAIN_ARCH_OPENINGS := [Vector2(50.0, 78.5), Vector2(81.5, 108.5), Vector2(111.5, 140.0)]
const S_MAIN_ARCH_HW := 22.0  # the deck, its walks and the balustrade (the street's sidewalk ribbons reach ~18 m out)
const S_MAIN_ARCH_SPRING := 3.3   # intrados springing height at both abutments
const S_MAIN_ARCH_SOFFIT := 8.3   # intrados crown (the deck's crest 9.25 less a 0.95 m slab)

static func s_main_axis(p: Vector2) -> Vector2:  # (along, signed across) on the S -> N axis
	var axis := (S_MAIN_NORTH - S_MAIN_SOUTH).normalized()
	var rel := p - S_MAIN_SOUTH
	return Vector2(rel.dot(axis), rel.cross(axis))

static func s_main_in_arch(p: Vector2, pad := 0.0, reach := 30.0) -> bool:  # inside the arch opening (under the deck or beside it)
	var a := s_main_axis(p)
	return a.x > S_MAIN_ARCH.x - pad and a.x < S_MAIN_ARCH.y + pad and absf(a.y) < reach

# b36: the street's long profile. The arch needs 3.5 m over the Falls Park Trail (bench ~3.3 m) under a ~0.9 m deck, so the
# deck crests at S_MAIN_ARCH_CREST over the river (was a dip to 7.874) on a gentle cosine from the surveyed ends (8.5 m at
# the south bank point, 8.8 m at the north); <= 1.6 % anywhere.
const S_MAIN_ARCH_CREST := 9.25
static func s_main_deck_profile(along: float, length: float) -> float:
	var c := (S_MAIN_ARCH.x + S_MAIN_ARCH.y) * 0.5
	if along <= c:
		return lerpf(8.5, S_MAIN_ARCH_CREST, 0.5 - 0.5 * cos(PI * clampf(along / c, 0.0, 1.0)))
	return lerpf(S_MAIN_ARCH_CREST, 8.8, 0.5 - 0.5 * cos(PI * clampf((along - c) / maxf(length - c, 1.0), 0.0, 1.0)))

# Return the opening containing this station, or -1 inside an abutment / pier.
static func s_main_arch_index(along: float) -> int:
	for i in S_MAIN_ARCH_OPENINGS.size():
		var opening: Vector2 = S_MAIN_ARCH_OPENINGS[i]
		if along >= opening.x and along <= opening.y: return i
	return -1

# Each barrel vault has its own elliptical soffit and follows the gently crowned deck.
static func s_main_arch_soffit(along: float) -> float:
	var index := s_main_arch_index(along)
	if index < 0: return S_MAIN_ARCH_SPRING
	var opening: Vector2 = S_MAIN_ARCH_OPENINGS[index]
	var c := (opening.x + opening.y) * 0.5
	var h := (opening.y - opening.x) * 0.5
	var x := clampf((along - c) / h, -1.0, 1.0)
	var crown := minf(S_MAIN_ARCH_SOFFIT, s_main_deck_profile(c, S_MAIN_SOUTH.distance_to(S_MAIN_NORTH)) - 0.95)
	return S_MAIN_ARCH_SPRING + (crown - S_MAIN_ARCH_SPRING) * sqrt(maxf(0.0, 1.0 - x * x))

# The raster's grade: the street's dam everywhere except the arch opening (1.5 m inside each abutment's back).
static func s_main_terrain_grade(p: Vector2) -> Vector2:
	if s_main_in_arch(p, 1.5):
		return Vector2.ZERO
	return s_main_bridge_grade(p)

static func s_main_bridge_grade(p: Vector2) -> Vector2:
	# Returns (target height, weight); zero weight leaves the survey untouched.
	if s_main_in_arch(p) and absf(s_main_axis(p).y) >= S_MAIN_ARCH_HW:
		return Vector2.ZERO  # b36: beside the arch deck, the valley
	if p.x < -107.0 or p.x > 62.0 or p.y < -153.0 or p.y > 55.0:
		return Vector2.ZERO
	var axis := S_MAIN_NORTH - S_MAIN_SOUTH
	var length := axis.length()
	var dir := axis / length
	var rel := p - S_MAIN_SOUTH
	var along := rel.dot(dir)
	var across := absf(rel.cross(dir))
	if along <= 0.0 or along >= length or across >= 28.0:
		return Vector2.ZERO
	var target := s_main_deck_profile(along, length)
	var lateral := 1.0 - smoothstep(16.0, 28.0, across)
	var ends := smoothstep(0.0, 12.0, along) * smoothstep(0.0, 12.0, length - along)
	return Vector2(target, lateral * ends)

# path_grade.json underpasses.main_st_srt: the SRT polyline under S Main St, its bed heights and the slot half width.
var srt_slot := {}

func _load_srt_slot() -> void:
	if not srt_slot.is_empty():
		return
	var path := "res://data/path_grade.json"
	if not FileAccess.file_exists(path):
		srt_slot = {"pts": PackedVector2Array(), "half_w": 3.5, "bed": [0.0, 0.0]}
		return
	var doc = JSON.parse_string(FileAccess.get_file_as_string(path))
	var u: Dictionary = doc.get("underpasses", {}).get("main_st_srt", {}) if doc is Dictionary else {}
	var pts := PackedVector2Array()
	for q in u.get("trail_polyline", []):
		pts.append(Vector2(float(q[0]), float(q[1])))
	srt_slot = {"pts": pts, "half_w": float(u.get("slot_half_width_m", 3.5)), "bed": u.get("natural_bed_y", [1.93, 1.59])}

func _srt_slot(p: Vector2) -> Vector2:
	_load_srt_slot()
	var pts: PackedVector2Array = srt_slot.pts
	if pts.size() < 2:
		return Vector2(NAN, INF)
	var total := 0.0
	for k in pts.size() - 1:
		total += pts[k].distance_to(pts[k + 1])
	var best := INF
	var best_s := 0.0
	var run := 0.0
	for k in pts.size() - 1:
		var a := pts[k]
		var d := pts[k + 1] - a
		var seg := d.length()
		var t := clampf((p - a).dot(d) / maxf(d.length_squared(), 0.0001), 0.0, 1.0)
		var dist := p.distance_to(a + d * t)
		if dist < best:
			best = dist
			best_s = run + seg * t
		run += seg
	var bed: Array = srt_slot.bed
	return Vector2(lerpf(float(bed[0]), float(bed[1]), best_s / maxf(total, 0.001)), best)

func _grade_s_main_bridge() -> void:
	# b36: the survey DEM still holds the real bridge's deck and fill under S Main (the river point read 7.0 m): inside the
	# arch opening the valley floor is rebuilt across the street from the ground 25 m either side of it (same along).
	_s_main_valley()
	# Edit the loaded RH image before Terrain3D creates regions. height() and
	# the rendered/physical heightmap then read these identical 4 m samples.
	var lo := Vector2i(((Vector2(-107.0, -153.0) - origin) / px).floor())
	var hi := Vector2i(((Vector2(62.0, 55.0) - origin) / px).ceil())
	for j in range(maxi(lo.y, 0), mini(hi.y + 1, img.get_height())):
		for i in range(maxi(lo.x, 0), mini(hi.x + 1, img.get_width())):
			var p := origin + Vector2(i, j) * px
			var grade := s_main_terrain_grade(p)
			if grade.y <= 0.0:
				continue
			var old := img.get_pixel(i, j).r
			var dammed := lerpf(old, grade.x, grade.y)
			var slot := _srt_slot(p)  # (bed height, distance to the SRT under the deck), else (NAN, INF)
			if slot.y < srt_slot.half_w + 2.0:
				# RiverPlace's S Main St underpass: the trail passes through a slot in the dam at bed height, banked
				# 0.6 m per m outward (the street ribbon still reads the deck from s_main_bridge_grade)
				dammed = minf(dammed, slot.x + 0.6 * maxf(slot.y - srt_slot.half_w, 0.0))
			img.set_pixel(i, j, Color(dammed, 0.0, 0.0))

const S_MAIN_VALLEY_SIDE := 25.0
func _s_main_valley() -> void:
	# Sample the original banks throughout. Stage only the changed cells, not a second citywide image.
	var edits := PackedVector3Array()
	var src := img
	var w := src.get_width()
	var h := src.get_height()
	var sample := func(q: Vector2) -> float:
		var f := (q - origin) / px
		var i := clampi(int(floor(f.x)), 0, w - 2)
		var j := clampi(int(floor(f.y)), 0, h - 2)
		var u := clampf(f.x - float(i), 0.0, 1.0)
		var v := clampf(f.y - float(j), 0.0, 1.0)
		return lerpf(lerpf(src.get_pixel(i, j).r, src.get_pixel(i + 1, j).r, u), lerpf(src.get_pixel(i, j + 1).r, src.get_pixel(i + 1, j + 1).r, u), v)
	var dir := (S_MAIN_NORTH - S_MAIN_SOUTH).normalized()
	var nrm := Vector2(dir.y, -dir.x)
	var lo := Vector2i(((Vector2(-107.0, -153.0) - origin) / px).floor())
	var hi := Vector2i(((Vector2(62.0, 55.0) - origin) / px).ceil())
	for j in range(maxi(lo.y, 0), mini(hi.y + 1, h)):
		for i in range(maxi(lo.x, 0), mini(hi.x + 1, w)):
			var p := origin + Vector2(i, j) * px
			if not s_main_in_arch(p, 1.5, S_MAIN_VALLEY_SIDE): continue
			var a := s_main_axis(p)
			var base := S_MAIN_SOUTH + dir * a.x
			var hl: float = sample.call(base - nrm * S_MAIN_VALLEY_SIDE)
			var hr: float = sample.call(base + nrm * S_MAIN_VALLEY_SIDE)
			var t := (a.y + S_MAIN_VALLEY_SIDE) / (2.0 * S_MAIN_VALLEY_SIDE)
			var valley := lerpf(hl, hr, t)
			var old := src.get_pixel(i, j).r
			# the fill only comes down (a bank higher than the line between the sides keeps its shape near the edges)
			var edge := smoothstep(S_MAIN_VALLEY_SIDE - 4.0, S_MAIN_VALLEY_SIDE, absf(a.y))
			edits.append(Vector3(i, j, lerpf(minf(old, valley), old, edge)))
	for edit in edits:
		img.set_pixel(int(edit.x), int(edit.y), Color(edit.z, 0.0, 0.0))

# The contour interpolation left isolated 4 m spikes beside the SRT bridge west
# of Unity Park. A bounded 5x5 median plus gentle Gaussian removes the jagged
# pyramids in the park/road shoulder, feathering into the untouched raster by
# 90 m. Both Terrain3D regions and height() read this same image. The bridge's
# two deck anchors lie on smooth ground and move less than 0.05 m in the guard.
func _smooth_park42_ridge():
	var center := Vector2(-1380.0, -976.0)
	var ij := Vector2i(((center - origin) / px).round())
	var radius_cells := ceili(90.0 / px)
	var kernel := PackedFloat32Array([0.00481503, 0.02871604, 0.10281858, 0.22102419,
		0.28525234, 0.22102419, 0.10281858, 0.02871604, 0.00481503])
	var median := {}
	for dz in range(-radius_cells - 4, radius_cells + 5):
		for dx in range(-radius_cells - 4, radius_cells + 5):
			var samples: Array[float] = []
			for kz in range(-2, 3):
				for kx in range(-2, 3):
					samples.append(img.get_pixel(ij.x + dx + kx, ij.y + dz + kz).r)
			samples.sort()
			median[Vector2i(dx, dz)] = samples[12]
	for dz in range(-radius_cells, radius_cells + 1):
		for dx in range(-radius_cells, radius_cells + 1):
			var distance := Vector2(dx, dz).length() * px
			if distance >= 90.0:
				continue
			var smooth := 0.0
			for kz in range(-4, 5):
				for kx in range(-4, 5):
					smooth += float(median[Vector2i(dx + kx, dz + kz)]) * kernel[kx + 4] * kernel[kz + 4]
			var weight := 1.0 if distance <= 55.0 else 0.5 + 0.5 * cos(PI * (distance - 55.0) / 35.0)
			var at := ij + Vector2i(dx, dz)
			var old: float = img.get_pixelv(at).r
			img.set_pixelv(at, Color(lerpf(old, smooth, weight), 0.0, 0.0))

func _ready():
	name = "Terrain"
	if server:
		return  # dedicated server: height() only
	# Mesa's llvmpipe Vulkan driver can fault inside the first Terrain3D
	# shader draw. Keep the same surveyed ground and collision grid using
	# streamed meshes. Hardware Vulkan and OpenGL keep native Terrain3D.
	var software_vk := RenderingServer.get_current_rendering_driver_name() == "vulkan" \
		and "llvmpipe" in RenderingServer.get_video_adapter_name().to_lower()
	if software_vk:
		use_terrain3d = false
		print("Terrain: using streamed meshes on software Vulkan")
	if use_terrain3d:
		_terrain3d()
		var vista := NorthVista.new()
		vista.terrain = self
		add_child(vista)
	elif software_vk or OS.has_feature("web") or "--web-terrain" in OS.get_cmdline_user_args():
		_web_terrain()
	else:
		_fallback()

# Web tier: Terrain3D's only web binary is single-threaded, the game needs the threaded template (see game/web).
func _web_terrain():
	_reg_m = 256.0 * px  # tools/osm REGION_PX: the control-map region grid
	_aer_on = _aer_exists()
	if _aer_on:
		_aerial_start(false)
	_read_regions(256)
	_web = load("res://web/web_terrain.gd").new()
	add_child(_web)
	_web_at = focus0
	_web.setup(self, focus0, radius)
	_web.apply_season("fall", 0.0)

# Match Terrain3D's fixed diagonal in each 4 m quad. Bilinear interpolation
# can sit more than a metre above or below its rendered/physical triangle on
# contour saddles, leaving draped roads and park checks detached from ground.
func height(x: float, z: float) -> float:
	if _foundation_cells.is_empty():
		return _base_height(x, z)
	var result := _base_height(x, z)
	var key := Vector2i(floori(x / FOUNDATION_CELL_M), floori(z / FOUNDATION_CELL_M))
	_foundation_mx.lock()
	var cell: Dictionary = _foundation_cells.get(key, {})
	var regions: Array = cell.values() if not cell.is_empty() else []
	_foundation_mx.unlock()
	for region_faces in regions:
		for tri in region_faces:
			var a: Vector3 = tri[0]
			var b: Vector3 = tri[1]
			var c: Vector3 = tri[2]
			var a2 := Vector2(a.x, a.z)
			var b2 := Vector2(b.x, b.z)
			var c2 := Vector2(c.x, c.z)
			var area := (b2 - a2).cross(c2 - a2)
			if absf(area) < 1e-8:
				continue
			var wb := (Vector2(x, z) - a2).cross(c2 - a2) / area
			var wc := (b2 - a2).cross(Vector2(x, z) - a2) / area
			if wb >= -1e-5 and wc >= -1e-5 and wb + wc <= 1.00001:
				result = maxf(result, a.y * (1.0 - wb - wc) + b.y * wb + c.y * wc)
	return result

func _base_height(x: float, z: float) -> float:
	if z < origin.y:
		return _north_vista_height(x, z)
	return _grid_height(x, z)

# The survey ends just south of the focus polygon's north edge. Extend its
# actual boundary elevation into broad, deterministic foothills; both the
# streamed Terrain3D height map and height() sample this same function.
func _north_vista_height(x: float, z: float) -> float:
	var d := origin.y - z
	var edge := _grid_height(x, origin.y)
	var inner := _grid_height(x, origin.y + 16.0)
	var slope := clampf((edge - inner) / 16.0, -0.035, 0.035)
	var lead := slope * minf(d, 160.0)
	var wave := 8.0 + 4.0 * sin(x / 790.0 + 0.4) + 2.5 * sin(x / 360.0 - 0.7)
	# Beyond the playable TR edge, the Piedmont rises in rolling wooded folds.
	# Ease this in after the focus boundary so the surveyed street network and
	# its collider remain untouched; the same function feeds Terrain3D and LOD.
	var far := maxf(d - 550.0, 0.0)
	var folds := smoothstep(0.0, 350.0, far) * (17.0 + 10.0 * sin(x / 310.0 + z / 280.0)
		+ 6.0 * sin(x / 550.0 - z / 180.0))
	return edge + lead + (1.0 - exp(-d / 450.0)) * wave + folds

func _grid_height(x: float, z: float) -> float:
	var u := clampf((x - origin.x) / px, 0, img.get_width() - 1.001)
	var v := clampf((z - origin.y) / px, 0, img.get_height() - 1.001)
	var i := int(u)
	var j := int(v)
	var fu := u - i
	var fv := v - j
	var nw := img.get_pixel(i, j).r
	var ne := img.get_pixel(i + 1, j).r
	var sw := img.get_pixel(i, j + 1).r
	var se := img.get_pixel(i + 1, j + 1).r
	if fu >= fv:
		return nw * (1.0 - fu) + ne * (fu - fv) + se * fv
	return nw * (1.0 - fv) + sw * (fv - fu) + se * fu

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
	# The focus polygon reaches 495 m north of the surveyed grid at Travelers
	# Rest and nearly touches its south/east edges. Continue the edge heights
	# through a coarse vista ring instead of exposing Terrain3D's gray void.
	for j in range(-VISTA_REGION_RING, n.y + VISTA_REGION_RING):
		for i in range(-VISTA_REGION_RING, n.x + VISTA_REGION_RING):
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
	# Publish one complete texture array. Updating each attached layer rebuilt
	# and uploaded the growing array six times on every native world launch.
	var texture_assets: Array[Terrain3DTextureAsset] = []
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
		texture_assets.append(ta)
	t3d.assets.set_texture_list(texture_assets)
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
	_slots_init(rs)
	stream(focus0)

# Copy region `loc` of `src` into `dst`. Height pixels north of the survey
# sample the same vista continuation as height(); control pixels keep their
# nearest surveyed value until a separate authored tint replaces them.
# b33 (Deck): a region's height and control maps (blit from the raster, RH -> RF, the control blob's WebP decode /
# inflate) took 18-25 ms of the main thread whenever a region streamed in, about every kilometre of riding (the route's
# "terrain" hitches). They are now made on a WorkerThreadPool task once the region is within PREP_AHEAD of the stream
# radius; the main thread only builds the Terrain3DRegion from them (or makes them itself if the task is not done).
# The job reads only `img` (never written after load) and the control file; _north_ctl's cache is under _prep_mx.
const PREP_AHEAD := 640.0
var _prep := {}       # Vector2i region -> [height Image (RF), control Image or null]
var _prep_task := {}  # Vector2i region -> WorkerThreadPool task id
var _prep_mx := Mutex.new()

func _region_maps(loc: Vector2i, rs: int) -> Array:
	var h := Image.create_empty(rs, rs, false, Image.FORMAT_RH)
	_blit(h, img, loc)
	h.convert(Image.FORMAT_RF)
	var blob := _vista_ctl_blob(loc)
	var ctl: Image = null
	if not blob.is_empty():
		ctl = Image.create_from_data(rs, rs, false, Image.FORMAT_RF, blob.decompress(rs * rs * 4, FileAccess.COMPRESSION_DEFLATE))
	return [h, ctl]

func _region_maps_job(loc: Vector2i, rs: int) -> void:
	var maps := _region_maps(loc, rs)
	_prep_mx.lock()
	_prep[loc] = maps
	_prep_mx.unlock()

func _region_maps_start(loc: Vector2i, rs: int) -> void:
	_prep_task[loc] = WorkerThreadPool.add_task(_region_maps_job.bind(loc, rs), true, "terrain region maps")  # high priority: ahead of the forest / far tiles queue

func _region_maps_take(loc: Vector2i, rs: int) -> Array:
	if _prep_task.has(loc):
		var tw := Time.get_ticks_usec()
		WorkerThreadPool.wait_for_task_completion(_prep_task[loc])  # usually long done (PREP_AHEAD is ~25 s of riding)
		_prep_task.erase(loc)
		PerfTelemetry.add(&"terrain_prep_wait", Time.get_ticks_usec() - tw)
	_prep_mx.lock()
	var maps: Array = _prep.get(loc, [])
	_prep.erase(loc)
	_prep_mx.unlock()
	if maps.is_empty() or maps[0].get_width() != rs:
		var ts := Time.get_ticks_usec()
		maps = _region_maps(loc, rs)
		PerfTelemetry.add(&"terrain_prep_sync", Time.get_ticks_usec() - ts)
	# Terrain3D cannot address a newly added region by world position until
	# update_maps publishes its lookup table. Restore cut cells in the fresh
	# image before that one upload, even if a worker prefetched it before hole().
	if _hole_offsets.has(loc):
		var start := Time.get_ticks_usec()
		var control: Image = maps[1]
		if not control:
			control = Image.create_empty(rs, rs, false, Image.FORMAT_RF)
			maps[1] = control
		var bytes := control.get_data()
		for offset in _hole_offsets[loc]:
			bytes[offset] |= 4  # Terrain3D control bit 2, preserve the other 31 bits
		control.set_data(rs, rs, false, Image.FORMAT_RF, bytes)
		PerfTelemetry.add(&"terrain_cuts", Time.get_ticks_usec() - start)
	return maps

func _blit(dst: Image, src: Image, loc: Vector2i):
	var rs := dst.get_width()
	var at := (loc - Vector2i((_corner / _reg_m).round())) * rs - _pad  # heightmap pixel of the region's (0, 0)
	var r := Rect2i(at, Vector2i(rs, rs)).intersection(Rect2i(Vector2i.ZERO, src.get_size()))
	if r.has_area():
		dst.blit_rect(src, r, r.position - at)
	if r.size == Vector2i(rs, rs):
		return
	var hi := src.get_size() - Vector2i.ONE
	for y in rs:
		var sy := clampi(at.y + y, 0, hi.y)
		for x in rs:
			var sx := clampi(at.x + x, 0, hi.x)
			if sx != at.x + x or sy != at.y + y:
				if src == img and at.y + y < 0:
					var wx := origin.x + (at.x + x) * px
					var wz := origin.y + (at.y + y) * px
					dst.set_pixel(x, y, Color(_north_vista_height(wx, wz), 0.0, 0.0))
				else:
					dst.set_pixel(x, y, src.get_pixel(sx, sy))

var _locs: Array[Vector2i] = []  # every region of the map
var _far_col := {}                # Vector2i region -> PackedColorArray: its far-field grid colours (_region_prep)
var _far_mat: StandardMaterial3D

# res://data/control_4m_regions.bin (tools/osm write_control_regions): per region its deflated control map and the
# far-field grid's base texture ids. false (and the per-launch cut below) if missing or cut for another region size.
const CTL_REGIONS = "res://data/control_4m_regions.bin"
const CTL_REGIONS_WEBP = "res://data/control_4m_regions.webp.bin"  # assets-src/shrink/control_regions_webp.py: the same regions, blobs as lossless WebP (9.4 MB instead of 16.4)
var _ctl_path := CTL_REGIONS
var _ctl_at := {}  # Vector2i region -> Vector2i(file offset, length) of its blob in CTL_REGIONS
func _ctl_blob(loc: Vector2i) -> PackedByteArray:
	if _ctl.has(loc):
		return _ctl[loc]
	if not _ctl_at.has(loc):
		return PackedByteArray()
	var f := FileAccess.open(_ctl_path, FileAccess.READ)
	f.seek(_ctl_at[loc].x)
	var blob := f.get_buffer(_ctl_at[loc].y)
	if blob.size() > 12 and blob[0] == 0x52 and blob[1] == 0x49 and blob[2] == 0x46 and blob[3] == 0x46:  # "RIFF": a WebP blob (SRW1), handed on as the deflated map the callers decompress
		var wp := Image.new()
		if wp.load_webp_from_buffer(blob) != OK or wp.get_format() != Image.FORMAT_RGBA8:
			return PackedByteArray()
		return wp.get_data().compress(FileAccess.COMPRESSION_DEFLATE)
	return blob

# Outside the source raster the pre-cut control maps contain lawn ID zero (or
# no map at all). Ease into a forest-floor tint so the vista reads as canopy
# from above without changing the authored survey pixels.
func _vista_ctl_blob(loc: Vector2i) -> PackedByteArray:
	var tile_corner := Vector2(loc) * _reg_m
	var north_tile := tile_corner.y < origin.y
	var south_tile := Rect2(tile_corner, Vector2.ONE * _reg_m).intersects(Rect2(-1700.0, 3600.0, 1300.0, 850.0))
	var cue_tile := Rect2(tile_corner, Vector2.ONE * _reg_m).intersects(Rect2(-5400.0, -11900.0, 1300.0, 1000.0))
	if not north_tile and not south_tile and not cue_tile:
		return _ctl_blob(loc)
	_prep_mx.lock()
	var cached: PackedByteArray = _north_ctl.get(loc, PackedByteArray())
	var have := _north_ctl.has(loc)
	_prep_mx.unlock()
	if have:
		return cached
	var rs := int(_reg_m / px)
	var original := _ctl_blob(loc)
	var raw := original.decompress(rs * rs * 4, FileAccess.COMPRESSION_DEFLATE) if not original.is_empty() else PackedByteArray()
	if raw.is_empty():
		raw.resize(rs * rs * 4)
	for y in rs:
		var wz := tile_corner.y + float(y) * px
		var north_share := clampf((origin.y - wz) / 180.0, 0.0, 1.0) if north_tile else 0.0
		var south_z := smoothstep(3600.0, 3800.0, wz) * (1.0 - smoothstep(4250.0, 4450.0, wz)) if south_tile else 0.0
		var cue_z := smoothstep(-11900.0, -11600.0, wz) * (1.0 - smoothstep(-11200.0, -10900.0, wz)) if cue_tile else 0.0
		if north_share <= 0.0 and south_z <= 0.0 and cue_z <= 0.0:
			continue
		for x in rs:
			var byte_at := (y * rs + x) * 4
			var old_bits := raw.decode_u32(byte_at)
			var lawn_share := 0.0
			if south_z > 0.0 or cue_z > 0.0:
				var wx := tile_corner.x + float(x) * px
				var south_x := smoothstep(-1700.0, -1500.0, wx) * (1.0 - smoothstep(-600.0, -400.0, wx))
				var cue_x := smoothstep(-5400.0, -5100.0, wx) * (1.0 - smoothstep(-4400.0, -4100.0, wx))
				lawn_share = maxf(south_z * south_x, cue_z * cue_x) * 0.94
			if lawn_share > 0.0:
				var base0 := old_bits >> 27 & 0x1F
				var base1 := old_bits >> 22 & 0x1F
				var blend := float(old_bits >> 14 & 0xFF) / 255.0
				var kept := old_bits & 0x3FFF
				var mixed: int
				if base0 == 0:
					mixed = (base1 << 22) | (roundi(blend * (1.0 - lawn_share) * 255.0) << 14)
				elif base1 == 0:
					mixed = (base0 << 27) | (roundi((1.0 - (1.0 - blend) * (1.0 - lawn_share)) * 255.0) << 14)
				else:
					var dominant := base0 if blend < 0.5 else base1
					mixed = (dominant << 27) | (roundi(lawn_share * 255.0) << 14)
				raw.encode_u32(byte_at, mixed | kept)
				continue
			if north_share <= 0.0:
				continue
			var old_base := old_bits >> 27 & 0x1F
			var bits: int
			if north_share <= 0.5:
				bits = (old_base << 27) | (1 << 22) | (roundi(north_share * 255.0) << 14)
			else:
				bits = (1 << 27) | (old_base << 22) | (roundi((1.0 - north_share) * 255.0) << 14)
			raw.encode_u32(byte_at, bits)
	var packed := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	_prep_mx.lock()
	_north_ctl[loc] = packed
	_prep_mx.unlock()
	return packed
func _read_regions(rs: int) -> bool:
	_ctl_path = CTL_REGIONS_WEBP if FileAccess.file_exists(CTL_REGIONS_WEBP) else CTL_REGIONS
	var f := FileAccess.open(_ctl_path, FileAccess.READ) if FileAccess.file_exists(_ctl_path) else null
	if f == null or f.get_buffer(4).get_string_from_ascii() not in ["SRC1", "SRW1"]:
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
	return _far_mesh_node(loc, _far_mesh_arrays(loc))

# b39: the vertex work (a height() and aerial sample per vertex, normals) as plain arrays, so a worker can make it (10 ms
# "terrain_far" frames on the M1 while flying); the main thread only makes the mesh from them (_far_mesh_node).
func _far_mesh_arrays(loc: Vector2i) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rs := roundi(_reg_m / px)  # (t3d.get_region_size(): not called off the main thread)
	var k := rs / FAR_STEP + 1
	var o := Vector2(loc) * _reg_m
	var cols: PackedColorArray = _far_col.get(loc, PackedColorArray())
	for j in k:
		for i in k:
			var x := o.x + i * FAR_STEP * px
			var z := o.y + j * FAR_STEP * px
			var fc: Color = cols[j * k + i] if cols.size() == k * k else FAR_COL[0]
			var tint: Color = fc.lerp(aerial_far(x, z), AERIAL_FAR_K) if _aer_ready else fc
			if z < origin.y:
				tint = tint.lerp(FAR_COL[1], clampf((origin.y - z) / 180.0, 0.0, 1.0) * 0.85)
			st.set_color(tint)
			st.add_vertex(Vector3(x, height(x, z) - 1.5, z))
	for j in k - 1:
		for i in k - 1:
			var a := j * k + i
			for v in [a, a + 1, a + k + 1, a, a + k + 1, a + k]:
				st.add_index(v)
	st.generate_normals()
	return st.commit_to_arrays()

func _far_mesh_node(loc: Vector2i, arrays: Array) -> MeshInstance3D:
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var m := MeshInstance3D.new()
	m.name = "far_%d_%d" % [loc.x, loc.y]
	m.mesh = am
	m.material_override = _far_mat
	m.visibility_range_end = FAR_END
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # far haze: no shadow passes
	return m

# Keep first-time far-field mesh generation out of the region-streaming burst. Recheck the
# current focus when dequeuing: a region may have moved inside the resident radius, or out
# past FAR_END, while its request waited. Existing far meshes remain resident and are only
# hidden while Terrain3D owns that region.
func _far_mesh_request(loc: Vector2i):
	if not _far.has(loc) and not _far_build_pending.has(loc):
		_far_build_pending[loc] = true
		_far_build_q.append(loc)

var _far_jobs := {}  # b39: Vector2i region -> [WorkerThreadPool task, [arrays]]
func _far_wanted(loc: Vector2i) -> bool:
	if _far.has(loc) or t3d == null or _is_on(loc):
		return false
	var r := Rect2(Vector2(loc) * _reg_m, Vector2.ONE * _reg_m)
	var d := _stream_at.distance_to(_stream_at.clamp(r.position, r.end))
	return d >= radius and d < FAR_END + REGION_HYST

func _far_mesh_step():
	if not PerfTelemetry.b39_off and not _web:
		_far_jobs_step()
		return
	while _far_build_i < _far_build_q.size():
		var loc: Vector2i = _far_build_q[_far_build_i]
		_far_build_i += 1
		if not _far_build_pending.has(loc):
			continue
		_far_build_pending.erase(loc)
		if _far.has(loc) or t3d == null or _is_on(loc):
			continue
		var r := Rect2(Vector2(loc) * _reg_m, Vector2.ONE * _reg_m)
		var d := _stream_at.distance_to(_stream_at.clamp(r.position, r.end))
		if d < radius or d >= FAR_END + REGION_HYST:
			continue
		var fm := _far_mesh(loc)
		_far[loc] = fm
		add_child(fm)
		fm.visible = true
		if _far_build_i >= _far_build_q.size():
			_far_build_q.clear()
			_far_build_i = 0
		return
	_far_build_q.clear()
	_far_build_i = 0

# b39: _far_mesh_step with the arrays made on workers (two in flight); one finished mesh joins the tree a tick.
func _far_jobs_step():
	for loc: Vector2i in _far_jobs.keys():
		var j: Array = _far_jobs[loc]
		if not WorkerThreadPool.is_task_completed(j[0]):
			continue
		WorkerThreadPool.wait_for_task_completion(j[0])
		_far_jobs.erase(loc)
		if _far_wanted(loc) and not j[1].is_empty():  # recheck: the focus moved while it was made
			var fm := _far_mesh_node(loc, j[1][0])
			_far[loc] = fm
			add_child(fm)
			fm.visible = true
		break
	while _far_build_i < _far_build_q.size() and _far_jobs.size() < 2:
		var loc: Vector2i = _far_build_q[_far_build_i]
		_far_build_i += 1
		if not _far_build_pending.has(loc):
			continue
		_far_build_pending.erase(loc)
		if _far_jobs.has(loc) or not _far_wanted(loc):
			continue
		var out := []
		_far_jobs[loc] = [WorkerThreadPool.add_task(func(): out.append(_far_mesh_arrays(loc)), false, "terrain far mesh"), out]
	if _far_build_i >= _far_build_q.size():
		_far_build_q.clear()
		_far_build_i = 0

# Load the regions within `radius` of p (rect distance), drop those beyond radius + REGION_HYST.
func stream(p: Vector2):
	if t3d == null:
		if _web:
			_web.stream_now(p)
		return
	if p.distance_to(_stream_at) < 64.0:
		return
	_stream_at = p
	if _slots:
		# Replan from the regions actually loaded. A queued drop may now
		# be under the rider, and a queued load may need to run immediately.
		_slot_q.clear()
	var changed := false
	var b39 := not PerfTelemetry.b39_off
	var added: Array[Vector2i] = []
	var drops := []  # b39: [region, distance] past radius + REGION_HYST
	if _aer_ready:
		var tp := Time.get_ticks_usec()
		for loc: Vector2i in _locs:
			var rr := Rect2(Vector2(loc) * _reg_m, Vector2.ONE * _reg_m)
			if not _is_on(loc) and p.distance_to(p.clamp(rr.position, rr.end)) < radius + REGION_HYST:
				_aerial_prefetch(loc)
		PerfTelemetry.add(&"terrain_prefetch", Time.get_ticks_usec() - tp)
	for loc: Vector2i in _locs:
		var r := Rect2(Vector2(loc) * _reg_m, Vector2.ONE * _reg_m)
		var d := p.distance_to(p.clamp(r.position, r.end))
		var on: bool = _is_on(loc)
		var fm: MeshInstance3D = _far.get(loc)
		if _slots:  # b40 HITCH2: a region within radius may still be queued: its far mesh stays until it is live
			if on and fm:
				fm.visible = false
			elif not on and d < FAR_END + REGION_HYST:
				if fm:
					fm.visible = true
				elif d >= radius:
					_far_mesh_request(loc)
			elif fm and d > FAR_END + 2.0 * REGION_HYST:
				fm.queue_free()
				_far.erase(loc)
		elif (on or d < radius) and fm:
			fm.visible = false
		elif not on and d < FAR_END + REGION_HYST and d >= radius:
			if fm == null:
				_far_mesh_request(loc)
			else:
				fm.visible = true
		elif fm and d > FAR_END + 2.0 * REGION_HYST:
			fm.queue_free()
			_far.erase(loc)
		if not on and d < radius + PREP_AHEAD and not _prep_task.has(loc) and not _web:
			_region_maps_start(loc, t3d.get_region_size())
		elif d > radius + REGION_HYST + PREP_AHEAD and _prep_task.has(loc):
			WorkerThreadPool.wait_for_task_completion(_prep_task[loc])  # long finished by now
			_prep_task.erase(loc)
			_prep_mx.lock()
			_prep.erase(loc)  # passed by without loading: drop the 0.5 MB of maps (prefetched again when it comes back)
			_prep_mx.unlock()
		if _slots:
			if d < radius and not on:
				_slot_want(loc, true, d)
			elif d > radius + REGION_HYST and on:
				_slot_want(loc, false, d)
			continue
		if d < radius and not on:
			var tr := Time.get_ticks_usec()
			var reg = ClassDB.instantiate("Terrain3DRegion")
			var rs: int = t3d.get_region_size()
			reg.set_region_size(rs)
			reg.set_vertex_spacing(px)
			reg.set_location(loc)
			var maps := _region_maps_take(loc, rs)
			reg.set_height_map(maps[0])
			if maps[1] != null:
				reg.set_control_map(maps[1])
			if _aer_on:
				var im: Image = _aerial_ready_map(loc) if b39 else null
				if im:  # b39: its aerial colour map is already made (prefetched at radius + REGION_HYST): no later update
					reg.set_color_map(im)
				else:
					if _flat.get_width() != rs:
						_flat.resize(rs, rs, Image.INTERPOLATE_NEAREST)
					reg.set_color_map(_flat)
					_col_wait[loc] = true
			reg.sanitize_maps()
			reg.calc_height_range()
			t3d.data.add_region(reg, false)
			_active_regions[loc] = true
			added.append(loc)
			changed = true
			PerfTelemetry.add(&"terrain_region", Time.get_ticks_usec() - tr)
		elif d > radius + REGION_HYST and on:
			if b39:
				drops.append([loc, d])
				continue
			_region_drop(loc, d, fm)
			changed = true
	if _slots:
		_slot_plan()
	# b39: every region set change rebuilds all three of Terrain3D's map arrays (update_maps(.., true): 40-80 ms on the M1,
	# 335 ms once on a cold start). A region past the hysteresis now goes with the next load (one rebuild for both), or on
	# its own only once it is a whole REGION_HYST further out.
	for e in drops:
		if not added.is_empty() or e[1] > radius + 2.0 * REGION_HYST:
			_region_drop(e[0], e[1], _far.get(e[0]))
			changed = true
	if changed:
		var tu := Time.get_ticks_usec()
		_mark_live_cuts(true)  # this upload takes every loaded region's maps again
		t3d.data.update_maps(3, true, false)
		_mark_live_cuts(false)
		PerfTelemetry.add(&"terrain_maps", Time.get_ticks_usec() - tu)
		# A changed set of regions makes Terrain3D build its collision during that upload, from the maps with the openings.
		for loc in _hole_offsets:
			if _active_regions.has(loc):
				_collide_rebuild()
				break
	_foundation_stream(p)

func _region_drop(loc: Vector2i, d: float, fm: MeshInstance3D):
	t3d.data.remove_regionl(loc, false)
	_active_regions.erase(loc)
	_cut_ground.erase(loc)
	_aerial_drop(loc)
	if d < FAR_END + REGION_HYST:
		if fm == null:
			_far_mesh_request(loc)
		else:
			fm.visible = true

# b39: region loc's finished aerial colour map, or null (still building / not started / no aerial).
func _aerial_ready_map(loc: Vector2i) -> Image:
	if not _aer_ready:
		return null
	if _col_task.has(loc):
		if not WorkerThreadPool.is_task_completed(_col_task[loc]):
			return null
		WorkerThreadPool.wait_for_task_completion(_col_task[loc])
		_col_task.erase(loc)
	_ax.mx.lock()
	var im: Image = _ax.col.get(loc)
	_ax.mx.unlock()
	return im

# Prototype only: call once with at most 128 isolated lots after all their plans
# are approved. Retain only compact specs for distant regions; synthesize their
# one mesh/collider and 8 m contact triangles when that region streams in. The
# source heightfield remains untouched. The placement hook must separately
# reject aprons that touch protected roads/trails/neighbours before registration.
func install_foundation_patches(specs: Array):
	assert(specs.size() <= FOUNDATION_PROTOTYPE_LIMIT)
	assert(_foundation_specs.is_empty())
	for id in specs.size():
		var spec: Dictionary = specs[id]
		var polygon: PackedVector2Array = spec.polygon
		var apron: float = float(spec.get("apron_m", 1.5))
		var issue: String = Foundation.patch_geometry_issue(polygon, apron)
		if not issue.is_empty():
			_foundation_apron_rejections[id] = issue
			apron = 0.0
		var centre := Vector2.ZERO
		for q in polygon:
			centre += q
		centre /= polygon.size()
		var loc := Vector2i(floori(centre.x / _reg_m), floori(centre.y / _reg_m))
		_foundation_specs.get_or_add(loc, []).append({"id": id, "polygon": polygon,
			"pad_y": float(spec.pad_y), "apron_m": apron})
		var lo := Vector2.INF
		var hi := -Vector2.INF
		for q in polygon:
			lo = lo.min(q)
			hi = hi.max(q)
		for xi in range(floori((lo.x - apron) / FOUNDATION_CELL_M), floori((hi.x + apron) / FOUNDATION_CELL_M) + 1):
			for zi in range(floori((lo.y - apron) / FOUNDATION_CELL_M), floori((hi.y + apron) / FOUNDATION_CELL_M) + 1):
				_foundation_specs_cells.get_or_add(Vector2i(xi, zi), []).append(id)
	_foundation_stream(_stream_at if _stream_at.is_finite() else focus0, 1 << 20)

func _foundation_build_region(loc: Vector2i) -> PackedVector3Array:
	var all_faces := PackedVector3Array()
	var keys := {}
	var local := {}  # 8 m key -> this region's surface triangles there (published below in one locked step)
	for spec in _foundation_specs[loc]:
		var patch: Dictionary = Foundation.raised_patch(spec.polygon, spec.pad_y, _base_height,
			float(spec.apron_m), 1.0)
		all_faces.append_array(patch.surface)
		all_faces.append_array(patch.walls)
		for i in range(0, patch.surface.size(), 3):
			var tri: Array = [patch.surface[i], patch.surface[i + 1], patch.surface[i + 2]]
			var lo := Vector2(minf(tri[0].x, minf(tri[1].x, tri[2].x)), minf(tri[0].z, minf(tri[1].z, tri[2].z)))
			var hi := Vector2(maxf(tri[0].x, maxf(tri[1].x, tri[2].x)), maxf(tri[0].z, maxf(tri[1].z, tri[2].z)))
			for xi in range(floori(lo.x / FOUNDATION_CELL_M), floori(hi.x / FOUNDATION_CELL_M) + 1):
				for zi in range(floori(lo.y / FOUNDATION_CELL_M), floori(hi.y / FOUNDATION_CELL_M) + 1):
					var key := Vector2i(xi, zi)
					local.get_or_add(key, []).append(tri)
					keys[key] = true
	_foundation_mx.lock()
	for key in local:
		_foundation_cells.get_or_add(key, {})[loc] = local[key]
	_foundation_mx.unlock()
	_foundation_region_cells[loc] = keys.keys()
	_foundation_faces[loc] = all_faces
	return all_faces

# b33 (Deck): a region's foundation mesh + concave collider (SurfaceTool normals, set_faces BVH) is one main-thread job of
# 10-35 ms; several regions entering range on one tick stacked into one hitch ("terrain" 33 ms at (-536, -314) on the
# route). In play one region is built a tick (they come in 512 m ahead, REGION_HYST); install builds them all.
var _found_pending := false
func _foundation_stream(p: Vector2, max_builds := 1):
	var t0 := Time.get_ticks_usec()
	var built := 0
	_found_pending = false
	for loc in _foundation_specs:
		var r := Rect2(Vector2(loc) * _reg_m, Vector2.ONE * _reg_m)
		var near := p.distance_to(p.clamp(r.position, r.end)) < radius + REGION_HYST
		if near and not _foundation_nodes.has(loc) and built >= max_builds:
			_found_pending = true  # _terrain_tick finishes it on the next ticks (stream() only runs every 64 m)
			continue
		if near and not _foundation_nodes.has(loc):
			built += 1
			var at := Vector3(loc.x * _reg_m, 0, loc.y * _reg_m)
			var faces: PackedVector3Array = _foundation_build_region(loc)
			var local_faces := PackedVector3Array()
			local_faces.resize(faces.size())
			for i in faces.size():
				local_faces[i] = faces[i] - at
			var holder := Node3D.new()
			holder.name = "foundation_%d_%d" % [loc.x, loc.y]
			holder.position = at
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for vertex in local_faces:
				st.add_vertex(vertex)
			st.generate_normals()
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			if _foundation_material == null:
				_foundation_material = StandardMaterial3D.new()
				_foundation_material.albedo_color = Color("#8C8B86")
				_foundation_material.roughness = 1.0
				_foundation_material.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.material_override = _foundation_material
			mi.name = "foundation_visual"
			holder.add_child(mi)
			var body := StaticBody3D.new()
			body.name = "foundation_collision"
			var cs := CollisionShape3D.new()
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(local_faces)
			shape.backface_collision = true
			cs.shape = shape
			body.add_child(cs)
			holder.add_child(body)
			add_child(holder)
			_foundation_nodes[loc] = holder
		elif not near and _foundation_nodes.has(loc):
			_foundation_nodes[loc].queue_free()
			_foundation_nodes.erase(loc)
			_foundation_faces.erase(loc)
			_foundation_mx.lock()
			for key in _foundation_region_cells.get(loc, []):
				_foundation_cells[key].erase(loc)
				if _foundation_cells[key].is_empty():
					_foundation_cells.erase(key)
			_foundation_mx.unlock()
			_foundation_region_cells.erase(loc)
	if built > 0:
		PerfTelemetry.add(&"terrain_found", Time.get_ticks_usec() - t0)

func _physics_process(_dt):
	var pt := Time.get_ticks_usec()
	_terrain_tick()
	PerfTelemetry.add(&"terrain", Time.get_ticks_usec() - pt)

func _terrain_tick():
	if _aer_on and (t3d or _web):
		var ta := Time.get_ticks_usec()
		_aerial_poll()
		PerfTelemetry.add(&"terrain_aerial", Time.get_ticks_usec() - ta)
	if _web:
		var world := get_parent()
		var main_node := world.get_parent() if world else null
		var cs = main_node.get("cutscenes") if main_node else null
		var extra: Array = world.get("stream_extra") if world and world.get("stream_extra") is Array else []
		var use_cam: bool = (cs != null and cs.has_method("active") and cs.active()) or not extra.is_empty()
		var active_cam := get_viewport().get_camera_3d() if use_cam and get_viewport() else null
		if active_cam:
			_web_at = Vector2(active_cam.global_position.x, active_cam.global_position.z)
		else:
			var wf := get_tree().get_nodes_in_group("collide_focus")
			if wf:
				_web_at = Vector2(wf[0].global_position.x, wf[0].global_position.z)
		_web.update(_web_at, extra)
	if cam:
		if cam.current:  # belt and braces: the proxy never renders
			cam.clear_current(false)
		var f := get_tree().get_nodes_in_group("collide_focus")
		if f:
			cam.global_position = f[0].global_position
		stream(Vector2(cam.global_position.x, cam.global_position.z))
	if _slots and not _slot_q.is_empty():
		_slot_pump(SLOT_MS)
	if _found_pending and _stream_at.is_finite():
		_foundation_stream(_stream_at)
	var tf := Time.get_ticks_usec()
	_far_mesh_step()
	PerfTelemetry.add(&"terrain_far", Time.get_ticks_usec() - tf)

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

# Cut a hole (Terrain3D only) over rotated rects, each [center/yaw, half extents (m)]; one map update for all of them.
# ponytail: the fallback path keeps its ground there; the glb's own terrain sits on top.
func hole(xf: Transform3D, half: Vector2): holes([[xf, half]])

func holes(rects: Array):
	if t3d == null:
		for r in rects if _web else []:
			_web.add_hole(r[0], r[1])
		return
	var affected := {}
	for r in rects:
		_holes.append(r)
		for loc in _cut(r[0], r[1]): affected[loc] = true
	if _slots:  # b40 HITCH2: only the cut regions' control layers (a full rebuild is every slot: ~35 ms on the Deck)
		if _slot_ready:
			var regs := []
			for loc in affected:
				if _active_regions.has(loc):
					regs.append(_slot_regs[loc])
					_mark_cuts(_slot_regs[loc], _hole_offsets[loc], true)
			_slot_publish(regs, 1)
			for loc in affected:
				if _active_regions.has(loc): _mark_cuts(_slot_regs[loc], _hole_offsets[loc], false)
	else:
		_mark_live_cuts(true)
		t3d.data.update_maps(1, true, false)  # 1 = TYPE_CONTROL
		_mark_live_cuts(false)
	_collide_rebuild()

# Terrain3D's dynamic collision builds its shapes round the camera on the frames after a region loads and does not
# rebuild them for a control-map change: shapes made before a hole() (the falls: the build yields to the loading bar
# after the start ring loads) kept the uncut heightmap, an invisible floor 2-4.5 m over the falls pool until the
# camera crossed a shape cell (the title camera never does). Rebuild after every cut.
func _collide_rebuild():
	var c = t3d.get_collision() if t3d else null
	if not c or not c.is_enabled():
		return
	if _slots:
		# During long jumps the proxy still points to the old ring until
		# Terrain3D's next tick. Rebuilding there would turn every blank
		# (all-hole) slot into a shape with an invalid height range. The
		# native dynamic collider rebuilds when it snaps to the new ring.
		var snapped: Vector3 = t3d.get_snapped_position()
		if Vector2(snapped.x, snapped.z).distance_to(_stream_at) > SLOT_SYNC_M:
			return
	c.update(true)

# A cut cell is drawn as an opening, but its solid ground lies far down instead of missing. Terrain3D gives a missing cell
# the height "not a number", and the physics engine works on those triangles all the same: about 40 warnings in every
# frame near the falls, each written to the log. The graphics card keeps the opening: it got its copy of the maps before.
# drawn: put the openings and the surveyed heights under them back for the next upload.
const SUNK_Y := -90.0
var _cut_ground := {}  # Vector2i region -> surveyed heights of its cut cells, in _hole_offsets order, while they are sunk
func _mark_cuts(reg, offsets: PackedInt32Array, drawn: bool):
	var control: Image = reg.get_control_map()
	var heights: Image = reg.get_height_map()
	if control == null or heights == null or heights.get_format() != Image.FORMAT_RF: return
	var bits := control.get_data()
	var ground := heights.get_data()
	var loc: Vector2i = reg.get_location()
	var surveyed: PackedFloat32Array = _cut_ground.get(loc, PackedFloat32Array())
	if drawn:
		for o in offsets: bits[o] |= 4
		for i in surveyed.size(): ground.encode_float(offsets[i], surveyed[i])  # a later cut only adds cells at the end
		_cut_ground.erase(loc)
	else:
		surveyed.resize(offsets.size())
		for i in offsets.size(): surveyed[i] = ground.decode_float(offsets[i])  # all first: two cuts can share a cell
		for o in offsets:
			bits[o] &= 251
			ground.encode_float(o, SUNK_Y)
		_cut_ground[loc] = surveyed
	control.set_data(control.get_width(), control.get_height(), false, Image.FORMAT_RF, bits)
	heights.set_data(heights.get_width(), heights.get_height(), false, Image.FORMAT_RF, ground)

# The same for every loaded region with a cut, where regions come and go (below High: no resident slots).
func _mark_live_cuts(drawn: bool):
	for loc in _hole_offsets:
		if _active_regions.has(loc): _mark_cuts(t3d.data.get_region(loc), _hole_offsets[loc], drawn)

# The ground is cut away here: height() still gives the old surface, something else is drawn and stood on.
func opened(x: float, z: float) -> bool:
	return _hole_cells.has(Vector2i(roundi(x / px), roundi(z / px)))

func _cut(xf: Transform3D, half: Vector2) -> Array:
	var touched := {}
	var size: int = t3d.get_region_size()
	# Control cells lie on the world grid. Sampling a rotated local grid skipped
	# cells and left invisible collision islands inside the Falls gorge.
	var minimum := Vector2.INF
	var maximum := -Vector2.INF
	for x in [-half.x,half.x]:
		for z in [-half.y,half.y]:
			var q: Vector3 = xf * Vector3(x,0,z)
			minimum=minimum.min(Vector2(q.x,q.z))
			maximum=maximum.max(Vector2(q.x,q.z))
	var inverse := xf.affine_inverse()
	for ix in range(floori(minimum.x/px)-1,ceili(maximum.x/px)+2):
		for iz in range(floori(minimum.y/px)-1,ceili(maximum.y/px)+2):
			var p := Vector3(ix*px,0,iz*px)
			var local: Vector3 = inverse*p
			if absf(local.x)>half.x+px*.25 or absf(local.z)>half.y+px*.25: continue
			var loc := Vector2i(floori(p.x/_reg_m),floori(p.z/_reg_m))
			if not _hole_offsets.has(loc):
				_hole_offsets[loc] = PackedInt32Array()
			var cell := Vector2i(ix, iz) - loc * size
			_hole_offsets[loc].append(4 * (cell.y * size + cell.x))
			_hole_cells[Vector2i(ix, iz)] = true
			touched[loc] = true
			if _active_regions.has(loc) and t3d.data.has_region(loc):
				t3d.data.set_control_hole(p, true)
	return touched.keys()

# Season tint of layer i (multiplier on its painted texture), with the weather's snow dusting (0..1).
func tint(i: int, season: String, snow := 0.0) -> Color:
	var mul: Color = SEASON_MUL.get(season, SEASON_MUL.summer)[i]
	var avg: Color = MATS[i][0] * mul
	return mul.lerp(Color(SNOW.r / avg.r, SNOW.g / avg.g, SNOW.b / avg.b), clampf(snow, 0.0, 1.0) * (0.6 if i == 4 else 0.8))

# What the lawn's texture is really multiplied with, for a mesh that must look like the lawn beside it (Falls Park): the tint
# array below reaches Terrain3D's shader as a PackedColorArray, and Godot turns those from sRGB to linear on the way.
func lawn_light(season: String, snow := 0.0) -> Vector3:
	var gain := AERIAL_GAIN if _aer_on else 1.0
	var c := tint(0, season, snow)
	c = Color(c.r * gain, c.g * gain, c.b * gain).srgb_to_linear()
	return Vector3(c.r, c.g, c.b) / gain

func apply_season(season: String, snow := 0.0):
	if _web:
		_web.apply_season(season, snow)
	if t3d and t3d.assets and t3d.material:
		# Terrain3D 1.0.2 runs _update_texture_arrays and resets the
		# checkered shader on every per-asset setting_changed signal.
		# Changing the weather only needs the existing shader's tint array.
		# Leave the shared texture resources in their authored state.
		var colors: PackedColorArray = t3d.assets.get_texture_colors()
		var gain := AERIAL_GAIN if _aer_on else 1.0
		for i in mini(MATS.size(),colors.size()):
			var tc := tint(i,season,snow)
			colors[i] = Color(tc.r*gain,tc.g*gain,tc.b*gain,tc.a)
		RenderingServer.material_set_param(t3d.material.get_material_rid(),&"_texture_color_array",colors)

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
			var small := _half
			var m0 := n * n * 4 if small else 0
			var sz := n / 2 if small else n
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

# --- b40 HITCH2: resident region slots ------------------------------------------------------------------------------
# Every change to Terrain3D's region set rebuilds all three of its map texture arrays from every loaded region
# (Terrain3DData.update_maps: the region map is dirty, so all layers are re-created and re-uploaded): 40-50 ms on the
# Deck at Ultra (~70 regions in the 4 km radius), every time a row of regions streamed in or out. Here every map region
# is added once, at load, as a slot with shared blank maps (all-hole control: draws nothing, like no region; zero
# height; flat colour), so the set never changes. Streaming a region in swaps its real maps into its slot and
# publishes only that slot's layers (update_maps(.., false) with the region marked edited: one texture layer update
# each, ~2 ms a region on the Deck); streaming out swaps the blanks back. The swaps are queued and run under SLOT_MS a
# physics tick (a region at the 4 km edge is past the camera's far plane); a teleport / the loading screen runs them all.
# Memory: the map arrays hold every slot (437 regions: ~450 MB of VRAM on the Deck, against ~110 MB for the ~70 live
# ones); main memory only holds the live regions' maps (the blanks are shared). On by default on the Steam Deck at the
# tiers with a >= 2 km terrain radius (Ultra / High); -- --t3d-slots forces it on elsewhere, -- --no-t3d-slots or
# -- --hitch2-off off.
const SLOT_MS := 2.0
const SLOT_SYNC_M := 1100.0  # a wanted region this near (a teleport, the first ring) is swapped in at once
var _slots := false
var _slot_ready := false   # the map arrays were built once (the first publish is the one full rebuild)
var _slot_regs := {}       # Vector2i -> Terrain3DRegion (every map region)
var _slot_q := []          # [loc, live?, distance] swaps still to do
var _slot_blank := []      # [height, control, colour] shared blank maps
var _slot_sync := false

func _slots_wanted() -> bool:
	var args := OS.get_cmdline_user_args()
	if "--hitch2-off" in args or "--no-t3d-slots" in args or server or t3d == null:
		return false
	# b40: Bennett chose desktop High / Ultra too (removes their 40-80 ms region rebuilds; ~0.2-0.4 GB more VRAM); not on phones.
	return "--t3d-slots" in args or (radius >= 2000.0 and not OS.has_feature("mobile"))

func _slots_init(rs: int):
	_slots = _slots_wanted()
	if not _slots:
		return
	var t0 := Time.get_ticks_usec()
	var h := Image.create_empty(rs, rs, false, Image.FORMAT_RF)
	var bits := PackedByteArray()
	bits.resize(4)
	bits.encode_u32(0, (1 << 27) | 4)  # Terrain3D control: base texture 1, hole bit (2): nothing drawn, no collision
	var c := Image.create_empty(rs, rs, false, Image.FORMAT_RF)
	c.fill(Color(bits.decode_float(0), 0.0, 0.0))
	var col := Image.create_empty(rs, rs, false, Image.FORMAT_RGBA8)
	col.fill(Color(1, 1, 1, 0.5))
	col.generate_mipmaps()
	_slot_blank = [h, c, col]
	# set_height_map scans every pixel to calculate its range. All blank slots
	# share the same zero map, so validate it once and copy that native state.
	# Each region still gets its own mutable instances dictionary and location;
	# real streamed maps replace these shared immutable blanks as before.
	var prototype = ClassDB.instantiate("Terrain3DRegion")
	prototype.set_region_size(rs)
	prototype.set_vertex_spacing(px)
	prototype.set_height_map(h)
	prototype.set_control_map(c)
	prototype.set_color_map(col)
	var blank: Dictionary = prototype.get_data()
	for loc: Vector2i in _locs:
		var reg = ClassDB.instantiate("Terrain3DRegion")
		blank.instances = {}
		reg.set_data(blank)
		reg.set_location(loc)
		if t3d.data.add_region(reg, false) == OK:
			_slot_regs[loc] = reg
	PerfTelemetry.add(&"terrain_slots_init", Time.get_ticks_usec() - t0)

func _is_on(loc: Vector2i) -> bool:
	return _active_regions.has(loc) if _slots else t3d.data.has_region(loc)

func _slot_want(loc: Vector2i, live: bool, d: float):
	if not _slot_regs.has(loc):
		return
	_slot_q.append([loc, live, d])
	if live and d < SLOT_SYNC_M:
		_slot_sync = true

func _slot_plan():  # nearest swaps-in first, then the blanks; everything now under the loading screen / a teleport
	_slot_q.sort_custom(func(a, b): return a[1] and not b[1] or (a[1] == b[1] and a[2] < b[2]))
	if _slot_sync or not _slot_ready:
		_slot_sync = false
		_slot_pump(-1.0)

func _slot_pump(budget_ms: float):
	var t0 := Time.get_ticks_usec()
	var rs: int = t3d.get_region_size()
	var regs := []
	var cut_locs := {}
	var i := 0
	while i < _slot_q.size():
		if budget_ms >= 0.0 and not regs.is_empty() and Time.get_ticks_usec() - t0 > budget_ms * 1000.0:
			break
		var e: Array = _slot_q[i]
		var loc: Vector2i = e[0]
		var reg = _slot_regs[loc]
		if e[1] == _active_regions.has(loc):
			_slot_q.remove_at(i)
			continue
		if e[1]:
			if budget_ms >= 0.0 and _prep_task.has(loc) and not WorkerThreadPool.is_task_completed(_prep_task[loc]):
				i += 1  # its maps are still being made: the next one (never wait in play)
				continue
			var maps := _region_maps_take(loc, rs)
			reg.set_height_map(maps[0])
			reg.set_control_map(maps[1] if maps[1] != null else Image.create_empty(rs, rs, false, Image.FORMAT_RF))
			var im: Image = _aerial_ready_map(loc) if _aer_on else null
			if im:
				reg.set_color_map(im)
			elif _aer_on:
				if _flat.get_width() != rs:
					_flat.resize(rs, rs, Image.INTERPOLATE_NEAREST)
				reg.set_color_map(_flat)
				_col_wait[loc] = true
			else:
				reg.set_color_map(Image.create_empty(rs, rs, true, Image.FORMAT_RGBA8))
			_active_regions[loc] = true
			cut_locs[loc] = true
			var fm: MeshInstance3D = _far.get(loc)
			if fm:
				fm.visible = false
		else:
			reg.set_height_map(_slot_blank[0])
			reg.set_control_map(_slot_blank[1])
			reg.set_color_map(_slot_blank[2])
			_active_regions.erase(loc)
			_aerial_drop(loc)
			var r := Rect2(Vector2(loc) * _reg_m, Vector2.ONE * _reg_m)
			var d := _stream_at.distance_to(_stream_at.clamp(r.position, r.end))
			if d < FAR_END + REGION_HYST:
				if _far.has(loc):
					_far[loc].visible = true
				else:
					_far_mesh_request(loc)
		regs.append(reg)
		_slot_q.remove_at(i)
	if regs.is_empty() and _slot_ready:
		return
	var cut := false
	for loc in cut_locs:
		if _hole_offsets.has(loc):
			cut = true
			break
	var tu := Time.get_ticks_usec()
	_slot_publish(regs, 3)
	for loc in cut_locs:
		if _hole_offsets.has(loc): _mark_cuts(_slot_regs[loc], _hole_offsets[loc], false)
	PerfTelemetry.add(&"terrain_maps", Time.get_ticks_usec() - tu)
	if cut or budget_ms < 0.0:  # a teleport / first ring: the dynamic collision re-reads the swapped-in heights
		_collide_rebuild()
	PerfTelemetry.add(&"terrain_slot", Time.get_ticks_usec() - t0)

# Whenever heights change, the plugin reads its meshes' boxes back from the graphics card, and the game waits for that
# until the drawing thread is done: a hitch at every new stretch of ground on a Steam Deck. The boxes are made once
# instead, tall enough for every height on the map.
func _tall_boxes():
	t3d.data.calc_height_range(false)
	t3d.cull_margin = absf(float(meta.rel_max)) + absf(float(meta.rel_min))
	for c in t3d.data.get_signal_connection_list("height_maps_changed"):
		if c.callable.get_object() == t3d: t3d.data.disconnect("height_maps_changed", c.callable)

func _slot_publish(regs: Array, map_type: int):  # those regions' layers only (the first call: the one full build)
	if not _slot_ready:
		_slot_ready = true
		t3d.data.update_maps(3, true, false)
		_tall_boxes()
		return
	if regs.is_empty():
		return
	for reg in regs:
		reg.set_edited(true)
	t3d.data.update_maps(map_type, false, false)
	for reg in regs:
		reg.set_edited(false)
