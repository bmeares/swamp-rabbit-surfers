extends RefCounted
## Trim is batched with each wall so the placement cutaway still hides one wall at a time.
const KIT = preload("res://home/decor_kit.gd")
const HONEY := Color("d59b42")
const OAK := Color("78422c")
const GLAZE := Color("376554")
const CREAM := Color("fff0c9")
const IRON := Color("332e2c")

static func curtains(k: KIT, x: float, width: float, sill: float, head: float):
	var bar := Vector3(x,head+.168,.117)
	k.cyl(bar,.016,width+.49,OAK,8,0,Basis(Vector3.FORWARD,PI*.5))
	for side in [-1.,1.]:
		var edge := width*.5
		var finial: Vector3 = bar+Vector3.RIGHT*side*(edge+.255)
		k.ball(finial,.039,HONEY,3,Vector3(1.22,.86,.86),8)
		k.cyl(finial-Vector3.RIGHT*side*.049,.026,.022,HONEY,8,3,Basis(Vector3.FORWARD,PI*.5))
		for i in 4:
			k.box(bar+Vector3(side*(edge-.112+i*.094),-.024,0),Vector3(.031,.09,.036),CREAM)
		# Bias the folds forward where the hem passes the sill. Keep the top
		# gathered, the bottom loose, and a narrow waist where the ribbon ties.
		var rows := [
			Vector4(head+.131,.03,.381,.132), Vector4(head+.081,.029,.384,.132),
			Vector4(head-.218,.03,.357,.142), Vector4(sill+.526,.069,.276,.17),
			Vector4(sill+.368,.087,.168,.158), Vector4(sill+.306,.088,.165,.156),
			Vector4(sill+.185,.081,.246,.162), Vector4(sill+.021,.069,.337,.171),
			Vector4(sill-.079,.055,.361,.169), Vector4(sill-.101,.053,.365,.169),
			Vector4(sill-.142,.052,.37,.17)]
		var prev := PackedVector3Array()
		for j in rows.size():
			var r: Vector4 = rows[j]
			var line := PackedVector3Array()
			for i in 17:
				var u := i/16.
				var fold := cos(u*TAU*4)
				var ripple := (1.-fold)*.013*(r.z/.34)
				line.append(Vector3(x+side*(edge+r.y+(u-.5)*r.z),r.x-ripple*.51,r.w+ripple))
				if i==0 or j==0: continue
				var c := Color("f2c982").lerp(CREAM,.54+.34*sin(u*TAU*4))
				if j==5: c = GLAZE
				elif j==1 or j==9: c = Color("c77741")
				if side>0.: k._quad(0,prev[i],prev[i-1],line[i-1],line[i],c)
				else: k._quad(0,prev[i-1],prev[i],line[i],line[i-1],c)
			prev = line
		var tie := Vector3(x+side*(edge+.028),sill+.343,.188)
		k.ball(tie,.027,HONEY,3)
		k.cyl(tie+Vector3(-.008*side,-.073,0),.006,.125,HONEY,6,0,Basis(Vector3.FORWARD,.119*side))
		k.cyl(tie+Vector3(-.016*side,-.145,0),.021,.066,HONEY,7,0,Basis.IDENTITY,.011)

static func board(k: KIT, mid: Vector3, size: Vector2):
	k.box(mid,Vector3(size.x+.12,size.y+.12,.029),OAK)
	k.box(mid+Vector3.FORWARD*.017,Vector3(size.x,size.y,.011),Color("be874e"))
	for s in [-1.,1.]:
		k.box(mid+Vector3(0,s*(size.y*.5+.029),-.023),Vector3(size.x+.116,.045,.032),Color("a16237"))
		k.box(mid+Vector3(s*(size.x*.5+.03),0,-.023),Vector3(.045,size.y+.018,.032),Color("95552f"))
		k.box(mid+Vector3(0,s*(size.y*.5+.002),-.026),Vector3(size.x,.012,.008),HONEY)
		for t in [-1.,1.]:
			k.ball(mid+Vector3(t*(size.x*.5+.028),s*(size.y*.5+.029),-.038),.012,HONEY,3)

