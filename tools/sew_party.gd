extends "res://../tools/sunday_cast.gd"
## Bake festival costumes in the same studio and palette as the city rider.
## Each piece is a single mesh. The game attaches it to the existing slot.
## godot --headless --path game -s ../tools/sew_party.gd
const W = preload("res://sunday/workshop.gd")
const Gear = preload("res://player/gear_visuals.gd")
const OUT := "res://player/art/festival/"
const U := Vector3.UP
const R := Vector3.RIGHT
const Z := Vector3.BACK
const INK := "2f3041"
const CREAM := "fff1cc"
const BUTTER := "ffca49"
const CORAL := "e35138"
const JADE := "25776a"
const GRAPE := "594386"
const HIDE := "854025"
const MOSS := "72a744"
const SKY := "6295b0"
const WHITE := "fff5dc"
const PINK := "f0867e"
const NAVY := "29456a"

func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var count := 0
	for item in Gear.items().values():
		if item.has("base_hat"): continue
		if item.slot not in ["costume","head"]: continue
		var piece = W.new()
		var xf := Transform3D.IDENTITY
		if item.slot == "head":
			# Convert the studio's .345-radius head to the hat mount's rest
			# space. The live mount scales that space to either body build.
			var f := Kit.CODEX_HEAD_R / (.345*.93)
			xf = Transform3D(Basis.from_scale(Vector3.ONE*f),Kit.CODEX_HEAD)
			hat(piece,item.id,Color(item.color))
		else:
			suit(piece,item.id.trim_prefix("party_costume_"))
		assemble(piece,xf)
		var arr: Array=Kit.merge_arrays(parts)
		parts.clear()
		if arr.is_empty():
			push_error("Empty festival piece "+item.id);quit(1);return
		arr[Mesh.ARRAY_BONES]=null
		arr[Mesh.ARRAY_WEIGHTS]=null
		var mesh:=Kit.mesh_of(arr)
		var dest: String=OUT+item.id+".res"
		var result:=ResourceSaver.save(mesh,dest+".new.res",ResourceSaver.FLAG_COMPRESS)
		if result!=OK or DirAccess.rename_absolute(dest+".new.res",dest)!=OK:
			push_error("Unable to save "+dest);quit(1);return
		print("FESTIVAL ",item.id," ",mesh.surface_get_array_index_len(0)/3," triangles")
		count+=1
	print("FESTIVAL baked ",count)
	quit()

# A four-petal dogwood pin. The same motif runs through the caps and bike helmet.
func flower(w, p: Vector3, size: float, cloth := CREAM, center := BUTTER):
	for i in 4:
		var a:=TAU*i/4+.62
		w.ball(p+Vector3(-sin(a),cos(a),0)*size*.47,Vector3(.41,.59,.16)*size,cloth,Basis(Z,a))
	w.ball(p-Z*size*.18,Vector3(.32,.32,.18)*size,center)

func star(w, p: Vector3, radius: float, cloth := BUTTER):
	for i in 5:
		var a:=TAU*i/5
		var ray:=Vector3(-sin(a),cos(a),0)
		w.rod(p-ray*.19*radius,p+ray*.88*radius,radius*.27,cloth,true)
	w.ball(p-Z*.008,Vector3(.36,.36,.16)*radius,cloth)

func mask(w, p: Vector3, size: float, cloth := CREAM):
	w.ball(p,Vector3(.46,.4,.17)*size,cloth)
	for s in [-1,1]:
		w.ball(p+Vector3(.19*s,.46,0)*size,Vector3(.145,.36,.11)*size,cloth,Basis(Z,-s*.24))
		w.ball(p+Vector3(.165*s,.516,-.093)*size,Vector3(.06,.16,.04)*size,PINK,Basis(Z,-s*.24))
		w.ball(p+Vector3(.18*s,.02,-.161)*size,Vector3(.046,.063,.031)*size,INK)
	w.ball(p+Vector3(0,-.083,-.178)*size,Vector3(.06,.047,.022)*size,CORAL)

