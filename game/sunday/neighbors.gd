extends "res://sunday/workshop.gd"
## Fictional encounters, like the Story chapters. Local history is kept separate
## from the conversations and comes from the game's sourced lore cards.
const INK = "352b35"
const SHIRT = "ffeed6"

static func stops() -> Array:
	return [
		_row("shanna_raines","shanna_library","Hughes Main Library","heritage_green",-1,
			"I found a pressed leaf in a returned book. Want to see what else we keep here?",
			"Old maps. I like tracing the route home on a street that isn't there anymore."),
		_row("tima_belge","tina_one_city_plaza","One City Plaza","heller",1,
			"I'm trying out this plaza at kid height. What can you see from down here?",
			"Shoes, mostly! But also the little pockets of shade where families stop together."),
		_row("main_st_mike","mikes_pizza","Belladina’s","mice",-1,
			"I've got a theory about those little mice downtown. Want to hear it?",
			"Everyone says they're here for cheese. But I see them eyeing the crust."),
		_row("cameron_campbell","main_street","Main Street","main_trees",1,
			"Pick a tree. See how far its shade reaches across the street?",
			"Now imagine a whole row of them. That's how a hot walk becomes a nice one."),
		_row("shannon_lavrine","shannon_city_hall","City Hall","liberty_bridge",-1,
			"When I have visitors at City Hall, I take the long way to the falls. Know why?",
			"That first glimpse between the trees. Then the whole river opens up."),
		_row("knox_white","tour_falls","Falls Park","camperdown",1,
			"Hard to picture a road right over the waterfall, isn't it?",
			"I like to stand here and count how many people stop just to listen."),
		_row("mary_mcgowan","bike_valet","Bike Valet","falls_cottage",-1,
			"Best part of a bike valet shift? All the things people carry home.",
			"Flowers in a bottle cage. A baguette strapped to a rack. Even a little dog!"),
		_row("steve_eager","festival_stage","Peace Center","peace_center",-1,
			"Can I borrow the sound of your bike for a song?",
			"That little tick when you coast is just right. The river can do the bass line."),
		_row("calin_owens","srt_unity_meetup","Unity Park","unity_bridges",-1,
			"See the paths on the other bank? Look how close they are.",
			"Before a bridge goes in, that short trip can take you all the way around the block."),
		_row("ty_houck","ty_trail_hub","Spinks Bridge","srt_rail",-1,
			"You can feel a little bit of railroad history right through your pedals.",
			"See how gently the trail climbs? A train liked an easy grade as much as we do.")
	]

static func _row(id, place, area, card, side, greeting, reply):
	return {"id":id,"place":place,"area":area,"lore":"lore_"+card,"side":side,"hello":greeting,"reply":reply}

const GOLD = "f1b252"

const THANKS = {
	"shanna_raines":"These would make lovely bookmarks. I’ll press them in the big atlas.",
	"tima_belge":"Thank you! I know a little windowsill that could use these.",
	"main_st_mike":"Just the thing for the table by the window. That’s my favorite spot.",
	"cameron_campbell":"Look at that yellow! I’d love a whole patch of these along Main.",
	"shannon_lavrine":"Oh, thank you! I’ll put these where everyone coming in can see them.",
	"knox_white":"Well, look at that. A little piece of Falls Park to take home.",
	"mary_mcgowan":"Perfect! I’ve got an empty water bottle and a spot in my basket.",
	"steve_eager":"Three flowers. Three chords. I think we’ve got a song.",
	"calin_owens":"I’ll take the long way back so I can show these off.",
	"ty_houck":"Thank you! These remind me of the first blooms along the old rail bed."
}

