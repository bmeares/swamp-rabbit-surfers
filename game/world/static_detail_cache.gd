extends RefCounted
# Portable authored geometry, cooked from the real builders. Runtime-only
# registrations are restored explicitly; live landmark streaming stays outside.
const VERSION := 1
const MANIFEST := "res://data/static_detail_cache.json"
const DIRECTORY := "res://assets/world/static_detail"
const REQUIRED_GROUPS := ["falls_district","bank_rails","plazas","corridors"]
const INPUTS := [
	"res://world/road_spans.gd", "res://world/bridge_sections.gd", "res://data/content/road_spans.json",
	"res://ui/ui_fonts.gd", "res://ui/fonts/sourcesans3/SourceSans3.ttf",
	"res://world/duke_library.gd",
	"res://world/spinning_yard.gd", "res://world/spinning_rail.gdshader",
	"res://world/pinehurst.gd",
	"res://world/marquette.gd", "res://world/haywood_stripes.gdshader",
	"res://world/motor_mile.gd", "res://world/expo_drive.gd", "res://world/memorial_hospital.gd", "res://world/memorial_hospital.gdshader", "res://world/haywood_mall.gd", "res://world/wade_hampton.gd", "res://world/sunrift.gd", "res://world/gather_gvl.gd", "res://world/cu_icar.gd", "res://world/reedy_road_bridges.gd", "res://world/sc_childrens_theatre.gd", "res://world/legacy_park.gd", "res://world/trailblazer_park.gd", "res://world/shoeless_joe_museum.gd", "res://world/mcpherson_park.gd", "res://world/furman_gardens.gd", "res://world/conestee_preserve.gd", "res://world/paris_mountain_park.gd", "res://world/kroc_sports_park.gd", "res://world/gateway_park_tr.gd", "res://world/pickwick.gdshader", "res://data/corridor_buildings.bin",
	"res://world/passerelle.gd", "res://world/market/passerelle.gdshader", "res://world/market/passerelle.res", "res://world/market/passerelle_far.res", "res://world/market/passerelle_solid.res", "res://world/falls_cottage.gd", "res://world/market/falls_cottage.gdshader", "res://world/market/falls_cottage.res", "res://world/market/falls_cottage_far.res", "res://world/market/falls_cottage_solid.res",
	
	"res://world/survivors_park.gd", "res://world/market/survivors_pavilion.res", "res://world/market/survivors_pavilion_far.res", "res://world/market/survivors_park.gdshader",
	"res://world/market/survivors_leap.res", "res://world/market/survivors_leap_far.res",
	
	"res://world/quarry_garden.gd", "res://world/market/quarry_walk.res", "res://world/market/quarry_stone.res", "res://world/market/quarry_water.res", "res://world/market/quarry_borders.res", "res://world/market/quarry_meadow.res", "res://world/market/quarry_azaleas.res", "res://world/market/quarry_collision.res", "res://world/market/quarry_leaf.gdshader", "res://world/market/quarry_water.gdshader", "res://world/market/quarry_stone.gdshader",
	
	"res://world/huguenot.gd", "res://world/market/huguenot.res", "res://world/market/huguenot_far.res", "res://world/market/huguenot_solid.res", "res://world/market/huguenot_walk.res", "res://world/market/huguenot.gdshader",
	
	"res://world/reedy_stage.gd", "res://world/market/reedy_circle.res", "res://world/market/reedy_circle_collision.res", "res://world/market/ironwork.gdshader",
	"res://world/static_detail_cache.gd", "res://world/falls_district.gd", "res://world/linky_walks.gd", "res://world/market/garden_pavers.gdshader", "res://world/market/river_lodge.res", "res://world/market/river_lodge_far.res", "res://world/market/lodge.gdshader", "res://world/market/riverwalk.gdshader", "res://world/paperclip.gd",
	"res://world/pendleton.gd", "res://world/pendleton.gdshader",
	"res://world/one_city_plaza.gd", "res://world/one_city_plaza.gdshader",
	"res://world/downtown_plaza_details.gd", "res://world/civic_mesh.gd", "res://world/west_end.gd", "res://world/camperdown_plaza.gd", "res://world/camperdown_fronts.gd",
	"res://world/poinsett_plaza.gd", "res://world/poinsett_plaza.gdshader",
	"res://world/poinsett_fronts.gd", "res://world/court_square.gdshader",
	"res://world/poinsett_spring.gd",
	"res://assets/v3/poinsett_boar/porcellino.glb", "res://assets/v3/poinsett_boar/porcellino_far.glb",
	"res://world/camperdown_pavers.gdshader", "res://world/camperdown_totems.gdshader",
	"res://ui/fonts/fraunces/Fraunces.ttf", "res://world/market/charcoal_shade.res", "res://world/market/one_table.res", "res://assets/v2/foliage/canopy/willow_oak_limbed_young_lod1.glb",
	"res://world/canopy.gd", "res://world/canopy.gdshader", "res://world/reedy_field.gd", "res://data/falls_field.bin", "res://world/liberty.gd",
	"res://world/falls_cascade.gdshader", "res://world/tex_alias.gd", "res://data/terrain_tex.bin",
	"res://assets/v2/foliage/canopy/shrub_round.glb", "res://assets/v3/falls_core.glb", "res://assets/v2/downtown/downtown_catalog.json",
	"res://data/railbed.json", "res://data/landmark_bounds.json", "res://data/texture_alias.json", "res://world/deck_clean.gd", "res://data/walk_twins.json",
	"res://world/focus.gd", "res://world/bridge_timber.gdshader", "res://world/falls_brick.gdshader",
	"res://world/landmark_skirts.gd", "res://world/landmark_signs.gd", "res://world/honor_plaza.gd", "res://world/unity_grounds.gd", "res://assets/v3/unity/honor_plaza.json", "res://assets/v3/unity/unity_grounds.json", "res://world/north_town.gd", "res://assets/v3/north/north_shops.json"]