func cap(w, cloth, rim, bill := false):
	w.sew([[.093,.353,.338,0],[.104,.392,.39,0],[.145,.398,.394,0],
		[.224,.387,.393,.006],[.307,.355,.362,.016],[.379,.302,.302,.022],
		[.422,.236,.231,.023],[.455,.141,.143,.019],[.466,.04,.035,.02],[.468,0,0,.02]],cloth,28)
	w.sew([[.099,.375,.381,0],[.102,.399,.398,0],[.119,.403,.403,0],
		[.134,.4,.401,0],[.14,.394,.395,0]],rim,32)
	if bill:
		w.ball(Vector3(0,.16,-.312),Vector3(.349,.035,.259),rim,Basis(R,-.115))
		w.ball(Vector3(0,.18,-.296),Vector3(.346,.034,.255),cloth,Basis(R,-.12))

func brim(w, width:float, cloth, trim, slope:=0.):
	w.sew([[.124,.313,.316,0],[.111,width*.92,width*.94,0],[.12+slope,width,width,0],
		[.14+slope,width*.99,width*.99,0],[.16,.388,.392,0]],cloth,32)
	w.sew([[.12+slope,width,width,0],[.127+slope,width*1.009,width*1.009,0],
		[.136+slope,width*1.002,width*1.002,0]],trim,32)

func ribbon(w, color, width := .4, height := .155, thickness := .057):
	w.sew([[height,width-.017,width-.017,0],[height+.008,width,width,0],
		[height+thickness-.006,width,width,0],[height+thickness,width-.009,width-.009,0]],color,28)