# On the second visit. Every sentence here and below is one they already say in Greenville (data/content/friends.json,
# npcs.json and dialogue.json), some of them shortened.
const AGAIN := {
	"shanna_raines":["Good to see you back. Found anything interesting out there?",
		"You notice things and you write them down. That makes you a good researcher."],
	"tima_belge":["I'm glad you came back.",
		"The best part of community work is seeing families meet each other."],
	"main_st_mike":["Everybody's a regular if they come back twice.",
		"Main Street's the heart of the city, friend. Trees, patios, people. Best block in the South."],
	"cameron_campbell":["How's the day treating you?",
		"Every tree, bench and crosswalk out here was somebody's project once."],
	"shannon_lavrine":["Good to see you again.",
		"Good cities are built one block at a time, by many hands."],
	"knox_white":["Come stand at the rail. Listen to the water.",
		"People said we couldn't give the river back to the city. Look at it now."],
	"mary_mcgowan":["You ride like a true advocate. Courteous, careful and happy.",
		"I want a kid to be able to bike from any neighborhood to the Swamp Rabbit Trail safely."],
	"steve_eager":["You've got rhythm, friend. Next time, you're on stage with me.",
		"I want every corner of Greenville in a song someday."],
	"calin_owens":["Is there somewhere you always ring your bell? I hear a whole chorus near the bridges.",
		"Coming back from downtown, I like to take a different way home. Even one block can change the ride."],
	"ty_houck":["Glad you are out on the trail. Where are you heading?",
		"A trail map tells you how to get there. I like to ask riders what made them stop along the way."]
}

# At the café table: one before the cup, one after it. At the long table only the first is said; of three, the first is for it alone.
const TABLE := {
	"shanna_raines":["A library is a place where anyone can sit down and find out more.",
		"People come in with one old photograph and leave with a whole story."],
	"tima_belge":["Listen to them. That's the sound of a neighborhood working.",
		"I notice the small things: where a tired parent can sit, where a child can see a familiar face.",
		"Quiet corners count."],
	"main_st_mike":["A good shift leaves time to notice who's waiting at the door.",
		"Pizza's always on me."],
	"cameron_campbell":["You show up, you help, and nobody has to ask twice. Thank you.",
		"Main Street works because a lot of small things go right at once: trees, sidewalks, benches, people."],
	"shannon_lavrine":["The best tour leaves space for somebody to point out the thing I walked past a hundred times.",
		"Falls Park is proof a city can give a river back to its people."],
	"knox_white":["A great city has a great park at its heart. Greenville has a few.",
		"Everyone says the same thing: you showed up and helped. Thank you."],
	"mary_mcgowan":["Every new bike lane starts with neighbors asking for it.",
		"Thank you for riding with us."],
	"steve_eager":["Honey! For the voice. You know your musicians.",
		"Playing for a home crowd is the best feeling there is."],
	"calin_owens":["I can tell you know this town. You point out a good place to stop before you tell me which way to turn.",
		"When I look at a map, I start with a front door. Where can somebody ride from there?"],
	"ty_houck":["The best part of a trail for me is watching two friends come along, talking the whole way.",
		"The trail rewards you for taking a little time to look around."]
}
const CHEESE := "Cheese! You know what this is? This is the start of a pizza."     # Mike, and nobody else

var head_pivot: Node3D
var expression_mat: ShaderMaterial
var gesture: Tween
var flowers: Node3D
var gift_point := Vector3(-.34,.69,.105)

func receive():
	if flowers: return
	var stems := preload("res://sunday/workshop.gd").new()
	flowers = stems
	add_child(stems)
	stems.position = gift_point
	for i in 3:
		var bloom := Vector3((i-1)*.106,.213+(.104 if i==1 else .012*i),.119-.026*i)
		stems.rod(-bloom*.4,bloom,.01,"558047")
		var petal := [SHIRT,"ffbd3e","ff8069"][i] as String
		for j in 8:
			var axis := X.rotated(Z,j*PI/4.)
			stems.ball(bloom+axis*.051,Vector3(.042,.021,.023),petal,Basis(Z,j*PI/4.))
		stems.ball(bloom+Z*.024,Vector3(.036,.036,.023),"eb892e")
	for s in [-1,1]:
		stems.ball(Vector3(.071*s,.133,.042),Vector3(.085,.035,.024),"588648",Basis(Z,s*.46))
		stems.ball(Vector3(.036*s,.082,.067),Vector3(.051,.024,.02),"dc4240",Basis(Z,s*.27))
	stems.finish()

