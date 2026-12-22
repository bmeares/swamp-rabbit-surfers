extends "res://sunday/workshop.gd"
## The little models on the six dividers of the collection. The notebook,
## lapel pin and rabbit are also turntable models on their detail pages.
const DIVIDERS := {"Gear":"hat", "Ride kit":"bicycle", "Perks":"flask", "Keepsakes":"notebook", "Secrets":"rabbit", "Milestones":"pin"}
const CREAM := "fff0cf"
const GOLD := "ffb445"
const BRASS := "ba622c"
const TEAL := "136855"
const CORAL := "dd563c"
const CHOCOLATE := "592e1f"

func assemble(key: String):
	match key:
		"hat": _hat()
		"bicycle":
			var bike := preload("res://sunday/cycle.gd").new()
			add_child(bike)
			bike.bicycle("ed8831")
			bike.rotation.y = -PI * .5
			bike.position.y = -.60
		"flask": _flask()
		"notebook": _book()
		"rabbit": _rabbit()
		"pin": _pin()
	finish()

func _daisy(at: Vector3, r: float):
	for i in 8:
		var a := TAU*i/8
		ball(at+UP.rotated(Z,a)*r*.61, Vector3(.24,.45,.19)*r,CREAM,Basis(Z,a))
	ball(at+Z*r*.12, Vector3(.44,.44,.29)*r, GOLD)

func _hat():
	sew([[-.24,.04,.04,0],[-.24,.82,.74,0],[-.18,.94,.85,0],[-.14,.95,.86,0],[-.12,.90,.82,0],
		[-.16,.60,.54,0],[-.13,.56,.50,0],[.19,.50,.45,0],[.31,.39,.36,0],[.35,.22,.21,0],[.36,0,0,0]],"eeac56",44)
	sew([[-.16,.581,.523,0],[-.08,.564,.51,0],[.045,.542,.495,0]],TEAL,36)
	for i in 4:
		var r := .69 + i*.065
		var y := -.152 + (r-.69)*.15
		sew([[y,r,.91*r,0],[y+.002,r+.01,.91*r+.01,0]],"ce8438",44)
	_daisy(Vector3(.12,.015,.519),.198)
	for sign_x in [-1,1]:
		ball(Vector3(.11+sign_x*.18,-.056,.50),Vector3(.059,.13,.036),"7a932b",Basis(Z,-1.13*sign_x))

func _flask():
	sew([[-.76,0,0,0],[-.76,.28,.28,0],[-.70,.36,.36,0],[-.52,.37,.37,0],
		[.36,.37,.37,0],[.43,.32,.32,0],[.49,.24,.24,0],[.57,.24,.24,0]],"208875",36)
	sew([[-.75,.30,.30,0],[-.72,.365,.365,0],[-.59,.377,.377,0]],CHOCOLATE)
	sew([[.45,.31,.31,0],[.52,.302,.302,0]],CREAM)
	sew([[.52,.312,.312,0],[.66,.315,.315,0],[.69,.293,.293,0],[.69,0,0,0]],CORAL)
	sweep([Vector3(-.18,.68,0),Vector3(-.13,.84,0),Vector3(.13,.84,0),Vector3(.18,.68,0)],[.045,.047,.047,.045],CHOCOLATE)
	_daisy(Vector3(0,-.065,.403),.253)
	rotation.z = -.18

func _book():
	box(Vector3.ZERO, Vector3(1.09,1.38,.30),CREAM)
	for i in [-1,1]:
		box(Z*i*.18,Vector3(1.16,1.5,.073),"34735b")
	rod(Vector3(-.54,-.75,0),Vector3(-.54,.75,0),.217,TEAL)
	for y in [-.6,.6]:
		rod(Vector3(-.54,y-.03,0),Vector3(-.54,y+.03,0),.232,GOLD)
	box(Vector3(.19,-.776,.073),Vector3(.165,.29,.041),CORAL)
	box(Vector3(.48,.033,.232),Vector3(.26,.22,.057),CHOCOLATE)
	ball(Vector3(.44,.033,.266),Vector3(.055,.055,.018),GOLD)
	var p := Vector3(-.049,0,.239)
	ball(p,Vector3(.34,.431,.042),GOLD)
	ball(p+Z*.02,Vector3(.315,.403,.052),CHOCOLATE)
	_daisy(p+Z*.08,.207)
	for i in [-1,1]:
		box(p+UP*i*.525,Vector3(.42,.019,.028),GOLD)
	rotation.z = -.19

func _rabbit():
	for s in [-1,1]:
		var base := Vector3(s*.249,.401,0)
		ball(base,Vector3(.19,.488,.19),CREAM,Basis(Z,-s*.224))
		ball(base+Z*.087,Vector3(.123,.405,.125),"ec927a",Basis(Z,-s*.224))
	ball(Vector3(0,-.167,.04),Vector3(.675,.602,.53),CREAM)
	for s in [-1,1]:
		ball(Vector3(s*.238,-.125,.529),Vector3(.055,.081,.046),CHOCOLATE)
		ball(Vector3(s*.238-.012,-.09,.567),Vector3.ONE*.015,CREAM)
		ball(Vector3(s*.348,-.234,.485),Vector3(.095,.053,.019),"f58b72",Basis(UP,s*.56))
	ball(Vector3(0,-.237,.58),Vector3(.067,.043,.033),CHOCOLATE)
	for s in [-1,1]:
		sweep([Vector3(0,-.26,.573),Vector3(.054*s,-.321,.56),Vector3(.12*s,-.282,.538)],[.014,.014,.008],CHOCOLATE)
	_daisy(Vector3(.399,.261,.35),.221)

func _pin():
	for s in [-1,1]:
		var angle: float = s*.34
		box(Vector3(.22*s,-.37,-.08),Vector3(.36,.96,.094),CORAL,Basis(Z,angle))
		box(Vector3(.22*s,-.37,-.02),Vector3(.20,.96,.036),GOLD,Basis(Z,angle))
	var p := UP*.19
	for i in 14:
		var a := TAU*i/14
		ball(p+UP.rotated(Z,a)*.52,Vector3(.193,.158,.112),BRASS,Basis(Z,a))
		ball(p+UP.rotated(Z,a)*.51+Z*.082,Vector3(.19,.155,.11),GOLD,Basis(Z,a))
	ball(p+Z*.137,Vector3(.57,.57,.095),CREAM)
	ball(p+Z*.19,Vector3(.50,.50,.115),TEAL)
	for s in [-1,1]:
		ball(p+Vector3(.099*s,.17,.312),Vector3(.063,.174,.043),CREAM,Basis(Z,-.26*s))
	ball(p+Vector3(0,-.082,.317),Vector3(.219,.181,.035),CREAM)
