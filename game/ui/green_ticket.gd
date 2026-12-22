extends Control
## A torn paper ticket shared by the Journal entry and the riding notice.
const PASS=preload("res://interact/green_pass.gd")
const SEAL=preload("res://ui/greenville_stamps.gd")
const P=preload("res://ui/palette.gd")
const FEEL=preload("res://player/feel_prefs.gd")
const PADS:=[Color("2b6657"),Color("a04432"),Color("654970"),Color("914128"),Color("255c76"),Color("865321")]
var collected:Dictionary={}
var fresh:=""
var pulse:=0.
var tween:Tween
var backing:Color=P.PAPER
var paper:=StyleBoxFlat.new()

func _init():
	name="HeritageTicket"
	mouse_filter=MOUSE_FILTER_IGNORE
	size_flags_horizontal=SIZE_EXPAND_FILL
	custom_minimum_size=Vector2(0,62)
	paper.bg_color=Color("f1dab1")
	paper.border_color=Color("cfa66c")
	paper.set_border_width_all(1)
	paper.set_corner_radius_all(7)

func show_progress(found:Dictionary,key:="",tint:=P.PAPER):
	collected=found.duplicate()
	fresh=key
	backing=tint
	var names:=PackedStringArray()
	for stop in PASS.STOPS:
		if collected.has(stop): names.append(PASS.STOPS[stop][0])
	accessibility_name="Ticket with %d of six stamps"%names.size()
	if not names.is_empty(): accessibility_description=", ".join(names)
	if tween: tween.kill()
	pulse=0.
	show()
	queue_redraw()
	if not key.is_empty() and not FEEL.reduce_motion() and is_inside_tree():
		pulse=1.
		tween=create_tween().set_ignore_time_scale(true)
		tween.tween_interval(.31)
		tween.tween_method(_press,1.,0.,.29).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _press(t:float):
	pulse=t
	queue_redraw()

func _draw():
	var pitch:=minf((size.x-40.)/6.,(size.y-8.)*1.16)
	if pitch<8.: return
	var r:=minf(pitch*.402,(size.y-13.)*.5)
	var box:=Rect2((size-Vector2(pitch*6.+18.,2.*r+11.))*.5,Vector2(pitch*6.+18.,2.*r+11.))
	draw_style_box(paper,box)
	var i:=0
	for id in PASS.STOPS:
		var inked:=collected.has(id)
		var x:=box.position.x+9.+pitch*i
		var center:=Vector2(x+pitch*.5,size.y*.5)
		if i>0:
			for y in [box.position.y,box.end.y]:
				draw_circle(Vector2(x,y),3.,backing,true,-1,true)
			draw_dashed_line(Vector2(x,box.position.y+6.),Vector2(x,box.end.y-6.),Color("bf9969"),1.,3.,true,true)
		var press:=pulse if fresh==id else 0.
		var tone:Color=PADS[i] if inked else Color("ae8455")
		var ball:=r*(1.+.26*press)
		draw_circle(center,ball,Color("fff2d6"),true,-1,true)
		if inked:
			draw_arc(center,ball,0.,TAU,42,tone,maxf(1.5,r*.091),true)
			draw_arc(center,ball*.84,0.,TAU,42,tone,1.,true)
		else:
			for j in 16:
				draw_arc(center,r,j*TAU/16.,j*TAU/16.+.234,4,tone,1.3,true)
		SEAL.imprint(self,center,ball*.86,{"id":id,"ink":tone,"border":Color("fff2d6"),"rule":Color("da7b33") if inked else tone})
		i+=1