func react(reply: bool, delighted := false):
	if gesture: gesture.kill()
	gesture = create_tween().set_trans(Tween.TRANS_SINE)
	var tilt := .077 if reply else -.052
	gesture.tween_property(head_pivot,"rotation",Vector3(.13 if delighted else .072,.085,tilt),.19)
	gesture.tween_property(head_pivot,"rotation",Vector3(-.025,.123,tilt*.58),.27)
	gesture.tween_property(head_pivot,"rotation",Vector3.ZERO,1.2)
	expression_mat.set_shader_parameter("delight",1. if delighted else 0.)
	if delighted:
		gesture.parallel().tween_method(func(v): expression_mat.set_shader_parameter("delight",v),1.,0.,.43).set_delay(.24)

func make(look: Dictionary):
	_limbs(look)
	make_coat(look)
	_props(look)
	finish()
	_head(look)
	shade(UP*.016,.93,.67)

func _limbs(look: Dictionary):
	var skin := Color(look.get("skin_colour","#f3c2a3"))
	var coat := Color(look.outfit_colour)
	var tailored := is_tailored(look)
	var cloth := coat.darkened(.12) if tailored else Color("38596b")
	for s in [-1,1]:
		var x: Vector3 = X*s
		var shoe := x*.122+UP*.088
		sew([[.104,.078,.088,0,shoe.x],[.16,.097,.094,0,shoe.x],[.427,.091,.093,.011,shoe.x],
			[.659,.117,.136,0,shoe.x],[.79,.125,.134,0,shoe.x]],cloth,16)
		trainers(shoe,INK)
		var shoulder := UP*1.13+x*.202
		var bent: bool = s==1 and not look.props.is_empty()
		var elbow := UP*.921+x*.322+Z*.021
		var wrist := UP*.842+x*.305+Z*.224 if bent else UP*.739+x*.34+Z*.075
		if bent and "bike" in look.props:
			elbow += UP*.063
			wrist = Vector3(.382,1.,.189)
		var hand := wrist+(Z*.058 if bent else -UP*.051)
		upper_sleeve(look,shoulder,elbow)
		lower_sleeve(look,elbow,wrist)
		ball(hand,Vector3(.08,.092,.081),skin)
		ball(hand-x*.057+UP*.026+Z*.04,Vector3(.041,.055,.042),skin)
	if look.outfit_style=="cardigan":
		sew([[.335,.303,.202,0],[.348,.312,.211,0],[.46,.296,.188,0],[.674,.247,.157,0]],coat.darkened(.34))

func _head(look: Dictionary):
	# Group only the head under a pivot at the neck. The city bake instead
	# binds the same pieces to the rig's existing animated head joint.
	head_pivot = Node3D.new()
	add_child(head_pivot)
	head_pivot.position = UP*1.274
	var start := get_child_count()
	make_head(look)
	finish()
	expression_mat = get_node("Face").material_override
	for item in get_children().slice(start): item.reparent(head_pivot,false)
	for item in head_pivot.get_children(): item.position -= head_pivot.position

static func is_tailored(look: Dictionary) -> bool:
	return look.outfit_style in ["business","pantsuit","cardigan","blazer"] or look.hair=="curls"

func trainers(shoe: Vector3, tint):
	ball(shoe+Z*.044,Vector3(.112,.092,.192),tint)
	ball(shoe+Z*.044-UP*.053,Vector3(.115,.041,.193),SHIRT)
	for i in 3:
		var center := shoe+Z*(.067+i*.035)+UP*(.087-.006*i)
		rod(center-X*.049,center+X*.049,.007,SHIRT)

func upper_sleeve(look: Dictionary, shoulder: Vector3, elbow: Vector3):
	var coat := Color(SHIRT if look.outfit_style=="barista" else look.outfit_colour)
	var short: bool = look.hair in ["lowbun","crop"]
	var axis := shoulder.direction_to(elbow)
	var end := shoulder.lerp(elbow,.69) if short else elbow
	sweep([shoulder-axis*.084,shoulder-axis*.054,shoulder,shoulder.lerp(end,.44),end,
		end+axis*.029,end+axis*(.032 if short else .071)],[.005,.073,.096,.101,.084,.078,.007],coat,1.,2,12)
	if short:
		sweep([end-axis*.021,end,end+axis*.018],[.09,.091,.088],coat.darkened(.12),1.,1,12)
		sweep([end,elbow,elbow+axis*.055],[.071,.064,.005],Color(look.get("skin_colour","#f3c2a3")),1.,2,12)

