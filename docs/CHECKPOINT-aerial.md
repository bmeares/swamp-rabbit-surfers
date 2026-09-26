# Checkpoint: aerial colour layer (2026-09-26)

Bennett: "I have requested high-quality aerial imagery from the city. In the interim, use the SC aerial photography
layer used in the Bike Walk Greenville app as the satellite layer. It really needs a boost in saturation."

Done in new files only; `terrain.gd`, `world_builder.gd` and `map_screen.gd` are untouched. Their changes are
written out below, ready to paste.

## What was made

`python3 tools/bwg/export_aerial.py` (about 2.5 min on the first run, 25 s from the tile cache; `--grade` regrades from
the raw PNGs in 25 s; `--selftest` runs only the reprojection self-test):

| file | grid | size |
|---|---|---|
| `game/data/aerial_8m.png` + `.json` + `.png.import` | 3063 x 3562, 8 m, **exactly the canopy_8m grid** (top-left -12492, -17492) | 19.7 MB |
| `game/data/aerial_2m_core.png` + `.json` + `.png.import` | 1832 x 1668, 2 m, top-left -2188, -2172 (lat 34.835..34.865, lon -82.425..-82.385 snapped out to the 8 m grid, 4:1 aligned) | 5.2 MB |
| `assets-src/aerial/aerial_8m_raw.png`, `aerial_2m_core_raw.png` | the same grids, **ungraded** (gitignored) | 23.6 MB, 6.7 MB |
| `assets-src/aerial/tiles/sc/{z}/{y}/{x}.jpg` | 4,110 tiles cached (gitignored: `.gitignore` line `assets-src/aerial/tiles/`) | 104 MB |
| `assets-src/aerial/crops/*.png` | raw vs graded review crops, `verify_*.png` registration crops | |
| `assets-src/aerial/report.json`, `*_imagery.json` | run report (tile ranges, self-test, registration) | |

The game PNGs total **24.9 MB** (limit 30). Sidecars follow `canopy_8m.json`'s schema (`file`, `format`, `top_left_x_m`,
`top_left_z_m`, `px_m`, `cols`, `rows`, `bytes` = decoded RGB8 size, `source`), plus `png_bytes`, `attribution`,
`graded`, `ungraded`, `imagery` (tile ranges, counts) and `grading` (every setting). Pixel (i, j) centre is at
top_left + (i + 0.5, j + 0.5) * px_m, north row first, like the heightmap and canopy rasters.

The `.png.import` files use Godot's **Image** importer (`importer="image"`), so `load("res://data/aerial_8m.png")`
returns an `Image` (RGB8). A texture import would go through the project's 2048 px `size_limit` and VRAM compression.
Checked headless with Godot 4.7.2 and a fresh XDG_DATA_HOME in a scratch project: 3063 x 3562 RGB8, 285 ms to load.

### Tiles

- Zoom 16 (1.96 m/px on the ground): x 17741..17792, y 25956..26015, **3,120 tiles**. This covers the full canopy_8m
  box (x -12.5..12.0 km, z -17.5..11.0 km), which is a little larger than the road extent.
- Zoom 18 (0.49 m/px): x 71050..71082, y 103953..103982, **990 tiles** for the core.
- All 4,110 came from SC with **0 gaps, 0 failures and 0 USGS fallbacks**. The script stayed polite: 8 concurrent
  requests, 6 tries with exponential backoff on 429/5xx or a timeout, a `.404` marker per missing tile, and every tile
  cached on disk so later runs make no requests.
- The URL order is `/{z}/{y}/{x}`. This was checked on the Liberty Bridge tile (`sc/18/103972/71069`).

### Reprojection

For every output pixel, the script converts the game TM (the `data/geo/frame.json` projection: `+proj=tmerc
+lat_0=34.84545 +lon_0=-82.40113`, WGS84, X east, Z = -northing) to lon/lat (pyproj), then to Web Mercator global
pixels (`((lon + 180) / 360 * 256 * 2^z, (1 - asinh(tan(lat)) / pi) / 2 * 256 * 2^z)`), then samples the tile mosaic.
The exact pyproj values sit on a 64 m lattice with a bicubic spline between them. Each output pixel is the area mean
of 4 x 4 bilinear subsamples, so this is a real downsample, not a point sample.