const REQUIRED := ["res://world/world_builder.gd", "res://world/terrain.gd", "res://data/world.json", "res://data/landmarks.json",
	"res://data/falls_district.json", "res://data/heightmap_4m.bin", "res://data/heightmap_4m.rgba.bin", "res://data/path_grade.json"]
var quality := ""
var cook_dir := ""
var manifest_path := MANIFEST
var profile := {}
var io := {}
var worker := -1
var records := {}
var stats := {"loaded": [], "missed": [], "load_ms": 0.0}

func begin(q: String, density: float, enabled: bool, target := "", runtime_profile: Dictionary={}) -> void:
	quality = q
	cook_dir = target
	profile=runtime_profile.duplicate(true)
	if not enabled or not target.is_empty() or "--no-static-detail-cache" in OS.get_cmdline_user_args(): return
	if OS.has_feature("web") or OS.has_feature("mobile") or RenderingServer.get_current_rendering_method()=="gl_compatibility":
		io.reason="renderer platform";return
	if not load("res://world/canopy.gd").on():
		io.reason="canopy override";return
	worker = WorkerThreadPool.add_task(_validate.bind(manifest_path,q,density,io,profile),false,"authored detail signature")

static func _validate(path: String, q: String, density: float, out: Dictionary, expected_profile: Dictionary={}) -> void:
	var started:=Time.get_ticks_usec()
	var data=JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not data is Dictionary or int(data.get("version",0)) != VERSION:
		out.reason="missing manifest";return
	var recipe: Dictionary=data.get("qualities",{}).get(q,{})
	if recipe.is_empty() or not is_equal_approx(float(recipe.get("density",-1.0)),density):
		out.reason="quality recipe";return
	if not expected_profile.is_empty() and recipe.get("profile",{})!=expected_profile:
		out.reason="runtime profile";return
	for source: String in INPUTS+REQUIRED:
		if not data.get("inputs",{}).has(source): out.reason="incomplete signature: "+source;return
	for key: String in REQUIRED_GROUPS:
		if not recipe.get("scenes",{}).has(key): out.reason="incomplete authored recipe: "+key;return
	var bootstrap=JSON.parse_string(FileAccess.get_file_as_string("res://data/bootstrap/manifest.json")) if FileAccess.file_exists("res://data/bootstrap/manifest.json") else {}
	for source: String in data.get("inputs",{}):
		var actual:=FileAccess.get_md5(source) if FileAccess.file_exists(source) else str(bootstrap.get("files",{}).get(source,""))
		if actual.is_empty() or actual != str(data.inputs[source]):
			out.reason="source changed: "+source;return
	for key: String in recipe.get("scenes",{}):
		var record: Dictionary=recipe.scenes[key]
		if not FileAccess.file_exists(str(record.get("path",""))) or FileAccess.get_md5(record.path) != str(record.get("md5","")):
			out.reason="cooked scene changed: "+key;return
	out.scenes=recipe.scenes
	out.validation_ms=(Time.get_ticks_usec()-started)/1000.0

func finish_read() -> void:
	if worker >= 0:
		WorkerThreadPool.wait_for_task_completion(worker);worker=-1

