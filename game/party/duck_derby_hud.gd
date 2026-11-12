extends CanvasLayer
# Duck Derby HUD: a river progress strip along the right edge (start -> falls ->
# finish, one numbered duck icon per racer), edge arrows for ducks outside the
# Shared camera, and a 3D billboard throw meter over each local rider during the toss.
const DUCK=preload("res://party/duck_derby_duck.gd")
const STRIP_W:=34.0
const METER_SHADER:="shader_type spatial;
render_mode unshaded,cull_disabled,depth_test_disabled,shadows_disabled;
uniform float value=0.0;
uniform float lo=0.66;
uniform float hi=0.84;
uniform float done=0.0;
void vertex(){MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);}
void fragment(){
 vec2 uv=UV;float edge=step(0.06,uv.y)*step(uv.y,0.94)*step(0.015,uv.x)*step(uv.x,0.985);
 vec3 c=vec3(0.08,0.07,0.1);
 if(edge>0.5){c=vec3(0.18,0.2,0.26);
  if(uv.x>lo&&uv.x<hi)c=vec3(0.2,0.62,0.32);
  if(uv.x<value)c=mix(vec3(1.0,0.82,0.25),vec3(1.0,0.45,0.25),uv.x);
  if(uv.x>lo&&uv.x<hi&&uv.x<value)c=vec3(0.45,1.0,0.5);
  if(abs(uv.x-value)<0.012)c=vec3(1.0);}
 ALBEDO=c;ALPHA=0.92-done*0.6;}"
var game: RefCounted
var visuals: Node3D
var _draw_node: Control
var _meters: Dictionary={}
var _shader: Shader
var _font: Font
# "OVER THE FALLS!": a big centred title as each local duck tips over the lip.
const TITLE_TIME:=1.7
var _falls_seen: Dictionary={}
var _title_t:=TITLE_TIME
var _round:=-1

func setup(owner_game: RefCounted,owner_visuals: Node3D):
	game=owner_game;visuals=owner_visuals;layer=4
	_draw_node=Control.new();_draw_node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_draw_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(_draw_node)
	_draw_node.draw.connect(_paint)
	_font=ThemeDB.fallback_font
	_shader=Shader.new();_shader.code=METER_SHADER

func _exit_tree():
	for meter in _meters.values():
		if is_instance_valid(meter):meter.queue_free()
	_meters.clear()

func _process(dt: float):
	if game==null or not is_instance_valid(game.party):return
	_title_t=minf(TITLE_TIME,_title_t+dt)
	_watch_falls()
	_draw_node.queue_redraw()
	_sync_meters()

func _sync_meters():
	var party: Node=game.party
	var locals: Array=party.main.local_riders() if party.main else []
	var toss: bool=game.phase()=="toss"
	var wanted: Dictionary={}
	for rider in locals:
		var id: String=party._id(rider)
		if not toss or not party.state.roster.has(id) or rider.get_meta("party_bot",false):continue
		wanted[id]=true
		var meter: MeshInstance3D=_meters.get(id)
		if not is_instance_valid(meter):
			meter=MeshInstance3D.new();var quad:=QuadMesh.new();quad.size=Vector2(1.7,.32);meter.mesh=quad
			var material:=ShaderMaterial.new();material.shader=_shader
			material.set_shader_parameter("lo",game.GREAT_LO);material.set_shader_parameter("hi",game.GREAT_HI)
			meter.material_override=material;meter.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			visuals.add_child(meter);_meters[id]=meter
		var row: Dictionary=party.state.roster[id].get("duck",{})
		var tossed: bool=bool(row.get("tossed",false)) or int(rider.get_meta("duck_derby_thrown",-1))==int(party.state.round)
		var value: float=float(row.get("power",0)) if bool(row.get("tossed",false)) else game.meter(game.toss_clock(),int(row.get("lane",0)))
		meter.material_override.set_shader_parameter("value",value)
		meter.material_override.set_shader_parameter("done",1.0 if tossed else 0.0)
		meter.global_position=rider.global_position+Vector3.UP*2.55
	for id in _meters.keys():
		if not wanted.has(id):
			if is_instance_valid(_meters[id]):_meters[id].queue_free()
			_meters.erase(id)