Self-test (`--selftest`, runs on every export):

| check | max error |
|---|---|
| Mercator formula vs pyproj EPSG:3857, z16 / z18 | 2.3e-9 m |
| spline vs exact pyproj, world z16 / core z18 (the 5 intersections + 2,000 random points) | 1.1e-8 / 1.5e-8 m |
| lat/lon -> game XZ -> grid pixel -> back | 0.0 m |

Checked against county centrelines (`data/geo/streets.geojson`) at 5 low-rise intersections. Each crop is 50 m at
8 px/m with a 5 m grid, rendered through the same pipeline from the z18 tiles
(`assets-src/aerial/crops/verify_1..5.png`). The number is the distance from each centreline to the middle of its
paved band, read by eye, worse of the two streets:

| intersection | game x, z | offset |
|---|---|---|
| Mulberry St & Pinckney St | -706.0, -1623.3 | ~1.5 m |
| Beech St & Cook St | -1077.1, -1692.9 | ~1.0 m |
| Briar St & Wakefield St | 234.9, 750.8 | ~1.0 m |
| Dunbar St & Green Ave | -968.6, 832.2 | ~1.0 m |
| King St & Pine St | -1014.1, -1622.1 | ~1.0 m |

All five are under 3 m. Reading precision is about 0.5 m. Two caveats:

- **The number is read by eye.** I also tried two automated measures: normalised cross-correlation of a road mask
  against how pavement-like the imagery looks, and mirror symmetry of the cross-street profile. Yards, parked cars
  and shade swung both of them between 0.75 and 12 m on crops that plainly read about 1 m, so neither is used.
- **Tall downtown buildings lean** because the imagery is not a true ortho (roofs are displaced from their
  footprints). Downtown intersections are therefore not a fair registration test; they read about 2-3 m by eye.

## Grading (`GRADE` in the script; all values are also in each sidecar's `grading`)

**The RFA flight is leaf-off.** It was flown in late winter: bare grey-brown woods, dormant tan lawns and a blue haze.
Boosting saturation alone made Paris Mountain a tan desert again, which is the very complaint in
docs/CHECKPOINT-terrain.md. So the grade does more than boost saturation, in OKLab:

1. **Haze out.** Per-channel levels at the 0.4 / 99.8 percentiles, mapped to 0.03..0.96, gamma 1.08. Then the mean
   a/b of the greys (chroma < 0.035) is subtracted, so asphalt and concrete start neutral.
2. **Saturation +50 %.** OKLab chroma x 1.5, soft-limited by tanh above 0.11 toward 0.20, so nothing blows out.
   Yellow-green to green hues (h 90..175) get x 1.2 more, and olive/straw hues are pulled 10 degrees toward green.
   Both touch only real colour (chroma > ~0.035), never the greys.
3. **Summer paint from data.** Colours come from game/data/canopy_8m (NLCD class, canopy %) and world.json:
   - canopy weight = smoothstep(canopy, 15 %, 70 %) x 0.8, toward deciduous #587F38, evergreen #335A40 and
     mixed/riparian #4B7239;
   - shrub #728540 (0.55);
   - dormant grass only (warm straw/olive hue with real chroma) in pasture #9FA25A (0.45) and developed/lawn #869C4C
     (0.42);
   - world.json parks: turf, even pale sod, to lawn green (0.6);
   - water (NLCD 11, world.json water, the Reedy 12 m wide): teal #4E8C8E (0.75).

   Lightness moves to the target but keeps the imagery's relative shading (ratio^0.3, clamped 0.6..1.35). Bright
   pixels (L 0.66..0.8: roofs, concrete, roads under partial canopy) are protected. At 2 m, the canopy paint
   follows textured crown pixels (local L std 0.015..0.05, floor 0.35), so the 30 m NLCD footprint does not smear
   green over roofs.
