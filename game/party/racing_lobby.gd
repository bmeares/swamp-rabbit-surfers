extends VBoxContainer
# Greenville Cup lobby header: what the Cup is (three races, points per place,
# who is in), the three real circuits drawn from their centre lines, the actual
# driving bindings, and who is ready. The canonical values stay in competition's
# hidden OptionButtons; this module only presents and selects them.
const ROUTES=preload("res://party/racing_routes.gd")
const PROMPTS=preload("res://ui/input_prompts.gd")
static var CUP_ORDER: Array=load("res://party/greenville_racing.gd").series_routes().map(func(stage):return str(stage.course))
const PICKER_ORDER:=["unity","falls","downtown"] # competition's RaceCourse items
# One-phrase course character (copy lives here only); the rooftop run names
# come from racing_routes.DESIGN so a renamed or added roof needs no edit here.
const COURSE_COPY:={"unity":"Park sweepers","downtown":"Street corners","falls":"Big climbs"}
const UNITS=preload("res://ui/units.gd")
# Driving hints, in order: [InputMap action, what it does]. Pad/keyboard caps
# are read live from the bindings, so rebinding or new actions need no code.
const CONTROL_HINTS:=[["move_forward","go"],["steer","steer"],["jump","jump"],["sprint","hold to sprint"],["gear","use item"],["use","return to track"]]
const POINT_PLACES:=6
const PIPS_MIN_BUTTON:=520.0 # narrower Start buttons keep the count in the tooltip only
const NARROW_WIDTH:=1100.0
const WIDE_WIDTH:=1560.0
const COURSE_HEIGHT:=90.0
const MAX_GROWTH:=1.5 # course strip growth on tall screens
const MAX_CARD_GROWTH:=1.8
const SPARE_MARGIN:=20.0 # >= 16 px of real headroom under the crew cards, so the lobby never sits on the edge of scrolling
const MIN_CARD_HEIGHT:=158.0 # crew cards may shrink this far (from lobby_cards.RACING_CARD_HEIGHT) to keep that headroom at 1280x800
const NARROW_LAYOUT:=740.0 # below this inner width the hero, strip and controls stack
const OUTLINE_POINTS:=140
const INK:=Color("251811")
const PAPER:=Color("fff1d6")
const MINT:=Color("b7d494")
const GOLD:=Color("f5bf66")
const SOFT:=Color("e9d2ac")
const CARD:=Color("39251b")
const CARD_ACTIVE:=Color("70472d")
const EDGE:=Color("876442")
const EDGE_ACTIVE:=Color("ffdf9e")
static var _outlines: Dictionary={}
var party: Node
var panel: Control
var cards: RefCounted
var refs: Dictionary={}
var dp:=1.0
var growth:=1.0
var practice_mode:=false
var title: Label
var blurb: Label
var who: Label
var points: Control
var course_cards: Array[Button]=[]
var controls_row: BoxContainer
var glyphs: HFlowContainer
var hero: BoxContainer
var strip: BoxContainer
var pips: Control
var _glyph_key: Array=[]
var _styles: Dictionary={}
var _picker_home: Dictionary={}
var _rows:=0
var _fixed:=-1.0
var _scroll_height:=0.0
var _applying:=false

class CourseOutline extends Control:
 var course:="unity"
 var active:=false
 func _draw():
  var shape: PackedVector2Array=load("res://party/racing_lobby.gd").outline(course)
  if shape.size()<3:return
  var pad:=6.0;var box:=minf(size.x,size.y)-pad*2
  var origin:=(size-Vector2.ONE*box)*.5
  var path:=PackedVector2Array()
  for p in shape:path.append(origin+p*box)
  draw_polyline(path,Color("251811"),7,true)
  draw_polyline(path,Color("ffdf9e") if active else Color("f6e5c9"),3,true)
  var start:=path[0];var ahead:=(path[3]-path[0]).normalized()
  var side:=ahead.orthogonal()
  draw_line(start-side*6,start+side*6,Color("fff1d6"),3,true)
  draw_colored_polygon(PackedVector2Array([start+ahead*11,start+ahead*4+side*4,start+ahead*4-side*4]),Color("b7d494"))