static func writing_desk(k: KIT, center: Vector3):
	# A shallow sign with two brass studs, a cloth-bound ledger and a stack of mail.
	var plate := center+Vector3(0,1.365,.338)
	k.box(plate,Vector3(.837,.258,.059),OAK)
	k.box(plate+Vector3.FORWARD*.031,Vector3(.813,.23,.012),HONEY)
	k.box(plate+Vector3.FORWARD*.04,Vector3(.793,.214,.012),GLAZE)
	k.label("Cottage Catalog",plate+Vector3.FORWARD*.05,27,CREAM,false,PI)
	for s in [-1.,1.]:
		k.ball(plate+Vector3(.371*s,0,-.047),.012,HONEY,3)
	k.box(center+Vector3(0,.8,0),Vector3(.83,.049,.44),Color("ac6a3c"))
	k.box(center+Vector3(0,.741,0),Vector3(.76,.066,.369),OAK)
	k.box(center+Vector3(0,.715,-.184),Vector3(.765,.061,.03),Color("945232"))
	for sx in [-1.,1.]:
		for sz in [-1.,1.]:
			var foot := center+Vector3(sx*.348,0,sz*.151)
			k.cyl(foot+Vector3.UP*.367,.022,.723,OAK,8,0,Basis.IDENTITY,.036)
			for y in [.09,.631,.682]:
				k.cyl(foot+Vector3.UP*y,.042,.027,Color("a76a3f"),8)
	var open := center+Vector3(-.107,.829,.012)
	var angle := Basis(Vector3.UP,.12)
	k.box(open,Vector3(.469,.012,.31),GLAZE,0,angle)
	k.box(open+Vector3.UP*.019,Vector3(.448,.03,.291),CREAM,0,angle)
	k.box(open+Vector3.UP*.036,Vector3(.011,.005,.327),Color("ae4029"),0,angle)
	for side in [-1.,1.]:
		k.box(open+angle*Vector3(.116*side,.036,.099),Vector3(.093,.003,.019),Color("944328"),0,angle)
		for row in 5:
			k.box(open+angle*Vector3(.117*side,.036,.052-.026*row),Vector3(.161 if row<4 else .091,.002,.004),Color("b99663"),0,angle)
	var letters := center+Vector3(.256,.846,-.019)
	k.box(letters,Vector3(.208,.045,.241),OAK)
	for i in 4:
		k.box(letters+Vector3.UP*(.026+.009*i),Vector3(.165,.008,.124),CREAM.darkened(.05*(3-i)),0,Basis(Vector3.UP,-.24+.114*i))
	k.cyl(letters+Vector3.UP*.062,.018,.01,Color("b4372c"),10)