4. **Warm greys and filmic curve.**
   - Near-neutrals get +(0.005, 0.016) a/b: warm slate asphalt and cream concrete, never orange.
   - Filmic curve: toe lift 0.16, so baked shadows read as colour rather than black; mid contrast 1.1 around L 0.55;
     soft shoulder from 0.86, so white roofs never clip.
   - Split tone: shadows toward teal/blue (-0.006, -0.014), highlights toward cream (0.002, 0.014).
5. **Painterly.**
   - Two passes of bilateral smoothing in OKLab (8 m: d 5, sigma 0.06 / 1.5 px; 2 m: d 9, 0.06 / 3 px).
   - On the core, pyrMeanShift (3 px, 12) blended 50 %, for flat painted patches.
   - Soft posterisation: L in 24 steps, a/b in 0.016 steps, mixed at 45 %.

**Crops looked at** (raw | graded, `assets-src/aerial/crops/`, iterated 7 times): falls_park, main_st,
neighbourhood_north_main, village_west_greenville, unity_park, cleveland_park, neighbourhood_west_end, downtown_world
(6 km, 8 m) and paris_mountain (6.4 km, 8 m).

What changed across the iterations:

- **v1 (saturation only):** read beige-brown and milky, and Paris Mountain was a desert.
- **v2:** dehaze and summer canopy.
- **v3:** neutralised greys. The khaki/olive cast came from the lawn paint landing on asphalt.
- **v4:** grass-only lawn paint.
- **v5:** park turf and teal water. Lakes had gone black, and Unity Park's lawn read as sand.
- **v6 / v7:** cream highlights instead of pink, gentler canopy lightness (the flat pale-lime band on Paris Mountain's
  SW slope), and lifted shadows.

**The result:**

- deep olive/teal woods;
- teal lakes and a painted Reedy through Unity and Falls Parks;
- warm slate roads, cream-white roofs, navy shadows;
- tan infields and bare lots kept tan;
- flat brushy colour patches that read as painted ground.

**Known limits:**

- The core's green blobs still follow NLCD's soft 30 m edges where no crowns show in the imagery.
- Baked building shadows remain, lifted and blue, in the downtown core.
- The raw copies are the unpainted truth if the city's leaf-on imagery replaces this.

## Hand-off 1: terrain.gd (Terrain3D colour map per region + far field)

### How it works

Terrain3D multiplies the albedo by the region colour map (`_color_maps`, `source_color`, so it is sampled in
linear). A colour map can only darken, since values are at most 1.

So each vertex stores

`lerp(1, aerial_lin / layer_ref_lin, k) / AERIAL_GAIN`

