extends SceneTree
## Bake the new faces onto the original Story skeletons. Keeps one skinned
## surface per actor, with the distant LOD, props, and animation library intact.
const Kit = preload("res://content/char_kit.gd")
const Actor = preload("res://sunday/neighbors.gd")
const Skirt = preload("res://../tools/skirt.gd")
const OUTPUT = "res://sunday/cast/"
var parts := []
var bind := 0
var hips_bind := -1
var waist_level := 0.
var wardrobe := false
var hair_piece_active := false
var paint_channel := -1
var thighs := []    # the two bones that carry the cloth while a skirt is sewn
var skirt_top := Vector3.ZERO
var frame := Transform3D.IDENTITY

func _initialize():
	run.call_deferred()

func add_part(mesh: Mesh, xf: Transform3D, tint: Color, face := false, gingham := false):
	var a: Array = Kit.part_arrays(mesh)[0]
	var rot := xf.basis.inverse().transposed()
	var vertices: PackedVector3Array = a[2]
	var normals: PackedVector3Array = a[3]
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var channel := .01
	if wardrobe:
		# Skin and hair use the wardrobe palette in the city shader.
		if paint_channel >= 0:
			channel = paint_channel/8.
		elif hair_piece_active:
			channel = 3./8.
			tint = Color.WHITE*tint.g
		elif tint.r==tint.g and tint.g==tint.b or tint.r>.95 and tint.g>.6 and tint.b<.8:
			channel = 2./8.
	for i in vertices.size():
		vertices[i] = xf*vertices[i]
		normals[i] = (rot*normals[i]).normalized()
		if face:
			colors.append(a[4][i].srgb_to_linear())
			uv.append(a[5][i])
		else:
			colors.append(tint.srgb_to_linear())
			if gingham:
				uv.append(Vector2(.8+vertices[i].x,vertices[i].y))
			else:
				uv.append(Vector2(channel,.95+.05*normals[i].y))
		if thighs:
			var share := Skirt.hold(vertices[i]-skirt_top)
			bones.append_array([bind,thighs[0],thighs[1],0])
			weights.append_array([share.x,share.y,share.z,0.])
			continue
		var blend := 0.
		if hips_bind>=0:
			blend = 1.-smoothstep(waist_level+.061,waist_level+.31,vertices[i].y)
		bones.append_array([bind,maxi(0,hips_bind),0,0])
		weights.append_array([1.-blend,blend,0.,0.])
	a[4] = colors
	a[5] = uv
	a[6] = bones
	a[7] = weights
	parts.append([a])

func assemble(actor, xf: Transform3D):
	for child in actor.get_children():
		var color: Color = child.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR][0]
		add_part(child.mesh,xf*child.transform,color,child.name=="Face",child.name=="Gingham")
	var small := SphereMesh.new()
	small.radius = 1.0
	small.height = 2.0
	small.radial_segments = 10
	small.rings = 5
	for cell in actor.batches.values():
		for shape in cell:
			for entry in cell[shape]:
				var large: bool = entry[0].basis.get_scale().length()>.25
				var mesh: Mesh = small if shape=="round" and not large else actor._shape(shape)
				add_part(mesh,xf*entry[0],entry[1])
	actor.free()

# A skirt hangs from the hips and moves with the legs.
func drape(actor, skin: Skin):
	var carriers := []
	for side in [".L",".R"]:
		joint(skin,"thigh"+side)
		carriers.append(bind)
	skirt_top = joint(skin,"hips")
	thighs = carriers
	assemble(actor,Transform3D.IDENTITY)
	thighs = []

func joint(skin: Skin, bone: String) -> Vector3:
	for i in skin.get_bind_count():
		if skin.get_bind_name(i)==bone:
			bind = i
			return skin.get_bind_pose(i).inverse().origin
	assert(false,bone)
	return Vector3.ZERO