func hat(w,id:String,c:Color):
	match id:
		"party_hat_frog":
			cap(w,MOSS,"b9d457")
			for s in [-1,1]:
				var at:=Vector3(.202*s,.422,-.146)
				w.ball(at,Vector3(.143,.15,.139),MOSS)
				w.ball(at-Z*.091,Vector3(.118,.125,.064),WHITE)
				w.ball(at-Z*.133+R*s*.013,Vector3(.076,.09,.036),INK)
				w.ball(at+Vector3(-.017,.035,-.166),Vector3(.026,.031,.008),WHITE)
				w.ball(Vector3(.225*s,.246,-.32),Vector3(.069,.033,.026),PINK,Basis(U,-s*.66))
			w.sweep([Vector3(-.133,.284,-.36),Vector3(-.081,.241,-.391),Vector3(0,.23,-.399),
				Vector3(.08,.241,-.391),Vector3(.133,.284,-.36)],[.006,.014,.015,.014,.006],INK)
		"party_hat_duck":
			cap(w,"ffbc2e","e77b24")
			w.ball(Vector3(0,.169,-.369),Vector3(.254,.048,.175),"d15624",Basis(R,-.135))
			w.ball(Vector3(0,.203,-.387),Vector3(.268,.063,.18),"fb861e",Basis(R,-.108))
			for s in [-1,1]:
				var eye:=Vector3(s*.17,.31,-.313)
				w.ball(eye,Vector3(.038,.054,.026),INK)
				w.ball(eye+Vector3(.009,.019,-.025),Vector3(.013,.016,.008),WHITE)
				w.ball(Vector3(s*.085,.265,-.461),Vector3(.02,.011,.016),HIDE)
			for i in 3:
				w.ball(Vector3(.071*(i-1),.464,.017+.039*i),Vector3(.052,.102,.043),BUTTER,Basis(Z,.42*(1-i)))
		"party_hat_rabbit":
			cap(w,CREAM,PINK)
			for s in [-1,1]:
				var ear:=Vector3(s*.153,.592,.03)
				var tilt:=Basis(Z,-.174*s)*Basis(R,.15)
				w.ball(ear,Vector3(.119,.336,.102),CREAM,tilt)
				w.ball(ear+Vector3(0,.03,-.063),Vector3(.071,.248,.052),PINK,tilt)
			flower(w,Vector3(-.209,.244,-.334),.109,CORAL)
		"party_hat_topper":
			brim(w,.531,"a12644",BUTTER,.028)
			w.sew([[.144,.381,.39,0],[.17,.403,.401,0],[.39,.375,.383,0],
				[.579,.403,.404,0],[.604,.406,.406,0],[.622,.378,.38,0],[.632,0,0,0]],"a62642",32)
			ribbon(w,"f59844",.408,.171,.111)
			ribbon(w,BUTTER,.41,.258,.021)
			flower(w,Vector3(.191,.242,-.364),.104)
		"party_hat_wizard":
			brim(w,.552,GRAPE,"9580bf",-.036)
			w.sew([[.126,.427,.419,0],[.178,.426,.419,0],[.242,.393,.389,0],
				[.395,.327,.324,.018,-.038],[.516,.228,.223,.028,-.089],[.682,.164,.162,.035,-.117],
				[.784,.087,.079,.029,-.074],[.831,.057,.052,.021,.035],[.827,.01,.012,.016,.172]],GRAPE,28)
			ribbon(w,"8873be",.434,.163)
			star(w,Vector3(-.137,.324,-.345),.107)
			star(w,Vector3(.156,.312,-.325),.062)
			star(w,Vector3(-.082,.556,-.205),.072)
			w.ball(Vector3(.165,.833,.012),Vector3.ONE*.05,BUTTER)
		"party_hat_chef":
			w.sew([[.109,.34,.35,0],[.12,.399,.392,0],[.208,.41,.403,0],[.376,.376,.38,0],
				[.458,.369,.364,0],[.463,0,0,0]],"fae5c4",28)
			ribbon(w,WHITE,.418,.134,.125)
			ribbon(w,CORAL,.418,.15,.021)
			w.ball(Vector3(0,.527,0),Vector3(.344,.217,.347),WHITE)
			for i in 7:
				var a:=i*TAU/7
				w.ball(Vector3(.289*sin(a),.515+.047*sin(2*a),.302*cos(a)),Vector3(.198,.206,.192),WHITE)
		"party_hat_hardhat":
			cap(w,"f5a82d","bd671c",true)
			for s in [-1,0,1]:
				var x:float=s*.116
				var h:=.465-.011*absf(s)
				w.sweep([Vector3(x,.229,-.36),Vector3(x,.382,-.246),Vector3(x,h,.01),
					Vector3(x,.382,.267),Vector3(x,.209,.381)],[.01,.028,.033,.026,.009],BUTTER)
			w.ball(Vector3(0,.278,-.396),Vector3(.099,.098,.021),INK)
			star(w,Vector3(0,.28,-.417),.072,WHITE)
		"party_hat_propeller":
			cap(w,"269b90",CREAM,true)
			ribbon(w,CORAL,.408,.135,.06)
			w.rod(U*.43,U*.58,.025,INK)
			w.ball(U*.571,Vector3.ONE*.053,BUTTER)
			for s in [-1,1]:
				w.ball(Vector3(s*.189,.58,0),Vector3(.194,.036,.068),CORAL if s>0 else "ff972f",Basis(R,s*.24))
		"party_hat_antenna":
			cap(w,"94bdc4","344969")
			w.sew([[.365,.207,.211,0],[.434,.225,.23,0],[.511,.185,.196,0],[.521,0,0,0]],INK)
			w.rod(U*.45,U*.715,.024,"d9e8e6")
			w.ball(U*.716,Vector3.ONE*.096,CORAL)
			w.ball(U*.753-Z*.063,Vector3.ONE*.028,WHITE)
			for s in [-1,1]:
				w.ball(Vector3(.367*s,.113,.024),Vector3(.079,.151,.147),INK)
				w.ball(Vector3(.41*s,.113,.024),Vector3(.053,.115,.12),BUTTER)
			for i in 3:
				w.ball(Vector3((i-1)*.097,.255,-.382),Vector3(.029,.054,.02),INK)
		"party_hat_pirate":
			cap(w,NAVY,INK)
			w.sew([[.118,.39,.391,0],[.132,.47,.476,0],[.163,.478,.477,0],
				[.193,.424,.41,0]],INK)
			w.ball(Vector3(0,.311,-.315),Vector3(.499,.229,.085),BUTTER)
			w.ball(Vector3(0,.306,-.332),Vector3(.475,.214,.083),INK)
			mask(w,Vector3(0,.295,-.415),.159)
			for s in [-1,1]:
				w.ball(Vector3(.379*s,.306,.025),Vector3(.092,.196,.427),INK,Basis(Z,-s*.4))
		"party_hat_firefly":
			cap(w,"45704f",MOSS)
			for s in [-1,1]:
				var end:=Vector3(.306*s,.735,-.058)
				w.sweep([Vector3(.113*s,.383,0),Vector3(.148*s,.567,.067),end],[.025,.021,.016],INK)
				w.ball(end,Vector3.ONE*.102,BUTTER)
				w.ball(end+Vector3(-.038,.041,-.053),Vector3.ONE*.04,WHITE)
			flower(w,Vector3(.153,.253,-.359),.083)
		"party_hat_ballpark","hat_visor_ballpark":
			if id=="hat_visor_ballpark":
				ribbon(w,c,.407,.104,.122)
				w.ball(Vector3(0,.148,-.278),Vector3(.341,.034,.289),c,Basis(R,-.12))
				w.ball(Vector3(0,.126,-.312),Vector3(.346,.019,.257),CREAM,Basis(R,-.12))
			else:
				cap(w,"2a5891",CORAL,true)
				w.ball(U*.466,Vector3(.049,.034,.05),CORAL)
				mask(w,Vector3(0,.305,-.365),.136)
		"hat_beanie_paris":
			cap(w,c,c.darkened(.24))
			ribbon(w,c.lightened(.12),.416,.112,.14)
			w.ball(U*.475,Vector3.ONE*.106,CREAM)
			flower(w,Vector3(.184,.205,-.366),.087)
		"hat_bucket_reedy","hat_straw_market","hat_ranger","party_hat_ranger":
			var panama:=id=="hat_straw_market"
			var bucket:=id=="hat_bucket_reedy"
			var cloth:=Color("edb567") if panama else c.lightened(.065)
			brim(w,.493 if bucket else .615 if panama else .556,cloth,CREAM if bucket else HIDE,-.05 if bucket else .018)
			w.sew([[.126,.417,.413,0],[.282,.39,.393,0],[.392,.364,.352,0],
				[.432,.336,.342,0],[.447,.224,.22,0],[.432,.151,.147,0],[.445,0,0,0]],cloth,30)
			ribbon(w,CORAL if bucket else "a34e32" if panama else "4b643a",.42,.167,.086)
			if panama or bucket: flower(w,Vector3(.147,.229,-.391),.101)
			else: star(w,Vector3(0,.226,-.424),.085)