func lower_sleeve(look: Dictionary, elbow: Vector3, wrist: Vector3):
	var coat := Color(look.outfit_colour)
	var skin := Color(look.get("skin_colour","#f3c2a3"))
	var rolled: bool = look.outfit_style=="uniform" or look.hair=="mane"
	var bare: bool = look.hair in ["lowbun","crop"]
	var axis := elbow.direction_to(wrist)
	sweep([elbow-axis*.052,elbow,elbow.lerp(wrist,.29),elbow.lerp(wrist,.87),wrist+axis*.019],
		[.012,.067,.072,.055,.057],skin,1.,2,12)
	if bare: return
	var end := elbow.lerp(wrist,.43 if rolled else .96)
	var trim := Color(SHIRT) if is_tailored(look) else coat.lightened(.15)
	sweep([elbow-axis*.068,elbow-axis*.024,elbow,elbow.lerp(end,.58),end,end+axis*.005],
		[.01,.073,.084,.088,.076,.051],coat,1.,2,12)
	sweep([end-axis*.042,end-axis*.036,end,end+axis*.008],[.083,.09,.087,.056],trim,1.,1,12)
	if look.hair=="mane":
		sweep([wrist-axis*.061,wrist-axis*.054,wrist,wrist+axis*.004],[.063,.069,.068,.054],INK,1.,1)
	if look.outfit_style=="pantsuit":
		for j in 4:
			var angle := .7+j*.55
			ball(end-axis*.017+Vector3(cos(angle)*.087,0,sin(angle)*.087),Vector3.ONE*.011,coat)

func make_coat(look: Dictionary):
	var skin := Color(look.get("skin_colour","#f3c2a3"))
	var coat := Color(SHIRT if look.outfit_style=="barista" else look.outfit_colour)
	var tailored := is_tailored(look)
	var waist := .228 if tailored else .25
	var hem := .608 if tailored else .632
	var torso: MeshInstance3D = sew([[hem-.018,.001,.001,0],[hem-.016,.268,.181,0],[hem+.018,.277,.193,0],
		[.862,waist,.164,.005],[1.029,.249,.187,.018],[1.157,.263,.163,0],
		[1.214,.205,.132,0],[1.244,.079,.079,0]],coat)
	if look.outfit_style=="uniform":
		var checks := ShaderMaterial.new()
		checks.shader = preload("res://sunday/gingham.gdshader")
		torso.name = "Gingham"
		torso.material_override = checks
	sew([[hem+.006,.274,.193,0],[hem+.026,.277,.195,0]],coat.darkened(.24))
	rod(UP*1.15,UP*1.32,.108,skin)
	if tailored:
		var top := {"pantsuit":"211e27","business":"1649e9","blazer":"c5e0ff"}.get(look.outfit_style,"98c9ec" if look.hair=="curls" else SHIRT) as String
		sew([[.844,.004,.01,.178],[1.091,.103,.029,.196],[1.194,.146,.028,.159],[1.228,.108,.016,.114]],top)
		for s in [-1,1]:
			var lapel := Color("134de4") if look.outfit_style=="business" else coat.lightened(.11)
			sweep([Vector3(.017*s,.866,.18),Vector3(.077*s,1.014,.208),
				Vector3(.129*s,1.131,.17),Vector3(.112*s,1.206,.099),Vector3(.082*s,1.226,.032)],
				[.005,.032,.048,.041,.019],lapel,.47)
			box(Vector3(s*.163,.787,.161),Vector3(.122,.024,.021),coat.darkened(.23),Basis(Z,s*.083))
			if look.hair in ["swept","curls"]:
				sew([[1.099,.002,.002,.231,.084*s],[1.168,.042,.014,.196,.067*s],
					[1.21,.031,.013,.154,.047*s]],Color(top).lightened(.38),10)
		ball(Vector3(-.157,1.106,.196),Vector3(.026,.026,.011),GOLD)
	else:
		sew([[1.166,.163,.161,0],[1.234,.147,.148,0]],coat.darkened(.2))
		if look.hair in ["long","mane"]:
			sew([[1.012,.007,.006,.211],[1.162,.082,.021,.17],[1.22,.107,.019,.139]],skin if look.hair=="long" else SHIRT)
			if look.hair=="mane":
				for s in [-1,1]: rod(Vector3(.086*s,1.21,.163),Vector3(0,1.063,.226),.009,INK)
				ball(Vector3(0,1.059,.227),Vector3(.024,.029,.012),GOLD)
		if look.outfit_style=="uniform":
			for s in [-1,1]:
				sew([[1.066,.002,.003,.205,s*.086],[1.15,.055,.013,.188,s*.072],
					[1.196,.045,.012,.154,s*.064],[1.23,.021,.009,.131,s*.083]],coat.lightened(.28),10)
			for j in 3: ball(Vector3(0,1.111-.083*j,.193+.024*sin(j*1.73)),Vector3.ONE*.012,SHIRT)
			ball(Vector3(-.142,1.044,.184),Vector3(.034,.034,.011),"285648")
		if "helmet" in look.props:
			bicycle_print(Vector3(0,1.023,.212))
		if look.outfit_style=="barista":
			for s in [-1,1]: rod(Vector3(.128*s,1.21,.112),Vector3(.083*s,.969,.208),.031,"97482a")
			box(Vector3(0,.861,.205),Vector3(.308,.347,.024),"a95031")
			box(Vector3(0,.821,.219),Vector3(.217,.109,.014),"cd7246")
	if tailored or look.outfit_style=="uniform":
		for i in 3:
			ball(Vector3(.012,.719+i*.076,.193-.008*i),Vector3(.014,.014,.009),GOLD)