func _paint():
	var party: Node=game.party
	if party.state.is_empty() or game.phase()=="victory":return
	var size:=_draw_node.size
	var dp:=clampf(size.y/800.0,.6,2.0)
	var course: RefCounted=game.course
	var top:=70.0*dp;var bottom:=size.y-90.0*dp;var x:=size.x-26.0*dp
	var span: float=course.finish_s-course.start_s
	var y_of:=func(s: float) -> float: return lerpf(top,bottom,clampf((s-course.start_s)/span,0,1))
	_draw_node.draw_rect(Rect2(x-5*dp,top,10*dp,bottom-top),Color(0.07,.12,.18,.55))
	_draw_node.draw_rect(Rect2(x-5*dp,y_of.call(course.lip_s),10*dp,y_of.call(course.base_s)-y_of.call(course.lip_s)),Color(.75,.9,1.0,.75))
	_draw_node.draw_string(_font,Vector2(x-30*dp,y_of.call(course.lip_s)-4*dp),"FALLS",HORIZONTAL_ALIGNMENT_LEFT,-1,int(11*dp),Color("d8f1ff"))
	_draw_node.draw_rect(Rect2(x-12*dp,bottom-2*dp,24*dp,5*dp),Color.WHITE)
	_draw_node.draw_rect(Rect2(x-12*dp,top-3*dp,24*dp,4*dp),Color("ffcc33"))
	var locals: Dictionary={}
	if party.main:
		for rider in party.main.local_riders():locals[party._id(rider)]=rider
	for id: String in party.state.roster:
		var row: Dictionary=party.state.roster[id].get("duck",{})
		var s:=float(row.get("s",course.start_s))
		if locals.has(id):
			var body: Variant=locals[id].get_meta("duck_body") if locals[id].has_meta("duck_body") else null
			if body!=null and body.round_id==int(party.state.round):s=body.s
		var lane:=int(row.get("lane",0))
		var at:=Vector2(x,y_of.call(s))
		var r:=(10.0 if locals.has(id) else 8.0)*dp
		_draw_node.draw_circle(at,r+2*dp,Color("1b1420"))
		_draw_node.draw_circle(at,r,DUCK.body_color(lane))
		_draw_node.draw_string(_font,at+Vector2(-r*.45,r*.45),str(lane+1),HORIZONTAL_ALIGNMENT_LEFT,-1,int(r*1.3),Color("1b1420"))
		if locals.has(id):_draw_node.draw_string(_font,at+Vector2(-r-34*dp,r*.4),"YOU" if locals.size()==1 else "P%d" % (party.main.local_riders().find(locals[id])+1),HORIZONTAL_ALIGNMENT_LEFT,-1,int(11*dp),Color.WHITE)
	_paint_arrows(size,dp)
	_paint_title(size,dp)

func _watch_falls():
	var party: Node=game.party
	if int(party.state.get("round",-1))!=_round:_round=int(party.state.get("round",-1));_falls_seen.clear()
	if game.phase()!="race" or party.main==null:return
	for rider in party.main.local_riders():
		var body: Variant=rider.get_meta("duck_body") if rider.has_meta("duck_body") else null
		var id: String=party._id(rider)
		if body!=null and not _falls_seen.has(id) and float(body.s)>=game.course.lip_s-.5:
			_falls_seen[id]=true;_title_t=0.0

func _paint_title(size: Vector2,dp: float):
	if _title_t>=TITLE_TIME:return
	var u:=_title_t/TITLE_TIME
	var punch:=1.0+.35*(1.0-clampf(_title_t/.18,0,1))
	var alpha:=clampf((1.0-u)/.25,0,1)
	var font_size:=int(78*dp*punch)
	var text:="OVER THE FALLS!"
	var width:=_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	var at:=Vector2(size.x*.5-width*.5,size.y*.36)
	_draw_node.draw_string_outline(_font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,int(14*dp),Color(.06,.04,.1,alpha))
	_draw_node.draw_string(_font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color(.75,.93,1.0,alpha))

## Shared view: ducks outside the frame get an arrow on the screen edge.
func _paint_arrows(size: Vector2,dp: float):
	var party: Node=game.party
	var arena: Node=party.get("_arena_camera")
	if not is_instance_valid(arena) or not arena.enabled() or game.phase()!="race":return
	var camera: Camera3D=arena.camera
	var centre:=size*.5
	for id: String in party.state.roster:
		var node: Node3D=visuals.duck_node(id)
		if not is_instance_valid(node):continue
		var at:=node.global_position+Vector3.UP*.5
		if camera.is_position_in_frustum(at):continue
		var behind:=camera.is_position_behind(at)
		var p:=camera.unproject_position(at)
		var dir:=(p-centre)*(-1.0 if behind else 1.0)
		if dir.length_squared()<1:continue
		dir=dir.normalized()
		var margin:=34.0*dp
		var k:=minf(absf((size.x*.5-margin)/maxf(.001,absf(dir.x))),absf((size.y*.5-margin)/maxf(.001,absf(dir.y))))
		var tip:=centre+dir*k
		var lane: int=game.local_lane(id)
		var side:=Vector2(-dir.y,dir.x)
		_draw_node.draw_colored_polygon(PackedVector2Array([tip+dir*14*dp,tip-dir*8*dp+side*11*dp,tip-dir*8*dp-side*11*dp]),DUCK.body_color(lane))
		_draw_node.draw_string(_font,tip-dir*24*dp+Vector2(-5,6)*dp,str(lane+1),HORIZONTAL_ALIGNMENT_LEFT,-1,int(16*dp),Color.WHITE)
