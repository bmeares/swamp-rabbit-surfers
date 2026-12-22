extends RefCounted
## The photo from the long table at the end of Sunday Rides, framed for her cottage. home/home.gd asks for it,
## home/souvenirs.gd makes the frame and home/decor_kit.gd puts the photo in; she can move it like every other picture.
const PRINT := "user://sunday_table.jpg"
const ID := "sunday_table"
const WORDS := "The long table at the café, on a Sunday."

static var _print: Texture2D
static var _taken := 0

static func hang(home: Node):
	if home.owned_n(ID)>0 or not FileAccess.file_exists(PRINT): return
	home.grant_item(ID,{"id":ID,"name":"Tea under the sails","desc":WORDS,"kind":"wall","color":"c8a060","souvenir":true})
	home._toasts.append(["Your cottage","A photo for your wall",WORDS])

static func picture() -> Texture2D:
	var taken := FileAccess.get_modified_time(PRINT) if FileAccess.file_exists(PRINT) else 0
	if taken==0: return null
	if _print==null or taken!=_taken:
		var image := Image.load_from_file(PRINT)
		if image==null: return null
		image.generate_mipmaps()
		_print = ImageTexture.create_from_image(image)
		_taken = taken
	return _print

static func sheet() -> Node3D:
	var item := MeshInstance3D.new()
	item.name = "SundayPhoto"
	var quad := QuadMesh.new()
	quad.size = Vector2(.735,.49)
	item.mesh = quad
	var paper := StandardMaterial3D.new()
	paper.albedo_texture = picture()
	paper.roughness = .9
	paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	item.material_override = paper
	item.position.z = .012
	return item
