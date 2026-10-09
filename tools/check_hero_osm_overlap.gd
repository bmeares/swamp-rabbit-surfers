extends SceneTree
func _initialize():
	var world=load("res://world/world_builder.gd").new()
	var host=PackedVector2Array([Vector2(0,0),Vector2(40,0),Vector2(40,40),Vector2(0,40)])
	world.dt_list=[{"slug":"hotel_test","footprint":[[[0,0],[40,0],[40,40],[0,40]]]}]
	world.dt_polys=[[host,Rect2(0,0,40,40),0]]
	world.dt_grid={Vector2i(0,0):PackedInt32Array([0])}
	world.dt_hero_skins={"hotel_test":[{}]}
	var duplicate=PackedVector2Array([Vector2(10,0),Vector2(30,0),Vector2(30,40),Vector2(10,40)])
	assert(world._dt_hero_replaces(duplicate),"split OSM outline must defer to source hero")
	duplicate.reverse()
	assert(world._dt_hero_replaces(duplicate),"reversed frontage remainder must also defer")
	var neighbor=PackedVector2Array([Vector2(39,0),Vector2(59,0),Vector2(59,40),Vector2(39,40)])
	assert(not world._dt_hero_replaces(neighbor),"minor neighboring overlap must remain")
	world.dt_hero_skins.clear()
	assert(not world._dt_hero_replaces(duplicate),"ordinary city hosts must retain normal matching rules")
	world.free()
	print("PASS: duplicate hero OSM outline suppressed; neighbor and ordinary hosts preserved")
	quit()
