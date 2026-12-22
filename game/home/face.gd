extends RefCounted
# Her face asleep, and her face with a cat under her hand. The printed face blinks by itself (sunday/expression.gdshaderinc);
# these are the same material with the lids kept down, or with the happy curve. Everything else about it stays the kit's own.
const CHARS = preload("res://content/char_kit.gd")
static var _moods := {}

static func _material(mood: String) -> ShaderMaterial:
	if not _moods.has(mood):
		var shader := Shader.new()
		var plain: String = CHARS.material().shader.code
		# A clock that stands still in the middle of the blink, whoever's face it is.
		var lids := "40.*(3.6+.17*mod(floor(UV.x+.5)-2.,5.))+.84-.843*(floor(UV.x+.5)-2.),0.)" if mood == "asleep" else "TIME,1.)"
		shader.code = plain.replace("TIME,0.)", lids)
		var material := ShaderMaterial.new()
		material.shader = shader
		_moods[mood] = material
	return _moods[mood]

# mood: "" (as always), "asleep" or "happy"
static func wear(p: Node, mood: String):
	var body: Node = p.get("visual")
	if body == null: return
	for mesh: MeshInstance3D in body.find_children("face_*", "MeshInstance3D", true, false):
		if not mesh.has_meta("plain_face"):
			if mood == "": continue
			mesh.set_meta("plain_face", mesh.material_override)
		mesh.material_override = mesh.get_meta("plain_face") if mood == "" else _material(mood)
