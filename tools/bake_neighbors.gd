extends SceneTree
## godot --headless --path game -s "$PWD/tools/bake_neighbors.gd" -- --write
const Kit = preload("res://content/char_kit.gd")
const Wardrobe = preload("res://content/neighbor_wardrobe.gd")
const Tailor = preload("res://../tools/town_tailor.gd")
const Reduce = preload("res://../tools/wardrobe_lod.gd")
const DEST := "res://assets/characters/town/"
const FAMILIES := ["average_male","average_female","child","elder"]

func _initialize(): run.call_deferred()

func run():
	var write := "--write" in OS.get_cmdline_user_args()
	if write: DirAccess.make_dir_recursive_absolute(DEST)
	if "--riders-only" in OS.get_cmdline_user_args():
		for build in ["male","female"]: bake_riders(build,write)
		quit()
		return
	for family: String in FAMILIES:
		var stock := Wardrobe.new()
		var base := Kit.template(Kit.NPC % family)
		stock.binding = base.mi.body.skin.duplicate()
		stock.mount = base.parent.body
		stock.bare = base.bare.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
		for far in [false,true]:
			var source := Kit.template(Kit.NPC % (family+("_lod1" if far else "")))
			var parts: Dictionary = stock.distant if far else stock.primary
			var cut := Tailor.new(stock.binding,far)
			for key in base.order:
				if key=="prop_bike":
					stock.bike_mount = base.parent[key]
					stock.bikes.append(Tailor.new(stock.binding,far).bicycle())
					continue
				if key=="body": cut.body()
				elif key.begins_with("face_"): cut.face(key.trim_prefix("face_"))
				elif key.begins_with("hair_"): cut.hair(key.trim_prefix("hair_"))
				elif key.begins_with("outfit_"): cut.outfit(key.trim_prefix("outfit_"))
				elif key=="prop_helmet": cut.hat("helmet")
				else:
					parts[key] = Kit._arrays_of(source,key)
					continue
				parts[key] = cut.finish()
			for hat in ["cap","bucket","ranger","garden","backwards","visor","headlamp","bandana","helmet"]:
				cut.hat(hat)
				parts["trim_"+hat] = cut.finish()
			for detail in Tailor.TRIM:
				cut.trim(detail)
				parts["trim_"+detail] = cut.finish()
			var triangles := 0
			for k in ["body","face_oval","hair_swept","outfit_casual"]:
				triangles += parts[k][0][1]/3
			print(family," distant=" if far else " close=",triangles," triangles (casual), ",parts.size()," parts.")
		if not write: continue
		var path := DEST+family+".res"
		if ResourceSaver.save(stock,path,ResourceSaver.FLAG_COMPRESS)!=OK:
			push_error("Save failed: "+path)
			quit(1)
			return
	for build in ["male","female"]: bake_riders(build,write)
	quit()

# Use exactly the same body, clothes and helmet as the player. The crowd
# never has to read back a single vertex array from the GPU at ride time.
func bake_riders(build: String, write: bool):
	var family := "rider_wardrobe_"+build
	var stock := Wardrobe.new()
	var base := Kit.template(Kit.RIDER % family)
	stock.bare = base.bare.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	stock.binding = base.mi.body.skin.duplicate()
	stock.mount = base.parent.body
	for key in base.order:
		var glasses: bool = key=="face_glasses"
		var model := load("res://sunday/cast/%s_%s.res"%[build,"face_oval" if glasses else key]) as ArrayMesh
		assert(model!=null,key)
		if glasses:
			# People on the trail wear the round pair in plain ink, as part of the face.
			var pair: Array = Kit.part_arrays(load("res://sunday/cast/%s_glasses_round.res"%build))
			for i in pair[0][4].size():
				pair[0][4][i] = Color("352b35").srgb_to_linear()
				pair[0][5][i].x = .01
			model = Kit.mesh_of(Kit.merge_arrays([Kit.part_arrays(model),pair]))
		stock.primary[key] = Kit.part_arrays(model)
		var simple := Reduce.reduce(model,maxi(24,model.surface_get_array_index_len(0)/24))
		stock.distant[key] = Kit.part_arrays(simple)
	print(family, " dressed ",stock.primary.size()," touring parts")
	if write:
		var result := ResourceSaver.save(stock,DEST+family+".res",ResourceSaver.FLAG_COMPRESS)
		assert(result==OK, family)
