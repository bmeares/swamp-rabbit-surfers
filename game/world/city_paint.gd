extends Node
## The city and its streamed tiles share a small set of materials. Paint each
## resource once, including materials first seen after fast travel.
const Canopy = preload("res://world/canopy.gd")
const PARK := preload("res://world/park_canopy.gdshader")
const PRINT := preload("res://world/leaf_print.png")
const LANTERN := preload("res://world/market/lantern.res")
const LANTERN_FAR := preload("res://world/market/lantern_far.res")
const PLANTER := preload("res://world/market/planter.res")
const PLANTER_FAR := preload("res://world/market/planter_far.res")
const STREET := {
	"asphalt": "534e4b", "worn": "78736c", "gutter": "443d3a",
	"concrete": "d8c5a6", "curb": "f1dfbf", "brick": "a55139",
	"brick_alt": "bd7559", "yellow": "ffca4b", "white": "fff4d4"
}
static var _awnings := {}
var _season := ""
var _canopy_season := ""
var _streets: ShaderMaterial

func _ready():
	name = "CityPaint"
	get_parent().changed.connect(_season_changed, CONNECT_DEFERRED)
	get_tree().node_added.connect(_paint)
	_season_changed()

func _season_changed():
	var season: String = get_parent().season
	# World applies the season once after the initial build, then on changes.
	# Its first application can happen after these materials enter the tree.
	if _season == season and _canopy_season == Canopy.season: return
	_season = season
	_canopy_season = Canopy.season
	for mat: ShaderMaterial in Canopy.mats.values():
		_leaves(mat)

func _leaves(mat: ShaderMaterial):
	var species: String = mat.get_meta("canopy_sp")
	if mat.shader != PARK:
		mat.shader = PARK
		mat.set_shader_parameter("leaf_print",PRINT)
		Canopy._paint(mat,species,_season)
	var pair := Canopy._row(species, _season)
	if species=="southern_magnolia" and _season in ["spring","summer"]:
		mat.set_shader_parameter("bloom_color",Color("fff2c4"))
		mat.set_shader_parameter("bloom",.18)
		mat.set_shader_parameter("bloom_far",.065)  # single large flowers in dark leaves: the share the print has close by, or whole clumps look bleached
	if species=="red_maple" and _season=="spring":
		mat.set_shader_parameter("bloom_color",Color("eea075"))
		mat.set_shader_parameter("bloom",.12)
	# Keep the species, seasonal progression, blooms and winter thinning. A
	# cooler interior and yellow-green highlights separate overlapping crowns.
	var dark := Color(pair[0])
	var light := Color(pair[1])
	if dark.g > dark.r:
		dark = dark.lerp(Color("23573f"), .49)
		light = light.lerp(Color("8ab759"), .44)
	elif _season == "fall":
		dark = dark.lerp(Color("885040"), .20)
		light = light.lerp(Color("ffbc4e"), .38)
	mat.set_shader_parameter("leaf_color", dark)
	mat.set_shader_parameter("leaf_color2", light)
	mat.set_shader_parameter("top_light", .62)
	mat.set_shader_parameter("ao_strength", .62)
	mat.set_shader_parameter("rim", .18)
	mat.set_shader_parameter("backlight", .35)
	# The low crowns beside the Unity Park trail can fill the top half of
	# the bike camera before the trunk comes into view. Ease them back early.
	mat.set_shader_parameter("clear_near", 6.5)
	mat.set_shader_parameter("clear_ray", 5.95)
	mat.set_shader_parameter("bark_color", Color(Canopy.BARK.get(species,"594338")).lerp(Color("90523f"), .24))
	mat.set_meta("paint_season", _season)

## The painted mesh for one street layer, or null. The builder asks for it before it uploads the instance buffer.
## Changing the mesh of a filled MultiMesh makes Godot read that buffer back from the graphics card and wait
## for it: 7 to 8 ms for every cell of lamp posts on a Steam Deck.
static func street_mesh(layer: String) -> Mesh:
	var near := layer.begins_with("props_")
	if near or layer.begins_with("propslod1_"):
		if layer.contains("_lamp_post_main_st_"):
			return LANTERN if near else LANTERN_FAR
		if layer.contains("_sidewalk_planter_"):
			return PLANTER if near else PLANTER_FAR
	elif layer.begins_with("sfawning_storefront_"):
		var narrow := layer.contains("_narrow")
		var corner := layer.contains("_corner")
		var style := 2 if corner else (1 if narrow else 0)
		if not _awnings.has(style):
			_awnings[style] = preload("res://world/shop_garden.gd").new().make(narrow, corner)
		return _awnings[style]
	return null

func _paint(node: Node):
	if node is MeshInstance3D and node.material_override is ShaderMaterial:
		var tree_material := node.material_override as ShaderMaterial
		if tree_material.has_meta("canopy_sp") and tree_material.get_meta("paint_season", "") != _season:
			_leaves(tree_material)
		return
	if node is MultiMeshInstance3D:
		# The builder already gave these the painted mesh (street_mesh). They keep the original
		# transforms, distance ranges, shadows and lamp light pool, and share one night material.
		if node.multimesh and node.name.begins_with("props") and street_mesh(node.name):
			node.material_override = null
			return
		if node.has_meta("em") and node.name.contains("storefront_"):
			# The kit's albedo and night mask remain authored. Tint only the
			# per-world emissive copy, never a material shared with the GLB.
			var shell := node.material_override as BaseMaterial3D
			if shell:
				shell.albedo_color = Color(1.22,1.13,1.02)
			return
		var mat := node.material_override as ShaderMaterial
		if mat and mat.has_meta("canopy_sp") and mat.get_meta("paint_season", "") != _season:
			_leaves(mat)
		elif mat and node.name.begins_with("sfawning_storefront_"):
			mat.set_shader_parameter("garden", true)
	elif node is MeshInstance3D and node.name.begins_with("streets"):
		var mat := node.material_override as ShaderMaterial
		if mat and mat != _streets:
			_streets = mat
			for key in STREET:
				mat.set_shader_parameter(key, Color(STREET[key]))