# Bodies keep the original outfit's moving sleeves, shorts and shoes. A
# shaped tabard follows the spine, with an open neckline and a rolled hem.
func vest(w, cloth, binding, hem:=.929):
	w.sew([[hem,.191,.148,0],[hem+.011,.278,.216,.004],[hem+.04,.291,.222,.003],
		[1.084,.275,.205,0],[1.2,.256,.203,0],[1.336,.268,.211,-.004],
		[1.419,.259,.183,-.01],[1.451,.218,.159,0],[1.48,.113,.1,0]],cloth,22)
	w.sew([[hem+.022,.288,.221,.003],[hem+.039,.297,.225,.003],
		[hem+.055,.291,.225,.002]],binding)
	w.sew([[1.428,.249,.185,-.008],[1.449,.232,.169,-.001],[1.463,.213,.143,0]],binding)

func patch(w, p:Vector3, shade, edge):
	w.ball(p,Vector3(.125,.087,.036),shade)
	w.sweep([p+Vector3(-.108,.025,-.013),p-Z*.037,p+Vector3(.108,.025,-.013)],[.004,.012,.004],edge)

func zipper(w,shade):
	w.sweep([Vector3(0,.976,-.219),Vector3(0,1.154,-.205),Vector3(0,1.341,-.217),
		Vector3(0,1.416,-.195)],[.012,.01,.01,.011],shade)

func cape(w, cloth, lining):
	# Follow the back instead of a flat card, and curl the tails toward the wind.
	w.sew([[.814,.353,.026,.354,-.051],[.857,.367,.044,.34,-.055],
		[1.084,.314,.053,.264,-.021],[1.344,.276,.074,.195],[1.427,.235,.083,.143],
		[1.462,.1,.052,.12]],cloth)
	w.sew([[.817,.356,.031,.354,-.051],[.84,.37,.042,.348,-.054]],lining)
	for i in [-1,0,1]:
		w.sweep([Vector3(i*.118,1.414,.213),Vector3(i*.15,1.183,.286-.012*absf(i)),
			Vector3(i*.193-.05,.852,.374-.009*absf(i))],[.009,.02,.01],lining)

