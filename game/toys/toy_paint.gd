extends RefCounted
# Two small, deterministic textures for the toys. Made once, never per frame.
static var _textures: Dictionary={}
static var _materials: Dictionary={}
static func mat(kind: String,color: Color) -> StandardMaterial3D:
 var key:=kind+":"+color.to_html()
 if _materials.has(key): return _materials[key]
 var material:=StandardMaterial3D.new()
 material.albedo_color=color; material.albedo_texture=_texture(kind)
 material.roughness=.88 if kind=="rubber" else .42
 material.metallic=0
 material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
 _materials[key]=material
 return material
static func _texture(kind: String) -> ImageTexture:
 if _textures.has(kind): return _textures[kind]
 var image:=Image.create(128,128,false,Image.FORMAT_RGBA8)
 for y in 128:
  for x in 128:
   var noise:=float(posmod(x*47+y*83+x*y*3,31))/31.0
   var shade:=.92+noise*.08
   if kind=="rubber": shade=.68+noise*.05+(.16 if (x/6+y/6)%2==0 else 0)
   image.set_pixel(x,y,Color(shade,shade,shade))
 image.generate_mipmaps()
 var texture:=ImageTexture.create_from_image(image); _textures[kind]=texture; return texture
