extends RefCounted
## Swamp Rabbit Run: Unity Park and the trail on a mild morning in October.
const KIT := preload("res://games/kit.gd")
const CLAY := preload("res://games/cup/clay.gd")
const GRASS := Color("7f9c50")
static func v(x: float, z: float) -> Vector2: return Vector2(x, z)

func build(race: Node, l: Node3D):
	var t = race.track
	l.build(t, {"grass": GRASS, "verge": Color("a5a265"), "bank": Color("bfa274"), "stone": Color("a79c8b"), "deck_side": Color("8a4a38"), "rail": Color("8a5f42"),
		"road": [Color("7f7671"), Color("b58a62"), Color("b98a6c"), Color("c39a6a"), Color("a39a8c"), Color("a98360")],
		"hills": func(x, z): return .3 + sin(x * .021) * 1.1 + sin(z * .027 + 1.0) * 1.2 + sin((x + z) * .05) * .4 + smoothstep(170.0, 330.0, Vector2(x, z).length()) * 16.0,
		"paint": func(x, z, e, g): return g.lerp(Color("a8a25a"), clampf(.5 + .5 * sin(x * .06) * sin(z * .05 + x * .02), 0, 1) * .45 + (.2 if e < 4 else 0.0))})
	race.env = race.light(Color("76b4dc"), Color("ffe3b5"), Vector3(-44, 38, 0), 1.3, .7, Color("f4e6c8"))
	l.fog(race.env, Color("e9e2c8"))
	var g := RandomNumberGenerator.new()
	g.seed = 11
	# ---- the start
	l.arch("Swamp Rabbit Run", Color("4f8a4a"))
	l.party(v(14, 62), 1, 5)
	l.party(v(-26, 62), 1, 4)
	l.flags_over(v(-40, 62), 2, 11.0)
	for q in [[-52, 1, "props/food_truck_1.glb", PI / 2], [-64, 1, "props/market_tent_3.glb", 0.0], [-69, 1, "props/market_tent_1.glb", 0.0], [36, 1, "props/food_truck_2.glb", PI / 2], [47, 1, "props/market_tent_5.glb", 0.0], [52, 1, "props/market_tent_2.glb", 0.0]]:
		l.prop_beside(q[2], v(q[0], 62), q[1], 3.4, q[3], 1.35, 150, true)
	l.prop_beside("landmarks/swamp_rabbit_cafe.glb", v(-84, 62), 1, 17, PI, 1.0, 230)
	# ---- the first bend and the hairpin: a hedge rabbit as big as a house
	var isle: Vector3 = Vector3(75, 0, 2) * t.SCALE
	l.prop("wildlife/swamp_rabbit.glb", l.on(isle.x, isle.z - 6, .2), 2.4, 13.0, 230, true)
	for i in 14: l.stamp(l.bush(4 + i % 3), l.on(isle.x + cos(i * TAU / 14) * 3.4, isle.z - 6 + sin(i * TAU / 14) * 3.4, -.05), i, .9)
	l.prop_beside("props/picnic_shelter.glb", v(100, -14), 1, 9, PI / 2, 1.2, 190)
	# ---- the truss bridge over the Reedy
	var a: Vector3 = t.main.p[t.main.search(Vector3(5.5, 0, 30) * t.SCALE)[0]]
	l.prop("landmarks/srt_truss_bridge_30m.glb", a + Vector3(0, -.95, 0), 0.0, Vector3(1.36, 1.9, 3.12), 260, true)
	# ---- the tunnel
	l.tunnel(v(-36, 6), v(-36, -20))
	# ---- Unity Park: the tower, its lawn, the playground
	var o: Vector3 = l.on(-74, -22)
	l.prop("landmarks/unity_park_observation_tower.glb", o + Vector3.DOWN * .1, .4, .82, 0.0)
	for i in 10:
		var w := TAU * i / 10
		var p: Vector3 = l.on(o.x + cos(w) * 13, o.z + sin(w) * 13)
		if l.room(p.x, p.z) > 2: l.prop("props/bench.glb" if i % 2 else "props/sidewalk_planter.glb", p, -w + PI / 2, 1.3, 110)
	l.prop("props/gazebo.glb", l.on(-62, 22), 0, 1.5, 180, true)
	l.prop("props/playground_slide_tower.glb", l.on(-86, 16), 1.0, 1.4, 170)
	l.prop("props/playground_swing_set.glb", l.on(-76, 34), .3, 1.4, 170)
	# ---- the jump over the creek
	l.flags_over(v(-14, -46), 1)
	# ---- the wetland boardwalk
	for q in [[-14, -60], [0, -62], [-26, -84], [-6, -86], [10, -84], [-44, -84], [-34, -60], [22, -20], [4, 12], [-6, 14], [14, 44], [24, 86]]: l.reeds(Vector3(q[0], 0, q[1]) * t.SCALE, 26, 9.0, g)
	for z in [-92, -80, -62, -30, -8, 10, 44, 88]: l.pads_on_water(Vector3(l.creek_x(z * t.SCALE), 0, z * t.SCALE), 16, 7.0, g)
	for q in [[-70, .4], [-22, 2.0], [16, 1.0], [48, .2]]: l.prop("wildlife/great_blue_heron.glb", Vector3(l.creek_x(q[0] * t.SCALE) + 6.5, t.water + .1, q[0] * t.SCALE), q[1], 1.7, 90)
	for q in [[-84, 1.4], [-14, .3], [40, 2.2]]: l.prop("wildlife/turtle_on_log.glb", Vector3(l.creek_x(q[0] * t.SCALE) - 3, t.water, q[0] * t.SCALE), q[1], 2.4, 80)
	for q in [-33, -36, 6, 9, 80]: l.prop("wildlife/mallard.glb", Vector3(l.creek_x(q * t.SCALE) + sin(q) * 3, t.water, q * t.SCALE), q, 1.5, 80)
	# ---- the bend around the big meadow
	for q in [[-146, -4, .5], [-150, 3, 1.2], [-141, 40, 2.2], [66, -62, .3], [-60, -34, 2.0]]: l.prop("wildlife/white_tailed_deer.glb", l.on(q[0] * 1.09, q[1] * 1.09), q[2], 1.4, 120)
	l.prop_beside("props/trailhead_kiosk.glb", v(-100, -56), -1, 2.2, 0, 1.5)
	l.prop_beside("props/picnic_table.glb", v(-132, 8), -1, 4, .4, 1.3, 90)
	l.prop_beside("props/hammock.glb", v(-132, -10), 1, 5, .4, 1.4, 90)
	for q in [[62, -46], [20, -46], [-60, -70], [-90, -70], [64, 14], [-36, -34], [-88, 62], [70, 62]]: l.prop_beside("props/bench.glb", v(q[0], q[1]), 1, 1.6, PI, 1.3, 90)
	for q in [[86, 40], [-36, 22], [50, -70], [-78, -70], [-20, 62], [-114, 44]]: l.prop_beside("props/mile_marker.glb", v(q[0], q[1]), 1, .9, 0, 1.4, 90)
	# ---- lamps along the straights, woods, hills, sky
	var keep := func(x, z): return Vector2(x - o.x, z - o.z).length() > 14 and Vector2(x + 62, z - 22).length() > 5 and not (z > 70 and z < 106 and x > -112 and x < 66) and Vector2(x - isle.x, z - isle.z + 6).length() > 7
	l.border(g, [4, 6, 5, 0, 4, 9, 6, 1], [3, 0, 3, 1], keep, .5)
	l.wood(g, 1200, [0, 1, 2, 4, 5, 6, 8, 9, 0, 1, 4, 7], Vector2(-230, -165), Vector2(180, 165), Vector2(5.0, 9.5), 3.0, func(x, z): return Vector2(x - o.x, z - o.z).length() > 17 and Vector2(x + 62, z - 22).length() > 5 and not (z > 74 and z < 106 and x > -112 and x < 66) and Vector2(x - isle.x, z - isle.z + 6).length() > 6)
	l.wood(g, 500, [0, 1, 8, 9, 9, 4], Vector2(-330, -280), Vector2(300, 290), Vector2(8, 14), 60.0)
	l.hills(Vector2(-10, 0), 370, [Color("7f9d62"), Color("8aa9a0"), Color("a4bfc6")], 74.0)
	l.clouds(g)
	l.balloon(Vector3(70, 52, -130), 9, Color("dd6b3f"), Color("f7b84b"))
	l.balloon(Vector3(-150, 74, -170), 8, Color("2f8f8a"), Color("f0a9b8"))
	l.balloon(Vector3(150, 66, 90), 8, Color("5b8fd0"), Color("ffdf8f"))

