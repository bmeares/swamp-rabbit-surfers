extends "res://../tools/check_reedy.gd"
# The shores of the pools and of the river under the falls: where interact/swim.gd says there is water, no dry ground or stone may
# stand out of it, and where the drawn water is deep nobody walks on its bottom. Every half metre, 12 s.
#   tools/run_check.sh probe_falls_pool_bank [-- --list]

func tag() -> String: return "FALLS_POOL_BANK"

func run():
	await stage()
	rider("walk", Vector2(-27.7, 76.1))
	var swim := swimmer()
	var every := "--list" in OS.get_cmdline_user_args()
	var wet := 0; var deep := 0; var dry := []; var walks_under := []
	for xi in range(-32, 84):
		for zi in range(112, 292):
			var at := Vector2(xi * 0.5 + 0.0013, zi * 0.5 + 0.0017)
			var water: Dictionary = swim.water_at(at)
			var solid := down(at, -2.0, -22.0)   # from under the bridge
			if solid.is_empty(): continue
			if water.kind == "pool" and water.depth > 0.001:
				wet += 1
				if solid.position.y > water.surface + 0.05:
					dry.append([solid.position.y - water.surface, "%s on %s" % [pt(at), solid.collider.name]])
			var seen := down(at, -2.0, -22.0, WET)
			if seen.is_empty() or str(seen.collider.name) != "water" or seen.position.y > swim.POOL_BELOW - 0.5 or seen.position.y - solid.position.y < swim.SWIM_DEPTH + 0.2: continue
			deep += 1
			if water.depth <= swim.SWIM_DEPTH: walks_under.append([seen.position.y - solid.position.y, pt(at)])
	if every: for e in dry + walks_under: print("  ", e)
	# the numbers have a sample every half metre: a few places on the edge of a stone may be off
	check(wet > 2500 and dry.size() <= wet / 50, "no dry ground stands where one swims: %d of %d wet places; %s" % [dry.size(), wet, worst(dry)])
	check(deep > 1500 and walks_under.size() <= deep / 50, "nobody walks on the bottom of deep water: %d of %d deep places; %s" % [walks_under.size(), deep, worst(walks_under)])
	done()
