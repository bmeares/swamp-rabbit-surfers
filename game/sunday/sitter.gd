extends "res://sunday/neighbors.gd"
## Somebody at the café table: the same friend as along the road, on a bench, with a cup in the right hand.
## The node stands on the seat's floor; the body faces +Z like the standing one.
const SEAT := .50                 # top of the bench
const LOW := SEAT-.614            # how far the standing figure sinks so that the coat's hem rests on it
const ELBOW := Vector3(.302,.93,.085)
const CUP := ["fff0c9","e07a4f","3f8f86","f1b252"]

var arm: Node3D                   # the right forearm, with the cup
var clock := 0.0
var look_at_lens := 0.0           # how far the head has turned to the camera
var turn := 0.0                   # the way to it, seen from this seat
var cheers := 0.0

func make(look: Dictionary):
	var cloth := look.duplicate()
	cloth.props = look.props.filter(func(prop): return prop=="helmet")    # only the shirt remembers it
	_limbs(cloth)
	make_coat(cloth)
	if look.has("scarf"): ball(UP*1.247,Vector3(.245,.085,.207),look.scarf)
	finish()
	_head(cloth)                                   # Mary keeps her helmet on: nobody would know her without it
	_forearm(cloth)
	for item in get_children(): item.position.y += LOW

func _limbs(look: Dictionary):
	var skin := Color(look.get("skin_colour","#f3c2a3"))
	var coat := Color(look.outfit_colour)
	var cloth := coat.darkened(.12) if is_tailored(look) else Color("38596b")
	if look.outfit_style=="cardigan": cloth = coat.darkened(.34)
	var floor_y := -LOW
	for s in [-1,1]:
		var x: Vector3 = X*s
		var hip := x*.125+UP*.70-Z*.03
		var knee := x*.138+UP*.695+Z*.37
		var shoe := x*.135+UP*(floor_y+.088)+Z*.385
		sweep([hip-Z*.07,hip,hip.lerp(knee,.5),knee-Z*.03,knee+Z*.035-UP*.045],[.03,.125,.119,.108,.09],cloth,1.,3,14)
		sweep([knee+UP*.035-Z*.02,knee-UP*.03+Z*.012,knee.lerp(shoe,.55)+Z*.01,shoe+UP*.03],[.03,.104,.092,.083],cloth,1.,3,14)
		trainers(shoe,INK)
		var shoulder := UP*1.13+x*.202
		var elbow := Vector3(ELBOW.x*s,ELBOW.y,ELBOW.z)
		upper_sleeve(look,shoulder,elbow)
		if s==1: continue
		# The left hand lies on the table.
		var wrist := Vector3(-.17,.915,.325)
		lower_sleeve(look,elbow,wrist)
		ball(wrist+Vector3(.02,-.003,.055),Vector3(.082,.066,.083),skin)
		ball(wrist+Vector3(.075,.012,.045),Vector3(.04,.04,.052),skin)

func _forearm(look: Dictionary):
	arm = Node3D.new()
	add_child(arm)
	arm.position = ELBOW
	var skin := Color(look.get("skin_colour","#f3c2a3"))
	var start := get_child_count()
	var wrist := Vector3(.165,.935,.318)
	lower_sleeve(look,ELBOW,wrist)
	ball(wrist+Vector3(-.012,.0,.058),Vector3(.081,.075,.08),skin)
	var cup := wrist+Vector3(-.075,.018,.098)
	var color: String = CUP[posmod(hash(look.get("name","")),CUP.size())]
	rod(cup-UP*.056,cup+UP*.05,.062,color)
	rod(cup+UP*.05,cup+UP*.0525,.052,"a9622c")
	rod(cup-UP*.062,cup-UP*.052,.05,"fff8e6")
	ball(wrist+Vector3(-.022,.03,.092),Vector3(.042,.05,.045),skin)
	finish()
	for item in get_children().slice(start):
		item.reparent(arm,false)
		item.position -= ELBOW

## Where the cup is, for the steam above it.
func cup_top() -> Vector3:
	return Vector3(.09,.985+LOW,.416)

func raise_cup(delay: float):
	if arm==null: return
	var lift := create_tween().set_trans(Tween.TRANS_SINE)
	lift.tween_interval(delay)
	lift.tween_property(self,"cheers",1.,.32).set_ease(Tween.EASE_OUT)
	lift.tween_interval(.62)
	lift.tween_property(self,"cheers",.0,.5).set_ease(Tween.EASE_IN_OUT)

## A little life while they sit: heads wander, now and then towards whoever looks.
func sit(dt: float, lens: bool):
	clock += dt
	look_at_lens = move_toward(look_at_lens,1. if lens else 0.,dt*2.2)
	var k := smoothstep(0.,1.,look_at_lens)
	var idle := .22*sin(clock*.43)+.09*sin(clock*1.17)
	head_pivot.rotation = Vector3(.035*sin(clock*.7)-.10*cheers,lerpf(idle+turn*.45,turn,k),.03*sin(clock*.53)*(1.-k))
	arm.rotation.x = -.92*smoothstep(0.,1.,cheers)