class PointsTable extends Control:
 var values: Array=[]
 func _draw():
  if values.is_empty():return
  var font:=get_theme_font("font","Label");var top:=float(values[0])
  var gap:=6.0;var width:=(size.x-gap*(values.size()-1))/values.size()
  var floor_y:=size.y-18
  for i in values.size():
   var x:=i*(width+gap);var height:=maxf(6,(floor_y-20)*float(values[i])/top)
   var bar:=Rect2(Vector2(x,floor_y-height),Vector2(width,height))
   draw_rect(bar,Color("ffdf9e") if i==0 else Color("b7d494",.55+.08*(3-mini(i,3))))
   draw_string(font,Vector2(x,bar.position.y-4),str(values[i]),HORIZONTAL_ALIGNMENT_CENTER,width,16,Color("fff1d6"))
   draw_string(font,Vector2(x,size.y-2),["1st","2nd","3rd","4th","5th","6th"][i],HORIZONTAL_ALIGNMENT_CENTER,width,13,Color("e9d2ac"))

class ReadyPips extends Control:
 var seats: Array=[] # {color, ready, choosing}
 var caption:=""
 func _draw():
  var font:=get_theme_font("font","Label")
  var radius:=7.0;var x:=size.x-radius-4
  for i in range(seats.size()-1,-1,-1):
   var seat: Dictionary=seats[i];var at:=Vector2(x,size.y*.5)
   draw_circle(at,radius,Color("503426"),true,-1,true)
   if seat.ready:draw_circle(at,radius-2,seat.color,true,-1,true)
   if seat.choosing:draw_arc(at,radius+3,-PI*.5,PI*.6,12,Color("f5bf66"),2,true)
   x-=radius*2+10
  var width:=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
  draw_string(font,Vector2(x-width-2,size.y*.5+5),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("39251b"))

# Circuit outline normalized into a unit square, north up as on the race map.
static func outline(course: String) -> PackedVector2Array:
 var id:=ROUTES.clean_course(course)
 if _outlines.has(id):return _outlines[id]
 var line: Array=ROUTES.centerline(id,4.0)
 var bounds:=Rect2(line[0],Vector2.ZERO)
 for i in line.size():bounds=bounds.expand(line[i])
 var extent:=maxf(bounds.size.x,bounds.size.y);var offset:=(Vector2.ONE*extent-bounds.size)*.5
 var out:=PackedVector2Array();var step:=maxi(1,line.size()/OUTLINE_POINTS)
 for i in range(0,line.size(),step):out.append(((line[i] as Vector2)-bounds.position+offset)/extent)
 out.append(out[0])
 _outlines[id]=out
 return out

static func roof_names(course: String) -> Array:
 var design: Dictionary=ROUTES.design(course)
 return design.get("roofs",[]).map(func(roof):return str(roof.get("name","rooftops")))

static func has_high_line(course: String) -> bool:return not roof_names(course).is_empty()

# "Big climbs · Liberty terraces" or "Street corners · 2 rooftop runs" (the
# card tooltip lists every run and racing_routes' full course theme).
static func course_line(course: String) -> String:
 var line:=str(COURSE_COPY.get(ROUTES.clean_course(course),""))
 var roofs:=roof_names(course)
 if roofs.is_empty():return line
 return line+" · "+(str(roofs[0]) if roofs.size()==1 else "%d rooftop runs"%roofs.size())

static func course_facts(course: String) -> String:
 var laps:=int(ROUTES.laps(course))
 return "%s lap · %d laps" % [UNITS.distance(lap_length(course)),laps]

static func lap_length(course: String) -> float:return float(ROUTES.planar_length(course))

static func max_width(root_panel: Control) -> float:
 return WIDE_WIDTH if is_instance_valid(root_panel) and root_panel.get_meta("racing_format",false) else NARROW_WIDTH