and apply_season multiplies the layers' `albedo_color` by `AERIAL_GAIN` (1.6). Here `layer_ref_lin` is MATS[id]
(the layer's average colour), blended by the control map's base / overlay / blend bits.

The painted texture of a lawn vertex then averages to `lerp(lawn colour, aerial colour, k)`, with its brushwork on
top. The strength k per layer:

| layer | k |
|---|---|
| lawn | 0.45 |
| forest floor (it sits under the trees; its canopy mips carry the far forest) | 0.2 |
| dirt | 0.4 |
| meadow | 0.45 |
| rock | 0.3 |
| gravel | 0.35 |

Vertex i samples the aerial at the vertex + 2 m, the same half-pixel convention as the heightmap (`_init()`'s
ponytail), so the tint and the terrain agree. The 2 m core is used where a region overlaps it, box-averaged to 4 m;
elsewhere the 8 m raster is used. Every heightmap region lies inside the 8 m raster.

### Tested headless (Godot 4.7.2, scratch project)

- The load works (385 ms including the 64 m far copy).
- `aerial_color_map` returns a 256 x 256 RGBA8 map that matches the imagery and lines up across the core seam.
- It costs **70 ms per core region, 18-20 ms per other region**.
- 36 regions built on WorkerThreadPool in 0.5 s on the 40-core dev box.

**Measure on the M1 with tools/check_perf.sh.** The start ring waits for its maps, so launch time grows by roughly
(ring regions x 20-70 ms) / cores. If that is too slow, drop the core (`_aerial_load(false)`, 20 ms everywhere).
Terrain3D's `set_color_map` exists in the shipped 1.0.2 binaries. The full game scene was **not** run; I did not
touch terrain.gd.

### 1. Paste after `var focus0 := Vector2.ZERO` (the whole block)

```gdscript
# ---- aerial colour (docs/CHECKPOINT-aerial.md) -------------------------------------------------------------------
# res://data/aerial_8m + aerial_2m_core (tools/bwg/export_aerial.py): SC RFA orthoimagery, graded for the art direction.
# Each region's Terrain3D colour map tints the painted layers toward the aerial colour: per vertex
#   colour = lerp(1, aerial / layer_reference, AERIAL_K[layer]) / AERIAL_GAIN   (linear; the layers' albedo_color x GAIN)
# so a lawn pixel's painted texture averages to lerp(its own colour, the real colour, k) and the brushwork stays.
const AERIAL = "res://data/aerial_8m"
const AERIAL_CORE = "res://data/aerial_2m_core"
const AERIAL_K := [0.45, 0.2, 0.4, 0.45, 0.3, 0.35]  # lawn, forest_floor (under trees: little), dirt, meadow, rock, gravel
const AERIAL_GAIN := 1.6  # colour maps can only darken (<= 1): tints are / GAIN, apply_season() multiplies the layers by it
const AERIAL_FAR_K := 0.6  # far-field vertex colours: FAR_COL.lerp(aerial, k)
var _aer: Image      # 8 m, FORMAT_RGB8
var _aer_m := {}
var _aer_core: Image # 2 m core, or null (Low tier: skipped)
var _aer_core_m := {}
var _aer_far: Image  # 64 m box-filtered copy for the far field
var _col := {}       # Vector2i region -> Image (RGBA8 colour map), built on worker threads
var _col_task := {}  # Vector2i region -> WorkerThreadPool task id
var _col_mx := Mutex.new()
static var _lin_lut := PackedFloat32Array()  # sRGB byte -> linear
static var _srgb_lut := PackedByteArray()    # linear 0..1 in 4096 steps -> sRGB byte

func _aerial_load(core := true) -> bool:
	if not ResourceLoader.exists(AERIAL + ".png"):
		return false
	_aer = load(AERIAL + ".png")
	_aer_m = JSON.parse_string(FileAccess.get_file_as_string(AERIAL + ".json"))
	if core and ResourceLoader.exists(AERIAL_CORE + ".png"):
		_aer_core = load(AERIAL_CORE + ".png")
		_aer_core_m = JSON.parse_string(FileAccess.get_file_as_string(AERIAL_CORE + ".json"))
	_aer_far = _aer.duplicate()
	for i in 3:
		_aer_far.shrink_x2()  # 8 -> 64 m, box filter
	if _lin_lut.is_empty():
		_lin_lut.resize(256)
		for i in 256:
			var c := i / 255.0
			_lin_lut[i] = c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)
		_srgb_lut.resize(4096)
		for i in 4096:
			var t := i / 4095.0
			_srgb_lut[i] = int(255.0 * (t * 12.92 if t <= 0.0031308 else 1.055 * pow(t, 1.0 / 2.4) - 0.055) + 0.5)
	return true

# Aerial colour at world (x, z) from the 64 m copy (far field), sRGB.
func aerial_far(x: float, z: float) -> Color:
	var s := float(_aer_m.px_m) * 8.0
	var q := Vector2i(((Vector2(x, z) - Vector2(_aer_m.top_left_x_m, _aer_m.top_left_z_m)) / s).floor()).clamp(Vector2i.ZERO, _aer_far.get_size() - Vector2i.ONE)
	return _aer_far.get_pixelv(q)

# `img` (8 m or the 2 m core, meta m) resampled onto region `o`'s rs x rs vertices, RGBA8 (alpha 0 outside the raster).
# Vertex i samples the aerial at o + i * px + 2 m: the same half-pixel convention as the heightmap (terrain.gd _init).
func _aerial_src(img: Image, m: Dictionary, o: Vector2, rs: int, vpx: float) -> Image:
	var apx := float(m.px_m)
	var u := (o.x + vpx * 0.5 - float(m.top_left_x_m)) / apx - 0.5  # aerial pixel coordinate of vertex 0 (+2 m)
	var v := (o.y + vpx * 0.5 - float(m.top_left_z_m)) / apx - 0.5
	var out: Image
	if apx > vpx:  # 8 m: u, v are x.25 on this grid; bilinear x2 (Godot resizes centre-aligned: dst d <- src d/2 - 0.25)
		var n := rs / 2 + 2
		var at := Vector2i(floori(u), floori(v))
		var sub := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
		var r := Rect2i(at, Vector2i(n, n)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		if r.has_area():
			var c := img.get_region(r)
			c.convert(Image.FORMAT_RGBA8)
			sub.blit_rect(c, Rect2i(Vector2i.ZERO, r.size), r.position - at)
		sub.resize(2 * n, 2 * n, Image.INTERPOLATE_BILINEAR)
		var d := Vector2i(((Vector2(u, v) - Vector2(at)) * 2.0 + Vector2(0.5, 0.5)).round())  # dst d <- src d/2 - 0.25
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

# Region `loc`'s colour map (Image RGBA8, rs x rs) from its control map bytes (RF, the blob stream() decompresses).
# Thread-safe (reads only). Measured headless on the dev box: 70 ms for a core region (65,536 vertices), 18 ms elsewhere:
# always on WorkerThreadPool (_aerial_prefetch), never on the main thread in steady state.
func aerial_color_map(loc: Vector2i, ctl: PackedByteArray, rs: int) -> Image:
	var o := Vector2(loc) * _reg_m
	var src := _aerial_src(_aer, _aer_m, o, rs, px)
	var step := 2  # outside the core the source is 8 m: tint every other vertex, then resize (4x less GDScript)
	if _aer_core:
		var cr := Rect2(Vector2(_aer_core_m.top_left_x_m, _aer_core_m.top_left_z_m), Vector2(_aer_core_m.cols, _aer_core_m.rows) * float(_aer_core_m.px_m))
		if cr.intersects(Rect2(o, Vector2.ONE * _reg_m)):
			src.blend_rect(_aerial_src(_aer_core, _aer_core_m, o, rs, px), Rect2i(0, 0, rs, rs), Vector2i.ZERO)
			step = 1
	var n := rs / step
	if step == 2:
		src.shrink_x2()
	var a := src.get_data()
	var ref := PackedFloat32Array()  # per layer: 1 / linear reference colour
	for c in MATS:
		var l: Color = c[0].srgb_to_linear()
		ref.append_array([1.0 / l.r, 1.0 / l.g, 1.0 / l.b])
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

# Start building region loc's colour map on a worker (stream() calls this for regions within radius + REGION_HYST).
func _aerial_prefetch(loc: Vector2i):
	if _aer == null or _col.has(loc) or _col_task.has(loc):
		return
	var rs := int(_reg_m / px)
	var blob := _ctl_blob(loc)
	_col_task[loc] = WorkerThreadPool.add_task(func():
		var ctl := blob.decompress(rs * rs * 4, FileAccess.COMPRESSION_DEFLATE) if not blob.is_empty() else PackedByteArray()
		var im := aerial_color_map(loc, ctl, rs)
		_col_mx.lock()
		_col[loc] = im
		_col_mx.unlock(), true, "aerial colour map")

# Region loc's colour map, waiting for (or doing) the build if it is not ready yet.
func _aerial_take(loc: Vector2i) -> Image:
	if _aer == null:
		return null
	_aerial_prefetch(loc)
	if _col_task.has(loc):
		WorkerThreadPool.wait_for_task_completion(_col_task[loc])
		_col_task.erase(loc)
	_col_mx.lock()
	var im: Image = _col.get(loc)
	_col_mx.unlock()
	return im
```

### 2. `_terrain3d()`: load it

Put this right after `_corner = ...` / `_pad = ...` (before `_read_regions`). The Low tier skips the 9 MB core:

```gdscript
	_aerial_load(radius >= 2000.0)
```

### 3. `apply_season()`: the gain

Replace the loop body line:

```gdscript
			t3d.assets.get_texture(i).albedo_color = tint(i, season, snow)
```

with

```gdscript
			var tc := tint(i, season, snow)
			var gn := AERIAL_GAIN if _aer else 1.0
			t3d.assets.get_texture(i).albedo_color = Color(tc.r * gn, tc.g * gn, tc.b * gn, tc.a)
```

`tint()` itself is unchanged, so world_builder's berm (`terrain.tint(0, ...)`) is unaffected. **Verify** on the first
run that Terrain3D does not clamp `albedo_color` above 1. If it does, set `AERIAL_GAIN := 1.0` and the tint can only
darken.

### 4. `stream()`: prefetch, attach, drop

**a. Prefetch.** At the top of `stream()`, after `_stream_at = p`, build the maps on the workers before anything
waits:

```gdscript
	if _aer:
		for loc: Vector2i in _locs:
			var rr := Rect2(Vector2(loc) * _reg_m, Vector2.ONE * _reg_m)
			if not t3d.data.has_region(loc) and p.distance_to(p.clamp(rr.position, rr.end)) < radius + REGION_HYST:
				_aerial_prefetch(loc)
```

**b. Attach.** In the add branch, after the `if not blob.is_empty(): reg.set_control_map(...)` lines and before
`reg.sanitize_maps()`:

```gdscript
			var cm := _aerial_take(loc)
			if cm:
				reg.set_color_map(cm)
```

**c. Drop.** In the remove branch, after `t3d.data.remove_regionl(loc, false)`:

```gdscript
			_col_mx.lock()
			_col.erase(loc)
			_col_mx.unlock()
```

The colour map is already part of `update_maps(3, ...)`: type 3 is TYPE_MAX, meaning all maps.

### 5. `_far_mesh()`: the far field takes the aerial colour

Replace

```gdscript
			st.set_color(cols[j * k + i] if cols.size() == k * k else FAR_COL[0])
```

with

```gdscript
			var fc: Color = cols[j * k + i] if cols.size() == k * k else FAR_COL[0]
			st.set_color(fc.lerp(aerial_far(x, z), AERIAL_FAR_K) if _aer_far else fc)
```

This is lazy: only far meshes that are actually built pay for it, one pixel read per vertex from the 64 m
box-filtered copy. `x` and `z` are already defined above that line.

### Notes

- The aerial is summer-graded, while seasons still come from `SEASON_MUL` through `albedo_color`, so fall and winter
  keep warming on top.
- Under heavy snow the tint still shows at k. If that reads wrong, scale k by `(1 - snow)` when rebuilding (not done:
  colour maps are built once per region).
- Memory: 33 MB (8 m) + 9 MB (core) + 0.1 MB (far) CPU RAM, plus 256 KB per loaded region's colour map. The fallback
  path (`--no-terrain3d`) is untouched.

## Hand-off 2: map_screen.gd ("Aerial" toggle)

The graded aerial draws under the base map and the labels. When it is on, the paper relief is hidden, and the park,
water and minor-road fills are hidden so the photo shows; the main roads, the gold trail and the labels stay.

**1. Constants and vars.** Next to the palette consts:

```gdscript
const AERIAL = "res://data/aerial_8m"
const AERIAL_CORE = "res://data/aerial_2m_core"
const AERIAL_CREDIT := "Imagery: SC RFA via Swamp Rabbit Analytics"
var aerial := Node2D.new()   # the graded aerial (8 m world + 2 m core), under the base map
var aerial_on := false
var _aer := []                # [[ImageTexture, Rect2 world], ...]: 8 m first, then the core on top
var _aer_credit: Label
```

**2. `setup()`.** Right after `canvas.add_child(relief)` (so it sits over the relief and under the base):

```gdscript
	aerial.name = "Aerial"
	aerial.visible = false
	aerial.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	aerial.draw.connect(_draw_aerial)
	canvas.add_child(aerial)
```

**3. `_build_controls()`.** After the "◎" button:

```gdscript
	zoom_box.add_child(_round_button("◐", func(): set_aerial(not aerial_on), "Aerial"))
	_aer_credit = _caps(AERIAL_CREDIT, 11, Color(TEXT, 0.8))
	_aer_credit.visible = false
	add_child(_aer_credit)
```

**4. New functions.** Next to `_draw_relief()`:

```gdscript
func set_aerial(on: bool):
	if on and _aer.is_empty():
		for p in [AERIAL, AERIAL_CORE]:
			if not ResourceLoader.exists(p + ".png"):
				continue
			var img: Image = load(p + ".png")
			var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(p + ".json"))
			if _mobile:
				img.shrink_x2()  # 16 / 4 m: a quarter of the VRAM
			img.generate_mipmaps()
			_aer.append([ImageTexture.create_from_image(img), Rect2(Vector2(m.top_left_x_m, m.top_left_z_m), Vector2(m.cols, m.rows) * float(m.px_m))])
	aerial_on = on and not _aer.is_empty()
	aerial.visible = aerial_on
	relief.visible = not aerial_on
	_aer_credit.visible = aerial_on
	base.queue_redraw()
	aerial.queue_redraw()
	_relayout()

func _draw_aerial():
	var k := _drawn_k
	for e in _aer:
		aerial.draw_texture_rect(e[0], Rect2(e[1].position * k, e[1].size * k), false)
```

`shrink_x2()` on odd sizes drops the last pixel, which is 16 m at most and fine on the map.

**5. `_view()`.** Make the aerial follow the same transform as base and relief:

- `for n in [base, relief]:` becomes `for n in [base, relief, aerial]:`
- after `relief.queue_redraw()`, add `aerial.queue_redraw()`

**6. `_draw_base()`.**

- Skip the fills over the photo: at the top of the `for e in _polys:` loop, add `if aerial_on: continue`.
- In the minor-road branch, change `if e[1] == "minor":` to `if e[1] == "minor" and not aerial_on:`.

**7. `_relayout()`.** Place the credit bottom-right over the map (after `zoom_box.position = ...`):

```gdscript
	if _aer_credit:
		_aer_credit.reset_size()
		_aer_credit.position = Vector2(size.x - ins[2] - _panel_w() - _aer_credit.size.x - m, size.y - ins[3] - 6 - _aer_credit.size.y)
```

**8. Also add** "Aerial" to the `_foreign` / `_view` exclusion lists only if it is ever re-parented outside `canvas`
(it is not, as written). tools/check_map.gd can then toggle `set_aerial(true)` and assert the label overlap stays
<= 20 %.

## Attribution

Added to docs/ATTRIBUTION.md: **"Imagery: SC RFA via Swamp Rabbit Analytics"**. The line is shown on the map whenever
the Aerial view is on (`AERIAL_CREDIT` above) and belongs in the credits, since the terrain is tinted by it. A
docs/DATA_SOURCES.md section has the requests and tile ranges.

## Rerun / replace

- When the city's imagery arrives, swap `URL['sc']` (or add a source) and rerun. The grids, sidecars and hand-off stay
  the same.
- If `osm_to_world.py` regenerates canopy_8m or world.json, rerun `export_aerial.py --grade` (25 s) so the summer
  paint follows them.
- Nothing is committed.