func bicycle_print(at: Vector3):
	for s in [-1,1]:
		part("ring",at+X*s*.071,Vector3.ONE*.047,SHIRT,Basis(X,PI/2))
	var left := at-X*.071
	var top := at+UP*.06-X*.036
	var stem := at+UP*.065+X*.042
	var frame := [left,top,at,stem,at+X*.071,stem,stem+UP*.012+X*.018]
	for i in frame.size()-1: rod(frame[i],frame[i+1],.004,SHIRT)
	rod(top,stem,.004,SHIRT)
	rod(left,at,.004,SHIRT)
	rod(top-X*.024,top+X*.012,.005,SHIRT)

func make_head(look: Dictionary, wardrobe := false):
	var face := UP*1.575
	var skin := Color(look.get("skin_colour","#f3c2a3"))
	var hair := Color(look.hair_colour)
	for s in [-1,1]:
		var x: Vector3 = X*s
		ball(face+x*.337-UP*.009,Vector3(.066,.08,.058),skin)
		ball(face+x*.361-UP*.012+Z*.041,Vector3(.027,.042,.016),skin.darkened(.17))
		if look.hair=="long":
			part("ring",face+x*.319-UP*.142+Z*.186,Vector3.ONE*.078,"d5dde6",Basis(X,PI/2))
		if look.outfit_style=="business":
			ball(face+x*.32-UP*.081+Z*.202,Vector3.ONE*.026,"fff8d9")
			ball(face+x*.32-UP*.049+Z*.201,Vector3.ONE*.014,GOLD)
	preload("res://sunday/face.gd").add_to(self,look,wardrobe)
	if wardrobe and look.face=="glasses":
		for s in [-1,1]:
			var frame := face+Vector3(.139*s,-.03,.341)
			part("ring",frame,Vector3.ONE*.103,INK,Basis(X,PI/2))
			rod(frame+X*.093*s,face+X*.36*s,.012,INK)
		rod(face+Vector3(-.04,-.023,.341),face+Vector3(.04,-.023,.341),.012,INK)
	if not wardrobe: _hair(face,look,hair)
	if "helmet" in look.props:
		sew([[1.676,.341,.339,0],[1.691,.39,.386,0],[1.718,.406,.393,-.006],
			[1.819,.404,.394,-.013],[1.913,.359,.361,-.022],[1.985,.265,.282,-.026],
			[2.031,.147,.172,-.014],[2.05,.002,.002,-.006]],"687482",32)
		sew([[1.671,.361,.357,0],[1.683,.395,.388,0],[1.707,.405,.396,-.004]],"455263",32)
		ball(face+UP*.174+Z*.214,Vector3(.339,.051,.253),"262634")
		for i in [-2,-1,0,1,2]:
			var p := face+Vector3(.112*i,-.024*i*i,0)
			sweep([p+Vector3(0,.478,-.035),p+Vector3(0,.472,.106),
				p+Vector3(0,.422,.242),p+Vector3(0,.353,.336)],
				[.004,.028,.03,.007],"293846",.55)
		for s in [-1,1]:
			var cheek := face+Vector3(.329*s,-.106,.137)
			rod(face+Vector3(.376*s,.18,.112),cheek,.019,INK)
			rod(cheek,face+Vector3(.073*s,-.329,.13),.018,INK)

