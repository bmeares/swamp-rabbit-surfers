# Foliage disturbance field: a 64 x 64 RG float texture covering 48 m around the local rider (0.75 m
# cells, re-centred on whole cells). Every physics frame each mover (riders, NPCs, buses, anything in the
# `disturbers` group) stamps its push direction x strength into the cells it touches; values decay to 0
# over 1.5 s. Shader globals: interact_disturb (sampler2D), interact_disturb_origin (world XZ of the
# texture's corner), interact_disturb_size (48), interact_wind (XZ vector, length = strength; gusts from
# noise over time, scaled per season). game/interact/foliage_wind_disturb.gdshader reads them.
# Also: rustle events when the rider brushes groundcover faster than 2 m/s.
extends Node

const N := 64
const SIZE := 48.0
const CELL := SIZE / N
const DECAY_S := 1.5
const RUSTLE_V := 2.0
const RUSTLE_R := 1.1
const RUSTLE_GAP := 0.45
const SEASON_WIND := {"spring": [1.0, 0.9], "summer": [0.55, 0.5], "fall": [1.2, 1.0], "winter": [0.9, 1.2]}  # base, gustiness
const GROUND_IDS := ["grass_cluster", "fern_cluster", "wildflowers", "river_cane"]
const RADIUS := {"walk": 0.7, "bike": 0.45, "ebike": 0.45, "skates": 0.4, "trishaw": 0.9, "jetpack": 1.6}

var ix: Node
var data := PackedVector2Array()
var _active := PackedInt32Array() # exactly the nonzero texels; the rest need no decay or shift
var img: Image
var tex: ImageTexture
var origin := Vector2i.ZERO      # cell coords of texture texel (0, 0)
var wind := Vector2(0.8, 0.6)
var noise := FastNoiseLite.new()
var t := 0.0
var rustles := 0                 # rustle events emitted (check)
var rustle_missing := false      # Audio had no "rustle" stream
var _rustle_t := 0.0
var _near := []                  # [node, radius, last position] of everything close enough to matter soon
var _near_t := 0.0
const NEAR_EVERY := 0.4
const NEAR_MARGIN := 10.0
var _ground := {}                # Vector2i (4 m) -> PackedVector2Array groundcover positions
var _swapped := 0
var _swap_t := 0.0
var _pulses := []                # [center Vector3, t_left]: tree shakes
var shader: Shader
var _globals_registered := false

func _init():
	data.resize(N * N)
	img = Image.create(N, N, false, Image.FORMAT_RGF)
	tex = ImageTexture.create_from_image(img)
	noise.seed = 7
	noise.frequency = 1.0

func register_globals():
	for g in [["interact_disturb", RenderingServer.GLOBAL_VAR_TYPE_SAMPLER2D, tex], ["interact_disturb_origin", RenderingServer.GLOBAL_VAR_TYPE_VEC2, Vector2(-1e6, -1e6)],
			["interact_disturb_size", RenderingServer.GLOBAL_VAR_TYPE_FLOAT, SIZE], ["interact_wind", RenderingServer.GLOBAL_VAR_TYPE_VEC2, wind]]:
		if _globals_registered or ProjectSettings.has_setting("shader_globals/" + g[0]):
			RenderingServer.global_shader_parameter_set(g[0], g[2])
		else:
			RenderingServer.global_shader_parameter_add(g[0], g[1], g[2])
	_globals_registered = true

func bind():
	_ground.clear()
	_swapped = 0
	for id in ix.world.nature:
		if GROUND_IDS.any(func(g): return id.begins_with(g)):
			for x: Transform3D in ix.world.nature[id]:
				var k := Vector2i((Vector2(x.origin.x, x.origin.z) / 4.0).floor())
				if not _ground.has(k):
					_ground[k] = PackedVector2Array()
				_ground[k].append(Vector2(x.origin.x, x.origin.z))
	_swap_shaders()

