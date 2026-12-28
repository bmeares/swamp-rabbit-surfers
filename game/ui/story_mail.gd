extends RefCounted
## The opening doubles as a loading screen. Draw straight to the presentation
## canvas so a busy frame can advance the type without a Control layout pass.
## Shape the finished lines once, then reveal characters in place.
const P = preload("res://ui/palette.gd")
const F = preload("res://ui/ui_fonts.gd")
const ICON = preload("res://ui/icons.gd")
const SENDER = preload("res://sunday/portraits/cameron_campbell.png")
var _paper := StyleBoxFlat.new()
var _stationery := StyleBoxFlat.new()
var _stamp := StyleBoxFlat.new()
var _bike: Texture2D
var _last_text := ""
var _last_size := Vector2.ZERO
var _last_cap := .0
var _last_scale := .0
var _lines: Array[Dictionary] = []
var _w := .0
var _h := .0
var _unit := 1.
var _rule_y := .0
var _sign_y := .0

func _init():
	_paper.bg_color=P.PAPER
	_paper.set_corner_radius_all(30)
	_paper.shadow_color=Color(P.INK,.38)
	_paper.shadow_size=21
	_paper.shadow_offset=Vector2(0,7)
	_stationery=_paper.duplicate()
	_stationery.set_corner_radius_all(13)
	_stamp.set_corner_radius_all(6)
	_stamp.bg_color=P.MOSS
	_bike=ICON.texture("bike",80,P.PAPER,P.HONEY)

