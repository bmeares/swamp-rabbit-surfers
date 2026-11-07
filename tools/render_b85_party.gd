extends "res://../tools/render_greenville_cup.gd"
# Actual city/rendered rig review. No source assets, player saves or audio devices are modified.
func active():
 party.set_physics_process(true);party.toybox().set_physics_process(true)
 if party._arena_camera:party._arena_camera.set_physics_process(true)
 if party._bots:party._bots.set_physics_process(true)
 for actor in party._riders().values():actor.set_physics_process(true)
func stage(kind: String,course: String,count:=2):
 if not await humans(count):return false
 var cards: Array=crew()
 for i in cards.size():cards[i].vehicle=["bmx","ebike","cart","skates","scooter","bike"][i%6]
 check(party.start_round(kind,course,{"format":"practice","arena_camera":"shared","participants":cards}),kind+" native course "+course)
 freeze();await wait_city();party.state.phase="playing";party._prepare();active()
 return true
func review_bounce(course: String):
 if not await stage("platform_climb",course):return
 var game: RefCounted=party._game_module()
 var minimum:=INF;var maximum:=-INF;var hit_count:=0;var bounce_count:=0
 for i in 720:
  await physics_frame
  if party.state.phase!="playing":break
  for id in party.state.roster:
   var actor: Node3D=party._riders().get(id)
   if actor:
    minimum=minf(minimum,actor.global_position.y);maximum=maxf(maximum,actor.global_position.y)
   hit_count+=int(party.state.roster[id].get("hits",0)) if i==719 else 0
  if i in [180,600]:
   party._hud_text();await capture("bounce-"+course+"-"+str(i))
 for row in party.state.roster.values():bounce_count+=int(row.get("bounce_seq",0))
 check(maximum-minimum>8 and bounce_count>12,course+" physical pads repeatedly launch real riders")
 check(party.state.roster.values().any(func(row):return int(row.points)>0),course+" live CPU darts score real targets")
 freeze();await preview("platform_climb")
 var actor: Node3D=host.me();var camera:=Camera3D.new();camera.fov=50;host.add_child(camera)
 camera.global_position=actor.global_position+actor.global_basis*Vector3(1.6,1.5,-2.4);camera.look_at(actor.global_position+Vector3(0,1.0,-.35));camera.make_current()
 var layers: Array=[]
 for layer: CanvasLayer in root.find_children("*","CanvasLayer",true,false):layers.append({"ref":weakref(layer),"visible":layer.visible});layer.hide()
 party._shot(actor.global_position+Vector3.UP,-actor.global_basis.z,"foam");await capture("foam-blaster-"+course)
 camera.queue_free()
 for entry in layers:
  var layer=entry.ref.get_ref()
  if layer:layer.visible=entry.visible
 party.stop_round();await frames(3)
func run():
 if not await boot():quit(1);return
 await review_bounce("unity");await review_bounce("downtown")
 for course in ["unity","downtown","falls"]:
  if not await stage("greenville_race",course):continue
  for i in 300:await physics_frame
  freeze();party._hud_text();await capture("racing-"+course+"-two-views")
  check(host.coop.split_active() and party.state.racing.gates.size()>20,course+" actual city race uses distinct native follow views")
  await preview("greenville_race");party.stop_round();await frames(3)
 party._last_config={};party.open_menu();await frames(20);await capture("party-games-lobby")
 var selector: OptionButton=party.panel.find_child("CircuitFormat",true,false)
 selector.select(1);selector.item_selected.emit(1);await frames(20);await capture("racing-lobby")
 var cards=party.panel.get_meta("participant_cards");cards.edit(0);await frames(20);await capture("choose-racing-vehicle");cards.close_editor()
 party._close_menu();party.stop_round();host.coop.leave_all();host.queue_free();await frames(4)
 print("PARTY85_NATIVE_RESULT failures=",failures);quit(failures)