func suit(w,k:String):
	match k:
		"frog","duck":
			var frog:=k=="frog"
			var cloth:=MOSS if frog else "ffb62e"
			w.sew([[.9,.152,.13,0],[.932,.242,.206,0],[.973,.283,.239,0],
				[1.121,.309,.255,0],[1.256,.286,.231,0],[1.379,.272,.218,0],
				[1.454,.213,.17,0],[1.49,.128,.099,0]],cloth)
			w.ball(Vector3(0,1.158,-.192),Vector3(.216,.227,.093),"d8e58f" if frog else CREAM)
			if frog:
				for p in [Vector3(-.156,1.292,.176),Vector3(.146,1.13,.216),Vector3(-.082,1.044,.212)]:
					w.ball(p,Vector3.ONE*.055,"468244")
				flower(w,Vector3(-.139,1.339,-.204),.061,WHITE)
			else:
				for side in [-1,1]:
					w.ball(Vector3(.276*side,1.13,.026),Vector3(.076,.159,.111),BUTTER,Basis(R,.36))
				w.ball(Vector3(0,1.047,.234),Vector3(.109,.11,.134),BUTTER)
				for s in [-1,1]:
					w.ball(Vector3(.066*s,1.356,-.225),Vector3(.071,.044,.03),CORAL,Basis(Z,s*.21))
				w.ball(Vector3(0,1.356,-.261),Vector3.ONE*.033,"c63e2c")
		"ranger","mechanic","lifeguard":
			var cloth: String={"ranger":"c99a60","lifeguard":"ed6335","mechanic":"326478"}[k]
			var edge:=JADE if k=="ranger" else CREAM if k=="lifeguard" else BUTTER
			vest(w,cloth,edge)
			zipper(w,HIDE if k=="ranger" else INK)
			for i in 4:
				w.ball(Vector3(0,1.061+i*.087,-.213),Vector3(.019,.019,.011),BUTTER)
			for side in [-1,1]:
				w.ball(Vector3(.141*side,1.092,-.17),Vector3(.091,.083,.04),Color(cloth).darkened(.13),Basis(U,-.42*side))
				w.ball(Vector3(.14*side,1.148,-.188),Vector3(.096,.028,.034),Color(cloth).lightened(.13),Basis(U,-.42*side))
			if k=="ranger":
				star(w,Vector3(-.126,1.342,-.207),.059)
				w.ball(Vector3(0,1.181,.231),Vector3(.21,.196,.11),JADE)
				w.rod(Vector3(-.223,1.387,.244),Vector3(.223,1.387,.244),.072,"e4b172")
				for s in [-1,1]:
					w.rod(Vector3(.118*s,1.387,.244),Vector3(.15*s,1.387,.244),.077,HIDE)
			elif k=="lifeguard":
				w.sew([[1.213,.27,.213,0],[1.26,.273,.216,0]],CREAM)
				w.ball(Vector3(.134,1.346,-.191),Vector3(.055,.055,.018),WHITE)
				w.ball(Vector3(.134,1.346,-.208),Vector3(.034,.034,.012),CORAL)
			else:
				w.sew([[1.232,.268,.211,0],[1.299,.273,.217,-.004]],BUTTER)
				w.sew([[1.253,.271,.216,0],[1.274,.274,.221,-.004]],CREAM)
				star(w,Vector3(.114,1.354,-.209),.06)
		"slugger":
			vest(w,WHITE,NAVY)
			zipper(w,NAVY)
			for i in 4: w.ball(Vector3(.021,1.044+i*.099,-.211),Vector3.ONE*.014,CORAL)
			for side in [-1,1]:
				w.sweep([Vector3(.176*side,.978,-.179),Vector3(.175*side,1.21,-.162),
					Vector3(.175*side,1.39,-.178)],[.008,.009,.007],NAVY)
			mask(w,Vector3(.086,1.306,-.218),.106,NAVY)
		"chef":
			vest(w,WHITE,CORAL,.849)
			w.sew([[1.114,.278,.217,0],[1.172,.267,.213,0]],"b23724")
			patch(w,Vector3(0,1.026,-.215),"ebe0c3",CORAL)
			for i in 3:
				for s in [-1,1]:
					w.ball(Vector3(.073*s,1.202+i*.077,-.203),Vector3(.018,.018,.015),INK)
		"busker":
			# A mandolin worn across the back, and an oxblood strap over the shirt.
			w.sweep([Vector3(-.185,1.443,-.119),Vector3(-.083,1.307,-.203),Vector3(.138,1.06,-.177),
				Vector3(.251,.994,-.068)],[.028,.032,.033,.026],HIDE,1.)
			w.ball(Vector3(-.082,1.307,-.231),Vector3(.024,.024,.01),BUTTER)
			w.ball(Vector3(-.039,1.097,.264),Vector3(.196,.218,.066),HIDE)
			w.ball(Vector3(.02,1.243,.264),Vector3(.119,.134,.066),HIDE)
			w.ball(Vector3(-.039,1.097,.308),Vector3(.185,.208,.035),"eb9e40")
			w.ball(Vector3(-.016,1.139,.342),Vector3(.059,.06,.009),INK)
			w.rod(Vector3(-.012,1.208,.326),Vector3(.244,1.567,.334),.033,HIDE)
			w.ball(Vector3(.244,1.567,.334),Vector3(.047,.074,.033),HIDE,Basis(Z,-.64))
		"firefly":
			vest(w,"466144",BUTTER)
			for h in [1.078,1.197,1.316]:
				w.sew([[h,.269,.214,-.005],[h+.047,.278,.224,-.005]],BUTTER)
			for s in [-1,1]:
				w.ball(Vector3(.163*s,1.234,.224),Vector3(.146,.229,.041),"a2dada",Basis(Z,-.58*s))
				w.ball(Vector3(.251*s,1.167,.238),Vector3(.086,.148,.044),"74adbb",Basis(Z,-.89*s))
			w.ball(Vector3(0,1.009,.249),Vector3(.106,.119,.086),BUTTER)
		"robot","space":
			robot(w,k=="space")
		"wizard","pirate","hero":
			var outfit: String={"wizard":GRAPE,"pirate":INK,"hero":NAVY}[k]
			var edge:=BUTTER if k=="wizard" else CORAL
			vest(w,outfit,edge,.794 if k=="wizard" else .911)
			cape(w,CORAL if k!="wizard" else GRAPE,"9d3034" if k!="wizard" else "684e99")
			if k=="hero":
				w.ball(Vector3(0,1.222,-.204),Vector3(.146,.143,.035),BUTTER)
				mask(w,Vector3(0,1.207,-.248),.181)
			elif k=="wizard":
				star(w,Vector3(.029,1.264,-.214),.112)
				star(w,Vector3(-.122,1.103,-.197),.059)
				star(w,Vector3(.155,1.343,-.18),.053)
				w.sew([[1.038,.292,.218,0],[1.082,.292,.217,0]],"9a6fc7")
			else:
				w.sew([[1.07,.282,.22,0],[1.153,.272,.216,0]],HIDE)
				w.ball(Vector3(0,1.11,-.22),Vector3(.066,.047,.015),BUTTER)
				for s in [-1,1]:
					w.ball(Vector3(.223*s,1.407,0),Vector3(.106,.047,.182),BUTTER)
					for j in 3: w.ball(Vector3(.102*s,1.201+j*.07,-.197),Vector3.ONE*.019,BUTTER)

func robot(w,space:bool):
	var shell:="e7e4cd" if space else "8daeb8"
	vest(w,shell,JADE if space else INK,.916)
	w.ball(Vector3(0,1.206,-.195),Vector3(.204,.153,.065),INK)
	w.ball(Vector3(0,1.238,-.248),Vector3(.138,.048,.018),JADE)
	for j in 3: w.ball(Vector3(.072*(j-1),1.146,-.256),Vector3.ONE*.021,[CORAL,BUTTER,CREAM][j])
	for s in [-1,1]:
		if space:
			w.rod(Vector3(.109*s,1.048,.241),Vector3(.109*s,1.356,.241),.09,INK)
			w.ball(Vector3(.109*s,1.363,.241),Vector3(.088,.059,.088),CORAL)
		else:
			w.ball(Vector3(.291*s,1.363,0),Vector3(.079,.077,.141),BUTTER)