func _hair(face: Vector3, look: Dictionary, hair: Color):
	var style: String = look.hair
	var high: bool = look.outfit_style=="blazer"
	var fade: bool = look.outfit_style=="uniform"
	var long_cut := style in ["long","mane","wavy","bob"]
	var golden: bool = look.outfit_style=="business"
	var part_x := .012 if style in ["long","mane"] else .095
	var crown := hair.lightened(.16) if high else hair
	# A continuous cap fills the silhouette behind the part and the ears.
	var back := .413 if long_cut else .345
	var bottom := -.49 if style=="mane" or look.outfit_style=="pantsuit" else (-.38 if style!="bob" else -.265)
	if not long_cut: bottom = -.176
	var rows := [
		[bottom,.01,.01,-.15],[bottom+.032,back*.67,.154,-.156],
		[bottom+.085,back*.91,.221,-.149],[-.024,back,.262,-.122],
		[.12,back,.284,-.085],[.24,back*.87,.264,-.049],
		[.327,back*.61,.21,-.029],[.382,back*.32,.114,-.02],[.395,.003,.003,-.02]]
	for r in rows: r[0]+=face.y
	sew(rows,crown,24)
	if style=="lowbun":
		ball(face-Z*.302-UP*.184,Vector3(.193,.18,.183),hair)
		return
	for s in [-1,1]:
		var x: Vector3 = X*s
		if long_cut:
			var flip := .094 if style=="long" else (-.071 if style=="bob" else .007)
			var wave := .042 if style=="wavy" else .0
			var end := face+x*(.357+flip)+UP*bottom
			var tint := hair.lerp(Color("ffdfaa" if golden else "ab6839"),.23 if style=="wavy" else .0)
			sweep([face+x*.147+UP*.267,face+x*.297+UP*.171,face+x*.357-Z*.008,
				face+x*(.358+wave)-UP*.17,end+UP*.057,end+x*.024-UP*.004],
				[.084,.121,.111,.109,.074,.004],hair,1.57)
			if style=="wavy":
				for j in 2:
					var root := face+Z*(.109-.113*j)+x*(.36+.044*j)
					var length := -bottom+.069*j
					sweep([root+UP*.195-x*.087,root+UP*.074,root-.08*UP-x*.015,
						root-UP*(length*.46)+x*.037+Z*.024,root-UP*(length*.7)-x*.004+Z*.047,
						root-UP*(length*.94)+x*.014+Z*.023,root-UP*length+x*(.082 if golden else -.05)],
						[.04,.071,.075,.066,.084,.043,.003],tint.lightened(.035*j),.93)
			# Forelocks start on the same part and taper past the temples.
			var start := face+X*part_x+UP*.321+Z*.15
			var temple := face+x*.318+UP*.124+Z*.153
			var curl := .073 if style=="wavy" else -.018
			sweep([start-x*.058,start.lerp(temple,.23)+UP*.027+Z*.033,
				start.lerp(temple,.56)+UP*.019+Z*.067,temple,
				face+x*(.368+curl)+UP*.008+Z*.107],
				[.015,.093,.103,.079,.002],hair.lightened(.048),.89,5,14)
			if style=="mane" or golden:
				sweep([start,start.lerp(temple,.36)+UP*.073+Z*.068,temple+UP*.073+Z*.022,
					temple+x*.091+UP*.038-Z*.046],[.024,.06,.052,.002],tint.lightened(.07),.74)
		else:
			var temple := face+x*.322+UP*.109
			var tone := hair.lightened(.26 if high else (.17 if style=="curls" else .069))
			sweep([face+x*.117+UP*.306-Z*.027,face+x*.262+UP*.245,
				temple+UP*.052,temple-UP*.033+Z*.064,temple-UP*.12+Z*.091],
				[.051,.076,.062,.049,.006],tone,1.72)
	if long_cut: return
	if high:
		sweep([face+Vector3(-.276,.202,0),face+Vector3(-.152,.327,.063),
			face+Vector3(.041,.357,.028),face+Vector3(.251,.221,.018)],
			[.021,.052,.046,.008],hair.lightened(.32),1.69)
	elif style=="curls":
		for j in 4:
			var p := face+Vector3(-.221+.115*j,.236+.07*sin(.91*j),.145)
			sweep([p+Vector3(-.072,.008,.04),p+UP*.075+Z*.042,p+Vector3(.074,.098,-.023),
				p+Vector3(.121,.037,-.151),p+Vector3(.072,-.005,-.196)],
				[.005,.081,.096,.084,.018],hair.lightened(.031*j),.89)
	else:
		var h := .316 if fade else .279
		sweep([face+Vector3(-.327,.137,0),face+Vector3(-.215,h-.045,.119),
			face+Vector3(-.034,h,.159),face+Vector3(.168,h-.023,.139),face+Vector3(.319,.137,0)],
			[.012,.067,.078,.087,.015],hair,1.43,4,14)
		if not fade:
			sweep([face+Vector3(.238,.218,.15),face+Vector3(.079,.264,.227),
				face+Vector3(-.109,.239,.237),face+Vector3(-.267,.157,.144)],
				[.015,.073,.052,.003],hair.lightened(.06),.86)

