extends RefCounted
## One continuous sculpt. Keep local X/Y for the surface artwork when
## fitting it to the original full-city skeleton or the miniature rider.
const STYLES = ["crop","mane","wavy","lowbun","long","swept","bob","pantsuit","curls","uniform"]
const WARDROBE = ["oval","round","freckles","beard"]
const CENTER = Vector3(0,1.575,0)

static func add_to(host: Node3D, look: Dictionary, wardrobe := false, rider := false, segments := 64) -> MeshInstance3D:
	var style := STYLES.find(look.hair)
	if look.outfit_style in ["pantsuit","uniform"]: style = STYLES.find(look.outfit_style)
	if wardrobe: style = 10+maxi(0,WARDROBE.find(look.face))
	if rider or look.get("her",false): style = 14
	var skin := Color(look.get("skin_colour","#f3c2a3"))
	var angular: bool = look.face in ["angular","stubble","beard"]
	var jaw := .243 if angular else (.225 if look.face=="round" else .201)
	var fullness := .35 if angular else .363
	var profile := [
		[-.329,.002,.002,.041],[-.32,.082,.078,.058],[-.293,.157,.156,.047],
		[-.257,jaw,.208,.039],[-.213,jaw*.47+.18,.252,.032],[-.16,fullness-.031,.286,.021],
		[-.112,fullness-.009,.301,.016],[-.093,fullness-.005,.306,.013],
		[-.078,fullness-.003,.308,.012],[-.065,fullness-.001,.31,.01],
		[-.041,fullness,.315,.005],[.01,fullness,.319,0],[.077,.347,.311,0],
		[.132,.324,.298,0],[.191,.289,.261,0],[.247,.237,.209,0],
		[.293,.171,.157,0],[.325,.094,.083,0],[.339,.001,.001,0]]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	if segments <= 24:
		var rows := [0, 3, 6, 10, 12, 14, 16, 18] if segments < 16 else [0,1,2,3,4,5,6,8,10,11,12,13,14,15,16,17,18]
		profile = rows.map(func(index): return profile[index])
	for j in profile.size():
		var row: Array = profile[j]
		for i in segments:
			var a := TAU*i/segments
			var v := Vector3(sin(a)*row[1],row[0],cos(a)*row[2]+row[3])
			var nose := Vector2(v.x/.039,(v.y+.074)/.026)
			if v.z>0: v.z += .016*exp(-nose.length_squared())
			var tint := skin
			tint.a = smoothstep(.045,.135,v.z)
			tool.set_color(tint)
			tool.set_uv(Vector2(2+style+v.x,v.y))
			tool.add_vertex(CENTER+v)
			if j>0:
				var k := (j-1)*segments
				var next := (i+1)%segments
				for ix in [i,i+segments,next,next,i+segments,next+segments]:
					tool.add_index(k+ix)
	tool.generate_normals()
	var model := MeshInstance3D.new()
	model.name = "Face"
	model.mesh = tool.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://sunday/face.gdshader")
	model.material_override = mat
	host.add_child(model)
	return model
