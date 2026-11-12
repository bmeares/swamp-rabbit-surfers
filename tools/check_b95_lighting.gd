# b95: pins the two rendering fixes (evidence: build/b95/render/gpu, RTX 5060).
# 1. Shade must stay readable on every tier. Inside SDFGI's cascades the engine replaces the ambient term with SDFGI's
#    own occluded sky light, so env.gd's ambient table and NO_GI_FILL never reached Ultra and streets / tree shade went
#    navy-black there. No tier enables SDFGI any more; Ultra on Forward+ gets the same ambient fill as High on Mobile
#    at midday, morning and dusk, the sun's cast shadow stays partly filled, and the night floor is unchanged.
# 2. Night windows must not speckle. The per-wall constants that seed the window hash reach the fragment stage as
#    `flat` varyings (smooth ones came back a float ulp off per pixel and the hash turned that into static), and
#    nw_cell snaps its seed and cell.
# Run: tools/run_check.sh check_b95_lighting
extends SceneTree

var bad := 0
func ok(cond: bool, what: String):
	print(("ok   " if cond else "FAIL ") + what)
	if not cond: bad += 1

func _initialize(): call_deferred("run")

func hour_at(env: Node, e_deg: float, morning: bool) -> float:
	var noon: float = env.NOON[env.season]
	var best := noon; var err := 1e9
	for i in 1440:
		var h := i / 60.0
		if (h < noon) != morning: continue
		var d := absf(env.solar(h).x - e_deg)
		if d < err: err = d; best = h
	return best

func run():
	var env: Node3D = load("res://world/env.gd").new()
	root.add_child(env)
	env.set_season("fall")
	for tier in env.TIER_FX:
		ok(not env.TIER_FX[tier].sdfgi, "tier %s does not enable SDFGI" % tier)
	ok(env.NO_GI_FILL >= 1.5, "NO_GI_FILL %.2f >= 1.5" % env.NO_GI_FILL)
	ok(env.SHADOW_OPACITY <= 0.65 and env.SHADOW_OPACITY >= 0.4, "sun shadow opacity %.2f in 0.40 .. 0.65 (filled, still a shadow)" % env.SHADOW_OPACITY)
	var hours := {"midday": env.NOON.fall, "morning": hour_at(env, 22.0, true), "dusk": hour_at(env, 5.0, false), "night": 22.5}
	var amb := {}
	for c in [["High", "mobile"], ["Ultra", "forward_plus"], ["Low", "mobile"]]:
		env.apply(c[0], c[1])
		var e: Environment = env.world_env.environment
		ok(not e.sdfgi_enabled, "%s on %s: SDFGI off" % c)
		ok(absf(e.ambient_light_sky_contribution - 0.28) < 0.001, "%s on %s: sky share of the ambient 0.28" % c)
		for k in hours:
			env.set_hour(hours[k])
			amb[c[0] + k] = e.ambient_light_energy
			if k != "night":
				ok(absf(env.sun.shadow_opacity - env.SHADOW_OPACITY) < 0.001, "%s %s: sun shadow opacity applied" % [c[0], k])
	for k in hours:
		ok(absf(amb["Ultra" + k] - amb["High" + k]) < 0.0005, "%s: Ultra ambient %.3f == High ambient %.3f" % [k, amb["Ultra" + k], amb["High" + k]])
	ok(amb["Ultramidday"] >= 0.95, "midday ambient energy %.3f >= 0.95" % amb["Ultramidday"])
	ok(amb["Ultramorning"] >= 0.95, "morning ambient energy %.3f >= 0.95" % amb["Ultramorning"])
	ok(amb["Ultradusk"] >= 0.85, "dusk ambient energy %.3f >= 0.85" % amb["Ultradusk"])
	ok(amb["Ultranight"] >= 0.40 and amb["Ultranight"] <= 0.50, "night ambient floor %.3f in 0.40 .. 0.50 (unchanged)" % amb["Ultranight"])
	var res: Environment = load("res://world/golden_hour.tres")
	ok(res.tonemap_mode == Environment.TONE_MAPPER_AGX and not res.sdfgi_enabled, "golden_hour.tres: AgX, SDFGI off")
	env.free()
	# night windows: per-wall constants uninterpolated, hash inputs snapped
	var b := FileAccess.get_file_as_string("res://world/building.gdshader")
	ok(b.contains("varying flat vec2 wall_id;") and b.contains("wall_id = vec2(fract(UV.x), floor(UV.x));"), "building.gdshader: seed and wall length are flat varyings")
	ok(b.contains("float seed = wall_id.x;") and b.contains("float L = max(wall_id.y, 1.0);") and not b.contains("= wall.x") and not b.contains("wall.z"), "building.gdshader: the window hash reads only the flat constants")
	# one wall drawn as several coplanar facets (City massings) must agree about a window: no facet length in the hash
	ok(b.contains("plane_cell, seed, lit_share") and not b.contains("L * 3.7"), "building.gdshader: lit pattern keyed on the wall plane, not the facet length")
	var h := FileAccess.get_file_as_string("res://world/hero_glass.gdshader")
	ok(h.contains("varying flat float wseed;") and h.contains("float seed = wseed;") and not h.contains("float seed = COLOR.g;"), "hero_glass.gdshader: flat seed")
	var d := FileAccess.get_file_as_string("res://district/district_facade.gdshader")
	ok(d.contains("varying flat vec2 meta;"), "district_facade.gdshader: flat seed")
	var w := FileAccess.get_file_as_string("res://world/windows.gdshader")
	ok(w.contains("varying flat float seed;") and w.contains("varying flat vec3 face_normal;"), "windows.gdshader: flat seed and face normal")
	var n := FileAccess.get_file_as_string("res://world/night_windows.gdshaderinc")
	ok(n.contains("floor(fract(seed) * 4096.0) + 0.5") and n.contains("mod(floor(cell + 0.5), 512.0)"), "night_windows: nw_cell snaps its seed and cell")
	# the snap itself: a few ulps of noise on the seed must not move it (except right on a step edge: under 1 seed in 100)
	var rng := RandomNumberGenerator.new(); rng.seed = 95
	var moved := 0
	for i in 4000:
		var s := rng.randf()
		var a := floorf(fposmod(s, 1.0) * 4096.0)
		for eps in [-2.4e-7, 2.4e-7]:
			if floorf(fposmod(s + eps, 1.0) * 4096.0) != a: moved += 1; break
	ok(moved <= 40, "seed snap: %d of 4000 seeds move under +-4 ulp of noise (<= 40)" % moved)
	print("PASS" if bad == 0 else "FAIL (%d)" % bad)
	quit(bad)
