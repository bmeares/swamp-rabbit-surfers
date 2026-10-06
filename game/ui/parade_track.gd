extends PanelContainer
var life: Node
var mode := "bike"
var elapsed := 0.0
var cues: Array = []
var hits := 0
var combo := 0
var best_combo := 0
var holding := {}
var kinds: Array = []
var required := 0
var feedback := "Follow Santa. Match the gold trick cue!"
var canvas: Control
var score: Label
var cue_buttons: Array[Button] = []
const NAMES := {"wheelie":"Wheelie", "twirl":"Twirl", "backwards":"Backwards", "hop":"Hop"}
func _ready():
	name = "ParadeTrack"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	canvas=Control.new();canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE;add_child(canvas)
	canvas.draw.connect(draw_track)
	kinds=["wheelie","hop"] if mode=="bike" else ["twirl","backwards","hop"]
	# Six musical phrases: offbeats, quick hops, and held tricks with recovery.
	var beat:=60.0/116.0
	for phrase in 6:
		var offsets: Array = [[0,2,3.5,5,8,10,12,14],[0,1.5,3,6,8,9,12,14.5],[0,3,4,6,8,11,12,14]][phrase%3]
		for j in offsets.size():
			var kind:String=kinds[(j+phrase)%kinds.size()]
			var hold:=beat*1.4 if kind in ["wheelie","backwards"] and j%3==0 else 0.0
			cues.append({"time":6.0+(phrase*16+float(offsets[j]))*beat,"kind":kind,"hold":hold,"judged":false})
	required=ceili(cues.size()*.55)
	score=Label.new();score.add_theme_color_override("font_color",Color("fff5dc"));score.add_theme_color_override("font_outline_color",Color("10251f"));score.add_theme_constant_override("outline_size",8);score.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;canvas.add_child(score)
	for kind in kinds:
		var b:=Button.new();b.text=NAMES[kind];b.button_down.connect(func():strike(kind));b.button_up.connect(func():release_trick(kind));canvas.add_child(b);cue_buttons.append(b)
	var leave:=Button.new();leave.name="Leave";leave.text="Leave parade";leave.pressed.connect(func():life.end_story_concert();life.close_panel());canvas.add_child(leave)
	get_viewport().size_changed.connect(layout);layout()
func layout():
	var view:=get_viewport_rect().size
	var dp:float=preload("res://ui/touch_scroll.gd").dp(get_viewport()) if preload("res://ui/touch_controls.gd").wanted() else 1.0
	theme=life.main.menus.touch_theme(dp)
	score.position=Vector2(18,16);score.size=Vector2(view.x-200*dp,110*dp);score.add_theme_font_size_override("font_size",int(20*dp))
	var leave:Button=canvas.get_node("Leave");leave.position=Vector2(view.x-174*dp,16);leave.size=Vector2(160,46)*dp
	for i in cue_buttons.size():
		var width:float=(view.x-48*dp)/cue_buttons.size()
		cue_buttons[i].position=Vector2(24*dp+i*width,view.y-66*dp)
		cue_buttons[i].size=Vector2(width-8*dp,52*dp)
		cue_buttons[i].text=NAMES[kinds[i]]+("" if preload("res://ui/touch_controls.gd").wanted() else "  ["+(["A","X","Y"][i] if ControllerUI.pad_active else ["Space","K","L"][i])+"]")
func _input(e: InputEvent):
	var index: int = -1
	if e is InputEventKey and not e.echo:index=[KEY_SPACE,KEY_K,KEY_L].find(e.physical_keycode)
	elif e is InputEventJoypadButton:index=[JOY_BUTTON_A,JOY_BUTTON_X,JOY_BUTTON_Y].find(e.button_index)
	if index>=0 and index<kinds.size():
		if e.pressed:strike(kinds[index])
		else:release_trick(kinds[index])
		get_viewport().set_input_as_handled()
func strike(kind: String):
	if holding.has(kind):return
	for cue in cues:
		if not cue.judged and absf(elapsed-cue.time)<=.24:
			if cue.kind!=kind:continue
			cue.judged=true
			feedback="Perfect!" if absf(elapsed-cue.time)<.09 else "Good!"
			if cue.hold>0:
				holding[kind]=cue.time+cue.hold
				feedback="Hold "+NAMES[kind]+"!"
			else:award()
			var p=life.main.me()
			p.stop_trick();p.start_trick(kind,maxf(.45,float(cue.hold)))
			life.outdoor_stage.excitement=2.0
			return
	combo=0;feedback="Watch the next cue"
func award():
	hits+=1;combo+=1;best_combo=maxi(best_combo,combo)
func release_trick(kind:String):
	if not holding.has(kind):return
	if elapsed>=float(holding[kind])-.1:award();feedback="Held it!"
	else:combo=0;feedback="Keep holding until the tail reaches the ring"
	holding.erase(kind)
	life.main.me().stop_trick()
func _process(dt):
	elapsed+=dt
	for kind in holding.keys():
		if elapsed>=float(holding[kind]):release_trick(kind)
	for cue in cues:
		if not cue.judged and elapsed>cue.time+.24:cue.judged=true;combo=0;feedback="Keep going—watch the upcoming cue"
	score.text="BWG CHRISTMAS PARADE\n%d / %d · Goal %d · Combo %d\n%s" % [hits,cues.size(),required,combo,feedback]
	canvas.queue_redraw()
	if elapsed>=58:life.finish_story_parade(10 if hits>=required else mini(9,int(10.0*hits/required)))
func draw_track():
	var view:=get_viewport_rect().size
	var dp:float=preload("res://ui/touch_scroll.gd").dp(get_viewport()) if preload("res://ui/touch_controls.gd").wanted() else 1.0
	var top:=view.y-(84+36*kinds.size())*dp
	var left:=112*dp
	var width:=view.x-left-24*dp
	canvas.draw_style_box(track_style(),Rect2(Vector2(16*dp,top),Vector2(view.x-32*dp,(36*kinds.size()+12)*dp)))
	var font:=get_theme_default_font()
	var colours: Array[Color]=[Color("ffd875"),Color("63d9d5"),Color("df98d5")]
	for lane in kinds.size():
		var y:=top+(24+36*lane)*dp
		canvas.draw_string(font,Vector2(24*dp,y+5*dp),NAMES[kinds[lane]],HORIZONTAL_ALIGNMENT_LEFT,82*dp,int(14*dp),colours[lane])
		canvas.draw_line(Vector2(left,y),Vector2(view.x-24*dp,y),Color("698b85"),2)
		canvas.draw_circle(Vector2(left,y),12*dp,colours[lane],false,3)
		for cue in cues:
			var delta:float=cue.time-elapsed
			if cue.kind!=kinds[lane] or cue.judged or delta < -.24 or delta>4:continue
			var at:=Vector2(left+delta/4*width,y)
			if cue.hold>0:canvas.draw_line(at,Vector2(minf(view.x-24*dp,at.x+cue.hold/4*width),y),colours[lane].darkened(.3),7*dp)
			canvas.draw_circle(at,9*dp,Color.WHITE if absf(delta)<.24 else colours[lane])
		if holding.has(kinds[lane]):
			canvas.draw_line(Vector2(left,y),Vector2(left+(float(holding[kinds[lane]])-elapsed)/4*width,y),Color.WHITE,10*dp)
func track_style()->StyleBoxFlat:
	var s:=StyleBoxFlat.new();s.bg_color=Color("10251fe8");s.set_corner_radius_all(8);return s
