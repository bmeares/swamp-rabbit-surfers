extends "res://../tools/bake_b83_party_tiles.gd"
var test_failures := 0
var test_checks := 0
func check(ok: bool, label: String):
	test_checks += 1
	if not ok: test_failures += 1
	print("PARTY_TILE_BAKER_TEST ", "PASS " if ok else "FAIL ", label)
func run():
	for node in root.get_children(): node.process_mode = Node.PROCESS_MODE_DISABLED
	var ultra := {"stream":1200.0,"terrain":4000.0,"full":80.0,"young":190.0}
	var sources := {"res://world/terrain.gd":"recipe-md5","res://data/world.json":"world-md5"}
	var good := {"version":"2.52.0","expected_version":"2.52.0","quality":"Ultra","density":1.0,"tier":ultra,"expected_tier":ultra,"source_files":sources,"expected_sources":sources,"tile_inputs":["res://world/terrain.gd","res://data/world.json"],"raw_sources_valid":true,"namespace_clean":true}
	check(not identity_checks(good).values().has(false), "the exact native version, density, Ultra tier and source identities pass all four guards")
	var bad := good.duplicate(true)
	bad.version = "2.50.0"
	check(not identity_checks(bad).pack_version, "an old PCK version is rejected before tile generation")
	bad = good.duplicate(true)
	bad.density = 0.5
	check(not identity_checks(bad).density, "half-density geometry cannot be labeled as full Ultra")
	bad = good.duplicate(true)
	bad.tier = ultra.duplicate()
	bad.tier.full = 30.0
	check(not identity_checks(bad).quality_tier, "a High distance recipe cannot be labeled as the exact Ultra tier")
	bad = good.duplicate(true)
	bad.source_files = sources.duplicate()
	bad.source_files["res://world/terrain.gd"] = "old-recipe"
	check(not identity_checks(bad).provenance, "old packed recipe provenance is rejected even with the same version")
	bad = good.duplicate(true)
	bad.raw_sources_valid = false
	check(not identity_checks(bad).provenance, "a changed raw packed dependency is rejected")
	bad = good.duplicate(true)
	bad.namespace_clean = false
	check(not identity_checks(bad).provenance, "loose source files absent from the PCK cannot contaminate a native tile signature")
	bad = good.duplicate(true)
	bad.tile_inputs.append("res://missing-dependency")
	check(not identity_checks(bad).provenance, "all ordered tile dependencies require full source provenance")
	var signature := cache_signature(["res://nonexistent-packed-script"], "2.52.0", "fixture-format")
	check(signature.key == "fixture-format|2.52.0|Ultra|1.00|-".md5_text() and signature.stamp == "Ultra\n" + "fixture-format|2.52.0|-".md5_text(), "cache identity preserves the actual absent-raw FileAccess marker used by packed scripts")
	var high := good.duplicate(true)
	high.quality = "High"; high.expected_tier = ultra.duplicate(); high.expected_tier.full = 30.0; high.tier = high.expected_tier.duplicate()
	check(not identity_checks(high).values().has(false), "the genuine High tier is accepted under its own quality identity")
	high.tier = ultra
	check(not identity_checks(high).quality_tier, "an Ultra recipe cannot be relabeled as High")
	var high_signature := cache_signature(["res://nonexistent-packed-script"], "2.52.0", "fixture-format", "High")
	check(high_signature.key != signature.key and high_signature.stamp.begins_with("High\n"), "each quality gets its own destination namespace")
	print("PARTY_TILE_BAKER_TEST_RESULT checks=",test_checks," failures=",test_failures)
	quit(test_failures)