# Swaps foliage_wind.gdshader for the disturbance copy on every foliage material (same uniforms, so
# apply_season keeps working); groundcover gets flatten = 1. Re-run when seasons add materials.
func _swap_shaders():
	if shader == null:
		shader = load("res://interact/foliage_wind_disturb.gdshader")
	for path in ix.world.foliage_mats:
		if String(path).begins_with("impostor:"):
			continue  # b40 CANOPY: impostor cards keep world/impostor.gdshader (the swap made them 1 m atlas quads)
		if String(path).ends_with("/reedy_garden.res"):
			continue  # painted per vertex, with this same push and wind in its own shader (the swap left it white)
		var m: ShaderMaterial = ix.world.foliage_mats[path]
		if m.shader != shader:
			m.shader = shader
			m.set_shader_parameter("flatten", 1.0 if GROUND_IDS.any(func(g): return path.get_file().begins_with(g)) else 0.0)
	_swapped = ix.world.foliage_mats.size()

func at(pos: Vector2) -> Vector2:  # field value at a world XZ (checks, debugging)
	var c := Vector2i((pos / CELL).floor()) - origin
	return data[c.y * N + c.x] if c.x >= 0 and c.y >= 0 and c.x < N and c.y < N else Vector2.ZERO

func peak() -> float:
	var m := 0.0
	for v in data:
		m = maxf(m, v.length_squared())
	return sqrt(m)

func pulse(center: Vector3, secs := 1.2):  # a tree shake: radial push that flips sign ~6 times a second
	_pulses.append([center, secs])

func tick(dt: float):
	t += dt
	_swap_t += dt
	if _swap_t > 1.0:
		_swap_t = 0.0
		if ix.world.foliage_mats.size() != _swapped:
			_swap_shaders()
	_wind()
	_recenter(ix.p.global_position)
	_decay(dt)
	_near_t -= dt
	if _near_t <= 0.0:
		_near_t = NEAR_EVERY
		_look_round()
	for mv in _movers():
		_stamp(mv[0], mv[1], mv[2])
	for pl in _pulses.duplicate():
		pl[1] -= dt
		var sgn := signf(sin(pl[1] * 38.0))
		_radial(pl[0], 5.0, 0.9 * sgn)
		if pl[1] <= 0.0:
			_pulses.erase(pl)
	img.set_data(N, N, false, Image.FORMAT_RGF, data.to_byte_array())
	tex.update(img)
	RenderingServer.global_shader_parameter_set("interact_disturb_origin", Vector2(origin) * CELL)
	_rustle(dt)

func _wind():
	var sw: Array = SEASON_WIND.get(ix.main.env.season if ix.main.env else "fall", [1.0, 1.0])
	var dir := 0.64 + noise.get_noise_1d(t * 0.01) * 1.2          # slow veer around the prevailing SW wind
	var gust := maxf(0.0, noise.get_noise_1d(1000.0 + t * 0.15))  # Perlin gusts, a few seconds each
	wind = Vector2.from_angle(dir) * sw[0] * (1.0 + sw[1] * gust * 2.0)
	RenderingServer.global_shader_parameter_set("interact_wind", wind)

func _recenter(pos: Vector3):
	var want := Vector2i((Vector2(pos.x, pos.z) / CELL).floor()) - Vector2i(N / 2, N / 2)
	if want == origin:
		return
	var d := want - origin
	var old := data.duplicate()
	data.fill(Vector2.ZERO)
	var kept := 0
	if absi(d.x) < N and absi(d.y) < N:
		for index in _active:
			var x := index % N - d.x
			var y := index / N - d.y
			if x < 0 or x >= N or y < 0 or y >= N: continue
			var shifted := y * N + x
			data[shifted] = old[index]
			_active[kept] = shifted
			kept += 1
	_active.resize(kept)
	origin = want

func _decay(dt: float):
	var dec := dt / DECAY_S
	var kept := 0
	for index in _active:
		data[index] = data[index].move_toward(Vector2.ZERO, dec)
		if data[index] == Vector2.ZERO: continue
		_active[kept] = index
		kept += 1
	_active.resize(kept)