func setup(owner: Node,root_panel: Control,crew: RefCounted,density: float,nodes: Dictionary):
 name="RacingLobby";party=owner;panel=root_panel;cards=crew;dp=density;refs=nodes
 add_theme_constant_override("separation",roundi(8*dp))
 hero=_hero();add_child(hero)
 strip=BoxContainer.new();strip.name="CourseStrip";strip.add_theme_constant_override("separation",roundi(8*dp));add_child(strip)
 for course in CUP_ORDER:strip.add_child(_course_card(course))
 controls_row=BoxContainer.new();controls_row.name="RaceControls";controls_row.add_theme_constant_override("separation",roundi(14*dp))
 glyphs=HFlowContainer.new();glyphs.name="ControlGlyphs";glyphs.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 glyphs.add_theme_constant_override("h_separation",roundi(14*dp));glyphs.add_theme_constant_override("v_separation",roundi(6*dp));controls_row.add_child(glyphs)
 var crew_column: Control=refs.crew_column;crew_column.add_child(controls_row)
 pips=ReadyPips.new();pips.name="ReadyPips";pips.mouse_filter=Control.MOUSE_FILTER_IGNORE
 var start: Button=refs.primary;start.add_child(pips)
 pips.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE);pips.offset_left=-250*dp;pips.offset_right=-14*dp
 refs.race_course.item_selected.connect(func(_index):_highlight())
 cards.layout_changed=_on_cards_refreshed

func _text(node_name: String,pixels: int,color: Color,wrap:=false) -> Label:
 var label:=Label.new();label.name=node_name;label.add_theme_font_size_override("font_size",roundi(pixels*dp))
 label.add_theme_color_override("font_color",color);label.mouse_filter=Control.MOUSE_FILTER_IGNORE
 if wrap:label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 return label

func _hero() -> BoxContainer:
 var box:=BoxContainer.new();box.name="CupHero";box.add_theme_constant_override("separation",roundi(24*dp))
 var copy:=VBoxContainer.new();copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL;copy.add_theme_constant_override("separation",roundi(1*dp));box.add_child(copy)
 title=_text("CupTitle",30,GOLD);title.theme_type_variation="Heading";copy.add_child(title)
 blurb=_text("CupBlurb",16,PAPER,true);copy.add_child(blurb)
 who=_text("CupRoster",14,SOFT,true);copy.add_child(who)
 var table:=VBoxContainer.new();table.name="CupPoints";table.add_theme_constant_override("separation",roundi(2*dp));box.add_child(table)
 table.add_child(_text("PointsCaption",13,SOFT))
 points=PointsTable.new();points.name="PointsTable";points.custom_minimum_size=Vector2(260,66)*dp;points.mouse_filter=Control.MOUSE_FILTER_IGNORE
 var racing: Script=load("res://party/greenville_racing.gd")
 for place in POINT_PLACES:points.values.append(racing.series_points(place,POINT_PLACES))
 table.add_child(points)
 return box

func _course_card(course: String) -> Button:
 var button:=Button.new();button.name="Course_"+course;button.toggle_mode=true
 button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;button.custom_minimum_size.y=COURSE_HEIGHT*dp
 button.tooltip_text=ROUTES.TITLES[course]+" · "+str(ROUTES.design(course).get("theme",""))+("\nRooftop runs: "+", ".join(roof_names(course)) if has_high_line(course) else "")
 button.set_meta("course",course)
 var row:=HBoxContainer.new();row.name="Row";row.mouse_filter=Control.MOUSE_FILTER_IGNORE;button.add_child(row)
 row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 row.offset_left=8*dp;row.offset_right=-10*dp;row.offset_top=3*dp;row.offset_bottom=-3*dp
 row.add_theme_constant_override("separation",roundi(10*dp))
 var shape:=CourseOutline.new();shape.name="Outline";shape.course=course;shape.mouse_filter=Control.MOUSE_FILTER_IGNORE
 shape.custom_minimum_size=Vector2(84,76)*dp;row.add_child(shape)
 var copy:=VBoxContainer.new();copy.name="Copy";copy.mouse_filter=Control.MOUSE_FILTER_IGNORE;copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 copy.size_flags_vertical=Control.SIZE_SHRINK_CENTER;copy.add_theme_constant_override("separation",0);row.add_child(copy)
 copy.add_child(_text("Kicker",13,MINT))
 var heading:=_text("CourseName",17,PAPER);heading.theme_type_variation="Heading";heading.clip_text=true
 heading.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;heading.text=ROUTES.TITLES[course].trim_suffix(" Circuit");copy.add_child(heading)
 var facts:=_text("Facts",14,SOFT);facts.clip_text=true;facts.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;copy.add_child(facts)
 var character:=_text("Character",13,Color("f6e5c9"));character.clip_text=true;character.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
 character.text=course_line(course);copy.add_child(character)
 button.pressed.connect(func():choose(course))
 course_cards.append(button)
 return button