# A recessed firebox with a soldier course and a raised hearth. The flames
# are a separate surface so daylight can extinguish them without hiding logs.
static func hearth(k: KIT, flame: KIT, origin: Vector3, top: float):
	var brick := [Color("a2482e"),Color("ad5637"),Color("843b2b"),Color("b26543")]
	k.box(origin+Vector3(.177,.528,0),Vector3(.284,.993,1.61),Color("291d1b"))
	k.box(origin+Vector3(.61,.034,0),Vector3(.728,.069,1.91),Color("714c39"))
	k.box(origin+Vector3(.619,.09,0),Vector3(.752,.053,1.96),Color("b87d55"))
	for s in [-1.,1.]:
		var pier := origin+Vector3(.221,.464,s*.61)
		k.box(pier,Vector3(.439,.708,.39),Color("d3ac85"))
		for r in 7:
			var count := 2 if r%2 else 3
			for i in count:
				var width := .393/count
				k.box(pier+Vector3(.213,(r-3)*.1,(i-.5*(count-1))*width),Vector3(.051,.092,width-.008),brick[(r+i*3+(1 if s>0. else 0))%4])
		k.box(origin+Vector3(.462,.463,s*.42),Vector3(.032,.674,.063),IRON,3)
		for z in [.356,.717]:
			k.cyl(origin+Vector3(.648,.177,s*z),.019,.14,IRON,8,3)
		k.box(origin+Vector3(.655,.228,s*.351),Vector3(.345,.034,.036),IRON,3)
		k.cyl(origin+Vector3(.818,.233,s*.354),.017,.246,IRON,8,3)
		k.ball(origin+Vector3(.818,.356,s*.354),.029,HONEY,3)
	k.box(origin+Vector3(.213,.983,0),Vector3(.436,.344,1.611),Color("d3ac85"))
	for i in 17:
		k.box(origin+Vector3(.435,.906,(i-8)*.095),Vector3(.062,.179,.086),brick[(i*3)%4])
	for i in 8:
		k.box(origin+Vector3(.435,1.067,(i-3.5)*.201),Vector3(.053,.127,.193),brick[(i+1)%4])
	k.box(origin+Vector3(.452,.797,0),Vector3(.053,.046,.887),IRON,3)
	k.box(origin+Vector3(.245,top-.145,0),Vector3(.492,.083,1.721),OAK)
	k.box(origin+Vector3(.254,top-.097,0),Vector3(.524,.035,1.80),Color("b87d4f"))
	k.box(origin+Vector3(.271,top-.07,0),Vector3(.542,.028,1.832),OAK)
	k.box(origin+Vector3(.28,top-.029,0),Vector3(.568,.058,1.92),Color("ac6b39"))
	for i in 7:
		k.cyl(origin+Vector3(.649,.218,(i-3)*.095),.011,.321,IRON,6,3,Basis(Vector3.BACK,PI*.5))
	for i in 3:
		var log_center := origin+Vector3([.506,.728,.593][i],[.301,.299,.411][i],0)
		var axis := Basis(Vector3.UP,[.034,.24,-.23][i])*Basis(Vector3.RIGHT,PI*.5)
		k.cyl(log_center,.078,.605,Color("502b21"),10,0,axis)
		for s in [-1.,1.]:
			k.cyl(log_center+axis*Vector3(0,.306*s,0),.056,.011,Color("bf8756"),10,0,axis)
	# Carved teardrop flames in three depths, one glowing mesh and one warm light.
	for i in 7:
		var c := origin+Vector3([.471,.488,.49,.68,.621,.752,.613][i],[.412,.411,.41,.429,.46,.368,.449][i],[.22,-.2,0,.119,-.08,-.198,.234][i])
		var h: float = [.201,.245,.33,.198,.268,.129,.14][i]
		var radius := .039+h*.142
		flame.ball(c,radius,Color("d7481d"),1,Vector3(1.,1.27,1.),8,4)
		flame.cyl(c+Vector3(0,h*.42,0),radius,h*.92,Color("ff9134"),8,1,Basis(Vector3.RIGHT,sin(i*14.)*.166),.004)
		flame.ball(c+Vector3(.048,0,.013),radius*.651,Color("ffe786"),1,Vector3(1.,1.61,1.),6,4)

# Sunlight hanging in the air behind a window: four thin sides and two sheets between them, brightest at the glass. Local
# X and Y lie in the window, Z runs along the light (the owner leans it).
const SHAFT_LONG := 5.2
static var _shaft_look: ShaderMaterial
static func shaft(width: float, height: float) -> ArrayMesh:
	if _shaft_look == null:
		var shader := Shader.new()
		shader.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
instance uniform vec4 glow : source_color = vec4(1., .8, .5, 1.);
void fragment() {
	float along = pow(1. - UV.y, 1.7) * smoothstep(0., .05, UV.y);
	float across = smoothstep(0., .30, UV.x) * smoothstep(1., .70, UV.x);
	ALBEDO = glow.rgb * glow.a * along * across * .060;
}
"""
		_shaft_look = ShaderMaterial.new()
		_shaft_look.shader = shader
	var x := width * .5
	var y := height * .5
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sheet in [[Vector3(-x, -y, 0), Vector3(x, -y, 0)], [Vector3(-x, y, 0), Vector3(x, y, 0)], [Vector3(-x, 0, 0), Vector3(x, 0, 0)],
			[Vector3(-x, -y, 0), Vector3(-x, y, 0)], [Vector3(x, -y, 0), Vector3(x, y, 0)], [Vector3(0, -y, 0), Vector3(0, y, 0)]]:
		var far := Vector3(0, 0, SHAFT_LONG)
		var corners := [[sheet[0], Vector2(0, 0)], [sheet[1], Vector2(1, 0)], [sheet[1] + far, Vector2(1, 1)], [sheet[0] + far, Vector2(0, 1)]]
		for i in [0, 1, 2, 0, 2, 3]:
			tool.set_uv(corners[i][1])
			tool.add_vertex(corners[i][0])
	tool.set_material(_shaft_look)
	return tool.commit()