func _props(look: Dictionary):
	if "bike" in look.props:
		var parked := preload("res://sunday/cycle.gd").new()
		add_child(parked)
		parked.position = Vector3(.578,0,-.064)
		parked.rotation.y = -2.98
		parked.bicycle("eba22e",true)
		gift_point = Vector3(.681,.894,.606)
	if "guitar" in look.props:
		gift_point = Vector3(.438,1.067,.326)
		ball(Vector3(-.173,.844,.296),Vector3(.224,.241,.084),"bd6828")
		ball(Vector3(.042,.921,.296),Vector3(.168,.184,.082),"d48134")
		ball(Vector3(-.063,.89,.381),Vector3(.088,.091,.013),INK)
		rod(Vector3(.037,.899,.308),Vector3(.725,1.193,.298),.043,"75432b")
		for i in 4:
			rod(Vector3(-.228,.799+i*.015,.394),Vector3(.722,1.164+i*.012,.343),.004,SHIRT)
	if "book" in look.props or "clipboard" in look.props:
		var book: bool = "book" in look.props
		var center := Vector3(.203,.912,.282)
		var rot := Basis(Z,.18)
		box(center,Vector3(.278,.341,.051),"924829",rot)
		box(center+Z*.034,Vector3(.244,.303,.017),SHIRT,rot)
		if book: box(center+Z*.055,Vector3(.265,.325,.02),"674970",rot)
		for j in 4:
			box(center+rot*Vector3(-.013,.069-.035*j,.071),Vector3(.165-j*.017,.009,.004),GOLD if book else "67868e",rot)
		box(center+rot*Vector3(0,.143,.064),Vector3(.104,.046,.023),GOLD,rot)