func choose(course: String):
 if not practice_mode:_highlight();return
 var picker: OptionButton=refs.race_course
 picker.select(PICKER_ORDER.find(course));picker.item_selected.emit(picker.selected)
 _highlight()

func selected_course() -> String:
 return PICKER_ORDER[clampi(int(refs.race_course.selected),0,PICKER_ORDER.size()-1)]

# Which Cup race is current: the first before a Cup, the live stage during one.
func _cup_index() -> int:
 var state: Dictionary=party.state
 if state.is_empty() or state.get("config",{}).get("format","")!="racing" or state.get("cup_complete",false):return 0
 var stage:=int(state.get("stage_number",1))-1
 if state.get("phase","")=="results":stage+=1
 return clampi(stage,0,CUP_ORDER.size()-1)

func refresh(_cup: bool,racing: bool,practice: bool,kind: String):
 practice_mode=practice and kind=="greenville_race"
 visible=racing or practice_mode
 controls_row.visible=visible;pips.visible=visible
 refs.title.visible=not visible;refs.seats.visible=not visible
 if visible:refs.itinerary.hide();refs.race_course.hide()
 if practice_mode:refs.preview.hide();refs.goal.hide()
 _place_event_picker()
 var toolbar: Control=cards.toolbar;var home: Control=refs.crew_column
 if visible and toolbar.get_parent()!=controls_row:toolbar.reparent(controls_row);toolbar.columns=2
 elif not visible and toolbar.get_parent()!=home:toolbar.reparent(home);home.move_child(toolbar,cards.grid.get_index()+1)
 for button: Button in toolbar.get_children():
  button.visible=true
  if visible:button.add_theme_font_size_override("font_size",roundi(14*dp))
  else:button.remove_theme_font_size_override("font_size")
 if not visible:toolbar.visible=true
 title.text="Practice race" if practice_mode else "Greenville Cup"
 if practice_mode:refs.primary.text="Start practice race"
 blurb.text="One race, no points. Pick a course, choose your wheels and start." if practice_mode else "Earn points in all three races. Most points wins."
 points.get_parent().visible=not practice_mode
 points.get_parent().get_node("PointsCaption").text="Points each race"
 for index in course_cards.size():
  var button:=course_cards[index];var course:=str(button.get_meta("course"))
  button.focus_mode=Control.FOCUS_ALL if practice_mode else Control.FOCUS_NONE
  button.mouse_filter=Control.MOUSE_FILTER_STOP if practice_mode else Control.MOUSE_FILTER_IGNORE
  button.get_node("Row/Copy/Facts").text=course_facts(course)
 _highlight();tick()

# A practice race keeps its event switch beside the title instead of a full row.
func _place_event_picker():
 var picker: Control=refs.game_picker
 if not _picker_home.has("parent"):_picker_home={"parent":picker.get_parent(),"index":picker.get_index()}
 var target: Control=hero if practice_mode else _picker_home.parent
 if picker.get_parent()==target:return
 picker.reparent(target)
 if practice_mode:picker.size_flags_vertical=Control.SIZE_SHRINK_CENTER;picker.custom_minimum_size.x=280*dp
 else:target.move_child(picker,mini(int(_picker_home.index),target.get_child_count()-1));picker.custom_minimum_size.x=0

func _highlight():
 var current: String=selected_course() if practice_mode else CUP_ORDER[_cup_index()]
 for index in course_cards.size():
  var button:=course_cards[index];var course:=str(button.get_meta("course"))
  var active: bool=course==current
  button.set_pressed_no_signal(active)
  for state_name in ["normal","pressed","hover","disabled"]:button.add_theme_stylebox_override(state_name,_card_style(active))
  var shape: CourseOutline=button.get_node("Row/Outline");shape.active=active;shape.queue_redraw()
  var kicker: Label=button.get_node("Row/Copy/Kicker")
  if practice_mode:kicker.text="Selected" if active else "Practice here"
  else:kicker.text="Race %d" % (index+1)+(" · Up next" if active and _cup_index()>0 else " · Up first" if active else "")
  kicker.add_theme_color_override("font_color",GOLD if active else MINT)

