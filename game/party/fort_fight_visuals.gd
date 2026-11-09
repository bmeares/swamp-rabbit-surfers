extends Node3D
# Presentation reads host events. Two line trails and one aim arc per local team;
# impacts use a fixed8-slot pool and never create physical debris or score points.
var game: RefCounted
var lines:=ImmediateMesh.new()
var strokes: MeshInstance3D
var trails: Array=[[],[]]
var effects: Array=[]
var last_seq:=0
var last_time:=-1.0
var _surface_open:=false
func setup(owner: RefCounted):
 game=owner
 strokes=MeshInstance3D.new();strokes.mesh=lines;strokes.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 var material:=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;material.vertex_color_use_as_albedo=true;strokes.material_override=material;add_child(strokes)
 last_seq=int(game.party.state.get("longball",{}).get("event_seq",0))
 for index in 8:
  var label:=Label3D.new();label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;label.font_size=48;label.pixel_size=.014;label.outline_size=9;label.no_depth_test=false;label.visible=false;add_child(label)
  effects.append({"label":label,"start":-99.0,"at":Vector3.ZERO,"color":Color.WHITE,"kind":""})
func _line(a: Vector3,b: Vector3,color: Color):
 if not _surface_open:
  lines.surface_begin(Mesh.PRIMITIVE_LINES);_surface_open=true
 lines.surface_set_color(color);lines.surface_add_vertex(a);lines.surface_add_vertex(b)
func tick(elapsed: float):
 if not is_instance_valid(game.party):return
 var state: Dictionary=game.party.state.get("longball",{})
 var reduced: bool=preload("res://player/feel_prefs.gd").reduce_motion()
 var visible_teams: Dictionary={}
 for rider in game.party.main.local_riders():
  if is_instance_valid(rider) and game.party.state.get("roster",{}).has(game.party._id(rider)):
   var team:=int(game.team_of(game.party._id(rider)))
   if not visible_teams.has(team):visible_teams[team]=rider
 for event: Dictionary in state.get("events",[]):
  if int(event.get("seq",0))<=last_seq:continue
  last_seq=int(event.seq)
  if elapsed-float(event.time)>1.1:continue
  var slot: Dictionary=effects[posmod(last_seq,effects.size())]
  slot.at=game._vec(event.at);slot.start=float(event.time);slot.color=game.TEAM_COLORS[clampi(int(event.team),0,1)];slot.kind=str(event.kind)
  slot.label.text="TAG +3" if event.kind=="tag" else "+1 COVER"
  slot.label.modulate=slot.color
 lines.clear_surfaces();_surface_open=false
 for team in 2:
  var body: RigidBody3D=game.toys().body(game.bag_id(team));var phase: String=str(game._team_row(team).get("phase","ready"));var color: Color=game.TEAM_COLORS[team]
  if is_instance_valid(body) and phase=="flight":
   if elapsed!=last_time:
    trails[team].append(body.global_position)
    while trails[team].size()>10:trails[team].pop_front()
   for index in range(1,trails[team].size()):_line(trails[team][index-1],trails[team][index],color)
  else:trails[team].clear()
  if phase=="ready" and visible_teams.has(team):
   var at: Vector3=game.anchor(team);var velocity: Vector3=game.launch_velocity(team,game.local_aim(visible_teams[team]))
   var gravity:=9.8*clampf(float(game.party.venue_gravity()),.3,1) if game.party.has_method("venue_gravity") else 9.8
   var previous:=at
   for index in range(1,15):
    var t:=index*.11
    var next:=at+velocity*t-Vector3.UP*gravity*t*t*.5
    var floor: Vector3=game.ground(game.field.affine_inverse()*next)
    if next.y<floor.y+.08:break
    # Dashed projected path, with a single baseball at the tee.
    _line(previous,previous.lerp(next,.62),color.lerp(Color.WHITE,.28));previous=next
 for effect: Dictionary in effects:
  var age:=elapsed-float(effect.start);var live:=age>=0 and age<.85
  effect.label.visible=live
  if not live:continue
  effect.label.position=Vector3(effect.at)+Vector3.UP*(.7+(.18 if reduced else .9)*age)
  var fade:=clampf((.85-age)/.25,0,1);var color: Color=effect.color;color.a=fade;effect.label.modulate=color
  if reduced or age>.36:continue
  var radius:=.25+age*3.2
  for spoke in 10:
   var angle:=spoke*TAU/10
   var radial:=Vector3(cos(angle),sin(angle),.25*sin(angle*2))
   _line(Vector3(effect.at)+radial*radius*.55,Vector3(effect.at)+radial*radius,Color("fff2ca"))
 if _surface_open:lines.surface_end()
 last_time=elapsed