# Use the same patterns as the trail figures, cut at the original rig's
# joints. Rounded ends overlap so the elbow and knee stay closed in motion.
func tailor(look: Dictionary,skin: Skin,head: Vector3):
	var coat := Color(look.outfit_colour)
	var skin_color := Color(look.get("skin_colour","#f3c2a3"))
	var trousers := Color("34445a")
	if look.outfit_style in ["business","pantsuit"]: trousers = coat.darkened(.11)
	if look.hair in ["mane","long"]: trousers = Color("40628a")
	if look.hair=="curls": trousers = Color("76705a")
	var skirt: bool = look.outfit_style=="cardigan"
	var shorts: bool = look.hair=="curls"
	var f := head.y/1.55
	var hips := joint(skin,"hips")
	var hip_index := bind
	var waist := Actor.new()
	var cloth := Color("41314a")
	if skirt:
		var hem := [-.452,.304,.19,0]
		waist.sew(Skirt.rings([hem,[-.438,.311,.203,0],[-.386,.306,.201,0],
			[-.118,.273,.177,0],[.07,.246,.153,0]]),cloth).position = hips
		waist.sew(Skirt.lining(hem),cloth.darkened(.15)).position = hips
		drape(waist,skin)
	else:
		waist.ball(hips-Vector3.UP*.02,Vector3(.212,.12,.127),trousers)
		assemble(waist,Transform3D.IDENTITY)
	for side in [".L",".R"]:
		var hand := joint(skin,"hand"+side)
		var limb := Actor.new()
		limb.ball(hand+Vector3(0,-.042,-.008),Vector3(.066,.09,.072),skin_color)
		limb.ball(hand+Vector3(-signf(hand.x)*.042,-.033,-.051),Vector3(.03,.045,.033),skin_color)
		assemble(limb,Transform3D.IDENTITY)
		var elbow := joint(skin,"forearm"+side)
		var sleeve := Actor.new()
		sleeve.lower_sleeve(look,elbow,hand)
		assemble(sleeve,Transform3D.IDENTITY)
		var shoulder := joint(skin,"upper_arm"+side)
		var cap := Actor.new()
		cap.upper_sleeve(look,shoulder+Vector3(-signf(shoulder.x)*.022,-.023,0),elbow)
		assemble(cap,Transform3D.IDENTITY)
		var foot := joint(skin,"foot"+side)
		var shoe := Actor.new()
		shoe.trainers(Vector3.ZERO,"326269" if look.hair=="lowbun" else "432f33")
		var foot_basis := Basis(Vector3.UP,PI).scaled(Vector3(.94,.95,.96))
		assemble(shoe,Transform3D(foot_basis,Vector3(foot.x,.086,foot.z)))
		var knee := joint(skin,"shin"+side)
		var calf := Actor.new()
		var bare := skirt or shorts
		calf.sweep([knee+Vector3.UP*.065,knee,knee.lerp(foot,.36),knee.lerp(foot,.89),foot],
			[.011,.069,.073,.046,.048] if bare else [.014,.1,.103,.086,.083],
			skin_color if bare else trousers,1.05,2,12)
		var ankle := foot.lerp(knee,.14)
		calf.sweep([foot,ankle,ankle+Vector3.UP*.012],
			[.053,.055,.05] if bare else [.09,.093,.089],Actor.SHIRT if bare else trousers.lightened(.09),1.,1)
		assemble(calf,Transform3D.IDENTITY)
		var thigh := joint(skin,"thigh"+side)
		var leg := Actor.new()
		var seam := thigh-Vector3.RIGHT*signf(thigh.x)*.05
		var end := knee.lerp(seam,.19) if shorts else knee
		if skirt:
			# Slim and in the skirt's own cloth down to the hem.
			var top := Vector3(thigh.x*.95,thigh.y-.105,.016)
			leg.sweep([top,top.lerp(knee,.06),top.lerp(knee,.2),top.lerp(knee,.7),knee,
				knee-Vector3.UP*.033,knee-Vector3.UP*.034],[.001,.04,.066,.09,.104,.096,.085],cloth,1.06,1,12)
			leg.sweep([knee-Vector3.UP*.014,knee-Vector3.UP*.034,knee-Vector3.UP*.078],
				[.088,.0945,.012],trousers,1.06,1,12)
		else:
			leg.sweep([seam+Vector3.UP*.071,seam+Vector3.UP*.036,seam,seam.lerp(end,.43),
				end,end-Vector3.UP*.033,end-Vector3.UP*(.035 if shorts else .078)],
				[.013,.088,.121,.121,.104,.096,.012],trousers,1.06,2,12)
		if shorts: leg.ball(knee+Vector3.UP*.029,Vector3(.071,.101,.069),skin_color)
		assemble(leg,Transform3D.IDENTITY)
	joint(skin,"spine")
	var chest := Actor.new()
	chest.make_coat(look)
	hips_bind = hip_index
	waist_level = hips.y
	var pattern := Basis(Vector3.UP,PI).scaled(Vector3(.965,.92,.97)*f)
	assemble(chest,Transform3D(pattern,Vector3(0,.375*f,head.z*.67)))
	hips_bind = -1

func hair_piece(key: String, center: Vector3, f: float) -> ArrayMesh:
	var style := key.trim_prefix("hair_")
	var actor := Actor.new()
	var p := Vector3.UP*1.575
	var updo := style in ["bun","ponytail"]
	actor._hair(p,{"hair":"crop" if updo else style,"outfit_style":""},Color("dedede"))
	if style=="bun":
		actor.ball(p+Vector3(0,.333,-.182),Vector3(.192,.177,.18),"eeeeee")
	if style=="ponytail":
		actor.sweep([p+Vector3(0,.188,-.203),p+Vector3(0,.217,-.358),
			p+Vector3(0,.117,-.459),p+Vector3(.024,-.137,-.501),
			p+Vector3(.083,-.28,-.546)],[.042,.095,.133,.084,.007],"ececec",.86,4,14)
	parts.clear()
	hair_piece_active = true
	var basis := Basis(Vector3.UP,PI).scaled(Vector3(f*.94,f,f*1.07))
	assemble(actor,Transform3D(basis,center-basis*p))
	hair_piece_active = false
	var mesh := Kit.mesh_of(Kit.merge_arrays(parts))
	mesh.set_meta("preserved_head_detail",true)
	return mesh