func _card_style(active: bool) -> StyleBoxFlat:
 if not _styles.has(active):
  var style:=StyleBoxFlat.new();style.bg_color=CARD_ACTIVE if active else CARD
  style.border_color=EDGE_ACTIVE if active else EDGE;style.set_border_width_all(2 if active else 1)
  style.set_corner_radius_all(roundi(10*dp));_styles[active]=style
 return _styles[active]

# Seat summary, ready pips and binding hints follow live seats and devices.
func tick():
 if not visible:return
 # Ready state is this screen's UI only (not replicated), so the pips and
 # count cover the seats on this device; online players are listed, not counted.
 var humans:=0;var bots:=0;var ready:=0;var local:=0;var seats: Array=[]
 var own: Node=party.main.me() if party.main.has_method("me") else null
 var own_id: String=party._id(own) if own else "1"
 for index in cards.cards.size():
  var card: Dictionary=cards.cards[index];var kind:=str(card.get("type",""));var id:=str(card.get("id",""))
  if kind=="bot":bots+=1
  if kind!="human":continue
  humans+=1
  if id!=own_id and not id.begins_with("local"):continue
  local+=1
  var is_ready: bool=cards.seat_controls.ready_seats.get(id,false)
  ready+=int(is_ready)
  seats.append({"color":party.COLORS[index],"ready":is_ready,"choosing":cards.seat_controls.drafts.has(index)})
 var open: int=party.MAX_PLAYERS-humans-bots
 var roster: String="%d %s%s racing%s" % [humans,"player" if humans==1 else "players"," and %d CPU%s" % [bots,"" if bots==1 else "s"] if bots>0 else "",(" · Start to join (%d open)" % open) if open>0 else " · All twelve seats filled"]
 if roster!=who.text:
  # This wrapped line can gain or lose a row: refit the crew cards to the new non-card height.
  who.text=roster
  if _fixed>=0:_apply_rows.call_deferred()
 var caption: String=("%d of %d here ready" if humans>local else "%d of %d ready") % [ready,local] if ready<local else ("Everyone here is ready" if humans>local else "Everyone's ready")
 if caption!=pips.caption or seats!=pips.seats:pips.caption=caption;pips.seats=seats;pips.queue_redraw()
 pips.visible=refs.primary.size.x>=maxf(PIPS_MIN_BUTTON,420+seats.size()*48)*dp
 refs.primary.tooltip_text=caption
 _refresh_glyphs()
 # Seat buttons that cannot act (full crew, guest view) leave the row.
 var any:=false
 for button: Button in cards.toolbar.get_children():button.visible=not button.disabled;any=any or button.visible
 cards.toolbar.visible=any

static func binding(action: String,pad: bool) -> String:
 if not InputMap.has_action(action):return ""
 var stick:=""
 for event in InputMap.action_get_events(action):
  if pad and event is InputEventJoypadButton:
   return {JOY_BUTTON_A:"A",JOY_BUTTON_B:"B",JOY_BUTTON_X:"X",JOY_BUTTON_Y:"Y",JOY_BUTTON_LEFT_SHOULDER:"LB",JOY_BUTTON_RIGHT_SHOULDER:"RB"}.get(event.button_index,"Button %d" % event.button_index)
  if pad and event is InputEventJoypadMotion:
   if event.axis==JOY_AXIS_TRIGGER_RIGHT:return "RT"
   if event.axis==JOY_AXIS_TRIGGER_LEFT:return "LT"
   stick="Left stick"
  if not pad and event is InputEventKey:
   var code: int=event.physical_keycode if event.physical_keycode!=KEY_NONE else event.keycode
   return OS.get_keycode_string(code)
 return stick

func _bindings() -> Array:
 var device:=PROMPTS.device();var pad:=device=="pad";var out: Array=[]
 for hint: Array in CONTROL_HINTS:
  var action:=str(hint[0]);var cap:=""
  if device=="touch":cap="Drag" if action=="steer" else "" if action=="move_forward" else PROMPTS.key(action)
  elif action=="steer":cap="Left stick" if pad else binding("move_left",false)+" "+binding("move_right",false)
  elif action in PROMPTS.LABELS:cap=PROMPTS.key(action)
  else:cap=binding(action,pad)
  if cap.strip_edges()=="":continue
  # On a pad the right trigger is both throttle and (held) sprint: one chip.
  var same:=out.filter(func(entry):return entry[0]==cap)
  if not same.is_empty():same[0][1]+=" · "+str(hint[1]);continue
  out.append([cap,hint[1]])
 return out