func _section(text:String, at:int, face:Font, px:int, width:float, x:float, y:float, ink:Color, center:=false) -> float:
	var para:=TextParagraph.new()
	para.add_string(text,face,px)
	para.break_flags=TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	para.width=width
	var baseline:=face.get_ascent(px)
	var advance:=ceilf(face.get_height(px)+px*.07)
	for j in para.get_line_count():
		var r:=para.get_line_range(j)
		var row:=text.substr(r.x,r.y-r.x).strip_edges()
		var start:=x
		if center: start+=(width-face.get_string_size(row,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x)*.5
		_lines.append({"font":face,"px":px,"ink":ink,"at":at+r.x,"text":row,"pos":Vector2(start,y+baseline).round()})
		y+=advance
	return y

func _layout(vp:Vector2, text:String, cap:float, note:bool, reading_scale:=1.):
	if _last_size==vp and _last_text==text and _last_cap==cap and _last_scale==reading_scale: return
	_last_scale=reading_scale
	_last_size=vp
	_last_text=text
	_last_cap=cap
	_unit=clampf(minf(vp.x/1050.,vp.y/645.),.6,1.24)
	if reading_scale > 1.: _unit = maxf(_unit,reading_scale)
	_w=minf(vp.x-52.*_unit,(718. if note else 813.)*_unit*minf(cap,1.16))
	for i in 24:
		_lines.clear()
		var pad:=roundf(42.*_unit)
		var w:=_w-pad*2
		if note:
			var parts:=text.split("\n\n",true,2)
			var y:=26.*_unit
			y=_section(parts[0],0,F.heading(),roundi(31*_unit*cap),w-103.*_unit,pad,y+13.*_unit,P.INK)
			_rule_y=maxf(y+13.*_unit,97.*_unit)
			if parts.size()==3:
				var at:=parts[0].length()+2
				y=_section(parts[1],at,F.body(),roundi(25*_unit*cap),w,pad,_rule_y+22.*_unit,P.WALNUT)
				_sign_y=y+43.*_unit
				y=_section(parts[2],at+parts[1].length()+2,F.bold(),roundi(21*_unit*cap),w-69*_unit,pad+69*_unit,_sign_y-14.*_unit,P.MOSS)
				y=maxf(y,_sign_y+29*_unit)
			_h=roundf(y+29.*_unit)
		else:
			var last:=_section(text,0,F.heading(),roundi(31*_unit*cap),w,pad,56.*_unit,P.INK,true)
			_h=roundf(last+26.*_unit)
		if _h<vp.y-122.*_unit: break
		_unit*=.95

func _flower(ci:RID, at:Vector2):
	for j in 6:
		var v:=Vector2.from_angle(j*PI/3.)
		RenderingServer.canvas_item_add_circle(ci,at+v*5.*_unit,3.75*_unit,P.PERSIMMON,true)
	RenderingServer.canvas_item_add_circle(ci,at,3.47*_unit,P.HONEY,true)

func _post(ci:RID):
	var u:=_unit
	var rule:=Vector2(42.*u,_rule_y)
	RenderingServer.canvas_item_add_line(ci,rule,Vector2(_w-rule.x,_rule_y),P.OAT,1.6*u,true)
	var pos:=Vector2(_w-u*73.,u*49.)
	var c:=Color(P.EDGE,.59)
	for i in 3:
		var prev:=pos+Vector2(-100.,i*8.-2.)*u
		for j in 26:
			var next:=pos+Vector2(-97.+j*3.,i*8.-2.+sin(j*.34)*3.)*u
			RenderingServer.canvas_item_add_line(ci,prev,next,c,1.7*u,true)
			prev=next
	var rect:=Rect2(pos-Vector2(33.,32.)*u,Vector2(66.,64.)*u)
	_stamp.draw(ci,rect)
	for i in range(1,8):
		for side in [0.,1.]:
			RenderingServer.canvas_item_add_circle(ci,rect.position+Vector2(rect.size.x*i/8.,rect.size.y*side),2.3*u,P.PAPER,true)
			RenderingServer.canvas_item_add_circle(ci,rect.position+Vector2(rect.size.x*side,rect.size.y*i/8.),2.3*u,P.PAPER,true)
	_bike.draw_rect(ci,rect.grow(-7.*u),false)
	SENDER.draw_rect(ci,Rect2(42.*u,_sign_y-28.*u,56.*u,56.*u),false)

func draw(ci:RID, vp:Vector2, label:Label, cap:float, note:bool, kicker: String, reading_scale:=1.):
	_layout(vp,label.text,cap,note,reading_scale)
	var origin:=Vector2((vp.x-_w)/2.,(vp.y-_h)*.5 if note else vp.y-_h-47.*_unit).round()
	var a:=deg_to_rad(-1.35) if note else 0.
	var mid:=Vector2(_w,_h)*.5
	RenderingServer.canvas_item_add_set_transform(ci,Transform2D(a,origin+mid-mid.rotated(a)))
	var bounds:=Rect2(0,0,_w,_h)
	if note:
		_stationery.draw(ci,bounds)
		_post(ci)
	else:
		_paper.draw(ci,bounds)
		var face:=F.caps()
		var px:=roundi(17*_unit)
		var message:=kicker.to_upper()
		var pos:=Vector2(_w*.5,32.*_unit)
		var half:=face.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5
		for sign_x in [-1.,1.]:
			var flower:=pos+Vector2(sign_x*(half+24.*_unit),0)
			_flower(ci,flower)
			RenderingServer.canvas_item_add_line(ci,flower+Vector2(sign_x*17.*_unit,0),flower+Vector2(sign_x*63.*_unit,0),P.OAT,2.*_unit,true)
		face.draw_string(ci,Vector2(0,pos.y+face.get_ascent(px)*.37),message,HORIZONTAL_ALIGNMENT_CENTER,_w,px,P.MOSS)
	var visible:=label.visible_characters
	for row in _lines:
		if visible>=0 and visible<=row.at: break
		var line:String=row.text if visible<0 else row.text.left(visible-row.at)
		row.font.draw_string(ci,row.pos,line,HORIZONTAL_ALIGNMENT_LEFT,-1,row.px,row.ink)
	RenderingServer.canvas_item_add_set_transform(ci,Transform2D.IDENTITY)