func run():
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs
	for npc in ([] if "--player-only" in OS.get_cmdline_user_args() else rows):
		if not Kit.likeness().has(npc.id): continue
		var look := Kit.look(npc)
		var path: String = load("res://content/content.gd").npc_glb(look)
		var t := Kit.template(path)
		var skin: Skin = t.mi.body.skin
		bind = -1
		for i in skin.get_bind_count():
			if skin.get_bind_name(i)=="head": bind=i
		assert(bind>=0)
		var head := skin.get_bind_pose(bind).inverse().origin
		var center := head+Vector3(0,.154,-.011)
		var scale_factor := .772 if head.y>1.5 else .73
		frame = Transform3D(Basis(Vector3.UP,PI).scaled(Vector3.ONE*scale_factor),center-Vector3.UP*1.575*scale_factor)
		var actor := Actor.new()
		actor.make_head(look)
		parts.clear()
		assemble(actor,frame)
		tailor(look,skin,head)
		var keep := []
		for prop in look.props:
			if prop!="helmet": keep.append("prop_"+prop)
		for key in keep:
			assert(t.mi.has(key),key)
			if key=="prop_guitar":
				var instrument := preload("res://../tools/town_tailor.gd").new(skin,false)
				instrument.guitar()
				parts.append(instrument.finish())
			elif t.mi[key].skin: parts.append(Kit._arrays_of(t,key))
		var baked := Kit.mesh_of(Kit.merge_arrays(parts))
		for far in [false,true]:
			var mesh := preload("res://../tools/wardrobe_lod.gd").reduce(baked,1820) if far else baked
			mesh.set_meta("rig",path.get_basename()+"_lod1.glb" if far else path)
			mesh.set_meta("outfit",look.outfit_style)
			mesh.set_meta("face","face_"+str(look.face))
			var key: String = npc.id+("_far" if far else "")
			if ResourceSaver.save(mesh,OUTPUT+key+".res",ResourceSaver.FLAG_COMPRESS)!=OK:
				push_error("Unable to save "+key)
				quit(1)
				return
			print(key," ",mesh.surface_get_array_index_len(0)/3," triangles")
	if "--residents-only" in OS.get_cmdline_user_args():
		quit()
		return
	wardrobe = true
	var rider := preload("res://../tools/sunday_rider.gd").new(self)
	rider.build_art()
	for build in ["male","female"]:
		var base: String = "res://assets/characters/rider/rider_wardrobe_"+build+".glb"
		var side := Kit.sidecar(base)
		var c: Array = side.head_centre_godot
		var center := Vector3(c[0],c[1],c[2])+Kit.RIDER_HEAD_OFFSET
		var f: float = side.head_radius*Kit.RIDER_HEAD_SCALE/.345
		var rig := Kit.template(base)
		var wardrobe_parts: Array = side.outfit_variants+side.hair_variants+["helmet_riding","body"]
		joint(rig.mi.body.skin,"head")
		for key in wardrobe_parts:
			var piece: ArrayMesh = rider.wardrobe_piece(key,rig.mi.body.skin,center,f,side.outfit_defaults,build)
			if not piece and key in ["hair_crop","hair_bun","hair_ponytail","hair_curls","hair_long","hair_bob","hair_wavy","hair_mane"]:
				piece = hair_piece(key,center,f)
			elif not piece:
				piece = preload("res://../tools/sunday_wardrobe.gd").refine(rig.mi[key].mesh,center-Kit.RIDER_HEAD_OFFSET)
			if ResourceSaver.save(piece,OUTPUT+build+"_"+key+".res",ResourceSaver.FLAG_COMPRESS)!=OK:
				push_error("Unable to save "+key)
				quit(1)
				return
		for face in ["face_oval","face_round","face_freckles"]+(["face_beard"] if build=="male" else []):
			var recipe := {"skin_colour":"ffffff","hair_colour":"00ff00","props":[],
				"face":face.trim_prefix("face_"),"outfit_style":"","hair":"bob" if build=="female" else "crop"}
			var actor := Actor.new()
			actor.make_head(recipe,true)
			parts.clear()
			joint(rig.mi.face_oval.skin,"head")
			assemble(actor,Transform3D(Basis(Vector3.UP,PI).scaled(Vector3(f*.94,f,f*1.07)),center-Vector3.UP*1.575*f))
			var mesh := Kit.mesh_of(Kit.merge_arrays(parts))
			mesh.set_meta("preserved_head_detail",true)
			var err := ResourceSaver.save(mesh,OUTPUT+build+"_"+face+".res",ResourceSaver.FLAG_COMPRESS)
			if err!=OK:
				quit(1)
				return
	quit()
