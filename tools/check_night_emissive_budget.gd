extends SceneTree

const WORLD := preload("res://world/world_builder.gd")

func _initialize() -> void:
	var world := WORLD.new()
	var first := StandardMaterial3D.new()
	first.set_meta("base_e", 3.0)
	world._emissive.append(first)
	world._apply_emissive_level(0.5)
	for _i in 60:
		world._apply_emissive_level(0.5)
	assert(world.night_emissive_update_count == 1, "steady night skips emissive material writes")
	assert(is_equal_approx(first.emission_energy_multiplier, 1.5), "emissive intensity matches night level")
	world._apply_emissive_level(0.51)
	assert(world.night_emissive_update_count == 1, "sub-threshold drift skips emissive writes")
	world._apply_emissive_level(0.53)
	assert(world.night_emissive_update_count == 2, "visible intensity change updates materials")
	assert(is_equal_approx(first.emission_energy_multiplier, 1.59), "material catches up at threshold")
	world._apply_emissive_level(0.0)
	assert(world.night_emissive_update_count == 3, "day transition updates emissive materials")
	assert(is_equal_approx(first.emission_energy_multiplier, 0.0), "day disables emissive intensity")
	print("NIGHT_EMISSIVE_PASS calls=64 material_passes=%d" % world.night_emissive_update_count)
	world.free()
	quit()