# Who is near enough to push foliage around the rider? Asked a few times a second: a hundred people and cars are in the
# group, a handful of them near.
func _look_round() -> void:
	var here: Vector3 = ix.p.global_position
	var nodes := []
	for r in ix.main.players.get_children():
		nodes.append([r, RADIUS.get(r.mode, 0.6)])
	var c = ix.main.content
	if c:
		for id in c.npcs:
			nodes.append([c.npcs[id], 0.5])
		for b in c.buses:
			nodes.append([b.node, 2.6])
	for n in get_tree().get_nodes_in_group("disturbers"):  # hook for crowds / ambient cars: add_to_group("disturbers")
		nodes.append([n, n.get_meta("disturb_r", 1.0)])
	var was := {}
	for e in _near:
		if is_instance_valid(e[0]): was[e[0].get_instance_id()] = e[2]
	_near.clear()
	var reach := SIZE * 0.6 + NEAR_MARGIN
	for e in nodes:
		if not is_instance_valid(e[0]) or not e[0].is_inside_tree(): continue
		var pos: Vector3 = e[0].global_position
		if absf(pos.x - here.x) < reach and absf(pos.z - here.z) < reach:
			_near.append([e[0], e[1], was.get(e[0].get_instance_id(), pos)])

# [position, velocity, radius] of everything that pushes foliage around the rider in this step.
func _movers() -> Array:
	var out := []
	var here: Vector3 = ix.p.global_position
	for e in _near:
		var n = e[0]
		if not is_instance_valid(n) or not n.is_inside_tree(): continue
		var pos: Vector3 = n.global_position
		var from: Vector3 = e[2]
		e[2] = pos
		if absf(pos.x - here.x) > SIZE * 0.6 or absf(pos.z - here.z) > SIZE * 0.6: continue
		out.append([pos, n.velocity if n is CharacterBody3D else (pos - from) * Engine.physics_ticks_per_second, e[1]])
	return out

func _stamp(pos: Vector3, vel: Vector3, r: float):
	var v := Vector2(vel.x, vel.z)
	var sp := v.length()
	if sp < 0.3:
		return
	var s := clampf(0.35 + sp / 8.0, 0.0, 1.0)
	_splat(pos, r + minf(sp * 0.08, 0.8), func(off: Vector2, f: float): return (off.normalized() * 0.5 + v / sp * 0.5) * s * f)

func _radial(pos: Vector3, r: float, s: float):
	_splat(pos, r, func(off: Vector2, f: float): return off.normalized() * s * f)

func _splat(pos: Vector3, r: float, val: Callable):
	var c := Vector2(pos.x, pos.z)
	var lo := Vector2i(((c - Vector2.ONE * r) / CELL).floor()) - origin
	var hi := Vector2i(((c + Vector2.ONE * r) / CELL).floor()) - origin
	for y in range(maxi(lo.y, 0), mini(hi.y, N - 1) + 1):
		for x in range(maxi(lo.x, 0), mini(hi.x, N - 1) + 1):
			var off := (Vector2(origin + Vector2i(x, y)) + Vector2(0.5, 0.5)) * CELL - c
			var f := 1.0 - off.length() / r
			if f <= 0.0:
				continue
			var nv: Vector2 = val.call(off + Vector2(0.001, 0.0), f)
			var index := y * N + x
			if nv.length_squared() > data[index].length_squared():
				if data[index] == Vector2.ZERO: _active.append(index)
				data[index] = nv

func near_ground(pos: Vector2, r: float) -> bool:
	var k := Vector2i((pos / 4.0).floor())
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			for q in _ground.get(k + Vector2i(dx, dy), PackedVector2Array()):
				if q.distance_squared_to(pos) < r * r:
					return true
	return false

func _rustle(dt: float):
	_rustle_t -= dt
	var p: CharacterBody3D = ix.p
	var v := Vector2(p.velocity.x, p.velocity.z).length()
	if _rustle_t > 0.0 or v < RUSTLE_V or ix.swim.swimming or ix.glide.active or p.mode == "plane" or p.global_position.y > ix.world.terrain.height(p.global_position.x, p.global_position.z) + 1.0:
		return
	if near_ground(ix.xz(p.global_position), RUSTLE_R):
		_rustle_t = RUSTLE_GAP
		rustles += 1
		if not ix.play("rustle", p.global_position + Vector3.UP * 0.3):
			rustle_missing = true