func _refresh_glyphs():
 var entries:=_bindings()
 if entries==_glyph_key:return
 _glyph_key=entries
 for child in glyphs.get_children():child.queue_free()
 for entry: Array in entries:
  var chip:=HBoxContainer.new();chip.add_theme_constant_override("separation",roundi(6*dp));glyphs.add_child(chip)
  var cap:=_text("Key",14,INK);cap.text=str(entry[0]);cap.add_theme_stylebox_override("normal",_keycap());chip.add_child(cap)
  var meaning:=_text("Action",14,SOFT);meaning.text=str(entry[1]);chip.add_child(meaning)

func _keycap() -> StyleBoxFlat:
 if not _styles.has("key"):
  var style:=StyleBoxFlat.new();style.bg_color=Color("e9dfc6");style.set_corner_radius_all(roundi(5*dp))
  style.border_width_bottom=roundi(2*dp);style.border_color=Color("a99b78")
  style.content_margin_left=7*dp;style.content_margin_right=7*dp;style.content_margin_top=1*dp;style.content_margin_bottom=1*dp
  _styles["key"]=style
 return _styles["key"]

# Taller screens give the crew, models and circuits the extra room.
func fit(view: Vector2):
 growth=clampf(view.y/800.0,1.0,MAX_GROWTH)
 var usable:=(minf(max_width(panel)*dp,view.x-32*dp)-28*dp)/dp
 var narrow:=usable<NARROW_LAYOUT
 var tight:=view.y/dp<650 and not narrow
 blurb.visible=not tight
 glyphs.add_theme_constant_override("h_separation",roundi((7 if tight else 14)*dp))
 hero.vertical=narrow;strip.vertical=narrow;controls_row.vertical=narrow
 for button in course_cards:
  button.custom_minimum_size.y=COURSE_HEIGHT*dp*growth
  button.get_node("Row/Outline").custom_minimum_size=Vector2(59 if usable<1050 else 84,72)*dp*growth
  var course: String=button.get_meta("course")
  var caption: Label=button.get_node("Row/Copy/Character")
  caption.text=course_line(course).replace("rooftop runs","roofs") if usable<1050 else course_line(course)
 _fill_height.call_deferred()

func _card_rows() -> int:
 var shown: int=cards.buttons.filter(func(button):return button.visible).size()
 return ceili(float(shown)/maxi(1,cards.grid.columns))

# Crew cards take whatever height the screen has left (never below the
# 1280×800 design size, never so much that the lobby needs to scroll). The
# non-card height is re-measured on every refit (resize, row change, roster line).
func _fill_height():
 if not is_inside_tree() or not visible:return
 var scroll: ScrollContainer=panel.find_child("LobbyScroll",true,false)
 if scroll==null:return
 _fixed=-1.0;_set_card_height(cards.RACING_CARD_HEIGHT)
 await get_tree().process_frame
 if not is_instance_valid(scroll):return
 _measure();_apply_rows()

# The non-card height is the scroll content minus the crew grid as laid out (not a nominal card height, which a card's
# own content can exceed), re-read on every refit: timer-driven copy such as the CupRoster line can wrap after a resize.
func _measure() -> bool:
 var scroll: ScrollContainer=panel.find_child("LobbyScroll",true,false)
 if scroll==null or scroll.get_child_count()==0:return false
 _fixed=scroll.get_child(0).get_combined_minimum_size().y-cards.grid.get_combined_minimum_size().y
 _scroll_height=scroll.size.y
 return true

func _apply_rows():
 _rows=_card_rows()
 if _fixed<0 or _rows<=0 or not is_inside_tree():return
 _measure()
 var gap:=float(cards.grid.get_theme_constant("v_separation"))
 var room:=(_scroll_height-_fixed-maxi(0,_rows-1)*gap-SPARE_MARGIN*dp)/_rows/dp
 _set_card_height(clampf(room,MIN_CARD_HEIGHT,cards.RACING_CARD_HEIGHT*MAX_CARD_GROWTH))

func _set_card_height(height: float):
 if is_equal_approx(height,cards.card_height):return
 _applying=true;cards.card_height=height;cards.refresh();_applying=false

func _on_cards_refreshed():
 if _applying or not visible:return
 if _card_rows()!=_rows:_apply_rows()