func fetch(key: String, host: Node) -> Dictionary:
	finish_read()
	if not io.get("scenes",{}).has(key):
		stats.missed.append(key);return {}
	var started:=Time.get_ticks_usec()
	# Resources must be local to this world: snow/night changes cannot mutate a
	# second scene or persist across another launch from the title.
	var packed=ResourceLoader.load(io.scenes[key].path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
	if not packed is PackedScene: stats.missed.append(key);return {}
	var bundle: Node=packed.instantiate()
	var state: Dictionary=bundle.get_meta("state",{})
	var nodes: Array=[]
	for child: Node in bundle.get_children():
		_clear_owners(child);bundle.remove_child(child);host.add_child(child);nodes.append(child)
	bundle.free()
	stats.loaded.append(key);stats.load_ms+=(Time.get_ticks_usec()-started)/1000.0
	return {"nodes":nodes,"state":state}

static func _clear_owners(node: Node) -> void:
	node.owner=null
	for child: Node in node.get_children(): _clear_owners(child)

static func _owners(node: Node, root: Node, source: Node) -> void:
	# The bundle owns every copied child. Reinstancing a nested GLB would add its children twice.
	node.scene_file_path = ""
	for group: StringName in source.get_groups():
		if node.is_in_group(group): node.remove_from_group(group)
		node.add_to_group(group,true)
	for index in node.get_child_count():
		var child:=node.get_child(index)
		child.owner=root;_owners(child,root,source.get_child(index))

func record(key: String, nodes: Array, state: Dictionary={}) -> void:
	if cook_dir.is_empty(): return
	var bundle:=Node3D.new();bundle.name="AuthoredDetail"
	bundle.set_meta("state",state)
	for original: Node in nodes:
		# No scripts or signal closures from a live builder are baked. Static
		# native properties, shared resources, hierarchy and group membership are.
		var copy: Node=original.duplicate(Node.DUPLICATE_GROUPS)
		bundle.add_child(copy);copy.owner=bundle;_owners(copy,bundle,original)
	var packed:=PackedScene.new()
	var path:=cook_dir.path_join(quality.to_lower()+"_"+key+".scn")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cook_dir))
	var error:=packed.pack(bundle)
	if error == OK: error=ResourceSaver.save(packed,path,ResourceSaver.FLAG_COMPRESS)
	bundle.free()
	if error != OK:
		push_error("Could not cook authored detail: "+path);return
	records[key]={"path":path,"md5":FileAccess.get_md5(path)}

static func bind_falls(world: Node, nodes: Array, state: Dictionary) -> void:
	world.trail_index()
	world.falls_bench_register(state.get("bench_segs",[]))
	world.stats.falls_district=state.get("stats",{}).duplicate(true)
	for node: Node in nodes:
		var shrubs:=node.find_child("garden_shrub_beds",true,false) as MultiMeshInstance3D
		if shrubs and shrubs.material_override is ShaderMaterial and shrubs.material_override.has_meta("canopy_sp"):
			var canopy: Script=load("res://world/canopy.gd")
			shrubs.material_override=canopy.material(canopy.src("res://assets/v2/foliage/shrub_round.glb"),"",true)

class NightBinding:
	extends Node
	var environment: Node
	var glow: ShaderMaterial
	var fabric: StandardMaterial3D
	func update() -> void:
		if not is_instance_valid(environment): return
		var day: float=1.0-smoothstep(18.0,20.5,environment.hour) if environment.hour>12 else smoothstep(5.0,7.5,environment.hour)
		if glow: glow.set_shader_parameter("night",1.0-day)
		if fabric: fabric.emission_energy_multiplier=(1.0-day)*.40
	func _exit_tree() -> void:
		if is_instance_valid(environment) and environment.changed.is_connected(update): environment.changed.disconnect(update)

static func bind_plaza(world: Node, nodes: Array) -> void:
	var environment: Node=world.get_parent().get("env") if world.get_parent() else null
	for node: Node in nodes:
		if node.name != "CamperdownPlaza" and node.name != "PoinsettPlaza": continue
		var grove := node.get_node_or_null("Plaza_grove" if node.name == "CamperdownPlaza" else "Courtyard_elms") as MultiMeshInstance3D
		if grove:
			var canopy: Script = load("res://world/canopy.gd")
			var path := "res://assets/v2/foliage/canopy/willow_oak_limbed_young_lod1.glb"
			grove.material_override = canopy.lacebark(path) if node.name == "PoinsettPlaza" else canopy.material(path,"")
		if environment == null or node.name != "CamperdownPlaza": continue
		var binding:=NightBinding.new();binding.environment=environment
		var bobbins:=node.find_child("Common_Thread_illuminated_bobbins",true,false) as MeshInstance3D
		var shades:=node.find_child("GuildWorks_fabric_shades",true,false) as MeshInstance3D
		if bobbins: binding.glow=bobbins.material_override as ShaderMaterial
		if shades: binding.fabric=shades.material_override as StandardMaterial3D
		node.add_child(binding);environment.changed.connect(binding.update);binding.update()
